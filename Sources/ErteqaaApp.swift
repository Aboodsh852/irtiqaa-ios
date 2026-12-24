import SwiftUI

@main struct ErteqaaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var session = Session()
    @AppStorage("ios.introSeen") private var introSeen = false
    @ObservedObject private var theme = ThemeCenter.shared
    init() { BrandTypography.configure() }
    /// UI tests open the sign-in directly (--ui-login) or the introduction (--ui-intro).
    private var showIntro: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--ui-intro") { return true }
        if arguments.contains("--ui-login") { return false }
        return !introSeen
    }
    var body: some Scene {
        WindowGroup {
            Group {
                if session.starting { NativeLaunch() }
                else if session.token != nil && session.userID.isEmpty { AccountRecoveryScreen() }
                else if session.token != nil && session.isStaff { StaffApp(session: session).id(session.token) }
                else if session.token != nil { MainTabs().id(session.token) }
                else if showIntro { IntroScreen { withAnimation { introSeen = true } } }
                else { LoginScreen() }
            }
            .environmentObject(session)
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "ar-u-nu-latn"))
            .font(Palette.font()).tint(Palette.brand)
            // Every page is laid out up to here; the two largest sizes would leave three words on a line.
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
            .overlay { ThemeRevealLayer() }
            .overlay { if session.token != nil && !session.isStaff { CelebrationLayer() } }
            .overlay(alignment: .bottom) { UpdateBanner() }
            .preferredColorScheme(theme.mode.scheme)
            .task { await session.restore() }
            .onOpenURL { url in
                guard url.scheme == "erteqaa", let kind = url.host else { return }
                let id = url.pathComponents.dropFirst().first
                PushCenter.shared.open(kind: kind, id: id)
            }
        }
    }
}

struct AccountRecoveryScreen: View {
    @EnvironmentObject private var session: Session
    @State private var loading = false
    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()
            IslamicLattice(fadeTo: 0.5).ignoresSafeArea()
            VStack(spacing: 16) {
                WelcomeLogo(size: 140)
                Text("لنستعد رحلتك").font(Palette.font(24, bold: true)).foregroundStyle(Palette.ink)
                Text(session.problem ?? "نحتاج اتصالًا بالإنترنت لتحميل بيانات حسابك أول مرة.").font(Palette.font(15)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                PrimaryButton(title: "إعادة المحاولة", icon: "arrow.clockwise", busy: loading) {
                    loading = true
                    Task { defer { loading = false }; do { try await session.refresh() } catch { session.handle(error) } }
                }
                Button("العودة لتسجيل الدخول") { session.logout() }.font(Palette.font(15, bold: true)).foregroundStyle(Palette.brand).frame(minHeight: 44)
            }.frame(maxWidth: 440).padding(24)
        }
    }
}

struct MainTabs: View {
    @EnvironmentObject private var session: Session
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var navigation = AppNavigation()
    @StateObject private var library = LessonLibrary()
    @ObservedObject private var channels = ChannelHub.shared
    @State private var channelPath: [ChannelRoute] = []
    var body: some View {
        TabView(selection: $navigation.selection) {
            NavigationStack { LessonsScreen() }.tabItem { Label("الدروس", systemImage: "book.closed") }.tag(AppNavigation.lessons)
            NavigationStack { QuizzesScreen() }.tabItem { Label("الاختبارات", systemImage: "checkmark.seal") }.tag(AppNavigation.quizzes)
            NavigationStack(path: $channelPath) { ChannelsScreen().channelDestinations() }
                .tabItem { Label("قناتي", systemImage: "bubble.left.and.bubble.right") }
                .badge(channels.unread).tag(AppNavigation.channels)
            NavigationStack { NotificationsScreen() }.tabItem { Label("الإشعارات", systemImage: "bell") }
                .badge(session.unreadCount).tag(AppNavigation.notifications)
            NavigationStack { MoreScreen() }.tabItem { Label("المزيد", systemImage: "square.grid.2x2") }.tag(AppNavigation.account)
        }.environmentObject(navigation).environmentObject(library)
            .task {
                PushCenter.shared.navigation = navigation
                OfflineStore.shared.use(account: session.userID)
                await MotivationCenter.shared.refresh(session)
                await session.refreshUnread()
                await channels.refresh(session)
                guard !session.demo else { return }
                await PushCenter.shared.signedIn()
                await AgendaPoller.poll()
            }
            .task {
                // The list and its badge stay fresh while the app is open.
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 60_000_000_000)
                    if scenePhase == .active { await channels.refresh(session) }
                }
            }
            .onChange(of: channels.requestedChannel) { _, id in
                guard let id else { return }
                channels.requestedChannel = nil
                navigation.selection = AppNavigation.channels
                channelPath = [.chat(id)]
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active, !session.demo else { return }
                Task {
                    do { try await session.refresh() } catch { session.handle(error) }
                    await session.refreshUnread()
                    await channels.refresh(session)
                    await library.flushPending(session)
                    await MotivationCenter.shared.poll(session)
                    await AgendaPoller.poll()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .erteqaaChannelPush)) { _ in Task { await channels.refresh(session) } }
            .onReceive(NotificationCenter.default.publisher(for: .erteqaaNotificationArrived)) { _ in Task { await session.refreshUnread() } }
            .onDisappear { if PushCenter.shared.navigation === navigation { PushCenter.shared.navigation = nil } }
    }
}
