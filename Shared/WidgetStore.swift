import Foundation
import WidgetKit

/// What the home-screen widget shows, shared between the app and the widget
/// through the app group. Nothing of a student is kept after sign-out.
struct WidgetSnapshot: Codable, Equatable {
    var loggedIn: Bool
    var label: String
    var title: String
    var lessonID: String?
    var nextTitle: String?
    var nextID: String?
    var pending: Int
    var todayPending: Int
    var quizzes: Int
    var updatedAt: Date

    static let signedOut = WidgetSnapshot(loggedIn: false, label: "الارتقاء", title: "سجّل الدخول لعرض دروسك",
                                          lessonID: nil, nextTitle: nil, nextID: nil, pending: 0, todayPending: 0, quizzes: 0, updatedAt: Date())
    static let preview = WidgetSnapshot(loggedIn: true, label: "درس اليوم", title: "العلم والعمل: بداية الأثر",
                                        lessonID: nil, nextTitle: "آداب طالب العلم", nextID: nil, pending: 3, todayPending: 1, quizzes: 1, updatedAt: Date())
}

enum WidgetStore {
    static let group = "group.org.alerteqaa.student"
    private static let key = "widget.snapshot"
    private static var defaults: UserDefaults { UserDefaults(suiteName: group) ?? .standard }

    static func read() -> WidgetSnapshot {
        guard let data = defaults.data(forKey: key), let value = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else { return .signedOut }
        return value
    }
    static func save(_ snapshot: WidgetSnapshot) {
        let current = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) }
        var stored = snapshot
        // Only a real change reloads the widget, which iOS budgets.
        if let current { var same = current; same.updatedAt = snapshot.updatedAt; if same == snapshot { return } }
        stored.updatedAt = Date()
        defaults.set(try? JSONEncoder().encode(stored), forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
