import SwiftUI

/*
 * «الأدوات»: the fifth tab (StaffToolsUi.kt). Every tool the website gives a
 * program manager or a supervisor, each in exactly one place, grouped by what
 * it is for, with a search that understands everyday words and the tools used
 * last on top — plus the account, the appearance and account switching.
 */

struct ToolItem: Identifiable {
    let icon: String, title: String, hint: String, route: String
    var keys = ""
    var badge = 0
    var id: String { route }
}
struct ToolGroup: Identifiable {
    let title: String, subtitle: String, tone: Color, tools: [ToolItem]
    var id: String { title }
}

@MainActor func toolGroups(_ staff: StaffContext) -> [ToolGroup] {
    let role = staff.role
    let manager = role.manages
    let admin = role == .admin
    let o = staff.overview ?? StaffOverview(raw: .null)
    var groups: [ToolGroup] = []
    var daily = [
        ToolItem(icon: "headphones", title: "التسجيلات", hint: "مراجعتها والملاحظات", route: "review:0", keys: "صوت تلاوة تسميع", badge: o.voice),
        ToolItem(icon: "questionmark.bubble", title: "أسئلة الطلاب", hint: "على الدروس، وإجاباتها", route: "review:1", keys: "استفسار سؤال", badge: o.questions),
        ToolItem(icon: "tray", title: "الطلبات", hint: manager ? "إعادة، انسحاب، مهام" : "مهام طلابك المسلّمة", route: "requests", keys: "قبول رفض اعتماد مهمة",
                 badge: (manager ? o.requests : 0) + staff.taskInbox),
        ToolItem(icon: "checklist.checked", title: "الحضور", hint: "من أتمّ كل درس", route: "students:1", keys: "غياب تذكير"),
        ToolItem(icon: "person.3", title: "الطلاب", hint: "ملفاتهم وتقدّمهم", route: "students:0", keys: "طالب متعثر بحث"),
    ]
    if manager {
        daily.append(ToolItem(icon: "person.crop.circle.badge.questionmark", title: "تسجيلات ناقصة", hint: "بلا دفعة أو مسار", route: "incomplete", keys: "تعيين إسناد"))
        daily.append(ToolItem(icon: "person.badge.plus", title: "إضافة طالب", hint: "تسجيل مباشر بكلمة مؤقتة", route: "student_new", keys: "طالب جديد تسجيل"))
        daily.append(ToolItem(icon: "tablecells.badge.ellipsis", title: "استيراد طلاب", hint: "من ملف Excel", route: "import_students", keys: "اكسل excel ملف طلاب جماعي"))
    }
    groups.append(ToolGroup(title: "المتابعة اليومية", subtitle: "ما ينتظرك من طلابك", tone: Palette.brand, tools: daily))
    var content = [
        ToolItem(icon: "play.rectangle", title: "الدروس", hint: manager ? "إنشاء وتعديل وجدولة" : "الدروس وحضورها", route: "content:0", keys: "مقطع فيديو ملف درس جديد"),
        ToolItem(icon: "checkmark.seal", title: "الاختبارات", hint: "اختبارات وإحصاءاتها", route: "content:1", keys: "امتحان درجات اختبار جديد"),
    ]
    if manager {
        content.append(ToolItem(icon: "books.vertical", title: "بنك الأسئلة", hint: "حسب المتن والموضوع", route: "content:2", keys: "سؤال جديد"))
        content.append(ToolItem(icon: "doc.text", title: "أسئلة من Word", hint: "إضافة سريعة للبنك", route: "bank_import", keys: "وورد word docx ملف أسئلة"))
        content.append(ToolItem(icon: "play.rectangle.on.rectangle", title: "دروس يوتيوب من Excel", hint: "إنشاء وجدولة دفعة واحدة", route: "import_youtube", keys: "يوتيوب excel جدولة دروس"))
        content.append(ToolItem(icon: "clock", title: "ساعة فتح الدروس", hint: "ساعة واحدة لكل الدروس", route: "open_time", keys: "موعد فتح وقت"))
    }
    else { content.append(ToolItem(icon: "plus.rectangle.on.rectangle", title: "إضافة سؤال للبنك", hint: "لبرامجك، إضافة فقط", route: "bank_add", keys: "سؤال بنك")) }
    content.append(ToolItem(icon: "calendar", title: "الخطة الأسبوعية", hint: manager ? "خطتك وخطط المشرفين" : "خطة الأسبوع لطلابك", route: "weekly", keys: "جدول أسبوع"))
    groups.append(ToolGroup(title: "المحتوى", subtitle: "الدروس والاختبارات وما يتعلّمه الطلاب", tone: Palette.greenDeep, tools: content))
    var motivation = [
        ToolItem(icon: "trophy", title: "التحديات والمهام", hint: "شروط آلية ومهام تُسلَّم", route: "challenges", keys: "تحدي مهمة نقاط"),
        ToolItem(icon: "bolt", title: "التحديات السريعة", hint: "سؤال سرّي، أول من يجيب", route: "qc", keys: "مسابقة سريع"),
        ToolItem(icon: "chart.bar.xaxis", title: "التقدّم والصدارة", hint: "ترتيب الطلاب وإنجازهم", route: "progress", keys: "ترتيب متصدرين نقاط"),
    ]
    if manager {
        motivation.append(ToolItem(icon: "gift", title: "المكافآت", hint: "ما يُستبدل بالنقاط وطلباته", route: "rewards", keys: "جوائز متجر نقاط"))
        motivation.append(ToolItem(icon: "rosette", title: "الشهادات", hint: "قوالبها وإصدارها", route: "certificates", keys: "شهادة تقدير"))
    }
    if admin { motivation.append(ToolItem(icon: "medal", title: "الأوسمة", hint: "تفعيلها ومن نالها", route: "badges", keys: "وسام شارة")) }
    groups.append(ToolGroup(title: "التحفيز", subtitle: "ما يشدّ الطلاب ويكافئهم", tone: Palette.brand, tools: motivation))
    if manager {
        var admin2 = [
            ToolItem(icon: "point.3.connected.trianglepath.dotted", title: "البرامج والدفعات", hint: "المسارات والمتون", route: "programs", keys: "دفعة مسار متن قسم"),
            ToolItem(icon: "person.2.badge.gearshape", title: "الفريق", hint: "المشرفون ونطاقاتهم", route: "team", keys: "مشرف جديد أداء"),
        ]
        if role == .manager { admin2.append(ToolItem(icon: "function", title: "حاسبة الدرجات", hint: "الدرجات النهائية وأوزانها", route: "grades", keys: "نتيجة معدل")) }
        admin2.append(ToolItem(icon: "chart.pie", title: "التقارير", hint: "أثر البرنامج بالأرقام", route: "reports", keys: "إحصاءات أرقام"))
        admin2.append(ToolItem(icon: "ticket", title: "القسائم", hint: "خصم على التسجيل", route: "coupons", keys: "كوبون خصم"))
        if admin {
            admin2.append(ToolItem(icon: "creditcard", title: "المدفوعات", hint: "سجل المدفوعات", route: "payments", keys: "دفع رسوم"))
            admin2.append(ToolItem(icon: "externaldrive", title: "النسخ الاحتياطي", hint: "تنزيل بيانات الطلاب", route: "backup", keys: "نسخة استرجاع"))
        }
        groups.append(ToolGroup(title: "الإدارة", subtitle: "البرامج والفريق والأرقام", tone: Palette.greenDeep, tools: admin2))
    }
    groups.append(ToolGroup(title: "التواصل", subtitle: manager ? "الطلاب والفريق" : "طلابك وزملاؤك", tone: manager ? Palette.brand : Palette.greenDeep, tools: [
        ToolItem(icon: "bubble.left.and.bubble.right", title: manager ? "القنوات والمجموعات" : "قنواتي ومجموعاتي", hint: manager ? "قنوات الدفعات ومجموعات المشرفين" : "مجموعة صغيرة لطلابك", route: "channels", keys: "قناة مجموعة"),
        ToolItem(icon: "message", title: "الرسائل", hint: "محادثات خاصة", route: "messages", keys: "محادثة دردشة"),
        ToolItem(icon: "megaphone", title: "إرسال إشعار", hint: manager ? "لبرنامج أو دفعة أو مسار" : "لطلابك", route: "compose", keys: "تنبيه إعلان"),
        ToolItem(icon: "bell", title: "إشعاراتي", hint: "ما وصلك من المنصة", route: "notifications", keys: "تنبيهات", badge: staff.unreadAlerts),
        ToolItem(icon: "tray.and.arrow.up", title: "البث والمُرسَل", hint: "ما أرسلته وما وصل الفريق", route: "broadcasts", keys: "سجل الإشعارات المرسلة سحب"),
    ]))
    // «برامجي» with the website's numbers, for every role.
    var mine: [ToolItem] = [ToolItem(icon: "square.stack.3d.up", title: "برامجي", hint: "أرقام كل برنامج", route: "my_programs", keys: "برنامج أرقام تسجيل")]
    if manager { mine.append(ToolItem(icon: "person.2.badge.plus", title: "أضف عضوًا", hint: "لديه حساب في المنصة", route: "add_member", keys: "مشرف مدير فريق")) }
    if admin { mine.append(ToolItem(icon: "doc.richtext", title: "تحميل الأرشيف", hint: "ذاكرة الارتقاء PDF", route: "archive", keys: "أرشيف كتاب pdf")) }
    groups.insert(ToolGroup(title: "برامجي", subtitle: manager ? "أرقامها، وتسجيلها، ودفعاتها" : "برامجك وطلابك فيها", tone: Palette.greenDeep, tools: mine), at: 1)
    return groups
}

extension StaffContext {
    /// Opens a tool wherever it lives: a tab, a segment of a tab, or a screen.
    func openTool(_ route: String) {
        let parts = route.split(separator: ":").map(String.init)
        let segment = parts.count > 1 ? Int(parts[1]) : nil
        switch parts[0] {
        case "review": show(.review, segment: segment)
        case "students": show(.students, segment: segment)
        case "content": show(.content, segment: segment)
        case "requests": show(.review, segment: 2)
        case "channels": open(ChannelRoute.list)
        case "messages": open(StaffRoute.messages)
        case "compose": open(StaffRoute.compose(nil))
        case "notifications": open(StaffRoute.notifications)
        case "team": open(StaffRoute.team)
        case "bank_add": open(StaffRoute.bankEdit(nil))
        case "home": show(.home)
        case "lesson_new": open(StaffRoute.lessonEdit(nil))
        case "quiz_new": open(StaffRoute.quizEdit(nil))
        case "profile": open(StaffRoute.profile)
        case "student": open(StaffRoute.student(parts.count > 1 ? parts[1] : ""))
        default: open(StaffRoute.tool(route))
        }
    }
}

struct StaffToolsHub: View {
    @EnvironmentObject private var staff: StaffContext
    @ObservedObject private var vault = AccountVault.shared
    @AppStorage("ios.staff.tools.recent") private var recentRaw = ""
    @State private var query = ""
    @State private var switching = false
    var body: some View {
        let groups = toolGroups(staff)
        let all = groups.flatMap { group in group.tools.map { ($0, group) } }
        let found = query.isEmpty ? [] : all.filter { matchesSearch(query, $0.0.title, $0.0.hint, $0.0.keys, $0.1.title) }
        let recent = recentRaw.split(separator: ",").compactMap { route in all.first { $0.0.route == route } }
        let o = staff.overview ?? StaffOverview(raw: .null)
        VStack(spacing: 0) {
            StaffHeader(title: "الأدوات", eyebrow: o.role.label, subtitle: "\(all.count) أداة في مكان واحد") { StaffHeaderActions() }
            StaffScroll(eager: true) {
                Button { staff.open(StaffRoute.profile) } label: { accountStrip(o) }.buttonStyle(PressStyle()).entrance(0)
                SearchField(text: $query, prompt: "ابحث: مكافأة، شهادة، مشرف، حضور…").padding(.horizontal, -16)
                    .accessibilityIdentifier("tools.search")
                if !query.isEmpty {
                    if found.isEmpty { StaffEmpty(title: "لا أداة بهذا الاسم", subtitle: "جرّب كلمة أخرى: «نقاط»، «تقرير»، «دفعة»…", icon: "magnifyingglass") }
                    ForEach(Array(found.enumerated()), id: \.offset) { _, pair in
                        let tool = pair.0, group = pair.1
                        Button { open(tool) } label: {
                            MoreRow(icon: tool.icon, title: tool.title, subtitle: "\(tool.hint) · \(group.title)", tint: group.tone, badge: tool.badge)
                        }.buttonStyle(PressStyle())
                    }
                } else {
                    if !recent.isEmpty {
                        SectionTitle(title: "استخدمتها مؤخرًا")
                        HStack(spacing: 8) {
                            ForEach(Array(recent.enumerated()), id: \.offset) { _, pair in
                                let tool = pair.0, group = pair.1
                                Button { open(tool) } label: {
                                    VStack(spacing: 5) {
                                        Image(systemName: tool.icon).font(.system(size: 19, weight: .semibold)).foregroundStyle(group.tone)
                                        Text(tool.title).font(Palette.font(12, bold: true)).foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.75)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 64)
                                    .background(Palette.paper, in: RoundedRectangle(cornerRadius: 18))
                                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Palette.sand.opacity(0.55)))
                                }.buttonStyle(PressStyle())
                            }
                            ForEach(0..<max(0, 4 - recent.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, minHeight: 1) }
                        }
                    }
                    ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                        ToolGroupCard(group: group) { open($0) }.entrance(index + 1)
                    }
                    ThemeSwitcherCard().padding(.top, 6)
                    SectionTitle(title: "حسابي")
                    VStack(spacing: 0) {
                        Button { staff.open(StaffRoute.profile) } label: {
                            MoreRow(icon: "person", title: "ملفي وكلمة المرور", subtitle: "بياناتك وتنبيهات العمل والخصوصية")
                        }.buttonStyle(PressStyle())
                        Button { switching = true } label: {
                            MoreRow(icon: "person.2", title: "حساباتي", subtitle: vault.accounts.count > 1 ? "\(vault.accounts.count) حسابات على هذا الجهاز · بدّل بلمسة"
                                    : "حساب لكل برنامج؟ أضفه وبدّل دون إعادة الدخول")
                        }.buttonStyle(PressStyle()).accessibilityIdentifier("tools.accounts")
                    }
                }
            }
        }
        .sheet(isPresented: $switching) { AccountSwitcherSheet().environmentObject(staff.session).presentationDetents([.medium, .large]) }
    }
    private func open(_ tool: ToolItem) {
        let list = [tool.route] + recentRaw.split(separator: ",").map(String.init).filter { $0 != tool.route }
        recentRaw = list.prefix(4).joined(separator: ",")
        staff.openTool(tool.route)
    }
    private func accountStrip(_ o: StaffOverview) -> some View {
        HStack(spacing: 12) {
            Text(String(o.fullName.trimmingCharacters(in: .whitespaces).prefix(1)).nonempty ?? "؟").font(Palette.font(20, bold: true)).foregroundStyle(.white)
                .frame(width: 46, height: 46).background(Palette.greenFill, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(o.fullName).font(Palette.font(16, bold: true)).foregroundStyle(.white).lineLimit(1)
                let programs = o.programs.count == 1 ? o.programs[0].name : o.programs.count > 1 ? arabicCount(o.programs.count, one: "برنامج واحد", two: "برنامجان", few: "برامج", many: "برنامجًا") : ""
                Text([o.role.label, programs].filter { !$0.isEmpty }.joined(separator: " · ")).font(Palette.font(12)).foregroundStyle(.white.opacity(0.92)).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.left").foregroundStyle(.white.opacity(0.92))
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background { ZStack { Palette.hero; IslamicLattice(cell: 40, opacity: 0.12, fadeTo: 1.4, tint: .white) } }
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }
}

/// One group: a white card, its title, and its tools as a grid of big targets.
struct ToolGroupCard: View {
    let group: ToolGroup
    var open: (ToolItem) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let soft = group.tone == Palette.brand ? Palette.indigoSoft : Palette.greenSoft
        let columns = typeSize >= .accessibility1 ? 2 : 3
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Capsule().fill(group.tone).frame(width: 6, height: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(group.title).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                    Text(group.subtitle).font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer()
                Text("\(group.tools.count)").font(Palette.font(13, bold: true)).foregroundStyle(group.tone)
                    .padding(.horizontal, 9).padding(.vertical, 2).background(soft, in: Capsule())
            }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            VStack(spacing: 6) {
                EvenRows(items: group.tools, columns: columns, spacing: 4) { tool in
                    Button { open(tool) } label: {
                        VStack(spacing: 6) {
                            Image(systemName: tool.icon).font(.system(size: 22, weight: .semibold)).foregroundStyle(group.tone)
                                .frame(width: 54, height: 54).background(soft, in: RoundedRectangle(cornerRadius: 18))
                                .overlay(alignment: .topTrailing) {
                                    if tool.badge > 0 {
                                        Text(tool.badge > 99 ? "99+" : "\(tool.badge)").font(Palette.font(10, bold: true)).foregroundStyle(.white)
                                            .padding(.horizontal, 5).frame(minWidth: 20, minHeight: 20)
                                            .background(Palette.greenFill, in: Capsule()).overlay(Capsule().stroke(Palette.paper, lineWidth: 2))
                                            .offset(x: 6, y: -5)
                                    }
                                }
                            Text(tool.title).font(Palette.font(13, bold: true)).foregroundStyle(Palette.ink).multilineTextAlignment(.center)
                                .lineLimit(2).frame(minHeight: 34, alignment: .top)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 6).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel(tool.badge > 0 ? "\(tool.title)، \(tool.hint)، \(tool.badge) بانتظارك" : "\(tool.title)، \(tool.hint)")
                    .accessibilityIdentifier("tool.\(tool.route)")
                }
            }
        }
        .padding(14)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Palette.sand.opacity(0.55)))
    }
}

// MARK: - The screens behind the tools

struct StaffToolScreen: View {
    let id: String
    private var args: [String] { id.split(separator: ":").dropFirst().map(String.init) }
    var body: some View {
        switch id.split(separator: ":").first.map(String.init) ?? id {
        case "my_programs": MyProgramsScreen()
        case "import_students": StudentImportScreen()
        case "import_youtube": YoutubeImportScreen()
        case "bank_import": BankImportScreen()
        case "open_time": LessonOpenTimeScreen()
        case "program_edit": ProgramEditScreen(programID: args.first ?? "new")
        case "batch_edit": BatchEditScreen(batchID: args.first ?? "")
        case "account": AccountEditScreen(userID: args.first ?? "", kind: args.dropFirst().first ?? "student")
        case "student_new": StudentAddScreen()
        case "add_member": AddMemberScreen()
        case "broadcasts": BroadcastsScreen()
        case "archive": ArchivePdfScreen()
        case "garden": StaffGardenScreen(studentID: args.first ?? "")
        case "qc_edit": QuickChallengeEditor(editingID: args.first)
        case "programs": StaffProgramsScreen()
        case "qc": QuickChallengesScreen()
        case "qc_new": QuickChallengeEditor()
        case "rewards": RewardsAdminScreen()
        case "reward_new": RewardEditor()
        case "coupons": CouponsScreen()
        case "coupon_new": CouponEditor()
        case "badges": BadgesAdminScreen()
        case "certificates": CertificatesScreen()
        case "cert_new": CertificateCreateScreen()
        case "cert_setup": CertificateSetupScreen(id: args.first ?? "")
        case "challenges": ChallengesScreen()
        case "challenge_new", "challenge_edit": ChallengeEditor(editingID: id.split(separator: ":").dropFirst().first.map(String.init))
        case "weekly": WeeklyPlanScreen()
        case "progress": ProgressBoardScreen()
        case "incomplete": IncompleteEnrollmentsScreen()
        case "grades": GradeCalculatorScreen()
        case "reports": ReportsScreen()
        case "payments": PaymentsScreen()
        case "backup": BackupScreen()
        default: VStack { DetailHeader(title: "الأدوات"); StaffEmpty(title: "غير متاح", subtitle: "هذه الأداة غير متاحة لحسابك.", icon: "lock") }
        }
    }
}

/// Header + list + a floating «new» button: the frame of every tool page.
struct ToolPage<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    let path: String
    var addTitle: String? = nil
    var onAdd: () -> Void = {}
    @ViewBuilder var content: (JSON) -> Content
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    var body: some View {
        VStack(spacing: 0) {
            DetailHeader(title: title, subtitle: subtitle) {
                Button { Task { await load.load(path, staff) } } label: {
                    Image(systemName: "arrow.clockwise").foregroundStyle(Palette.muted).frame(width: 44, height: 44)
                }.accessibilityLabel("تحديث")
            }
            StaffScroll(refresh: { await load.load(path, staff) }) {
                LoadView(load: load, retry: { Task { await load.load(path, staff) } }) { value in content(value) }
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let addTitle {
                Button(action: onAdd) {
                    Label(addTitle, systemImage: "plus").font(Palette.font(16, bold: true)).foregroundStyle(.white)
                        .padding(.horizontal, 22).padding(.vertical, 15)
                        .background(Palette.hero, in: Capsule())
                        .shadow(color: Palette.brand.opacity(0.32), radius: 12, y: 6)
                }.buttonStyle(PressStyle()).padding(20).accessibilityIdentifier("tool.add")
            }
        }
        .task(id: staff.revision) { await load.load(path, staff) }
    }
}

/// The page's headline card: what this tool is about, with its key numbers.
struct ToolHero: View {
    let headline: String
    var detail: String? = nil
    let icon: String
    var stats: [(String, String)] = []
    var body: some View {
        HeroCard {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(headline).font(Palette.font(20, bold: true)).foregroundStyle(.white)
                    if let detail, !detail.isEmpty { Text(detail).font(Palette.font(13)).foregroundStyle(.white.opacity(0.92)) }
                }
                Spacer()
                Image(systemName: icon).font(.system(size: 26, weight: .semibold)).foregroundStyle(Palette.green)
                    .frame(width: 54, height: 54).background(.white.opacity(0.14), in: Circle())
            }
            if !stats.isEmpty { HeroStats(stats: stats).padding(.top, 6) }
        }
        .accessibilityElement(children: .combine)
    }
}

struct IconBadge: View {
    let icon: String
    var tone: Color = Palette.brand
    var soft: Color = Palette.indigoSoft
    var size: CGFloat = 46
    var body: some View {
        Image(systemName: icon).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(tone)
            .frame(width: size, height: size).background(soft, in: RoundedRectangle(cornerRadius: size / 3))
            .accessibilityHidden(true)
    }
}

/// Program → batch → track pickers, used by every editor.
struct ScopePickers: View {
    let programs: [StaffProgram]
    @Binding var program: String?
    @Binding var batch: String?
    var track: Binding<String?>? = nil
    var body: some View {
        let current = programs.first { $0.id == program }
        PickerField(label: "البرنامج", choices: programs.map { Choice(id: $0.id, name: $0.name) }, value: program) { program = $0; batch = nil; track?.wrappedValue = nil }
        if let current, !current.batches.isEmpty {
            PickerField(label: "الدفعة", choices: [Choice(id: nil, name: "كل الدفعات")] + current.batchChoices, value: batch) { batch = $0; track?.wrappedValue = nil }
        }
        if let track, let current, !current.tracksFor(batch).isEmpty {
            PickerField(label: "المسار", choices: [Choice(id: nil, name: "كل المسارات")] + current.trackChoices(batch), value: track.wrappedValue) { track.wrappedValue = $0 }
        }
    }
}

/// Options as wrapping chips.
struct ChipFlow: View {
    let options: [(String, String)]
    let selected: String
    var onPick: (String) -> Void
    var body: some View {
        FlowLayout {
            ForEach(options, id: \.0) { option in
                StaffChip(title: option.1, selected: selected == option.0) { onPick(option.0) }
            }
        }
    }
}

/// The same chips where several can be on at once.
struct MultiChipFlow: View {
    let options: [(String, String)]
    let selected: Set<String>
    var onToggle: (String) -> Void
    var body: some View {
        FlowLayout {
            ForEach(options, id: \.0) { option in
                StaffChip(title: option.1, selected: selected.contains(option.0)) { onToggle(option.0) }
            }
        }
    }
}

struct RankMedal: View {
    let rank: Int
    var body: some View {
        let colors: (Color, Color) = rank == 1 ? (Palette.green, .white) : rank == 2 ? (Palette.brand, .white) : rank == 3 ? (Palette.indigoSoft, Palette.brand) : (Palette.canvas, Palette.muted)
        Text("\(rank)").font(Palette.font(rank > 99 ? 11 : 14, bold: true)).foregroundStyle(colors.1)
            .frame(width: 34, height: 34).background(colors.0, in: Circle())
    }
}

/// A name and its value, for the picker choices of a screen.
func programChoices(_ programs: [StaffProgram]) -> [Choice] { programs.map { Choice(id: $0.id, name: $0.name) } }
