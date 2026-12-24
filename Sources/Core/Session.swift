import SwiftUI

@MainActor final class Session: ObservableObject {
    @Published private(set) var token: String?
    @Published var account: JSON = .null
    @Published var starting = true
    @Published var problem: String?
    @Published var busy = false
    @Published var unreadCount = 0
    var api: API { API(token: token) }
    var user: JSON { account["user"] }
    var userID: String { user.id }
    /// Managers and supervisors get the staff workspace; students the learning tabs.
    var isStaff: Bool { ["SUPER_ADMIN", "PROGRAM_MANAGER", "SUPERVISOR"].contains(user["role"].text) }
    var demo: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--ui-fixtures")
        #else
        false
        #endif
    }
    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-login") { token = nil; return }
        #endif
        token = SecureSession.read()
        if let token { account = SnapshotStore.read("account", token: token) }
    }
    func restore() async {
        defer { starting = false }
        if demo {
            token = "ui-fixture"
            account = ProcessInfo.processInfo.arguments.contains("--ui-staff") ? StaffFixtures.account : Fixtures.account
            return
        }
        guard token != nil else { return }
        do { try await refresh() }
        catch { handle(error) }
    }
    func refresh() async throws {
        let owner = token
        let client = api
        let profile: JSON
        do { profile = try await client.request("/api/mobile/me") }
        catch { guard token == owner else { throw APIError.sessionChanged }; throw error }
        guard token == owner else { throw APIError.sessionChanged }
        var value = profile
        if value["programs"].rows.isEmpty {
            if let home = try? await client.request("/api/mobile/home") { value = home }
        }
        guard token == owner else { throw APIError.sessionChanged }
        account = value
        if let owner {
            SnapshotStore.save(value, name: "account", token: owner)
            AccountVault.shared.upsert(token: owner, user: value["user"])
        }
        problem = nil
    }
    func login(email: String, password: String) async {
        guard !busy else { return }
        busy = true; problem = nil
        defer { busy = false }
        do {
            let value = try await API().request("/api/mobile/auth/login", body: [
                "email": .string(email.trimmingCharacters(in: .whitespacesAndNewlines)),
                "password": .string(password), "platform": .string("ios-native"),
                "app_version": .string(API.appVersion), "capabilities": .array([.string("staff_workspace")])])
            guard let saved = value["token"].text.nonempty else { throw APIError.invalidResponse }
            try SecureSession.save(saved)
            token = saved; account = .object(["user": value["user"]])
            try await refresh()
        } catch { handle(error) }
    }
    func logout() {
        let old = api
        if let token { SnapshotStore.clear(token: token); AccountVault.shared.remove(token: token) }
        MotivationCenter.shared.clear()
        token = nil; account = .null; problem = nil; unreadCount = 0
        SecureSession.clear()
        PushCenter.shared.signedOut()
        ChatStores.clear(); ChannelHub.shared.signedOut()
        URLCache.shared.removeAllCachedResponses()
        Task { _ = try? await old.request("/api/mobile/auth/logout", body: [:]) }
    }
    /// Another account saved on this phone takes over at once (AccountVault).
    func switchTo(_ saved: SavedAccount) {
        guard saved.token != token, !demo else { return }
        PushCenter.shared.signedOut()
        ChatStores.clear(); ChannelHub.shared.signedOut(); MotivationCenter.shared.clear()
        try? SecureSession.save(saved.token)
        token = saved.token
        let snapshot = SnapshotStore.read("account", token: saved.token)
        account = snapshot.exists ? snapshot : .object(["user": .object(["id": .string(saved.userID), "full_name": .string(saved.name),
                                                                         "email": .string(saved.email), "role": .string(saved.role)])])
        problem = nil; unreadCount = 0
        Task { do { try await refresh() } catch { handle(error) } }
    }
    /// Opens the sign-in for one more account; the current one stays saved.
    func addAnotherAccount() {
        guard !demo else { return }
        PushCenter.shared.signedOut()
        ChatStores.clear(); ChannelHub.shared.signedOut(); MotivationCenter.shared.clear()
        token = nil; account = .null; problem = nil; unreadCount = 0
        SecureSession.clear()
    }
    func refreshUnread() async {
        let owner = token
        let value = demo ? Fixtures.response("/api/mobile/notifications") : try? await api.request("/api/mobile/notifications")
        guard owner == token, let value else { return }
        unreadCount = value["notifications"].rows.filter { !$0["is_read"].flag }.count
        if !demo { PushCenter.shared.setBadge(unreadCount) }
    }
    func handle(_ error: Error) {
        if error is CancellationError || (error as? URLError)?.code == .cancelled { return }
        if case APIError.sessionChanged = error { return }
        if case APIError.server(let code, let status) = error,
           (status == 401 && code != "invalid_credentials") || code == "account_not_active" {
            if let token { SnapshotStore.clear(token: token) }
            token = nil; account = .null; SecureSession.clear()
            PushCenter.shared.signedOut()
            ChatStores.clear(); ChannelHub.shared.signedOut()
        }
        problem = error.localizedDescription
    }
}

/// View-owned loader. Cancellation and the session identity prevent cross-account responses.
@MainActor final class Resource: ObservableObject {
    @Published var value: JSON = .null
    @Published var loading = false
    @Published var busy = false
    @Published var error: String?
    @Published var notice: String?
    private var generation = 0
    func load(_ session: Session, path: String) async {
        generation += 1
        let run = generation, owner = session.token
        loading = true; error = nil
        defer { if generation == run { loading = false } }
        do {
            let result: JSON
            if session.demo { result = Fixtures.response(path) }
            else { result = try await session.api.request(path) }
            try Task.checkCancellation()
            guard session.token == owner, generation == run else { return }
            value = result
        } catch {
            if session.token == owner && generation == run && !(error is CancellationError) && (error as? URLError)?.code != .cancelled {
                self.error = error.localizedDescription
                if case APIError.server(_, let status) = error, status == 401 || status == 403 { session.handle(error) }
            }
        }
    }
    @discardableResult func perform(_ session: Session, path: String = "/api/mobile/student", body: [String: JSON], success: String = "تم الحفظ") async -> JSON? {
        #if DEBUG
        // The sample quiz can be taken from start to finish; every other sample write stays silent.
        if session.demo, ["quiz_start", "quiz_submit"].contains(body["action"]?.text ?? "") { return Fixtures.write(path, body) }
        #endif
        guard !busy, !session.demo else { return nil }
        let owner = session.token
        busy = true; error = nil; notice = nil
        defer { busy = false }
        do {
            let result = try await session.api.request(path, body: body)
            guard session.token == owner else { return nil }
            notice = success
            return result
        } catch {
            guard session.token == owner else { return nil }
            self.error = error.localizedDescription
            if case APIError.server(_, let status) = error, status == 401 || status == 403 { session.handle(error) }
            return nil
        }
    }
}

struct QuizDraft: Codable, Equatable {
    var answers: [String: String] = [:]
    var bookmarks: Set<String> = []
    var submissionID = "qa_" + UUID().uuidString
    static func key(user: String, quiz: String, set: String, attempt: Int) -> String {
        "ios.quiz." + [user, quiz, set, String(attempt)].map { Data($0.utf8).base64EncodedString() }.joined(separator: ".")
    }
    static func read(_ key: String, defaults: UserDefaults = .standard) -> QuizDraft {
        guard let data = defaults.data(forKey: key), let draft = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return draft
    }
    func save(_ key: String, defaults: UserDefaults = .standard) { defaults.set(try? JSONEncoder().encode(self), forKey: key) }
    static func clear(_ key: String) { UserDefaults.standard.removeObject(forKey: key) }
}
