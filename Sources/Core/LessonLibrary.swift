import SwiftUI

enum LessonFilter: String, CaseIterable { case all = "الكل", available = "متاحة الآن", active = "قيد الإنجاز", complete = "مكتملة" }
/// How the list is arranged; always time first, then grouped on request.
enum LessonOrder: String, CaseIterable { case time = "حسب الوقت", program = "حسب البرنامج", matn = "حسب المتن" }
enum LessonStage: String, CaseIterable { case media, reading, voice, exercise, questions, finish }
struct LessonStep: Identifiable {
    let id: LessonStage, title: String, icon: String, key: String
    var required: Bool { !key.isEmpty }
}
/// A lesson file counts as read once most of its pages were opened (all of a short one).
let readThreshold = 0.8
func readEnough(seen: Int, pages: Int) -> Bool {
    pages > 0 && (pages <= 3 ? seen >= pages : Double(seen) / Double(pages) >= readThreshold)
}

struct LessonGroup: Identifiable { let title: String, rows: [JSON]; var id: String { title } }

enum LessonLogic {
    static func ordered(_ rows: [JSON]) -> [JSON] {
        rows.enumerated().sorted {
            let a = $0.element["open_at"].exists ? $0.element["open_at"].double : -Double.greatestFiniteMagnitude
            let b = $1.element["open_at"].exists ? $1.element["open_at"].double : -Double.greatestFiniteMagnitude
            return a == b ? $0.offset < $1.offset : a < b
        }.map(\.element)
    }
    static func available(_ row: JSON, now: TimeInterval = Date().timeIntervalSince1970) -> Bool {
        !row["open_at"].exists || row["open_at"].double <= now
    }
    static func next(_ rows: [JSON], after id: String? = nil, now: TimeInterval = Date().timeIntervalSince1970) -> JSON? {
        let available = ordered(rows).filter { self.available($0, now: now) }
        let candidates: ArraySlice<JSON>
        if let id {
            guard let index = available.firstIndex(where: { $0.id == id }) else { return nil }
            candidates = available.dropFirst(index + 1)
        } else { candidates = available[...] }
        return candidates.first { !$0["completed_at"].exists }
    }
    /// The lesson the student last opened while it is unfinished, otherwise the oldest unfinished one.
    static func resume(_ rows: [JSON], lastOpened: String?, now: TimeInterval = Date().timeIntervalSince1970) -> JSON? {
        if let lastOpened, let row = rows.first(where: { $0.id == lastOpened }), available(row, now: now), !row["completed_at"].exists { return row }
        return next(rows, now: now)
    }
    static func summarySteps(_ row: JSON) -> [(String, String, Bool)] {
        var steps: [(String, String, Bool)] = []
        if row["has_media"].flag { steps.append(("مشاهدة", "play.circle", row["video_done"].flag)) }
        if row["has_reading"].flag { steps.append(("ملحق", "book", row["pdf_done"].flag)) }
        if row["has_audio_question"].flag { steps.append(("تسميع", "mic", row["audio_done"].flag)) }
        if !row["quiz_id"].text.isEmpty { steps.append(("تمرين", "checkmark.seal", row["quiz_done"].flag)) }
        return steps
    }
    /// A recitation was sent and the supervisor has not reviewed it yet.
    static func awaitingReview(_ row: JSON) -> Bool { row["audio_done"].flag && !row["audio_reviewed_at"].exists }
    static func steps(_ detail: JSON) -> [LessonStep] {
        let lesson = detail["lesson"]
        var result: [LessonStep] = []
        if ["video_src", "video_url", "audio_src"].contains(where: { !lesson[$0].text.isEmpty }) { result.append(LessonStep(id: .media, title: "مشاهدة", icon: "play.rectangle", key: "video_done")) }
        if !lesson["pdf_src"].text.isEmpty || !lesson["image_srcs"].rows.isEmpty { result.append(LessonStep(id: .reading, title: "ملحق", icon: "book", key: "pdf_done")) }
        if !lesson["audio_question"].text.isEmpty { result.append(LessonStep(id: .voice, title: "تسميع", icon: "mic", key: "audio_done")) }
        if detail["inline_quiz"].exists { result.append(LessonStep(id: .exercise, title: "تمرين", icon: "square.and.pencil", key: "quiz_done")) }
        result.append(LessonStep(id: .questions, title: "اسأل", icon: "bubble.left.and.bubble.right", key: ""))
        result.append(LessonStep(id: .finish, title: "الخلاصة", icon: "flag.checkered", key: ""))
        return result
    }
    static func firstRemaining(_ detail: JSON) -> LessonStage { steps(detail).first { $0.required && !detail["progress"][$0.key].flag }?.id ?? .finish }
    static func filtered(_ rows: [JSON], filter: LessonFilter, program: String? = nil, search: String = "", now: TimeInterval = Date().timeIntervalSince1970) -> [JSON] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return ordered(rows).filter { row in
            let done = row["completed_at"].exists
            let shown: Bool
            switch filter {
            case .all: shown = true
            case .available: shown = available(row, now: now)
            case .active: shown = !done
            case .complete: shown = done
            }
            return shown && (program == nil || row["program_name"].text == program) &&
                (query.isEmpty || ["title", "description", "matn_name", "program_name"].contains { row[$0].text.localizedCaseInsensitiveContains(query) })
        }
    }
    /// Groups in first-appearance order; within a group lessons stay in time order.
    static func grouped(_ rows: [JSON], by order: LessonOrder) -> [LessonGroup] {
        guard order != .time else { return [LessonGroup(title: "", rows: rows)] }
        var titles: [String] = [], groups: [String: [JSON]] = [:]
        for row in rows {
            let key = order == .program ? row["program_name"].text : (row["matn_name"].text.nonempty ?? row["program_name"].text)
            if groups[key] == nil { titles.append(key) }
            groups[key, default: []].append(row)
        }
        return titles.map { LessonGroup(title: $0, rows: groups[$0] ?? []) }
    }
}

/// Lesson steps finished while offline, kept per student until the server has
/// confirmed them. Only steps the student may set directly are queued; voice
/// answers and exercises still need the server at the moment they are sent.
enum PendingSteps {
    static let queueable: Set<String> = ["video_done", "pdf_done"]
    private static func key(_ student: String) -> String { "ios.pending." + Data(student.utf8).base64EncodedString() }
    static func all(_ student: String, defaults: UserDefaults = .standard) -> [(lesson: String, field: String)] {
        (defaults.stringArray(forKey: key(student)) ?? []).sorted().compactMap { entry in
            let parts = entry.split(separator: "|", maxSplits: 1).map(String.init)
            return parts.count == 2 ? (parts[0], parts[1]) : nil
        }
    }
    static func add(_ student: String, lesson: String, field: String, defaults: UserDefaults = .standard) {
        guard queueable.contains(field) else { return }
        var values = Set(defaults.stringArray(forKey: key(student)) ?? [])
        values.insert("\(lesson)|\(field)")
        defaults.set(Array(values), forKey: key(student))
    }
    static func remove(_ student: String, lesson: String, field: String, defaults: UserDefaults = .standard) {
        var values = Set(defaults.stringArray(forKey: key(student)) ?? [])
        values.remove("\(lesson)|\(field)")
        defaults.set(Array(values), forKey: key(student))
    }
}

/// The lesson last opened by each student, for «تابع من حيث توقفت».
enum ResumeStore {
    private static func key(_ student: String) -> String { "ios.resume." + Data(student.utf8).base64EncodedString() }
    static func lastOpened(_ student: String) -> String? { UserDefaults.standard.string(forKey: key(student)) }
    static func opened(_ lesson: String, by student: String) { UserDefaults.standard.set(lesson, forKey: key(student)) }
}

/// A lesson that was completed in this sitting, for the short celebration on its summary.
struct Celebration: Equatable { let lessonID: String }

@MainActor final class LessonLibrary: ObservableObject {
    @Published var lessons: [JSON] = []
    @Published var loading = false
    @Published var cached = false
    @Published var error: String?
    @Published var celebration: Celebration?
    /// Steps saved on the phone that still wait for the connection.
    @Published var pendingCount = 0
    private var revision = 0
    func apply(_ progress: JSON, to id: String) {
        guard progress.exists else { return }
        // The server says when this very request completed the lesson: celebrate once.
        if progress["just_completed"].flag { celebration = Celebration(lessonID: id) }
        revision += 1
        lessons = lessons.map { row in
            guard row.id == id else { return row }
            return ["video_done", "pdf_done", "audio_done", "quiz_done", "completed_at", "audio_reviewed_at"].reduce(row) { $0.setting($1, progress[$1]) }
        }
    }
    /// Sets one step on the list without touching the rest of its progress.
    func mark(_ field: String, on id: String) {
        revision += 1
        lessons = lessons.map { $0.id == id ? $0.setting(field, .bool(true)) : $0 }
    }
    func load(_ session: Session) async {
        guard !loading else { return }
        loading = true; error = nil
        let owner = session.token
        defer { loading = false }
        if session.demo { if lessons.isEmpty { lessons = Fixtures.lessons["lessons"].rows }; return }
        if lessons.isEmpty, let owner {
            let saved = SnapshotStore.read("lessons", token: owner)
            if saved.exists { lessons = saved.rows; cached = true }
        }
        await flushPending(session)
        let startedRevision = revision
        do {
            var cursor: Int? = 0, visited = Set<Int>(), rows: [JSON] = [], ids = Set<String>()
            while let next = cursor, visited.insert(next).inserted, visited.count <= 100 {
                let page = try await session.api.request("/api/mobile/lessons?limit=50&cursor=\(next)")
                try Task.checkCancellation()
                guard session.token == owner, revision == startedRevision else { return }
                rows += page["lessons"].rows.filter { ids.insert($0.id).inserted }
                lessons = rows; cached = false
                cursor = page["next_cursor"].exists ? page["next_cursor"].int : nil
            }
            if let owner { SnapshotStore.save(.array(rows), name: "lessons", token: owner) }
            overlayPending(session.userID)
        } catch {
            guard owner == session.token, !(error is CancellationError), (error as? URLError)?.code != .cancelled else { return }
            self.error = error.localizedDescription; session.handle(error)
        }
    }
    /// Marks a step done. Without a connection it is kept on the phone and sent later.
    /// Returns the server's progress, or the local one when queued; nil on a real refusal.
    func complete(_ session: Session, lesson id: String, field: String) async -> (progress: JSON, queued: Bool)? {
        if session.demo { return (JSON.object([field: .bool(true)]), false) }
        let owner = session.token
        do {
            let result = try await session.api.request("/api/mobile/student", body: ["action": .string("lesson_progress"), "lesson_id": .string(id), field: .bool(true)])
            guard session.token == owner else { return nil }
            PendingSteps.remove(session.userID, lesson: id, field: field)
            let progress = result["progress"]
            apply(progress, to: id)
            return (progress, false)
        } catch let error as URLError where PendingSteps.queueable.contains(field) && error.code != .cancelled {
            PendingSteps.add(session.userID, lesson: id, field: field)
            pendingCount = PendingSteps.all(session.userID).count
            mark(field, on: id)
            return (JSON.object([field: .bool(true)]), true)
        } catch {
            if case APIError.server(_, let status) = error, status == 401 || status == 403 { session.handle(error) }
            return nil
        }
    }
    /// Sends the steps saved while offline; each one leaves the queue only once the server has it.
    func flushPending(_ session: Session) async {
        guard !session.demo, !session.userID.isEmpty else { return }
        for item in PendingSteps.all(session.userID) {
            let owner = session.token
            guard let result = try? await session.api.request("/api/mobile/student", body: ["action": .string("lesson_progress"), "lesson_id": .string(item.lesson), item.field: .bool(true)]),
                  session.token == owner else { break }
            PendingSteps.remove(session.userID, lesson: item.lesson, field: item.field)
            apply(result["progress"], to: item.lesson)
        }
        pendingCount = PendingSteps.all(session.userID).count
    }
    private func overlayPending(_ student: String) {
        for item in PendingSteps.all(student) { mark(item.field, on: item.lesson) }
        pendingCount = PendingSteps.all(student).count
    }
}
