import SwiftUI

// MARK: - Programs

private let websiteTools: [StaffRole: [(String, String)]] = [
    .manager: [("tasks", "المهام"), ("challenges", "التحديات"), ("weekly-plans", "الخطة الأسبوعية"), ("certificates", "الشهادات"),
               ("grade-calculator", "حاسبة الدرجات"), ("rewards", "المكافآت"), ("coupons", "القسائم"), ("reports", "التقارير"),
               ("incomplete-enrollments", "تسجيلات غير مكتملة")],
    .supervisor: [("tasks", "المهام"), ("challenges", "التحديات"), ("leaderboard", "لوحة الصدارة"), ("weekly-plan", "الخطة الأسبوعية")],
    .admin: [("tasks", "المهام"), ("challenges", "التحديات"), ("certificates", "الشهادات"), ("rewards", "المكافآت"), ("coupons", "القسائم"),
             ("payments", "المدفوعات"), ("badges", "الأوسمة"), ("reports", "التقارير"), ("incomplete-enrollments", "تسجيلات غير مكتملة"),
             ("backup", "النسخ الاحتياطي")],
]

/// «البرامج»: programs with their batches, tracks and matns, the team, and the website's other tools.
struct StaffProgramsScreen: View {
    @EnvironmentObject private var staff: StaffContext
    var body: some View {
        let overview = staff.overview ?? StaffOverview(raw: .null)
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                DetailHeader(title: "البرامج والدفعات", subtitle: "برامجك ودفعاتها ومساراتها ومتونها").padding(.horizontal, -16)
                if overview.role.manages {
                    StaffCard(action: { staff.open(StaffRoute.team) }) {
                        HStack(spacing: 12) {
                            Image(systemName: "person.3.fill").font(.system(size: 18)).foregroundStyle(.white).frame(width: 48, height: 48)
                                .background(LinearGradient(colors: [Color(hex: 0x5B4BC4), Palette.brand], startPoint: .top, endPoint: .bottom), in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text("الفريق").font(Palette.font(17, bold: true)).foregroundStyle(Palette.ink)
                                Text("المشرفون، نطاقاتهم، وأداء كل منهم").font(Palette.font(13)).foregroundStyle(Palette.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.backward").foregroundStyle(Palette.muted)
                        }
                    }.accessibilityIdentifier("programs.team")
                }
                SectionTitle(title: "برامجي (\(overview.programs.count))")
                if overview.programs.isEmpty { StaffEmpty(title: "لا برامج بعد", subtitle: "تظهر هنا البرامج المسندة إليك.", icon: "point.3.connected.trianglepath.dotted") }
                ForEach(overview.programs) { program in
                    StaffCard(action: { staff.open(StaffRoute.program(program.id)) }) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(program.name).font(Palette.font(17, bold: true)).foregroundStyle(Palette.ink).lineLimit(2)
                                Text([arabicCount(program.batches.count, one: "دفعة واحدة", two: "دفعتان", few: "دفعات", many: "دفعة"),
                                      arabicCount(program.tracks.count, one: "مسار واحد", two: "مساران", few: "مسارات", many: "مسارًا"),
                                      arabicCount(program.matns.count, one: "متن واحد", two: "متنان", few: "متون", many: "متنًا")].joined(separator: " · "))
                                    .font(Palette.font(12)).foregroundStyle(Palette.muted)
                            }
                            Spacer()
                            Pill(text: program.roleLabel, color: Palette.brand)
                        }
                    }
                }
                if let tools = websiteTools[overview.role] {
                    SectionTitle(title: "أدوات أخرى على الموقع")
                    Text("تُفتح في المتصفح وأنت مسجّل الدخول.").font(Palette.font(13)).foregroundStyle(Palette.muted)
                    VStack(spacing: 0) {
                        ForEach(Array(tools.enumerated()), id: \.offset) { index, tool in
                            Button { staff.openWebsite("\(overview.role.dashboard)/\(tool.0)") } label: {
                                HStack(spacing: 12) {
                                    Text(String(tool.1.replacingOccurrences(of: "ال", with: "", options: .anchored).prefix(1)))
                                        .font(Palette.font(15, bold: true)).foregroundStyle(.white).frame(width: 38, height: 38)
                                        .background(ChannelPalette.gradient(Color(hex: ChannelPalette.values[index % ChannelPalette.values.count])),
                                                    in: RoundedRectangle(cornerRadius: 12))
                                    Text(tool.1).font(Palette.font(16)).foregroundStyle(Palette.ink)
                                    Spacer()
                                    Image(systemName: "arrow.up.forward.square").foregroundStyle(Palette.muted)
                                }.padding(.horizontal, 16).padding(.vertical, 11).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            if index < tools.count - 1 { Divider().padding(.horizontal, 16) }
                        }
                    }.background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 110)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .refreshable { await staff.refreshOverview() }
    }
}

struct ProgramDetailScreen: View {
    let id: String
    @EnvironmentObject private var staff: StaffContext
    @State private var adding: String?
    @State private var editingMatn: JSON?
    var body: some View {
        if let program = staff.overview?.program(id) {
            let canEdit = program.managed || staff.role == .admin
            VStack(spacing: 0) {
                DetailHeader(title: program.name, subtitle: "البرنامج")
                StaffScroll(refresh: { await staff.refreshOverview() }) {
                    SectionTitle(title: "الدفعات (\(program.batches.count))", actionTitle: canEdit ? "إضافة" : nil) { adding = "batch" }
                    if program.batches.isEmpty { hint("لا دفعات. الدروس والطلاب على مستوى البرنامج كله.") }
                    ForEach(program.batches) { b in
                        itemRow("calendar", b["name"].text, [b["start_date"].text, b["end_date"].text].filter { !$0.isEmpty }.joined(separator: " ← "))
                    }
                    SectionTitle(title: "المسارات (\(program.tracks.count))", actionTitle: canEdit ? "إضافة" : nil) { adding = "track" }
                    if program.tracks.isEmpty { hint("لا مسارات.") }
                    ForEach(program.tracks) { t in
                        itemRow("arrow.triangle.branch", t["name"].text, program.batch(t["batch_id"].text.nonempty)?["name"].text ?? "كل الدفعات")
                    }
                    SectionTitle(title: "المتون (\(program.matns.count))", actionTitle: canEdit ? "إضافة" : nil) { adding = "matn" }
                    if program.matns.isEmpty { hint("لا متون. المتون تصنّف الدروس وأسئلة البنك.") }
                    ForEach(program.matns) { m in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Image(systemName: "book").foregroundStyle(Palette.brand)
                                Text(m["name"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                                Spacer()
                                if canEdit {
                                    Button { editingMatn = m } label: { Image(systemName: "pencil") }.foregroundStyle(Palette.brand).accessibilityLabel("تعديل المتن")
                                    Button("قسم +") { adding = "section:\(m.id)" }.font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand)
                                }
                            }
                            let sections = m["sections"].rows.map { $0["name"].text }
                            if !sections.isEmpty { Text(sections.joined(separator: " · ")).font(Palette.font(12)).foregroundStyle(Palette.muted) }
                        }.padding(14).background(Palette.paper, in: RoundedRectangle(cornerRadius: 18))
                    }
                }
            }
            .sheet(item: $editingMatn) { m in MatnSheet(matn: m).environmentObject(staff).presentationDetents([.medium, .large]) }
            .sheet(item: Binding(get: { adding.map { AddKind(id: $0) } }, set: { adding = $0?.id })) { kind in
                AddStructureSheet(kind: kind.id, program: program).environmentObject(staff)
            }
        } else {
            VStack { DetailHeader(title: "البرنامج"); StaffEmpty(title: "البرنامج غير متاح", subtitle: "ربما أُزيل من حسابك.", icon: "magnifyingglass").padding(16); Spacer() }
        }
    }
    private func hint(_ text: String) -> some View { Text(text).font(Palette.font(13)).foregroundStyle(Palette.muted).padding(.horizontal, 6) }
    private func itemRow(_ icon: String, _ title: String, _ subtitle: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(Palette.brand).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                if !subtitle.isEmpty { Text(subtitle).font(Palette.font(12)).foregroundStyle(Palette.muted) }
            }
            Spacer()
        }.padding(14).background(Palette.paper, in: RoundedRectangle(cornerRadius: 18))
    }
}

private struct AddKind: Identifiable { let id: String }

private struct AddStructureSheet: View {
    let kind: String
    let program: StaffProgram
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var prefix = ""
    @State private var batch: String?
    var body: some View {
        let title: String = {
            switch kind {
            case "batch": return "دفعة جديدة"
            case "track": return "مسار جديد"
            case "matn": return "متن جديد"
            default: return "قسم جديد في «\(program.matn(String(kind.dropFirst(8)))?["name"].text ?? "")»"
            }
        }()
        let prefixValue = Int(prefix) ?? 0
        let valid = !name.trimmingCharacters(in: .whitespaces).isEmpty && (kind != "batch" || (1...99).contains(prefixValue))
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(Palette.font(20, bold: true)).foregroundStyle(Palette.ink)
            FormField(text: $name, label: "الاسم")
            if kind == "batch" { FormField(text: $prefix, label: "رمز الدفعة في الرقم الأكاديمي (1–99)", keyboard: .numberPad) }
            if kind == "track" && !program.batches.isEmpty {
                PickerField(label: "الدفعة", choices: [Choice(id: nil, name: "كل الدفعات")] + program.batchChoices, value: batch) { batch = $0 }
            }
            StaffButton(title: "إضافة", icon: "plus", busy: staff.busy, enabled: valid) { save() }
            Spacer(minLength: 0)
        }
        .padding(20).background(Palette.canvas)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
    private func save() {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let programID: JSON = .string(program.id)
        let (path, body): (String, [String: JSON]) = {
            switch kind {
            case "batch": return ("/api/batches", ["program_id": programID, "name": .string(clean), "academic_prefix": .string(prefix), "start_date": .null, "end_date": .null])
            case "track": return ("/api/tracks", ["program_id": programID, "batch_id": batch.json, "name": .string(clean)])
            case "matn": return ("/api/matns", ["program_id": programID, "name": .string(clean)])
            default: return ("/api/matn-sections", ["program_id": programID, "matn_id": .string(String(kind.dropFirst(8))), "name": .string(clean)])
            }
        }()
        staff.run("أُضيف «\(clean)»", then: { staff.invalidate("view=overview"); staff.changed(); dismiss() }) {
            try await staff.send(path, "POST", body)
        }
    }
}

// MARK: - Team

struct TeamScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    @State private var tab = 0
    @State private var member: JSON?
    @State private var creating = false
    @State private var query = ""
    private let path = "/api/staff-app?view=team"
    var body: some View {
        VStack(spacing: 0) {
            DetailHeader(title: "الفريق", subtitle: "المشرفون والمديرون")
            SegmentBar(items: [Segment(title: "الأعضاء"), Segment(title: "أداء المشرفين")], selected: tab) { tab = $0 }
            if tab == 0 { SearchField(text: $query, prompt: "ابحث عن عضو…") }
            StaffScroll(refresh: { await load.load(path, staff) }) {
                LoadView(load: load, retry: { Task { await load.load(path, staff) } }) { team in
                    if tab == 0 {
                        if !(staff.overview?.managedPrograms.isEmpty ?? true) {
                            Button { staff.open(StaffRoute.tool("add_member")) } label: {
                                MoreRow(icon: "person.2.badge.plus", title: "أضف عضوًا لديه حساب", subtitle: "ابحث بالاسم أو البريد ثم اختر البرنامج والدور")
                            }.buttonStyle(PressStyle())
                        }
                        let members = team["members"].rows.filter { matchesSearch(query, $0["full_name"].text, $0["email"].text, $0["program_name"].text) }
                        if members.isEmpty { StaffEmpty(title: "لا أعضاء", subtitle: "أضف مشرفًا ليتابع مجموعة من الطلاب.", icon: "person.3") }
                        let groups = Dictionary(grouping: members) { $0["program_name"].text }
                        ForEach(groups.keys.sorted(), id: \.self) { programName in
                            let list = groups[programName] ?? []
                            SectionTitle(title: "\(programName) (\(list.count))")
                            ForEach(list, id: \.self) { m in
                                PersonRow(name: m["full_name"].text, subtitle: memberLine(m), action: { member = m }) {
                                    ContactButtons(whatsapp: m["whatsapp"].text, telegram: m["telegram_id"].text)
                                }
                            }
                        }
                    } else {
                        let performance = team["performance"].rows.sorted { pending($0) > pending($1) }
                        if !performance.isEmpty {
                            let late = performance.filter { performanceStatus($0).0 == "متأخر" }.count
                            let done = performance.filter { performanceStatus($0).0 == "منجز" }.count
                            ToolHero(headline: arabicCount(performance.count, one: "مشرف واحد", two: "مشرفان", few: "مشرفين", many: "مشرفًا"),
                                     detail: "المتأخّر: أكثر من 4 أعمال تنتظره.", icon: "chart.bar",
                                     stats: [("\(done)", "منجز"), ("\(performance.count - done - late)", "قيد الإنجاز"), ("\(late)", "متأخر")])
                        }
                        if performance.isEmpty { StaffEmpty(title: "لا بيانات أداء بعد", subtitle: "يظهر هنا أداء كل مشرف عند إسناد طلاب إليه.", icon: "chart.bar") }
                        ForEach(Array(performance.enumerated()), id: \.offset) { _, p in PerformanceCard(p: p) }
                    }
                }
            }
        }
        .overlay(alignment: .bottomLeading) {
            if !(staff.overview?.managedPrograms.isEmpty ?? true) {
                FloatingAction(title: "مشرف جديد", icon: "person.badge.plus") { creating = true }.padding(.bottom, -70)
            }
        }
        .task(id: staff.revision) { await load.load(path, staff) }
        .sheet(item: $member) { m in MemberSheet(member: m).environmentObject(staff) }
        .sheet(isPresented: $creating) { NewSupervisorSheet().environmentObject(staff) }
    }
    private func pending(_ p: JSON) -> Int { p["pending_reviews"].int + p["pending_questions"].int + p["pending_requests"].int }
    private func memberLine(_ m: JSON) -> String {
        let manager = m["role"].text == "PROGRAM_MANAGER"
        var parts = [manager ? "مدير" : "مشرف"]
        if !manager {
            if m["covers_all_tracks"].flag || m["track_names"].text.isEmpty { parts.append(m["batch_names"].text.nonempty ?? "كل البرنامج") }
            else { parts.append(m["track_names"].text) }
            parts.append(studentCount(m["students"].int))
        }
        return parts.joined(separator: " · ")
    }
}

/// Done (nothing waits), in progress, or late (more than four jobs wait) — the website's status.
func performanceStatus(_ p: JSON) -> (String, Color) {
    let waiting = p["pending_reviews"].int + p["pending_questions"].int
    return waiting == 0 ? ("منجز", Palette.greenDeep) : waiting > 4 ? ("متأخر", Palette.danger) : ("قيد الإنجاز", Palette.amber)
}

private struct PerformanceCard: View {
    let p: JSON
    @EnvironmentObject private var staff: StaffContext
    var body: some View {
        let status = performanceStatus(p)
        StaffCard {
            HStack(spacing: 12) {
                StaffAvatar(name: p["name"].text, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p["name"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                    Text("\(studentCount(p["students"].int)) · آخر ظهور \(relativeTime(p["last_active"].double).nonempty ?? "غير معروف")")
                        .font(Palette.font(12)).foregroundStyle(Palette.muted)
                }
                Spacer()
                Pill(text: status.0, color: status.1)
                if p["at_risk"].int > 0 { Pill(text: "\(p["at_risk"].int) متعثّر", color: Palette.danger) }
            }
            HStack(spacing: 8) {
                fact("\(p["pending_reviews"].int)", "تسجيلات معلّقة", p["pending_reviews"].int > 10)
                fact("\(p["pending_questions"].int)", "أسئلة معلّقة", p["pending_questions"].int > 5)
                fact(p["pass_rate"].exists ? percent(Int(p["pass_rate"].double)) : "—", "نسبة النجاح", false)
                fact(p["attendance_rate"].exists ? percent(Int(p["attendance_rate"].double)) : "—", "الحضور", false)
            }
            HStack(spacing: 8) {
                if p["avg_score"].exists { Text("متوسط الدرجات \(percent(Int(p["avg_score"].double.rounded())))").font(Palette.font(12)).foregroundStyle(Palette.muted) }
                if p["pending_requests"].int > 0 { Text("· \(p["pending_requests"].int) طلبات معلّقة").font(Palette.font(12)).foregroundStyle(Palette.muted) }
                Spacer()
                let userID = p["user_id"].text.nonempty ?? p.id
                if !userID.isEmpty {
                    Button {
                        staff.run {
                            let result = try await staff.send("/api/conversations", "POST", ["user_id": .string(userID)])
                            staff.open(StaffRoute.chat(result["conversation"].id, p["name"].text))
                        }
                    } label: { Label("مراسلة", systemImage: "message") }.font(Palette.font(13, bold: true)).foregroundStyle(Palette.brand)
                }
            }
        }
    }
    private func fact(_ value: String, _ label: String, _ warn: Bool) -> some View {
        VStack(spacing: 2) {
            Text(value).font(Palette.font(15, bold: true)).foregroundStyle(warn ? Palette.danger : Palette.ink)
            Text(label).font(Palette.font(10, bold: true)).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity).padding(.vertical, 8).background(warn ? Palette.dangerSoft : Palette.canvas, in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct MemberSheet: View {
    let member: JSON
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var batch: String?
    @State private var tracks: Set<String> = []
    @State private var confirmRemove = false
    @State private var ready = false
    var body: some View {
        let program = staff.overview?.program(member["program_id"].text)
        let canManage = program != nil && (program?.managed == true || staff.role == .admin)
        let name = member["full_name"].text
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    StaffAvatar(name: name, size: 54)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(Palette.font(20, bold: true)).foregroundStyle(Palette.ink)
                        Text([member["email"].text, member["program_name"].text].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(Palette.font(13)).foregroundStyle(Palette.muted)
                    }
                }
                HStack(spacing: 8) {
                    ContactButtons(whatsapp: member["whatsapp"].text, telegram: member["telegram_id"].text, compact: false)
                    Button {
                        staff.run(nil, then: nil) {
                            let result = try await staff.send("/api/conversations", "POST", ["user_id": .string(member["user_id"].text)])
                            dismiss()
                            staff.open(StaffRoute.chat(result["conversation"].id, name))
                        }
                    } label: {
                        Label("رسالة", systemImage: "message").font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand)
                            .padding(.horizontal, 14).frame(minHeight: 42).overlay(Capsule().stroke(Palette.brand.opacity(0.35)))
                    }.buttonStyle(.plain)
                }
                if canManage && member["user_id"].text != staff.meID {
                    HStack(spacing: 8) {
                        OutlineButton(title: "تعديل البيانات وكلمة المرور", icon: "pencil") {
                            dismiss(); staff.open(StaffRoute.tool("account:\(member["user_id"].text):staff"))
                        }
                        let toManager = member["role"].text == "SUPERVISOR"
                        OutlineButton(title: toManager ? "اجعله مديرًا" : "اجعله مشرفًا", icon: "arrow.left.arrow.right", tone: Palette.greenDeep) {
                            staff.run(toManager ? "صار مدير برنامج" : "صار مشرفًا", then: { staff.invalidate("team"); staff.changed(); dismiss() }) {
                                try await staff.send("/api/staff", "PATCH", ["user_id": member["user_id"], "program_id": member["program_id"],
                                                                             "role": .string(toManager ? "PROGRAM_MANAGER" : "SUPERVISOR")])
                            }
                        }
                    }
                }
                if canManage, member["role"].text == "SUPERVISOR", let program {
                    Text("نطاق الإشراف").font(Palette.font(14, bold: true)).foregroundStyle(Palette.greenDeep)
                    if !program.batches.isEmpty {
                        PickerField(label: "الدفعة", choices: [Choice(id: nil, name: "كل الدفعات")] + program.batchChoices, value: batch) { batch = $0; tracks = [] }
                    }
                    let options = program.tracksFor(batch)
                    if !options.isEmpty {
                        Text("المسارات (اتركها فارغة لكل المسارات)").font(Palette.font(13)).foregroundStyle(Palette.muted)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(options) { t in
                                    StaffChip(title: t["name"].text, selected: tracks.contains(t.id)) {
                                        if tracks.contains(t.id) { tracks.remove(t.id) } else { tracks.insert(t.id) }
                                    }
                                }
                            }
                        }
                    }
                    StaffButton(title: "حفظ النطاق", busy: staff.busy) {
                        let body: [String: JSON] = ["user_id": .string(member["user_id"].text), "program_id": .string(program.id), "role": .string("SUPERVISOR"),
                                                    "batch_id": batch.json, "track_ids": .array(tracks.sorted().map { .string($0) })]
                        staff.run("حُفظ نطاق \(greetingName(name) ?? "")", then: { staff.invalidate("view=team", "view=students"); staff.changed(); dismiss() }) {
                            try await staff.send("/api/staff", "POST", body)
                        }
                    }
                }
                if canManage {
                    Button("إزالة من \(member["program_name"].text)") { confirmRemove = true }
                        .font(Palette.font(15, bold: true)).foregroundStyle(Palette.danger).frame(maxWidth: .infinity).padding(.top, 4)
                }
            }.padding(20)
        }
        .background(Palette.canvas)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            guard !ready else { return }
            ready = true
            batch = member["batch_ids"].text.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) }
            tracks = Set(member["track_ids"].text.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        }
        .confirmationDialog("إزالة \(name)؟", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("إزالة", role: .destructive) {
                staff.run("أُزيل من البرنامج", then: { staff.invalidate("view=team", "view=students"); staff.changed(); dismiss() }) {
                    try await staff.send(apiQuery("/api/staff", ["user_id": member["user_id"].text, "program_id": member["program_id"].text]), "DELETE")
                }
            }
        } message: { Text("يفقد الوصول إلى «\(member["program_name"].text)»، ويبقى حسابه.") }
    }
}

private struct NewSupervisorSheet: View {
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var email = ""
    @State private var programID: String?
    @State private var batch: String?
    @State private var track: String?
    @State private var role = "SUPERVISOR"
    @State private var more: Set<String> = []
    @State private var created: (password: String, emailed: Bool)?
    var body: some View {
        let programs = staff.overview?.managedPrograms ?? []
        let program = programs.first { $0.id == programID }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let created {
                    Text("أُنشئ الحساب").font(Palette.font(22, bold: true)).foregroundStyle(Palette.ink)
                    Text(created.emailed ? "أُرسلت بيانات الدخول إلى \(email)." : "لم يُرسل البريد؛ أرسل البيانات للمشرف بنفسك.").font(Palette.font(14)).foregroundStyle(Palette.muted)
                    Text("كلمة المرور المؤقتة").font(Palette.font(14, bold: true)).foregroundStyle(Palette.ink)
                    Text(created.password).font(Palette.font(26, bold: true)).foregroundStyle(Palette.brand).textSelection(.enabled)
                    Text("يطلب منه التطبيق تغييرها عند أول دخول.").font(Palette.font(12)).foregroundStyle(Palette.muted)
                    StaffButton(title: "نسخ وإغلاق", icon: "doc.on.doc") {
                        UIPasteboard.general.string = "البريد: \(email)\nكلمة المرور: \(created.password)"
                        staff.invalidate("view=team", "view=students"); staff.changed(); dismiss()
                    }
                } else {
                    Text(role == "PROGRAM_MANAGER" ? "مدير برنامج جديد" : "مشرف جديد").font(Palette.font(22, bold: true)).foregroundStyle(Palette.ink)
                    // The super admin also creates program managers; everyone may add more programs.
                    if staff.role == .admin {
                        ChipFlow(options: [("SUPERVISOR", "مشرف"), ("PROGRAM_MANAGER", "مدير برنامج")], selected: role) { role = $0; batch = nil; track = nil }
                    }
                    FormField(text: $name, label: "الاسم الكامل")
                    FormField(text: $email, label: "البريد الإلكتروني", keyboard: .emailAddress)
                    PickerField(label: "البرنامج", choices: programs.map { Choice(id: $0.id, name: $0.name) }, value: programID) { programID = $0; batch = nil; track = nil }
                    if role == "SUPERVISOR", let program, !program.batches.isEmpty {
                        PickerField(label: "الدفعة", choices: [Choice(id: nil, name: "كل الدفعات")] + program.batchChoices, value: batch) { batch = $0; track = nil }
                    }
                    if role == "SUPERVISOR", let program, !program.tracksFor(batch).isEmpty {
                        PickerField(label: "المسار", choices: [Choice(id: nil, name: "كل المسارات")] + program.trackChoices(batch), value: track) { track = $0 }
                    }
                    let others = programs.filter { $0.id != programID }
                    if programID != nil, !others.isEmpty {
                        Text("برامج أخرى (اختياري)").font(Palette.font(13, bold: true)).foregroundStyle(Palette.muted)
                        ChipFlow(options: others.map { ($0.id, (more.contains($0.id) ? "✓ " : "") + $0.name) }, selected: "") { id in
                            if more.contains(id) { more.remove(id) } else { more.insert(id) }
                        }
                    }
                    StaffButton(title: "إنشاء الحساب", icon: "person.badge.plus", busy: staff.busy,
                                enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty && email.contains("@") && programID != nil) { create() }
                }
            }.padding(20)
        }
        .background(Palette.canvas)
        .presentationDetents([.large])
        .interactiveDismissDisabled(created != nil)
        .onAppear { if programID == nil, programs.count == 1 { programID = programs[0].id } }
    }
    private func create() {
        let first = programID ?? ""
        let ids: [String] = [first] + more.filter { $0 != first }.sorted()
        let body: [String: JSON] = ["full_name": .string(name.trimmingCharacters(in: .whitespaces)), "email": .string(email.trimmingCharacters(in: .whitespaces)),
                                    "role": .string(role), "program_ids": .array(ids.map { JSON.string($0) }),
                                    "scope_batch_id": batch.json, "scope_track_id": track.json]
        staff.run {
            let result = try await staff.send("/api/staff", "POST", body)
            withAnimation { created = (result["temp_password"].text, result["email_sent"].flag) }
        }
    }
}

// MARK: - Messages

struct ConversationsScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    @State private var searching = false
    private let path = "/api/conversations"
    var body: some View {
        VStack(spacing: 0) {
            DetailHeader(title: "الرسائل")
            StaffScroll(refresh: { await load.load(path, staff) }) {
                LoadView(load: load, retry: { Task { await load.load(path, staff) } }) { value in
                    let list = value["conversations"].rows
                    if list.isEmpty { StaffEmpty(title: "لا محادثات", subtitle: "ابدأ محادثة مع طالب أو زميل.", icon: "message") }
                    ForEach(list) { c in
                        let title = conversationTitle(c)
                        PersonRow(name: title, subtitle: c["last_message"].text.nonempty ?? "لا رسائل بعد", action: { staff.open(StaffRoute.chat(c.id, title)) })
                    }
                }
            }
        }
        .overlay(alignment: .bottomLeading) {
            FloatingAction(title: "محادثة جديدة", icon: "square.and.pencil") { searching = true }.padding(.bottom, -70)
        }
        .task {
            await load.load(path, staff)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 20_000_000_000)
                if Task.isCancelled { break }
                await load.load(path, staff)
            }
        }
        .sheet(isPresented: $searching) {
            UserSearchSheet(title: "محادثة جديدة") { hit in
                searching = false
                staff.run {
                    let result = try await staff.send("/api/conversations", "POST", ["user_id": .string(hit.id)])
                    staff.open(StaffRoute.chat(result["conversation"].id, hit["full_name"].text))
                    await load.load(path, staff)
                }
            }.environmentObject(staff)
        }
    }
}

func conversationTitle(_ c: JSON) -> String {
    c["title"].text.nonempty ?? c["other_names"].text.replacingOccurrences(of: ",", with: "، ").nonempty ?? "محادثة"
}

struct UserSearchSheet: View {
    let title: String
    var roles: String? = nil
    var onPick: (JSON) -> Void
    @EnvironmentObject private var staff: StaffContext
    @State private var query = ""
    @State private var hits: [JSON] = []
    @State private var busy = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Palette.font(21, bold: true)).foregroundStyle(Palette.ink).padding(.horizontal, 20).padding(.top, 20)
            SearchField(text: $query, prompt: "اكتب حرفين من الاسم أو الرقم…")
            if busy { ErteqaaLoader(size: 30).frame(maxWidth: .infinity) }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(hits) { hit in
                        PersonRow(name: hit["full_name"].text, subtitle: subtitle(hit), action: { onPick(hit) })
                    }
                    if query.trimmingCharacters(in: .whitespaces).count >= 2 && hits.isEmpty && !busy {
                        Text("لا نتائج ضمن من يمكنك مراسلتهم.").font(Palette.font(13)).foregroundStyle(Palette.muted)
                    }
                }.padding(.horizontal, 16).padding(.bottom, 30)
            }
        }
        .background(Palette.canvas)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task(id: query) {
            let text = query.trimmingCharacters(in: .whitespaces)
            guard text.count >= 2 else { hits = []; return }
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            busy = true
            defer { busy = false }
            var params = ["q": text]
            if let roles { params["roles"] = roles }
            hits = (try? await staff.get(apiQuery("/api/users/search", params)))?["users"].rows ?? []
        }
    }
    private func subtitle(_ hit: JSON) -> String {
        let role: String
        switch hit["role"].text {
        case "STUDENT": role = "طالب"
        case "SUPERVISOR": role = "مشرف"
        case "PROGRAM_MANAGER": role = "مدير برنامج"
        case "SUPER_ADMIN": role = "الإدارة العامة"
        default: role = ""
        }
        return [role, hit["academic_number"].text.nonempty ?? hit["email"].text].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct StaffChatScreen: View {
    let id: String
    let title: String
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    @State private var text = ""
    @State private var sending = false
    private var path: String { apiQuery("/api/messages", ["conversation_id": id]) }
    var body: some View {
        let messages = load.value["messages"].rows
        VStack(spacing: 0) {
            DetailHeader(title: title, subtitle: "محادثة")
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 6) {
                        if load.value.exists && messages.isEmpty {
                            StaffEmpty(title: "ابدأ المحادثة", subtitle: "اكتب رسالتك الأولى بالأسفل.", icon: "message")
                        }
                        if !load.value.exists {
                            if let error = load.error { Text(error).font(Palette.font(14)).foregroundStyle(Palette.danger).padding(30) }
                            else { ErteqaaLoader(size: 34).padding(40) }
                        }
                        ForEach(messages) { m in bubble(m).id(m.id) }
                    }.padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: 720).frame(maxWidth: .infinity)
                }
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
            }
            HStack(spacing: 8) {
                TextField("اكتب رسالة…", text: $text, axis: .vertical).lineLimit(1...5).font(Palette.font(16))
                    .padding(12).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 20))
                    .accessibilityIdentifier("staff.chat.input")
                Button(action: send) {
                    ZStack {
                        Circle().fill(Palette.brand)
                        if sending { ErteqaaLoader(size: 20, color: .white, accent: .white.opacity(0.75)) } else { Image(systemName: "paperplane.fill").foregroundStyle(.white).flipsForRightToLeftLayoutDirection(true) }
                    }.frame(width: 50, height: 50)
                }.disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending)
                    .accessibilityLabel("إرسال").accessibilityIdentifier("staff.chat.send")
            }.padding(.horizontal, 12).padding(.vertical, 8).background(Palette.paper)
        }
        .task {
            await load.load(path, staff)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                if Task.isCancelled { break }
                await load.load(path, staff)
            }
        }
    }
    private func send() {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        sending = true
        Task {
            defer { sending = false }
            do {
                try await staff.send("/api/messages", "POST", ["conversation_id": .string(id), "body": .string(body)])
                text = ""
                staff.invalidate("/api/conversations")
                if staff.session.demo {
                    var rows = load.value["messages"].rows
                    rows.append(.object(["id": .string(UUID().uuidString), "sender_id": .string(staff.meID), "body": .string(body),
                                         "created_at": .number(Date().timeIntervalSince1970)]))
                    load.value = .object(["messages": .array(rows)])
                } else {
                    await load.load(path, staff)
                }
            } catch { staff.notify(staffMessage(error)) }
        }
    }
    @ViewBuilder private func bubble(_ m: JSON) -> some View {
        let mine = m["sender_id"].text == staff.meID
        HStack {
            if !mine { Spacer(minLength: 50) }
            VStack(alignment: .leading, spacing: 3) {
                if !mine, let sender = m["sender_name"].text.nonempty {
                    Text(sender).font(Palette.font(11, bold: true)).foregroundStyle(Palette.greenDeep)
                }
                Text(m["body"].text).font(Palette.font(15)).foregroundStyle(mine ? .white : Palette.ink).textSelection(.enabled)
                Text(relativeTime(m["created_at"].double)).font(Palette.font(10)).foregroundStyle(mine ? .white.opacity(0.7) : Palette.muted)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background {
                if mine {
                    UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: 4, topTrailingRadius: 18)
                        .fill(LinearGradient(colors: [Color(hex: 0x5B4BC4), Palette.brand], startPoint: .top, endPoint: .bottom))
                } else {
                    UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 4, bottomTrailingRadius: 18, topTrailingRadius: 18).fill(Palette.paper)
                }
            }
            if mine { Spacer(minLength: 50) }
        }
    }
}

// MARK: - Notifications

struct StaffAlertsScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    @State private var read: Set<String> = []
    @State private var expanded: String?
    private let path = "/api/mobile/notifications"
    var body: some View {
        VStack(spacing: 0) {
            DetailHeader(title: "الإشعارات")
            StaffScroll(refresh: { await load.load(path, staff) }) {
                LoadView(load: load, retry: { Task { await load.load(path, staff) } }) { value in
                    let alerts = value["notifications"].rows
                    if alerts.isEmpty {
                        StaffEmpty(title: "لا إشعارات", subtitle: "إشعارات الإدارة تظهر هنا، وتنبيهات العمل تصلك على الهاتف مباشرة.", icon: "bell")
                    }
                    ForEach(alerts) { alert in
                        let unread = !alert["is_read"].flag && !read.contains(alert.id)
                        StaffCard(padding: 14, action: { open(alert, unread: unread) }) {
                            HStack(alignment: .top, spacing: 10) {
                                Circle().fill(unread ? Palette.green : Color.clear).frame(width: 9, height: 9).padding(.top, 7)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(alert["title"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                                    if let body = alert["body"].text.nonempty {
                                        Text(body).font(Palette.font(14)).foregroundStyle(Palette.muted).lineLimit(expanded == alert.id ? nil : 2).multilineTextAlignment(.leading)
                                    }
                                    Text([alert["program_name"].text, relativeTime(alert["created_at"].double)].filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(Palette.font(11)).foregroundStyle(Palette.muted)
                                }
                            }
                        }
                    }
                }
            }
        }
        .overlay(alignment: .bottomLeading) {
            FloatingAction(title: "إشعار جديد", icon: "megaphone.fill") { staff.open(StaffRoute.compose(nil)) }.padding(.bottom, -70)
        }
        .task { await load.load(path, staff) }
    }
    private func open(_ alert: JSON, unread: Bool) {
        withAnimation(.easeOut(duration: 0.2)) { expanded = expanded == alert.id ? nil : alert.id }
        guard unread else { return }
        read.insert(alert.id)
        staff.unreadAlerts = max(0, staff.unreadAlerts - 1)
        Task { _ = try? await staff.send("/api/mobile/notifications", "POST", ["notification_id": .string(alert.id)]) }
    }
}

/// Sends a notification exactly as the dashboard does.
struct ComposeNotificationScreen: View {
    let target: StaffTarget?
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var ready = false
    @State private var programID: String?
    @State private var audience = "STUDENT"
    @State private var batch: String?
    @State private var track: String?
    @State private var title = ""
    @State private var text = ""
    @State private var popup = false
    /// Supervisors target only the batches and tracks they are assigned to (staff-tools view=notifications).
    @StateObject private var allowed = StaffLoad()
    private func batchChoices(_ program: StaffProgram) -> [Choice] {
        guard staff.role == .supervisor, allowed.value.exists else { return program.batchChoices }
        return allowed.value["batches"].rows.filter { $0["program_id"].text == program.id }.map { Choice(id: $0.id, name: $0["name"].text) }
    }
    private func trackChoices(_ program: StaffProgram) -> [Choice] {
        guard staff.role == .supervisor, allowed.value.exists else { return program.trackChoices(batch) }
        return allowed.value["tracks"].rows.filter { $0["program_id"].text == program.id && (batch == nil || $0["batch_id"].text.isEmpty || $0["batch_id"].text == batch) }
            .map { Choice(id: $0.id, name: $0["name"].text) }
    }
    var body: some View {
        let role = staff.role
        let programs = (staff.overview?.programs ?? []).filter { role == .admin || (role == .supervisor ? $0.myRole == "SUPERVISOR" : $0.managed) }
        let program = staff.overview?.program(programID)
        let audiences: [Choice] = {
            switch role {
            case .supervisor: return [Choice(id: "STUDENT", name: "طلابي")]
            case .manager: return [Choice(id: "STUDENT", name: "الطلاب"), Choice(id: "SUPERVISOR", name: "المشرفون"), Choice(id: "MANAGERS_AND_SUPERVISORS", name: "المديرون والمشرفون")]
            case .admin: return [Choice(id: "ALL", name: "الجميع"), Choice(id: "STUDENT", name: "الطلاب"), Choice(id: "SUPERVISOR", name: "المشرفون"),
                                 Choice(id: "PROGRAM_MANAGER", name: "مديرو البرامج"), Choice(id: "STAFF", name: "كل الطاقم")]
            }
        }()
        let needsProgram = role != .admin || target != nil
        let valid = !title.trimmingCharacters(in: .whitespaces).isEmpty && !text.trimmingCharacters(in: .whitespaces).isEmpty && (!needsProgram || programID != nil)
        FormScreen(title: target.map { "إشعار لـ \(greetingName($0.name) ?? "الطالب")" } ?? "إشعار جديد", save: "إرسال الإشعار", valid: valid, onSave: send) {
            FormGroup(title: "إلى") {
                if let target {
                    PersonRow(name: target.name, subtitle: program?.name)
                } else {
                    PickerField(label: "البرنامج", choices: (role == .admin ? [Choice(id: nil, name: "كل البرامج")] : []) + programs.map { Choice(id: $0.id, name: $0.name) },
                                value: programID) { programID = $0; batch = nil; track = nil }
                    if audiences.count > 1 {
                        PickerField(label: "الفئة", choices: audiences, value: audience) { audience = $0 ?? "STUDENT"; track = nil }
                    }
                    if let program, !program.batches.isEmpty {
                        PickerField(label: "الدفعة", choices: [Choice(id: nil, name: staff.role == .supervisor ? "كل دفعاتي" : "كل الدفعات")] + batchChoices(program), value: batch) { batch = $0; track = nil }
                    }
                    if let program, audience == "STUDENT", !program.tracksFor(batch).isEmpty {
                        PickerField(label: "المسار", choices: [Choice(id: nil, name: "كل المسارات")] + trackChoices(program), value: track) { track = $0 }
                    }
                    if role == .supervisor { Text("يصل إلى طلابك المسندين إليك فقط.").font(Palette.font(12)).foregroundStyle(Palette.muted) }
                }
            }
            FormGroup(title: "الرسالة") {
                FormField(text: $title, label: "العنوان")
                FormField(text: $text, label: "النص", lines: 4)
                ToggleRow(title: "نافذة منبثقة", subtitle: "تظهر للمستلم عند فتح المنصة", isOn: popup) { popup = $0 }
            }
        }
        .onChange(of: title) { _, value in if value.count > 120 { title = String(value.prefix(120)) } }
        .task { if staff.role == .supervisor && !allowed.value.exists { await allowed.load("/api/mobile/staff-tools?view=notifications", staff) } }
        .onAppear {
            guard !ready else { return }
            ready = true
            audience = audiences.first?.id ?? "STUDENT"
            if let target, !target.programID.isEmpty { programID = target.programID }
            else if programs.count == 1 { programID = programs[0].id }
        }
    }
    private func send() {
        var body: [String: JSON] = ["title": .string(title.trimmingCharacters(in: .whitespacesAndNewlines)),
                                    "body": .string(text.trimmingCharacters(in: .whitespacesAndNewlines)), "popup": .bool(popup),
                                    "target_program": programID.json]
        if let target {
            body["target_role"] = .string("STUDENT"); body["target_user"] = .string(target.studentID)
            body["target_batch"] = .null; body["target_track"] = .null
        } else {
            body["target_role"] = .string(audience); body["target_user"] = .null
            body["target_batch"] = batch.json; body["target_track"] = audience == "STUDENT" ? track.json : .null
        }
        let payload = body
        staff.run("أُرسل الإشعار", then: { dismiss() }) { try await staff.send("/api/notifications", "POST", payload) }
    }
}

// MARK: - Profile

struct StaffProfileScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @State private var current = ""
    @State private var next = ""
    @State private var confirmLogout = false
    var body: some View {
        let overview = staff.overview ?? StaffOverview(raw: .null)
        VStack(spacing: 0) {
            DetailHeader(title: "حسابي", subtitle: overview.role.label)
            StaffScroll {
                StaffCard {
                    HStack(spacing: 14) {
                        StaffAvatar(name: overview.fullName, size: 62)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(overview.fullName).font(Palette.font(21, bold: true)).foregroundStyle(Palette.ink)
                            Text([overview.role.label, overview.email].filter { !$0.isEmpty }.joined(separator: " · ")).font(Palette.font(13)).foregroundStyle(Palette.muted)
                        }
                    }
                    ForEach(overview.programs) { p in StatLine(icon: "point.3.connected.trianglepath.dotted", label: p.name, value: p.roleLabel) }
                }
                SectionTitle(title: overview.mustChangePassword ? "اختر كلمة مرور جديدة" : "تغيير كلمة المرور")
                VStack(alignment: .leading, spacing: 10) {
                    SecureField("كلمة المرور الحالية", text: $current).font(Palette.font(16)).textContentType(.password).fieldStyle()
                    SecureField("كلمة المرور الجديدة", text: $next).font(Palette.font(16)).textContentType(.newPassword).fieldStyle()
                    Text("8 خانات على الأقل").font(Palette.font(12)).foregroundStyle(Palette.muted)
                    StaffButton(title: "حفظ كلمة المرور", icon: "key.fill", busy: staff.busy, enabled: !current.isEmpty && next.count >= 8) {
                        let old = current, new = next
                        staff.run("تغيّرت كلمة المرور", then: { current = ""; next = ""; staff.invalidate("view=overview"); staff.changed() }) {
                            try await staff.send("/api/mobile/workspace", "POST", ["action": .string("password_change"), "current": .string(old), "next": .string(new)])
                        }
                    }
                }.padding(14).background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
                SectionTitle(title: "التطبيق")
                VStack(spacing: 0) {
                    settingRow("bell.badge", "تنبيهات العمل", "التسجيلات والأسئلة والطلبات والرسائل") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                    }
                    Divider().padding(.horizontal, 16)
                    settingRow("globe", "فتح لوحة الموقع", "كل الأدوات، وأنت مسجّل الدخول") { staff.openWebsite(overview.role.dashboard) }
                }.background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
                SectionTitle(title: "الخصوصية والحساب")
                AccountSafetySection().environmentObject(staff.session)
                Button { confirmLogout = true } label: {
                    Label("تسجيل الخروج", systemImage: "rectangle.portrait.and.arrow.right").font(Palette.font(15, bold: true)).foregroundStyle(Palette.danger)
                }.padding(.top, 8).accessibilityIdentifier("staff.logout")
                Text("الإصدار \u{2066}\(API.appVersion)\u{2069}").font(Palette.font(11)).foregroundStyle(Palette.muted)
            }
        }
        .confirmationDialog("تسجيل الخروج؟", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("خروج", role: .destructive) { staff.session.logout() }
        } message: { Text("تتوقف تنبيهات العمل على هذا الهاتف حتى تسجّل الدخول مجددًا.") }
    }
    private func settingRow(_ icon: String, _ title: String, _ subtitle: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(Palette.brand).frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                    Text(subtitle).font(Palette.font(12)).foregroundStyle(Palette.muted)
                }
                Spacer()
                Image(systemName: "chevron.backward").foregroundStyle(Palette.muted)
            }.padding(.horizontal, 16).padding(.vertical, 14).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
