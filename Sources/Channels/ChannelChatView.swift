import SwiftUI
import AVFoundation
import PhotosUI
import UniformTypeIdentifiers
import QuickLook

// MARK: - Media loading

/// Channel media is served only to signed-in members, so images and voice notes
/// are fetched with the session token and kept in memory for the session.
@MainActor final class ChannelMedia {
    static let shared = ChannelMedia()
    private let images = NSCache<NSString, UIImage>()
    private var data: [String: Data] = [:]
    func image(_ key: String, session: Session) async -> UIImage? {
        if let cached = images.object(forKey: key as NSString) { return cached }
        guard !session.demo, let bytes = try? await session.api.download(ChannelAPI.mediaPath(key)), let image = UIImage(data: bytes) else { return nil }
        images.setObject(image, forKey: key as NSString)
        return image
    }
    func bytes(_ key: String, session: Session) async throws -> Data {
        if let cached = data[key] { return cached }
        let bytes = try await session.api.download(ChannelAPI.mediaPath(key))
        if bytes.count < 4_000_000 { data[key] = bytes }
        return bytes
    }
    /// Saves an attachment under its own name, ready for Quick Look or sharing.
    func file(_ media: ChatMedia, session: Session) async throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("channel-files", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let fallback = media.key.split(separator: "/").last.map(String.init) ?? "file"
        let name = (media.name ?? fallback).replacingOccurrences(of: "/", with: "_")
        let target = folder.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: target.path) { return target }
        let bytes = try await session.api.download(ChannelAPI.mediaPath(media.key))
        try bytes.write(to: target, options: .atomic)
        return target
    }
}

/// Plays one voice note at a time across the chat.
@MainActor final class VoicePlayback: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var current: String?
    @Published private(set) var playing = false
    @Published private(set) var progress: Double = 0
    @Published private(set) var loading: String?
    @Published private(set) var failed: String?
    private var player: AVAudioPlayer?
    private var timer: Timer?
    func toggle(_ message: ChatMessage, session: Session) {
        if current == message.id, let player {
            if player.isPlaying { player.pause(); playing = false } else { player.play(); playing = true }
            return
        }
        stop()
        current = message.id; loading = message.id; failed = nil
        Task {
            do {
                let bytes: Data
                if let file = message.localFile { bytes = try Data(contentsOf: file) }
                else { bytes = try await ChannelMedia.shared.bytes(message.media?.key ?? "", session: session) }
                guard current == message.id else { return }
                try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
                try AVAudioSession.sharedInstance().setActive(true)
                let audio = try AVAudioPlayer(data: bytes)
                audio.delegate = self
                player = audio; loading = nil
                audio.play(); playing = true
                timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                    Task { @MainActor in
                        guard let self, let player = self.player, player.duration > 0 else { return }
                        self.progress = player.currentTime / player.duration
                    }
                }
            } catch {
                loading = nil; failed = message.id; current = nil
            }
        }
    }
    func stop() {
        player?.stop(); player = nil; timer?.invalidate(); timer = nil
        playing = false; progress = 0; current = nil; loading = nil
    }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.stop() }
    }
}

/// An image from the channel (or the local copy while it uploads).
struct ChannelImage: View {
    @EnvironmentObject private var session: Session
    let media: ChatMedia
    var local: URL?
    @State private var image: UIImage?
    var body: some View {
        let ratio = media.width > 0 && media.height > 0 ? CGFloat(media.width) / CGFloat(media.height) : 4.0 / 3.0
        ZStack {
            Rectangle().fill(Palette.indigoSoft)
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else { ErteqaaLoader(size: 34) }
        }
        .aspectRatio(min(max(ratio, 0.6), 1.8), contentMode: .fit)
        .frame(maxWidth: 260)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .task(id: media.key + (local?.path ?? "")) {
            if let local, let loaded = UIImage(contentsOfFile: local.path) { image = loaded; return }
            guard !media.key.isEmpty else { return }
            image = await ChannelMedia.shared.image(media.key, session: session)
        }
    }
}

// MARK: - The chat

private enum ChatRow: Identifiable {
    case day(String), unread, message(ChatMessage, first: Bool, last: Bool)
    var id: String {
        switch self {
        case .day(let label): return "day-" + label
        case .unread: return "unread"
        case .message(let m, _, _): return m.listKey
        }
    }
}

struct ChannelChatScreen: View {
    @EnvironmentObject private var session: Session
    @ObservedObject var store: ChatStore
    @StateObject private var voice = VoicePlayback()
    @StateObject private var recorder = AudioRecorder()
    @Environment(\.scenePhase) private var scenePhase
    @State private var draft = ""
    @State private var replyTo: ChatMessage?
    @State private var announce = false
    @State private var atBottom = true
    @State private var unseen = 0
    @State private var acting: ChatMessage?
    @State private var editing: ChatMessage?
    @State private var readersOf: ChatMessage?
    @State private var votersOf: ChatMessage?
    @State private var restricting: ChatMessage?
    @State private var reporting: ChatMessage?
    @State private var viewing: ViewedImage?
    @State private var preview: URL?
    @State private var highlight: String?
    @State private var pickingPhoto = false
    @State private var photo: PhotosPickerItem?
    @State private var pickingFile = false
    @State private var composingPoll = false
    @State private var attaching = false
    @State private var cooldownUntil = Date.distantPast
    @State private var now = Date()
    @State private var didPosition = false
    @FocusState private var typing: Bool
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            if let pin = store.meta?.pins.first { PinnedBar(pin: pin, tone: store.meta?.tone ?? Palette.brand) { jump(to: pin.seq) } }
            messageList
            composer
        }
        .background(Palette.canvas)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            store.start()
            ChannelHub.shared.visibleChannel = store.channelID
            ChannelHub.shared.markOpened(store.channelID)
        }
        .onDisappear {
            store.stop(); voice.stop()
            if ChannelHub.shared.visibleChannel == store.channelID { ChannelHub.shared.visibleChannel = nil }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { store.poke() } }
        .onReceive(clock) { now = $0 }
        .sheet(item: $acting) { message in
            MessageActionsSheet(store: store, message: message, mine: message.senderID == session.userID,
                                reply: { replyTo = message; typing = true }, edit: { editing = message },
                                readers: { readersOf = message }, voters: { votersOf = message }, restrict: { restricting = message },
                                report: { reporting = message })
                .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
        .sheet(item: $editing) { message in EditMessageSheet(store: store, message: message).presentationDetents([.medium]) }
        .sheet(item: $readersOf) { message in
            ReadersSheet(channelID: store.channelID, message: message).environmentObject(session).presentationDetents([.medium, .large])
        }
        .sheet(item: $votersOf) { message in VotersSheet(message: message).presentationDetents([.medium, .large]) }
        .sheet(item: $restricting) { message in
            RestrictSheet(store: store, userID: message.senderID, name: message.senderName).presentationDetents([.medium, .large])
        }
        .sheet(item: $reporting) { message in
            ReportMessageSheet(name: message.senderName) { reason, note in store.report(message, reason: reason, note: note) }
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $composingPoll) { PollComposerSheet { q, options, multiple, anonymous in
            store.sendPoll(question: q, options: options, multiple: multiple, anonymous: anonymous)
        } }
        .fullScreenCover(item: $viewing) { item in ImageViewer(image: item.image) }
        .quickLookPreview($preview)
        .photosPicker(isPresented: $pickingPhoto, selection: $photo, matching: .images)
        .onChange(of: photo) { _, item in if let item { sendPhoto(item) } }
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.item]) { result in
            if case .success(let url) = result { sendFile(url) }
        }
        .confirmationDialog("إرفاق", isPresented: $attaching, titleVisibility: .hidden) {
            if store.meta?.can.media == true {
                Button("صورة من الصور") { pickingPhoto = true }
                Button("ملف") { pickingFile = true }
            }
            if store.meta?.can.poll == true { Button("تصويت") { composingPoll = true } }
            Button("إلغاء", role: .cancel) {}
        }
        .overlay(alignment: .bottom) {
            if let notice = store.notice {
                Text(notice).font(Palette.font(14, bold: true)).foregroundStyle(.white).multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.vertical, 12).background(Palette.night.opacity(0.94), in: RoundedRectangle(cornerRadius: 16))
                    .padding(.bottom, 90).padding(.horizontal, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task { try? await Task.sleep(nanoseconds: 3_000_000_000); withAnimation { store.notice = nil } }
            }
        }
        .animation(.easeOut(duration: 0.2), value: store.notice)
    }

    // MARK: Header

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            NavigationLink(value: ChannelRoute.info(store.channelID)) {
                HStack(spacing: 10) {
                    ChannelAvatar(name: store.meta?.name ?? "…", tone: store.meta?.tone ?? Palette.brand, size: 36, archived: store.meta?.archived == true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(store.meta?.name ?? "القناة").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink).lineLimit(1)
                        Text(subtitle).font(Palette.font(12)).foregroundStyle(store.offline ? Color(hex: 0xB7791F) : Palette.muted).lineLimit(1)
                    }
                }
            }.buttonStyle(.plain).accessibilityIdentifier("chat.header")
        }
        ToolbarItem(placement: .topBarTrailing) {
            NavigationLink(value: ChannelRoute.search(store.channelID)) { Image(systemName: "magnifyingglass") }.accessibilityLabel("بحث في القناة")
        }
    }
    private var subtitle: String {
        if store.offline { return "بانتظار الاتصال…" }
        guard let meta = store.meta else { return "جارٍ التحميل…" }
        return "\(memberCount(meta.memberCount)) · \(meta.scopeLabel)"
    }

    // MARK: Messages

    private var rows: [ChatRow] {
        var result: [ChatRow] = []
        var lastDay = ""
        let list = store.messages
        for (index, message) in list.enumerated() {
            let day = dayLabel(message.createdAt)
            if day != lastDay { result.append(.day(day)); lastDay = day }
            if message.seq == store.firstUnreadSeq && message.state == .sent { result.append(.unread) }
            let previous = index > 0 ? list[index - 1] : nil
            let next = index + 1 < list.count ? list[index + 1] : nil
            let first = previous == nil || previous!.senderID != message.senderID || dayLabel(previous!.createdAt) != day
                || message.createdAt - previous!.createdAt > 600 || message.announcement || previous!.announcement
            let last = next == nil || next!.senderID != message.senderID || dayLabel(next!.createdAt) != day
                || next!.createdAt - message.createdAt > 600 || message.announcement || next!.announcement
            result.append(.message(message, first: first, last: last))
        }
        return result
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 3) {
                    if store.hasMore && store.loaded {
                        ErteqaaLoader(size: 26).padding(12).onAppear { Task { await store.loadOlder() } }
                    }
                    if store.loaded && store.messages.isEmpty { ChatWelcome(meta: store.meta).padding(.top, 40) }
                    if !store.loaded { BrandLoading(text: "لحظة…").padding(.top, 60) }
                    ForEach(rows) { row in rowView(row).id(row.id) }
                    Color.clear.frame(height: 4).id("bottom")
                        .onAppear { atBottom = true; unseen = 0 }
                        .onDisappear { atBottom = false }
                }.padding(.horizontal, 10).padding(.vertical, 8)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .background { ChatBackdrop() }
            .overlay(alignment: .bottomLeading) {
                if !atBottom {
                    Button { withAnimation { proxy.scrollTo("bottom", anchor: .bottom) } } label: {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: "chevron.down").font(.system(size: 17, weight: .bold)).foregroundStyle(Palette.brand)
                                .frame(width: 46, height: 46).background(Palette.paper, in: Circle()).shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                            if unseen > 0 {
                                Text("\(unseen)").font(Palette.font(11, bold: true)).foregroundStyle(.white)
                                    .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20).background(Palette.greenFill, in: Capsule()).offset(x: 6, y: -6)
                            }
                        }
                    }.padding(14).accessibilityLabel("إلى آخر الرسائل")
                }
            }
            .onChange(of: store.loaded) { _, _ in position(proxy) }
            .onAppear { position(proxy) }
            .onChange(of: store.messages.count) { old, new in
                guard new > old else { return }
                let lastMine = store.messages.last?.senderID == session.userID
                if atBottom || lastMine { withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo("bottom", anchor: .bottom) } }
            }
            .onChange(of: store.arrivals) { _, _ in if !atBottom { unseen += 1 } }
            .onChange(of: store.jumpRequest) { _, seq in
                guard let seq else { return }
                store.jumpRequest = nil
                Task {
                    guard await store.ensureLoaded(seq), let target = store.messages.first(where: { $0.seq == seq }) else {
                        store.notice = "الرسالة لم تعد موجودة."; return
                    }
                    try? await Task.sleep(nanoseconds: 150_000_000)
                    withAnimation { proxy.scrollTo(target.listKey, anchor: .center) }
                    highlight = target.listKey
                    try? await Task.sleep(nanoseconds: 1_600_000_000)
                    withAnimation { highlight = nil }
                }
            }
        }
    }

    /// Opens on the first unread message, otherwise at the newest.
    private func position(_ proxy: ScrollViewProxy) {
        guard store.loaded, !didPosition else { return }
        didPosition = true
        DispatchQueue.main.async {
            if store.firstUnreadSeq != Int.max { proxy.scrollTo("unread", anchor: .top) }
            else { proxy.scrollTo("bottom", anchor: .bottom) }
        }
    }

    private func jump(to seq: Int) { store.jumpRequest = seq }

    @ViewBuilder private func rowView(_ row: ChatRow) -> some View {
        switch row {
        case .day(let label):
            Text(label).font(Palette.font(12, bold: true)).foregroundStyle(Palette.muted)
                .padding(.horizontal, 14).padding(.vertical, 5).background(Palette.paper.opacity(0.92), in: Capsule())
                .frame(maxWidth: .infinity).padding(.vertical, 8)
        case .unread:
            HStack(spacing: 10) {
                Rectangle().fill(Palette.green.opacity(0.5)).frame(height: 1)
                Text("رسائل جديدة").font(Palette.font(12, bold: true)).foregroundStyle(Palette.greenDeep)
                Rectangle().fill(Palette.green.opacity(0.5)).frame(height: 1)
            }.padding(.vertical, 8).padding(.horizontal, 20)
        case .message(let message, let first, let last):
            MessageRow(message: message, mine: message.senderID == session.userID, first: first, last: last,
                       highlighted: highlight == message.listKey, can: store.meta?.can ?? ChannelPerms(),
                       voice: voice, store: store,
                       onLongPress: { acting = message },
                       onReply: { if store.meta?.can.reply == true && message.state == .sent && !message.deleted { replyTo = message; typing = true } },
                       onJump: { seq in jump(to: seq) },
                       onImage: { image in viewing = ViewedImage(image: image) },
                       onFile: { open(message) })
                .onAppear { if message.state == .sent && message.seq > store.readSeq { store.markRead(message.seq) } }
        }
    }

    private func open(_ message: ChatMessage) {
        guard let media = message.media else { return }
        if let local = message.localFile { preview = local; return }
        Task {
            do { preview = try await ChannelMedia.shared.file(media, session: session) }
            catch { store.notice = "تعذّر تنزيل الملف." }
        }
    }

    // MARK: Composer

    private var blockedReason: String? {
        guard let meta = store.meta else { return nil }
        if meta.archived { return "هذه القناة مؤرشفة للقراءة فقط." }
        if meta.restrictedUntil > now.timeIntervalSince1970 {
            let until = Date(timeIntervalSince1970: meta.restrictedUntil)
            let text = until.timeIntervalSinceNow > 3 * 365 * 86400 ? "أوقف المشرف مشاركتك في هذه القناة." :
                "أوقف المشرف مشاركتك حتى " + until.formatted(.dateTime.locale(Locale(identifier: "ar-u-nu-latn")).day().month().hour().minute())
            return text + (meta.restrictedReason.map { "\nالسبب: " + $0 } ?? "")
        }
        if !meta.can.send { return "القناة للإعلانات فقط؛ يكتب فيها المشرفون." }
        return nil
    }
    private var cooldown: Int {
        let local = Int(cooldownUntil.timeIntervalSince(now).rounded(.up))
        return max(0, local)
    }

    @ViewBuilder private var composer: some View {
        if let reason = blockedReason {
            Label(reason, systemImage: "lock").font(Palette.font(14)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(16).background(Palette.paper)
        } else {
            VStack(spacing: 0) {
                if let replyTo {
                    HStack(spacing: 10) {
                        Rectangle().fill(Palette.brand).frame(width: 3)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("ردًا على " + replyTo.senderName).font(Palette.font(13, bold: true)).foregroundStyle(Palette.brand)
                            Text(channelPreview(replyTo)).font(Palette.font(13)).foregroundStyle(Palette.muted).lineLimit(1)
                        }
                        Spacer()
                        Button { self.replyTo = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted) }
                            .accessibilityLabel("إلغاء الرد")
                    }.frame(height: 44).padding(.horizontal, 14).background(Palette.paper)
                }
                if recorder.recording || recorder.file != nil { recordingBar } else { inputBar }
            }
            .background(Palette.paper.shadow(.drop(color: .black.opacity(0.06), radius: 6, y: -2)))
        }
    }

    private var inputBar: some View {
        let can = store.meta?.can ?? ChannelPerms()
        let empty = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(alignment: .bottom, spacing: 8) {
            if can.media || can.poll {
                Button { attaching = true } label: {
                    Image(systemName: "plus.circle").font(.system(size: 26)).foregroundStyle(Palette.muted).frame(width: 44, height: 44)
                }.accessibilityLabel("إرفاق").accessibilityIdentifier("chat.attach")
            }
            HStack(alignment: .bottom, spacing: 6) {
                TextField("اكتب رسالة…", text: $draft, axis: .vertical)
                    .font(Palette.font(16)).lineLimit(1...6).focused($typing)
                    .padding(.vertical, 11).accessibilityIdentifier("chat.input")
                if can.announce {
                    Button { announce.toggle() } label: {
                        Image(systemName: announce ? "megaphone.fill" : "megaphone").font(.system(size: 17))
                            .foregroundStyle(announce ? Palette.greenDeep : Palette.muted).frame(width: 36, height: 42)
                    }.accessibilityLabel(announce ? "إلغاء الإعلان" : "إرسال كإعلان")
                }
            }
            .padding(.horizontal, 14)
            .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(announce ? Palette.green : Palette.sand))
            if cooldown > 0 {
                Text("\(cooldown)").font(Palette.font(15, bold: true)).foregroundStyle(Palette.muted)
                    .frame(width: 48, height: 48).background(Palette.sand, in: Circle()).accessibilityLabel("انتظر \(cooldown) ثانية")
            } else if empty && can.voice {
                Button { Task { await recorder.start(); if let error = recorder.error { store.notice = error } } } label: {
                    Image(systemName: "mic.fill").font(.system(size: 19)).foregroundStyle(.white)
                        .frame(width: 48, height: 48).background(ChannelPalette.gradient(Palette.brand), in: Circle())
                }.accessibilityLabel("تسجيل رسالة صوتية").accessibilityIdentifier("chat.mic")
            } else {
                Button(action: sendText) {
                    Image(systemName: "paperplane.fill").font(.system(size: 18)).foregroundStyle(.white).scaleEffect(x: -1)
                        .frame(width: 48, height: 48).background(empty ? AnyShapeStyle(Palette.sand) : AnyShapeStyle(ChannelPalette.gradient(Palette.brand)), in: Circle())
                }.disabled(empty).accessibilityLabel("إرسال").accessibilityIdentifier("chat.send")
            }
        }.padding(.horizontal, 10).padding(.vertical, 8)
    }

    private var recordingBar: some View {
        HStack(spacing: 12) {
            Button { recorder.discard() } label: {
                Image(systemName: "trash").font(.system(size: 18)).foregroundStyle(Palette.danger).frame(width: 44, height: 44)
            }.accessibilityLabel("حذف التسجيل")
            Circle().fill(recorder.recording ? Palette.danger : Palette.muted).frame(width: 10, height: 10)
                .opacity(recorder.recording && Int(now.timeIntervalSince1970) % 2 == 0 ? 0.35 : 1)
            Text(clockText(recorder.elapsed)).font(Palette.font(16, bold: true)).monospacedDigit().foregroundStyle(Palette.ink)
            Text(recorder.recording ? "جارٍ التسجيل…" : "جاهز للإرسال").font(Palette.font(14)).foregroundStyle(Palette.muted)
            Spacer()
            if recorder.recording {
                Button { recorder.stop() } label: {
                    Image(systemName: "stop.fill").foregroundStyle(Palette.brand).frame(width: 44, height: 44).background(Palette.indigoSoft, in: Circle())
                }.accessibilityLabel("إيقاف")
            }
            Button(action: sendVoice) {
                Image(systemName: "paperplane.fill").font(.system(size: 18)).foregroundStyle(.white).scaleEffect(x: -1)
                    .frame(width: 48, height: 48).background(ChannelPalette.gradient(Palette.brand), in: Circle())
            }.accessibilityLabel("إرسال التسجيل")
        }.padding(.horizontal, 12).padding(.vertical, 8)
    }

    private func startCooldown() {
        guard let meta = store.meta, !meta.isStaff, meta.settings.slowMode > 0 else { return }
        cooldownUntil = Date().addingTimeInterval(TimeInterval(meta.settings.slowMode))
    }

    private func sendText() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        store.sendText(text, reply: replyTo, announcement: announce)
        draft = ""; replyTo = nil; announce = false
        startCooldown()
    }

    private func sendVoice() {
        if recorder.recording { recorder.stop() }
        guard let file = recorder.file else { return }
        let seconds = Int(recorder.elapsed.rounded())
        guard seconds >= 1 else { recorder.discard(); store.notice = "التسجيل قصير جدًا."; return }
        // Keep the file: the recorder forgets it without deleting.
        let kept = FileManager.default.temporaryDirectory.appendingPathComponent("voice-" + UUID().uuidString + ".m4a")
        try? FileManager.default.moveItem(at: file, to: kept)
        recorder.file = nil; recorder.elapsed = 0
        store.sendMedia(kind: "VOICE", file: kept, name: "voice.m4a", mime: "audio/mp4", caption: nil, reply: replyTo, duration: seconds)
        replyTo = nil
        startCooldown()
    }

    private func sendPhoto(_ item: PhotosPickerItem) {
        photo = nil
        let reply = replyTo
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self), let source = UIImage(data: data) else {
                store.notice = "تعذّر فتح الصورة."; return
            }
            let longest = max(source.size.width, source.size.height)
            let scale = min(1, 1600 / max(longest, 1))
            let size = CGSize(width: (source.size.width * scale).rounded(), height: (source.size.height * scale).rounded())
            let format = UIGraphicsImageRendererFormat(); format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in source.draw(in: CGRect(origin: .zero, size: size)) }
            guard let jpeg = image.jpegData(compressionQuality: 0.82) else { return }
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
            do { try jpeg.write(to: file) } catch { store.notice = "تعذّر تجهيز الصورة."; return }
            store.sendMedia(kind: "IMAGE", file: file, name: "photo.jpg", mime: "image/jpeg", caption: nil, reply: reply,
                            width: Int(size.width), height: Int(size.height))
            replyTo = nil
            startCooldown()
        }
    }

    private func sendFile(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
        do { try FileManager.default.copyItem(at: url, to: target) } catch { store.notice = "تعذّر قراءة الملف."; return }
        let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        store.sendMedia(kind: "FILE", file: target, name: url.lastPathComponent, mime: mime, caption: nil, reply: replyTo)
        replyTo = nil
        startCooldown()
    }
}

struct ViewedImage: Identifiable { let id = UUID(); let image: UIImage }

func clockText(_ seconds: TimeInterval) -> String {
    let total = max(0, Int(seconds.rounded()))
    return String(format: "%d:%02d", total / 60, total % 60)
}

private func dayLabel(_ seconds: Double) -> String {
    let date = Date(timeIntervalSince1970: seconds)
    let calendar = Calendar.current
    if calendar.isDateInToday(date) { return "اليوم" }
    if calendar.isDateInYesterday(date) { return "أمس" }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "ar-u-nu-latn")
    formatter.dateFormat = calendar.isDate(date, equalTo: Date(), toGranularity: .year) ? "EEEE d MMMM" : "d MMMM y"
    return formatter.string(from: date)
}

private func bubbleTime(_ seconds: Double) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "ar-u-nu-latn")
    formatter.dateFormat = "h:mm a"
    return formatter.string(from: Date(timeIntervalSince1970: seconds))
}

/// The faint star lattice behind the conversation.
private struct ChatBackdrop: View {
    var body: some View {
        ZStack { Palette.wall; IslamicLattice(cell: 64, opacity: 0.06, fadeTo: 4) }.ignoresSafeArea()
    }
}

private struct ChatWelcome: View {
    let meta: ChannelMeta?
    var body: some View {
        VStack(spacing: 10) {
            ChannelAvatar(name: meta?.name ?? "قناة", tone: meta?.tone ?? Palette.brand, size: 72)
            Text(meta?.name ?? "").font(Palette.font(18, bold: true)).foregroundStyle(Palette.ink)
            Text(meta?.description ?? "أول رسالة هنا تبدأ الحديث.").font(Palette.font(14)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
        }.padding(24).frame(maxWidth: 320).background(Palette.paper.opacity(0.95), in: RoundedRectangle(cornerRadius: 26)).frame(maxWidth: .infinity)
    }
}

private struct PinnedBar: View {
    let pin: ChannelPin
    let tone: Color
    let tap: () -> Void
    var body: some View {
        Button(action: tap) {
            HStack(spacing: 10) {
                Rectangle().fill(tone).frame(width: 3, height: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text("رسالة مثبتة").font(Palette.font(13, bold: true)).foregroundStyle(tone)
                    Text(pin.preview).font(Palette.font(14)).foregroundStyle(Palette.ink).lineLimit(1)
                }
                Spacer()
                Image(systemName: "pin").foregroundStyle(tone)
            }.padding(.horizontal, 16).padding(.vertical, 8).background(Palette.paper)
        }.buttonStyle(.plain).accessibilityIdentifier("chat.pinned")
    }
}

// MARK: - One message

private struct MessageRow: View {
    @EnvironmentObject private var session: Session
    let message: ChatMessage
    let mine: Bool
    let first: Bool
    let last: Bool
    let highlighted: Bool
    let can: ChannelPerms
    @ObservedObject var voice: VoicePlayback
    @ObservedObject var store: ChatStore
    let onLongPress: () -> Void
    let onReply: () -> Void
    let onJump: (Int) -> Void
    let onImage: (UIImage) -> Void
    let onFile: () -> Void
    @State private var drag: CGFloat = 0

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            if mine { Spacer(minLength: 52) }
            else {
                Group {
                    if last {
                        Text(initials(message.senderName)).font(Palette.font(13, bold: true)).foregroundStyle(ChannelPalette.sender(message.senderID))
                            .frame(width: 34, height: 34).background(ChannelPalette.sender(message.senderID).opacity(0.14), in: Circle())
                    } else { Color.clear.frame(width: 34, height: 1) }
                }
            }
            bubble
            if !mine { Spacer(minLength: 40) }
        }
        .padding(.top, first ? 6 : 0)
        .background(highlighted ? Palette.brand.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 14))
        .overlay(alignment: .center) {
            if abs(drag) > 8 {
                Image(systemName: "arrowshape.turn.up.left.fill").foregroundStyle(Palette.brand)
                    .opacity(min(1, Double(abs(drag)) / 60))
                    .frame(maxWidth: .infinity, alignment: mine ? .leading : .trailing).padding(.horizontal, 12)
            }
        }
    }

    private func initials(_ name: String) -> String {
        let parts = name.split(separator: " ").filter { !["أ.", "د.", "الشيخ"].contains(String($0)) }
        return parts.prefix(2).compactMap { $0.first.map(String.init) }.joined()
    }

    private var ink: Color { mine && !message.announcement ? .white : Palette.ink }
    private var subtle: Color { mine && !message.announcement ? .white.opacity(0.75) : Palette.muted }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 6) {
            if message.announcement {
                Label("إعلان", systemImage: "megaphone.fill").font(Palette.font(12, bold: true)).foregroundStyle(Palette.greenDeep)
            }
            if !mine && (first || message.announcement) {
                HStack(spacing: 6) {
                    Text(message.senderName).font(Palette.font(14, bold: true)).foregroundStyle(ChannelPalette.sender(message.senderID)).lineLimit(1)
                    if let badge = message.badge {
                        Text(badge).font(Palette.font(11, bold: true)).foregroundStyle(Palette.greenDeep)
                            .padding(.horizontal, 8).padding(.vertical, 2).background(Palette.greenSoft, in: Capsule())
                    }
                }
            }
            if let reply = message.reply, !message.deleted {
                Button { onJump(reply.seq) } label: {
                    HStack(spacing: 8) {
                        Rectangle().fill(mine ? .white : Palette.green).frame(width: 3)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(reply.senderID == session.userID ? "أنا" : (reply.senderName ?? "")).font(Palette.font(13, bold: true))
                                .foregroundStyle(mine ? .white : Palette.greenDeep)
                            Text(reply.preview).font(Palette.font(13)).foregroundStyle(subtle).lineLimit(2)
                        }
                        Spacer(minLength: 0)
                    }.padding(8).background((mine ? Color.white.opacity(0.14) : Palette.greenSoft), in: RoundedRectangle(cornerRadius: 10))
                }.buttonStyle(.plain)
            }
            content
            if !message.reactions.isEmpty { reactions }
            footer
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(bubbleBackground)
        .overlay { if message.announcement { RoundedRectangle(cornerRadius: 20).stroke(Palette.green.opacity(0.6), lineWidth: 1.5) } }
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .offset(x: drag)
        .onLongPressGesture(minimumDuration: 0.35) {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            onLongPress()
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 24)
                .onChanged { value in
                    guard abs(value.translation.width) > abs(value.translation.height) * 1.6 else { return }
                    drag = max(-70, min(70, value.translation.width))
                }
                .onEnded { _ in
                    if abs(drag) >= 56 { UIImpactFeedbackGenerator(style: .light).impactOccurred(); onReply() }
                    withAnimation(.spring(response: 0.3)) { drag = 0 }
                }
        )
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "خيارات الرسالة", onLongPress)
        .accessibilityAction(named: "رد", onReply)
    }

    @ViewBuilder private var bubbleBackground: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: !mine && last ? 6 : 20,
                                           bottomTrailingRadius: mine && last ? 6 : 20, topTrailingRadius: 20)
        if message.announcement {
            shape.fill(LinearGradient(colors: [Palette.greenSoft, Palette.paper], startPoint: .top, endPoint: .bottom))
        } else if mine {
            shape.fill(LinearGradient(colors: [Color(hex: 0x6656D3), Palette.brand], startPoint: .topLeading, endPoint: .bottomTrailing))
        } else {
            shape.fill(Palette.paper).shadow(color: .black.opacity(0.04), radius: 2, y: 1)
        }
    }

    @ViewBuilder private var content: some View {
        if message.deleted {
            Label(message.blocked ? "رسالة من شخص حظرته" : "حُذفت هذه الرسالة", systemImage: message.blocked ? "hand.raised.slash" : "nosign").font(Palette.font(14)).italic().foregroundStyle(subtle)
        } else {
            switch message.kind {
            case "IMAGE":
                if let media = message.media {
                    ChannelImage(media: media, local: message.localFile)
                        .overlay { if message.state == .sending { UploadRing(progress: message.progress) } }
                        .onTapGesture { Task { await showImage(media) } }
                }
                if let body = message.body { linked(body) }
            case "VOICE": voiceNote
            case "FILE": fileCard
            case "POLL": pollCard
            default: if let body = message.body { linked(body) }
            }
        }
    }

    private func showImage(_ media: ChatMedia) async {
        if let local = message.localFile, let image = UIImage(contentsOfFile: local.path) { onImage(image); return }
        if let image = await ChannelMedia.shared.image(media.key, session: session) { onImage(image) }
    }

    private func linked(_ text: String) -> some View {
        var attributed = AttributedString(text)
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
            let ns = text as NSString
            for match in detector.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                guard let url = match.url, let range = Range(match.range, in: text),
                      let lower = AttributedString.Index(range.lowerBound, within: attributed),
                      let upper = AttributedString.Index(range.upperBound, within: attributed) else { continue }
                attributed[lower..<upper].link = url
                attributed[lower..<upper].foregroundColor = mine && !message.announcement ? Color(hex: 0xD7F2C8) : Palette.brand
                attributed[lower..<upper].underlineStyle = .single
            }
        }
        // No text selection: a long press opens the message actions (copy is there).
        return Text(attributed).font(Palette.font(16)).foregroundStyle(ink).fixedSize(horizontal: false, vertical: true)
    }

    private var voiceNote: some View {
        let active = voice.current == message.id
        let progress = active ? voice.progress : 0
        let bars = waveform(message.id)
        return HStack(spacing: 10) {
            Button { voice.toggle(message, session: session) } label: {
                ZStack {
                    Circle().fill(mine ? Color.white : Palette.brand).frame(width: 46, height: 46)
                    if voice.loading == message.id { ErteqaaLoader(size: 22, color: mine ? Palette.brand : .white, accent: mine ? Palette.green : .white.opacity(0.75)) }
                    else {
                        Image(systemName: active && voice.playing ? "pause.fill" : "play.fill").font(.system(size: 18))
                            .foregroundStyle(mine ? Palette.brand : .white)
                    }
                }
            }.buttonStyle(.plain).accessibilityLabel(active && voice.playing ? "إيقاف مؤقت" : "تشغيل الرسالة الصوتية")
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 2) {
                    ForEach(bars.indices, id: \.self) { index in
                        let done = Double(index) / Double(bars.count) < progress
                        Capsule().fill(done ? (mine ? Color.white : Palette.brand) : (mine ? Color.white.opacity(0.45) : Palette.brand.opacity(0.3)))
                            .frame(width: 3, height: 6 + bars[index] * 22)
                    }
                }.frame(height: 30)
                HStack(spacing: 6) {
                    Text(clockText(Double(message.media?.duration ?? 0))).font(Palette.font(12)).monospacedDigit().foregroundStyle(subtle)
                    if voice.failed == message.id { Text("تعذّر التشغيل").font(Palette.font(11)).foregroundStyle(mine ? Color(hex: 0xFFC9C9) : Palette.danger) }
                    if message.state == .sending { Text("\(Int(message.progress * 100))%").font(Palette.font(11)).foregroundStyle(subtle) }
                }
            }
        }.frame(minWidth: 200)
    }

    private func waveform(_ seed: String) -> [CGFloat] {
        var value = seed.unicodeScalars.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1.value)) &* 1099511628211 }
        return (0..<28).map { _ in
            value = value &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((value >> 33) % 100) / 100
        }
    }

    private var fileCard: some View {
        let media = message.media
        let ext = ((media?.name ?? "") as NSString).pathExtension.uppercased()
        let tone = ["XLS", "XLSX", "CSV"].contains(ext) ? Palette.greenDeep : Palette.brand
        return Button(action: onFile) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(mine ? Color.white : tone.opacity(0.12)).frame(width: 46, height: 46)
                    if message.state == .sending { ProgressView(value: message.progress).progressViewStyle(.circular).tint(tone) }
                    else { Text(ext.isEmpty ? "ملف" : String(ext.prefix(4))).font(Palette.font(11, bold: true)).foregroundStyle(tone) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(media?.name ?? "ملف").font(Palette.font(15, bold: true)).foregroundStyle(ink).lineLimit(2)
                    Text(channelFileSize(media?.size ?? 0)).font(Palette.font(12)).foregroundStyle(subtle)
                }
                Spacer(minLength: 0)
            }.frame(minWidth: 200)
        }.buttonStyle(.plain).accessibilityLabel("فتح الملف " + (media?.name ?? ""))
    }

    private var pollCard: some View {
        let poll = message.poll ?? ChatPoll(multiple: false, anonymous: false, closed: false, options: [], votersTotal: 0)
        let total = max(1, poll.options.reduce(0) { $0 + $1.votes })
        let voted = poll.options.contains { $0.mine }
        return VStack(alignment: .leading, spacing: 8) {
            Label(poll.closed ? "تصويت مغلق" : (poll.anonymous ? "تصويت سري" : "تصويت علني"), systemImage: "chart.bar")
                .font(Palette.font(12, bold: true)).foregroundStyle(subtle)
            Text(message.body ?? "").font(Palette.font(17, bold: true)).foregroundStyle(ink)
            ForEach(Array(poll.options.enumerated()), id: \.offset) { index, option in
                Button { vote(index, poll) } label: {
                    ZStack(alignment: .leading) {
                        GeometryReader { geometry in
                            RoundedRectangle(cornerRadius: 14).fill(mine ? Color.white.opacity(0.16) : Palette.indigoSoft)
                            if voted || poll.closed {
                                RoundedRectangle(cornerRadius: 14).fill(mine ? Color.white.opacity(0.3) : Palette.brand.opacity(0.18))
                                    .frame(width: geometry.size.width * CGFloat(option.votes) / CGFloat(total))
                            }
                        }
                        HStack(spacing: 10) {
                            Image(systemName: option.mine ? "checkmark.circle.fill" : "circle").foregroundStyle(mine ? .white : Palette.brand)
                            Text(option.text).font(Palette.font(15)).foregroundStyle(ink)
                            Spacer()
                            if voted || poll.closed { Text("\(Int((Double(option.votes) / Double(total) * 100).rounded()))%").font(Palette.font(13, bold: true)).foregroundStyle(ink) }
                        }.padding(.horizontal, 12)
                    }.frame(minHeight: 46)
                }.buttonStyle(.plain).disabled(poll.closed || message.state != .sent || store.meta?.archived == true)
            }
            Text(arabicVoters(poll.votersTotal)).font(Palette.font(12)).foregroundStyle(subtle)
        }.frame(minWidth: 240)
    }

    private func arabicVoters(_ n: Int) -> String {
        n == 0 ? "لا أصوات بعد" : arabicCount(n, one: "صوّت شخص واحد", two: "صوّت شخصان", few: "أشخاص صوّتوا", many: "شخصًا صوّتوا")
    }

    private func vote(_ index: Int, _ poll: ChatPoll) {
        var picks = Set(poll.options.enumerated().filter { $0.element.mine }.map(\.offset))
        if poll.multiple { if picks.contains(index) { picks.remove(index) } else { picks.insert(index) } }
        else { picks = picks == [index] ? [] : [index] }
        UISelectionFeedbackGenerator().selectionChanged()
        store.act("vote", ["message_id": .string(message.id), "options": .array(picks.sorted().map { .number(Double($0)) })])
    }

    private var reactions: some View {
        ReactionFlow(spacing: 6) {
            ForEach(message.reactions, id: \.emoji) { reaction in
                Button { if can.react && message.state == .sent { store.react(message, emoji: reaction.emoji) } } label: {
                    HStack(spacing: 4) {
                        Text(reaction.emoji).font(.system(size: 15))
                        Text("\(reaction.count)").font(Palette.font(13, bold: true))
                            .foregroundStyle(reaction.mine ? (mine ? Palette.brand : .white) : ink)
                    }
                    .padding(.horizontal, 10).frame(minHeight: 30)
                    .background(reaction.mine ? (mine ? Color.white : Palette.brand) : (mine ? Color.white.opacity(0.18) : Palette.canvas), in: Capsule())
                }.buttonStyle(.plain).accessibilityLabel("\(reaction.emoji) \(reaction.count)")
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 4) {
            if message.editedAt != nil { Text("مُعدّلة").font(Palette.font(11)).foregroundStyle(subtle) }
            Text(bubbleTime(message.createdAt)).font(Palette.font(11)).foregroundStyle(subtle)
            if mine {
                switch message.state {
                case .sending: Image(systemName: "clock").font(.system(size: 10)).foregroundStyle(subtle)
                case .failed:
                    Button { store.retry(message) } label: {
                        Label("أعد المحاولة", systemImage: "exclamationmark.circle.fill").font(Palette.font(11, bold: true))
                            .foregroundStyle(Color(hex: 0xFFC9C9))
                    }.buttonStyle(.plain)
                case .sent: Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(subtle)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// A ring over an image while it uploads.
private struct UploadRing: View {
    let progress: Double
    var body: some View {
        ZStack {
            Circle().fill(.black.opacity(0.35)).frame(width: 54, height: 54)
            Circle().trim(from: 0, to: max(0.04, progress)).stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90)).frame(width: 40, height: 40)
        }
    }
}

/// Reaction chips that wrap onto new lines.
struct ReactionFlow: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 260
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > width && x > 0 { x = 0; y += row + spacing; row = 0 }
            x += size.width + spacing; row = max(row, size.height); widest = max(widest, x - spacing)
        }
        return CGSize(width: min(width, widest), height: y + row)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX { x = bounds.minX; y += row + spacing; row = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing; row = max(row, size.height)
        }
    }
}

// MARK: - Sheets

/// Long-press on a message: react, reply, copy, pin, delete, see readers, moderate.
private struct MessageActionsSheet: View {
    @ObservedObject var store: ChatStore
    let message: ChatMessage
    let mine: Bool
    let reply: () -> Void
    let edit: () -> Void
    let readers: () -> Void
    let voters: () -> Void
    let restrict: () -> Void
    let report: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var confirmBan = false
    @State private var confirmBlock = false
    var body: some View {
        let can = store.meta?.can ?? ChannelPerms()
        let pinned = store.meta?.pins.contains { $0.id == message.id } == true
        let senderIsLeader = store.meta?.admins.contains { $0.id == message.senderID } == true
        ScrollView {
            VStack(spacing: 14) {
                Text(channelPreview(message)).font(Palette.font(15)).foregroundStyle(Palette.muted).lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(14).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 16))
                if message.state == .failed {
                    action("إعادة الإرسال", "arrow.clockwise", Palette.brand) { store.retry(message) }
                    action("حذف من هذا الجهاز", "trash", Palette.danger) { store.discard(message) }
                } else if message.blocked && !mine {
                    VStack(spacing: 0) {
                        action("إلغاء حظر " + message.senderName, "hand.raised", Palette.brand) {
                            store.setBlocked(message.senderID, name: message.senderName, false)
                        }
                    }.background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
                } else if !message.deleted {
                    if can.react {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(store.meta?.reactions ?? [], id: \.self) { emoji in
                                    let chosen = message.reactions.contains { $0.emoji == emoji && $0.mine }
                                    Button { store.react(message, emoji: emoji); dismiss() } label: {
                                        Text(emoji).font(.system(size: 28)).frame(width: 52, height: 52)
                                            .background(chosen ? Palette.indigoSoft : Palette.canvas, in: Circle())
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    VStack(spacing: 0) {
                        if can.reply { action("رد", "arrowshape.turn.up.left", Palette.brand, reply) }
                        if let body = message.body, !body.isEmpty {
                            action("نسخ النص", "doc.on.doc", Palette.brand) { UIPasteboard.general.string = body; store.notice = "نُسخ النص." }
                        }
                        if mine && ["TEXT", "IMAGE", "FILE"].contains(message.kind) { action("تعديل", "pencil", Palette.brand, edit) }
                        if can.pin {
                            action(pinned ? "إلغاء التثبيت" : "تثبيت", pinned ? "pin.slash" : "pin", Palette.brand) {
                                store.act("pin", ["message_id": .string(message.id), "on": .bool(!pinned)]) { store.refreshMeta() }
                            }
                        }
                        if message.kind == "POLL", let poll = message.poll {
                            if !poll.anonymous { action("من صوّت؟", "person.3", Palette.brand, voters) }
                            if !poll.closed && (mine || can.delete) {
                                action("إغلاق التصويت", "lock", Palette.greenDeep) { store.act("close_poll", ["message_id": .string(message.id)]) }
                            }
                        }
                        if can.seeReaders || mine { action("من قرأها؟", "eye", Palette.brand, readers) }
                        if !mine { action("إبلاغ عن الرسالة", "flag", Color(hex: 0xB7791F), report) }
                        if !mine && !message.senderStaff && !senderIsLeader {
                            Button { confirmBlock = true } label: { row("حظر " + message.senderName + " عندي", "hand.raised.slash", Palette.danger) }.buttonStyle(.plain)
                        }
                        if !mine && !senderIsLeader && can.restrict { action("تقييد " + message.senderName, "hand.raised", Color(hex: 0xB7791F), restrict) }
                        if !mine && !senderIsLeader && can.ban {
                            Button { confirmBan = true } label: { row("حظر " + message.senderName, "person.crop.circle.badge.xmark", Palette.danger) }.buttonStyle(.plain)
                        }
                        if mine || can.delete {
                            Button { confirmDelete = true } label: { row("حذف الرسالة", "trash", Palette.danger) }.buttonStyle(.plain)
                        }
                    }.background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
                }
            }.padding(18)
        }
        .background(Palette.canvas)
        .confirmationDialog("حظر \(message.senderName)؟", isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("حظر", role: .destructive) { store.setBlocked(message.senderID, name: message.senderName, true); dismiss() }
        } message: {
            Text("لن تظهر لك رسائله في القنوات. يمكنك إلغاء الحظر من «حسابي».")
        }
        .confirmationDialog("حذف الرسالة للجميع؟", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("حذف", role: .destructive) { store.act("delete", ["message_id": .string(message.id)]); dismiss() }
        }
        .confirmationDialog("حظر \(message.senderName) من القناة؟", isPresented: $confirmBan, titleVisibility: .visible) {
            Button("حظر", role: .destructive) {
                store.act("ban", ["user_id": .string(message.senderID), "on": .bool(true)]) { store.notice = "حُظر " + message.senderName }
                dismiss()
            }
            Button("حظر وحذف رسائله", role: .destructive) {
                store.act("ban", ["user_id": .string(message.senderID), "on": .bool(true), "delete_messages": .bool(true)]) { store.notice = "حُظر " + message.senderName }
                dismiss()
            }
        }
    }
    private func action(_ title: String, _ icon: String, _ tone: Color, _ run: @escaping () -> Void) -> some View {
        Button { dismiss(); run() } label: { row(title, icon, tone) }.buttonStyle(.plain)
    }
    private func row(_ title: String, _ icon: String, _ tone: Color) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).foregroundStyle(tone).frame(width: 26)
            Text(title).font(Palette.font(16)).foregroundStyle(tone == Palette.danger ? Palette.danger : Palette.ink)
            Spacer()
        }.padding(.horizontal, 16).frame(minHeight: 52).contentShape(Rectangle())
    }
}

/// Why a message is reported; the channel's moderators see the reason and the note.
struct ReportMessageSheet: View {
    let name: String
    var footer = "يصل البلاغ إلى مشرفي القناة وحدهم، ولا يعرف صاحب الرسالة من أبلغ."
    let send: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var reason: String?
    @State private var note = ""
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(channelReportReasons, id: \.key) { item in
                        Button { reason = item.key } label: {
                            HStack {
                                Text(item.label).foregroundStyle(Palette.ink)
                                Spacer()
                                if reason == item.key { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.brand) }
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                } footer: {
                    Text(footer)
                }
                Section("تفاصيل (اختياري)") {
                    TextField("ما الذي حدث؟", text: $note, axis: .vertical).lineLimit(2...5)
                }
            }
            .scrollContentBackground(.hidden).background(Palette.canvas)
            .navigationTitle("الإبلاغ عن رسالة " + name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("إرسال") { if let reason { send(reason, String(note.prefix(500))); dismiss() } }.disabled(reason == nil)
                        .accessibilityIdentifier("channel.report.send")
                }
            }
        }
    }
}

private struct EditMessageSheet: View {
    @ObservedObject var store: ChatStore
    let message: ChatMessage
    @State private var text = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            TextEditor(text: $text).font(Palette.font(16)).padding(12).fieldStyle().padding(18)
                .navigationTitle("تعديل الرسالة").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("حفظ") {
                            store.act("edit", ["message_id": .string(message.id), "body": .string(text.trimmingCharacters(in: .whitespacesAndNewlines))])
                            dismiss()
                        }.disabled(message.kind == "TEXT" && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
        }.onAppear { text = message.body ?? "" }
    }
}

private struct ReadersSheet: View {
    @EnvironmentObject private var session: Session
    let channelID: String
    let message: ChatMessage
    @State private var value: JSON = .null
    @State private var failed = false
    var body: some View {
        NavigationStack {
            List {
                if value.exists {
                    Section { Text("قرأها \(value["count"].int) من \(value["total"].int)").font(Palette.font(15, bold: true)) }
                    ForEach(value["readers"].rows, id: \.id) { reader in
                        HStack {
                            Text(reader["name"].text).font(Palette.font(15))
                            Spacer()
                            if reader["read_at"].double > 0 { Text(chatListTime(reader["read_at"].double)).font(Palette.font(12)).foregroundStyle(Palette.muted) }
                        }
                    }
                } else if failed { Text("تعذّر التحميل.").foregroundStyle(Palette.danger) }
                else { ErteqaaLoader(size: 30) }
            }.navigationTitle("من قرأها").navigationBarTitleDisplayMode(.inline)
        }.task {
            do { value = try await ChannelAPI(session: session).get(["view": "readers", "id": channelID, "message_id": message.id]) }
            catch { failed = true }
        }
    }
}

private struct VotersSheet: View {
    let message: ChatMessage
    var body: some View {
        NavigationStack {
            List {
                ForEach(Array((message.poll?.options ?? []).enumerated()), id: \.offset) { _, option in
                    Section(option.text + " · \(option.votes)") {
                        if option.voters.isEmpty { Text("لا أحد بعد").foregroundStyle(Palette.muted) }
                        ForEach(option.voters, id: \.self) { Text($0).font(Palette.font(15)) }
                    }
                }
            }.navigationTitle("المصوّتون").navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct PollComposerSheet: View {
    let send: (String, [String], Bool, Bool) -> Void
    @State private var question = ""
    @State private var options = ["", ""]
    @State private var multiple = false
    @State private var anonymous = false
    @Environment(\.dismiss) private var dismiss
    private var ready: Bool {
        !question.trimmingCharacters(in: .whitespaces).isEmpty && options.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count >= 2
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("السؤال") { TextField("اكتب سؤال التصويت", text: $question, axis: .vertical) }
                Section("الخيارات") {
                    ForEach(options.indices, id: \.self) { index in TextField("خيار \(index + 1)", text: $options[index]) }
                    if options.count < 10 { Button("إضافة خيار") { options.append("") } }
                }
                Section {
                    Toggle("السماح بأكثر من خيار", isOn: $multiple)
                    Toggle("تصويت سري", isOn: $anonymous)
                }
            }
            .scrollContentBackground(.hidden).background(Palette.canvas)
            .font(Palette.font(16))
            .navigationTitle("تصويت جديد").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("إرسال") {
                        send(question.trimmingCharacters(in: .whitespacesAndNewlines),
                             options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }, multiple, anonymous)
                        dismiss()
                    }.disabled(!ready)
                }
            }
        }
    }
}

/// Pause someone's sending for a while, with an optional reason they will see.
struct RestrictSheet: View {
    @ObservedObject var store: ChatStore
    let userID: String
    let name: String
    @State private var choice = 3600
    @State private var reason = ""
    @Environment(\.dismiss) private var dismiss
    private let choices: [(String, Int)] = [("ساعة", 3600), ("يوم", 86400), ("أسبوع", 7 * 86400), ("حتى أرفعه", -1)]
    var body: some View {
        NavigationStack {
            Form {
                Section("المدة") {
                    Picker("المدة", selection: $choice) {
                        ForEach(choices.indices, id: \.self) { index in Text(choices[index].0).tag(choices[index].1) }
                    }.pickerStyle(.segmented)
                }
                Section("السبب (يراه العضو)") { TextField("مثال: الالتزام بموضوع القناة", text: $reason, axis: .vertical) }
                Section {
                    Button("رفع التقييد") {
                        store.act("restrict", ["user_id": .string(userID), "until": .number(0)]) { store.notice = "رُفع التقييد عن " + name }
                        dismiss()
                    }
                }
            }
            .scrollContentBackground(.hidden).background(Palette.canvas)
            .font(Palette.font(16))
            .navigationTitle("تقييد " + name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("تقييد") {
                        let until = choice == -1 ? -1 : Date().timeIntervalSince1970 + Double(choice)
                        store.act("restrict", ["user_id": .string(userID), "until": .number(until), "reason": .string(reason)]) { store.notice = "قُيّد " + name }
                        dismiss()
                    }
                }
            }
        }
    }
}

struct ImageViewer: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            ZoomableImage(image: image).ignoresSafeArea()
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 46, height: 46).background(.white.opacity(0.18), in: Circle())
                }.accessibilityLabel("إغلاق")
                Spacer()
                ShareLink(item: Image(uiImage: image), preview: SharePreview("صورة", image: Image(uiImage: image))) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 46, height: 46).background(.white.opacity(0.18), in: Circle())
                }.accessibilityLabel("مشاركة")
            }.padding(16)
        }
    }
}
