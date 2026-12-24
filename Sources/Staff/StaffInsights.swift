import SwiftUI
import UniformTypeIdentifiers

/*
 * The planning and numbers tools of «الأدوات» (StaffInsightsUi.kt and the
 * weekly plan of StaffNativeTools.kt): the weekly plan, progress and the
 * leaderboard, incomplete enrollments, the grade calculator, reports,
 * payments and the student backup.
 */

// MARK: - Weekly plan

struct WeeklyPlanScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @State private var program: String?
    @State private var weekStart = WeeklyPlanScreen.saturday(Date())
    @State private var segment = 0
    @State private var plan: [String: String] = [:]
    @State private var team: [JSON] = []
    @State private var history: [JSON] = []
    /// The website lets a plan cover a chosen period: it ends on _end_date (a week by default).
    @State private var length = 7
    @State private var loadedKey = ""
    @State private var failed: String?
    @State private var tries = 0
    static func saturday(_ date: Date) -> Date {
        let day = ammanCalendar.startOfDay(for: date)
        let weekday = ammanCalendar.component(.weekday, from: day) // 7 = Saturday
        return ammanCalendar.date(byAdding: .day, value: -(weekday % 7), to: day) ?? day
    }
    var body: some View {
        let overview = staff.overview ?? StaffOverview(raw: .null)
        let mine = overview.programs.filter { ["SUPERVISOR", "PROGRAM_MANAGER"].contains($0.myRole) }
        let canWrite = mine.contains { $0.id == program }
        let canSeeTeam = overview.managedPrograms.contains { $0.id == program }
        let key = "\(program ?? ""):\(planDayKey(weekStart))"
        let thisWeek = Self.saturday(Date())
        VStack(spacing: 0) {
            DetailHeader(title: "الخطة الأسبوعية", subtitle: overview.program(program)?.name)
            StaffScroll(eager: true) {
                if overview.programs.count > 1 {
                    ChipRow { ForEach(overview.programs) { p in StaffChip(title: p.name, selected: program == p.id) { program = p.id } } }.padding(.horizontal, -16)
                }
                HStack {
                    Button { weekStart = ammanCalendar.date(byAdding: .day, value: -7, to: weekStart) ?? weekStart } label: {
                        Image(systemName: "chevron.right").foregroundStyle(.white).frame(width: 44, height: 44)
                    }.accessibilityLabel("الأسبوع السابق")
                    VStack(spacing: 2) {
                        let end = ammanCalendar.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
                        Text("من \(shortArabicDate(weekStart)) إلى \(shortArabicDate(end))").font(Palette.font(16, bold: true)).foregroundStyle(.white)
                        Text(weekStart == thisWeek ? "هذا الأسبوع" : weekStart > thisWeek ? "أسبوع قادم" : "أسبوع مضى").font(Palette.font(12, bold: true)).foregroundStyle(Palette.onPurple)
                    }.frame(maxWidth: .infinity)
                    Button { weekStart = ammanCalendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart } label: {
                        Image(systemName: "chevron.left").foregroundStyle(.white).frame(width: 44, height: 44)
                    }.accessibilityLabel("الأسبوع التالي")
                }
                .padding(6).background(Palette.hero, in: RoundedRectangle(cornerRadius: 22))
                if canWrite {
                    let items = [Segment(title: "خطتي"), Segment(title: "خططي السابقة", count: history.count)] + (canSeeTeam ? [Segment(title: "خطط المشرفين", count: team.count)] : [])
                    SegmentBar(items: items, selected: segment) { segment = $0 }.padding(.horizontal, -16)
                }
                if let failed {
                    EmptyState(title: "تعذّر إحضار الخطة", subtitle: failed + "\nلا نعرض نموذجًا فارغًا حتى لا يُحفظ فوق خطتك.", icon: "wifi.exclamationmark")
                    StaffButton(title: "إعادة المحاولة", icon: "arrow.clockwise") { tries += 1 }
                } else if loadedKey != key {
                    BrandLoading(text: "لحظة…")
                } else if canWrite && segment == 1 {
                    if history.isEmpty { StaffEmpty(title: "لا خطط سابقة", subtitle: "كل خطة تحفظها تبقى هنا، وتفتحها بلمسة لتعديلها.", icon: "clock.arrow.circlepath") }
                    ForEach(history) { p in
                        let days = (try? JSON.decode(Data(p["plan_json"].text.utf8))) ?? .null
                        let written = planDays.filter { !days[$0.0].text.isEmpty }.count
                        Button {
                            if let start = planDate(p["week_start"].text) { weekStart = start; segment = 0 }
                        } label: {
                            HStack {
                                Image(systemName: "calendar").foregroundStyle(Palette.brand)
                                VStack(alignment: .leading, spacing: 2) {
                                    let start = planDate(p["week_start"].text) ?? Date()
                                    let end = planDate(days["_end_date"].text) ?? (ammanCalendar.date(byAdding: .day, value: 6, to: start) ?? start)
                                    Text("من \(shortArabicDate(start)) إلى \(shortArabicDate(end))").font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                                    Text("\(written) من 7 أيام مكتوبة").font(Palette.font(12)).foregroundStyle(Palette.muted)
                                }
                                Spacer()
                                Image(systemName: "chevron.left").foregroundStyle(Palette.muted)
                            }.padding(14).background(Palette.paper, in: RoundedRectangle(cornerRadius: 18))
                        }.buttonStyle(PressStyle())
                    }
                } else if canWrite && (segment == 0 || !canSeeTeam) {
                    ForEach(Array(planDays.enumerated()), id: \.offset) { index, day in
                        let date = ammanCalendar.date(byAdding: .day, value: index, to: weekStart) ?? weekStart
                        let today = ammanCalendar.isDateInToday(date)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                Text("\(ammanCalendar.component(.day, from: date))").font(Palette.font(13, bold: true)).foregroundStyle(today ? .white : Palette.brand)
                                    .frame(width: 34, height: 34).background(today ? Palette.green : Palette.indigoSoft, in: Circle())
                                Text(day.1).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                            }
                            TextField("ما المطلوب من الطلاب يوم \(day.1)؟", text: Binding(get: { plan[day.0] ?? "" }, set: { plan[day.0] = String($0.prefix(1500)) }), axis: .vertical)
                                .lineLimit(2...6).font(Palette.font(15)).padding(12)
                                .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.sand))
                        }
                        .padding(14).background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
                    }
                    StaffCard {
                        Stepper(value: $length, in: 1...30) {
                            let end = ammanCalendar.date(byAdding: .day, value: length - 1, to: weekStart) ?? weekStart
                            VStack(alignment: .leading, spacing: 2) {
                                Text("تنتهي الخطة").font(Palette.font(14, bold: true)).foregroundStyle(Palette.ink)
                                Text("\(shortArabicDate(end)) · \(length) \(length >= 3 && length <= 10 ? "أيام" : "يومًا")").font(Palette.font(12)).foregroundStyle(Palette.muted)
                            }
                        }
                    }
                    StaffButton(title: "حفظ خطة الأسبوع", icon: "square.and.arrow.down", busy: staff.busy) { save() }.accessibilityIdentifier("weekly.save")
                } else {
                    let ofWeek: [JSON] = team.filter { $0["week_start"].text == planDayKey(weekStart) }
                    if ofWeek.isEmpty { StaffEmpty(title: "لم يكتب أحد خطة هذا الأسبوع", subtitle: "تظهر هنا خطط المشرفين حين يحفظونها.", icon: "calendar") }
                    ForEach(ofWeek) { p in
                        let days = (try? JSON.decode(Data(p["plan_json"].text.utf8))) ?? .null
                        StaffCard {
                            HStack(spacing: 10) {
                                StaffAvatar(name: p["supervisor_name"].text, size: 38)
                                Text(p["supervisor_name"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                            }
                            ForEach(planDays, id: \.0) { day in
                                if !days[day.0].text.isEmpty {
                                    Text(day.1).font(Palette.font(13, bold: true)).foregroundStyle(Palette.greenDeep).padding(.top, 4)
                                    Text(days[day.0].text).font(Palette.font(15)).foregroundStyle(Palette.ink)
                                }
                            }
                        }
                    }
                }
            }
        }
        .onAppear { if program == nil { program = (mine.first ?? overview.programs.first)?.id } }
        .task(id: "\(key):\(tries)") { await load(canWrite: canWrite, canSeeTeam: canSeeTeam, key: key) }
    }
    private func load(canWrite: Bool, canSeeTeam: Bool, key: String) async {
        guard let program else { return }
        failed = nil
        do {
        var fresh: [String: String] = [:]
        if canWrite {
            let value = try await staff.get(apiQuery("/api/weekly-plans", ["program_id": program, "week_start": planDayKey(weekStart)]))
            let days = (try? JSON.decode(Data(value["plan"]["plan_json"].text.utf8))) ?? .null
            for day in planDays where !days[day.0].text.isEmpty { fresh[day.0] = days[day.0].text }
            if let end = planDate(days["_end_date"].text) {
                length = max(1, min(30, (ammanCalendar.dateComponents([.day], from: weekStart, to: end).day ?? 6) + 1))
            } else { length = 7 }
        }
        let past = canWrite ? try await staff.get(apiQuery("/api/weekly-plans", ["program_id": program]))["plans"].rows : []
        let others = canSeeTeam ? try await staff.get(apiQuery("/api/weekly-plans", ["program_id": program, "manager": "1"]))["plans"].rows : []
        guard !Task.isCancelled else { return }
        plan = fresh; history = past; team = others
        loadedKey = key
        } catch {
            guard !Task.isCancelled, !(error is CancellationError), (error as? URLError)?.code != .cancelled else { return }
            failed = staffMessage(error)
        }
    }
    private func save() {
        guard let program else { return }
        var days: [String: JSON] = [:]
        for day in planDays { if let text = plan[day.0]?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty { days[day.0] = .string(text) } }
        days["_end_date"] = .string(planDayKey(ammanCalendar.date(byAdding: .day, value: length - 1, to: weekStart) ?? weekStart))
        let encoded = (try? JSONEncoder().encode(JSON.object(days))).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        staff.run("حُفظت الخطة ويراها طلابك") {
            try await staff.send("/api/weekly-plans", "POST", ["program_id": .string(program), "week_start": .string(planDayKey(weekStart)), "plan_json": .string(encoded)])
        }
    }
}

// MARK: - Progress and the leaderboard

struct ProgressBoardScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @State private var program: String?
    @State private var batch: String?
    @State private var sort = 0
    @State private var query = ""
    var body: some View {
        let programs = staff.overview?.programs ?? []
        ToolPage(title: "التقدّم والصدارة", subtitle: "كل طالب في نطاقك", path: "/api/mobile/staff-tools?view=progress") { data in
            let rows = sorted(data["students"].rows.filter { row in
                (program == nil || row["program_id"].text == program) && (batch == nil || row["batch_id"].text == batch) && (query.isEmpty || matchesSearch(query, row["full_name"].text, row["academic_number"].text))
            })
            let avgDone = rows.isEmpty ? 0 : rows.reduce(0) { $0 + pct($1) } / rows.count
            let quizzes = rows.filter { $0["quiz_avg"].exists }.map { $0["quiz_avg"].double }
            ToolHero(headline: studentCount(rows.count), detail: "متوسط إنجاز الدروس \(percent(avgDone)) من الدروس الموجهة لكل طالب.", icon: "chart.bar.xaxis",
                     stats: [(percent(avgDone), "إنجاز الدروس"), (quizzes.isEmpty ? "—" : percent(Int((quizzes.reduce(0, +) / Double(quizzes.count)).rounded())), "متوسط الاختبارات"),
                             ("\(rows.filter { $0["total_lessons"].int > 0 && $0["done_lessons"].int == 0 }.count)", "لم يبدؤوا")])
            SearchField(text: $query, prompt: "ابحث بالاسم أو الرقم الأكاديمي").padding(.horizontal, -16)
            if programs.count > 1 {
                ChipRow {
                    StaffChip(title: "كل البرامج", selected: program == nil) { program = nil; batch = nil }
                    ForEach(programs) { p in StaffChip(title: p.name, selected: program == p.id) { program = p.id; batch = nil } }
                }.padding(.horizontal, -16)
            }
            let batches = programs.first { $0.id == program || programs.count == 1 }?.batches ?? []
            if batches.count > 1 {
                ChipRow {
                    StaffChip(title: "كل الدفعات", selected: batch == nil) { batch = nil }
                    ForEach(batches) { b in StaffChip(title: b["name"].text, selected: batch == b.id) { batch = b.id } }
                }.padding(.horizontal, -16)
            }
            SegmentBar(items: [Segment(title: "النقاط"), Segment(title: "الإنجاز"), Segment(title: "الاختبارات"), Segment(title: "الالتزام")], selected: sort) { sort = $0 }.padding(.horizontal, -16)
            if rows.isEmpty { StaffEmpty(title: "لا طلاب هنا", subtitle: "غيّر التصفية أو انتظر اعتماد التسجيلات.", icon: "person.3") }
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                Button { staff.open(StaffRoute.student(row.id)) } label: {
                    HStack(spacing: 12) {
                        RankMedal(rank: index + 1)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row["full_name"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).lineLimit(1)
                            Text([program == nil ? row["program_name"].text : "", row["batch_name"].text, row["track_name"].text].filter { !$0.isEmpty }.joined(separator: " · ").nonempty ?? "—")
                                .font(Palette.font(11)).foregroundStyle(Palette.muted).lineLimit(1)
                            HStack(spacing: 6) {
                                RatioBar(value: row["done_lessons"].int, whole: max(1, row["total_lessons"].int))
                                Text("\(row["done_lessons"].int)/\(row["total_lessons"].int)").font(Palette.font(11)).foregroundStyle(Palette.muted).fixedSize()
                            }
                        }
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("\(row["points"].int)").font(Palette.font(17, bold: true)).foregroundStyle(Palette.brand)
                            Text(sort == 3 ? "التزام \(percent(onTime(row)))" : row["quiz_avg"].exists ? "اختبارات \(percent(Int(row["quiz_avg"].double.rounded())))" : "نقطة").font(Palette.font(10)).foregroundStyle(Palette.muted)
                        }
                    }
                    .padding(14).background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
                }.buttonStyle(PressStyle())
            }
        }
    }
    private func pct(_ row: JSON) -> Int { row["total_lessons"].int > 0 ? row["done_lessons"].int * 100 / row["total_lessons"].int : 0 }
    /// Lessons finished on the day they opened, out of all the student's lessons.
    private func onTime(_ row: JSON) -> Int { row["total_lessons"].int > 0 ? row["on_time"].int * 100 / row["total_lessons"].int : 0 }
    private func sorted(_ rows: [JSON]) -> [JSON] {
        switch sort {
        case 1: return rows.sorted { pct($0) > pct($1) }
        case 3: return rows.sorted { onTime($0) > onTime($1) }
        case 2: return rows.sorted { ($0["quiz_avg"].exists ? $0["quiz_avg"].double : -1) > ($1["quiz_avg"].exists ? $1["quiz_avg"].double : -1) }
        default: return rows.sorted { $0["points"].int > $1["points"].int }
        }
    }
}

// MARK: - Enrollments missing a batch or track

struct IncompleteEnrollmentsScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @State private var picks: [String: (String?, String?)] = [:]
    var body: some View {
        ToolPage(title: "تسجيلات ناقصة", subtitle: "ينقصها دفعة أو مسار", path: "/api/mobile/staff-tools?view=incomplete") { data in
            let rows = data["rows"].rows
            ToolHero(headline: rows.isEmpty ? "كل التسجيلات مكتملة" : arabicCount(rows.count, one: "تسجيل واحد ينقصه تعيين", two: "تسجيلان ينقصهما تعيين", few: "تسجيلات ينقصها تعيين", many: "تسجيلًا ينقصه تعيين"),
                     detail: "الطالب الذي ينقصه دفعة أو مسار لا يرى دروس دفعته. عيّنها هنا.", icon: "person.crop.circle.badge.questionmark")
            if rows.isEmpty { StaffEmpty(title: "لا شيء ناقص", subtitle: "كل طالب في برامجك معيّن في دفعته ومساره.", icon: "checkmark.seal") }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in card(row, batches: data["batches"].rows, tracks: data["tracks"].rows) }
        }
    }
    private func card(_ row: JSON, batches: [JSON], tracks: [JSON]) -> some View {
        let key = row["enrollment_id"].text
        let programID = row["program_id"].text
        let pick = picks[key] ?? (row["batch_id"].text.nonempty, row["track_id"].text.nonempty)
        let programBatches = batches.filter { $0["program_id"].text == programID }
        let programTracks = tracks.filter { $0["program_id"].text == programID && ($0["batch_id"].text.isEmpty || $0["batch_id"].text == (pick.0 ?? "")) }
        return StaffCard {
            HStack {
                PersonHeader(name: row["full_name"].text, subtitle: row["program_name"].text)
                Spacer()
                if row["supervisor_mismatch"].flag { Pill(text: "المشرف لا يطابق", color: Palette.amber) }
                ContactButtons(whatsapp: row["whatsapp"].text, telegram: row["telegram_id"].text, message: "السلام عليكم \(row["full_name"].text)")
            }
            if !programBatches.isEmpty {
                PickerField(label: "الدفعة", choices: [Choice(id: nil, name: "بلا دفعة")] + programBatches.map { Choice(id: $0.id, name: $0["name"].text) }, value: pick.0) { picks[key] = ($0, nil) }
            }
            if !programTracks.isEmpty {
                PickerField(label: "المسار", choices: [Choice(id: nil, name: "بلا مسار")] + programTracks.map { Choice(id: $0.id, name: $0["name"].text) }, value: pick.1) { picks[key] = (pick.0, $0) }
            }
            HStack(spacing: 8) {
                StaffButton(title: "حفظ التعيين", busy: staff.busy, enabled: picks[key] != nil) {
                    let body: [String: JSON] = ["enrollment_id": .string(key), "student_id": row["student_id"], "program_id": .string(programID),
                                                "batch_id": pick.0.map { .string($0) } ?? .null, "track_id": pick.1.map { .string($0) } ?? .null]
                    staff.run("حُفظ التعيين", then: { picks[key] = nil; staff.changed() }) { try await staff.send("/api/enrollments", "PATCH", body) }
                }
            }
        }
    }
}

// MARK: - Impact reports

struct ReportsScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @State private var program: String?
    @State private var batch: String?
    @State private var track: String?
    @State private var monthly = false
    @State private var report: JSON = .null
    @State private var error: String?
    var body: some View {
        let programs = staff.overview?.managedPrograms ?? []
        let scope: (String, String?) = track != nil ? ("track", track) : batch != nil ? ("batch", batch) : ("program", program)
        let key = "\(scope.0):\(scope.1 ?? ""):\(monthly)"
        VStack(spacing: 0) {
            DetailHeader(title: "التقارير", subtitle: "أثر البرنامج بالأرقام")
            StaffScroll(eager: true) {
                FormGroup(title: "النطاق") {
                    ScopePickers(programs: programs, program: $program, batch: $batch, track: $track)
                    SegmentBar(items: [Segment(title: "أسبوعي"), Segment(title: "شهري")], selected: monthly ? 1 : 0) { monthly = $0 == 1 }.padding(.horizontal, -16)
                }
                if let error { NoticeLine(text: error, good: false) }
                else if !report.exists { BrandLoading(text: "نجمع الأرقام…") }
                else {
                    let k = report["kpis"]
                    let period = report["period"]
                    ToolHero(headline: "\(studentCount(k["students"].int)) · \(lessonCount(k["lessonsCompleted"].int)) أُنجز",
                             detail: period.exists ? "من \(platformDate(period["from"].double, "d MMMM")) إلى \(platformDate(period["to"].double, "d MMMM"))" : nil, icon: "chart.pie",
                             stats: [("\(k["newEnrollments"].int)", "تسجيل جديد"), ("\(k["activeDays"].int)", "أيام نشاط"), ("\(k["learningAchievements"].int)", "إنجازات")])
                    EvenRows(items: figures(k), columns: 2) { f in kpi(f.value, f.label) }
                    let grades = report["grades"].rows
                    if !grades.isEmpty {
                        let top = max(1, grades.map { $0["count"].int }.max() ?? 1)
                        StaffCard {
                            Text("توزيع التقديرات").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                            ForEach(Array(grades.enumerated()), id: \.offset) { _, g in
                                HStack(spacing: 8) {
                                    Text(g["label"].text).font(Palette.font(13)).foregroundStyle(Palette.ink).frame(width: 78, alignment: .leading)
                                    RatioBar(value: g["count"].int, whole: top)
                                    Text("\(g["count"].int)").font(Palette.font(12)).foregroundStyle(Palette.muted).frame(width: 30)
                                }
                            }
                        }
                    }
                    let upcoming = report["upcoming"]["lessons"].rows
                    if !upcoming.isEmpty {
                        SectionTitle(title: "القادم في البرنامج")
                        ForEach(upcoming) { lesson in PersonRow(name: lesson["title"].text, subtitle: lesson["openAt"].double > 0 ? platformDate(lesson["openAt"].double) : nil) }
                    }
                    if !report["methodology"].text.isEmpty { Text(report["methodology"].text).font(Palette.font(11)).foregroundStyle(Palette.muted) }
                }
            }
        }
        .onAppear { if program == nil { program = programs.first?.id } }
        .task(id: key) {
            report = .null; error = nil
            guard let id = scope.1 else { return }
            do { report = try await staff.get(apiQuery("/api/reports", ["scope": scope.0, "id": id, "period": monthly ? "monthly" : "weekly"])) }
            catch { self.error = staffMessage(error) }
        }
    }
    private func figures(_ k: JSON) -> [Figure] {
        func rate(_ key: String) -> String { k[key].exists ? percent(Int(k[key].double.rounded())) : "—" }
        return [Figure(label: "اختبارات أُدّيت", value: k["quizzesTaken"].text), Figure(label: "اجتيازات", value: k["passedQuizzes"].text),
                Figure(label: "متوسط الدرجات", value: rate("avgScore")), Figure(label: "نسبة النجاح", value: rate("passRate")),
                Figure(label: "الحضور في الموعد", value: rate("attendanceRate")), Figure(label: "تسجيلات صوتية", value: k["voiceAnswers"].text)]
    }
    private func kpi(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(Palette.font(22, bold: true)).foregroundStyle(Palette.brand)
            Text(label).font(Palette.font(12)).foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Payments (super admin)

struct PaymentsScreen: View {
    var body: some View {
        ToolPage(title: "المدفوعات", subtitle: "سجل آخر المدفوعات", path: "/api/mobile/staff-tools?view=payments") { data in
            let t = data["totals"]
            let list = data["payments"].rows
            ToolHero(headline: "المقبوض: \(Int(t["sum_approved"].double.rounded()))", detail: "مجموع المدفوعات المعتمدة.", icon: "creditcard",
                     stats: [("\(t["total"].int)", "كل الدفعات"), ("\(t["approved"].int)", "معتمدة"), ("\(t["pending"].int)", "معلّقة")])
            if list.isEmpty { StaffEmpty(title: "لا مدفوعات بعد", subtitle: "تظهر هنا مدفوعات الرسوم حين تُسجَّل.", icon: "creditcard") }
            ForEach(list) { p in
                let status = p["status"].text
                HStack(spacing: 12) {
                    IconBadge(icon: "creditcard", tone: status == "APPROVED" ? Palette.greenDeep : Palette.brand, soft: status == "APPROVED" ? Palette.greenSoft : Palette.indigoSoft, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p["user_name"].text.nonempty ?? "—").font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                        Text([p["program_name"].text, p["created_at"].double > 0 ? relativeTime(p["created_at"].double) : ""].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(Palette.font(12)).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(p["amount"].text) \(p["currency"].text)").font(Palette.font(15, bold: true)).foregroundStyle(Palette.brand)
                        Text(status == "APPROVED" ? "معتمدة" : status == "PENDING" ? "معلّقة" : status == "REJECTED" ? "مرفوضة" : status).font(Palette.font(10)).foregroundStyle(Palette.muted)
                    }
                }.padding(14).background(Palette.paper, in: RoundedRectangle(cornerRadius: 18))
            }
        }
    }
}

// MARK: - Student backup (super admin)

struct BackupScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @State private var file: URL?
    @State private var busy = false
    @State private var picking = false
    @State private var pending: JSON?
    @State private var restoring = false
    @State private var report: JSON = .null
    var body: some View {
        VStack(spacing: 0) {
            DetailHeader(title: "النسخ الاحتياطي", subtitle: "بيانات الطلاب")
            StaffScroll(eager: true) {
                ToolHero(headline: "نسخة من بيانات الطلاب", detail: "الحسابات، والتسجيلات، والتقدّم، والاختبارات، والنقاط، والأرقام الأكاديمية — في ملف واحد.", icon: "externaldrive")
                StaffCard {
                    Text("تنزيل نسخة الآن").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                    Text("احفظ الملف في «الملفات» أو أرسله إلى مكان آمن: فيه بيانات شخصية.").font(Palette.font(13)).foregroundStyle(Palette.muted)
                    if let file {
                        ShareLink(item: file) {
                            Label("حفظ النسخة أو مشاركتها", systemImage: "square.and.arrow.up").font(Palette.font(16, bold: true)).foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 50).background(Palette.greenFill, in: RoundedRectangle(cornerRadius: 16))
                        }
                    } else {
                        StaffButton(title: "تجهيز النسخة", icon: "arrow.down.circle", busy: busy) { download() }
                    }
                }
                StaffCard {
                    Text("استرجاع من نسخة").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                    Text("يُضيف ما ليس موجودًا فقط ولا يحذف شيئًا، ولا يعيد استعمال رقم أكاديمي محجوز.").font(Palette.font(13)).foregroundStyle(Palette.muted)
                    OutlineButton(title: restoring ? "جارٍ الاسترجاع…" : "اختيار ملف النسخة", icon: "arrow.counterclockwise") { picking = true }.disabled(restoring)
                    if case .object(let tables) = report["report"] {
                        Text("اكتمل الاسترجاع").font(Palette.font(15, bold: true)).foregroundStyle(Palette.greenDeep)
                        ForEach(tables.keys.sorted(), id: \.self) { table in
                            Text("\(table): أُضيف \(tables[table]?["restored"].int ?? 0)، تُخطّي \(tables[table]?["skipped"].int ?? 0)").font(Palette.font(12)).foregroundStyle(Palette.muted)
                        }
                    }
                }
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.json, .data]) { result in
            guard case .success(let url) = result else { return }
            if let data = readPicked(url), let value = try? JSON.decode(data), case .object = value { pending = value }
            else { staff.notify("الملف ليس نسخة صالحة") }
        }
        .confirmationDialog("استرجاع هذه النسخة؟", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
            Button("استرجاع") { if let backup = pending { restore(backup) } }
        } message: { Text("تُضاف السجلات الناقصة إلى قاعدة البيانات الحية. لا يُحذف شيء.") }
    }
    private func restore(_ backup: JSON) {
        restoring = true
        Task {
            defer { restoring = false }
            do {
                guard case .object(let fields) = backup else { throw APIError.invalidResponse }
                report = try await staff.send("/api/admin/backup", "POST", fields)
                staff.notify("اكتمل الاسترجاع"); staff.changed()
            } catch { staff.notify(staffMessage(error)) }
        }
    }
    private func download() {
        busy = true
        Task {
            defer { busy = false }
            do {
                let data = staff.session.demo ? Data("{\"students\":[]}".utf8) : try await staff.session.api.download("/api/admin/backup")
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("irtiqa-students-backup-\(planDayKey(Date())).json")
                try data.write(to: url, options: .atomic)
                file = url
                staff.notify("جُهّزت النسخة")
            } catch { staff.notify(staffMessage(error)) }
        }
    }
}
