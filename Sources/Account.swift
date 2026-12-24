import SwiftUI
import UserNotifications

struct AccountScreen: View {
    @EnvironmentObject private var session: Session
    @State private var confirmLogout = false
    private var user: JSON { session.user }
    var body: some View {
        Page {
            HStack(spacing: 14) {
                Text(String(user["full_name"].text.prefix(1))).font(Palette.font(24, bold: true)).foregroundStyle(.white)
                    .frame(width: 60, height: 60).background(Palette.brand, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(user["full_name"].text).font(Palette.font(20, bold: true)).foregroundStyle(Palette.ink)
                    Text(session.account["programs"].rows.isEmpty ? "طالب في منصة الارتقاء" : "منتسب إلى \(arabicCount(session.account["programs"].rows.count, one: "برنامج واحد", two: "برنامجين", few: "برامج", many: "برنامجًا"))")
                        .font(Palette.font(14)).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
            }.padding(18).background(Palette.paper, in: RoundedRectangle(cornerRadius: 24))
            Text("بياناتي").font(Palette.font(15, bold: true)).foregroundStyle(Palette.muted).padding(.top, 4)
            // Only what the platform actually holds; empty fields are left out rather than shown as dashes.
            VStack(spacing: 0) {
                let gender = ["F": "أنثى", "M": "ذكر"][user["gender"].text] ?? ""
                let details: [(String, String, String)] = [("number", "الرقم الأكاديمي", user["academic_number"].text),
                               ("envelope", "البريد الإلكتروني", user["email"].text),
                               ("person", "الجنس", gender),
                               ("calendar", "تاريخ الميلاد", user["birth_date"].text),
                               ("globe", "الدولة", user["country"].text),
                               ("phone", "واتساب", user["whatsapp"].text),
                               ("paperplane", "تيليجرام", user["telegram_id"].text)].filter { !$0.2.isEmpty }
                ForEach(Array(details.enumerated()), id: \.offset) { index, item in
                    HStack(spacing: 12) {
                        Image(systemName: item.0).foregroundStyle(Palette.brand).frame(width: 24)
                        Text(item.1).foregroundStyle(Palette.muted)
                        Spacer()
                        Text(item.2).foregroundStyle(index == 0 && item.1 == "الرقم الأكاديمي" ? Palette.brand : Palette.ink).bold(index == 0).lineLimit(1).minimumScaleFactor(0.6).textSelection(.enabled)
                    }.font(Palette.font(15)).padding(.vertical, 13)
                    if index < details.count - 1 { Divider().overlay(Palette.sand) }
                }
            }.padding(.horizontal, 18).padding(.vertical, 4).background(Palette.paper, in: RoundedRectangle(cornerRadius: 24))
            NavigationLink { EditMyDataScreen() } label: {
                Label("تعديل بياناتي وكلمة المرور", systemImage: "pencil").font(Palette.font(15, bold: true)).foregroundStyle(Palette.brand)
                    .frame(maxWidth: .infinity, minHeight: 48).overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.brand.opacity(0.35)))
            }.buttonStyle(PressStyle()).accessibilityIdentifier("account.edit")
            Text("برامجي").font(Palette.font(15, bold: true)).foregroundStyle(Palette.muted).padding(.top, 4)
            if session.account["programs"].rows.isEmpty {
                Text("لا يوجد انتساب حالي مرتبط بهذا الحساب.").font(Palette.font(15)).foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(20).background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
            }
            ForEach(Array(session.account["programs"].rows.enumerated()), id: \.offset) { _, program in ProgramCard(program: program) }
            Text("الخصوصية والحساب").font(Palette.font(15, bold: true)).foregroundStyle(Palette.muted).padding(.top, 4)
            AccountSafetySection()
            if let problem = session.problem { Text(problem).font(Palette.font(14)).foregroundStyle(Palette.danger) }
            Button { confirmLogout = true } label: {
                Label("تسجيل الخروج", systemImage: "rectangle.portrait.and.arrow.right").font(Palette.font(16, bold: true))
                    .frame(maxWidth: .infinity, minHeight: 54).foregroundStyle(Palette.danger)
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Palette.danger.opacity(0.4)))
            }.buttonStyle(.plain).padding(.top, 10).accessibilityIdentifier("account.logout")
            Text("الارتقاء · iOS \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                .font(Palette.font(12)).foregroundStyle(Palette.muted).frame(maxWidth: .infinity)
        }.navigationTitle("ملفي الأكاديمي").navigationBarTitleDisplayMode(.inline)
            .refreshable { do { try await session.refresh() } catch { session.handle(error) } }
            .confirmationDialog("تسجيل الخروج؟", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("تسجيل الخروج", role: .destructive) { session.logout() }
                Button("البقاء في حسابي", role: .cancel) {}
            } message: { Text("ستحتاج إلى بيانات حسابك للدخول مجددًا. تقدمك المعتمد يبقى محفوظًا في المنصة.") }
    }
}

func channelURL(_ value: String) -> URL? {
    let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
    if clean.isEmpty { return nil }
    if clean.hasPrefix("https://") || clean.hasPrefix("http://") { return safeURL(clean) }
    guard !clean.contains(":"), !clean.contains(" ") else { return nil }
    let name = clean.trimmingCharacters(in: CharacterSet(charactersIn: "@/"))
    return safeURL("https://t.me/" + name)
}

struct ProgramCard: View {
    let program: JSON
    @State private var expanded = false
    var body: some View {
        Paper {
            ZStack(alignment: .bottomLeading) {
                Palette.indigoSoft
                if let url = safeURL(program["cover_url"].text) { AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Palette.indigoSoft }; LinearGradient(colors: [.clear, Palette.ink.opacity(0.6)], startPoint: .top, endPoint: .bottom) }
                VStack(alignment: .leading, spacing: 5) {
                    if program["is_active"].flag || program["enrollment_status"].text == "PENDING" { Pill(text: program["enrollment_status"].text == "PENDING" ? "الانتساب قيد المراجعة" : "البرنامج النشط", color: program["cover_url"].text.isEmpty ? Palette.greenDeep : .white) }
                    Text(program["program_name"].text.nonempty ?? program["name"].text).font(Palette.font(19, bold: true)).foregroundStyle(program["cover_url"].text.isEmpty ? Palette.ink : .white)
                }.padding(16)
            }.frame(height: 118).clipShape(RoundedRectangle(cornerRadius: 18))
            Button { withAnimation { expanded.toggle() } } label: {
                HStack { Text([program["batch_name"].text, program["track_name"].text].filter { !$0.isEmpty }.joined(separator: " · ").nonempty ?? "انتساب عام للبرنامج").font(Palette.font(14, bold: true)); Spacer(); Image(systemName: expanded ? "chevron.up" : "chevron.down") }
            }.foregroundStyle(Palette.greenDeep).frame(minHeight: 44)
            let summary = expanded ? (program["program_long_description"].text.nonempty ?? program["program_description"].text) : program["program_description"].text
            if !summary.isEmpty { Text(summary).font(Palette.font(14)).foregroundStyle(Palette.muted).lineLimit(expanded ? 8 : 2) }
            if expanded {
                ForEach([("الدفعة", "batch_name"), ("المسار", "track_name"), ("المشرف", "supervisor_name"), ("البداية", "start_date"), ("النهاية", "end_date")], id: \.1) { label, key in
                    if !program[key].text.isEmpty { HStack { Text(label).foregroundStyle(Palette.muted); Spacer(); Text(program[key].text) }.font(Palette.font(14)) }
                }
                if !program["track_description"].text.isEmpty { Text(program["track_description"].text).font(Palette.font(14)).foregroundStyle(Palette.muted) }
                ForEach([("القناة العامة", "public_channel"), ("القناة الإدارية", "administrative_channel"), ("القناة التفاعلية", "interactive_channel"), ("قناة المسار", "track_channel")], id: \.1) { label, key in
                    if let url = channelURL(program[key].text) { Link(destination: url) { Label(label, systemImage: "paperplane").font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand).frame(maxWidth: .infinity, alignment: .leading).padding(13).background(Palette.indigoSoft, in: RoundedRectangle(cornerRadius: 17)) } }
                }
                ProgramCardActions(program: program)
            }
        }.onAppear { expanded = program["is_active"].flag }
    }
}

/// The notice's kind, from its words (AlertUi.kt): icon, good news, label.
func alertKind(_ n: JSON) -> (icon: String, good: Bool, label: String) {
    let t = n["title"].text + " " + n["body"].text
    func has(_ words: [String]) -> Bool { words.contains { t.contains($0) } }
    if has(["شارة", "وسام", "ترقيت", "ارتقيت", "مستوى", "مبارك", "أحسنت", "شهادة", "اعتُمد", "تحديا", "نقطة"]) { return ("trophy", true, "إنجاز") }
    if has(["اختبار"]) { return ("checkmark.seal", false, "اختبار") }
    if has(["درس"]) { return ("book", false, "درس") }
    if has(["ملاحظة", "رد", "سؤال"]) { return ("bubble.left.and.bubble.right", false, "رد ومتابعة") }
    if has(["طلب", "انسحاب", "إعادة"]) { return ("tray", false, "طلب") }
    return ("bell", false, "إعلان")
}

/// «اليوم»، «أمس»، «هذا الأسبوع» and «سابقًا» on the platform's calendar.
func alertDays(_ rows: [JSON]) -> [(String, [JSON])] {
    let today = ammanCalendar.startOfDay(for: Date())
    func label(_ seconds: Double) -> String {
        let day = ammanCalendar.startOfDay(for: Date(timeIntervalSince1970: seconds))
        let gap = ammanCalendar.dateComponents([.day], from: day, to: today).day ?? 99
        return gap <= 0 ? "اليوم" : gap == 1 ? "أمس" : gap < 7 ? "هذا الأسبوع" : "سابقًا"
    }
    var groups: [(String, [JSON])] = []
    for row in rows {
        let name = label(row["created_at"].double)
        if let index = groups.firstIndex(where: { $0.0 == name }) { groups[index].1.append(row) } else { groups.append((name, [row])) }
    }
    return groups
}

struct NotificationsScreen: View {
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var navigation: AppNavigation
    @StateObject private var resource = Resource()
    @State private var selected: JSON?
    private var rows: [JSON] { resource.value["notifications"].rows }
    private var unread: Int { rows.filter { !$0["is_read"].flag }.count }
    var body: some View {
        Page {
            ScreenHeader(eyebrow: resource.value.exists ? (unread > 0 ? arabicCount(unread, one: "إشعار جديد", two: "إشعاران جديدان", few: "إشعارات جديدة", many: "إشعارًا جديدًا") : "أنت مطّلع على كل جديد") : nil, title: "الإشعارات")
            NotificationsOffBanner()
            ResourceStatus(resource: resource) { Task { await load() } }
            if resource.value.exists && rows.isEmpty { EmptyState(title: "لا إشعارات جديدة", subtitle: "ستصلك هنا تنبيهات الدروس والاختبارات ورسائل الإدارة.", icon: "bell") }
            ForEach(Array(alertDays(rows).enumerated()), id: \.offset) { _, group in
                Text(group.0).font(Palette.font(14, bold: true)).foregroundStyle(Palette.greenDeep).padding(.top, 6).accessibilityAddTraits(.isHeader)
            ForEach(group.1) { notification in
                let kind = alertKind(notification)
                Button { open(notification) } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: kind.icon).font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(notification["is_read"].flag ? Palette.muted : kind.good ? Palette.greenDeep : Palette.brand)
                            .frame(width: 42, height: 42).background(notification["is_read"].flag ? Palette.canvas : kind.good ? Palette.greenSoft : Palette.indigoSoft, in: Circle())
                        VStack(alignment: .leading, spacing: 4) {
                            Text(kind.label).font(Palette.font(11, bold: true)).foregroundStyle(kind.good ? Palette.greenDeep : Palette.brand)
                            HStack { Text(notification["title"].text).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink).multilineTextAlignment(.leading); Spacer(); if !notification["is_read"].flag { Circle().fill(Palette.green).frame(width: 9, height: 9) } }
                            Text(notification["body"].text).font(Palette.font(14)).foregroundStyle(Palette.muted).lineLimit(3).multilineTextAlignment(.leading)
                            Text(arabicDate(notification["created_at"])).font(Palette.font(12)).foregroundStyle(Palette.muted)
                        }
                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
                }.buttonStyle(.plain).accessibilityIdentifier("notification.\(notification.id)")
            }
            }
        }.clockStrip().toolbar(.hidden, for: .navigationBar).task { await load() }.refreshable { await load() }
            .onChange(of: navigation.openNotificationID) { _, id in openRequested(id) }
            .sheet(item: $selected) { notification in
                NavigationStack {
                    Page {
                        if !notification["program_name"].text.isEmpty { Text(notification["program_name"].text).font(Palette.font(14, bold: true)).foregroundStyle(Palette.greenDeep) }
                        Text(notification["title"].text).font(Palette.font(22, bold: true)).foregroundStyle(Palette.ink)
                        Text(arabicDate(notification["created_at"])).font(Palette.font(13)).foregroundStyle(Palette.muted)
                        Text(.init(notification["body"].text)).font(Palette.font(16)).textSelection(.enabled)
                        ForEach(links(notification["body"].text), id: \.absoluteString) { url in
                            Link(destination: url) { Label("فتح الرابط", systemImage: "link").font(Palette.font(15, bold: true)).frame(maxWidth: .infinity, minHeight: 48).foregroundStyle(.white).background(Palette.brand, in: RoundedRectangle(cornerRadius: 16)) }
                        }
                    }.toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { selected = nil } } }
                }.environment(\.layoutDirection, .rightToLeft).presentationDetents([.medium, .large])
            }
    }
    private func open(_ notification: JSON) { selected = notification; Task { await markRead(notification) } }
    /// A tapped push or local notification opens its message here.
    private func openRequested(_ id: String?) {
        guard let id else { return }
        navigation.openNotificationID = nil
        Task {
            if rows.first(where: { $0.id == id }) == nil { await load() }
            if let row = rows.first(where: { $0.id == id }) { open(row) }
        }
    }
    private func load() async {
        await resource.load(session, path: "/api/mobile/notifications")
        if resource.value.exists { session.unreadCount = unread; PushCenter.shared.setBadge(unread) }
        if let id = navigation.openNotificationID { openRequested(id) }
    }
    private func markRead(_ row: JSON) async {
        guard !row["is_read"].flag else { return }
        if await resource.perform(session, path: "/api/mobile/notifications", body: ["notification_id": .string(row.id)], success: "") != nil { await load() }
    }
    private func links(_ text: String) -> [URL] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { $0.url }.filter { safeURL($0.absoluteString) != nil }
    }
}

/// Says plainly when the phone blocks this app's notifications, with the way to fix it.
struct NotificationsOffBanner: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @State private var blocked = false
    var body: some View {
        VStack(spacing: 0) {   // an empty Group would never run the check below
            if blocked {
                HStack(spacing: 10) {
                    Image(systemName: "bell.slash").foregroundStyle(Palette.danger)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("الإشعارات متوقفة على هذا الجهاز").font(Palette.font(14, bold: true)).foregroundStyle(Palette.danger)
                        Text("لن تصلك تنبيهات الدروس والاختبارات حتى تفعّلها.").font(Palette.font(12)).foregroundStyle(Palette.muted)
                    }
                    Spacer(minLength: 4)
                    Button("تفعيل") { if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) } }
                        .font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand).frame(minHeight: 44)
                }.padding(14).background(Palette.dangerSoft, in: RoundedRectangle(cornerRadius: 18)).accessibilityIdentifier("notifications.off")
            }
        }.task(id: phase) { blocked = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied }
    }
}
