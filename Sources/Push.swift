import UIKit
import UserNotifications
import BackgroundTasks
import WidgetKit
#if canImport(FirebaseMessaging)
import FirebaseCore
import FirebaseMessaging
#endif

/// Platform notifications reach the iPhone two ways, as on Android:
/// 1. Push: the platform sends each notification through Firebase to APNs,
///    which shows it even when the app is closed. Needs GoogleService-Info.plist
///    and the APNs key in Firebase (see README).
/// 2. Fallback: a background refresh reads /api/mobile/agenda, shows what is new
///    as a local notification and refreshes the home-screen widget. It also
///    carries the lesson and quiz reminders that push does not send.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        PushCenter.shared.launch()
        return true
    }
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushCenter.shared.received(apnsToken: deviceToken)
    }
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        PushCenter.shared.lastError = error.localizedDescription
        Task { await PushCenter.shared.report(stage: "registration", code: "apns_failed", detail: error.localizedDescription) }
    }
}

/// Most notifications shown at once; any more are gathered into one summary.
enum NotificationRules {
    static let maxShown = 4
    static func shownCount(_ pending: Int) -> Int { pending <= maxShown ? pending : maxShown - 1 }
    static func summary(_ count: Int) -> String {
        count == 1 ? "إشعار آخر بانتظارك في التطبيق" : count == 2 ? "إشعاران آخران بانتظارك في التطبيق" : "\(count) إشعارات أخرى بانتظارك في التطبيق"
    }
    /// Where a notification leads: its kind and id, from a push payload or a local one.
    static func route(_ info: [AnyHashable: Any]) -> (kind: String, id: String?) {
        if (info["kind"] as? String) == "channel", let id = info["channel_id"] as? String { return ("channel", id) }
        if (info["kind"] as? String) == "staff" { return ("staff", (info["route"] as? String)?.nonempty) }
        if let kind = info["target_kind"] as? String { return (kind, (info["target_id"] as? String)?.nonempty) }
        if let id = info["notification_id"] as? String { return ("notifications", id) }
        return ("notifications", nil)
    }
}

final class PushCenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PushCenter()
    static let refreshTask = "org.alerteqaa.student.refresh"
    private let defaults = UserDefaults.standard
    /// Set while the tabs are on screen; a tap that arrives before that waits in [pendingRoute].
    weak var navigation: AppNavigation? { didSet { deliverPendingRoute() } }
    private var pendingRoute: (kind: String, id: String?)?
    var lastError: String?

    /// Firebase is only switched on when its configuration file is in the app.
    static var firebaseConfigured: Bool { Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil }
    private(set) var firebaseReady = false
    /// The FCM token the platform has accepted for this sign-in.
    var registeredToken: String? {
        get { defaults.string(forKey: "ios.push.registered") }
        set { defaults.set(newValue, forKey: "ios.push.registered") }
    }

    func launch() {
        UNUserNotificationCenter.current().delegate = self
        #if canImport(FirebaseMessaging)
        if Self.firebaseConfigured && FirebaseApp.app() == nil {
            FirebaseApp.configure()
            Messaging.messaging().delegate = self
            firebaseReady = true
        }
        #endif
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshTask, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { task.setTaskCompleted(success: false); return }
            Self.scheduleRefresh()
            let work = Task { let ok = await AgendaPoller.poll(); task.setTaskCompleted(success: ok) }
            task.expirationHandler = { work.cancel() }
        }
    }

    /// After every sign-in and app start with a session: permission, push token, fallback.
    func signedIn() async {
        let center = UNUserNotificationCenter.current()
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
        if defaults.double(forKey: AgendaPoller.configuredKey) == 0 { defaults.set(Date().timeIntervalSince1970, forKey: AgendaPoller.configuredKey) }
        if firebaseReady { await MainActor.run { UIApplication.shared.registerForRemoteNotifications() } }
        await registerToken()
        Self.scheduleRefresh()
    }

    func received(apnsToken: Data) {
        #if canImport(FirebaseMessaging)
        guard firebaseReady else { return }
        Messaging.messaging().apnsToken = apnsToken
        Task { await registerToken() }
        #endif
    }

    /// Sends this phone's FCM token to the platform for the signed-in student.
    func registerToken() async {
        #if canImport(FirebaseMessaging)
        guard firebaseReady, let session = SecureSession.read(),
              let token = try? await Messaging.messaging().token(), token.count >= 40 else { return }
        let device = await MainActor.run { UIDevice.current.model }
        do {
            _ = try await API(token: session).request("/api/mobile/push", body: [
                "token": .string(token), "platform": .string("ios"), "app_version": .string(API.appVersion),
                "device_name": .string(device)])
            registeredToken = token; lastError = nil
        } catch {
            lastError = error.localizedDescription
            await report(stage: "token_save", code: "save_failed", detail: error.localizedDescription)
        }
        #endif
    }

    /// Tells the platform why this phone cannot receive push, as Android does, so a
    /// silent failure shows up in the push diagnostics instead of going unnoticed.
    func report(stage: String, code: String, detail: String) async {
        guard let session = SecureSession.read() else { return }
        _ = try? await API(token: session).request("/api/mobile/push-diagnostics", body: [
            "stage": .string(stage), "error_code": .string(code), "error_detail": .string(String(detail.prefix(600))),
            "app_version": .string(API.appVersion)])
    }

    /// Nothing of this student stays on the phone: no token, no pending notifications, no widget data.
    func signedOut() {
        registeredToken = nil
        defaults.removeObject(forKey: AgendaPoller.configuredKey)
        defaults.removeObject(forKey: AgendaPoller.seenKey)
        defaults.removeObject(forKey: AgendaPoller.initializedKey)
        defaults.removeObject(forKey: StaffPoller.seenKey)
        defaults.removeObject(forKey: StaffPoller.initializedKey)
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests(); center.removeAllDeliveredNotifications()
        setBadge(0)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.refreshTask)
        WidgetStore.save(.signedOut)
        #if canImport(FirebaseMessaging)
        if firebaseReady { Messaging.messaging().deleteToken { _ in } }
        #endif
    }

    func setBadge(_ count: Int) { UNUserNotificationCenter.current().setBadgeCount(max(0, count)) { _ in } }

    static func scheduleRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTask)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    // MARK: Showing and opening notifications

    /// In the app a notification still shows as a banner, but never once the student signed out.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        guard SecureSession.read() != nil else { return [] }
        let info = notification.request.content.userInfo
        if (info["kind"] as? String) == "channel" {
            // A channel message: no banner for the chat already on screen or for one's own message.
            let channel = info["channel_id"] as? String, sender = info["sender_id"] as? String
            let quiet = await MainActor.run { () -> Bool in
                NotificationCenter.default.post(name: .erteqaaChannelPush, object: nil)
                return ChannelHub.shared.visibleChannel == channel || (sender != nil && sender == ChannelHub.shared.meID)
                    || (sender.map { BlockedSenders.all.contains($0) } ?? false)
            }
            return quiet ? [] : [.banner, .list, .sound]
        }
        if (info["kind"] as? String) == "staff" {
            // Work news for staff: the counters on screen refresh as the banner shows.
            await MainActor.run { NotificationCenter.default.post(name: .erteqaaStaffPush, object: nil) }
            return [.banner, .list, .sound]
        }
        AgendaPoller.markSeen(notification.request.identifier)
        await MainActor.run { NotificationCenter.default.post(name: .erteqaaNotificationArrived, object: nil) }
        return [.banner, .list, .sound, .badge]
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        AgendaPoller.markSeen(response.notification.request.identifier)
        let route = NotificationRules.route(response.notification.request.content.userInfo)
        await MainActor.run { self.pendingRoute = route; self.deliverPendingRoute() }
    }
    func open(kind: String, id: String?) { DispatchQueue.main.async { self.pendingRoute = (kind, id); self.deliverPendingRoute() } }
    private func deliverPendingRoute() {
        guard let route = pendingRoute, let navigation else { return }
        pendingRoute = nil
        MainActor.assumeIsolated { navigation.open(kind: route.kind, id: route.id) }
    }
}

#if canImport(FirebaseMessaging)
extension PushCenter: MessagingDelegate {
    /// Firebase rotates tokens; each new one is sent while a student is signed in.
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard fcmToken != nil, SecureSession.read() != nil else { return }
        Task { await registerToken() }
    }
}
#endif

extension Notification.Name {
    static let erteqaaNotificationArrived = Notification.Name("erteqaa.notification.arrived")
    /// A channel message arrived by push: the channel list refreshes its unread counts.
    static let erteqaaChannelPush = Notification.Name("erteqaa.channel.push")
    /// Work news for staff (recordings, questions, requests, messages): the counters refresh.
    static let erteqaaStaffPush = Notification.Name("erteqaa.staff.push")
}

/// Reads the student's agenda: new platform messages and learning reminders become
/// local notifications, and the widget gets fresh data. Mirrors Android's poller.
enum AgendaPoller {
    static let seenKey = "ios.agenda.seen", initializedKey = "ios.agenda.initialized", configuredKey = "ios.agenda.configuredAt"

    /// A message the phone already showed by push is not shown again by the fallback.
    static func markSeen(_ key: String) {
        guard key.hasPrefix("admin:") else { return }
        var seen = UserDefaults.standard.stringArray(forKey: seenKey) ?? []
        guard !seen.contains(key) else { return }
        seen.append(key)
        if seen.count > 300 { seen.removeFirst(seen.count - 300) }
        UserDefaults.standard.set(seen, forKey: seenKey)
    }

    @discardableResult static func poll() async -> Bool {
        guard let token = SecureSession.read() else { WidgetStore.save(.signedOut); return true }
        let agenda: JSON
        do { agenda = try await API(token: token).request("/api/mobile/agenda") }
        catch {
            // Staff accounts have no student agenda (the route answers 401): their own notifications are the fallback.
            if case APIError.server(_, let status) = error, status == 401 || status == 403 { WidgetStore.save(.signedOut); return await StaffPoller.poll(token: token) }
            return false
        }
        WidgetStore.save(WidgetSnapshot(agenda["widget"]))
        // Do not consume events before the phone can actually show them.
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        let canShow: [UNAuthorizationStatus] = [.authorized, .provisional, .ephemeral]
        guard canShow.contains(settings.authorizationStatus) else { return true }
        let defaults = UserDefaults.standard
        let seen = Set(defaults.stringArray(forKey: seenKey) ?? [])
        var nextSeen = defaults.stringArray(forKey: seenKey) ?? []
        let initialized = defaults.bool(forKey: initializedKey)
        let configuredAt = defaults.double(forKey: configuredKey)
        // A push carries the same identifier (apns-collapse-id "admin:<id>"), so a message
        // already shown by push is skipped, and one shown here is replaced, not doubled, by a later push.
        let delivered = Set(await UNUserNotificationCenter.current().deliveredNotifications().map(\.request.identifier))
        var pending: [JSON] = []
        for event in agenda["events"].rows {
            let key = event["key"].text
            guard !key.isEmpty, !seen.contains(key) else { continue }
            nextSeen.append(key)
            let admin = event["kind"].text == "ADMIN"
            if delivered.contains(key) { continue }
            let createdAfterSetup = configuredAt > 0 && event["created_at"].double >= configuredAt
            if !admin || initialized || createdAfterSetup { pending.append(event) }
        }
        if nextSeen.count > 300 { nextSeen.removeFirst(nextSeen.count - 300) }
        defaults.set(nextSeen, forKey: seenKey); defaults.set(true, forKey: initializedKey)
        // Every new event is shown on its own or counted in one summary; none is lost silently.
        let shown = NotificationRules.shownCount(pending.count)
        for event in pending.prefix(shown) {
            let content = UNMutableNotificationContent()
            content.title = event["title"].text.nonempty ?? "إشعار جديد من الارتقاء"
            content.body = event["body"].text
            content.sound = .default
            content.threadIdentifier = "erteqaa"
            content.userInfo = ["target_kind": event["target_kind"].text.nonempty ?? "notifications", "target_id": event["target_id"].text.nonempty ?? (event["key"].text.hasPrefix("admin:") ? String(event["key"].text.dropFirst(6)) : "")]
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: event["key"].text, content: content, trigger: nil))
        }
        if pending.count > shown {
            let content = UNMutableNotificationContent()
            content.title = "لديك المزيد من الإشعارات"
            content.body = NotificationRules.summary(pending.count - shown)
            content.sound = .default; content.threadIdentifier = "erteqaa"
            content.userInfo = ["target_kind": "notifications"]
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "erteqaa.summary", content: content, trigger: nil))
        }
        return true
    }
}

extension WidgetSnapshot {
    /// The widget part of the agenda: the lesson of the day first, then the next one.
    init(_ widget: JSON) {
        let legacy = widget["lesson"]
        let today = widget["today_lesson"].exists ? widget["today_lesson"] : (legacy["is_today"].flag ? legacy : .null)
        let next = widget["next_lesson"].exists ? widget["next_lesson"] : legacy
        let primary = today.exists ? today : next
        let following = today.exists && next.exists && next.id != today.id ? next : JSON.null
        self.init(loggedIn: true,
                  label: today.exists ? "درس اليوم" : primary.exists ? "الدرس المطلوب" : "يومك الدراسي",
                  title: primary.exists ? (primary["title"].text.nonempty ?? "تابع درسك") : "لا توجد دروس مطلوبة الآن",
                  lessonID: primary.id.nonempty,
                  nextTitle: following["title"].text.nonempty, nextID: following.id.nonempty,
                  pending: max(0, widget["pending_lessons"].int), todayPending: max(0, widget["today_pending_lessons"].int),
                  quizzes: max(0, widget["open_quizzes"].exists ? widget["open_quizzes"].int : (widget["quiz"].exists ? 1 : 0)),
                  updatedAt: Date())
    }
}


/// The staff fallback while push waits for the Apple membership: new platform
/// notifications of a staff account are shown by the phone itself, from the
/// background refresh and every time the app opens. The first run only
/// remembers what is already there, so nothing old is shown again.
enum StaffPoller {
    static let seenKey = "ios.staff.seen", initializedKey = "ios.staff.initialized"
    @discardableResult static func poll(token: String? = SecureSession.read()) async -> Bool {
        guard let token, let value = try? await API(token: token).request("/api/mobile/notifications") else { return false }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        let canShow: [UNAuthorizationStatus] = [.authorized, .provisional, .ephemeral]
        guard canShow.contains(settings.authorizationStatus) else { return true }
        let defaults = UserDefaults.standard
        var seen = defaults.stringArray(forKey: seenKey) ?? []
        let initialized = defaults.bool(forKey: initializedKey)
        let delivered = Set(await UNUserNotificationCenter.current().deliveredNotifications().map(\.request.identifier))
        var fresh: [JSON] = []
        for n in value["notifications"].rows where !n["is_read"].flag {
            let key = "admin:" + n.id
            guard !n.id.isEmpty, !seen.contains(key) else { continue }
            seen.append(key)
            if initialized && !delivered.contains(key) { fresh.append(n) }
        }
        if seen.count > 300 { seen.removeFirst(seen.count - 300) }
        defaults.set(seen, forKey: seenKey); defaults.set(true, forKey: initializedKey)
        let shown = NotificationRules.shownCount(fresh.count)
        for n in fresh.prefix(shown) {
            let content = UNMutableNotificationContent()
            content.title = n["title"].text.nonempty ?? "إشعار جديد من الارتقاء"
            content.body = n["body"].text
            content.sound = .default
            content.threadIdentifier = "erteqaa.staff"
            content.userInfo = ["target_kind": "staff", "target_id": "staff/notifications"]
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "admin:" + n.id, content: content, trigger: nil))
        }
        if fresh.count > shown {
            let content = UNMutableNotificationContent()
            content.title = "لديك المزيد من الإشعارات"
            content.body = NotificationRules.summary(fresh.count - shown)
            content.sound = .default; content.threadIdentifier = "erteqaa.staff"
            content.userInfo = ["target_kind": "staff", "target_id": "staff/notifications"]
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "erteqaa.staff.summary", content: content, trigger: nil))
        }
        return true
    }
}
