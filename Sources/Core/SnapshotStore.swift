import Foundation
import CryptoKit

/// Account and lesson-list snapshots only, never tokens or exam questions.
/// Hashing the token namespaces each login without storing the bearer in preferences.
enum SnapshotStore {
    private static func key(_ name: String, _ token: String) -> String {
        let digest = SHA256.hash(data: Data(token.utf8)).map { String(format: "%02x", $0) }.joined()
        return "ios.snapshot.\(digest).\(name)"
    }
    static func read(_ name: String, token: String, defaults: UserDefaults = .standard) -> JSON {
        guard let data = defaults.data(forKey: key(name, token)) else { return .null }
        return (try? JSON.decode(data)) ?? .null
    }
    static func save(_ value: JSON, name: String, token: String, defaults: UserDefaults = .standard) {
        guard ["account", "lessons"].contains(name) else { return }
        defaults.set(try? JSONEncoder().encode(value), forKey: key(name, token))
    }
    static func clear(token: String, defaults: UserDefaults = .standard) {
        for name in ["account", "lessons"] { defaults.removeObject(forKey: key(name, token)) }
    }
}
