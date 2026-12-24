import SwiftUI

/// «الطلاب»: my students (with join requests) and lesson attendance.
struct StaffStudentsScreen: View {
    @EnvironmentObject private var staff: StaffContext
    var body: some View {
        VStack(spacing: 0) {
            StaffHeader(title: "الطلاب", subtitle: staff.overview.map { studentCount($0.students) }) { StaffHeaderActions() }
            SegmentBar(items: [Segment(title: "طلابي"), Segment(title: "الحضور")], selected: staff.studentsSegment) { staff.studentsSegment = $0 }
            if staff.studentsSegment == 0 { StudentsList() } else { AttendanceList() }
        }
    }
}

private let inactiveSeconds: Double = 7 * 86_400

private struct StudentsList: View {
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    @State private var query = ""
    @State private var filter = "all"
    @State private var program: String?
    @State private var track: String?
    @State private var deciding: JSON?
    @State private var picked: Set<String> = []
    @State private var bulk = false
    private let path = "/api/staff-app?view=students"
    var body: some View {
        let now = Date().timeIntervalSince1970
        let all = load.value["students"].rows
        let pending = all.filter { $0["enrollment_status"].text == "PENDING" }.count
        let shown = all.filter { s in
            let status = s["enrollment_status"].text.nonempty ?? "APPROVED"
            let last = s["last_active"].double
            let keep: Bool
            switch filter {
            case "pending": keep = status == "PENDING"
            case "inactive": keep = status == "APPROVED" && (last == 0 || now - last > inactiveSeconds)
            case "unassigned": keep = status == "APPROVED" && s["supervisor_id"].text.isEmpty
            case "rejected": keep = status == "REJECTED"
            case "accounts": keep = !["", "ACTIVE"].contains(s["user_status"].text)
            default: keep = status != "REJECTED"
            }
            return keep && (program == nil || s["program_id"].text == program) && (track == nil || s["track_id"].text == track)
                && matchesSearch(query, s["full_name"].text, s["academic_number"].text, s["whatsapp"].text, s["email"].text, s["batch_name"].text, s["track_name"].text)
        }
        VStack(spacing: 0) {
            SearchField(text: $query, prompt: "اسم أو رقم أكاديمي أو هاتف…")
            ChipRow {
                StaffChip(title: "الكل", selected: filter == "all") { filter = "all" }
                if staff.manages && pending > 0 { StaffChip(title: "طلبات انضمام (\(pending))", selected: filter == "pending") { filter = "pending" } }
                StaffChip(title: "غير نشطين", selected: filter == "inactive") { filter = "inactive" }
                if staff.manages { StaffChip(title: "بلا مشرف", selected: filter == "unassigned") { filter = "unassigned" } }
                if staff.manages { StaffChip(title: "مرفوضون", selected: filter == "rejected") { filter = "rejected" } }
                let inactiveAccounts = all.filter { !["", "ACTIVE"].contains($0["user_status"].text) }.count
                if staff.role == .admin && inactiveAccounts > 0 { StaffChip(title: "حسابات غير نشطة (\(inactiveAccounts))", selected: filter == "accounts") { filter = "accounts" } }
                if let programs = staff.overview?.programs, programs.count > 1 {
                    ForEach(programs) { p in StaffChip(title: p.name, selected: program == p.id) { program = program == p.id ? nil : p.id } }
                }
            }
            let tracks = trackChoices(all)
            if tracks.count > 1 {
                ChipRow {
                    StaffChip(title: "كل المسارات", selected: track == nil) { track = nil }
                    ForEach(Array(tracks.enumerated()), id: \.offset) { _, t in
                        StaffChip(title: "\(t.1) (\(t.2))", selected: track == t.0) { track = track == t.0 ? nil : t.0 }
                    }
                }
            }
            StaffScroll(refresh: { await load.load(path, staff) }) {
                LoadView(load: load, retry: { Task { await load.load(path, staff) } }) { _ in
                    if staff.manages && filter == "all" && query.isEmpty { StudentsStatsCard(all: all) }
                    if !shown.isEmpty { Text(studentCount(shown.count)).font(Palette.font(13)).foregroundStyle(Palette.muted).padding(.horizontal, 6) }
                    if shown.isEmpty {
                        StaffEmpty(title: query.isEmpty ? "لا طلاب هنا" : "لا نتائج",
                                   subtitle: query.isEmpty ? "سيظهر الطلاب هنا عند تسجيلهم." : "جرّب جزءًا من الاسم أو الرقم الأكاديمي.", icon: "person.3")
                    }
                    let selecting = filter == "pending" && staff.manages && shown.count > 1
                    if selecting { bulkBar(shown) }
                    ForEach(shown, id: \.["enrollment_id"].text) { student in
                        let id = student["enrollment_id"].text
                        HStack(spacing: 6) {
                            if selecting {
                                Button { if picked.contains(id) { picked.remove(id) } else { picked.insert(id) } } label: {
                                    Image(systemName: picked.contains(id) ? "checkmark.circle.fill" : "circle").font(.system(size: 22))
                                        .foregroundStyle(picked.contains(id) ? Palette.greenDeep : Palette.muted).frame(width: 40, height: 44)
                                }.buttonStyle(.plain).accessibilityLabel("تحديد \(student["full_name"].text)").accessibilityAddTraits(picked.contains(id) ? .isSelected : [])
                            }
                            StudentRow(student: student, now: now, onDecide: { deciding = student })
                        }
                    }
                }
            }
        }
        .task(id: staff.revision) { await load.load(path, staff) }
        .onChange(of: filter) { _, _ in picked = [] }
        .sheet(isPresented: $bulk) {
            BulkDecisionSheet(selected: all.filter { picked.contains($0["enrollment_id"].text) }, supervisors: load.value["supervisors"].rows) { picked = [] }
                .environmentObject(staff)
        }
        .sheet(item: $deciding) { student in
            EnrollmentDecisionSheet(student: student,
                                    supervisors: load.value["supervisors"].rows.filter { $0["program_id"].text == student["program_id"].text })
                .environmentObject(staff)
        }
    }
    private func bulkBar(_ shown: [JSON]) -> some View {
        let ids = Set(shown.map { $0["enrollment_id"].text })
        let all = !ids.isEmpty && ids.isSubset(of: picked)
        return HStack(spacing: 10) {
            Button(all ? "إلغاء التحديد" : "تحديد الكل") { picked = all ? [] : ids }.font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand)
            Spacer()
            if !picked.isEmpty {
                Button { bulk = true } label: {
                    Text("اتخاذ القرار (\(picked.count))").font(Palette.font(14, bold: true)).foregroundStyle(.white)
                        .padding(.horizontal, 16).frame(minHeight: 44).background(Palette.brand, in: Capsule())
                }.buttonStyle(PressStyle()).accessibilityIdentifier("students.bulk")
            }
        }.padding(.horizontal, 6)
    }
}

/// Several join requests decided at once, as with the website's check boxes.
private struct BulkDecisionSheet: View {
    let selected: [JSON]
    let supervisors: [JSON]
    var done: () -> Void
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var supervisor: String?
    @State private var confirmReject = false
    var body: some View {
        let programs = Set(selected.map { $0["program_id"].text })
        VStack(alignment: .leading, spacing: 14) {
            Text("قرار في \(arabicCount(selected.count, one: "طلب واحد", two: "طلبين", few: "طلبات", many: "طلبًا"))").font(Palette.font(20, bold: true)).foregroundStyle(Palette.ink)
            Text(selected.prefix(4).map { $0["full_name"].text }.joined(separator: "، ") + (selected.count > 4 ? "…" : "")).font(Palette.font(13)).foregroundStyle(Palette.muted)
            if programs.count == 1 {
                let options = supervisors.filter { programs.contains($0["program_id"].text) }.map { Choice(id: $0.id, name: $0["full_name"].text) }
                PickerField(label: "المشرف عند القبول", choices: [Choice(id: nil, name: "بدون مشرف الآن")] + options, value: supervisor) { supervisor = $0 }
            } else {
                Text("الطلبات من أكثر من برنامج: يُقبلون دون مشرف، ثم تعيّنه لكل منهم.").font(Palette.font(12)).foregroundStyle(Palette.muted)
            }
            StaffButton(title: "قبول الكل", icon: "checkmark", tone: Palette.greenFill, busy: staff.busy) {
                decide("APPROVED", "قُبل \(studentCount(selected.count)) وأُبلغوا", supervisor: programs.count == 1 ? supervisor : nil)
            }
            Button("رفض الكل") { confirmReject = true }.font(Palette.font(15, bold: true)).foregroundStyle(Palette.danger).frame(maxWidth: .infinity, minHeight: 44)
            Spacer(minLength: 0)
        }
        .padding(20).background(Palette.canvas).presentationDetents([.medium]).presentationDragIndicator(.visible)
        .confirmationDialog("رفض الطلبات المحددة؟", isPresented: $confirmReject, titleVisibility: .visible) {
            Button("رفض الكل", role: .destructive) { decide("REJECTED", "رُفضت الطلبات", supervisor: nil) }
        }
    }
    private func decide(_ action: String, _ message: String, supervisor: String?) {
        let ids = selected.map { JSON.string($0["enrollment_id"].text) }
        staff.run(message, then: { staff.invalidate("view=students", "view=overview"); staff.changed(); done(); dismiss() }) {
            try await staff.send("/api/enrollments", "POST", ["enrollment_ids": .array(ids), "action": .string(action), "supervisor_id": supervisor.json])
        }
    }
}

/// The tracks among the listed students (of the chosen program), with how many approved students each has.
private func trackChoices(_ all: [JSON]) -> [(String, String, Int)] {
    var counts: [String: (String, Int)] = [:]
    var order: [String] = []
    for s in all where !s["track_id"].text.isEmpty && (s["enrollment_status"].text.nonempty ?? "APPROVED") == "APPROVED" {
        let id = s["track_id"].text
        if counts[id] == nil { order.append(id); counts[id] = (s["track_name"].text, 0) }
        counts[id]?.1 += 1
    }
    return order.map { ($0, counts[$0]?.0 ?? "", counts[$0]?.1 ?? 0) }
}

/// The website's figures above the list: approved, waiting, boys, girls and the top countries.
private struct StudentsStatsCard: View {
    let all: [JSON]
    var body: some View {
        var seen = Set<String>()
        let approved = all.filter { ($0["enrollment_status"].text.nonempty ?? "APPROVED") == "APPROVED" && seen.insert($0.id).inserted }
        let waiting = all.filter { $0["enrollment_status"].text == "PENDING" }.count
        let countries = Dictionary(grouping: approved, by: { $0["country"].text }).filter { !$0.key.isEmpty }
            .map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }.prefix(3)
        return StaffCard {
            HStack(spacing: 8) {
                MiniStat(value: "\(approved.count)", label: "معتمدون")
                MiniStat(value: "\(waiting)", label: "طلبات تنتظر")
                MiniStat(value: "\(approved.filter { $0["gender"].text == "M" }.count)", label: "ذكور")
                MiniStat(value: "\(approved.filter { $0["gender"].text == "F" }.count)", label: "إناث")
            }
            if !countries.isEmpty {
                Text("أكثر الدول: " + countries.map { "\($0.0) \($0.1)" }.joined(separator: " · ")).font(Palette.font(12)).foregroundStyle(Palette.muted)
            }
        }
    }
}

private struct StudentRow: View {
    let student: JSON
    let now: Double
    var onDecide: () -> Void
    @EnvironmentObject private var staff: StaffContext
    var body: some View {
        let status = student["enrollment_status"].text.nonempty ?? "APPROVED"
        let last = student["last_active"].double
        let inactive = status == "APPROVED" && (last == 0 || now - last > inactiveSeconds)
        let line: String = {
            if status == "PENDING" { return "طلب انضمام · \(student["program_name"].text)" }
            if inactive { return "غير نشط" + (last > 0 ? " · آخر ظهور \(relativeTime(last))" : "") }
            return "\(lessonCount(student["completed"].int)) مكتملة · \(relativeTime(last))"
        }()
        let detail = [student["academic_number"].text, student["batch_name"].text, student["track_name"].text].filter { !$0.isEmpty }.joined(separator: " · ")
        Button { staff.open(StaffRoute.student(student.id)) } label: {
            HStack(spacing: 12) {
                StaffAvatar(name: student["full_name"].text, size: 46)
                    .overlay(alignment: .bottomTrailing) {
                        if !inactive && status == "APPROVED" {
                            Circle().fill(Palette.green).frame(width: 12, height: 12).overlay(Circle().stroke(Palette.paper, lineWidth: 2))
                        }
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(student["full_name"].text).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink).lineLimit(1)
                    Text(detail.isEmpty ? student["program_name"].text : detail).font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(1)
                    Text(line).font(Palette.font(12, bold: true))
                        .foregroundStyle(status == "PENDING" ? Palette.brand : inactive ? Palette.danger : Palette.greenDeep).lineLimit(1)
                }
                Spacer(minLength: 4)
                if status == "PENDING" {
                    Button("قرار", action: onDecide).font(Palette.font(14, bold: true)).foregroundStyle(.white)
                        .padding(.horizontal, 16).frame(minHeight: 38).background(Palette.brand, in: Capsule())
                } else {
                    ContactButtons(whatsapp: student["whatsapp"].text, telegram: student["telegram_id"].text)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
            .contentShape(Rectangle())
        }.buttonStyle(PressStyle()).accessibilityIdentifier("student.\(student.id)")
    }
}

/// Approve with a supervisor, or reject: the website's enrollment decision.
private struct EnrollmentDecisionSheet: View {
    let student: JSON
    let supervisors: [JSON]
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var supervisor: String?
    @State private var confirmReject = false
    var body: some View {
        let name = student["full_name"].text
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                StaffAvatar(name: name, size: 50)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(Palette.font(20, bold: true)).foregroundStyle(Palette.ink)
                    Text([student["program_name"].text, student["batch_name"].text, student["track_name"].text].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(Palette.font(13)).foregroundStyle(Palette.muted)
                }
                Spacer()
                ContactButtons(whatsapp: student["whatsapp"].text, telegram: student["telegram_id"].text)
            }
            PaymentFacts(student: student)
            PickerField(label: "المشرف", choices: [Choice(id: nil, name: "بدون مشرف الآن")] + supervisors.map { Choice(id: $0.id, name: $0["full_name"].text) },
                        value: supervisor) { supervisor = $0 }
            StaffButton(title: "قبول الطالب", icon: "person.badge.plus", tone: Palette.greenFill, busy: staff.busy) {
                staff.run("قُبل \(name) وأُبلغ بذلك", then: { staff.invalidate("view=students", "view=overview"); staff.changed(); dismiss() }) {
                    try await staff.send("/api/enrollments", "POST", ["enrollment_ids": .array([.string(student["enrollment_id"].text)]),
                                                                     "action": .string("APPROVED"), "supervisor_id": supervisor.json])
                }
            }
            Button("رفض الطلب") { confirmReject = true }.font(Palette.font(15, bold: true)).foregroundStyle(Palette.danger).frame(maxWidth: .infinity)
            Spacer(minLength: 0)
        }
        .padding(20)
        .background(Palette.canvas)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .onAppear { supervisor = student["supervisor_id"].text.nonempty }
        .confirmationDialog("رفض طلب \(name)؟", isPresented: $confirmReject, titleVisibility: .visible) {
            Button("رفض", role: .destructive) {
                staff.run("رُفض الطلب", then: { staff.invalidate("view=students", "view=overview"); staff.changed(); dismiss() }) {
                    try await staff.send("/api/enrollments", "POST", ["enrollment_ids": .array([.string(student["enrollment_id"].text)]), "action": .string("REJECTED")])
                }
            }
        } message: { Text("لن يتمكن من متابعة البرنامج بهذا الطلب.") }
    }
}

// MARK: - Student profile

struct StudentProfileScreen: View {
    let id: String
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    @StateObject private var player = StaffVoicePlayer()
    @State private var editing: JSON?
    @State private var tab = 0
    private var path: String { apiQuery("/api/staff-app", ["view": "student", "id": id]) }
    var body: some View {
        let user = load.value["user"]
        let lessons = load.value["lessons"].rows
        let quizzes = load.value["quizzes"].rows
        let enrollments = load.value["enrollments"].rows
        let name = user["full_name"].text
        VStack(spacing: 0) {
            DetailHeader(title: name.nonempty ?? "الطالب", subtitle: "ملف الطالب")
            StaffScroll(refresh: { await load.load(path, staff) }) {
                LoadView(load: load, retry: { Task { await load.load(path, staff) } }) { _ in
                    StaffCard {
                        HStack(spacing: 14) {
                            StaffAvatar(name: name, size: 62)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(name).font(Palette.font(21, bold: true)).foregroundStyle(Palette.ink)
                                Text([user["academic_number"].text.nonempty.map { "الرقم \($0)" } ?? "", user["country"].text].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(Palette.font(13)).foregroundStyle(Palette.muted)
                            }
                        }
                        ContactButtons(whatsapp: user["whatsapp"].text, telegram: user["telegram_id"].text,
                                       message: "السلام عليكم \(greetingName(name) ?? "")، ", compact: false)
                        HStack(spacing: 8) {
                            OutlineButton(title: "رسالة", icon: "message") {
                                staff.run {
                                    let result = try await staff.send("/api/conversations", "POST", ["user_id": .string(user.id)])
                                    staff.open(StaffRoute.chat(result["conversation"].id, name))
                                }
                            }
                            OutlineButton(title: "إشعار", icon: "megaphone") {
                                let program = enrollments.first { $0["enrollment_status"].text.nonempty ?? "APPROVED" == "APPROVED" }?["program_id"].text ?? ""
                                staff.open(StaffRoute.compose(StaffTarget(studentID: user.id, programID: program, name: name)))
                            }
                        }
                    }
                    StudentDataCard(user: user, studentID: id)
                    HStack(spacing: 10) {
                        MiniStat(value: "\(lessons.filter { $0["completed_at"].double > 0 }.count)/\(lessons.count)", label: "الدروس")
                        MiniStat(value: "\(quizzes.filter { $0["passed"].flag }.count)/\(quizzes.count)", label: "اختبارات ناجحة")
                        MiniStat(value: "\(user["points"].int)", label: "النقاط")
                    }
                    SectionTitle(title: "التسجيل")
                    ForEach(enrollments, id: \.["enrollment_id"].text) { e in enrollmentCard(e) }
                    SegmentBar(items: [Segment(title: "الدروس"), Segment(title: "الاختبارات")], selected: tab) { tab = $0 }.padding(.horizontal, -16)
                    if tab == 0 {
                        if lessons.isEmpty { StaffEmpty(title: "لا دروس بعد", subtitle: "تظهر هنا دروس الطالب ومدى إنجازه لكل منها.", icon: "books.vertical") }
                        ForEach(lessons) { lesson in lessonRow(lesson) }
                    } else {
                        if quizzes.isEmpty { StaffEmpty(title: "لا اختبارات بعد", subtitle: "تظهر هنا نتائج الطالب في الاختبارات.", icon: "checkmark.seal") }
                        ForEach(quizzes) { quiz in
                            StaffCard(padding: 12) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(quiz["title"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                                        Text(quiz["attempts"].int == 0 ? "لم يؤدِّه" : arabicCount(quiz["attempts"].int, one: "محاولة واحدة", two: "محاولتان", few: "محاولات", many: "محاولة"))
                                            .font(Palette.font(12, bold: true)).foregroundStyle(Palette.muted)
                                    }
                                    Spacer()
                                    if quiz["best_score"].exists {
                                        Pill(text: percent(quiz["best_score"].int), color: quiz["passed"].flag ? Palette.greenDeep : Palette.danger)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .task(id: staff.revision) { await load.load(path, staff) }
        .onDisappear { player.stop() }
        .sheet(item: $editing) { enrollment in
            if let program = staff.overview?.program(enrollment["program_id"].text) {
                EnrollmentEditSheet(studentID: user.id, name: name, enrollment: enrollment, program: program).environmentObject(staff)
            }
        }
    }

    @ViewBuilder private func enrollmentCard(_ e: JSON) -> some View {
        let status = e["enrollment_status"].text.nonempty ?? "APPROVED"
        let place = [e["batch_name"].text, e["track_name"].text].filter { !$0.isEmpty }.joined(separator: " · ")
        StaffCard {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(e["program_name"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                    Text(place.isEmpty ? "بدون دفعة أو مسار" : place).font(Palette.font(12)).foregroundStyle(Palette.muted)
                    Text("المشرف: \(e["supervisor_name"].text.nonempty ?? "لم يُحدَّد")").font(Palette.font(12))
                        .foregroundStyle(e["supervisor_name"].text.isEmpty ? Palette.brand : Palette.muted)
                }
                Spacer()
                Pill(text: status == "APPROVED" ? "مقبول" : status == "PENDING" ? "بانتظار القبول" : "مرفوض",
                     color: status == "APPROVED" ? Palette.greenDeep : Palette.brand)
            }
            if staff.manages && staff.overview?.program(e["program_id"].text) != nil {
                Button { editing = e } label: {
                    Label("تعديل الدفعة والمسار والمشرف", systemImage: "slider.horizontal.3").font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand)
                }
            }
        }
    }

    @ViewBuilder private func lessonRow(_ lesson: JSON) -> some View {
        let done = lesson["completed_at"].double > 0
        StaffCard(padding: 12) {
            HStack(spacing: 10) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(done ? Palette.greenDeep : Palette.sand).font(.system(size: 20))
                VStack(alignment: .leading, spacing: 2) {
                    Text(lesson["title"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).lineLimit(2)
                    Text(done ? "أتمّه \(relativeTime(lesson["completed_at"].double))" : "لم يكتمل").font(Palette.font(12, bold: true)).foregroundStyle(Palette.muted)
                }
                Spacer()
                HStack(spacing: 4) {
                    step("play.circle", lesson["video_done"].flag, "المقطع")
                    step("doc.richtext", lesson["pdf_done"].flag, "الملف")
                    step("mic", lesson["audio_done"].flag, "التسجيل")
                    step("checkmark.seal", lesson["quiz_done"].flag, "الأسئلة")
                }
            }
            if let key = lesson["audio_key"].text.nonempty, let progress = lesson["progress_id"].text.nonempty {
                VoiceControls(player: player, id: progress, key: key)
                if lesson["audio_reviewed_at"].double == 0 {
                    Button {
                        staff.run("تمت المراجعة", then: { staff.invalidate("view=voice", "view=overview"); staff.changed() }) {
                            try await staff.send("/api/voice-answers", "PATCH", ["progress_id": .string(progress), "reviewed": .bool(true)])
                        }
                    } label: {
                        Label("تمّت مراجعة التسجيل", systemImage: "checkmark").font(Palette.font(14, bold: true)).foregroundStyle(Palette.greenDeep)
                    }
                }
            }
        }
    }

    private func step(_ icon: String, _ done: Bool, _ label: String) -> some View {
        Image(systemName: icon).font(.system(size: 15)).foregroundStyle(done ? Palette.greenDeep : Palette.sand)
            .accessibilityLabel(done ? "\(label): مكتمل" : "\(label): لم يكتمل")
    }
}

struct MiniStat: View {
    let value: String
    let label: String
    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(Palette.font(21, bold: true)).foregroundStyle(Palette.brand).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(Palette.font(12, bold: true)).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.6)
        }.padding(.horizontal, 6).frame(maxWidth: .infinity).padding(.vertical, 12).background(Palette.paper, in: RoundedRectangle(cornerRadius: 18)).accessibilityElement(children: .combine)
    }
}

private struct EnrollmentEditSheet: View {
    let studentID: String
    let name: String
    let enrollment: JSON
    let program: StaffProgram
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @StateObject private var students = StaffLoad()
    @State private var batch: String?
    @State private var track: String?
    @State private var supervisor: String?
    @State private var ready = false
    var body: some View {
        let approved = (enrollment["enrollment_status"].text.nonempty ?? "APPROVED") == "APPROVED"
        let supervisors = students.value["supervisors"].rows.filter { $0["program_id"].text == program.id }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("تسجيل \(greetingName(name) ?? name) في \(program.name)").font(Palette.font(20, bold: true)).foregroundStyle(Palette.ink)
                PickerField(label: "الدفعة", choices: [Choice(id: nil, name: "بدون دفعة")] + program.batchChoices, value: batch) { value in
                    batch = value
                    if let current = program.track(track), !current["batch_id"].text.isEmpty, current["batch_id"].text != (value ?? "") { track = nil }
                }
                PickerField(label: "المسار", choices: [Choice(id: nil, name: "بدون مسار")] + program.trackChoices(batch), value: track) { track = $0 }
                if approved {
                    PickerField(label: "المشرف", choices: [Choice(id: nil, name: "بدون تغيير")] + supervisors.map { Choice(id: $0.id, name: $0["full_name"].text) },
                                value: supervisor) { supervisor = $0 }
                }
                StaffButton(title: "حفظ", busy: staff.busy) { save(approved: approved) }
            }.padding(20)
        }
        .background(Palette.canvas)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task {
            if !ready {
                batch = enrollment["batch_id"].text.nonempty; track = enrollment["track_id"].text.nonempty
                supervisor = enrollment["supervisor_id"].text.nonempty; ready = true
            }
            await students.load("/api/staff-app?view=students", staff)
        }
    }
    private func save(approved: Bool) {
        let oldBatch = enrollment["batch_id"].text.nonempty, oldTrack = enrollment["track_id"].text.nonempty
        let oldSupervisor = enrollment["supervisor_id"].text.nonempty
        let enrollmentID = enrollment["enrollment_id"].text
        let batch = batch, track = track, supervisor = supervisor
        staff.run("حُفظ التسجيل", then: { staff.invalidate("view=students", "view=student"); staff.changed(); dismiss() }) {
            if batch != oldBatch || track != oldTrack {
                try await staff.send("/api/enrollments", "PATCH", ["enrollment_id": .string(enrollmentID), "student_id": .string(studentID),
                                                                  "batch_id": batch.json, "track_id": track.json])
            }
            if approved, let supervisor, supervisor != oldSupervisor {
                try await staff.send("/api/enrollments", "POST", ["enrollment_ids": .array([.string(enrollmentID)]), "action": .string("APPROVED"),
                                                                 "supervisor_id": .string(supervisor)])
            }
        }
    }
}

// MARK: - Attendance

private struct AttendanceList: View {
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    @State private var query = ""
    private let path = "/api/staff-app?view=attendance"
    var body: some View {
        VStack(spacing: 0) {
            SearchField(text: $query, prompt: "ابحث عن درس…")
            StaffScroll(refresh: { await load.load(path, staff) }) {
                LoadView(load: load, retry: { Task { await load.load(path, staff) } }) { value in
                    let shown = value["lessons"].rows.filter { matchesSearch(query, $0["title"].text, $0["program_name"].text, $0["batch_name"].text) }
                    if shown.isEmpty {
                        StaffEmpty(title: "لا دروس مفتوحة", subtitle: "حضور الدرس = إتمام الطالب له. تظهر الدروس هنا بعد فتحها.", icon: "checklist")
                    }
                    ForEach(shown) { lesson in
                        let present = lesson["present"].int, expected = lesson["expected"].int
                        let low = expected > 0 && present * 2 < expected
                        StaffCard(action: { staff.open(StaffRoute.attendance(lesson.id)) }) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(lesson["title"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).lineLimit(2)
                                    Text([lesson["batch_name"].text.nonempty ?? lesson["program_name"].text, platformDate(lesson["open_at"].double, "d MMMM")]
                                        .filter { !$0.isEmpty }.joined(separator: " · ")).font(Palette.font(12)).foregroundStyle(Palette.muted)
                                }
                                Spacer()
                                Text("\(present)/\(expected)").font(Palette.font(18, bold: true)).foregroundStyle(low ? Palette.danger : Palette.greenDeep)
                            }
                            RatioBar(value: present, whole: expected, color: low ? Palette.brand : Palette.green)
                        }
                    }
                }
            }
        }
        .task(id: staff.revision) { await load.load(path, staff) }
    }
}

struct AttendanceLessonScreen: View {
    let id: String
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    @State private var tab = 1
    @State private var confirm = false
    private var path: String { apiQuery("/api/staff-app", ["view": "attendance_lesson", "id": id]) }
    var body: some View {
        let lesson = load.value["lesson"]
        let present = load.value["present"].rows
        let absent = load.value["absent"].rows
        let people = tab == 0 ? present : absent
        VStack(spacing: 0) {
            DetailHeader(title: lesson["title"].text.nonempty ?? "الحضور", subtitle: "حضور الدرس")
            if load.value.exists {
                SegmentBar(items: [Segment(title: "أتمّوا", count: present.count), Segment(title: "لم يُتمّوا", count: absent.count)], selected: tab) { tab = $0 }
            }
            StaffScroll(refresh: { await load.load(path, staff) }) {
                LoadView(load: load, retry: { Task { await load.load(path, staff) } }) { _ in
                    if tab == 1 && !absent.isEmpty && !lesson["program_id"].text.isEmpty {
                        StaffCard(action: { confirm = true }) {
                            HStack(spacing: 12) {
                                Image(systemName: "bell.badge.fill").foregroundStyle(Palette.brand).frame(width: 40, height: 40).background(Palette.indigoSoft, in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("ذكّر الجميع بإشعار داخل التطبيق").font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                                    Text("يصل كل طالب إشعار خاص باسم الدرس.").font(Palette.font(12)).foregroundStyle(Palette.muted)
                                }
                                Spacer()
                                if staff.busy { ErteqaaLoader(size: 34) }
                            }
                        }
                    }
                    if people.isEmpty {
                        if tab == 0 { StaffEmpty(title: "لم يُتمّه أحد بعد", subtitle: "يظهر هنا من أتمّ الدرس.", icon: "hourglass") }
                        else { StaffEmpty(title: "أتمّه الجميع", subtitle: "كل الطلاب المطلوبين أتمّوا هذا الدرس.") }
                    }
                    ForEach(people) { person in
                        let name = person["full_name"].text
                        PersonRow(name: name, subtitle: tab == 0 ? "أتمّه \(relativeTime(person["completed_at"].double))" : "لم يُتمّ الدرس",
                                  action: { staff.open(StaffRoute.student(person.id)) }) {
                            if tab == 1 {
                                ContactButtons(whatsapp: person["whatsapp"].text, telegram: person["telegram_id"].text,
                                               message: "السلام عليكم \(greetingName(name) ?? "")، نذكّرك بدرس «\(lesson["title"].text)». ننتظرك، بارك الله فيك.")
                            }
                        }
                    }
                }
            }
        }
        .task(id: staff.revision) { await load.load(path, staff) }
        .confirmationDialog("تذكير \(studentCount(absent.count))؟", isPresented: $confirm, titleVisibility: .visible) {
            Button("إرسال") { remind(lesson: lesson, absent: absent) }
        } message: { Text("يصل كل منهم إشعار: «تذكير بدرس \(lesson["title"].text)».") }
    }
    private func remind(lesson: JSON, absent: [JSON]) {
        let title = lesson["title"].text, program = lesson["program_id"].text
        staff.run("أُرسل التذكير إلى \(studentCount(absent.count))") {
            var failures = 0
            for person in absent {
                do {
                    try await staff.send("/api/notifications", "POST", [
                        "title": .string("تذكير بدرس \(title)"),
                        "body": .string("السلام عليكم \(greetingName(person["full_name"].text) ?? "")، لم تُتمّ درس «\(title)» بعد. ننتظرك، بارك الله فيك."),
                        "target_program": .string(program), "target_role": .string("STUDENT"), "target_user": .string(person.id)])
                } catch { failures += 1 }
            }
            if failures == absent.count { throw APIError.server("forbidden", 403) }
        }
    }
}


/// «البيانات»: the fields the website shows of a student, with its edit window
/// and (for program managers and the super admin) the student's garden, read only.
private struct StudentDataCard: View {
    let user: JSON
    let studentID: String
    @EnvironmentObject private var staff: StaffContext
    var body: some View {
        let gender = ["M": "ذكر", "F": "أنثى"][user["gender"].text] ?? ""
        let facts: [(String, String, String)] = [("envelope", "البريد", user["email"].text), ("person", "الجنس", gender),
                                                 ("globe", "الدولة", user["country"].text), ("calendar", "الميلاد", user["birth_date"].text),
                                                 ("star", "المستوى", user["level"].int > 0 ? "\(user["level"].int)" : ""),
                                                 ("clock", "انضم", user["created_at"].double > 0 ? platformDate(user["created_at"].double, "d MMMM yyyy") : ""),
                                                 ("megaphone", "تعرّف من", user["referral_source"].text)].filter { !$0.2.isEmpty }
        StaffCard {
            Text("البيانات").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
            ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in StatLine(icon: fact.0, label: fact.1, value: fact.2) }
            HStack(spacing: 8) {
                OutlineButton(title: "تعديل البيانات", icon: "pencil") { staff.open(StaffRoute.tool("account:\(studentID):student")) }
                if staff.manages { OutlineButton(title: "بستانه (عرض فقط)", icon: "leaf", tone: Palette.greenDeep) { staff.open(StaffRoute.tool("garden:\(studentID)")) } }
            }
        }
    }
}


/// The price, the coupon and the payment proof of a request (managers only; the website students page).
struct PaymentFacts: View {
    let student: JSON
    private func money(_ v: JSON) -> String? {
        let currency = student["currency"].text
        return v.exists ? v.text + (currency.isEmpty ? "" : " " + currency) : nil
    }
    var body: some View {
        let proof = student["payment_ref"].text
        VStack(alignment: .leading, spacing: 3) {
            if let base = money(student["base_price"]) { Text("قيمة الدورة: \(base)").font(Palette.font(13)).foregroundStyle(Palette.ink) }
            if student["discount_amount"].double > 0, let discount = money(student["discount_amount"]) {
                Text("خصم: \(discount)\(student["coupon_code"].text.isEmpty ? "" : " (قسيمة \(student["coupon_code"].text))")").font(Palette.font(13)).foregroundStyle(Palette.greenDeep)
            } else if !student["coupon_code"].text.isEmpty {
                Text("قسيمة: \(student["coupon_code"].text)").font(Palette.font(13)).foregroundStyle(Palette.greenDeep)
            }
            if let final = money(student["final_price"]) { Text("المطلوب: \(final)").font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand) }
            if !proof.isEmpty {
                let status = student["payment_status"].text == "APPROVED" ? "مؤكد" : student["payment_status"].text == "REJECTED" ? "مرفوض" : "بانتظار"
                Text("إثبات الدفع: \(proof) · \(status)").font(Palette.font(12)).foregroundStyle(Palette.muted)
            }
        }
    }
}
