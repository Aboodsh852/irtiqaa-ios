import SwiftUI
import UniformTypeIdentifiers

/*
 * The motivation tools of «الأدوات», native (StaffNativeTools.kt and the
 * challenges of StaffToolsUi.kt). Writes go through the website's own routes,
 * so every permission check is the website's.
 */

private func now() -> Double { Date().timeIntervalSince1970 }

// MARK: - Challenges and tasks

struct ChallengesScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @State private var filter = 0
    @State private var confirm: JSON?
    var body: some View {
        ToolPage(title: "التحديات والمهام", subtitle: "شروطها، ومن أتمّها", path: "/api/mobile/staff-tasks?view=tasks",
                 addTitle: "تحدٍّ أو مهمة", onAdd: { staff.open(StaffRoute.tool("challenge_new")) }) { data in
            let list = data["tasks"].rows
            let triggers = data["triggers"].rows
            let open = list.filter { $0["due_at"].double <= 0 || $0["due_at"].double > now() }
            let shown = filter == 0 ? open : filter == 1 ? list.filter { item in !open.contains { $0.id == item.id } } : list
            ToolHero(headline: arabicCount(open.count, one: "تحدٍّ واحد مفتوح", two: "تحديان مفتوحان", few: "تحديات ومهام مفتوحة", many: "تحديًا ومهمة مفتوحة"),
                     detail: "التحدي يُحتسب من يوم إنشائه وفي برنامجه فقط، ويكتمل تلقائيًا مع نقاطه.", icon: "trophy",
                     stats: [("\(list.reduce(0) { $0 + $1["done"].int })", "إنجازات"), ("\(list.reduce(0) { $0 + $1["waiting"].int })", "بانتظار اعتمادك"),
                             ("\(list.filter { $0["trigger_code"].text.isEmpty }.count)", "مهام تُسلَّم")])
            SegmentBar(items: [Segment(title: "مفتوحة", count: open.count), Segment(title: "انتهت"), Segment(title: "الكل")], selected: filter) { filter = $0 }
                .padding(.horizontal, -16)
            if shown.isEmpty {
                StaffEmpty(title: filter == 1 ? "لا شيء انتهى بعد" : "لا تحديات بعد",
                           subtitle: "تحدٍّ بشرط آلي (مثل اجتياز ٣ اختبارات) يكتمل وحده، أو مهمة يسلّمها الطالب وتعتمدها أنت.", icon: "trophy")
            }
            ForEach(shown) { item in ChallengeAdminCard(item: item, triggers: triggers) { confirm = item } }
        }
        .confirmationDialog("حذف «\(confirm?["title"].text ?? "")»؟", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
            Button("حذف", role: .destructive) {
                guard let item = confirm else { return }
                staff.run("حُذف", then: { staff.invalidate("staff-tasks"); staff.changed() }) {
                    try await staff.send(apiQuery("/api/tasks", ["id": item.id]), "DELETE")
                }
            }
        } message: { Text("يختفي من صفحات الطلاب. النقاط التي نالوها تبقى لهم.") }
    }
}

private struct ChallengeAdminCard: View {
    let item: JSON
    let triggers: [JSON]
    var delete: () -> Void
    @EnvironmentObject private var staff: StaffContext
    var body: some View {
        let due = item["due_at"].double
        let ended = due > 0 && due <= now()
        let auto = !item["trigger_code"].text.isEmpty
        let scope = [item["batch_name"].text, item["track_name"].text].filter { !$0.isEmpty }.joined(separator: " · ").nonempty ?? "كل البرنامج"
        StaffCard {
            HStack(spacing: 12) {
                IconBadge(icon: auto ? "bolt" : "checklist", tone: ended ? Palette.muted : auto ? Palette.brand : Palette.greenDeep,
                          soft: ended ? Palette.canvas : auto ? Palette.indigoSoft : Palette.greenSoft, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item["title"].text).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink).lineLimit(2)
                    Text("\(item["program_name"].text) · \(scope)\(item["supervisor_id"].text.isEmpty ? "" : " · طلاب المشرف")")
                        .font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer()
                Text("+\(item["points"].int)").font(Palette.font(16, bold: true)).foregroundStyle(Palette.greenDeep)
            }
            HStack(spacing: 8) {
                RatioBar(value: item["done"].int, whole: max(1, item["eligible"].int), color: ended ? Palette.muted : Palette.green)
                Text("أتمّه \(item["done"].int) من \(item["eligible"].int)").font(Palette.font(11)).foregroundStyle(Palette.muted).fixedSize()
            }.padding(.top, 4)
            HStack(spacing: 6) {
                Pill(text: auto ? (triggers.first { $0["code"].text == item["trigger_code"].text }?["label"].text ?? item["trigger_code"].text) : "يُسلَّم للمشرف", color: Palette.brand)
                if item["waiting"].int > 0 {
                    Button { staff.openTool("requests") } label: { Pill(text: "\(item["waiting"].int) بانتظار اعتمادك", color: Palette.amber) }.buttonStyle(.plain)
                }
                if ended { Pill(text: "انتهى", color: Palette.muted) }
            }
            let meta = [due > 0 ? "حتى \(platformDate(due, "d MMMM · h:mm a"))" : nil, item["creator_name"].text.nonempty.map { "أنشأه \($0)" }].compactMap { $0 }
            if !meta.isEmpty { Text(meta.joined(separator: " · ")).font(Palette.font(11)).foregroundStyle(Palette.muted) }
            if item["mine"].flag || staff.manages {
                HStack(spacing: 16) {
                    Button { staff.open(StaffRoute.tool("challenge_edit:\(item.id)")) } label: { Label("تعديل", systemImage: "pencil") }
                        .foregroundStyle(Palette.brand)
                    Button(role: .destructive, action: delete) { Label("حذف", systemImage: "trash") }.foregroundStyle(Palette.danger)
                }.font(Palette.font(14, bold: true)).padding(.top, 2)
            }
        }
    }
}

struct ChallengeEditor: View {
    let editingID: String?
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var automatic = true
    @State private var program: String?
    @State private var batch: String?
    @State private var track: String?
    @State private var title = ""
    @State private var details = ""
    @State private var points = "20"
    @State private var trigger: String?
    @State private var dueAt: Double?
    @State private var loaded = false
    private var data: JSON { staff.cached("/api/mobile/staff-tasks?view=tasks") ?? .null }
    private var editing: JSON? { editingID.flatMap { id in data["tasks"].rows.first { $0.id == id } } }
    private var triggers: [JSON] { data["triggers"].rows }
    var body: some View {
        let programs = staff.overview?.programs ?? []
        let pointsOK = (1...1000).contains(Int(points) ?? 0)
        let valid = !title.trimmingCharacters(in: .whitespaces).isEmpty && pointsOK && (editing != nil || (program != nil && (!automatic || trigger != nil)))
        FormScreen(title: editing != nil ? "تعديل «\(editing?["title"].text ?? "")»" : automatic ? "تحدٍّ جديد" : "مهمة جديدة",
                   subtitle: editing?["program_name"].text ?? programs.first { $0.id == program }?.name,
                   save: editing != nil ? "حفظ التعديل" : automatic ? "إنشاء التحدي" : "إنشاء المهمة", valid: valid, onSave: save) {
            if editing == nil {
                FormGroup(title: "النوع") {
                    ChipFlow(options: [("auto", "تحدٍّ يكتمل تلقائيًا"), ("task", "مهمة يسلّمها الطالب")], selected: automatic ? "auto" : "task") { automatic = $0 == "auto" }
                    Text(automatic ? "يُحتسب ما ينجزه الطالب من لحظة الإنشاء وفي هذا البرنامج، ويرى تقدّمه نحو الهدف."
                         : "يكتب الطالب ما أنجزه ويسلّمه، فيصلك في «الوارد» لتعتمده أو تعيده بملاحظة.").font(Palette.font(12)).foregroundStyle(Palette.muted)
                }
                FormGroup(title: "لمن") {
                    ScopePickers(programs: programs, program: $program, batch: $batch, track: $track)
                    if staff.role == .supervisor { Text("يصل طلابك أنت فقط في هذا النطاق.").font(Palette.font(12)).foregroundStyle(Palette.greenDeep) }
                }
            }
            FormGroup(title: automatic ? "التحدي" : "المهمة") {
                FormField(text: $title, label: "العنوان", hint: automatic ? "مثل: اجتز ثلاثة اختبارات هذا الأسبوع" : "مثل: لخّص درس «العلم قبل القول»")
                FormField(text: $details, label: automatic ? "وصف (اختياري)" : "المطلوب بالتفصيل", lines: 2)
                FormField(text: $points, label: "النقاط", keyboard: .numberPad, hint: pointsOK ? nil : "عدد بين 1 و1000")
                DateTimeField(label: "ينتهي في (اختياري)", value: dueAt, unset: "بلا موعد نهاية") { dueAt = $0 }
            }
            if automatic && editing == nil {
                FormGroup(title: "يكتمل تلقائيًا عندما…") {
                    PickerField(label: "الشرط", choices: triggers.map { Choice(id: $0["code"].text, name: $0["label"].text) }, value: trigger) { trigger = $0 }
                    if let chosen = triggers.first(where: { $0["code"].text == trigger }) {
                        Text(chosen["description"].text + " — من الآن.").font(Palette.font(12)).foregroundStyle(Palette.muted)
                    }
                }
            }
            if let editing, !editing["trigger_code"].text.isEmpty {
                Text("الشرط ومن يصلهم يبقيان كما أُنشئا؛ لتغييرهما احذف التحدي وأنشئ غيره.").font(Palette.font(12)).foregroundStyle(Palette.muted)
            }
        }
        .task {
            if data["triggers"].rows.isEmpty { _ = try? await staff.get("/api/mobile/staff-tasks?view=tasks") }
            guard !loaded else { return }
            loaded = true
            if programs.count == 1 { program = programs[0].id }
            if let editing {
                automatic = !editing["trigger_code"].text.isEmpty
                title = editing["title"].text; details = editing["description"].text
                points = "\(editing["points"].int)"; dueAt = editing["due_at"].double > 0 ? editing["due_at"].double : nil
            }
        }
    }
    private func save() {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = details.trimmingCharacters(in: .whitespacesAndNewlines)
        var body: [String: JSON] = ["title": .string(clean), "description": text.isEmpty ? .null : .string(text),
                                    "points": .number(Double(Int(points) ?? 20)), "due_at": dueAt.map { .number($0) } ?? .null]
        if let editing {
            staff.run("حُفظ التعديل", then: { staff.invalidate("staff-tasks"); staff.changed(); dismiss() }) {
                try await staff.send(apiQuery("/api/tasks", ["id": editing.id]), "PATCH", body)
            }
            return
        }
        body["program_id"] = .string(program ?? "")
        body["batch_id"] = batch.map { .string($0) } ?? .null
        body["track_id"] = track.map { .string($0) } ?? .null
        body["kind"] = .string(automatic ? "CHALLENGE" : "TASK")
        body["trigger_code"] = automatic ? .string(trigger ?? "") : .null
        staff.run(automatic ? "أُنشئ التحدي وأُبلغ الطلاب" : "أُنشئت المهمة وأُبلغ الطلاب", then: { staff.invalidate("staff-tasks"); staff.changed(); dismiss() }) {
            try await staff.send("/api/tasks", "POST", body)
        }
    }
}

// MARK: - Quick challenges

private let quickKinds: [(String, String)] = [("FIRST_N_QUIZ", "سؤال سرّي · أول من يجيب"), ("SPEED_QUIZ", "سؤال سرعة"), ("WEEKEND_BONUS", "مكافأة العطلة"), ("CUSTOM", "تحدٍّ مخصص")]

struct QuickChallengesScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @State private var confirm: JSON?
    var body: some View {
        ToolPage(title: "التحديات السريعة", subtitle: "أول من يجيب يفوز", path: "/api/quick-challenges",
                 addTitle: "تحدٍّ سريع", onAdd: { staff.open(StaffRoute.tool("qc_new")) }) { data in
            let list = data.rows.isEmpty ? data["items"].rows : data.rows
            let live = list.filter { $0["is_active"].flag && ($0["ends_at"].double <= 0 || $0["ends_at"].double > now()) }.count
            ToolHero(headline: live == 0 ? "لا تحديات تعمل الآن" : arabicCount(live, one: "تحدٍّ واحد يعمل الآن", two: "تحدّيان يعملان الآن", few: "تحديات تعمل الآن", many: "تحديًا يعمل الآن"), detail: "يظهر التحدي للطلاب فور تفعيله، ويصلهم إشعار.", icon: "bolt",
                     stats: [("\(list.count)", "كل التحديات"), ("\(list.reduce(0) { $0 + $1["total_completions"].int })", "مشاركات"), ("\(list.filter { !$0["is_active"].flag }.count)", "متوقف")])
            if list.isEmpty { StaffEmpty(title: "لا تحديات سريعة بعد", subtitle: "سؤال سرّي يفوز به أول من يجيب، أو مضاعفة نقاط العطلة.", icon: "bolt") }
            ForEach(list) { item in
                let ended = item["ends_at"].double > 0 && item["ends_at"].double <= now()
                let on = item["is_active"].flag && !ended
                StaffCard {
                    HStack(spacing: 12) {
                        IconBadge(icon: "bolt", tone: on ? Palette.brand : Palette.muted, soft: on ? Palette.indigoSoft : Palette.canvas)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item["title"].text).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink).lineLimit(2)
                            Text("\(quickKinds.first { $0.0 == item["kind"].text }?.1 ?? item["kind"].text) · \(item["program_name"].text)").font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(1)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(get: { item["is_active"].flag }, set: { value in
                            staff.run(value ? "فُعِّل التحدي وأُبلغ الطلاب" : "أُوقف التحدي", then: { staff.changed() }) {
                                try await staff.send(apiQuery("/api/quick-challenges", ["id": item.id]), "PATCH", ["is_active": .number(value ? 1 : 0)])
                            }
                        })).labelsHidden().tint(Palette.green).disabled(ended || staff.busy).accessibilityLabel("تفعيل «\(item["title"].text)»")
                    }
                    HStack(spacing: 6) {
                        Pill(text: "\(pointCount(item["points_reward"].int, plus: true))")
                        Pill(text: item["max_winners"].exists ? "\(item["total_completions"].int) من \(item["max_winners"].int) فائزين" : "\(item["total_completions"].int) شاركوا", color: Palette.brand)
                        if ended { Pill(text: "انتهى", color: Palette.muted) }
                    }
                    if item["ends_at"].double > 0 { Text("ينتهي \(platformDate(item["ends_at"].double, "d MMMM · h:mm a"))").font(Palette.font(11)).foregroundStyle(Palette.muted) }
                    HStack(spacing: 16) {
                        Button { staff.open(StaffRoute.tool("qc_edit:\(item.id)")) } label: { Label("تعديل", systemImage: "pencil") }.foregroundStyle(Palette.brand)
                        Button(role: .destructive) { confirm = item } label: { Label("حذف", systemImage: "trash") }.foregroundStyle(Palette.danger)
                    }.font(Palette.font(14, bold: true))
                }
            }
        }
        .confirmationDialog("حذف «\(confirm?["title"].text ?? "")»؟", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
            Button("حذف", role: .destructive) {
                guard let item = confirm else { return }
                staff.run("حُذف التحدي", then: { staff.changed() }) { try await staff.send(apiQuery("/api/quick-challenges", ["id": item.id]), "DELETE") }
            }
        } message: { Text("يختفي التحدي من صفحات الطلاب، وتبقى نقاط من فاز.") }
    }
}

struct QuickChallengeEditor: View {
    var editingID: String? = nil
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var program: String?
    @State private var kind = "FIRST_N_QUIZ"
    @State private var title = ""
    @State private var details = ""
    @State private var points = "50"
    @State private var winners = "5"
    @State private var endsAt: Double?
    @State private var startsAt: Double?
    @State private var loaded = false
    @State private var active = true
    @State private var question = ""
    @State private var type = "MCQ"
    @State private var options = ["", ""]
    @State private var correct = 0
    @State private var correctBool = true
    @State private var correctText = ""
    var body: some View {
        let programs = staff.overview?.programs ?? []
        let needsQuestion = kind == "FIRST_N_QUIZ" || kind == "SPEED_QUIZ"
        let filled = options.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let questionOK = !needsQuestion || (!question.trimmingCharacters(in: .whitespaces).isEmpty &&
            (type == "MCQ" ? filled.count >= 2 && !(options[safe: correct] ?? "").trimmingCharacters(in: .whitespaces).isEmpty : type == "TEXT" ? !correctText.isEmpty : true))
        let valid = program != nil && !title.trimmingCharacters(in: .whitespaces).isEmpty && (Int(points) ?? 0) > 0 && questionOK
        let editing = editingID != nil
        FormScreen(title: editing ? "تعديل التحدي" : "تحدٍّ سريع جديد", subtitle: programs.first { $0.id == program }?.name, save: editing ? "حفظ التحدي" : "إنشاء التحدي",
                   valid: editing ? !title.trimmingCharacters(in: .whitespaces).isEmpty && (Int(points) ?? 0) > 0 : valid, onSave: save) {
            FormGroup(title: "لمن") {
                PickerField(label: "البرنامج", choices: programChoices(programs), value: program) { program = $0 }
            }
            FormGroup(title: "نوع التحدي") { ChipFlow(options: quickKinds, selected: kind) { kind = $0 } }
            FormGroup(title: "التحدي") {
                FormField(text: $title, label: "العنوان", hint: "مثل: سؤال الجمعة — أول خمسة يفوزون")
                FormField(text: $details, label: "وصف (اختياري)", lines: 2)
                HStack(spacing: 10) {
                    FormField(text: $points, label: "النقاط", keyboard: .numberPad)
                    FormField(text: $winners, label: "أقصى عدد فائزين", keyboard: .numberPad)
                }
                DateTimeField(label: "يبدأ في (اختياري)", value: startsAt, unset: "يبدأ فور الحفظ") { startsAt = $0 }
                DateTimeField(label: "ينتهي في (اختياري)", value: endsAt, unset: "بلا موعد نهاية") { endsAt = $0 }
                ToggleRow(title: "تفعيله الآن", subtitle: "يظهر للطلاب ويصلهم إشعار فورًا", isOn: active) { active = $0 }
            }
            if needsQuestion {
                FormGroup(title: "السؤال") {
                    FormField(text: $question, label: "نص السؤال", lines: 2)
                    ChipFlow(options: [("MCQ", "اختيار من متعدد"), ("TRUE_FALSE", "صح أو خطأ"), ("TEXT", "إجابة قصيرة")], selected: type) { type = $0 }
                    switch type {
                    case "MCQ":
                        ForEach(options.indices, id: \.self) { index in
                            HStack(spacing: 8) {
                                Button { correct = index } label: {
                                    Image(systemName: correct == index ? "largecircle.fill.circle" : "circle").font(.system(size: 22)).foregroundStyle(correct == index ? Palette.green : Palette.muted)
                                }.buttonStyle(.plain).accessibilityLabel("الإجابة الصحيحة: الخيار \(index + 1)")
                                FormField(text: $options[index], label: "الخيار \(index + 1)\(correct == index ? " (الصحيح)" : "")")
                            }
                        }
                        if options.count < 6 {
                            Button { options.append("") } label: { Label("خيار آخر", systemImage: "plus") }.font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand)
                        }
                    case "TRUE_FALSE":
                        ChipFlow(options: [("true", "الإجابة: صح"), ("false", "الإجابة: خطأ")], selected: correctBool ? "true" : "false") { correctBool = $0 == "true" }
                    default:
                        FormField(text: $correctText, label: "الإجابة الصحيحة", hint: "تُقارن دون اعتبار للمسافات وحالة الحروف")
                    }
                }
            }
        }
        .onAppear { if program == nil, programs.count == 1 { program = programs[0].id } }
        .task {
            guard let editingID, !loaded, let list = try? await staff.get("/api/quick-challenges") else { return }
            loaded = true
            let rows = list.rows.isEmpty ? list["items"].rows : list.rows
            guard let item = rows.first(where: { $0.id == editingID }) else { return }
            program = item["program_id"].text.nonempty ?? program; kind = item["kind"].text.nonempty ?? kind
            title = item["title"].text; details = item["description"].text; points = "\(item["points_reward"].int)"
            winners = item["max_winners"].exists ? "\(item["max_winners"].int)" : ""; active = item["is_active"].flag
            startsAt = item["starts_at"].double > 0 ? item["starts_at"].double : nil; endsAt = item["ends_at"].double > 0 ? item["ends_at"].double : nil
        }
    }
    private func save() {
        if let editingID {
            guard loaded else { staff.notify("لم تُقرأ بيانات التحدي بعد. تحقق من الاتصال وافتحه من جديد."); return }
            let text = details.trimmingCharacters(in: .whitespacesAndNewlines)
            let patch: [String: JSON] = ["title": .string(title.trimmingCharacters(in: .whitespacesAndNewlines)), "description": text.isEmpty ? .null : .string(text),
                                         "points_reward": .number(Double(Int(points) ?? 50)), "max_winners": Int(winners).map { .number(Double($0)) } ?? .null,
                                         "is_active": .number(active ? 1 : 0), "starts_at": startsAt.map { .number($0) } ?? .null, "ends_at": endsAt.map { .number($0) } ?? .null]
            staff.run("حُفظ التحدي", then: { staff.changed(); dismiss() }) { try await staff.send(apiQuery("/api/quick-challenges", ["id": editingID]), "PATCH", patch) }
            return
        }
        let clean = options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let text = details.trimmingCharacters(in: .whitespacesAndNewlines)
        var body: [String: JSON] = ["program_id": .string(program ?? ""), "kind": .string(kind), "title": .string(title.trimmingCharacters(in: .whitespacesAndNewlines)),
                                    "description": text.isEmpty ? .null : .string(text), "points_reward": .number(Double(Int(points) ?? 50)),
                                    "max_winners": Int(winners).map { .number(Double($0)) } ?? .null, "is_active": .number(active ? 1 : 0),
                                    "ends_at": endsAt.map { .number($0) } ?? .null, "starts_at": startsAt.map { .number($0) } ?? .null]
        if kind == "FIRST_N_QUIZ" || kind == "SPEED_QUIZ" {
            body["question_text"] = .string(question.trimmingCharacters(in: .whitespacesAndNewlines))
            body["question_type"] = .string(type)
            switch type {
            case "MCQ":
                body["options"] = .array(clean.map { .string($0) })
                let picked = (options[safe: correct] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                body["correct_answer"] = .string(String(clean.firstIndex(of: picked) ?? 0))
            case "TRUE_FALSE": body["correct_answer"] = .string(correctBool ? "true" : "false")
            default: body["correct_answer"] = .string(correctText.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
        staff.run(active ? "أُنشئ التحدي وأُبلغ الطلاب" : "حُفظ التحدي متوقفًا", then: { staff.changed(); dismiss() }) {
            try await staff.send("/api/quick-challenges", "POST", body)
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

// MARK: - Rewards and their requests

struct RewardsAdminScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @State private var segment = 0
    @State private var confirm: JSON?
    @StateObject private var claims = StaffLoad()
    var body: some View {
        ToolPage(title: "المكافآت", subtitle: "ما يستبدله الطلاب بنقاطهم", path: "/api/rewards", addTitle: "مكافأة", onAdd: { staff.open(StaffRoute.tool("reward_new")) }) { data in
            let rewards = data["rewards"].rows
            let all = claims.value["claims"].rows
            let pending = all.filter { $0["status"].text == "PENDING" }
            ToolHero(headline: pending.isEmpty ? "لا طلبات تنتظرك" : arabicCount(pending.count, one: "طلب واحد ينتظر قرارك", two: "طلبان ينتظران قرارك", few: "طلبات تنتظر قرارك", many: "طلبًا ينتظر قرارك"),
                     detail: "تُخصم النقاط عند الطلب، وتُعاد للطالب تلقائيًا إن رُفض.", icon: "gift",
                     stats: [("\(rewards.count)", "مكافآت"), ("\(all.filter { $0["status"].text == "APPROVED" }.count)", "سُلِّمت"), ("\(pending.count)", "بانتظارك")])
            SegmentBar(items: [Segment(title: "الطلبات", count: pending.count), Segment(title: "المكافآت")], selected: segment) { segment = $0 }.padding(.horizontal, -16)
            if segment == 0 {
                if all.isEmpty { StaffEmpty(title: "لا طلبات بعد", subtitle: "حين يطلب طالب مكافأة تظهر هنا لتعتمدها أو ترفضها.", icon: "gift") }
                ForEach(all) { claim in claimCard(claim) }
            } else {
                if rewards.isEmpty { StaffEmpty(title: "لا مكافآت بعد", subtitle: "أضف ما يستبدله الطلاب بنقاطهم: كتاب، شهادة شكر، جلسة خاصة…", icon: "gift") }
                ForEach(rewards) { reward in rewardCard(reward) }
            }
        }
        .task(id: staff.revision) { await claims.load("/api/rewards/claims", staff) }
        .confirmationDialog("حذف «\(confirm?["title"].text ?? "")»؟", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
            Button("حذف", role: .destructive) {
                guard let item = confirm else { return }
                staff.run("حُذفت المكافأة", then: { staff.changed() }) { try await staff.send(apiQuery("/api/rewards", ["id": item.id]), "DELETE") }
            }
        } message: { Text("لا يستطيع الطلاب طلبها بعد الآن.") }
    }
    private func claimCard(_ claim: JSON) -> some View {
        let status = claim["status"].text
        let name = claim["student_name"].text
        return StaffCard {
            HStack {
                PersonHeader(name: name, subtitle: "طلب «\(claim["reward_title"].text)» · \(pointCount(claim["cost_points"].int)) · \(relativeTime(claim["created_at"].double))")
                Spacer(minLength: 6)
                if status == "PENDING" {
                    ContactButtons(whatsapp: claim["student_wa"].text, telegram: claim["student_tg"].text, message: "السلام عليكم \(name)، بخصوص مكافأة «\(claim["reward_title"].text)»")
                }
                Pill(text: status == "APPROVED" ? "سُلِّمت" : status == "REJECTED" ? "رُفض" : "ينتظر",
                     color: status == "APPROVED" ? Palette.greenDeep : status == "REJECTED" ? Palette.danger : Palette.amber)
            }
            if status == "PENDING" {
                HStack(spacing: 8) {
                    OutlineButton(title: "رفض", tone: Palette.danger) { decide(claim, "REJECTED", "رُفض الطلب وأُعيدت النقاط") }.frame(maxWidth: 130)
                    StaffButton(title: "اعتماد التسليم", icon: "checkmark", tone: Palette.greenFill, busy: staff.busy) { decide(claim, "APPROVED", "اعتُمد الطلب") }
                }
            }
        }
    }
    private func decide(_ claim: JSON, _ status: String, _ message: String) {
        staff.run(message, then: { staff.changed() }) { try await staff.send(apiQuery("/api/rewards/claims", ["id": claim.id]), "PATCH", ["status": .string(status)]) }
    }
    private func rewardCard(_ reward: JSON) -> some View {
        let stock = reward["stock"].exists ? reward["stock"].int : -1
        return StaffCard {
            HStack(spacing: 12) {
                IconBadge(icon: "gift", tone: Palette.greenDeep, soft: Palette.greenSoft)
                VStack(alignment: .leading, spacing: 2) {
                    Text(reward["title"].text).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                    Text([reward["program_name"].text, reward["batch_name"].text].filter { !$0.isEmpty }.joined(separator: " · ")).font(Palette.font(12)).foregroundStyle(Palette.muted)
                    if !reward["description"].text.isEmpty { Text(reward["description"].text).font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(2) }
                }
                Spacer()
                VStack(spacing: 0) {
                    Text("\(reward["cost_points"].int)").font(Palette.font(18, bold: true)).foregroundStyle(Palette.brand)
                    Text("نقطة").font(Palette.font(10)).foregroundStyle(Palette.muted)
                }
            }
            HStack {
                Pill(text: stock < 0 ? "كمية مفتوحة" : stock == 0 ? "نفدت" : "متبقٍّ \(stock)", color: stock == 0 ? Palette.danger : Palette.brand)
                Spacer()
                Button(role: .destructive) { confirm = reward } label: { Label("حذف", systemImage: "trash") }.font(Palette.font(14, bold: true)).foregroundStyle(Palette.danger)
            }
        }
    }
}

struct RewardEditor: View {
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var program: String?
    @State private var batch: String?
    @State private var title = ""
    @State private var details = ""
    @State private var cost = "100"
    @State private var limited = false
    @State private var stock = "10"
    var body: some View {
        let programs = staff.overview?.managedPrograms ?? []
        let valid = program != nil && !title.trimmingCharacters(in: .whitespaces).isEmpty && (Int(cost) ?? 0) > 0 && (!limited || Int(stock) != nil)
        FormScreen(title: "مكافأة جديدة", save: "إضافة المكافأة", valid: valid, onSave: save) {
            FormGroup(title: "لمن") { ScopePickers(programs: programs, program: $program, batch: $batch) }
            FormGroup(title: "المكافأة") {
                FormField(text: $title, label: "الاسم", hint: "مثل: كتاب «الأربعون النووية» مع إهداء")
                FormField(text: $details, label: "وصف (اختياري)", lines: 2)
                FormField(text: $cost, label: "السعر بالنقاط", keyboard: .numberPad)
                ToggleRow(title: "كمية محدودة", subtitle: "تتوقف الطلبات عند نفادها", isOn: limited) { limited = $0 }
                if limited { FormField(text: $stock, label: "الكمية المتاحة", keyboard: .numberPad) }
            }
        }
        .onAppear { if program == nil, programs.count == 1 { program = programs[0].id } }
    }
    private func save() {
        let text = details.trimmingCharacters(in: .whitespacesAndNewlines)
        let body: [String: JSON] = ["program_id": .string(program ?? ""), "batch_id": batch.map { .string($0) } ?? .null,
                                    "title": .string(title.trimmingCharacters(in: .whitespacesAndNewlines)), "description": text.isEmpty ? .null : .string(text),
                                    "cost_points": .number(Double(Int(cost) ?? 100)), "stock": .number(Double(limited ? (Int(stock) ?? 0) : -1))]
        staff.run("أُضيفت المكافأة", then: { staff.changed(); dismiss() }) { try await staff.send("/api/rewards", "POST", body) }
    }
}

// MARK: - Coupons

struct CouponsScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @State private var confirm: JSON?
    var body: some View {
        let programs = staff.overview?.managedPrograms ?? []
        ToolPage(title: "القسائم", subtitle: "خصم على رسوم التسجيل", path: "/api/coupons", addTitle: "قسيمة", onAdd: { staff.open(StaffRoute.tool("coupon_new")) }) { data in
            let list = data["coupons"].rows
            let usable = list.filter { ($0["expires_at"].double <= 0 || $0["expires_at"].double > now()) && (!$0["max_uses"].exists || $0["uses_count"].int < $0["max_uses"].int) }.count
            ToolHero(headline: usable == 0 ? "لا قسائم صالحة" : arabicCount(usable, one: "قسيمة واحدة صالحة", two: "قسيمتان صالحتان", few: "قسائم صالحة", many: "قسيمة صالحة"), detail: "اضغط الرمز لنسخه وإرساله.", icon: "ticket",
                     stats: [("\(list.count)", "كل القسائم"), ("\(list.reduce(0) { $0 + $1["uses_count"].int })", "مرات الاستخدام")])
            if list.isEmpty { StaffEmpty(title: "لا قسائم بعد", subtitle: "أنشئ رمزًا يمنح خصمًا عند التسجيل في البرنامج.", icon: "ticket") }
            ForEach(list) { coupon in
                let expired = coupon["expires_at"].double > 0 && coupon["expires_at"].double <= now()
                let exhausted = coupon["max_uses"].exists && coupon["uses_count"].int >= coupon["max_uses"].int
                StaffCard {
                    HStack(spacing: 12) {
                        Button {
                            UIPasteboard.general.string = coupon["code"].text
                            staff.notify("نُسخ الرمز \(coupon["code"].text)")
                        } label: {
                            Text(coupon["code"].text).font(.system(size: 16, weight: .bold, design: .monospaced)).kerning(1.5)
                                .foregroundStyle(expired || exhausted ? Palette.muted : Palette.brand)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(expired || exhausted ? Palette.sand : Palette.brand, lineWidth: 1.5))
                        }.buttonStyle(.plain).accessibilityLabel("نسخ الرمز \(coupon["code"].text)")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("خصم \(percent(coupon["discount_pct"].int))").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                            Text(programs.first { $0.id == coupon["program_id"].text }?.name ?? "").font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(1)
                        }
                        Spacer()
                        Button { confirm = coupon } label: { Image(systemName: "trash").foregroundStyle(Palette.danger).frame(width: 44, height: 44) }
                            .buttonStyle(.plain).accessibilityLabel("حذف")
                    }
                    HStack(spacing: 6) {
                        Pill(text: coupon["max_uses"].exists ? "استُخدمت \(coupon["uses_count"].int) من \(coupon["max_uses"].int)" : "استُخدمت \(coupon["uses_count"].int)", color: Palette.brand)
                        if coupon["expires_at"].double > 0 {
                            Pill(text: expired ? "انتهت" : "حتى \(platformDate(coupon["expires_at"].double, "d MMMM"))", color: expired ? Palette.danger : Palette.greenDeep)
                        }
                    }
                }
            }
        }
        .confirmationDialog("حذف القسيمة \(confirm?["code"].text ?? "")؟", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
            Button("حذف", role: .destructive) {
                guard let item = confirm else { return }
                staff.run("حُذفت القسيمة", then: { staff.changed() }) { try await staff.send(apiQuery("/api/coupons", ["id": item.id]), "DELETE") }
            }
        } message: { Text("لن يقبلها التسجيل بعد الآن.") }
    }
}

struct CouponEditor: View {
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var program: String?
    @State private var code = CouponEditor.randomCode()
    @State private var discount = "100"
    @State private var maxUses = ""
    @State private var expiresAt: Double?
    static func randomCode() -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        return "IRT-" + String((0..<6).map { _ in alphabet.randomElement()! })
    }
    var body: some View {
        let programs = staff.overview?.managedPrograms ?? []
        let pct = Int(discount) ?? 0
        let valid = program != nil && code.count >= 4 && (1...100).contains(pct)
        FormScreen(title: "قسيمة جديدة", save: "إنشاء القسيمة", valid: valid, onSave: save) {
            FormGroup(title: "البرنامج") { PickerField(label: "البرنامج", choices: programChoices(programs), value: program) { program = $0 } }
            FormGroup(title: "القسيمة") {
                HStack(alignment: .bottom, spacing: 8) {
                    FormField(text: $code, label: "الرمز")
                    Button { code = CouponEditor.randomCode() } label: { Image(systemName: "dice").font(.system(size: 20)).foregroundStyle(Palette.brand).frame(width: 46, height: 46) }
                        .accessibilityLabel("رمز عشوائي")
                }
                FormField(text: $discount, label: "نسبة الخصم ٪", keyboard: .numberPad, hint: "100 = تسجيل مجاني")
                FormField(text: $maxUses, label: "أقصى عدد استخدامات (اختياري)", keyboard: .numberPad)
                DateTimeField(label: "تنتهي في (اختياري)", value: expiresAt, unset: "بلا موعد انتهاء") { expiresAt = $0 }
            }
        }
        .onChange(of: code) { _, value in
            let clean = String(value.uppercased().filter { $0.isLetter || $0.isNumber || $0 == "-" }.prefix(24))
            if clean != value { code = clean }
        }
        .onAppear { if program == nil, programs.count == 1 { program = programs[0].id } }
    }
    private func save() {
        let body: [String: JSON] = ["program_id": .string(program ?? ""), "code": .string(code), "discount_pct": .number(Double(Int(discount) ?? 0)),
                                    "max_uses": Int(maxUses).map { .number(Double($0)) } ?? .null, "expires_at": expiresAt.map { .number($0) } ?? .null]
        staff.run("أُنشئت القسيمة", then: { staff.changed(); dismiss() }) { try await staff.send("/api/coupons", "POST", body) }
    }
}

// MARK: - Badges (super admin)

struct BadgesAdminScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @State private var filter = 0
    var body: some View {
        ToolPage(title: "الأوسمة", subtitle: "ما يُمنح تلقائيًا عند الإنجاز", path: "/api/badges") { data in
            let list = data["badges"].rows
            let shown = filter == 1 ? list.filter { $0["published"].flag } : filter == 2 ? list.filter { !$0["published"].flag } : list
            ToolHero(headline: arabicCount(list.filter { $0["published"].flag }.count, one: "وسام واحد مفعّل", two: "وسامان مفعّلان", few: "أوسمة مفعّلة", many: "وسامًا مفعّلًا"), detail: "الوسام المفعّل يُمنح تلقائيًا لكل من يحقق شرطه، مع نقاطه.", icon: "medal",
                     stats: [("\(list.count)", "كل الأوسمة"), ("\(list.reduce(0) { $0 + $1["earned_count"].int })", "مرات المنح")])
            SegmentBar(items: [Segment(title: "الكل"), Segment(title: "مفعّلة"), Segment(title: "موقوفة")], selected: filter) { filter = $0 }.padding(.horizontal, -16)
            ForEach(shown) { badge in
                StaffCard {
                    HStack(spacing: 12) {
                        Insignia(glyph: badge["is_secret"].flag ? .lock : glyphFor(badge["code"].text.nonempty ?? badge["trigger_code"].text.nonempty, name: badge["name"].text), size: 50, earned: badge["published"].flag)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(badge["name"].text + (badge["is_secret"].flag ? " · سرّي" : "")).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                            if !badge["description"].text.isEmpty { Text(badge["description"].text).font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(2) }
                            Text("نالَه \(badge["earned_count"].int) · \(pointCount(badge["points"].int, plus: true))").font(Palette.font(11, bold: true)).foregroundStyle(Palette.greenDeep)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(get: { badge["published"].flag }, set: { on in
                            staff.run(on ? "فُعِّل الوسام" : "أُوقف الوسام", then: { staff.changed() }) {
                                try await staff.send(apiQuery("/api/badges", ["id": badge.id]), "PATCH", ["published": .bool(on)])
                            }
                        })).labelsHidden().tint(Palette.green).disabled(staff.busy).accessibilityLabel("تفعيل «\(badge["name"].text)»")
                    }
                }
            }
        }
    }
}

// MARK: - Certificates

struct CertificatesScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @State private var confirm: JSON?
    @State private var cloning: JSON?
    @State private var cloneName = ""
    var body: some View {
        ToolPage(title: "الشهادات", subtitle: "تُولَّد تلقائيًا لمن ينجح", path: "/api/mobile/staff-tools?view=certificates",
                 addTitle: "قالب شهادة", onAdd: { staff.open(StaffRoute.tool("cert_new")) }) { data in
            let list = data["certificates"].rows
            let needs = list.filter { !$0["designed"].flag || ["", "pending"].contains($0["template_image_key"].text) }.count
            ToolHero(headline: arabicCount(list.reduce(0) { $0 + $1["earned_count"].int }, one: "شهادة واحدة صدرت", two: "شهادتان صدرتا", few: "شهادات صدرت", many: "شهادة صدرت"), detail: "لكل قالب صورة التصميم وأماكن الاسم والتقدير، ويُصدرها النظام عند النجاح.",
                     icon: "rosette", stats: [("\(list.count)", "قوالب"), ("\(needs)", "تحتاج إعدادًا")])
            if list.isEmpty { StaffEmpty(title: "لا قوالب بعد", subtitle: "أنشئ قالبًا، ثم ارفع صورة الشهادة وحدّد مواضع الحقول.", icon: "rosette") }
            ForEach(list) { cert in
                let ready = cert["designed"].flag && !["", "pending"].contains(cert["template_image_key"].text)
                StaffCard {
                    HStack(spacing: 12) {
                        IconBadge(icon: "rosette", tone: ready ? Palette.greenDeep : Palette.amber, soft: ready ? Palette.greenSoft : Palette.amberSoft)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(cert["name"].text).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                            Text([cert["program_name"].text, cert["batch_name"].text].filter { !$0.isEmpty }.joined(separator: " · ")).font(Palette.font(12)).foregroundStyle(Palette.muted)
                        }
                        Spacer()
                        Pill(text: ready ? "جاهز · \(cert["earned_count"].int)" : "يحتاج إعدادًا", color: ready ? Palette.greenDeep : Palette.amber)
                    }
                    HStack(spacing: 16) {
                        Button { staff.open(StaffRoute.tool("cert_setup:\(cert.id)")) } label: { Label(ready ? "الإعداد" : "أكمل الإعداد", systemImage: "slider.horizontal.3") }
                            .foregroundStyle(ready ? Palette.brand : Palette.amber)
                        Button { cloneName = cert["name"].text + " (نسخة)"; cloning = cert } label: { Label("استنساخ", systemImage: "plus.square.on.square") }.foregroundStyle(Palette.brand)
                        Button(role: .destructive) { confirm = cert } label: { Label("حذف", systemImage: "trash") }.foregroundStyle(Palette.danger)
                    }.font(Palette.font(14, bold: true))
                }
            }
        }
        .alert("استنساخ «\(cloning?["name"].text ?? "")»", isPresented: Binding(get: { cloning != nil }, set: { if !$0 { cloning = nil } })) {
            TextField("اسم القالب الجديد", text: $cloneName)
            Button("استنساخ") {
                guard let cert = cloning else { return }
                staff.run("استُنسخ القالب", then: { staff.changed() }) {
                    try await staff.send("/api/certificates", "POST", ["clone_id": .string(cert.id), "name": .string(cloneName.trimmingCharacters(in: .whitespacesAndNewlines))])
                }
            }
            Button("إلغاء", role: .cancel) {}
        }
        .confirmationDialog("حذف «\(confirm?["name"].text ?? "")»؟", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
            Button("حذف", role: .destructive) {
                guard let item = confirm else { return }
                staff.run("حُذف القالب", then: { staff.changed() }) { try await staff.send(apiQuery("/api/certificates", ["id": item.id]), "DELETE") }
            }
        } message: { Text("الشهادات التي صدرت تبقى لأصحابها.") }
    }
}

struct CertificateCreateScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var program: String?
    @State private var batch: String?
    @State private var excellent = "90"
    @State private var veryGood = "80"
    @State private var good = "70"
    var body: some View {
        let programs = staff.overview?.managedPrograms ?? []
        FormScreen(title: "قالب شهادة جديد", save: "إنشاء القالب", valid: program != nil && !name.trimmingCharacters(in: .whitespaces).isEmpty, onSave: save) {
            FormGroup(title: "الشهادة") {
                FormField(text: $name, label: "اسم القالب", hint: "مثل: شهادة إتمام المسار التأسيسي")
                ScopePickers(programs: programs, program: $program, batch: $batch)
            }
            FormGroup(title: "التقديرات (الحد الأدنى ٪)") {
                HStack(spacing: 8) {
                    FormField(text: $excellent, label: "ممتاز", keyboard: .numberPad)
                    FormField(text: $veryGood, label: "جيد جدًا", keyboard: .numberPad)
                    FormField(text: $good, label: "جيد", keyboard: .numberPad)
                }
                Text("بعد الإنشاء: ارفع صورة التصميم وحدّد مواضع الاسم والتقدير، فيُصدرها النظام للناجحين.").font(Palette.font(12)).foregroundStyle(Palette.muted)
            }
        }
        .onAppear { if program == nil, programs.count == 1 { program = programs[0].id } }
    }
    private func save() {
        let grading = #"{"ممتاز":\#(Int(excellent) ?? 90),"جيد جدا":\#(Int(veryGood) ?? 80),"جيد":\#(Int(good) ?? 70)}"#
        let body: [String: JSON] = ["name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)), "program_id": .string(program ?? ""),
                                    "batch_id": batch.map { .string($0) } ?? .null, "template_image_key": .string("pending"),
                                    "fields_json": .string("[]"), "grading_json": .string(grading)]
        staff.run("أُنشئ القالب؛ أكمل إعداده") {
            let created = try await staff.send("/api/certificates", "POST", body)
            staff.changed(); staff.back()
            if let id = created["certificate"].id.nonempty { staff.open(StaffRoute.tool("cert_setup:\(id)")) }
        }
    }
}

private let certificateData: [(String, String)] = [
    ("student_name", "اسم الطالب"), ("program_name", "اسم البرنامج"), ("matn_name", "اسم المتن"), ("batch_name", "اسم الدفعة"), ("track_name", "اسم المسار"),
    ("country", "البلد"), ("grade", "التقدير"), ("score", "الدرجة (%)"), ("date", "تاريخ الإصدار"), ("supervisor_name", "اسم المشرف"), ("certificate_id", "رقم الشهادة"),
]

/// The template's picture, its design project (.certproj), and which data fills each field.
struct CertificateSetupScreen: View {
    let id: String
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var loaded = false
    @State private var name = ""
    @State private var image: String?
    @State private var design: JSON = .null
    @State private var mapping: [String: String] = [:]
    @State private var statics: [String: String] = [:]
    @State private var picking = false
    private let fixed = "__static__"
    private var fields: [(String, String)] {
        design["vars"].rows.compactMap { v in v["key"].text.nonempty.map { ($0, v["label"].text.nonempty ?? $0) } }
    }
    var body: some View {
        FormScreen(title: "إعداد الشهادة", subtitle: name, save: "حفظ القالب", valid: loaded && !name.trimmingCharacters(in: .whitespaces).isEmpty && image != nil && design.exists, onSave: save) {
            FormGroup(title: "القالب") { FormField(text: $name, label: "اسم القالب") }
            FormGroup(title: "التصميم") {
                UploadField(label: "صورة الشهادة", key: image, kind: "cert", types: [.image], icon: "photo") { image = $0 }
                OutlineButton(title: design.exists ? "ملف التصميم: \(fieldCount) · استبدال" : "ملف التصميم (.certproj)", icon: "square.and.pencil") { picking = true }
                Text("ملف التصميم يخرج من أداة تصميم الشهادات، وفيه أماكن الحقول وخطوطها.").font(Palette.font(12)).foregroundStyle(Palette.muted)
            }
            if !fields.isEmpty {
                FormGroup(title: "ماذا يُكتب في كل حقل") {
                    ForEach(fields, id: \.0) { field in
                        PickerField(label: field.1, choices: choices, value: mapping[field.0]) { mapping[field.0] = $0 }
                        if mapping[field.0] == fixed {
                            FormField(text: Binding(get: { statics[field.0] ?? "" }, set: { statics[field.0] = String($0.prefix(200)) }), label: "النص الثابت لـ«\(field.1)»")
                        }
                    }
                }
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.data, .json]) { result in
            guard case .success(let url) = result else { return }
            guard let data = readPicked(url), let project = try? JSON.decode(data), project["vars"].exists else { staff.notify("ملف التصميم غير صالح (.certproj)"); return }
            design = project; guess()
            staff.notify("قُرئ ملف التصميم: \(fieldCount)")
        }
        .task { await load() }
    }
    private var fieldCount: String { arabicCount(fields.count, one: "حقل واحد", two: "حقلان", few: "حقول", many: "حقلًا") }
    private var choices: [Choice] {
        [Choice(id: nil, name: "— لا شيء —"), Choice(id: fixed, name: "نص ثابت")] + certificateData.map { Choice(id: $0.0, name: $0.1) }
    }
    /// A field named like one of the platform's data is linked to it at once.
    private func guess() {
        for field in fields where mapping[field.0] == nil {
            if let match = certificateData.first(where: { $0.0 == field.0 || $0.1 == field.1 }) { mapping[field.0] = match.0 }
        }
    }
    /// Stored either as an object or as its text.
    private func object(_ value: JSON) -> JSON {
        if case .object = value { return value }
        return (try? JSON.decode(Data(value.text.utf8))) ?? .null
    }
    private func load() async {
        guard !loaded else { return }
        do {
            let data = try await staff.get(apiQuery("/api/certificates", ["id": id]))
            name = data["name"].text
            image = ["", "pending"].contains(data["template_image_key"].text) ? nil : data["template_image_key"].text
            design = object(data["design_json"])
            if case .object(let saved) = object(data["field_mappings_json"]) {
                for (key, value) in saved {
                    if certificateData.contains(where: { $0.0 == value.text }) { mapping[key] = value.text }
                    else if !value.text.isEmpty { mapping[key] = fixed; statics[key] = value.text }
                }
            }
            guess()
            loaded = true
        } catch { staff.notify(staffMessage(error)) }
    }
    private func save() {
        var maps: [String: JSON] = [:]
        for (key, value) in mapping { maps[key] = .string(value == fixed ? (statics[key] ?? "") : value) }
        let body: [String: JSON] = ["id": .string(id), "name": .string(name.trimmingCharacters(in: .whitespaces)), "design_json": design,
                                    "template_image_key": image.json, "field_mappings_json": .object(maps)]
        staff.run("حُفظ القالب، وسيُستعمل للناجحين", then: { staff.changed(); dismiss() }) { try await staff.send("/api/certificates", "PATCH", body) }
    }
}
