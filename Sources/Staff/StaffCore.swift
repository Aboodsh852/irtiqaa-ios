import SwiftUI
import AVFoundation

/*
 * The staff workspace (supervisors, program managers, the general admin).
 * Everything is read from the website's own API routes (or /api/staff-app for
 * screens the website renders server-side) and written to the exact routes the
 * dashboard uses, so every permission check is the website's own. The same
 * design as the Android staff app.
 */

/// Routes carry the rows they open; equal rows hash alike by their id.
extension JSON: Hashable {
    func hash(into hasher: inout Hasher) { hasher.combine(self["id"].text) }
}

enum StaffRole: String {
    case supervisor = "SUPERVISOR", manager = "PROGRAM_MANAGER", admin = "SUPER_ADMIN"
    init(_ value: String) { self = StaffRole(rawValue: value) ?? .supervisor }
    var label: String {
        switch self {
        case .supervisor: return "مشرف"
        case .manager: return "مدير برنامج"
        case .admin: return "المدير العام"
        }
    }
    var manages: Bool { self != .supervisor }
    var dashboard: String {
        switch self {
        case .supervisor: return "/dashboard/supervisor"
        case .manager: return "/dashboard/manager"
        case .admin: return "/dashboard/super-admin"
        }
    }
}

/// One choice in a picker; `id` nil means "none" or "all".
struct Choice: Identifiable, Hashable {
    let id: String?
    let name: String
}

struct StaffProgram: Identifiable, Hashable {
    let raw: JSON
    var id: String { raw.id }
    var name: String { raw["name"].text }
    var myRole: String { raw["my_role"].text }
    var managed: Bool { myRole == "PROGRAM_MANAGER" || myRole == "SUPER_ADMIN" }
    var batches: [JSON] { raw["batches"].rows }
    var tracks: [JSON] { raw["tracks"].rows }
    var matns: [JSON] { raw["matns"].rows }
    func batch(_ id: String?) -> JSON? { batches.first { $0.id == id && id != nil } }
    func track(_ id: String?) -> JSON? { tracks.first { $0.id == id && id != nil } }
    func matn(_ id: String?) -> JSON? { matns.first { $0.id == id && id != nil } }
    func tracksFor(_ batchID: String?) -> [JSON] {
        tracks.filter { $0["batch_id"].text.isEmpty || $0["batch_id"].text == (batchID ?? "") }
    }
    var batchChoices: [Choice] { batches.map { Choice(id: $0.id, name: $0["name"].text) } }
    func trackChoices(_ batchID: String?) -> [Choice] { tracksFor(batchID).map { Choice(id: $0.id, name: $0["name"].text) } }
    var matnChoices: [Choice] { matns.map { Choice(id: $0.id, name: $0["name"].text) } }
    var roleLabel: String {
        switch myRole {
        case "PROGRAM_MANAGER": return "مدير"
        case "SUPERVISOR": return "مشرف"
        default: return "إدارة عامة"
        }
    }
}

struct StaffOverview {
    let raw: JSON
    var me: JSON { raw["me"] }
    var meID: String { me.id }
    var fullName: String { me["full_name"].text }
    var email: String { me["email"].text }
    var role: StaffRole { StaffRole(raw["role"].text.nonempty ?? me["role"].text) }
    var mustChangePassword: Bool { me["must_change_password"].flag }
    var programs: [StaffProgram] { raw["programs"].rows.map { StaffProgram(raw: $0) } }
    var managedPrograms: [StaffProgram] { programs.filter { $0.managed || role == .admin } }
    func program(_ id: String?) -> StaffProgram? { programs.first { $0.id == id && id != nil } }
    var voice: Int { raw["counts"]["voice_pending"].int }
    var questions: Int { raw["counts"]["questions_pending"].int }
    var requests: Int { raw["counts"]["retry_pending"].int + raw["counts"]["withdrawal_pending"].int }
    var students: Int { raw["counts"]["students"].int }
    /// Everything waiting for this person; supervisors have no requests to decide.
    var waiting: Int { voice + questions + (role.manages ? requests : 0) }
    var todayLessons: [JSON] { raw["today"]["lessons"].rows }
    var todayQuizzes: [JSON] { raw["today"]["quizzes"].rows }
    var week: [JSON] { raw["week"].rows }
}

enum StaffTab: Int, CaseIterable {
    case home, review, students, content, tools
    var label: String {
        switch self {
        case .home: return "اليوم"
        case .review: return "الوارد"
        case .students: return "الطلاب"
        case .content: return "المحتوى"
        case .tools: return "الأدوات"
        }
    }
    var icon: String {
        switch self {
        case .home: return "sun.max"
        case .review: return "tray.full"
        case .students: return "person.3"
        case .content: return "books.vertical"
        case .tools: return "square.grid.2x2"
        }
    }
}

/// The screens opened on top of a tab.
enum StaffRoute: Hashable {
    case voiceLesson(String), question(JSON), student(String), attendance(String)
    case lesson(String), lessonEdit(JSON?), quiz(String), quizEdit(JSON?), bankEdit(JSON?)
    case program(String), team, messages, chat(String, String), notifications, compose(StaffTarget?), profile
    /// A screen of «الأدوات»: "qc", "rewards", "coupons", "challenges", "weekly", "progress"…
    case tool(String)
}

/// A notification addressed to one student.
struct StaffTarget: Hashable {
    let studentID: String
    let programID: String
    let name: String
}

/// Everything a staff screen shares: the account, its overview, the tab paths,
/// the toast, and every read and write.
@MainActor final class StaffContext: ObservableObject {
    let session: Session
    @Published var overview: StaffOverview?
    @Published var overviewError: String?
    @Published var tab: StaffTab = .home
    @Published var paths: [StaffTab: NavigationPath] = [:]
    @Published var reviewSegment = 0
    @Published var studentsSegment = 0
    @Published var contentSegment = 0
    @Published var toast: String?
    @Published var busy = false
    @Published var unreadAlerts = 0
    /// Handed-in tasks waiting for a decision (/api/mobile/staff-tasks).
    @Published var taskInbox = 0
    /// Bumped after a write so lists reload.
    @Published var revision = 0
    private var cache: [String: JSON] = [:]
    private var toastTask: Task<Void, Never>?

    init(session: Session) {
        self.session = session
        if session.demo { overview = StaffOverview(raw: StaffFixtures.response("/api/staff-app?view=overview")) }
    }
    var role: StaffRole { overview?.role ?? StaffRole(session.user["role"].text) }
    var manages: Bool { role.manages }
    var meID: String { overview?.meID.nonempty ?? session.userID }

    // MARK: Navigation

    func path(_ tab: StaffTab) -> Binding<NavigationPath> {
        Binding(get: { self.paths[tab] ?? NavigationPath() }, set: { self.paths[tab] = $0 })
    }
    func open<Route: Hashable>(_ route: Route) {
        var path = paths[tab] ?? NavigationPath()
        path.append(route)
        paths[tab] = path
    }
    func back() {
        guard var path = paths[tab], !path.isEmpty else { return }
        path.removeLast()
        paths[tab] = path
    }
    func show(_ tab: StaffTab, segment: Int? = nil) {
        paths[tab] = NavigationPath()
        self.tab = tab
        guard let segment else { return }
        switch tab {
        case .review: reviewSegment = segment
        case .students: studentsSegment = segment
        case .content: contentSegment = segment
        default: break
        }
    }
    /// Routes from notifications: "staff/voice", "staff/messages/<id>"…
    func handle(route: String) {
        let parts = route.replacingOccurrences(of: "staff/", with: "").split(separator: "/").map(String.init)
        switch parts.first ?? "" {
        case "voice": show(.review, segment: 0)
        case "questions": show(.review, segment: 1)
        case "requests": show(.review, segment: 2)
        case "students": show(.students, segment: 0)
        case "messages":
            show(.home); open(StaffRoute.messages)
            if parts.count > 1, !parts[1].isEmpty { open(StaffRoute.chat(parts[1], "محادثة")) }
        case "notifications": show(.home); open(StaffRoute.notifications)
        case "channels": show(.home); open(ChannelRoute.list)
        case "tools": show(.tools)
        case "content": show(.content)
        default: show(.home)
        }
    }

    // MARK: Feedback

    func notify(_ text: String) {
        toastTask?.cancel()
        withAnimation(.spring(response: 0.35)) { toast = text }
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { self.toast = nil }
        }
    }
    func changed() { revision += 1 }
    /// Runs a write with a busy flag and turns any failure into a readable sentence.
    func run(_ success: String? = nil, then done: (() -> Void)? = nil, _ block: @escaping () async throws -> Void) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await block()
                if let success { notify(success); Feel.success() }
                done?()
            } catch {
                if error is CancellationError { return }
                notify(staffMessage(error)); Feel.warn()
                if (error as? APIError)?.status == 401 { session.handle(error) }
            }
        }
    }

    // MARK: Reads and writes

    func cached(_ path: String) -> JSON? { cache[path] }
    func invalidate(_ prefixes: String...) {
        for key in Array(cache.keys) where prefixes.contains(where: { key.contains($0) }) { cache[key] = nil }
    }
    func get(_ path: String) async throws -> JSON {
        let value: JSON
        if session.demo { value = StaffFixtures.response(path) }
        else { value = try await session.api.request(path, method: "GET", body: nil) }
        cache[path] = value
        return value
    }
    @discardableResult func send(_ path: String, _ method: String = "POST", _ body: [String: JSON] = [:]) async throws -> JSON {
        if session.demo { return StaffFixtures.write(path, method: method, body: body) }
        return try await session.api.request(path, method: method, body: method == "DELETE" && body.isEmpty ? nil : .object(body))
    }
    func refreshOverview() async {
        do {
            let value = try await get("/api/staff-app?view=overview")
            overview = StaffOverview(raw: value)
            overviewError = nil
        } catch {
            if (error as? APIError)?.status == 401 { session.handle(error); return }
            overviewError = staffMessage(error)
        }
        if let inbox = try? await get("/api/mobile/staff-tasks") { taskInbox = inbox["submissions"].rows.count }
        if let alerts = try? await get("/api/mobile/notifications") {
            unreadAlerts = alerts["notifications"].rows.filter { !$0["is_read"].flag }.count
        }
    }
    func mediaPath(_ key: String) -> String { apiQuery("/api/media", ["key": key]) }

    /// A two-minute signed link that opens a dashboard page on the website already signed in.
    func openWebsite(_ next: String) {
        guard !session.demo else { notify("تُفتح في المتصفح على الجهاز الحقيقي."); return }
        Task {
            do {
                let result = try await session.api.request("/api/mobile/web-handoff", body: ["next": .string(next)])
                if let url = safeURL(result["url"].text) { await UIApplication.shared.open(url) }
            } catch { notify(staffMessage(error)) }
        }
    }

    /// Uploads a picked file to R2 and returns its key. Files above 20 MB go in
    /// parts (the website's multipart routes), so long lesson videos work.
    func upload(_ file: URL, kind: String, progress: @escaping @MainActor (Double) -> Void) async throws -> String {
        if session.demo { progress(1); return "demo/\(kind)/\(file.lastPathComponent)" }
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let name = file.lastPathComponent
        let mime = mimeType(file)
        if size <= 20 * 1024 * 1024 {
            let result = try await session.api.upload("/api/upload", fields: ["kind": kind], file: file, filename: name, mime: mime) { value in
                Task { @MainActor in progress(value * 0.98) }
            }
            progress(1)
            guard let key = result["key"].text.nonempty else { throw APIError.server("upload_failed", 0) }
            return key
        }
        let start = try await session.api.request("/api/upload/multipart/start", body: [
            "filename": .string(name), "kind": .string(kind), "total_size": .number(Double(size)), "mime_type": .string(mime)])
        let uploadID = start["upload_id"].text
        let chunk = max(start["chunk_size"].int, 5 * 1024 * 1024)
        var parts: [JSON] = []
        do {
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            var number = 1, sent = 0
            while true {
                let data = try handle.read(upToCount: chunk) ?? Data()
                if data.isEmpty { break }
                let part = try await session.api.put(apiQuery("/api/upload/multipart/part", ["upload_id": uploadID, "part_number": String(number)]), bytes: data)
                parts.append(.object(["partNumber": .number(Double(number)), "etag": .string(part["etag"].text)]))
                sent += data.count
                progress(min(0.98, Double(sent) / Double(max(size, 1))))
                number += 1
                if data.count < chunk { break }
            }
            let done = try await session.api.request("/api/upload/multipart/complete", body: ["upload_id": .string(uploadID), "parts": .array(parts)])
            progress(1)
            return done["key"].text.nonempty ?? start["r2_key"].text
        } catch {
            _ = try? await session.api.request(apiQuery("/api/upload/multipart/abort", ["upload_id": uploadID]), method: "POST", body: nil)
            throw error
        }
    }
    private func mimeType(_ file: URL) -> String {
        switch file.pathExtension.lowercased() {
        case "mp4", "m4v": return "video/mp4"
        case "mov": return "video/quicktime"
        case "m4a": return "audio/mp4"
        case "mp3": return "audio/mpeg"
        case "wav": return "audio/wav"
        case "aac": return "audio/aac"
        case "pdf": return "application/pdf"
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        default: return "application/octet-stream"
        }
    }
}

/// Readable Arabic for every error code the staff routes return.
func staffMessage(_ error: Error) -> String {
    if let api = error as? APIError {
        if case .explained = api { return api.localizedDescription }
        if let code = api.code {
            if code.containsArabic { return code }
            switch code {
            case "unauthorized", "unauth": return "انتهت جلسة الدخول. سجّل الدخول مجددًا."
            case "forbidden", "forbidden_scope", "forbidden_program", "forbidden_batch", "forbidden_student", "forbidden_track", "http_403":
                return "هذا الإجراء خارج صلاحيات حسابك."
            case "not_found", "http_404": return "لم يعد هذا العنصر موجودًا."
            case "already_reviewed": return "سبق اتخاذ قرار في هذا الطلب."
            case "answer_forbidden": return "لا يملك هذا الحساب صلاحية الإجابة."
            case "rate_limit", "rate_limited": return "انتظر قليلًا قبل الإرسال مجددًا."
            case "missing", "missing_fields", "invalid", "invalid_input", "invalid_fields": return "أكمل الحقول المطلوبة."
            case "email_taken": return "هذا البريد مستخدم لحساب آخر."
            case "wrong_current": return "كلمة المرور الحالية غير صحيحة."
            case "weak_password": return "كلمة المرور يجب ألا تقل عن 8 خانات."
            case "file_too_large": return "الملف أكبر من المسموح."
            case "upload_failed", "complete_failed": return "تعذّر رفع الملف. أعد المحاولة."
            case "emails_already_registered": return "البريد الإلكتروني مسجّل مسبقًا."
            case "invalid_email": return "صيغة البريد الإلكتروني غير صحيحة."
            case "academic_number_taken": return "الرقم الأكاديمي مستخدم أو محجوز لطالب آخر."
            case "invalid_academic_number": return "الرقم الأكاديمي ستة أرقام."
            case "invalid_file_rows": return "راجع الحقول: الاسم ثلاثة أحرف فأكثر، بريد صحيح، كلمة مرور 6 أحرف، تاريخ الميلاد، الجنس، الدولة، واتساب."
            case "batch_required": return "اختر الدفعة."
            case "invalid_batch", "invalid_track", "invalid_quiz_scope", "batch_program_mismatch", "track_program_mismatch":
                return "الدفعة أو المسار لا ينتمي إلى البرنامج."
            case "invalid_supervisor": return "المشرف ليس من فريق هذا البرنامج."
            case "supervisor_has_external_programs": return "هذا المشرف مرتبط ببرنامج لا تديره؛ اطلب من المدير العام حذف حسابه."
            case "invalid_batch_name": return "اسم الدفعة مطلوب (حتى 160 حرفًا)."
            case "invalid_academic_prefix": return "رمز الدفعة رقم من خانة أو خانتين (1–99)."
            case "has_dependents", "in_use": return "لا يمكن الحذف: مرتبط بدروس أو طلاب."
            case "batch_has_enrollments": return "في هذه الدفعة طلاب؛ انقلهم أولًا ثم احذفها."
            case "track_has_enrollments": return "في هذا المسار طلاب؛ انقلهم أولًا ثم احذفه."
            case "invalid_open_at", "invalid_close_at": return "تحقق من موعد الفتح أو الإغلاق."
            case "invalid_quiz_window": return "موعد الإغلاق يجب أن يكون بعد موعد الفتح."
            case "invalid_duration": return "مدة الاختبار غير صالحة."
            case "invalid_pass_score": return "درجة النجاح بين 0 و100."
            case "empty_question_config": return "حدّد عدد الأسئلة من كل مستوى."
            case "question_count_too_large": return "عدد الأسئلة أكبر من المسموح."
            case "question_bank_shortage": return "لا يوجد في بنك الأسئلة عدد كافٍ لهذا التوزيع. قلّل العدد أو أضف أسئلة."
            case "invalid_question_scope": return "المتن أو القسم المختار لا ينتمي إلى البرنامج."
            case "active_quiz_attempts": return "لا يمكن تغيير الاختبار أثناء أداء طلاب له الآن."
            case "general_scope_confirmation_required": return "اختر الدفعة، أو أكّد أن الدرس لجميع الدفعات."
            case "duplicate_section": return "يوجد قسم بهذا الاسم في المتن."
            case "section_has_questions": return "لا يمكن حذفه: أسئلة مرتبطة به. انقلها أولًا."
            case "must_select_program": return "اختر البرنامج أولًا."
            case "already_enrolled": return "الطالب مسجّل في هذا المسار مسبقًا."
            case "invalid_rows": return "عدد الصفوف أكبر من المسموح في مرة واحدة."
            case "invalid_schedule", "schedule_failed": return "راجع الجدولة: تاريخ البدء وأيام الدراسة وساعة الفتح."
            case "same_batch": return "اختر دفعة مصدر غير هذه الدفعة."
            case "invalid_matn", "matn_program_mismatch": return "المتن لا ينتمي إلى البرنامج."
            case "invalid_role": return "الدور غير صالح."
            case "no_questions": return "لا أسئلة صحيحة في الملف."
            case "manual_grades_required": return "أدخل علامة كل معيار يدوي للطلبة المستهدفين، حتى إن كانت صفرًا."
            case "no_eligible_students", "no_failing_students": return "لم يعد هناك طلاب مستحقون للإقصاء وفق النتائج الحالية. أعد الحساب."
            case "invalid_recovery_quiz", "invalid_recovery_quiz_scope": return "اختبار الاستعادة غير جاهز أو لا يتبع هذا النطاق."
            case "weights_must_equal_100": return "يجب أن يكون مجموع أوزان المعايير 100% تمامًا."
            case "tasks_not_linked_to_matn": return "المهام غير مرتبطة بمتن. احذف معيار المهام أو اختر «جميع المواد»."
            case "student_gender_locked": return "جنس الطالب مثبّت ولا يُعدَّل بعد تسجيله."
            default: return api.localizedDescription
            }
        }
        return api.localizedDescription
    }
    if error is URLError { return "تعذّر الاتصال. تحقق من الإنترنت ثم أعد المحاولة." }
    return "حدث خطأ غير متوقع. أعد المحاولة."
}

/// One screen's data: the cached copy first (instant back-navigation), then a fresh one.
@MainActor final class StaffLoad: ObservableObject {
    @Published var value: JSON = .null
    @Published var error: String?
    @Published var loading = false
    private var generation = 0
    func load(_ path: String, _ staff: StaffContext) async {
        generation += 1
        let run = generation
        if !value.exists, let cached = staff.cached(path) { value = cached }
        loading = true
        defer { if run == generation { loading = false } }
        do {
            let fresh = try await staff.get(path)
            guard run == generation else { return }
            value = fresh; error = nil
        } catch {
            guard run == generation, !(error is CancellationError), (error as? URLError)?.code != .cancelled else { return }
            self.error = staffMessage(error)
            if (error as? APIError)?.status == 401 { staff.session.handle(error) }
        }
    }
}

// MARK: - The voice player

/// One player for the review screens, so only one recording ever plays.
/// Recordings are private media fetched with the session token.
@MainActor final class StaffVoicePlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var current: String?
    @Published private(set) var playing = false
    @Published private(set) var loading = false
    @Published private(set) var failed: String?
    @Published var position: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var speed: Float = UserDefaults.standard.object(forKey: "staff.voice.speed") as? Float ?? 1
    /// Bumped when a recording plays to its end.
    @Published private(set) var endedCount = 0
    private var player: AVAudioPlayer?
    private var timer: Timer?

    func play(_ id: String, key: String, staff: StaffContext) {
        if current == id, failed != id, let player {
            if player.isPlaying { player.pause(); playing = false }
            else { if player.currentTime >= player.duration - 0.05 { player.currentTime = 0 }; player.play(); playing = true }
            return
        }
        stop()
        current = id; failed = nil; loading = true
        Task {
            do {
                let bytes: Data
                if staff.session.demo { bytes = StaffFixtures.tone() }
                else { bytes = try await staff.session.api.download(staff.mediaPath(key)) }
                guard current == id else { return }
                try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
                try AVAudioSession.sharedInstance().setActive(true)
                let audio = try AVAudioPlayer(data: bytes)
                audio.delegate = self
                audio.enableRate = true
                audio.rate = speed
                player = audio
                duration = audio.duration
                loading = false
                audio.play(); playing = true
                timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                    Task { @MainActor in
                        guard let self, let player = self.player else { return }
                        self.position = player.currentTime
                    }
                }
            } catch {
                guard current == id else { return }
                loading = false; playing = false; failed = id
            }
        }
    }
    func seek(_ time: TimeInterval) { player?.currentTime = max(0, min(time, duration)); position = player?.currentTime ?? 0 }
    func skip(_ delta: TimeInterval) { seek((player?.currentTime ?? 0) + delta) }
    func cycleSpeed() {
        speed = speed == 1 ? 1.25 : speed == 1.25 ? 1.5 : speed == 1.5 ? 2 : 1
        player?.rate = speed
        UserDefaults.standard.set(speed, forKey: "staff.voice.speed")
    }
    func stop() {
        player?.stop(); player = nil; timer?.invalidate(); timer = nil
        playing = false; loading = false; current = nil; position = 0; duration = 0
    }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.playing = false
            self.position = self.duration
            self.endedCount += 1
        }
    }
}

// MARK: - Time

/// The platform clock (Jordan, UTC+3), the same as the website and the Android app.
let staffZone = TimeZone(secondsFromGMT: 3 * 3600) ?? .current

/// A date in the platform's time, e.g. «الأحد 5 نوفمبر».
func platformDate(_ seconds: Double, _ format: String = "EEEE d MMMM، h:mm a") -> String {
    guard seconds > 0 else { return "" }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "ar-u-nu-latn")
    formatter.timeZone = staffZone
    formatter.dateFormat = format
    return formatter.string(from: Date(timeIntervalSince1970: seconds))
}

/// «الآن»، «قبل 5 دقائق»، «أمس»…
func relativeTime(_ seconds: Double) -> String {
    guard seconds > 0 else { return "" }
    let delta = Date().timeIntervalSince1970 - seconds
    if delta < 60 { return "الآن" }
    if delta < 3600 { let n = Int(delta / 60); return "قبل " + arabicCount(n, one: "دقيقة", two: "دقيقتين", few: "دقائق", many: "دقيقة") }
    if delta < 86_400 { let n = Int(delta / 3600); return "قبل " + arabicCount(n, one: "ساعة", two: "ساعتين", few: "ساعات", many: "ساعة") }
    if delta < 172_800 { return "أمس" }
    if delta < 7 * 86_400 { let n = Int(delta / 86_400); return "قبل " + arabicCount(n, one: "يوم", two: "يومين", few: "أيام", many: "يومًا") }
    return platformDate(seconds, "d MMMM")
}

func studentCount(_ n: Int) -> String { arabicCount(n, one: "طالب واحد", two: "طالبان", few: "طلاب", many: "طالبًا") }

/// True when every word of the query appears in one of the fields.
func matchesSearch(_ query: String, _ fields: String?...) -> Bool {
    let words = query.lowercased().split(separator: " ").map(String.init)
    guard !words.isEmpty else { return true }
    let haystack = fields.compactMap { $0?.lowercased() }.joined(separator: " ")
    return words.allSatisfy { haystack.contains($0) }
}

func clock(_ seconds: TimeInterval) -> String {
    let total = Int(max(0, seconds))
    return "\(total / 60):" + String(format: "%02d", total % 60)
}

extension Optional where Wrapped == String {
    /// A nullable JSON value: the string, or null.
    var json: JSON { if let value = self, !value.isEmpty { return .string(value) }; return .null }
}
