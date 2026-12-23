import SwiftUI
import CryptoKit
#if canImport(FirebaseMessaging)
import FirebaseMessaging
#endif

// MARK: - Identity colours

/// Channels only ever wear the logo's indigo and green, in a few shades.
enum ChannelPalette {
    static let values: [UInt32] = [0x4A3E97, 0x3B7D2A, 0x6656D3, 0x4E9A36, 0x2E2660, 0x2F6A22]
    private static let senderTones: [UInt32] = [0x4A3E97, 0x3B7D2A, 0x6656D3, 0x2F6A22, 0x2E2660, 0x4E8F37]
    /// The same senders in the dark look: the brand's two colours, lighter.
    private static let nightTones: [UInt32] = [0xA99FF0, 0x86CC6A, 0x9C8FF5, 0x9AD683, 0xBDB5F5, 0x79C25C]
    /// Anything outside the identity palette (an old or web-set colour) shows as the indigo.
    static func value(_ hex: String?) -> UInt32 {
        let parsed = UInt32((hex ?? "").replacingOccurrences(of: "#", with: ""), radix: 16) ?? 0
        return values.contains(parsed) ? parsed : 0x4A3E97
    }
    static func color(_ hex: String?) -> Color { Color(hex: value(hex)) }
    static func hex(_ value: UInt32) -> String { String(format: "#%06X", value) }
    /// A steady colour per sender (a stable sum, since Swift's hashValue changes per launch).
    static func sender(_ id: String) -> Color {
        let sum = id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        let tone = sum % senderTones.count
        return Palette.dynamic(senderTones[tone], nightTones[tone])
    }
    static func gradient(_ tone: Color) -> LinearGradient {
        LinearGradient(colors: [tone.opacity(0.82), tone], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Two letters for an avatar, skipping «قناة» and the «ال» prefix: «قناة مسار التأسيس» → «مت».
func channelInitials(_ name: String) -> String {
    let skipped: Set<String> = ["قناة", "قنوات", "-", "·"]
    let parts: [String] = name.split(separator: " ").map { String($0) }
    let words: [String] = parts.filter { !skipped.contains($0) }
    let letters = words.prefix(2).compactMap { word -> String? in
        let core = word.hasPrefix("ال") && word.count > 3 ? String(word.dropFirst(2)) : word
        return core.first.map(String.init)
    }
    let joined = letters.joined()
    return joined.isEmpty ? String(name.prefix(1)) : joined
}

// MARK: - Models

private extension JSON {
    var optionalText: String? { let value = text; return value.isEmpty || value == "null" ? nil : value }
}

struct ChannelSummary: Identifiable, Equatable {
    let id: String, name: String, description: String?, colorHex: String?
    let programName: String, batchName: String?, trackName: String?, archived: Bool
    var unread: Int
    let mutedUntil: Double, muted: Bool, role: String, topic: String
    let lastMessageAt: Double, lastPreview: String?, lastSenderName: String?, lastSenderID: String?
    /// A supervisor's group (its members are that supervisor's own students).
    let isGroup: Bool, supervisorName: String?
    init(_ j: JSON) {
        isGroup = j["is_group"].flag; supervisorName = j["supervisor_name"].optionalText
        id = j.id; name = j["name"].text; description = j["description"].optionalText; colorHex = j["color"].optionalText
        programName = j["program_name"].text; batchName = j["batch_name"].optionalText; trackName = j["track_name"].optionalText
        archived = j["archived"].flag; unread = j["unread"].int; mutedUntil = j["muted_until"].double; muted = j["muted"].flag
        role = j["role"].text.nonempty ?? "MEMBER"; topic = j["topic"].text; lastMessageAt = j["last_message_at"].double
        lastPreview = j["last_message"]["preview"].optionalText; lastSenderName = j["last_message"]["sender_name"].optionalText
        lastSenderID = j["last_message"]["sender_id"].optionalText
    }
    var tone: Color { ChannelPalette.color(colorHex) }
    var scopeLabel: String {
        if isGroup { return "مجموعة \(supervisorName ?? "المشرف")" }
        return [trackName, batchName].compactMap { $0 }.joined(separator: " · ").nonempty ?? "كل البرنامج"
    }
    var isStaff: Bool { role != "MEMBER" }
}

struct ChannelPerms: Equatable {
    var send = false, media = false, voice = false, react = false, reply = false, poll = false
    var delete = false, pin = false, restrict = false, ban = false, editInfo = false
    var manageAdmins = false, seeReaders = false, seeMembers = false, announce = false
    init() {}
    init(_ j: JSON) {
        send = j["send"].flag; media = j["media"].flag; voice = j["voice"].flag; react = j["react"].flag
        reply = j["reply"].flag; poll = j["poll"].flag; delete = j["delete"].flag; pin = j["pin"].flag
        restrict = j["restrict"].flag; ban = j["ban"].flag; editInfo = j["editInfo"].flag
        manageAdmins = j["manageAdmins"].flag; seeReaders = j["seeReaders"].flag; seeMembers = j["seeMembers"].flag
        announce = j["announce"].flag
    }
}

struct ChannelSettings: Equatable {
    var membersCanSend = true, membersCanMedia = true, membersCanVoice = true, membersCanReact = true
    var membersCanReply = true, membersCanPoll = false, showMembers = true, slowMode = 0
    init() {}
    init(_ j: JSON) {
        membersCanSend = j["members_can_send"].flag; membersCanMedia = j["members_can_media"].flag
        membersCanVoice = j["members_can_voice"].flag; membersCanReact = j["members_can_react"].flag
        membersCanReply = j["members_can_reply"].flag; membersCanPoll = j["members_can_poll"].flag
        showMembers = j["show_members"].flag; slowMode = j["slow_mode_seconds"].int
    }
}

struct ChannelPin: Identifiable, Equatable { let id: String, seq: Int, senderName: String, preview: String }

struct ChannelLeader: Identifiable, Equatable {
    let id: String, name: String, role: String, title: String?
    let perms: [String: Bool]
    init(_ j: JSON) {
        id = j.id; name = j["name"].text.nonempty ?? j["full_name"].text; role = j["role"].text; title = j["title"].optionalText
        var flags: [String: Bool] = [:]
        if case .object(let values) = j["perms"] { for (key, value) in values { flags[key] = value.flag } }
        perms = flags
    }
}

struct ChannelMeta: Equatable {
    let id: String, name: String, description: String?, colorHex: String?, archived: Bool
    let programID: String, programName: String, batchID: String?, batchName: String?, trackID: String?, trackName: String?
    let memberCount: Int, topic: String, settings: ChannelSettings
    let role: String, title: String?, can: ChannelPerms, restrictedUntil: Double, restrictedReason: String?
    let mutedUntil: Double, slowWait: Int, pins: [ChannelPin], admins: [ChannelLeader], reactions: [String]
    /// Reports waiting for this moderator (zero for members).
    let openReports: Int
    let isGroup: Bool, pickedMembers: Bool
    init(_ j: JSON) {
        isGroup = j["is_group"].flag; pickedMembers = j["picked_members"].flag
        let me = j["me"]
        id = j.id; name = j["name"].text; description = j["description"].optionalText; colorHex = j["color"].optionalText
        archived = j["archived"].flag; programID = j["program_id"].text; programName = j["program_name"].text
        batchID = j["batch_id"].optionalText; batchName = j["batch_name"].optionalText
        trackID = j["track_id"].optionalText; trackName = j["track_name"].optionalText
        memberCount = j["member_count"].int; topic = j["topic"].text; settings = ChannelSettings(j["settings"])
        role = me["role"].text.nonempty ?? "MEMBER"; title = me["title"].optionalText; can = ChannelPerms(me["can"])
        restrictedUntil = me["restricted_until"].double; restrictedReason = me["restricted_reason"].optionalText
        mutedUntil = me["muted_until"].double; slowWait = me["slow_wait"].int
        pins = j["pins"].rows.map { ChannelPin(id: $0.id, seq: $0["seq"].int, senderName: $0["sender_name"].text, preview: $0["preview"].text) }
        admins = j["admins"].rows.map(ChannelLeader.init)
        let list = j["reactions"].rows.map(\.text).filter { !$0.isEmpty }
        reactions = list.isEmpty ? ["👍", "❤️", "🤲", "👏", "🌟", "✅", "💯", "😂", "😮", "😢"] : list
        openReports = j["open_reports"].int
    }
    var tone: Color { ChannelPalette.color(colorHex) }
    var isOwner: Bool { role == "OWNER" }
    var isStaff: Bool { role != "MEMBER" }
    var scopeLabel: String { [trackName, batchName].compactMap { $0 }.joined(separator: " · ").nonempty ?? "كل البرنامج" }
    var muted: Bool { mutedUntil > Date().timeIntervalSince1970 }
}

struct ChatMedia: Equatable { var key: String, name: String?, mime: String?, size: Int, duration: Int, width: Int, height: Int }
struct ChatReply: Equatable { let id: String, senderID: String?, senderName: String?, preview: String, seq: Int }
struct ChatReaction: Equatable, Hashable { var emoji: String, count: Int, mine: Bool }
struct PollOption: Equatable { var text: String, votes: Int, mine: Bool, voters: [String] }
struct ChatPoll: Equatable { var multiple: Bool, anonymous: Bool, closed: Bool, options: [PollOption], votersTotal: Int }
enum SendState: Equatable { case sent, sending, failed }

struct ChatMessage: Identifiable, Equatable {
    var id: String, seq: Int, rev: Int, kind: String, clientID: String?
    var senderID: String, senderName: String, badge: String?, body: String?
    var media: ChatMedia?, reply: ChatReply?, announcement: Bool, createdAt: Double, editedAt: Double?
    var deleted: Bool, reactions: [ChatReaction], poll: ChatPoll?
    /// From someone this person blocked: the bubble keeps its place, not its words.
    var blocked = false, senderStaff = false
    var state: SendState = .sent, localFile: URL? = nil, progress: Double = 0, error: String? = nil
    var raw: JSON = .null
    /// Stable through the switch from the local copy to the server's copy, so the bubble never jumps.
    var listKey: String { clientID.map { "c:" + $0 } ?? id }

    init(_ j: JSON) {
        let sender = j["sender"], media = j["media"], reply = j["reply"], poll = j["poll"]
        id = j.id; seq = j["seq"].int; rev = j["rev"].int; kind = j["kind"].text.nonempty ?? "TEXT"
        clientID = j["client_id"].optionalText; senderID = sender.id; senderName = sender["name"].text
        badge = sender["badge"].optionalText; body = j["body"].optionalText
        self.media = media.exists ? ChatMedia(key: media["key"].text, name: media["name"].optionalText, mime: media["mime"].optionalText,
                                               size: media["size"].int, duration: media["duration"].int,
                                               width: media["width"].int, height: media["height"].int) : nil
        self.reply = reply.exists ? ChatReply(id: reply.id, senderID: reply["sender_id"].optionalText, senderName: reply["sender_name"].optionalText,
                                               preview: reply["preview"].text, seq: reply["seq"].int) : nil
        announcement = j["announcement"].flag; createdAt = j["created_at"].double
        editedAt = j["edited_at"].double > 0 ? j["edited_at"].double : nil
        deleted = j["deleted"].flag || j["blocked"].flag
        blocked = j["blocked"].flag; senderStaff = sender["staff"].flag
        reactions = j["reactions"].rows.map { ChatReaction(emoji: $0["emoji"].text, count: $0["count"].int, mine: $0["mine"].flag) }
        self.poll = poll.exists ? ChatPoll(multiple: poll["multiple"].flag, anonymous: poll["anonymous"].flag, closed: poll["closed"].flag,
                                            options: poll["options"].rows.map { PollOption(text: $0["text"].text, votes: $0["votes"].int, mine: $0["mine"].flag, voters: $0["voters"].rows.map(\.text)) },
                                            votersTotal: poll["voters_total"].int) : nil
        raw = j
    }
    /// A message being sent from this phone, shown at once.
    init(local clientID: String, kind: String, body: String?, senderID: String, reply: ChatMessage?, media: ChatMedia? = nil,
         poll: ChatPoll? = nil, file: URL? = nil, announcement: Bool = false) {
        id = "local-" + clientID; seq = Int.max; rev = 0; self.kind = kind; self.clientID = clientID
        self.senderID = senderID; senderName = "أنا"; badge = nil; self.body = body; self.media = media
        self.reply = reply.map { ChatReply(id: $0.id, senderID: $0.senderID, senderName: $0.senderName, preview: channelPreview($0), seq: $0.seq) }
        self.announcement = announcement; createdAt = Date().timeIntervalSince1970; editedAt = nil; deleted = false
        reactions = []; self.poll = poll; state = .sending; localFile = file
    }
}

struct ChannelMember: Identifiable, Equatable {
    let id: String, name: String, academicNumber: String?, lastSeenAt: Double?, restrictedUntil: Double, restrictedReason: String?, banned: Bool
    init(_ j: JSON) {
        id = j.id; name = j["name"].text; academicNumber = j["academic_number"].optionalText
        lastSeenAt = j["last_seen_at"].double > 0 ? j["last_seen_at"].double : nil
        restrictedUntil = j["restricted_until"].double; restrictedReason = j["restricted_reason"].optionalText; banned = j["banned"].flag
    }
}

func channelPreview(_ m: ChatMessage) -> String {
    if m.blocked { return "رسالة من شخص حظرته" }
    if m.deleted { return "رسالة محذوفة" }
    switch m.kind {
    case "IMAGE": return m.body.map { "📷 " + $0 } ?? "📷 صورة"
    case "VOICE": return "🎤 رسالة صوتية"
    case "FILE": return "📎 " + (m.media?.name ?? m.body ?? "ملف")
    case "POLL": return "📊 " + (m.body ?? "")
    default: return m.body ?? ""
    }
}

func channelFileSize(_ bytes: Int) -> String {
    if bytes >= 1024 * 1024 { return String(format: "%.1f م.ب", Double(bytes) / 1_048_576) }
    if bytes >= 1024 { return "\(bytes / 1024) ك.ب" }
    return "\(bytes) ب"
}

func channelErrorText(_ error: Error) -> String {
    if let api = error as? APIError {
        if case .explained = api { return api.localizedDescription }
        if case .server(let code, _) = api {
            switch code {
            case "unauthorized": return "انتهت الجلسة. سجّل الدخول من جديد."
            case "not_found": return "القناة غير متاحة لك."
            default: return "تعذّر تنفيذ الطلب."
            }
        }
        return api.localizedDescription
    }
    if error is URLError { return "لا يوجد اتصال. أعد المحاولة عند عودته." }
    return "حدث خطأ غير متوقع."
}

// MARK: - Server

/// The channels API: /api/mobile/channels with a view (reads) or an action (changes).
@MainActor struct ChannelAPI {
    let session: Session
    private var api: API { session.api }
    static let path = "/api/mobile/channels"
    func get(_ parameters: [String: String]) async throws -> JSON {
        if session.demo { return ChannelFixtures.response(parameters) }
        return try await api.request(apiQuery(Self.path, parameters))
    }
    @discardableResult func post(_ action: String, _ fields: [String: JSON] = [:]) async throws -> JSON {
        if session.demo { return ChannelFixtures.post(action, fields) }
        var body = fields
        body["action"] = .string(action)
        return try await api.request(Self.path, body: body)
    }
    static func mediaPath(_ key: String) -> String { apiQuery("/api/mobile/channels/media", ["key": key]) }
    func upload(channelID: String, kind: String, file: URL, name: String, mime: String,
                progress: @escaping @Sendable (Double) -> Void) async throws -> JSON {
        if session.demo { progress(1); return .object(["key": .string("demo/" + name), "mime": .string(mime), "size": .number(0)]) }
        return try await api.upload("/api/mobile/channels/upload", fields: ["channel_id": channelID, "kind": kind],
                                    file: file, filename: name, mime: mime, progress: progress)
    }
}

/// Channel lists and each chat's latest page, per sign-in, so screens open instantly offline.
enum ChannelCache {
    private static func folder(_ token: String) -> URL {
        let digest = SHA256.hash(data: Data(token.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("channels/" + digest, isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }
    private static func file(_ name: String, _ token: String) -> URL {
        folder(token).appendingPathComponent(name.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" } + ".json")
    }
    static func read(_ name: String, token: String?) -> JSON {
        guard let token, let data = try? Data(contentsOf: file(name, token)) else { return .null }
        return (try? JSON.decode(data)) ?? .null
    }
    static func save(_ value: JSON, name: String, token: String?) {
        guard let token, let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: file(name, token), options: .atomic)
    }
    static func clearAll() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("channels", isDirectory: true)
        try? FileManager.default.removeItem(at: base)
    }
}

// MARK: - The list of channels

/// Every channel this account belongs to. Shared by the student tab, the staff
/// workspace and notification taps; keeps the push topics in step with the list.
@MainActor final class ChannelHub: ObservableObject {
    static let shared = ChannelHub()
    @Published private(set) var channels: [ChannelSummary] = []
    @Published private(set) var canCreate = false
    @Published private(set) var canCreateGroup = false
    @Published private(set) var loaded = false
    @Published private(set) var failed = false
    /// A channel a notification asked to open.
    @Published var requestedChannel: String?
    /// The chat on screen right now: its messages need no banner.
    var visibleChannel: String?
    /// Who is signed in, so a push about one's own message shows no banner.
    private(set) var meID: String?
    private var token: String?

    var unread: Int { channels.filter { !$0.muted && !$0.archived }.reduce(0) { $0 + $1.unread } }

    func refresh(_ session: Session) async {
        meID = session.userID.nonempty
        if token != session.token {
            token = session.token
            let cached = ChannelCache.read("list", token: session.token)
            channels = cached["channels"].rows.map(ChannelSummary.init); canCreate = cached["can_create"].flag
            loaded = cached.exists
        }
        do {
            let value = try await ChannelAPI(session: session).get(["view": "list"])
            guard token == session.token else { return }
            channels = value["channels"].rows.map(ChannelSummary.init)
            canCreate = value["can_create"].flag
            canCreateGroup = value["can_create_group"].flag
            loaded = true; failed = false
            if !session.demo { ChannelCache.save(value, name: "list", token: session.token) }
            ChannelTopics.sync(channels)
        } catch {
            guard token == session.token else { return }
            failed = !loaded
        }
    }
    func markOpened(_ id: String) {
        guard let index = channels.firstIndex(where: { $0.id == id }), channels[index].unread > 0 else { return }
        channels[index].unread = 0
    }
    func signedOut() {
        ChannelTopics.unsubscribeAll()
        ChannelCache.clearAll()
        BlockedSenders.clear()
        channels = []; canCreate = false; loaded = false; failed = false; token = nil; requestedChannel = nil; meID = nil
    }
}

/// Each channel is a Firebase topic: subscribed while the member has it unmuted.
enum ChannelTopics {
    private static let key = "ios.channels.topics"
    static func sync(_ channels: [ChannelSummary]) {
        #if canImport(FirebaseMessaging)
        guard PushCenter.shared.firebaseReady else { return }
        let wanted = Set(channels.filter { !$0.muted && !$0.archived && !$0.topic.isEmpty }.map(\.topic))
        let had = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
        for topic in wanted.subtracting(had) { Messaging.messaging().subscribe(toTopic: topic) }
        for topic in had.subtracting(wanted) { Messaging.messaging().unsubscribe(fromTopic: topic) }
        UserDefaults.standard.set(Array(wanted), forKey: key)
        #endif
    }
    static func unsubscribeAll() {
        #if canImport(FirebaseMessaging)
        if PushCenter.shared.firebaseReady {
            for topic in UserDefaults.standard.stringArray(forKey: key) ?? [] { Messaging.messaging().unsubscribe(fromTopic: topic) }
        }
        #endif
        UserDefaults.standard.removeObject(forKey: key)
    }
}

// MARK: - One open chat

/// One open channel: messages, settings and the outgoing queue. Syncs every few
/// seconds while on screen (faster right after activity), sends optimistically
/// with a client id so a retry never duplicates, and remembers how far the
/// member has read. The same behaviour as the Android ChatStore.
@MainActor final class ChatStore: ObservableObject {
    let channelID: String
    private let session: Session
    private var api: ChannelAPI { ChannelAPI(session: session) }
    @Published var messages: [ChatMessage] = []
    @Published private(set) var meta: ChannelMeta?
    @Published private(set) var hasMore = true
    @Published private(set) var loadingOlder = false
    @Published private(set) var loaded = false
    @Published private(set) var offline = false
    @Published private(set) var notFound = false
    @Published private(set) var readSeq = 0
    /// The first unread message when the chat opened (for the «new messages» divider).
    @Published private(set) var firstUnreadSeq = Int.max
    @Published private(set) var lastSeq = 0
    /// Bumped when someone else's message arrives, so the list can follow or offer a jump.
    @Published private(set) var arrivals = 0
    @Published var notice: String?
    /// A message (by seq) the chat should scroll to: a pin, a reply or a search result.
    @Published var jumpRequest: Int?
    private var rev = 0, metaRev = 0
    private var metaRaw: JSON = .null
    private var lastActivity = Date.distantPast
    private var loop: Task<Void, Never>?
    private var poked = false
    private var retries: [String: () async throws -> JSON] = [:]
    var meID: String { session.userID }

    init(channelID: String, session: Session) {
        self.channelID = channelID
        self.session = session
        let cached = ChannelCache.read("chat-" + channelID, token: session.token)
        if cached["meta"].exists { metaRaw = cached["meta"]; meta = ChannelMeta(cached["meta"]) }
        messages = cached["messages"].rows.map(ChatMessage.init).sorted { $0.seq < $1.seq }
        loaded = !messages.isEmpty || meta != nil
    }

    func poke() { poked = true }

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            var failures = 0
            while !Task.isCancelled {
                guard let self else { return }
                var ok = true
                do { try await self.syncOnce() }
                catch {
                    ok = false
                    if let api = error as? APIError, api.status == 404 { self.notFound = true }
                }
                self.offline = !ok && failures >= 1
                failures = ok ? 0 : failures + 1
                if self.notFound { return }
                let quiet = Date().timeIntervalSince(self.lastActivity) > 60
                let wait: Double = !ok ? min(30, 2 * pow(2, Double(min(failures, 4)))) : (quiet ? 7 : 2.5)
                var waited = 0.0
                self.poked = false
                while waited < wait && !self.poked && !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    waited += 0.25
                }
            }
        }
    }

    func stop() { loop?.cancel(); loop = nil; save() }

    private func save() {
        guard !session.demo else { return }
        let sent = messages.filter { $0.state == .sent }.suffix(60).map(\.raw).filter(\.exists)
        ChannelCache.save(.object(["meta": metaRaw, "messages": .array(Array(sent))]), name: "chat-" + channelID, token: session.token)
    }

    private func syncOnce() async throws {
        let value = try await api.get(["view": "sync", "id": channelID, "rev": String(rev), "meta_rev": String(metaRev)])
        if value["unchanged"].flag { return }
        if value["meta"].exists { metaRaw = value["meta"]; meta = ChannelMeta(value["meta"]) }
        metaRev = value["meta_rev"].int
        let incoming = value["messages"].rows.map(ChatMessage.init)
        let wasLoaded = loaded && rev > 0
        if !wasLoaded {
            readSeq = value["read_seq"].int
            firstUnreadSeq = incoming.first { $0.seq > readSeq && $0.senderID != meID }?.seq ?? Int.max
        }
        if value["reset"].flag {
            let pending = messages.filter { $0.state != .sent }
            messages = incoming + pending
            hasMore = value["has_more"].flag
        } else { merge(incoming) }
        if wasLoaded && incoming.contains(where: { $0.senderID != meID && $0.seq > lastSeq }) {
            arrivals += 1; lastActivity = Date()
        }
        rev = value["rev"].int
        lastSeq = max(lastSeq, value["last_seq"].int)
        loaded = true
        save()
    }

    private func merge(_ incoming: [ChatMessage]) {
        var list = messages
        for message in incoming {
            if let index = list.firstIndex(where: { $0.id == message.id || (message.clientID != nil && $0.clientID == message.clientID) }) {
                list[index] = message
            } else {
                // Only messages newer than what we hold are added; edits to unloaded history are skipped.
                let oldest = list.first { $0.state == .sent }?.seq ?? 0
                if message.seq >= oldest || list.isEmpty { list.append(message) }
            }
        }
        messages = sorted(list)
    }

    private func sorted(_ list: [ChatMessage]) -> [ChatMessage] {
        list.sorted { a, b in
            let aPending = a.state == .sent ? 0 : 1, bPending = b.state == .sent ? 0 : 1
            if aPending != bPending { return aPending < bPending }
            if a.seq != b.seq { return a.seq < b.seq }
            return a.createdAt < b.createdAt
        }
    }

    func loadOlder() async {
        guard !loadingOlder, hasMore, let oldest = messages.first(where: { $0.state == .sent })?.seq else { return }
        loadingOlder = true
        defer { loadingOlder = false }
        do {
            let value = try await api.get(["view": "history", "id": channelID, "before": String(oldest)])
            let older = value["messages"].rows.map(ChatMessage.init).filter { m in !messages.contains { $0.id == m.id } }
            messages.insert(contentsOf: older, at: 0)
            hasMore = value["has_more"].flag
        } catch { notice = "تعذّر تحميل الرسائل الأقدم." }
    }

    /// Makes sure a message (a pin or a replied-to message) is loaded; false if it is gone.
    func ensureLoaded(_ seq: Int) async -> Bool {
        if messages.contains(where: { $0.seq == seq && $0.state == .sent }) { return true }
        do {
            let value = try await api.get(["view": "around", "id": channelID, "seq": String(seq)])
            let around = value["messages"].rows.map(ChatMessage.init)
            let pending = messages.filter { $0.state != .sent }
            let last = around.last?.seq ?? 0
            let newest = messages.filter { n in n.state == .sent && !around.contains { $0.id == n.id } && n.seq > last && last + 60 >= n.seq }
            messages = (around + newest).sorted { $0.seq < $1.seq } + pending
            hasMore = value["has_more"].flag
            rev = 0; poke()
            return around.contains { $0.seq == seq }
        } catch { return false }
    }

    func markRead(_ seq: Int) {
        guard seq > readSeq, seq != Int.max else { return }
        readSeq = seq
        ChannelHub.shared.markOpened(channelID)
        Task { try? await api.post("read", ["channel_id": .string(channelID), "seq": .number(Double(seq))]) }
    }

    private func replaceLocal(_ clientID: String, _ change: (inout ChatMessage) -> Void) {
        guard let index = messages.firstIndex(where: { $0.clientID == clientID && $0.state != .sent }) else { return }
        change(&messages[index])
    }

    func sendText(_ text: String, reply: ChatMessage?, announcement: Bool) {
        let clientID = UUID().uuidString
        messages.append(ChatMessage(local: clientID, kind: "TEXT", body: text, senderID: meID, reply: reply, announcement: announcement))
        var fields: [String: JSON] = ["channel_id": .string(channelID), "kind": .string("TEXT"), "body": .string(text),
                                      "client_id": .string(clientID), "announcement": .bool(announcement)]
        if let reply { fields["reply_to"] = .string(reply.id) }
        let api = self.api
        deliver(clientID) { try await api.post("send", fields) }
    }

    func sendPoll(question: String, options: [String], multiple: Bool, anonymous: Bool) {
        let clientID = UUID().uuidString
        let poll = ChatPoll(multiple: multiple, anonymous: anonymous, closed: false,
                            options: options.map { PollOption(text: $0, votes: 0, mine: false, voters: []) }, votersTotal: 0)
        messages.append(ChatMessage(local: clientID, kind: "POLL", body: question, senderID: meID, reply: nil, poll: poll))
        let fields: [String: JSON] = ["channel_id": .string(channelID), "kind": .string("POLL"), "client_id": .string(clientID),
                                      "poll": .object(["question": .string(question), "options": .array(options.map { .string($0) }),
                                                       "multiple": .bool(multiple), "anonymous": .bool(anonymous)])]
        let api = self.api
        deliver(clientID) { try await api.post("send", fields) }
    }

    /// Image, voice note or file: shown at once from the local copy, uploaded with progress, then sent.
    func sendMedia(kind: String, file: URL, name: String, mime: String, caption: String?, reply: ChatMessage?,
                   duration: Int = 0, width: Int = 0, height: Int = 0) {
        let clientID = UUID().uuidString
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let media = ChatMedia(key: "", name: name, mime: mime, size: size, duration: duration, width: width, height: height)
        messages.append(ChatMessage(local: clientID, kind: kind, body: caption, senderID: meID, reply: reply, media: media, file: file))
        let api = self.api, channelID = self.channelID
        deliver(clientID) { [weak self] in
            let uploaded = try await api.upload(channelID: channelID, kind: kind, file: file, name: name, mime: mime) { value in
                Task { @MainActor in self?.replaceLocal(clientID) { $0.progress = value } }
            }
            var fields: [String: JSON] = ["channel_id": .string(channelID), "kind": .string(kind), "client_id": .string(clientID),
                                          "media": .object(["key": uploaded["key"], "name": .string(name),
                                                            "mime": .string(uploaded["mime"].text.nonempty ?? mime),
                                                            "size": .number(Double(uploaded["size"].int > 0 ? uploaded["size"].int : size)),
                                                            "duration": .number(Double(duration)), "width": .number(Double(width)),
                                                            "height": .number(Double(height))])]
            if let caption, !caption.isEmpty { fields["body"] = .string(caption) }
            if let reply { fields["reply_to"] = .string(reply.id) }
            return try await api.post("send", fields)
        }
    }

    private func deliver(_ clientID: String, _ call: @escaping () async throws -> JSON) {
        retries[clientID] = call
        lastActivity = Date()
        Task {
            do {
                let value = try await call()
                var sent = ChatMessage(value["message"])
                if session.demo { sent = demoEcho(clientID) ?? sent }
                if let index = messages.firstIndex(where: { $0.clientID == clientID }) {
                    sent.localFile = messages[index].localFile
                    messages[index] = sent
                } else { messages.append(sent) }
                // A sync may have delivered the same message meanwhile: keep one copy.
                var seen = Set<String>()
                messages = messages.filter { seen.insert($0.id).inserted }
                retries[clientID] = nil
                readSeq = max(readSeq, sent.seq == Int.max ? readSeq : sent.seq)
                messages = sorted(messages)
                poke()
            } catch {
                let text = channelErrorText(error)
                replaceLocal(clientID) { $0.state = .failed; $0.error = text }
                notice = text
            }
        }
    }

    /// The fixtures cannot send: the local copy simply becomes «sent».
    private func demoEcho(_ clientID: String) -> ChatMessage? {
        guard var local = messages.first(where: { $0.clientID == clientID }) else { return nil }
        local.state = .sent; local.seq = (messages.filter { $0.state == .sent }.map(\.seq).max() ?? 0) + 1
        local.id = "demo-" + clientID
        return local
    }

    func retry(_ message: ChatMessage) {
        guard let clientID = message.clientID, let call = retries[clientID] else { return }
        replaceLocal(clientID) { $0.state = .sending; $0.error = nil; $0.progress = 0 }
        deliver(clientID, call)
    }

    func discard(_ message: ChatMessage) {
        if let clientID = message.clientID { retries[clientID] = nil }
        messages.removeAll { $0.listKey == message.listKey }
    }

    /// Runs a change and applies the returned message in place.
    func act(_ action: String, _ fields: [String: JSON], done: (() -> Void)? = nil) {
        lastActivity = Date()
        var body = fields
        body["channel_id"] = .string(channelID)
        let api = self.api
        Task {
            do {
                let value = try await api.post(action, body)
                if value["message"].exists {
                    let updated = ChatMessage(value["message"])
                    if let index = messages.firstIndex(where: { $0.id == updated.id }) { messages[index] = updated }
                }
                done?()
                poke()
            } catch { notice = channelErrorText(error) }
        }
    }

    /// An optimistic reaction: the chip changes at once and the server's answer settles it.
    func react(_ message: ChatMessage, emoji: String) {
        if let index = messages.firstIndex(where: { $0.id == message.id }) {
            let had = message.reactions.first { $0.mine }
            var next = message.reactions.map { reaction -> ChatReaction in
                var r = reaction
                if r.mine { r.count -= 1; r.mine = false }
                else if r.emoji == emoji { r.count += 1; r.mine = true }
                return r
            }
            if !next.contains(where: { $0.emoji == emoji }) && had?.emoji != emoji { next.append(ChatReaction(emoji: emoji, count: 1, mine: true)) }
            messages[index].reactions = next.filter { $0.count > 0 }
        }
        act("react", ["message_id": .string(message.id), "emoji": .string(emoji)])
    }

    func refreshMeta() { metaRev = 0; poke() }
    /// After a block or unblock: the server re-sends the latest page with the change applied.
    func reload() { rev = 0; metaRev = 0; poke() }

    func report(_ message: ChatMessage, reason: String, note: String) {
        act("report", ["message_id": .string(message.id), "reason": .string(reason), "note": .string(note)]) { [weak self] in
            self?.notice = "وصل بلاغك إلى مشرفي القناة، وسيراجعونه خلال 24 ساعة."
        }
    }

    func setBlocked(_ userID: String, name: String, _ blocked: Bool) {
        let api = self.api
        Task {
            do {
                try await api.setBlocked(userID, blocked)
                notice = blocked ? "حُظر " + name : "أُلغي حظر " + name
                reload()
            } catch { notice = channelErrorText(error) }
        }
    }
}

// MARK: - Reports and blocks (App Store 1.2)

/// What a member may report a message for (keys match REPORT_REASONS on the server).
let channelReportReasons: [(key: String, label: String)] = [
    ("offensive", "محتوى مسيء"), ("harassment", "إساءة أو تنمّر"), ("spam", "إزعاج أو إعلان"),
    ("inappropriate", "محتوى غير لائق"), ("other", "سبب آخر"),
]

struct ReportReason: Equatable { let label: String, note: String?, reporter: String }
struct ChannelReport: Identifiable, Equatable {
    let message: ChatMessage, count: Int, reasons: [ReportReason]
    var id: String { message.id }
    init(_ j: JSON) {
        message = ChatMessage(j["message"]); count = j["count"].int
        reasons = j["reasons"].rows.map { ReportReason(label: $0["label"].text, note: $0["note"].optionalText, reporter: $0["reporter"].text) }
    }
}
struct BlockedPerson: Identifiable, Equatable { let id: String, name: String }

/// Who this phone's user blocked, so a channel banner from them is dropped in the app (the server keeps the real list).
enum BlockedSenders {
    private static let key = "channel_blocked_senders"
    static var all: Set<String> { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
    static func save(_ ids: Set<String>) { UserDefaults.standard.set(Array(ids), forKey: key) }
    static func update(_ id: String, blocked: Bool) { var set = all; if blocked { set.insert(id) } else { set.remove(id) }; save(set) }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

extension ChannelAPI {
    func reports(_ channelID: String) async throws -> [ChannelReport] {
        try await get(["view": "reports", "id": channelID])["reports"].rows.map(ChannelReport.init)
    }
    func blocks() async throws -> [BlockedPerson] {
        let list = try await get(["view": "blocks"])["blocks"].rows.map { BlockedPerson(id: $0.id, name: $0["name"].text) }
        BlockedSenders.save(Set(list.map(\.id)))
        return list
    }
    func setBlocked(_ userID: String, _ blocked: Bool) async throws {
        try await post("block", ["user_id": .string(userID), "blocked": .bool(blocked)])
        BlockedSenders.update(userID, blocked: blocked)
    }
}
