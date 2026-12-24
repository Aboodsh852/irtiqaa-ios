import SwiftUI

/// Where the channel screens lead, inside whichever NavigationStack shows them.
enum ChannelRoute: Hashable {
    case list, chat(String), info(String), members(String), admin(String, String), audit(String), reports(String), search(String), create
    case createGroup, groupMembers(String)
}

/// One ChatStore per open channel, shared by the chat and its info screens.
@MainActor enum ChatStores {
    private static var stores: [String: ChatStore] = [:]
    static func store(_ id: String, session: Session) -> ChatStore {
        if let store = stores[id] { return store }
        let store = ChatStore(channelID: id, session: session)
        stores[id] = store
        return store
    }
    static func clear() { stores.values.forEach { $0.stop() }; stores = [:] }
}

/// The destinations every channel screen can push, attached once per stack.
struct ChannelDestinations: ViewModifier {
    @EnvironmentObject private var session: Session
    func body(content: Content) -> some View {
        content.navigationDestination(for: ChannelRoute.self) { route in
            switch route {
            case .list: ChannelsScreen(showsBack: true)
            case .chat(let id): ChannelTermsGate { ChannelChatScreen(store: ChatStores.store(id, session: session)) }
            case .info(let id): ChannelInfoScreen(store: ChatStores.store(id, session: session))
            case .members(let id): ChannelMembersScreen(store: ChatStores.store(id, session: session))
            case .admin(let id, let user): AdminEditorScreen(store: ChatStores.store(id, session: session), userID: user)
            case .audit(let id): ChannelAuditScreen(channelID: id)
            case .reports(let id): ChannelReportsScreen(store: ChatStores.store(id, session: session))
            case .search(let id): ChannelSearchScreen(store: ChatStores.store(id, session: session))
            case .create: ChannelCreateScreen()
            case .createGroup: GroupCreateScreen()
            case .groupMembers(let id): GroupMembersScreen(store: ChatStores.store(id, session: session))
            }
        }
    }
}
extension View { func channelDestinations() -> some View { modifier(ChannelDestinations()) } }

// MARK: - Avatar

/// A rounded tile in the channel's identity colour with its initials and a corner star.
struct ChannelAvatar: View {
    let name: String
    let tone: Color
    var size: CGFloat = 52
    var archived = false
    var body: some View {
        let fill = archived ? Color(hex: 0x8C8A99) : tone
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3).fill(ChannelPalette.gradient(fill))
            Canvas { context, canvas in
                context.fill(eightPointStar(center: CGPoint(x: canvas.width * 0.82, y: canvas.height * 0.18), outer: canvas.width * 0.24),
                             with: .color(.white.opacity(0.16)))
            }.clipShape(RoundedRectangle(cornerRadius: size * 0.3))
            Text(channelInitials(name)).font(Palette.font(size * 0.34, bold: true)).foregroundStyle(.white)
        }.frame(width: size, height: size).dynamicTypeSize(...DynamicTypeSize.large).accessibilityHidden(true)
    }
}

func chatListTime(_ seconds: Double) -> String {
    guard seconds > 0 else { return "" }
    let date = Date(timeIntervalSince1970: seconds)
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "ar-u-nu-latn")
    let calendar = Calendar.current
    if calendar.isDateInToday(date) { formatter.dateFormat = "h:mm a" }
    else if calendar.isDateInYesterday(date) { return "أمس" }
    else if let days = calendar.dateComponents([.day], from: date, to: Date()).day, days < 7 { formatter.dateFormat = "EEEE" }
    else { formatter.dateFormat = "d MMM" }
    return formatter.string(from: date)
}

// MARK: - The list

/// All the member's channels: the student's «قناتي» tab and the staff channels screen.
struct ChannelsScreen: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var hub = ChannelHub.shared
    var showsBack = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        // The header stays put while the list scrolls under it.
        VStack(spacing: 0) {
        hero.frame(maxWidth: 720).padding(.horizontal, 16).padding(.bottom, 6).frame(maxWidth: .infinity)
        ScrollView {
            VStack(spacing: 12) {
                if !hub.loaded && !hub.failed {
                    BrandLoading(text: "لحظة ونجلب قنواتك…")
                } else if hub.failed {
                    EmptyState(title: "تعذّر تحميل القنوات", subtitle: "تحقق من الاتصال ثم اسحب للتحديث.", icon: "wifi.exclamationmark")
                } else if hub.channels.isEmpty {
                    ChannelsEmpty(canCreate: hub.canCreate)
                } else {
                    ForEach(hub.channels) { channel in
                        NavigationLink(value: ChannelRoute.chat(channel.id)) { ChannelListRow(channel: channel, meID: session.userID) }
                            .buttonStyle(.plain).accessibilityIdentifier("channel.\(channel.id)")
                    }
                }
            }.frame(maxWidth: 720).padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 96).frame(maxWidth: .infinity)
        }
        .refreshable { await hub.refresh(session) }
        }
        .background(Palette.canvas)
        .overlay(alignment: .bottomTrailing) {
            VStack(alignment: .trailing, spacing: 10) {
            if hub.canCreateGroup {
                NavigationLink(value: ChannelRoute.createGroup) {
                    Label("مجموعة جديدة", systemImage: "person.3.sequence").font(Palette.font(15, bold: true)).foregroundStyle(.white)
                        .padding(.horizontal, 20).padding(.vertical, 14).background(Palette.greenFill, in: Capsule())
                        .shadow(color: Palette.greenDeep.opacity(0.3), radius: 12, y: 6)
                }.accessibilityIdentifier("channels.createGroup")
            }
            if hub.canCreate {
                NavigationLink(value: ChannelRoute.create) {
                    Label("قناة جديدة", systemImage: "plus.bubble").font(Palette.font(16, bold: true)).foregroundStyle(.white)
                        .padding(.horizontal, 22).padding(.vertical, 16).background(Palette.brand, in: Capsule())
                        .shadow(color: Palette.brand.opacity(0.3), radius: 12, y: 6)
                }.accessibilityIdentifier("channels.create")
            }
            }.padding(20)
        }
        .clockStrip().toolbar(.hidden, for: .navigationBar)
        .task { await hub.refresh(session) }
    }
    private var hero: some View {
        VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("القنوات").font(Palette.font(12, bold: true)).foregroundStyle(Color(hex: 0xBFE6AE))
                    Spacer()
                    if showsBack {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.backward").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                                .frame(width: 44, height: 44).background(.white.opacity(0.16), in: Circle())
                        }.accessibilityLabel("رجوع")
                    }
                }
                Text(session.isStaff ? "قنوات برامجك" : "قناتي").font(Palette.font(22, bold: true)).foregroundStyle(.white)
                Text(hub.unread > 0 ? "لديك \(hub.unread) رسائل جديدة" : "دفعتك ومسارك في مكان واحد")
                    .font(Palette.font(13)).foregroundStyle(.white.opacity(0.92))
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                LinearGradient(colors: [Color(hex: 0x5B4BC4), Palette.brand, Color(hex: 0x2E2660)], startPoint: .topTrailing, endPoint: .bottomLeading)
                IslamicLattice(cell: 54, opacity: 0.16, fadeTo: 1.2, tint: .white)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 26)).padding(.top, 8)
    }
}

struct ChannelListRow: View {
    let channel: ChannelSummary
    let meID: String
    var body: some View {
        HStack(spacing: 14) {
            ChannelAvatar(name: channel.name, tone: channel.tone, size: 56, archived: channel.archived)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(channel.name).font(Palette.font(17, bold: true)).foregroundStyle(Palette.ink).lineLimit(1)
                    Spacer(minLength: 4)
                    if channel.muted { Image(systemName: "bell.slash").font(.system(size: 13)).foregroundStyle(Palette.muted) }
                    if channel.isStaff { Image(systemName: "checkmark.shield").font(.system(size: 13)).foregroundStyle(Palette.greenDeep) }
                    Text(chatListTime(channel.lastMessageAt)).font(Palette.font(12, bold: channel.unread > 0))
                        .foregroundStyle(channel.unread > 0 ? channel.tone : Palette.muted)
                }
                HStack(spacing: 6) {
                    preview.lineLimit(1)
                    Spacer(minLength: 4)
                    if channel.unread > 0 {
                        Text("\(channel.unread)").font(Palette.font(12, bold: true)).foregroundStyle(.white)
                            .padding(.horizontal, 8).frame(minWidth: 24, minHeight: 24)
                            .background(channel.muted ? Color(hex: 0xB9B7C4) : channel.tone, in: Capsule())
                    }
                }
                Text([channel.programName, channel.scopeLabel].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(1)
            }
        }
        .padding(14)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(channel.unread > 0 ? channel.tone.opacity(0.25) : Palette.sand.opacity(0.6)))
        .accessibilityElement(children: .combine)
    }
    private var preview: Text {
        let body = Text(channel.lastPreview ?? (channel.description ?? "لا رسائل بعد")).font(Palette.font(14)).foregroundStyle(Palette.muted)
        guard let sender = channel.lastSenderName, channel.lastPreview != nil else { return body }
        let name = channel.lastSenderID == meID ? "أنت" : sender
        return Text(name + ": ").font(Palette.font(14, bold: true)).foregroundStyle(ChannelPalette.sender(channel.lastSenderID ?? sender)) + body
    }
}

struct ChannelsEmpty: View {
    let canCreate: Bool
    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(Palette.indigoSoft).frame(width: 120, height: 120)
                Image(systemName: "bubble.left.and.bubble.right.fill").font(.system(size: 44)).foregroundStyle(Palette.brand)
                Canvas { context, size in
                    context.fill(eightPointStar(center: CGPoint(x: size.width * 0.86, y: size.height * 0.16), outer: size.height * 0.1),
                                 with: .color(Palette.green.opacity(0.8)))
                }.frame(width: 120, height: 120)
            }
            Text("لا قنوات بعد").font(Palette.font(20, bold: true)).foregroundStyle(Palette.ink)
            Text(canCreate ? "أنشئ قناة لدفعة أو مسار، وسينضم إليها كل طالب تلقائيًا."
                           : "عندما يُنشئ مدير البرنامج قناة دفعتك أو مسارك ستظهر هنا تلقائيًا.")
                .font(Palette.font(15)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).padding(28).background(Palette.paper, in: RoundedRectangle(cornerRadius: 28))
    }
}

/// The green card on the staff home: unread channels at a glance.
struct ChannelsHomeCard: View {
    @ObservedObject private var hub = ChannelHub.shared
    var open: (ChannelRoute) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "bubble.left.and.bubble.right.fill").font(.system(size: 20)).foregroundStyle(.white)
                    .frame(width: 52, height: 52).background(.white.opacity(0.16), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("قنوات الدفعات والمسارات").font(Palette.font(18, bold: true)).foregroundStyle(.white)
                    Text(hub.unread > 0 ? arabicCount(hub.unread, one: "رسالة جديدة", two: "رسالتان جديدتان", few: "رسائل جديدة", many: "رسالة جديدة") + " بانتظارك" : "كل قنواتك هادئة الآن").font(Palette.font(14)).foregroundStyle(.white.opacity(0.92))
                }
                Spacer()
                Image(systemName: "chevron.forward").foregroundStyle(.white.opacity(0.9))
            }.contentShape(Rectangle()).onTapGesture { open(.list) }
            ForEach(hub.channels.filter { $0.unread > 0 }.prefix(3)) { channel in
                Button { open(.chat(channel.id)) } label: {
                    HStack(spacing: 10) {
                        ChannelAvatar(name: channel.name, tone: channel.tone, size: 40)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(channel.name).font(Palette.font(15, bold: true)).foregroundStyle(.white).lineLimit(1)
                            Text(channel.lastPreview ?? "").font(Palette.font(13)).foregroundStyle(.white.opacity(0.92)).lineLimit(1)
                        }
                        Spacer()
                        Text("\(channel.unread)").font(Palette.font(12, bold: true)).foregroundStyle(Color(hex: 0x2F6A22))
                            .frame(minWidth: 26, minHeight: 26).background(.white, in: Circle())
                    }.padding(10).background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 18))
                }.buttonStyle(.plain)
            }
        }
        .padding(18)
        .background {
            ZStack {
                LinearGradient(colors: [Color(hex: 0x4E9A36), Color(hex: 0x2F6A22)], startPoint: .topTrailing, endPoint: .bottomLeading)
                IslamicLattice(cell: 48, opacity: 0.14, fadeTo: 1.4, tint: .white)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28))
    }
}
