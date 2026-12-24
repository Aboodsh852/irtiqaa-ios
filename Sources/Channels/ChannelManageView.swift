import SwiftUI

/// What admins and moderators may be given, in the order the editor shows them.
struct AdminFlag: Identifiable { let key: String, label: String, hint: String; var id: String { key } }
let channelAdminFlags: [AdminFlag] = [
    AdminFlag(key: "can_delete", label: "حذف الرسائل", hint: "يحذف أي رسالة في القناة"),
    AdminFlag(key: "can_pin", label: "تثبيت الرسائل", hint: "يثبّت الرسائل المهمة أعلى القناة"),
    AdminFlag(key: "can_restrict", label: "تقييد الأعضاء", hint: "يوقف مشاركة عضو مدة محددة"),
    AdminFlag(key: "can_ban", label: "حظر الأعضاء", hint: "يخرج العضو من القناة"),
    AdminFlag(key: "can_edit_info", label: "تعديل القناة", hint: "الاسم والوصف وإعدادات المشاركة"),
    AdminFlag(key: "can_manage_admins", label: "إدارة المراقبين", hint: "يعيّن المراقبين ويعدّلهم"),
    AdminFlag(key: "can_see_readers", label: "رؤية من قرأ", hint: "يعرف من قرأ كل رسالة"),
]
let channelRoleDefaults: [String: [String: Bool]] = [
    "ADMIN": ["can_delete": true, "can_pin": true, "can_restrict": true, "can_ban": true, "can_edit_info": true, "can_manage_admins": false, "can_see_readers": true],
    "MODERATOR": ["can_delete": true, "can_pin": true, "can_restrict": true, "can_ban": false, "can_edit_info": false, "can_manage_admins": false, "can_see_readers": false],
]
func channelRoleLabel(_ role: String, _ title: String?) -> String {
    if let title, !title.isEmpty { return title }
    switch role { case "OWNER": return "مدير البرنامج"; case "ADMIN": return "مشرف"; case "MODERATOR": return "مراقب"; default: return "عضو" }
}

private struct InfoGroup<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Palette.font(15, bold: true)).foregroundStyle(Palette.greenDeep).padding(.horizontal, 18).padding(.top, 14)
            content
        }.padding(.bottom, 8).frame(maxWidth: .infinity, alignment: .leading).background(Palette.paper, in: RoundedRectangle(cornerRadius: 24))
    }
}

private struct InfoRow: View {
    let icon: String
    let tone: Color
    let title: String
    var subtitle: String? = nil
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 17)).foregroundStyle(tone).frame(width: 42, height: 42).background(tone.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Palette.font(16)).foregroundStyle(tone == Palette.danger ? Palette.danger : Palette.ink).lineLimit(2)
                if let subtitle { Text(subtitle).font(Palette.font(13)).foregroundStyle(Palette.muted).lineLimit(2) }
            }
            Spacer(minLength: 0)
        }.padding(.horizontal, 16).padding(.vertical, 8).contentShape(Rectangle())
    }
}

private struct QuickTile: View {
    let title: String
    let icon: String
    let tone: Color
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 18)).foregroundStyle(tone).frame(width: 44, height: 44).background(tone.opacity(0.12), in: Circle())
            Text(title).font(Palette.font(14, bold: true)).foregroundStyle(Palette.ink)
        }.frame(maxWidth: .infinity).padding(.vertical, 14).background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
    }
}

// MARK: - Info

struct ChannelInfoScreen: View {
    @EnvironmentObject private var session: Session
    @ObservedObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    @State private var muting = false
    @State private var editing = false
    @State private var confirmArchive = false
    var body: some View {
        ScrollView {
            if let meta = store.meta {
                VStack(spacing: 14) {
                    hero(meta)
                    HStack(spacing: 10) {
                        Button { muting = true } label: { QuickTile(title: meta.muted ? "تفعيل الصوت" : "كتم", icon: meta.muted ? "bell" : "bell.slash", tone: Palette.brand) }
                        NavigationLink(value: ChannelRoute.search(meta.id)) { QuickTile(title: "بحث", icon: "magnifyingglass", tone: Palette.greenDeep) }
                        if meta.can.seeMembers {
                            NavigationLink(value: ChannelRoute.members(meta.id)) { QuickTile(title: "الأعضاء", icon: "person.3", tone: Palette.brand) }
                        }
                        if meta.isGroup && meta.can.editInfo {
                            NavigationLink(value: ChannelRoute.groupMembers(meta.id)) { QuickTile(title: "من في المجموعة", icon: "person.crop.circle.badge.plus", tone: Palette.greenDeep) }
                        }
                    }.buttonStyle(.plain)
                    if let description = meta.description {
                        InfoGroup(title: "عن القناة") {
                            Text(description).font(Palette.font(16)).foregroundStyle(Palette.ink).padding(.horizontal, 18).padding(.bottom, 8)
                        }
                    }
                    if !meta.pins.isEmpty {
                        InfoGroup(title: "الرسائل المثبتة") {
                            ForEach(meta.pins) { pin in
                                Button { store.jumpRequest = pin.seq; dismiss() } label: { InfoRow(icon: "pin", tone: meta.tone, title: pin.preview.nonempty ?? "رسالة", subtitle: pin.senderName) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                    team(meta)
                    if meta.can.editInfo { memberRules(meta) }
                    if meta.isStaff || meta.can.seeReaders {
                        InfoGroup(title: "الإدارة") {
                            if meta.can.delete {
                                NavigationLink(value: ChannelRoute.reports(meta.id)) {
                                    InfoRow(icon: "flag", tone: meta.openReports > 0 ? Palette.danger : Palette.brand, title: "البلاغات",
                                            subtitle: meta.openReports > 0 ? "\(meta.openReports) بانتظار مراجعتك" : "لا بلاغات مفتوحة")
                                }.buttonStyle(.plain).accessibilityIdentifier("channel.reports")
                            }
                            NavigationLink(value: ChannelRoute.audit(meta.id)) { InfoRow(icon: "clock.arrow.circlepath", tone: Palette.brand, title: "سجل الإدارة", subtitle: "كل حذف وتقييد وتعيين، بمن ومتى") }
                                .buttonStyle(.plain)
                            if meta.isOwner {
                                Button { confirmArchive = true } label: {
                                    InfoRow(icon: "archivebox", tone: meta.archived ? Palette.greenDeep : Palette.danger,
                                            title: meta.archived ? "إعادة فتح القناة" : "أرشفة القناة", subtitle: meta.archived ? "تعود القناة للنقاش" : "تبقى للقراءة فقط")
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }.frame(maxWidth: 720).padding(16).frame(maxWidth: .infinity)
            } else { ErteqaaLoader(size: 44).padding(60) }
        }
        .background(Palette.canvas)
        .navigationTitle("معلومات القناة").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if store.meta?.can.editInfo == true {
                ToolbarItem(placement: .topBarTrailing) { Button { editing = true } label: { Image(systemName: "pencil") }.accessibilityLabel("تعديل القناة") }
            }
        }
        .sheet(isPresented: $muting) { MuteSheet(store: store).presentationDetents([.medium]) }
        .sheet(isPresented: $editing) { if let meta = store.meta { EditChannelSheet(store: store, meta: meta) } }
        .confirmationDialog(store.meta?.archived == true ? "إعادة فتح القناة؟" : "أرشفة القناة؟", isPresented: $confirmArchive, titleVisibility: .visible) {
            Button(store.meta?.archived == true ? "إعادة الفتح" : "أرشفة", role: store.meta?.archived == true ? nil : .destructive) {
                store.act("update", ["archived": .bool(store.meta?.archived != true)]) { store.refreshMeta() }
            }
        }
        .onAppear { store.start() }
    }

    private func hero(_ meta: ChannelMeta) -> some View {
        VStack(spacing: 10) {
            ChannelAvatar(name: meta.name, tone: meta.tone, size: 96, archived: meta.archived)
                .overlay(RoundedRectangle(cornerRadius: 29).stroke(.white.opacity(0.35), lineWidth: 4))
            Text(meta.name).font(Palette.font(23, bold: true)).foregroundStyle(.white).multilineTextAlignment(.center)
            Text([meta.programName, meta.scopeLabel, memberCount(meta.memberCount)].joined(separator: " · "))
                .font(Palette.font(14)).foregroundStyle(.white.opacity(0.92)).multilineTextAlignment(.center)
            Text("دورك: " + channelRoleLabel(meta.role, meta.title)).font(Palette.font(13, bold: true)).foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 6).background(.white.opacity(0.18), in: Capsule())
        }
        .frame(maxWidth: .infinity).padding(.vertical, 26).padding(.horizontal, 16)
        .background {
            ZStack {
                LinearGradient(colors: [meta.tone.opacity(0.85), meta.tone, Color(hex: 0x2E2660)], startPoint: .topTrailing, endPoint: .bottomLeading)
                IslamicLattice(cell: 50, opacity: 0.16, fadeTo: 1.4, tint: .white)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 30))
    }

    private func team(_ meta: ChannelMeta) -> some View {
        InfoGroup(title: "فريق القناة") {
            if meta.admins.isEmpty { Text("لا مشرفين بعد.").font(Palette.font(14)).foregroundStyle(Palette.muted).padding(.horizontal, 18) }
            ForEach(meta.admins) { leader in
                let row = HStack(spacing: 12) {
                    Text(String(leader.name.prefix(1))).font(Palette.font(15, bold: true)).foregroundStyle(Palette.greenDeep)
                        .frame(width: 42, height: 42).background(Palette.greenSoft, in: Circle())
                    Text(leader.name).font(Palette.font(16)).foregroundStyle(Palette.ink).lineLimit(1)
                    Spacer()
                    Pill(text: channelRoleLabel(leader.role, leader.title), color: leader.role == "ADMIN" ? Palette.greenDeep : Color(hex: 0x6656D3))
                }.padding(.horizontal, 16).padding(.vertical, 6)
                if meta.isOwner || (meta.can.manageAdmins && leader.role == "MODERATOR") {
                    NavigationLink(value: ChannelRoute.admin(meta.id, leader.id)) { row }.buttonStyle(.plain)
                } else { row }
            }
            if meta.isOwner || meta.can.manageAdmins {
                NavigationLink(value: ChannelRoute.members(meta.id)) {
                    InfoRow(icon: "person.badge.plus", tone: Palette.brand, title: "إضافة مشرف أو مراقب", subtitle: "اختر من الأعضاء أو طاقم البرنامج")
                }.buttonStyle(.plain)
            }
        }
    }

    private func memberRules(_ meta: ChannelMeta) -> some View {
        InfoGroup(title: "ما يستطيعه الأعضاء") {
            Group {
                toggle("الكتابة في القناة", "members_can_send", meta.settings.membersCanSend)
                toggle("إرسال الصور والملفات", "members_can_media", meta.settings.membersCanMedia)
                toggle("الرسائل الصوتية", "members_can_voice", meta.settings.membersCanVoice)
                toggle("التفاعل بالرموز", "members_can_react", meta.settings.membersCanReact)
                toggle("الرد على الرسائل", "members_can_reply", meta.settings.membersCanReply)
                toggle("إنشاء التصويتات", "members_can_poll", meta.settings.membersCanPoll)
                toggle("رؤية قائمة الأعضاء", "show_members", meta.settings.showMembers)
            }
            HStack {
                Text("الوضع البطيء").font(Palette.font(16))
                Spacer()
                Picker("الوضع البطيء", selection: Binding(get: { meta.settings.slowMode }, set: { value in
                    store.act("update", ["slow_mode_seconds": .number(Double(value))]) { store.refreshMeta() }
                })) {
                    Text("بلا").tag(0); Text("10 ث").tag(10); Text("30 ث").tag(30); Text("دقيقة").tag(60)
                    Text("5 د").tag(300); Text("15 د").tag(900); Text("ساعة").tag(3600)
                }.pickerStyle(.menu).tint(Palette.brand)
            }.padding(.horizontal, 18).padding(.vertical, 4)
        }
    }

    private func toggle(_ title: String, _ key: String, _ value: Bool) -> some View {
        Toggle(title, isOn: Binding(get: { value }, set: { on in store.act("update", [key: .bool(on)]) { store.refreshMeta() } }))
            .font(Palette.font(16)).tint(Palette.brand).padding(.horizontal, 18).padding(.vertical, 2)
    }
}

private struct MuteSheet: View {
    @ObservedObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                if store.meta?.muted == true { option("تفعيل الإشعارات", 0) }
                option("ساعة", Date().timeIntervalSince1970 + 3600)
                option("8 ساعات", Date().timeIntervalSince1970 + 8 * 3600)
                option("يوم", Date().timeIntervalSince1970 + 86400)
                option("أسبوع", Date().timeIntervalSince1970 + 7 * 86400)
                option("دائمًا", -1)
            }.font(Palette.font(16)).navigationTitle("كتم إشعارات القناة").navigationBarTitleDisplayMode(.inline)
        }
    }
    private func option(_ title: String, _ until: Double) -> some View {
        Button(title) {
            store.act("mute", ["until": .number(until)]) {
                store.refreshMeta()
                store.notice = until == 0 ? "عادت إشعارات القناة." : "كُتمت إشعارات القناة."
            }
            dismiss()
        }.foregroundStyle(until == 0 ? Palette.greenDeep : Palette.ink)
    }
}

private struct EditChannelSheet: View {
    @ObservedObject var store: ChatStore
    let meta: ChannelMeta
    @State private var name = ""
    @State private var details = ""
    @State private var color: UInt32 = 0x4A3E97
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("الاسم") { TextField("اسم القناة", text: $name) }
                Section("الوصف") { TextField("عمّ تتحدث القناة؟", text: $details, axis: .vertical).lineLimit(2...6) }
                Section("اللون") { ColorChoices(selected: $color) }
            }
            .scrollContentBackground(.hidden).background(Palette.canvas)
            .font(Palette.font(16))
            .navigationTitle("تعديل القناة").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        store.act("update", ["name": .string(name), "description": .string(details), "color": .string(ChannelPalette.hex(color))]) {
                            store.refreshMeta(); store.notice = "حُفظت التعديلات."
                        }
                        dismiss()
                    }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }.onAppear { name = meta.name; details = meta.description ?? ""; color = ChannelPalette.value(meta.colorHex) }
    }
}

struct ColorChoices: View {
    @Binding var selected: UInt32
    var body: some View {
        HStack(spacing: 12) {
            ForEach(ChannelPalette.values, id: \.self) { value in
                Button { selected = value } label: {
                    Circle().fill(ChannelPalette.gradient(Color(hex: value))).frame(width: 38, height: 38)
                        .overlay { if selected == value { Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white) } }
                        .overlay(Circle().stroke(selected == value ? Palette.ink.opacity(0.4) : .clear, lineWidth: 2).padding(-3))
                }.buttonStyle(.plain)
            }
        }.padding(.vertical, 4)
    }
}

// MARK: - Members

struct ChannelMembersScreen: View {
    @EnvironmentObject private var session: Session
    @ObservedObject var store: ChatStore
    @State private var query = ""
    @State private var filter = ""
    @State private var leaders: [ChannelLeader] = []
    @State private var members: [ChannelMember] = []
    @State private var nextOffset: Int?
    @State private var total = 0
    @State private var loading = false
    @State private var failed = false
    @State private var chosen: ChannelMember?
    var body: some View {
        let meta = store.meta
        List {
            Section {
                Picker("التصفية", selection: $filter) {
                    Text("الكل").tag("")
                    Text("المقيّدون").tag("restricted")
                    if meta?.can.ban == true { Text("المحظورون").tag("banned") }
                }.pickerStyle(.segmented)
            }
            if !leaders.isEmpty {
                Section("الفريق") {
                    ForEach(leaders) { leader in
                        HStack {
                            Text(leader.name).font(Palette.font(16))
                            Spacer()
                            Pill(text: channelRoleLabel(leader.role, leader.title), color: leader.role == "OWNER" ? Palette.brand : leader.role == "ADMIN" ? Palette.greenDeep : Color(hex: 0x6656D3))
                        }
                    }
                }
            }
            Section(total > 0 ? "الأعضاء · \(total)" : "الأعضاء") {
                ForEach(members) { member in
                    Button { chosen = member } label: { memberRow(member) }.buttonStyle(.plain)
                }
                if let nextOffset {
                    ErteqaaLoader(size: 30).frame(maxWidth: .infinity).onAppear { Task { await load(offset: nextOffset) } }
                }
                if members.isEmpty && !loading { Text(failed ? "تعذّر التحميل." : "لا أحد هنا.").foregroundStyle(Palette.muted) }
            }
        }
        .font(Palette.font(16))
        .searchable(text: $query, prompt: "ابحث بالاسم أو الرقم الأكاديمي")
        .navigationTitle("الأعضاء").navigationBarTitleDisplayMode(.inline)
        .task(id: query + "|" + filter) {
            try? await Task.sleep(nanoseconds: 300_000_000)
            await load(offset: 0)
        }
        .sheet(item: $chosen) { member in
            MemberActionsSheet(store: store, member: member) { Task { await load(offset: 0) } }
                .environmentObject(session).presentationDetents([.medium])
        }
    }
    private func memberRow(_ member: ChannelMember) -> some View {
        HStack(spacing: 12) {
            Text(String(member.name.prefix(1))).font(Palette.font(15, bold: true)).foregroundStyle(ChannelPalette.sender(member.id))
                .frame(width: 40, height: 40).background(ChannelPalette.sender(member.id).opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(member.name).font(Palette.font(16)).foregroundStyle(Palette.ink)
                Text([member.academicNumber, member.lastSeenAt.map { "آخر ظهور " + chatListTime($0) }].compactMap { $0 }.joined(separator: " · "))
                    .font(Palette.font(12)).foregroundStyle(Palette.muted)
            }
            Spacer()
            if member.banned { Pill(text: "محظور", color: Palette.danger) }
            else if member.restrictedUntil > Date().timeIntervalSince1970 { Pill(text: "مقيّد", color: Color(hex: 0xB7791F)) }
        }.contentShape(Rectangle())
    }
    private func load(offset: Int) async {
        guard !loading || offset == 0 else { return }
        loading = true
        defer { loading = false }
        do {
            let value = try await ChannelAPI(session: session).get(["view": "members", "id": store.channelID, "q": query,
                                                                   "offset": String(offset), "filter": filter])
            let page = value["members"].rows.map(ChannelMember.init)
            if offset == 0 { members = page; leaders = value["leaders"].rows.map(ChannelLeader.init) }
            else { members += page.filter { m in !members.contains { $0.id == m.id } } }
            nextOffset = value["next_offset"].exists ? value["next_offset"].int : nil
            total = value["total"].int
            failed = false
        } catch { failed = true; nextOffset = nil }
    }
}

private struct MemberActionsSheet: View {
    @ObservedObject var store: ChatStore
    let member: ChannelMember
    let changed: () -> Void
    @State private var restricting = false
    @State private var confirmBan = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let meta = store.meta
        let restricted = member.restrictedUntil > Date().timeIntervalSince1970
        NavigationStack {
            List {
                if meta?.can.restrict == true && !member.banned {
                    Button { if restricted { lift() } else { restricting = true } } label: {
                        Label(restricted ? "رفع التقييد" : "تقييد", systemImage: "hand.raised").foregroundStyle(Color(hex: 0xB7791F))
                    }
                }
                if meta?.can.ban == true {
                    Button(role: member.banned ? nil : .destructive) { if member.banned { ban(false) } else { confirmBan = true } } label: {
                        Label(member.banned ? "رفع الحظر" : "حظر من القناة", systemImage: "person.crop.circle.badge.xmark")
                    }
                }
                if (meta?.isOwner == true || meta?.can.manageAdmins == true) && !member.banned {
                    NavigationLink { AdminEditorScreen(store: store, userID: member.id, name: member.name) } label: {
                        Label("تعيينه مشرفًا أو مراقبًا", systemImage: "checkmark.shield").foregroundStyle(Palette.brand)
                    }
                }
            }
            .font(Palette.font(16))
            .navigationTitle(member.name).navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $restricting, onDismiss: { changed(); dismiss() }) {
                RestrictSheet(store: store, userID: member.id, name: member.name).presentationDetents([.medium, .large])
            }
            .confirmationDialog("حظر \(member.name)؟", isPresented: $confirmBan, titleVisibility: .visible) {
                Button("حظر", role: .destructive) { ban(true) }
            }
        }
    }
    private func lift() {
        store.act("restrict", ["user_id": .string(member.id), "until": .number(0)]) { store.notice = "رُفع التقييد عن " + member.name; changed() }
        dismiss()
    }
    private func ban(_ on: Bool) {
        store.act("ban", ["user_id": .string(member.id), "on": .bool(on)]) { store.notice = on ? "حُظر " + member.name : "رُفع الحظر عن " + member.name; changed() }
        dismiss()
    }
}

// MARK: - Admin editor

/// One leader's role, title and powers. Non-owners manage moderators only and
/// never grant more than they hold themselves (the server checks the same).
struct AdminEditorScreen: View {
    @ObservedObject var store: ChatStore
    let userID: String
    var name: String? = nil
    @State private var role = "MODERATOR"
    @State private var title = ""
    @State private var flags: [String: Bool] = channelRoleDefaults["MODERATOR"] ?? [:]
    @State private var prepared = false
    @State private var confirmRemove = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let meta = store.meta
        let current = meta?.admins.first { $0.id == userID }
        let owner = meta?.isOwner == true
        Form {
            Section {
                Picker("الدور", selection: $role) {
                    if owner || current?.role == "ADMIN" { Text("مشرف").tag("ADMIN") }
                    Text("مراقب").tag("MODERATOR")
                }.pickerStyle(.segmented).disabled(!owner)
                TextField("لقب يظهر بجانب اسمه (اختياري)", text: $title)
            } header: { Text(current?.name ?? name ?? "") } footer: {
                Text(role == "ADMIN" ? "المشرف يدير الحوار كاملًا عدا تعيين المشرفين." : "المراقب يحفظ نظام الحوار: حذف وتثبيت وتقييد.")
            }
            Section("الصلاحيات") {
                ForEach(channelAdminFlags) { flag in
                    let grantable = owner || canGrant(flag.key, meta)
                    Toggle(isOn: Binding(get: { flags[flag.key] ?? false }, set: { flags[flag.key] = $0 })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(flag.label).font(Palette.font(16))
                            Text(flag.hint).font(Palette.font(12)).foregroundStyle(Palette.muted)
                        }
                    }.tint(Palette.brand).disabled(!grantable)
                }
            }
            if current != nil {
                Section { Button("إزالة من فريق القناة", role: .destructive) { confirmRemove = true } }
            }
        }
        .scrollContentBackground(.hidden).background(Palette.canvas)
        .font(Palette.font(16))
        .navigationTitle(current == nil ? "تعيين في الفريق" : "صلاحيات العضو").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("حفظ", action: save).font(Palette.font(16, bold: true)) }
        }
        .onChange(of: role) { old, new in
            if prepared && old != new { flags = channelRoleDefaults[new] ?? [:] }
        }
        .onAppear {
            guard !prepared else { return }
            if let current {
                role = current.role == "ADMIN" ? "ADMIN" : "MODERATOR"
                title = current.title ?? ""
                flags = current.perms.isEmpty ? (channelRoleDefaults[role] ?? [:]) : current.perms
            } else {
                role = "MODERATOR"; flags = channelRoleDefaults["MODERATOR"] ?? [:]
            }
            DispatchQueue.main.async { prepared = true }
        }
        .confirmationDialog("إزالته من فريق القناة؟", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("إزالة", role: .destructive) {
                store.act("set_admin", ["user_id": .string(userID), "role": .null]) { store.refreshMeta(); store.notice = "أُزيل من الفريق." }
                dismiss()
            }
        }
    }
    private func canGrant(_ key: String, _ meta: ChannelMeta?) -> Bool {
        guard let can = meta?.can else { return false }
        switch key {
        case "can_delete": return can.delete
        case "can_pin": return can.pin
        case "can_restrict": return can.restrict
        case "can_ban": return can.ban
        case "can_edit_info": return can.editInfo
        case "can_see_readers": return can.seeReaders
        default: return false
        }
    }
    private func save() {
        var perms: [String: JSON] = [:]
        for flag in channelAdminFlags { perms[flag.key] = .bool(flags[flag.key] ?? false) }
        store.act("set_admin", ["user_id": .string(userID), "role": .string(role), "title": .string(title.trimmingCharacters(in: .whitespaces)),
                                "perms": .object(perms)]) {
            store.refreshMeta(); store.notice = "حُفظت الصلاحيات."
        }
        dismiss()
    }
}

// MARK: - Audit and search

/// Reported messages: the moderator removes the message or keeps it; both close the report.
struct ChannelReportsScreen: View {
    @EnvironmentObject private var session: Session
    @ObservedObject var store: ChatStore
    @State private var reports: [ChannelReport] = []
    @State private var loaded = false
    @State private var failed = false
    @State private var busy: String?
    var body: some View {
        List {
            ForEach(reports) { report in
                VStack(alignment: .leading, spacing: 6) {
                    Text(report.message.senderName).font(Palette.font(15, bold: true)).foregroundStyle(Palette.brand)
                    Text(report.message.deleted ? "حُذفت هذه الرسالة" : channelPreview(report.message))
                        .font(Palette.font(15)).foregroundStyle(Palette.ink).lineLimit(6)
                    Text(chatListTime(report.message.createdAt)).font(Palette.font(12)).foregroundStyle(Palette.muted)
                    Divider()
                    Text("\(report.count) بلاغ").font(Palette.font(13, bold: true)).foregroundStyle(Palette.danger)
                    ForEach(reasonLines(report), id: \.self) { line in
                        Text(line).font(Palette.font(13)).foregroundStyle(Palette.ink)
                    }
                    HStack(spacing: 10) {
                        Button(role: .destructive) { resolve(report, "remove") } label: {
                            Label("حذف الرسالة", systemImage: "trash").frame(maxWidth: .infinity, minHeight: 44)
                        }.buttonStyle(.borderedProminent).tint(Palette.danger)
                        Button { resolve(report, "dismiss") } label: {
                            Text("إبقاؤها").frame(maxWidth: .infinity, minHeight: 44)
                        }.buttonStyle(.bordered)
                    }.disabled(busy != nil).padding(.top, 4)
                }.padding(.vertical, 6)
            }
            if loaded && reports.isEmpty {
                Text(failed ? "تعذّر التحميل." : "لا بلاغات مفتوحة. حين يُبلغ عضو عن رسالة تظهر هنا لتراجعها.").foregroundStyle(Palette.muted)
            }
            if !loaded { ErteqaaLoader(size: 30).frame(maxWidth: .infinity) }
        }
        .navigationTitle("البلاغات").navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
    }
    private func reasonLines(_ report: ChannelReport) -> [String] {
        report.reasons.map { reason -> String in
            let note: String = reason.note.map { ": \($0)" } ?? ""
            return "• \(reason.label)\(note) — \(reason.reporter)"
        }
    }
    private func resolve(_ report: ChannelReport, _ outcome: String) {
        busy = report.id
        let api = ChannelAPI(session: session), channelID = store.channelID
        Task {
            do {
                try await api.post("resolve_report", ["channel_id": .string(channelID), "message_id": .string(report.message.id), "outcome": .string(outcome)])
                reports.removeAll { $0.id == report.id }
                store.notice = outcome == "remove" ? "حُذفت الرسالة وأُغلق البلاغ" : "أُبقيت الرسالة وأُغلق البلاغ"
                store.refreshMeta()
            } catch { store.notice = channelErrorText(error) }
            busy = nil
        }
    }
    private func load() async {
        do { reports = try await ChannelAPI(session: session).reports(store.channelID); failed = false }
        catch { failed = true }
        loaded = true
    }
}

struct ChannelAuditScreen: View {
    @EnvironmentObject private var session: Session
    let channelID: String
    @State private var entries: [JSON] = []
    @State private var loaded = false
    @State private var failed = false
    var body: some View {
        List {
            ForEach(entries, id: \.id) { entry in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: icon(entry["label"].text)).foregroundStyle(tone(entry["label"].text))
                        .frame(width: 36, height: 36).background(tone(entry["label"].text).opacity(0.12), in: Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        Text(line(entry)).font(Palette.font(15)).foregroundStyle(Palette.ink)
                        if let detail = entry["detail"].text.nonempty, detail != "null" { Text(detail).font(Palette.font(13)).foregroundStyle(Palette.muted).lineLimit(3) }
                        Text(chatListTime(entry["created_at"].double)).font(Palette.font(12)).foregroundStyle(Palette.muted)
                    }
                }.padding(.vertical, 4)
            }
            if loaded && entries.isEmpty { Text(failed ? "تعذّر التحميل." : "لا إجراءات بعد.").foregroundStyle(Palette.muted) }
            if !loaded { ErteqaaLoader(size: 30).frame(maxWidth: .infinity) }
        }
        .navigationTitle("سجل الإدارة").navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
    }
    private func line(_ entry: JSON) -> String {
        [entry["actor_name"].text.nonempty, entry["label"].text.nonempty, entry["target_name"].text.nonempty.flatMap { $0 == "null" ? nil : $0 }]
            .compactMap { $0 }.joined(separator: " · ")
    }
    private func icon(_ label: String) -> String {
        if label.contains("حذف") { return "trash" }
        if label.contains("قيّد") || label.contains("التقييد") { return "hand.raised" }
        if label.contains("حظر") { return "person.crop.circle.badge.xmark" }
        if label.contains("ثبّت") || label.contains("التثبيت") { return "pin" }
        if label.contains("مشرف") || label.contains("مراقب") { return "checkmark.shield" }
        if label.contains("إعلان") { return "megaphone" }
        return "slider.horizontal.3"
    }
    private func tone(_ label: String) -> Color {
        if label.contains("حذف") || label.contains("حظر") { return Palette.danger }
        if label.contains("قيّد") || label.contains("التقييد") { return Color(hex: 0xB7791F) }
        if label.contains("إعلان") { return Palette.greenDeep }
        return Palette.brand
    }
    private func load() async {
        do { entries = try await ChannelAPI(session: session).get(["view": "audit", "id": channelID])["entries"].rows; failed = false }
        catch { failed = true }
        loaded = true
    }
}

struct ChannelSearchScreen: View {
    @EnvironmentObject private var session: Session
    @ObservedObject var store: ChatStore
    @State private var query = ""
    @State private var results: [ChatMessage] = []
    @State private var searched = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        List {
            ForEach(results) { message in
                Button { store.jumpRequest = message.seq; dismiss() } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(message.senderName).font(Palette.font(14, bold: true)).foregroundStyle(ChannelPalette.sender(message.senderID))
                            Spacer()
                            Text(chatListTime(message.createdAt)).font(Palette.font(12)).foregroundStyle(Palette.muted)
                        }
                        highlighted(channelPreview(message)).font(Palette.font(15)).lineLimit(3)
                    }.padding(.vertical, 4)
                }.buttonStyle(.plain)
            }
            if searched && results.isEmpty { Text("لا نتائج لـ«\(query)»").foregroundStyle(Palette.muted) }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "ابحث في رسائل القناة")
        .navigationTitle("بحث").navigationBarTitleDisplayMode(.inline)
        .task(id: query) {
            let term = query.trimmingCharacters(in: .whitespaces)
            guard term.count >= 2 else { results = []; searched = false; return }
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            if let value = try? await ChannelAPI(session: session).get(["view": "search", "id": store.channelID, "q": term]) {
                results = value["messages"].rows.map(ChatMessage.init)
            }
            searched = true
        }
    }
    private func highlighted(_ text: String) -> Text {
        let term = query.trimmingCharacters(in: .whitespaces)
        var attributed = AttributedString(text)
        attributed.foregroundColor = Palette.ink
        if !term.isEmpty, let range = attributed.range(of: term, options: .caseInsensitive) {
            attributed[range].backgroundColor = Color(hex: 0xD5ECC9)
        }
        return Text(attributed)
    }
}

// MARK: - Create

/// The program manager opens a channel for the whole program, a batch or a track.
/// Everyone enrolled there is a member automatically; supervisors are suggested as admins.
struct ChannelCreateScreen: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var programs: [JSON] = []
    @State private var programID = ""
    @State private var scope = ""
    @State private var name = ""
    @State private var details = ""
    @State private var color: UInt32 = 0x4A3E97
    @State private var announcementsOnly = false
    @State private var admins: [String: String] = [:]
    @State private var busy = false
    @State private var problem: String?
    @State private var loaded = false
    @State private var created: String?
    private struct ScopeChoice: Identifiable { let id: String, label: String, name: String, batch: String?, track: String? }
    private var program: JSON { programs.first { $0.id == programID } ?? .null }
    private var scopes: [ScopeChoice] {
        var list = [ScopeChoice(id: "", label: "كل البرنامج", name: program["name"].text, batch: nil, track: nil)]
        for batch in program["batches"].rows {
            list.append(ScopeChoice(id: "b:" + batch.id, label: "دفعة: " + batch["name"].text, name: batch["name"].text, batch: batch.id, track: nil))
        }
        for track in program["tracks"].rows {
            let batchName = program["batches"].rows.first { $0.id == track["batch_id"].text }?["name"].text
            list.append(ScopeChoice(id: "t:" + track.id, label: "مسار: " + track["name"].text + (batchName.map { " · " + $0 } ?? ""),
                                    name: track["name"].text, batch: track["batch_id"].text.nonempty, track: track.id))
        }
        return list
    }
    private var chosenScope: ScopeChoice {
        scopes.first { $0.id == scope } ?? ScopeChoice(id: "", label: "كل البرنامج", name: program["name"].text, batch: nil, track: nil)
    }
    /// Each staff member once (the setup lists one row per batch or track they serve).
    private var programStaff: [JSON] {
        var seen = Set<String>()
        return program["staff"].rows.filter { seen.insert($0.id).inserted }
    }
    private var existing: String? {
        let s = chosenScope
        return program["channels"].rows.first { ($0["batch_id"].text.nonempty == s.batch) && ($0["track_id"].text.nonempty == s.track) }?.id
    }
    var body: some View {
        Form {
            if !loaded { ErteqaaLoader(size: 30).frame(maxWidth: .infinity) }
            else if programs.isEmpty {
                Text("لا برامج تديرها حاليًا؛ إنشاء القنوات لمدير البرنامج.").foregroundStyle(Palette.muted)
            } else {
                Section("البرنامج والنطاق") {
                    if programs.count > 1 {
                        Picker("البرنامج", selection: $programID) { ForEach(programs, id: \.id) { Text($0["name"].text).tag($0.id) } }
                    }
                    Picker("النطاق", selection: $scope) { ForEach(scopes) { Text($0.label).tag($0.id) } }
                    if let existing {
                        NavigationLink(value: ChannelRoute.chat(existing)) {
                            Label("لهذا النطاق قناة بالفعل — افتحها", systemImage: "arrow.up.forward.square").foregroundStyle(Palette.brand)
                        }
                    }
                }
                if existing == nil {
                    Section("القناة") {
                        TextField("اسم القناة", text: $name)
                        TextField("وصف قصير (اختياري)", text: $details, axis: .vertical).lineLimit(2...5)
                        ColorChoices(selected: $color)
                        Toggle("للإعلانات فقط (يكتب المشرفون وحدهم)", isOn: $announcementsOnly).tint(Palette.brand)
                    }
                    let staff = programStaff
                    if !staff.isEmpty {
                        Section {
                            ForEach(staff, id: \.id) { person in
                                Picker(person["full_name"].text, selection: Binding(get: { admins[person.id] ?? "" }, set: { admins[person.id] = $0 })) {
                                    Text("لا شيء").tag(""); Text("مشرف").tag("ADMIN"); Text("مراقب").tag("MODERATOR")
                                }
                            }
                        } header: { Text("فريق القناة") } footer: { Text("المشرفون في هذا النطاق مقترحون مشرفين للقناة، ويمكنك تعديل ذلك لاحقًا.") }
                    }
                    if let problem { Section { Text(problem).foregroundStyle(Palette.danger) } }
                }
            }
        }
        .scrollContentBackground(.hidden).background(Palette.canvas)
        .font(Palette.font(16))
        .navigationTitle("قناة جديدة").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if existing == nil && loaded && !programs.isEmpty {
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ErteqaaLoader(size: 22) }
                    else { Button("إنشاء", action: create).font(Palette.font(16, bold: true)).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty) }
                }
            }
        }
        .onChange(of: scope) { _, _ in suggest() }
        .onChange(of: programID) { _, _ in scope = ""; suggest() }
        .navigationDestination(item: $created) { id in ChannelChatScreen(store: ChatStores.store(id, session: session)) }
        .task {
            guard !loaded else { return }
            do {
                programs = try await ChannelAPI(session: session).get(["view": "setup"])["programs"].rows
                programID = programs.first?.id ?? ""
                suggest()
            } catch { problem = channelErrorText(error) }
            loaded = true
        }
    }
    private func suggest() {
        let s = chosenScope
        if name.isEmpty || name.hasPrefix("قناة ") { name = "قناة " + s.name }
        var next: [String: String] = [:]
        for person in program["staff"].rows where person["role"].text == "SUPERVISOR" {
            let fits = s.track != nil ? (person["track_id"].text == s.track || (person["track_id"].text.isEmpty && person["batch_id"].text == (s.batch ?? "")))
                : s.batch != nil ? person["batch_id"].text == s.batch : true
            if fits { next[person.id] = "ADMIN" }
        }
        admins = next
    }
    private func create() {
        let s = chosenScope
        busy = true; problem = nil
        var adminList: [JSON] = []
        for (id, role) in admins where !role.isEmpty { adminList.append(.object(["user_id": .string(id), "role": .string(role)])) }
        var body: [String: JSON] = ["program_id": .string(programID), "name": .string(name.trimmingCharacters(in: .whitespaces)),
                                    "description": .string(details), "color": .string(ChannelPalette.hex(color)),
                                    "announcements_only": .bool(announcementsOnly), "admins": .array(adminList)]
        if let batch = s.batch { body["batch_id"] = .string(batch) }
        if let track = s.track { body["track_id"] = .string(track) }
        Task {
            defer { busy = false }
            do {
                let value = try await ChannelAPI(session: session).post("create", body)
                await ChannelHub.shared.refresh(session)
                created = value["id"].text.nonempty
            } catch { problem = channelErrorText(error) }
        }
    }
}
