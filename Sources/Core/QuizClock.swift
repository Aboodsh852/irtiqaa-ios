import Foundation

enum QuizClock {
    static func remaining(start: TimeInterval, duration: TimeInterval, close: TimeInterval, ignoresClose: Bool, now: TimeInterval) -> Int {
        let deadline = close > 0 && !ignoresClose ? min(start + duration, close) : start + duration
        return max(0, Int(deadline - now))
    }
}
