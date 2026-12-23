import Foundation
import Security

/// The accounts signed in on this phone (Accounts.kt), so a person with a
/// student and a staff account, or a parent with two children, switches with
/// one tap. Tokens stay in the Keychain, on this device only.
struct SavedAccount: Codable, Identifiable, Hashable {
    let token: String
    var userID: String
    var name: String
    var email: String
    var role: String
    var id: String { token.suffix(24).description }
}

@MainActor final class AccountVault: ObservableObject {
    static let shared = AccountVault()
    @Published private(set) var accounts: [SavedAccount] = []
    private static let service = "org.alerteqaa.student.accounts"
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "accounts"]
    }

    private init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-fixtures") {
            accounts = [SavedAccount(token: "ui-fixture", userID: "ui-student", name: "طالب ارتقاء", email: "preview@example.invalid", role: "STUDENT"),
                        SavedAccount(token: "ui-fixture-2", userID: "ui-manager", name: "خالد المشرف", email: "staff@example.invalid", role: "PROGRAM_MANAGER")]
            return
        }
        #endif
        accounts = Self.read()
    }

    func upsert(token: String, user: JSON) {
        var entry = SavedAccount(token: token, userID: user.id, name: user["full_name"].text, email: user["email"].text, role: user["role"].text)
        if let index = accounts.firstIndex(where: { $0.token == token || (!entry.userID.isEmpty && $0.userID == entry.userID) }) {
            if entry.name.isEmpty { entry.name = accounts[index].name }
            accounts[index] = entry
        } else {
            accounts.append(entry)
        }
        save()
    }
    func remove(_ account: SavedAccount) { accounts.removeAll { $0.token == account.token }; save() }
    func remove(token: String) { accounts.removeAll { $0.token == token }; save() }

    private func save() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-fixtures") { return }
        #endif
        SecItemDelete(Self.query as CFDictionary)
        guard !accounts.isEmpty, let data = try? JSONEncoder().encode(accounts) else { return }
        var q = Self.query
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
    private static func read() -> [SavedAccount] {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return [] }
        return (try? JSONDecoder().decode([SavedAccount].self, from: data)) ?? []
    }
}
