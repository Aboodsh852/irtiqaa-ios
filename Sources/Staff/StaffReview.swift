import SwiftUI

/// «الوارد»: recordings, questions, requests and handed-in tasks in one place.
struct StaffReviewScreen: View {
    @EnvironmentObject private var staff: StaffContext
    var body: some View {
        let overview = staff.overview ?? StaffOverview(raw: .null)
        var segments = [Segment(title: "التسجيلات", count: overview.voice), Segment(title: "الأسئلة", count: overview.questions)]
        segments.append(Segment(title: "الطلبات", count: (staff.manages ? overview.requests : 0) + staff.taskInbox))
        let selected = min(staff.reviewSegment, segments.count - 1)
        return VStack(spacing: 0) {
            StaffHeader(title: "الوارد", subtitle: "التسجيلات والأسئلة والطلبات والمهام في مكان واحد") { StaffHeaderActions() }
            SegmentBar(items: segments, selected: selected) { staff.reviewSegment = $0 }
            switch selected {
            case 0: VoiceReview()
            case 1: QuestionsQueue()
            default: RequestsQueue()
            }
        }
    }
}

// MARK: - Recordings

private struct VoiceReview: View {
    @State private var mode = 0
    var body: some View {
        VStack(spacing: 0) {
            ChipRow {
                StaffChip(title: "بانتظار المراجعة", selected: mode == 0) { mode = 0 }
                StaffChip(title: "حسب الدرس", selected: mode == 1) { mode = 1 }
                StaffChip(title: "تمت مراجعتها", selected: mode == 2) { mode = 2 }
            }
            switch mode {
            case 0: VoiceQueue(status: "pending")
            case 1: VoiceLessons()
            default: VoiceQueue(status: "reviewed")
            }
        }
    }
}

private struct VoiceQueue: View {
    let status: String
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    @StateObject private var player = StaffVoicePlayer()
    @State private var removed: Set<String> = []
    @AppStorage("staff.voice.autoplay") private var autoplay = true
    @State private var noteFor: JSON?
    private var path: String { "/api/staff-app?view=voice&status=\(status)" }
    var body: some View {
        let items = load.value["recordings"].rows.filter { !removed.contains($0["progress_id"].text) }
        StaffScroll(refresh: { await load.load(path, staff) }) {
            LoadView(load: load, retry: { Task { await load.load(path, staff) } }) { _ in
                if status == "pending" && !items.isEmpty {
                    HStack {
                        Text("\(arabicCount(items.count, one: "تسجيل واحد", two: "تسجيلان", few: "تسجيلات", many: "تسجيلًا")) · الأقدم أولًا")
                            .font(Palette.font(13)).foregroundStyle(Palette.muted)
                        Spacer()
                        Toggle("انتقال تلقائي", isOn: $autoplay).font(Palette.font(13, bold: true)).foregroundStyle(Palette.muted)
                            .tint(Palette.brand).fixedSize()
                    }.padding(.horizontal, 6)
                }
                if items.isEmpty {
                    if status == "pending" {
                        StaffEmpty(title: "لا تسجيلات بانتظارك", subtitle: "كل التسجيلات راجعتها. سيصلك إشعار عند وصول تسجيل جديد.", icon: "headphones")
                    } else {
                        StaffEmpty(title: "لا تسجيلات مراجَعة بعد", subtitle: "ما تراجعه يظهر هنا لتعود إليه.", icon: "clock.arrow.circlepath")
                    }
                }
                ForEach(items) { item in
                    VoiceCard(item: item, player: player,
                              onReviewed: { mark(item, items: items, reviewed: status == "pending") },
                              onNote: { noteFor = item })
                        .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .leading).combined(with: .opacity)))
                }
            }
        }
        .task(id: "\(path)#\(staff.revision)") { await load.load(path, staff) }
        .onChange(of: player.failed) { _, failed in verify(failed, items: items) }
        .onDisappear { player.stop() }
        .sheet(item: $noteFor) { item in
            AudioNoteSheet(item: item, onSentAndReviewed: status == "pending" ? { mark(item, items: items, reviewed: true) } : nil)
                .environmentObject(staff)
        }
    }

    private func mark(_ item: JSON, items: [JSON], reviewed: Bool) {
        let id = item["progress_id"].text
        let index = items.firstIndex { $0["progress_id"].text == id } ?? 0
        withAnimation(.easeOut(duration: 0.25)) { _ = removed.insert(id) }
        if player.current == id {
            if autoplay, index + 1 < items.count {
                let next = items[index + 1]
                player.play(next["progress_id"].text, key: next["audio_key"].text, staff: staff)
            } else { player.stop() }
        }
        Task {
            do {
                try await staff.send("/api/voice-answers", "PATCH", ["progress_id": .string(id), "reviewed": .bool(reviewed)])
                staff.notify(reviewed ? "تمت المراجعة · \(item["student_name"].text)" : "أُعيد إلى قائمة الانتظار")
                staff.invalidate("view=voice", "view=overview")
                staff.changed()
            } catch {
                withAnimation { _ = removed.remove(id) }
                staff.notify(staffMessage(error))
            }
        }
    }

    /// A recording that will not play is checked on the server: a missing file is
    /// cleared there and the student is asked to record again.
    private func verify(_ failed: String?, items: [JSON]) {
        guard let failed, let item = items.first(where: { $0["progress_id"].text == failed }), !staff.session.demo else { return }
        Task {
            guard let result = try? await staff.send("/api/voice-answers/verify", "POST", ["progress_id": .string(failed)]) else { return }
            switch result["status"].text {
            case "invalid":
                withAnimation { _ = removed.insert(failed) }
                staff.notify("ملف التسجيل غير صالح؛ أُزيل وسيُطلب من \(item["student_name"].text) إعادة التسجيل.")
            case "unsupported":
                staff.notify("صيغة هذا التسجيل لا تعمل على الهاتف. افتحه من الموقع على الحاسوب.")
            default: break
            }
        }
    }
}

private struct VoiceCard: View {
    let item: JSON
    @ObservedObject var player: StaffVoicePlayer
    var onReviewed: () -> Void
    var onNote: () -> Void
    @EnvironmentObject private var staff: StaffContext
    var body: some View {
        let id = item["progress_id"].text
        let reviewed = item["audio_reviewed_at"].double > 0
        let name = item["student_name"].text.nonempty ?? item["full_name"].text
        let notes = item["note_count"].int
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button { staff.open(StaffRoute.student(item["student_id"].text.nonempty ?? item.id)) } label: { StaffAvatar(name: name, size: 44) }
                    .buttonStyle(.plain).accessibilityLabel("ملف \(name)")
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink).lineLimit(1)
                    Text([item["lesson_title"].text, relativeTime(item["created_at"].double)].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer(minLength: 4)
                ContactButtons(whatsapp: item["whatsapp"].text, telegram: item["telegram_id"].text)
            }
            if let question = item["audio_question"].text.nonempty {
                Text("السؤال: \(question)").font(Palette.font(13)).foregroundStyle(Palette.ink).lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(10).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 12))
            }
            VoiceControls(player: player, id: id, key: item["audio_key"].text)
            if reviewed {
                Text("راجعه \(item["reviewer_name"].text.nonempty ?? "المشرف") \(relativeTime(item["audio_reviewed_at"].double))")
                    .font(Palette.font(12, bold: true)).foregroundStyle(Palette.greenDeep)
            }
            HStack(spacing: 8) {
                OutlineButton(title: notes > 0 ? "ملاحظة (\(notes))" : "ملاحظة", icon: "square.and.pencil", action: onNote)
                if reviewed {
                    OutlineButton(title: "إعادة للانتظار", icon: "arrow.uturn.backward", action: onReviewed)
                } else {
                    StaffButton(title: "تمّت المراجعة", icon: "checkmark", tone: Palette.greenFill, action: onReviewed)
                        .accessibilityIdentifier("voice.reviewed")
                }
            }
        }
        .padding(14)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(player.current == id ? Palette.brand.opacity(0.4) : Palette.sand.opacity(0.55)))
    }
}

private let noteTemplates = [
    "أحسنت، إجابة متقنة. بارك الله فيك 🌟",
    "أحسنت، وانتبه إلى ",
    "الإجابة ناقصة؛ راجع الدرس ثم أعد التسجيل.",
    "الصوت غير واضح؛ أعد التسجيل في مكان هادئ.",
]

private struct AudioNoteSheet: View {
    let item: JSON
    var onSentAndReviewed: (() -> Void)?
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @StateObject private var notes = StaffLoad()
    @State private var text = ""
    private var lessonID: String { item["lesson_id"].text }
    private var studentID: String { item["student_id"].text.nonempty ?? item.id }
    private var path: String { apiQuery("/api/audio-notes", ["lesson_id": lessonID, "student_id": studentID]) }
    var body: some View {
        let name = item["student_name"].text.nonempty ?? item["full_name"].text
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("ملاحظة لـ \(name)").font(Palette.font(22, bold: true)).foregroundStyle(Palette.ink)
                Text("تصل الطالب إشعارًا مع اسم الدرس.").font(Palette.font(13)).foregroundStyle(Palette.muted)
                ForEach(notes.value["notes"].rows.prefix(3)) { note in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(note["note_text"].text).font(Palette.font(15)).foregroundStyle(Palette.ink)
                            Text("\(note["reviewer_name"].text) · \(relativeTime(note["created_at"].double))").font(Palette.font(11)).foregroundStyle(Palette.muted)
                        }
                        Spacer()
                        Button {
                            staff.run("حُذفت الملاحظة") {
                                try await staff.send(apiQuery("/api/audio-notes", ["id": note.id]), "DELETE")
                                await notes.load(path, staff)
                            }
                        } label: { Image(systemName: "trash").foregroundStyle(Palette.muted).frame(width: 36, height: 36) }
                            .buttonStyle(.plain).accessibilityLabel("حذف الملاحظة")
                    }.padding(12).background(Palette.paper, in: RoundedRectangle(cornerRadius: 14))
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(noteTemplates, id: \.self) { template in
                            StaffChip(title: template.count > 22 ? String(template.prefix(22)) + "…" : template, selected: false) { text = template }
                        }
                    }
                }
                FormField(text: $text, label: "الملاحظة", lines: 3)
                HStack(spacing: 8) {
                    OutlineButton(title: "إرسال") { send(review: false) }.disabled(text.trimmingCharacters(in: .whitespaces).isEmpty || staff.busy)
                    if onSentAndReviewed != nil {
                        StaffButton(title: "إرسال وتمّت المراجعة", tone: Palette.greenFill, busy: staff.busy,
                                    enabled: !text.trimmingCharacters(in: .whitespaces).isEmpty) { send(review: true) }
                    }
                }
            }.padding(20)
        }
        .background(Palette.canvas)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task { await notes.load(path, staff) }
    }
    private func send(review: Bool) {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        staff.run(review ? nil : "أُرسلت الملاحظة", then: {
            dismiss()
            if review { onSentAndReviewed?() }
        }) {
            try await staff.send("/api/audio-notes", "POST", ["lesson_id": .string(lessonID), "student_id": .string(studentID), "note_text": .string(body)])
        }
    }
}

private struct VoiceLessons: View {
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    private let path = "/api/staff-app?view=voice_lessons"
    var body: some View {
        StaffScroll(refresh: { await load.load(path, staff) }) {
            LoadView(load: load, retry: { Task { await load.load(path, staff) } }) { value in
                let lessons = value["lessons"].rows
                if lessons.isEmpty {
                    StaffEmpty(title: "لا دروس بسؤال صوتي", subtitle: "الدروس التي فيها سؤال صوتي تظهر هنا مع من سجّل ومن لم يسجّل.", icon: "mic")
                }
                ForEach(lessons) { lesson in
                    let expected = lesson["expected"].int, recorded = lesson["recorded"].int, pending = lesson["pending"].int
                    StaffCard(action: { staff.open(StaffRoute.voiceLesson(lesson.id)) }) {
                        HStack(spacing: 12) {
                            ProgressRing(fraction: expected > 0 ? Double(recorded) / Double(expected) : 0, size: 54, label: "\(recorded)/\(expected)")
                            VStack(alignment: .leading, spacing: 2) {
                                Text(lesson["title"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).lineLimit(2)
                                Text([lesson["program_name"].text, lesson["batch_name"].text, platformDate(lesson["open_at"].double, "d MMMM")]
                                    .filter { !$0.isEmpty }.joined(separator: " · ")).font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(1)
                            }
                            Spacer()
                            if pending > 0 { Pill(text: "\(pending) بانتظارك", color: Palette.brand) }
                        }
                    }
                }
            }
        }
        .task(id: staff.revision) { await load.load(path, staff) }
    }
}

struct VoiceLessonScreen: View {
    let id: String
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    @StateObject private var player = StaffVoicePlayer()
    @State private var tab = 0
    private var path: String { apiQuery("/api/staff-app", ["view": "voice_lesson", "id": id]) }
    var body: some View {
        let lesson = load.value["lesson"]
        let recorded = load.value["recorded"].rows
        let missing = load.value["missing"].rows
        VStack(spacing: 0) {
            DetailHeader(title: lesson["title"].text.nonempty ?? "تسجيلات الدرس", subtitle: "التسجيلات الصوتية")
            if load.value.exists {
                SegmentBar(items: [Segment(title: "سجّلوا", count: recorded.count), Segment(title: "لم يسجّلوا", count: missing.count)], selected: tab) { tab = $0 }
            }
            StaffScroll(refresh: { await load.load(path, staff) }) {
                LoadView(load: load, retry: { Task { await load.load(path, staff) } }) { _ in
                    if let question = lesson["audio_question"].text.nonempty {
                        StaffCard {
                            Text("السؤال الصوتي").font(Palette.font(13, bold: true)).foregroundStyle(Palette.greenDeep)
                            Text(question).font(Palette.font(15)).foregroundStyle(Palette.ink)
                        }
                    }
                    if tab == 0 {
                        if recorded.isEmpty { StaffEmpty(title: "لم يسجّل أحد بعد", subtitle: "ذكّر الطلاب من قائمة «لم يسجّلوا».", icon: "mic.slash") }
                        ForEach(recorded) { row in
                            let done = row["audio_reviewed_at"].double > 0
                            StaffCard {
                                HStack(spacing: 12) {
                                    StaffAvatar(name: row["full_name"].text, size: 40)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(row["full_name"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                                        Text(done ? "تمت مراجعته" : "بانتظار المراجعة").font(Palette.font(12, bold: true))
                                            .foregroundStyle(done ? Palette.greenDeep : Palette.brand)
                                    }
                                    Spacer()
                                    if !done {
                                        Button("تمّت") {
                                            staff.run("تمت المراجعة", then: { staff.invalidate("view=voice", "view=overview"); staff.changed() }) {
                                                try await staff.send("/api/voice-answers", "PATCH", ["progress_id": .string(row["progress_id"].text), "reviewed": .bool(true)])
                                            }
                                        }.font(Palette.font(14, bold: true)).foregroundStyle(Palette.greenDeep)
                                    }
                                }
                                VoiceControls(player: player, id: row["progress_id"].text, key: row["audio_key"].text)
                            }
                        }
                    } else {
                        if missing.isEmpty { StaffEmpty(title: "سجّل الجميع", subtitle: "كل الطلاب المطلوبين سجّلوا إجابتهم.") }
                        ForEach(missing) { person in
                            PersonRow(name: person["full_name"].text, subtitle: "لم يسجّل بعد", action: { staff.open(StaffRoute.student(person.id)) }) {
                                ContactButtons(whatsapp: person["whatsapp"].text, telegram: person["telegram_id"].text,
                                               message: "السلام عليكم \(greetingName(person["full_name"].text) ?? "")، نذكّرك بتسجيل إجابة السؤال الصوتي لدرس «\(lesson["title"].text)». بارك الله فيك.")
                            }
                        }
                    }
                }
            }
        }
        .task(id: staff.revision) { await load.load(path, staff) }
        .onDisappear { player.stop() }
    }
}

// MARK: - Questions

private struct QuestionsQueue: View {
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    @State private var filter = "pending"
    @State private var byLesson = false
    @State private var lesson: JSON?
    @State private var batch: String?
    @State private var matn: String?
    private var path: String {
        var p = ["filter": filter]
        if let lesson { p["lesson_id"] = lesson.id }
        if let batch { p["batch_id"] = batch }
        if let matn { p["matn_id"] = matn }
        return apiQuery("/api/lesson-comments/queue", p)
    }
    var body: some View {
        VStack(spacing: 0) {
            ChipRow {
                StaffChip(title: "بانتظار الإجابة", selected: filter == "pending" && !byLesson) { filter = "pending"; byLesson = false }
                StaffChip(title: "أُجيبت", selected: filter == "answered" && !byLesson) { filter = "answered"; byLesson = false }
                StaffChip(title: "الكل", selected: filter == "all" && !byLesson) { filter = "all"; byLesson = false }
                StaffChip(title: "حسب الدرس", selected: byLesson) { byLesson = true; lesson = nil; filter = "all" }
            }
            let batches = load.value["batches"].rows, matns = load.value["matns"].rows
            if !byLesson && (batches.count > 1 || matns.count > 1) {
                ChipRow {
                    if batches.count > 1 {
                        StaffChip(title: "كل الدفعات", selected: batch == nil) { batch = nil }
                        ForEach(batches) { b in StaffChip(title: b["name"].text, selected: batch == b.id) { batch = batch == b.id ? nil : b.id } }
                    }
                    if matns.count > 1 {
                        StaffChip(title: "كل المواد", selected: matn == nil) { matn = nil }
                        ForEach(matns) { m in StaffChip(title: m["name"].text, selected: matn == m.id) { matn = matn == m.id ? nil : m.id } }
                    }
                }
            }
            StaffScroll(refresh: { await load.load(path, staff) }) {
                LoadView(load: load, retry: { Task { await load.load(path, staff) } }) { value in
                    if byLesson && lesson == nil {
                        let lessons = value["lessons"].rows
                        if lessons.isEmpty { StaffEmpty(title: "لا دروس فيها أسئلة", subtitle: "حين يسأل الطلاب على درس يظهر هنا بعدد أسئلته.", icon: "book") }
                        ForEach(lessons) { l in
                            Button { lesson = l } label: {
                                HStack(spacing: 12) {
                                    IconBadge(icon: "book", size: 40)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(l["title"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).lineLimit(2)
                                        Text([l["program_name"].text, l["batch_name"].text].filter { !$0.isEmpty }.joined(separator: " · ")).font(Palette.font(12)).foregroundStyle(Palette.muted)
                                    }
                                    Spacer()
                                    if l["pending"].int > 0 { Pill(text: "\(l["pending"].int) تنتظر", color: Palette.amber) }
                                    Text("\(l["total"].int)").font(Palette.font(13, bold: true)).foregroundStyle(Palette.muted)
                                }.padding(14).background(Palette.paper, in: RoundedRectangle(cornerRadius: 18))
                            }.buttonStyle(PressStyle())
                        }
                    } else {
                        if let lesson {
                            Button { self.lesson = nil } label: { Label("كل الدروس · \(lesson["title"].text)", systemImage: "chevron.backward") }
                                .font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand)
                        }
                        let items = value["questions"].rows
                        if items.isEmpty {
                            StaffEmpty(title: filter == "pending" ? "لا أسئلة بانتظارك" : "لا أسئلة هنا", subtitle: "أسئلة طلابك على الدروس تظهر هنا فور طرحها.", icon: "questionmark.bubble")
                        }
                        ForEach(items) { question in QuestionCard(question: question) }
                    }
                }
            }
        }
        .task(id: "\(path)#\(staff.revision)") { await load.load(path, staff) }
    }
}

private struct QuestionCard: View {
    let question: JSON
    @EnvironmentObject private var staff: StaffContext
    var body: some View {
        StaffCard(action: { staff.open(StaffRoute.question(question)) }) {
            HStack(spacing: 10) {
                StaffAvatar(name: question["author_name"].text, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(question["author_name"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).lineLimit(1)
                    Text("\(question["lesson_title"].text) · \(relativeTime(question["created_at"].double))").font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer()
                if question["is_pinned"].flag { Image(systemName: "pin.fill").foregroundStyle(Palette.brand).accessibilityLabel("مثبّت") }
            }
            Text(question["content"].text).font(Palette.font(16)).foregroundStyle(Palette.ink).lineLimit(4)
            HStack(spacing: 6) {
                if question["is_answered"].flag { Pill(text: "أُجيب", color: Palette.greenDeep) } else { Pill(text: "بانتظار إجابتك", color: Palette.brand) }
                if question["reply_count"].int > 0 {
                    Pill(text: arabicCount(question["reply_count"].int, one: "رد واحد", two: "ردّان", few: "ردود", many: "ردًّا"), color: Palette.muted)
                }
                if let matn = question["matn_name"].text.nonempty { Pill(text: matn, color: Palette.muted) }
            }
        }
    }
}

struct QuestionThreadScreen: View {
    let question: JSON
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @StateObject private var load = StaffLoad()
    @State private var reply = ""
    @State private var confirmHide: JSON?
    @State private var authorized: Bool?
    private var path: String { apiQuery("/api/lesson-comments", ["lesson_id": question["lesson_id"].text]) }
    var body: some View {
        let comment = load.value["comments"].rows.first { $0.id == question.id }
        let pinned = comment?["is_pinned"].flag ?? question["is_pinned"].flag
        let answered = comment?["is_answered"].flag ?? question["is_answered"].flag
        let author = question["author_name"].text
        VStack(spacing: 0) {
            DetailHeader(title: question["lesson_title"].text, subtitle: "سؤال من \(author)") {
                Button {
                    staff.run(pinned ? "أُلغي التثبيت" : "ثُبّت السؤال", then: refresh) {
                        try await staff.send(apiQuery("/api/lesson-comments", ["id": question.id]), "PATCH", ["is_pinned": .bool(!pinned)])
                    }
                } label: {
                    Image(systemName: pinned ? "pin.fill" : "pin").foregroundStyle(pinned ? Palette.brand : Palette.muted).frame(width: 44, height: 44)
                }.accessibilityLabel(pinned ? "إلغاء التثبيت" : "تثبيت")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    StaffCard {
                        HStack(spacing: 10) {
                            StaffAvatar(name: author, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(author).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                                Text([question["program_name"].text, question["batch_name"].text, relativeTime(question["created_at"].double)]
                                    .filter { !$0.isEmpty }.joined(separator: " · ")).font(Palette.font(12)).foregroundStyle(Palette.muted)
                            }
                        }
                        Text(question["content"].text).font(Palette.font(17)).foregroundStyle(Palette.ink).textSelection(.enabled).padding(.top, 4)
                    }
                    if !load.value.exists { ErteqaaLoader(size: 34).frame(maxWidth: .infinity).padding(20) }
                    ForEach(comment?["replies"].rows ?? []) { item in replyBubble(item) }
                    VStack(alignment: .leading, spacing: 4) {
                        ToggleRow(title: "أُجيب عن السؤال", subtitle: "يُغلق تلقائيًا عند ردّك", isOn: answered) { value in
                            staff.run(nil, then: refresh) {
                                try await staff.send(apiQuery("/api/lesson-comments", ["id": question.id]), "PATCH", ["is_answered": .bool(value)])
                            }
                        }
                        Divider()
                        ToggleRow(title: "السماح لـ \(greetingName(author) ?? "الطالب") بالإجابة عن زملائه", subtitle: "صلاحية على مستوى البرنامج",
                                  isOn: authorized ?? question["answer_authorized"].flag) { value in
                            staff.run(value ? "مُنح صلاحية الإجابة" : "أُلغيت الصلاحية") {
                                try await staff.send("/api/lesson-answer-permissions", "POST", ["student_id": .string(question["author_id"].text),
                                                                                              "program_id": .string(question["program_id"].text), "allowed": .bool(value)])
                                authorized = value
                                staff.invalidate("lesson-comments/queue")
                            }
                        }
                        Divider()
                        Button { confirmHide = comment ?? question } label: {
                            Label("إخفاء السؤال عن الطلاب", systemImage: "eye.slash").font(Palette.font(14, bold: true)).foregroundStyle(Palette.danger)
                        }.padding(.vertical, 6)
                    }.padding(14).background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
                }.padding(16).frame(maxWidth: 720).frame(maxWidth: .infinity)
            }.scrollDismissesKeyboard(.interactively)
            HStack(spacing: 8) {
                TextField("اكتب إجابتك…", text: $reply, axis: .vertical).lineLimit(1...5).font(Palette.font(16))
                    .padding(12).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 20))
                    .accessibilityIdentifier("thread.input")
                Button {
                    let text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                    staff.run("أُرسلت الإجابة وأُبلغ الطالب", then: { reply = ""; refresh() }) {
                        try await staff.send("/api/lesson-comments", "POST", ["lesson_id": .string(question["lesson_id"].text),
                                                                             "parent_id": .string(question.id), "content": .string(text)])
                    }
                } label: {
                    ZStack {
                        Circle().fill(Palette.brand)
                        if staff.busy { ErteqaaLoader(size: 20, color: .white, accent: .white.opacity(0.75)) } else { Image(systemName: "paperplane.fill").foregroundStyle(.white).flipsForRightToLeftLayoutDirection(true) }
                    }.frame(width: 50, height: 50)
                }.disabled(reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || staff.busy)
                    .accessibilityLabel("إرسال الإجابة").accessibilityIdentifier("thread.send")
            }.padding(.horizontal, 12).padding(.vertical, 8).background(Palette.paper)
        }
        .task(id: staff.revision) { await load.load(path, staff) }
        .confirmationDialog("إخفاء عن الطلاب؟", isPresented: Binding(get: { confirmHide != nil }, set: { if !$0 { confirmHide = nil } }), titleVisibility: .visible) {
            Button("إخفاء", role: .destructive) {
                guard let target = confirmHide else { return }
                staff.run("أُخفي", then: {
                    if target.id == question.id { staff.invalidate("lesson-comments/queue", "view=overview"); staff.changed(); dismiss() } else { refresh() }
                }) {
                    try await staff.send(apiQuery("/api/lesson-comments", ["id": target.id]), "PATCH", ["is_hidden": .bool(true)])
                }
            }
        } message: { Text("يبقى ظاهرًا للمشرفين والإدارة فقط، ويمكن إظهاره لاحقًا.") }
    }
    private func refresh() {
        staff.invalidate("lesson-comments")
        staff.changed()
    }
    @ViewBuilder private func replyBubble(_ item: JSON) -> some View {
        let isStaff = item["author_role"].text != "STUDENT"
        let hidden = item["is_hidden"].flag
        HStack {
            if !isStaff { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 4) {
                Text(item["author_name"].text + (hidden ? " · مخفي" : "")).font(Palette.font(12, bold: true))
                    .foregroundStyle(isStaff ? Palette.brand : Palette.greenDeep)
                Text(item["content"].text).font(Palette.font(15)).foregroundStyle(Palette.ink).textSelection(.enabled)
                HStack {
                    Text(relativeTime(item["created_at"].double)).font(Palette.font(11)).foregroundStyle(Palette.muted)
                    Spacer()
                    Button(hidden ? "إظهار" : "إخفاء") {
                        if hidden {
                            staff.run("أُظهر الرد", then: refresh) {
                                try await staff.send(apiQuery("/api/lesson-comments", ["id": item.id]), "PATCH", ["is_hidden": .bool(false)])
                            }
                        } else { confirmHide = item }
                    }.font(Palette.font(12, bold: true)).foregroundStyle(Palette.muted)
                }
            }
            .padding(12).frame(maxWidth: 340, alignment: .leading)
            .background(hidden ? Palette.sand : isStaff ? Palette.indigoSoft : Palette.paper, in: RoundedRectangle(cornerRadius: 18))
            if isStaff { Spacer(minLength: 40) }
        }
    }
}

// MARK: - Requests (managers)

private struct RequestsQueue: View {
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var retry = StaffLoad()
    @StateObject private var withdrawal = StaffLoad()
    @StateObject private var tasks = StaffLoad()
    @State private var decided: Set<String> = []
    @State private var returning: JSON?
    @State private var note = ""
    @State private var confirm: PendingConfirm?
    var body: some View {
        let retries = retry.value.rows.filter { !decided.contains($0.id) }
        let withdrawals = withdrawal.value.rows.filter { !decided.contains($0.id) }
        let handed = tasks.value["submissions"].rows.filter { !decided.contains($0.id) }
        StaffScroll(refresh: reload) {
            LoadView(load: staff.manages ? retry : tasks, retry: { Task { await reload() } }) { _ in
                if retries.isEmpty && withdrawals.isEmpty && handed.isEmpty {
                    StaffEmpty(title: "لا طلبات معلّقة", subtitle: staff.manages ? "طلبات إعادة الاختبار والانسحاب والمهام المسلّمة تظهر هنا." : "المهام التي يسلّمها طلابك تظهر هنا لتعتمدها.", icon: "tray")
                }
                if !handed.isEmpty { SectionTitle(title: "مهام مسلّمة (\(handed.count))") }
                ForEach(handed) { task in
                    StaffCard {
                        PersonHeader(name: task["student_name"].text, subtitle: "\(task["title"].text) · \(relativeTime(task["completed_at"].double))")
                        HStack(spacing: 6) {
                            Pill(text: "+\(task["points"].int) نقطة")
                            Pill(text: task["program_name"].text, color: Palette.muted)
                        }
                        if let proof = task["proof_text"].text.nonempty {
                            Text(proof).font(Palette.font(15)).foregroundStyle(Palette.ink)
                                .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 14))
                        }
                        DecisionButtons(approve: { decideTask(task.id, approve: true, note: "") }, reject: { note = ""; returning = task })
                    }.accessibilityIdentifier("task.\(task.id)")
                }
                if !retries.isEmpty { SectionTitle(title: "إعادة اختبار (\(retries.count))") }
                ForEach(retries) { request in
                    let name = request["student_name"].text
                    StaffCard {
                        PersonHeader(name: name, subtitle: "\(request["quiz_title"].text) · \(relativeTime(request["created_at"].double))")
                        HStack(spacing: 6) {
                            Pill(text: request["request_type"].text == "MISSED_DEADLINE" ? "فاته الموعد" : "إعادة بعد أداء", color: Palette.brand)
                            if request["previous_score"].exists {
                                Pill(text: "الدرجة السابقة \(percent(request["previous_score"].int))",
                                     color: request["previous_passed"].flag ? Palette.greenDeep : Palette.danger)
                            }
                            Pill(text: request["program_name"].text, color: Palette.muted)
                        }
                        if let reason = request["reason"].text.nonempty { Text("«\(reason)»").font(Palette.font(15)).foregroundStyle(Palette.ink) }
                        DecisionButtons(approve: {
                            decide(request.id, "/api/quiz-retry", true, "اعتُمدت فرصة الإعادة وأُبلغ الطالب")
                        }, reject: {
                            confirm = PendingConfirm(title: "رفض طلب \(name)؟", message: "سيصل الطالب إشعار بالرفض.") {
                                decide(request.id, "/api/quiz-retry", false, "رُفض الطلب")
                            }
                        })
                    }
                }
                if !withdrawals.isEmpty { SectionTitle(title: "انسحاب من مسار (\(withdrawals.count))") }
                ForEach(withdrawals) { request in
                    let name = request["student_name"].text
                    StaffCard {
                        HStack {
                            PersonHeader(name: name, subtitle: [request["track_name"].text, request["program_name"].text].filter { !$0.isEmpty }.joined(separator: " · "))
                            Spacer()
                            ContactButtons(whatsapp: request["student_wa"].text, telegram: request["student_tg"].text)
                        }
                        if let reason = request["reason"].text.nonempty { Text("«\(reason)»").font(Palette.font(15)).foregroundStyle(Palette.ink) }
                        DecisionButtons(approve: {
                            confirm = PendingConfirm(title: "اعتماد انسحاب \(name)؟", message: "يُنقل الطالب خارج المسار «\(request["track_name"].text)».") {
                                decide(request.id, "/api/track-withdrawal", true, "اعتُمد الانسحاب")
                            }
                        }, reject: { decide(request.id, "/api/track-withdrawal", false, "رُفض الطلب") })
                    }
                }
            }
        }
        .task(id: staff.revision) { await reload() }
        .confirmationDialog(confirm?.title ?? "", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
            Button("تأكيد") { confirm?.run() }
        } message: { Text(confirm?.message ?? "") }
        .alert("إعادة «\(returning?["title"].text ?? "")»", isPresented: Binding(get: { returning != nil }, set: { if !$0 { returning = nil } })) {
            TextField("ملاحظة للطالب", text: $note)
            Button("أعدها بالملاحظة") { if let task = returning { decideTask(task.id, approve: false, note: note.trimmingCharacters(in: .whitespacesAndNewlines)) } }
            Button("إلغاء", role: .cancel) {}
        } message: { Text("يرى الطالب ملاحظتك ويعدّل المهمة ثم يسلّمها من جديد.") }
    }
    private func reload() async {
        await tasks.load("/api/mobile/staff-tasks", staff)
        guard staff.manages else { return }
        await retry.load("/api/quiz-retry", staff)
        await withdrawal.load("/api/track-withdrawal", staff)
    }
    private func decideTask(_ id: String, approve: Bool, note: String) {
        withAnimation { _ = decided.insert(id) }
        Task {
            do {
                var body: [String: JSON] = ["id": .string(id), "approve": .bool(approve)]
                if !note.isEmpty { body["note"] = .string(note) }
                try await staff.send("/api/mobile/staff-tasks", "POST", body)
                staff.notify(approve ? "اعتُمدت المهمة وأُضيفت نقاطها" : "أُعيدت المهمة إلى الطالب بملاحظتك")
                staff.invalidate("staff-tasks", "view=overview")
                staff.changed()
            } catch {
                withAnimation { _ = decided.remove(id) }
                staff.notify(staffMessage(error))
            }
        }
    }
    private func decide(_ id: String, _ route: String, _ approve: Bool, _ success: String) {
        withAnimation { _ = decided.insert(id) }
        Task {
            do {
                try await staff.send(apiQuery(route, ["id": id]), "PATCH", ["status": .string(approve ? "APPROVED" : "REJECTED")])
                staff.notify(success)
                staff.invalidate("quiz-retry", "track-withdrawal", "view=overview")
                staff.changed()
            } catch {
                withAnimation { _ = decided.remove(id) }
                staff.notify(staffMessage(error))
            }
        }
    }
}

struct PendingConfirm {
    let title: String
    let message: String
    let run: () -> Void
}

struct PersonHeader: View {
    let name: String
    let subtitle: String
    var body: some View {
        HStack(spacing: 10) {
            StaffAvatar(name: name, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).lineLimit(1)
                Text(subtitle).font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(2)
            }
        }
    }
}

private struct DecisionButtons: View {
    var approve: () -> Void
    var reject: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            OutlineButton(title: "رفض", tone: Palette.danger, action: reject).frame(maxWidth: 130)
            StaffButton(title: "اعتماد", icon: "checkmark", tone: Palette.greenFill, action: approve)
        }.padding(.top, 4)
    }
}
