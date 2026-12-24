import SwiftUI
import UniformTypeIdentifiers

/// «المحتوى»: lessons, quizzes and (for managers) the question bank.
struct StaffContentScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @State private var program: String?
    var body: some View {
        var segments = [Segment(title: "الدروس"), Segment(title: "الاختبارات")]
        if staff.manages { segments.append(Segment(title: "بنك الأسئلة")) }
        let segment = min(staff.contentSegment, segments.count - 1)
        return VStack(spacing: 0) {
            StaffHeader(title: "المحتوى", subtitle: staff.manages ? nil : "عرض فقط · التعديل لمدير البرنامج") { StaffHeaderActions() }
            SegmentBar(items: segments, selected: segment) { staff.contentSegment = $0 }
            if let programs = staff.overview?.programs, programs.count > 1 {
                ChipRow {
                    StaffChip(title: "كل البرامج", selected: program == nil) { program = nil }
                    ForEach(programs) { p in StaffChip(title: p.name, selected: program == p.id) { program = p.id } }
                }
            }
            switch segment {
            case 0: LessonsList(programID: program)
            case 1: QuizzesList(programID: program)
            default: BankList(programID: program)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if staff.manages {
                FloatingAction(title: segment == 0 ? "درس جديد" : segment == 1 ? "اختبار جديد" : "سؤال جديد") {
                    switch segment {
                    case 0: staff.open(StaffRoute.lessonEdit(nil))
                    case 1: staff.open(StaffRoute.quizEdit(nil))
                    default: staff.open(StaffRoute.bankEdit(nil))
                    }
                }.accessibilityIdentifier("content.new")
            }
        }
    }
}

// MARK: - Lessons

private struct LessonsList: View {
    let programID: String?
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    @State private var query = ""
    var body: some View {
        let now = Date().timeIntervalSince1970
        let shown = load.value.rows.filter {
            (programID == nil || $0["program_id"].text == programID) && matchesSearch(query, $0["title"].text, $0["matn_name"].text, $0["description"].text)
        }
        let upcoming = shown.filter { $0["open_at"].double > now }.sorted { $0["open_at"].double < $1["open_at"].double }
        let opened = shown.filter { $0["open_at"].double <= now }.sorted { $0["open_at"].double > $1["open_at"].double }
        VStack(spacing: 0) {
            SearchField(text: $query, prompt: "ابحث في الدروس…")
            StaffScroll(refresh: { await load.load("/api/lessons", staff) }) {
                LoadView(load: load, retry: { Task { await load.load("/api/lessons", staff) } }) { _ in
                    if shown.isEmpty { StaffEmpty(title: "لا دروس", subtitle: "الدروس التي تنشئها أو تُسند إليك تظهر هنا.", icon: "books.vertical") }
                    if !upcoming.isEmpty { SectionTitle(title: "مجدولة (\(upcoming.count))") }
                    ForEach(upcoming) { LessonRowCard(lesson: $0, now: now) }
                    if !opened.isEmpty { SectionTitle(title: "مفتوحة (\(opened.count))") }
                    ForEach(opened) { LessonRowCard(lesson: $0, now: now) }
                }
            }
        }
        .task(id: staff.revision) { await load.load("/api/lessons", staff) }
    }
}

private struct LessonRowCard: View {
    let lesson: JSON
    let now: Double
    @EnvironmentObject private var staff: StaffContext
    var body: some View {
        let program = staff.overview?.program(lesson["program_id"].text)
        let place = [lesson["matn_name"].text, program?.batch(lesson["batch_id"].text.nonempty)?["name"].text ?? "",
                     program?.track(lesson["track_id"].text.nonempty)?["name"].text ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        let openAt = lesson["open_at"].double
        StaffCard(padding: 14, action: { staff.open(StaffRoute.lesson(lesson.id)) }) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(lesson["title"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).lineLimit(2)
                    Text(place.isEmpty ? (program?.name ?? "") : place).font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer()
                if openAt > 0 {
                    Pill(text: openAt > now ? "يُفتح \(platformDate(openAt, "d MMM"))" : platformDate(openAt, "d MMM"),
                         color: openAt > now ? Palette.greenDeep : Palette.brand)
                }
            }
            HStack(spacing: 10) {
                if !lesson["video_key"].text.isEmpty || !lesson["video_url"].text.isEmpty { mark("play.circle", Palette.brand, "مقطع") }
                if !lesson["audio_key"].text.isEmpty { mark("headphones", Palette.greenDeep, "صوت") }
                if !lesson["pdf_key"].text.isEmpty { mark("doc.richtext", Palette.brand, "ملف") }
                if lesson["image_keys"].text.count > 4 { mark("photo", Palette.greenDeep, "صور") }
                if !lesson["audio_question"].text.isEmpty { mark("mic", Palette.brand, "سؤال صوتي") }
            }
        }
    }
    private func mark(_ icon: String, _ tone: Color, _ label: String) -> some View {
        Image(systemName: icon).font(.system(size: 15)).foregroundStyle(tone).accessibilityLabel(label)
    }
}

struct LessonDetailScreen: View {
    let id: String
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @StateObject private var lessons = StaffLoad()
    @StateObject private var stats = StaffLoad()
    @State private var confirmDelete = false
    var body: some View {
        let lesson = lessons.value.rows.first { $0.id == id }
        let program = staff.overview?.program(lesson?["program_id"].text)
        let canEdit = staff.manages && program != nil && (program?.managed == true || staff.role == .admin)
        VStack(spacing: 0) {
            DetailHeader(title: lesson?["title"].text ?? "الدرس", subtitle: program?.name) {
                if canEdit, let lesson {
                    Button { staff.open(StaffRoute.lessonEdit(lesson)) } label: {
                        Image(systemName: "square.and.pencil").foregroundStyle(Palette.brand).frame(width: 44, height: 44)
                    }.accessibilityLabel("تعديل الدرس")
                }
            }
            if let lesson {
                StaffScroll(refresh: { await stats.load(statsPath, staff) }) {
                    StaffCard {
                        if lesson["open_at"].double > 0 { StatLine(icon: "calendar", label: "موعد الفتح", value: platformDate(lesson["open_at"].double)) }
                        if let matn = lesson["matn_name"].text.nonempty { StatLine(icon: "book", label: "المتن", value: matn) }
                        StatLine(icon: "person.3", label: "النطاق", value: scope(lesson, program))
                        if let description = lesson["description"].text.nonempty {
                            Text(description).font(Palette.font(14)).foregroundStyle(Palette.muted).lineLimit(6)
                        }
                    }
                    LoadView(load: stats, retry: { Task { await stats.load(statsPath, staff) } }) { s in
                        let enrolled = s["enrolled"].int, completed = s["completed"].int
                        StaffCard {
                            HStack(spacing: 14) {
                                ProgressRing(fraction: enrolled > 0 ? Double(completed) / Double(enrolled) : 0, size: 74, line: 7)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("أتمّه \(completed) من \(enrolled)").font(Palette.font(18, bold: true)).foregroundStyle(Palette.ink)
                                    Text("\(s["on_time"].int) في موعده" + (s["avg_rating"].exists ? " · التقييم \(s["avg_rating"].text) من 5" : ""))
                                        .font(Palette.font(13)).foregroundStyle(Palette.muted)
                                }
                            }
                            stepStat("شاهدوا المقطع", s["video_done"].int, enrolled)
                            stepStat("قرؤوا الملف", s["pdf_done"].int, enrolled)
                            stepStat("سجّلوا الإجابة", s["audio_done"].int, enrolled)
                            stepStat("حلّوا الأسئلة", s["quiz_done"].int, enrolled)
                        }
                    }
                    HStack(spacing: 10) {
                        OutlineButton(title: "الحضور", icon: "checklist") { staff.open(StaffRoute.attendance(id)) }
                        if !lesson["audio_question"].text.isEmpty {
                            OutlineButton(title: "التسجيلات", icon: "mic") { staff.open(StaffRoute.voiceLesson(id)) }
                        }
                    }
                    if canEdit {
                        Button { confirmDelete = true } label: {
                            Label("حذف الدرس", systemImage: "trash").font(Palette.font(15, bold: true)).foregroundStyle(Palette.danger)
                        }.padding(.top, 6)
                    }
                }
            } else if lessons.value.exists {
                StaffEmpty(title: "الدرس غير متاح", subtitle: "ربما حُذف أو هو خارج صلاحياتك.", icon: "magnifyingglass").padding(16)
                Spacer()
            } else {
                ErteqaaLoader(size: 34).padding(40)
                Spacer()
            }
        }
        .task(id: staff.revision) {
            await lessons.load("/api/lessons", staff)
            await stats.load(statsPath, staff)
        }
        .confirmationDialog("حذف «\(lesson?["title"].text ?? "")»؟", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("حذف", role: .destructive) {
                staff.run("حُذف الدرس", then: { staff.invalidate("/api/lessons", "view=overview", "view=attendance"); staff.changed(); dismiss() }) {
                    try await staff.send(apiQuery("/api/lessons", ["id": id]), "DELETE")
                }
            }
        } message: { Text("يُحذف الدرس وتقدّم الطلاب فيه نهائيًا.") }
    }
    private var statsPath: String { "/api/lessons/\(id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id)/stats" }
    private func scope(_ lesson: JSON, _ program: StaffProgram?) -> String {
        let parts = [program?.batch(lesson["batch_id"].text.nonempty)?["name"].text ?? "", program?.track(lesson["track_id"].text.nonempty)?["name"].text ?? ""]
            .filter { !$0.isEmpty }
        return parts.isEmpty ? "كل الدفعات" : parts.joined(separator: " · ")
    }
    private func stepStat(_ label: String, _ value: Int, _ whole: Int) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(label).font(Palette.font(13)).foregroundStyle(Palette.muted)
                Spacer()
                Text("\(value)").font(Palette.font(14, bold: true)).foregroundStyle(Palette.ink)
            }
            RatioBar(value: value, whole: whole)
        }.padding(.vertical, 2)
    }
}

/// One multiple-choice question inside a lesson.
private struct InlineDraft: Identifiable {
    let id = UUID()
    var text = ""
    var options = ["", "", "", ""]
    var correct = 0
}

struct LessonEditor: View {
    let item: JSON?
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var ready = false
    @State private var programID: String?
    @State private var batch: String?
    @State private var track: String?
    @State private var matn: String?
    @State private var title = ""
    @State private var description = ""
    @State private var openAt: Double?
    @State private var videoKey: String?
    @State private var videoURL = ""
    @State private var audioKey: String?
    @State private var pdfKey: String?
    @State private var audioQuestion = ""
    @State private var order = "0"
    @State private var images: [String] = []
    @State private var allBatches = false
    @State private var inline: [InlineDraft] = []
    @State private var inlineReady = false
    var body: some View {
        let programs = staff.overview?.managedPrograms ?? []
        let program = programs.first { $0.id == programID }
        let needsScopeConfirm = program.map { !$0.batches.isEmpty } == true && batch == nil
        let valid = program != nil && !title.trimmingCharacters(in: .whitespaces).isEmpty && (!needsScopeConfirm || allBatches)
        FormScreen(title: item == nil ? "درس جديد" : "تعديل الدرس", subtitle: program?.name, save: item == nil ? "إنشاء الدرس" : "حفظ التعديلات",
                   valid: valid, onSave: { save(needsScopeConfirm: needsScopeConfirm) }) {
            FormGroup(title: "المكان") {
                PickerField(label: "البرنامج", choices: programs.map { Choice(id: $0.id, name: $0.name) }, value: programID, enabled: item == nil) {
                    programID = $0; batch = nil; track = nil; matn = nil
                }
                if let program {
                    if !program.batches.isEmpty {
                        PickerField(label: "الدفعة", choices: [Choice(id: nil, name: "كل الدفعات")] + program.batchChoices, value: batch) { batch = $0; track = nil }
                    }
                    if needsScopeConfirm {
                        ToggleRow(title: "متاح لجميع دفعات البرنامج", subtitle: "أكّد ذلك، أو اختر دفعة.", isOn: allBatches) { allBatches = $0 }
                    }
                    if !program.tracksFor(batch).isEmpty {
                        PickerField(label: "المسار", choices: [Choice(id: nil, name: "كل المسارات")] + program.trackChoices(batch), value: track) { track = $0 }
                    }
                    if !program.matns.isEmpty {
                        PickerField(label: "المتن", choices: [Choice(id: nil, name: "بدون متن")] + program.matnChoices, value: matn) { matn = $0 }
                    }
                }
            }
            FormGroup(title: "الدرس") {
                FormField(text: $title, label: "عنوان الدرس")
                FormField(text: $description, label: "وصف مختصر (اختياري)", lines: 3)
                DateTimeField(label: "موعد الفتح", value: openAt) { openAt = $0 }
            }
            FormGroup(title: "المواد") {
                UploadField(label: "مقطع مرئي", key: videoKey, kind: "video", types: [.movie, .video, .mpeg4Movie], icon: "film") { videoKey = $0 }
                FormField(text: $videoURL, label: "أو رابط يوتيوب", keyboard: .URL)
                UploadField(label: "تسجيل صوتي", key: audioKey, kind: "audio", types: [.audio], icon: "waveform") { audioKey = $0 }
                UploadField(label: "ملف PDF", key: pdfKey, kind: "pdf", types: [.pdf], icon: "doc.richtext") { pdfKey = $0 }
            }
            FormGroup(title: "الترتيب والصور") {
                FormField(text: $order, label: "ترتيب الدرس", keyboard: .numberPad, hint: "الأصغر يظهر أولًا")
                // Pictures of the lesson (pages of a text, a board…), read in the student's book reader.
                ForEach(Array(images.enumerated()), id: \.offset) { index, key in
                    HStack {
                        Image(systemName: "photo").foregroundStyle(Palette.brand)
                        Text("صورة \(index + 1)").font(Palette.font(14)).foregroundStyle(Palette.ink)
                        Spacer()
                        Text(String(key.split(separator: "/").last ?? "").prefix(24)).font(Palette.font(11)).foregroundStyle(Palette.muted).lineLimit(1)
                        Button { images.remove(at: index) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted) }
                            .buttonStyle(.plain).accessibilityLabel("إزالة الصورة")
                    }
                }
                if images.count < 30 {
                    UploadField(label: images.isEmpty ? "صور الدرس (اختياري)" : "إضافة صورة", key: nil, kind: "image", types: [.image], icon: "photo.badge.plus") { key in
                        if let key, !images.contains(key) { images.append(key) }
                    }
                }
            }
            FormGroup(title: "السؤال الصوتي") {
                FormField(text: $audioQuestion, label: "اطلب من الطالب تسجيل إجابة (اختياري)", lines: 2,
                          hint: "عند كتابته يسجّل الطلاب إجابتهم صوتيًا وتصلك للمراجعة.")
            }
            FormGroup(title: "أسئلة الدرس (\(inline.count))") {
                if !inlineReady { HStack { ErteqaaLoader(size: 22); Text("جارٍ تحميل الأسئلة…").font(Palette.font(14)).foregroundStyle(Palette.muted) } }
                ForEach($inline) { $question in
                    InlineQuestionEditor(index: inline.firstIndex { $0.id == question.id } ?? 0, question: $question) {
                        inline.removeAll { $0.id == question.id }
                    }
                }
                if inlineReady {
                    OutlineButton(title: "سؤال اختيار من متعدد", icon: "plus") { inline.append(InlineDraft()) }
                }
            }
        }
        .task { await prepare(programs) }
    }

    private func prepare(_ programs: [StaffProgram]) async {
        guard !ready else { return }
        ready = true
        guard let item else { programID = programs.count == 1 ? programs[0].id : nil; inlineReady = true; return }
        programID = item["program_id"].text; batch = item["batch_id"].text.nonempty; track = item["track_id"].text.nonempty
        matn = item["matn_id"].text.nonempty; title = item["title"].text; description = item["description"].text
        openAt = item["open_at"].double > 0 ? item["open_at"].double : nil
        videoKey = item["video_key"].text.nonempty; videoURL = item["video_url"].text; audioKey = item["audio_key"].text.nonempty
        pdfKey = item["pdf_key"].text.nonempty; audioQuestion = item["audio_question"].text
        order = "\(item["order_index"].int)"
        let keys = item["image_keys"].rows.isEmpty ? ((try? JSON.decode(Data(item["image_keys"].text.utf8)))?.rows ?? []) : item["image_keys"].rows
        images = keys.map(\.text).filter { !$0.isEmpty }
        allBatches = item["batch_id"].text.isEmpty
        if let value = try? await staff.get(apiQuery("/api/questions", ["lesson_id": item.id])) {
            inline = value["questions"].rows.map { q in
                var options = optionList(q["options_json"])
                if options.count < 2 { options += Array(repeating: "", count: 2 - options.count) }
                return InlineDraft(text: q["text"].text, options: options, correct: q["correct_answer"].int)
            }
            inlineReady = true
        }
    }

    private func save(needsScopeConfirm: Bool) {
        var payload: [String: JSON] = [
            "batch_id": batch.json, "track_id": track.json, "matn_id": matn.json,
            "title": .string(title.trimmingCharacters(in: .whitespacesAndNewlines)),
            "description": description.trimmingCharacters(in: .whitespacesAndNewlines).nonempty.json,
            "open_at": openAt.map { JSON.number($0) } ?? .null,
            "video_key": videoKey.json, "video_url": videoURL.trimmingCharacters(in: .whitespaces).nonempty.json,
            "audio_key": audioKey.json, "pdf_key": pdfKey.json,
            "audio_question": audioQuestion.trimmingCharacters(in: .whitespacesAndNewlines).nonempty.json,
            "order_index": .number(Double(Int(order) ?? 0)), "image_keys": .array(images.map { .string($0) }),
        ]
        if needsScopeConfirm && allBatches { payload["confirm_general_scope"] = .bool(true) }
        if inlineReady {
            let ready = inline.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty && $0.options.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count >= 2 }
            payload["inline_questions"] = .array(ready.map { q in
                let options = q.options.map { $0.trimmingCharacters(in: .whitespaces) }
                let kept = options.filter { !$0.isEmpty }
                let correct = options.prefix(q.correct + 1).filter { !$0.isEmpty }.count - 1
                return JSON.object(["text": .string(q.text.trimmingCharacters(in: .whitespacesAndNewlines)), "options": .array(kept.map { .string($0) }),
                                "correct": .number(Double(max(0, correct))), "type": .string("MCQ"), "difficulty": .string("MEDIUM")])
            })
        }
        let method: String
        if let item { payload["id"] = .string(item.id); method = "PATCH" } else { payload["program_id"] = programID.json; method = "POST" }
        let body = payload
        staff.run(item == nil ? "أُنشئ الدرس" : "حُفظ الدرس", then: {
            staff.invalidate("/api/lessons", "/stats", "view=overview", "view=voice", "view=attendance"); staff.changed(); dismiss()
        }) {
            try await staff.send("/api/lessons", method, body)
        }
    }
}

/// The options of a bank or lesson question, stored as a JSON string or array.
func optionList(_ value: JSON) -> [String] {
    if case .array(let rows) = value { return rows.map(\.text) }
    guard let data = value.text.data(using: .utf8), let parsed = try? JSON.decode(data) else { return [] }
    return parsed.rows.map(\.text)
}

private struct InlineQuestionEditor: View {
    let index: Int
    @Binding var question: InlineDraft
    var remove: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("السؤال \(index + 1)").font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand)
                Spacer()
                Button(action: remove) { Image(systemName: "trash").foregroundStyle(Palette.danger).frame(width: 44, height: 44) }
                    .buttonStyle(.plain).accessibilityLabel("حذف السؤال")
            }
            FormField(text: $question.text, label: "نص السؤال", lines: 2)
            OptionsEditor(options: $question.options, correct: $question.correct)
        }.padding(12).overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.sand))
    }
}

/// Choices with the correct one marked by the circle beside it.
private struct OptionsEditor: View {
    @Binding var options: [String]
    @Binding var correct: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(options.indices, id: \.self) { index in
                HStack(spacing: 8) {
                    Button { correct = index } label: {
                        Image(systemName: correct == index ? "checkmark.circle.fill" : "circle").font(.system(size: 22))
                            .foregroundStyle(correct == index ? Palette.greenDeep : Palette.muted)
                    }.buttonStyle(.plain).accessibilityLabel("الإجابة الصحيحة: الخيار \(index + 1)")
                    TextField("الخيار \(index + 1)", text: Binding(get: { index < options.count ? options[index] : "" },
                                                                 set: { if index < options.count { options[index] = $0 } }))
                        .font(Palette.font(15)).padding(10).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.sand))
                }
            }
            Text("اختر الدائرة بجانب الإجابة الصحيحة.").font(Palette.font(12)).foregroundStyle(Palette.muted)
        }
    }
}

// MARK: - Quizzes

private func quizWindow(_ quiz: JSON, _ now: Double) -> (String, Color) {
    let openAt = quiz["open_at"].double, closeAt = quiz["close_at"].double
    if openAt > now { return ("يُفتح \(platformDate(openAt, "d MMM"))", Palette.brand) }
    if closeAt > 0 && closeAt < now { return ("مغلق", Palette.muted) }
    return ("مفتوح الآن", Palette.greenDeep)
}

/// The question split of a quiz: matn groups with easy/medium/hard counts.
private struct SplitDraft: Identifiable {
    let id = UUID()
    var matn: String?
    var section: String?
    var easy: Int
    var medium: Int
    var hard: Int
    var total: Int { easy + medium + hard }
}

/// The quiz's stored settings: question splits, and the matn shown on its certificate.
private func quizConfig(_ quiz: JSON) -> JSON {
    if case .object = quiz["config_json"] { return quiz["config_json"] }
    return quiz["config_json"].text.data(using: .utf8).flatMap { try? JSON.decode($0) } ?? .null
}
private func quizSplits(_ quiz: JSON) -> [SplitDraft] {
    let config = quizConfig(quiz)
    func pick(_ row: JSON, _ lower: String, _ upper: String) -> Int { row[lower].int > 0 ? row[lower].int : row[upper].int }
    let splits = config["matn_splits"].rows.map {
        SplitDraft(matn: $0["matn_id"].text.nonempty, section: $0["matn_section_id"].text.nonempty,
                   easy: pick($0, "easy", "EASY"), medium: pick($0, "medium", "MEDIUM"), hard: pick($0, "hard", "HARD"))
    }
    if !splits.isEmpty { return splits }
    let d = config["difficulty_split"]
    let all = SplitDraft(matn: "*", section: "*", easy: d["EASY"].int, medium: d["MEDIUM"].int, hard: d["HARD"].int)
    return all.total > 0 ? [all] : []
}

private struct QuizzesList: View {
    let programID: String?
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    var body: some View {
        let now = Date().timeIntervalSince1970
        let shown = load.value["quizzes"].rows.filter { programID == nil || $0["program_id"].text == programID }
        StaffScroll(refresh: { await load.load("/api/quizzes", staff) }) {
            LoadView(load: load, retry: { Task { await load.load("/api/quizzes", staff) } }) { _ in
                if shown.isEmpty { StaffEmpty(title: "لا اختبارات", subtitle: "الاختبارات تظهر هنا مع نتائجها.", icon: "checkmark.seal") }
                ForEach(shown) { quiz in
                    let window = quizWindow(quiz, now)
                    let count = quizSplits(quiz).reduce(0) { $0 + $1.total }
                    let minutes = quiz["duration_minutes"].int > 0 ? quiz["duration_minutes"].int : 30
                    StaffCard(padding: 14, action: { staff.open(StaffRoute.quiz(quiz.id)) }) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(quiz["title"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).lineLimit(2)
                                Text("\(quiz["program_name"].text) · \(count) سؤالًا · \(minutes) دقيقة").font(Palette.font(12)).foregroundStyle(Palette.muted)
                            }
                            Spacer()
                            Pill(text: window.0, color: window.1)
                        }
                        if quiz["is_final"].flag { Pill(text: "اختبار نهائي", color: Palette.brand) }
                    }
                }
            }
        }
        .task(id: staff.revision) { await load.load("/api/quizzes", staff) }
    }
}

struct QuizStatsScreen: View {
    let id: String
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @StateObject private var list = StaffLoad()
    @StateObject private var stats = StaffLoad()
    @State private var confirmDelete = false
    private var statsPath: String { "/api/quizzes/\(id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id)/stats" }
    var body: some View {
        let quiz = list.value["quizzes"].rows.first { $0.id == id }
        let program = staff.overview?.program(quiz?["program_id"].text)
        let canEdit = staff.manages && program != nil && (program?.managed == true || staff.role == .admin)
        VStack(spacing: 0) {
            DetailHeader(title: quiz?["title"].text ?? "الاختبار", subtitle: quiz?["program_name"].text) {
                if canEdit, let quiz {
                    Button { staff.open(StaffRoute.quizEdit(quiz)) } label: {
                        Image(systemName: "square.and.pencil").foregroundStyle(Palette.brand).frame(width: 44, height: 44)
                    }.accessibilityLabel("تعديل الاختبار")
                }
            }
            StaffScroll(refresh: { await stats.load(statsPath, staff) }) {
                if let quiz {
                    let window = quizWindow(quiz, Date().timeIntervalSince1970)
                    StaffCard {
                        HStack { Pill(text: window.0, color: window.1); if quiz["is_final"].flag { Pill(text: "نهائي", color: Palette.brand) } }
                        if quiz["open_at"].double > 0 { StatLine(icon: "calendar", label: "يُفتح", value: platformDate(quiz["open_at"].double)) }
                        if quiz["close_at"].double > 0 { StatLine(icon: "calendar.badge.clock", label: "يُغلق", value: platformDate(quiz["close_at"].double)) }
                        StatLine(icon: "timer", label: "المدة", value: "\(quiz["duration_minutes"].int > 0 ? quiz["duration_minutes"].int : 30) دقيقة")
                        StatLine(icon: "flag", label: "درجة النجاح", value: percent(quiz["pass_score"].int))
                        StatLine(icon: "list.number", label: "الأسئلة", value: "\(quizSplits(quiz).reduce(0) { $0 + $1.total })")
                    }
                }
                LoadView(load: stats, retry: { Task { await stats.load(statsPath, staff) } }) { s in
                    let attempts = s["total_attempts"].int
                    HStack(spacing: 10) {
                        MiniStat(value: "\(attempts)", label: "محاولة")
                        MiniStat(value: percent(Int(s["avg_score"].double)), label: "المتوسط")
                        MiniStat(value: attempts > 0 ? percent(s["passed"].int * 100 / attempts) : "—", label: "نسبة النجاح")
                    }
                    let buckets = bucketRows(s["buckets"])
                    if !buckets.isEmpty && attempts > 0 {
                        let top = max(buckets.map(\.1).max() ?? 1, 1)
                        let pass = quiz?["pass_score"].int ?? 60
                        StaffCard {
                            Text("توزيع الدرجات").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                            ForEach(buckets, id: \.0) { range, count in
                                HStack(spacing: 8) {
                                    Text(range).font(Palette.font(12, bold: true)).foregroundStyle(Palette.muted).frame(width: 62, alignment: .leading)
                                    RatioBar(value: count, whole: top, color: (Int(range.split(separator: "-").first ?? "") ?? 0) >= pass ? Palette.green : Palette.brand)
                                    Text("\(count)").font(Palette.font(13, bold: true)).frame(width: 32)
                                }
                            }
                            Text("الأعلى \(percent(s["highest"].int)) · الأدنى \(percent(s["lowest"].int))").font(Palette.font(12)).foregroundStyle(Palette.muted)
                        }
                    }
                    let recent = Array(s["attempts"].rows.prefix(30))
                    if !recent.isEmpty { SectionTitle(title: "آخر المحاولات") }
                    ForEach(Array(recent.enumerated()), id: \.offset) { _, attempt in
                        PersonRow(name: attempt["student_name"].text.nonempty ?? attempt["full_name"].text) {
                            Pill(text: percent(attempt["score"].int), color: attempt["passed"].flag ? Palette.greenDeep : Palette.danger)
                        }
                    }
                }
                if canEdit && quiz != nil {
                    Button { confirmDelete = true } label: {
                        Label("حذف الاختبار", systemImage: "trash").font(Palette.font(15, bold: true)).foregroundStyle(Palette.danger)
                    }.padding(.top, 6)
                }
            }
        }
        .task(id: staff.revision) {
            await list.load("/api/quizzes", staff)
            await stats.load(statsPath, staff)
        }
        .confirmationDialog("حذف «\(quiz?["title"].text ?? "")»؟", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("حذف", role: .destructive) {
                staff.run("حُذف الاختبار", then: { staff.invalidate("/api/quizzes", "view=overview"); staff.changed(); dismiss() }) {
                    try await staff.send(apiQuery("/api/quizzes", ["id": id]), "DELETE")
                }
            }
        } message: { Text("تُحذف المحاولات والنتائج المرتبطة به.") }
    }
    private func bucketRows(_ value: JSON) -> [(String, Int)] {
        guard case .object(let map) = value else { return [] }
        return map.map { ($0.key, $0.value.int) }.sorted { (Int($0.0.split(separator: "-").first ?? "") ?? 0) > (Int($1.0.split(separator: "-").first ?? "") ?? 0) }
    }
}

struct QuizEditor: View {
    let item: JSON?
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var ready = false
    @State private var programID: String?
    @State private var batch: String?
    @State private var track: String?
    @State private var title = ""
    @State private var description = ""
    @State private var openAt: Double?
    @State private var closeAt: Double?
    @State private var duration = "30"
    @State private var passScore = "60"
    @State private var isFinal = false
    @State private var certificate: String?
    @State private var certificateMatn: String?
    @State private var excellent = "86"
    @State private var veryGood = "71"
    @State private var good = "50"
    @State private var unlocksIntention = false
    @StateObject private var certificates = StaffLoad()
    @State private var splits: [SplitDraft] = [SplitDraft(matn: "*", section: "*", easy: 5, medium: 3, hard: 2)]
    var body: some View {
        let programs = staff.overview?.managedPrograms ?? []
        let program = programs.first { $0.id == programID }
        let total = splits.reduce(0) { $0 + $1.total }
        let pass = Int(passScore) ?? -1
        let valid = program != nil && !title.trimmingCharacters(in: .whitespaces).isEmpty && total > 0 && Int(duration) != nil && (0...100).contains(pass)
        FormScreen(title: item == nil ? "اختبار جديد" : "تعديل الاختبار", subtitle: program?.name, save: item == nil ? "إنشاء الاختبار" : "حفظ التعديلات",
                   valid: valid, onSave: save) {
            FormGroup(title: "المكان") {
                PickerField(label: "البرنامج", choices: programs.map { Choice(id: $0.id, name: $0.name) }, value: programID, enabled: item == nil) {
                    programID = $0; batch = nil; track = nil
                    splits = [SplitDraft(matn: "*", section: "*", easy: 5, medium: 3, hard: 2)]
                }
                if let program, !program.batches.isEmpty {
                    PickerField(label: "الدفعة", choices: [Choice(id: nil, name: "كل الدفعات")] + program.batchChoices, value: batch) { batch = $0; track = nil }
                }
                if let program, !program.tracksFor(batch).isEmpty {
                    PickerField(label: "المسار", choices: [Choice(id: nil, name: "كل المسارات")] + program.trackChoices(batch), value: track) { track = $0 }
                }
            }
            FormGroup(title: "الاختبار") {
                FormField(text: $title, label: "عنوان الاختبار")
                FormField(text: $description, label: "تعليمات للطالب (اختياري)", lines: 2)
                DateTimeField(label: "يُفتح", value: openAt) { openAt = $0 }
                DateTimeField(label: "يُغلق", value: closeAt, unset: "يبقى مفتوحًا") { closeAt = $0 }
                HStack(spacing: 10) {
                    FormField(text: $duration, label: "المدة (دقيقة)", keyboard: .numberPad)
                    FormField(text: $passScore, label: "النجاح (%)", keyboard: .numberPad)
                }
                ToggleRow(title: "اختبار نهائي", subtitle: "يُحتسب في الشهادة والتقدير النهائي", isOn: isFinal) { isFinal = $0 }
                ToggleRow(title: "يفتح خزانة النية بعد النجاح", subtitle: "تظهر للطالب صفحة تجديد النية حين ينجح", isOn: unlocksIntention) { unlocksIntention = $0 }
            }
            FormGroup(title: "الشهادة عند النجاح") {
                let templates = certificates.value["certificates"].rows.filter { $0["program_id"].text == programID }
                PickerField(label: "الشهادة المرتبطة", choices: [Choice(id: nil, name: "بلا شهادة")] + templates.map { Choice(id: $0.id, name: $0["name"].text) }, value: certificate) { certificate = $0 }
                if certificate != nil {
                    if let program, !program.matns.isEmpty {
                        PickerField(label: "المتن الذي يظهر في الشهادة", choices: [Choice(id: nil, name: "بلا متن")] + program.matnChoices, value: certificateMatn) { certificateMatn = $0 }
                    }
                    Text("تقديرات العلامات (الحد الأدنى لكل تقدير)").font(Palette.font(12, bold: true)).foregroundStyle(Palette.muted)
                    HStack(spacing: 8) {
                        FormField(text: $excellent, label: "ممتاز ≥", keyboard: .numberPad)
                        FormField(text: $veryGood, label: "جيد جدًا ≥", keyboard: .numberPad)
                        FormField(text: $good, label: "جيد ≥", keyboard: .numberPad)
                    }
                } else if templates.isEmpty {
                    Text("لا قوالب شهادات في هذا البرنامج بعد (من «الشهادات» في الأدوات).").font(Palette.font(12)).foregroundStyle(Palette.muted)
                }
            }
            FormGroup(title: "توزيع الأسئلة من البنك · المجموع \(total)") {
                ForEach($splits) { $split in
                    let index = splits.firstIndex { $0.id == split.id } ?? 0
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("المجموعة \(index + 1)").font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand)
                            Spacer()
                            if splits.count > 1 {
                                Button { splits.removeAll { $0.id == split.id } } label: { Image(systemName: "trash").foregroundStyle(Palette.danger) }
                                    .accessibilityLabel("حذف المجموعة")
                            }
                        }
                        PickerField(label: "المتن", choices: [Choice(id: "*", name: "أي متن في البرنامج"), Choice(id: nil, name: "أسئلة بلا متن")] + (program?.matnChoices ?? []),
                                    value: split.matn) { split.matn = $0; split.section = "*" }
                        if let matn = program?.matn(split.matn), !matn["sections"].rows.isEmpty {
                            PickerField(label: "القسم", choices: [Choice(id: "*", name: "كل الأقسام"), Choice(id: nil, name: "بلا قسم")]
                                        + matn["sections"].rows.map { Choice(id: $0.id, name: $0["name"].text) }, value: split.section) { split.section = $0 }
                        }
                        HStack(spacing: 6) {
                            CountStepper(label: "سهل", value: $split.easy)
                            CountStepper(label: "متوسط", value: $split.medium)
                            CountStepper(label: "صعب", value: $split.hard)
                        }
                    }.padding(10).overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.sand))
                }
                if let program, let first = program.matns.first {
                    OutlineButton(title: "مجموعة من متن آخر", icon: "plus") { splits.append(SplitDraft(matn: first.id, section: "*", easy: 2, medium: 2, hard: 1)) }
                }
                Text("يسحب كل طالب أسئلة عشوائية من البنك بهذا التوزيع. إن لم يكفِ البنك يخبرك الحفظ بذلك.").font(Palette.font(12)).foregroundStyle(Palette.muted)
            }
        }
        .task {
            if !certificates.value.exists { await certificates.load("/api/mobile/staff-tools?view=certificates", staff) }
            guard !ready else { return }
            ready = true
            guard let item else { programID = programs.count == 1 ? programs[0].id : nil; return }
            programID = item["program_id"].text; batch = item["batch_id"].text.nonempty; track = item["track_id"].text.nonempty
            title = item["title"].text; description = item["description"].text
            openAt = item["open_at"].double > 0 ? item["open_at"].double : nil
            closeAt = item["close_at"].double > 0 ? item["close_at"].double : nil
            duration = String(item["duration_minutes"].int > 0 ? item["duration_minutes"].int : 30)
            passScore = String(item["pass_score"].int); isFinal = item["is_final"].flag
            unlocksIntention = item["unlocks_intention"].flag
            certificate = item["certificate_id"].text.nonempty; certificateMatn = quizConfig(item)["certificate_matn_id"].text.nonempty
            let grading = item["grading"].exists ? item["grading"] : ((try? JSON.decode(Data(item["grading_json"].text.utf8))) ?? .null)
            if grading.exists {
                if grading["ممتاز"].exists { excellent = grading["ممتاز"].text }
                if grading["جيد جدا"].exists { veryGood = grading["جيد جدا"].text }
                if grading["جيد"].exists { good = grading["جيد"].text }
            }
            let existing = quizSplits(item)
            if !existing.isEmpty { splits = existing }
        }
    }
    private func save() {
        let config: JSON = .object(["matn_splits": .array(splits.filter { $0.total > 0 }.map { s in
            JSON.object(["matn_id": s.matn.json, "matn_section_id": s.matn == "*" ? .string("*") : s.section.json,
                     "easy": .number(Double(s.easy)), "medium": .number(Double(s.medium)), "hard": .number(Double(s.hard))])
        })])
        var payload: [String: JSON] = [
            "title": .string(title.trimmingCharacters(in: .whitespacesAndNewlines)), "description": .string(description.trimmingCharacters(in: .whitespacesAndNewlines)),
            "batch_id": batch.json, "track_id": track.json,
            "open_at": openAt.map { JSON.number($0) } ?? .null, "close_at": closeAt.map { JSON.number($0) } ?? .null,
            "duration_minutes": .number(Double(Int(duration) ?? 30)), "pass_score": .number(Double(Int(passScore) ?? 60)),
            "is_final": .bool(isFinal), "config": config,
            "unlocks_intention": .bool(unlocksIntention), "certificate_id": certificate.json,
            "certificate_matn_id": certificate != nil ? certificateMatn.json : .null,
        ]
        if certificate != nil {
            payload["grading"] = .object(["ممتاز": .number(Double(Int(excellent) ?? 86)), "جيد جدا": .number(Double(Int(veryGood) ?? 71)), "جيد": .number(Double(Int(good) ?? 50))])
        }
        let method: String
        if let item { payload["id"] = .string(item.id); method = "PATCH" } else { payload["program_id"] = programID.json; method = "POST" }
        let body = payload
        staff.run(item == nil ? "أُنشئ الاختبار" : "حُفظ الاختبار", then: { staff.invalidate("/api/quizzes", "view=overview"); staff.changed(); dismiss() }) {
            try await staff.send("/api/quizzes", method, body)
        }
    }
}

private struct CountStepper: View {
    let label: String
    @Binding var value: Int
    var body: some View {
        VStack(spacing: 2) {
            Text(label).font(Palette.font(11, bold: true)).foregroundStyle(Palette.muted)
            HStack(spacing: 4) {
                Button { value = max(0, value - 1) } label: { Image(systemName: "minus").frame(width: 44, height: 44) }.accessibilityLabel("إنقاص \(label)")
                Text("\(value)").font(Palette.font(16, bold: true)).frame(minWidth: 24)
                Button { value = min(200, value + 1) } label: { Image(systemName: "plus").frame(width: 44, height: 44) }.accessibilityLabel("زيادة \(label)")
            }.foregroundStyle(Palette.brand)
        }.frame(maxWidth: .infinity).padding(.vertical, 4).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 14))
    }
}

// MARK: - Question bank

private let difficultyLabels: [(String, String)] = [("EASY", "سهل"), ("MEDIUM", "متوسط"), ("HARD", "صعب")]
private let typeLabels: [(String, String)] = [("MCQ", "اختيار من متعدد"), ("TRUE_FALSE", "صح أو خطأ"), ("SHORT", "إجابة قصيرة")]
private func label(_ key: String, in list: [(String, String)]) -> String { list.first { $0.0 == key }?.1 ?? key }

private struct BankList: View {
    let programID: String?
    @EnvironmentObject private var staff: StaffContext
    @State private var query = ""
    @State private var difficulty: String?
    @State private var matn: String?
    @State private var items: [JSON] = []
    @State private var total = 0
    @State private var next: Int? = 0
    @State private var loading = false
    @State private var failed: String?
    var body: some View {
        let program = staff.overview?.program(programID)
        VStack(spacing: 0) {
            SearchField(text: $query, prompt: "ابحث في نص السؤال…")
            ChipRow {
                StaffChip(title: "كل المستويات", selected: difficulty == nil) { difficulty = nil }
                ForEach(difficultyLabels, id: \.0) { key, name in StaffChip(title: name, selected: difficulty == key) { difficulty = difficulty == key ? nil : key } }
                ForEach(program?.matns ?? []) { m in StaffChip(title: m["name"].text, selected: matn == m.id) { matn = matn == m.id ? nil : m.id } }
            }
            StaffScroll(refresh: { await fetch(reset: true) }) {
                if total > 0 { Text(arabicCount(total, one: "سؤال واحد", two: "سؤالان", few: "أسئلة", many: "سؤالًا")).font(Palette.font(13)).foregroundStyle(Palette.muted).padding(.horizontal, 6) }
                if items.isEmpty && loading { ErteqaaLoader(size: 34).frame(maxWidth: .infinity).padding(40) }
                if items.isEmpty, !loading, let failed {
                    EmptyState(title: "تعذّر التحميل", subtitle: failed, icon: "wifi.exclamationmark")
                    StaffButton(title: "إعادة المحاولة", icon: "arrow.clockwise") { Task { await fetch(reset: true) } }
                } else if items.isEmpty && !loading { StaffEmpty(title: "لا أسئلة", subtitle: "أضف أسئلة ليُبنى منها كل اختبار تلقائيًا.", icon: "books.vertical") }
                ForEach(items) { q in
                    StaffCard(padding: 14, action: { staff.open(StaffRoute.bankEdit(q)) }) {
                        Text(q["text"].text).font(Palette.font(16)).foregroundStyle(Palette.ink).lineLimit(3)
                        HStack(spacing: 6) {
                            let level = q["difficulty"].text.nonempty ?? "MEDIUM"
                            Pill(text: label(level, in: difficultyLabels), color: level == "EASY" ? Palette.greenDeep : level == "HARD" ? Palette.danger : Palette.brand)
                            Pill(text: label(q["type"].text.nonempty ?? "MCQ", in: typeLabels), color: Palette.muted)
                            if let place = q["matn_section_name"].text.nonempty ?? q["matn_name"].text.nonempty { Pill(text: place, color: Palette.greenDeep) }
                        }
                    }
                }
                if next != nil && !items.isEmpty {
                    ErteqaaLoader(size: 34).frame(maxWidth: .infinity).padding(20)
                        .onAppear { Task { await fetch(reset: false) } }
                }
            }
        }
        .task(id: "\(programID ?? "")|\(difficulty ?? "")|\(matn ?? "")|\(query)|\(staff.revision)") {
            if !query.isEmpty { try? await Task.sleep(nanoseconds: 350_000_000) }
            guard !Task.isCancelled else { return }
            loading = false
            await fetch(reset: true)
        }
    }
    private func fetch(reset: Bool) async {
        guard !loading else { return }
        guard let cursor = reset ? 0 : next else { return }
        loading = true
        defer { loading = false }
        var params = ["limit": "40", "cursor": String(cursor)]
        if let programID { params["program_id"] = programID }
        if let matn { params["matn_id"] = matn }
        if let difficulty { params["difficulty"] = difficulty }
        let search = query.trimmingCharacters(in: .whitespaces)
        if !search.isEmpty { params["search"] = search }
        do {
            let page = try await staff.get(apiQuery("/api/questions", params))
            if reset { items = [] }
            items += page["questions"].rows
            total = page["total"].int; failed = nil
            next = page["next_cursor"].exists ? page["next_cursor"].int : nil
        } catch {
            guard !(error is CancellationError), (error as? URLError)?.code != .cancelled else { return }
            failed = staffMessage(error)
            if !items.isEmpty { staff.notify(staffMessage(error)) }
        }
    }
}

struct BankEditor: View {
    let item: JSON?
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var ready = false
    @State private var programID: String?
    @State private var matn: String?
    @State private var section: String?
    @State private var type = "MCQ"
    @State private var difficulty = "MEDIUM"
    @State private var text = ""
    @State private var explanation = ""
    @State private var options = ["", "", "", ""]
    @State private var correct = 0
    @State private var shortAnswer = ""
    @State private var confirmDelete = false
    var body: some View {
        let programs = staff.overview?.managedPrograms ?? []
        let program = programs.first { $0.id == programID } ?? staff.overview?.program(programID)
        let filled = options.map { $0.trimmingCharacters(in: .whitespaces) }
        let validAnswer: Bool = {
            switch type {
            case "MCQ": return filled.filter { !$0.isEmpty }.count >= 2 && correct < filled.count && !filled[correct].isEmpty
            case "SHORT": return !shortAnswer.trimmingCharacters(in: .whitespaces).isEmpty
            default: return true
            }
        }()
        let valid = program != nil && !text.trimmingCharacters(in: .whitespaces).isEmpty && validAnswer
        FormScreen(title: item == nil ? "سؤال جديد" : "تعديل السؤال", subtitle: program?.name, save: item == nil ? "إضافة إلى البنك" : "حفظ التعديلات",
                   valid: valid, onSave: save) {
            FormGroup(title: "التصنيف") {
                PickerField(label: "البرنامج", choices: programs.map { Choice(id: $0.id, name: $0.name) }, value: programID, enabled: item == nil) {
                    programID = $0; matn = nil; section = nil
                }
                if let program, !program.matns.isEmpty {
                    PickerField(label: "المتن", choices: [Choice(id: nil, name: "بلا متن")] + program.matnChoices, value: matn) { matn = $0; section = nil }
                }
                if let sections = program?.matn(matn)?["sections"].rows, !sections.isEmpty {
                    PickerField(label: "القسم", choices: [Choice(id: nil, name: "بلا قسم")] + sections.map { Choice(id: $0.id, name: $0["name"].text) }, value: section) { section = $0 }
                }
                ChoiceRow(options: difficultyLabels, selected: difficulty) { difficulty = $0 }
            }
            FormGroup(title: "السؤال") {
                ChoiceRow(options: typeLabels, selected: type) { type = $0; correct = 0 }
                FormField(text: $text, label: "نص السؤال", lines: 3)
                switch type {
                case "MCQ": OptionsEditor(options: $options, correct: $correct)
                case "TRUE_FALSE": ChoiceRow(options: [("0", "صح"), ("1", "خطأ")], selected: String(min(correct, 1))) { correct = Int($0) ?? 0 }
                default: FormField(text: $shortAnswer, label: "الإجابة المتوقعة")
                }
                FormField(text: $explanation, label: "شرح الإجابة (يراه الطالب بعد الاختبار)", lines: 2)
            }
            if item != nil {
                Button { confirmDelete = true } label: {
                    Label("حذف السؤال", systemImage: "trash").font(Palette.font(15, bold: true)).foregroundStyle(Palette.danger)
                }.padding(.top, 4)
            }
        }
        .task {
            guard !ready else { return }
            ready = true
            guard let item else { programID = programs.count == 1 ? programs[0].id : nil; return }
            programID = item["program_id"].text; matn = item["matn_id"].text.nonempty; section = item["matn_section_id"].text.nonempty
            type = item["type"].text.nonempty ?? "MCQ"; difficulty = item["difficulty"].text.nonempty ?? "MEDIUM"
            text = item["text"].text; explanation = item["explanation"].text
            if type == "MCQ" {
                var list = optionList(item["options_json"])
                if list.count < 4 { list += Array(repeating: "", count: 4 - list.count) }
                options = list
            }
            if type == "SHORT" { shortAnswer = item["correct_answer"].text } else { correct = Int(item["correct_answer"].text) ?? 0 }
        }
        .confirmationDialog("حذف السؤال؟", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("حذف", role: .destructive) {
                guard let item else { return }
                staff.run("حُذف السؤال", then: { staff.invalidate("/api/questions"); staff.changed(); dismiss() }) {
                    try await staff.send(apiQuery("/api/questions", ["id": item.id]), "DELETE")
                }
            }
        } message: { Text("لن يظهر في الاختبارات القادمة.") }
    }
    private func save() {
        var payload: [String: JSON] = [
            "matn_id": matn.json, "matn_section_id": section.json, "type": .string(type), "difficulty": .string(difficulty),
            "text": .string(text.trimmingCharacters(in: .whitespacesAndNewlines)), "explanation": .string(explanation.trimmingCharacters(in: .whitespacesAndNewlines)),
        ]
        switch type {
        case "MCQ":
            let filled = options.map { $0.trimmingCharacters(in: .whitespaces) }
            let kept = filled.enumerated().filter { !$0.element.isEmpty }
            payload["options_json"] = .string(encodedStrings(kept.map(\.element)))
            payload["correct_answer"] = .string(String(max(0, kept.firstIndex { $0.offset == correct } ?? 0)))
        case "TRUE_FALSE":
            payload["options_json"] = .string(encodedStrings(["صح", "خطأ"]))
            payload["correct_answer"] = .string(String(min(max(correct, 0), 1)))
        default:
            payload["options_json"] = .null
            payload["correct_answer"] = .string(shortAnswer.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let path: String, method: String
        if let item { path = apiQuery("/api/questions", ["id": item.id]); method = "PATCH" }
        else { payload["program_id"] = programID.json; path = "/api/questions"; method = "POST" }
        let body = payload
        staff.run(item == nil ? "أُضيف السؤال" : "حُفظ السؤال", then: { staff.invalidate("/api/questions"); staff.changed(); dismiss() }) {
            try await staff.send(path, method, body)
        }
    }
    private func encodedStrings(_ list: [String]) -> String {
        guard let data = try? JSONEncoder().encode(list) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }
}

/// A row of mutually exclusive choices.
private struct ChoiceRow: View {
    let options: [(String, String)]
    let selected: String
    var onSelect: (String) -> Void
    var body: some View {
        HStack(spacing: 3) {
            ForEach(options, id: \.0) { key, name in
                let on = key == selected
                Button { onSelect(key) } label: {
                    Text(name).font(Palette.font(13, bold: true)).lineLimit(1).minimumScaleFactor(0.75)
                        .foregroundStyle(on ? .white : Palette.ink)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(on ? Palette.brand : Color.clear, in: RoundedRectangle(cornerRadius: 11))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }.padding(3).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 14))
    }
}
