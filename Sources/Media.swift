import SwiftUI
import AVKit
import PDFKit
import WebKit
import UniformTypeIdentifiers

// MARK: - Lesson media

/// The YouTube id of a watch, short, live, embed or youtu.be link; nil for anything else.
func youtubeID(_ text: String) -> String? {
    guard let url = URL(string: text), let host = url.host?.lowercased() else { return nil }
    let parts = url.pathComponents.filter { $0 != "/" }
    var id: String?
    if host == "youtu.be" || host.hasSuffix(".youtu.be") { id = parts.first }
    else if ["youtube.com", "youtube-nocookie.com"].contains(where: { host == $0 || host.hasSuffix("." + $0) }) {
        id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "v" }?.value
        if id == nil, let marker = parts.firstIndex(where: { ["embed", "shorts", "live"].contains($0) }), marker + 1 < parts.count { id = parts[marker + 1] }
    }
    let allowed = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-")
    guard let id, id.count == 11, id.allSatisfy({ allowed.contains($0) }) else { return nil }
    return id
}

/// Plays a lesson's video or audio: YouTube inside the app, anything else in the
/// native player that keeps playing in the background and shrinks into a floating window.
struct LessonMedia: View {
    let url: URL
    let title: String
    var resumeKey: String?
    var audioOnly = false
    var body: some View {
        if let id = youtubeID(url.absoluteString) { YouTubeCard(videoID: id, source: url) }
        else { NativePlayer(url: url, title: title, resumeKey: resumeKey, audioOnly: audioOnly) }
    }
}

enum PlaybackAudio {
    /// Lesson audio keeps playing with the screen off or in another app.
    static func activate() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
    }
}

struct NativePlayer: View {
    let url: URL
    var title = ""
    var resumeKey: String? = nil
    var audioOnly = false
    @StateObject private var playback = MediaPlayback()
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let player = playback.player {
                PlayerController(player: player, playback: playback)
                    .aspectRatio(audioOnly ? nil : 16.0 / 9.0, contentMode: .fit)
                    .frame(height: audioOnly ? 120 : nil)
                    .background(Palette.night).clipShape(RoundedRectangle(cornerRadius: 18))
            } else { RoundedRectangle(cornerRadius: 18).fill(Palette.night).aspectRatio(16.0 / 9.0, contentMode: .fit).overlay(ErteqaaLoader(size: 20, color: .white, accent: .white.opacity(0.75))) }
            if let error = playback.error {
                Text(error).font(Palette.font(13)).foregroundStyle(Palette.danger)
                Button("إعادة تشغيل المشغّل") { playback.start(url, key: resumeKey, title: title) }.font(Palette.font(14, bold: true))
            }
            if resumeKey != nil {
                Label("يُحفظ موضعك، ويستمر الصوت عند إطفاء الشاشة أو الخروج من التطبيق.", systemImage: "headphones")
                    .font(Palette.font(12)).foregroundStyle(Palette.muted)
            }
            if audioOnly && url.scheme != "file" {
                SaveOfflineButton(source: url, title: title.isEmpty ? "صوت الدرس" : title, subtitle: "صوت درس", kind: "audio")
            }
        }.onAppear { if playback.player == nil { playback.start(OfflineStore.shared.localURL(for: url) ?? url, key: resumeKey, title: title) } }
            .onDisappear { playback.stop() }
    }
}

/// AVPlayerViewController: native controls, picture in picture, AirPlay.
struct PlayerController: UIViewControllerRepresentable {
    let player: AVPlayer
    let playback: MediaPlayback
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.allowsPictureInPicturePlayback = true
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        // Lock-screen and headphone controls come with the Now Playing info.
        controller.updatesNowPlayingInfoCenter = true
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player { controller.player = player }
    }
    final class Coordinator: NSObject, AVPlayerViewControllerDelegate {
        func playerViewControllerShouldAutomaticallyDismissAtPictureInPictureStart(_ controller: AVPlayerViewController) -> Bool { false }
    }
}

enum PlaybackBookmark {
    static func key(user: String, lesson: String, url: String) -> String {
        "ios.playback." + [user, lesson, url].map { Data($0.utf8).base64EncodedString() }.joined(separator: ".")
    }
    static func position(_ value: Double, duration: Double) -> Double {
        guard value.isFinite, value >= 0 else { return 0 }
        if duration.isFinite && duration > 0 && value >= max(0, duration - 3) { return 0 }
        return value
    }
}

@MainActor final class MediaPlayback: ObservableObject {
    @Published var player: AVPlayer?
    @Published var error: String?
    private var key: String?
    private var observer: Any?
    private var status: NSKeyValueObservation?
    func start(_ url: URL, key: String?, title: String = "") {
        stop(); self.key = key; error = nil
        PlaybackAudio.activate()
        let item = AVPlayerItem(url: url)
        if !title.isEmpty {
            let name = AVMutableMetadataItem(); name.identifier = .commonIdentifierTitle; name.value = title as NSString; name.extendedLanguageTag = "ar"
            let artist = AVMutableMetadataItem(); artist.identifier = .commonIdentifierArtist; artist.value = "الارتقاء" as NSString; artist.extendedLanguageTag = "ar"
            item.externalMetadata = [name, artist]
        }
        let player = AVPlayer(playerItem: item)
        // A video keeps its sound with the screen off or the app in the background.
        player.audiovisualBackgroundPlaybackPolicy = .continuesIfPossible
        self.player = player
        let saved = key.map { UserDefaults.standard.double(forKey: $0) } ?? 0
        status = item.observe(\.status, options: [.new]) { [weak self, weak player] item, _ in
            Task { @MainActor in
                guard self?.player === player else { return }
                if item.status == .failed { self?.error = "تعذّر تشغيل الوسائط. تحقق من الاتصال أو أعد المحاولة." }
                if item.status == .readyToPlay {
                    let position = PlaybackBookmark.position(saved, duration: item.duration.seconds)
                    if position > 0 { player?.seek(to: CMTime(seconds: position, preferredTimescale: 600)) }
                }
            }
        }
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 5, preferredTimescale: 1), queue: .main) { [weak self] _ in Task { @MainActor in self?.save() } }
    }
    func save() {
        guard let player, let key, player.currentItem?.status == .readyToPlay else { return }
        let seconds = PlaybackBookmark.position(player.currentTime().seconds, duration: player.currentItem?.duration.seconds ?? 0)
        UserDefaults.standard.set(seconds, forKey: key)
    }
    func stop() {
        save(); player?.pause()
        if let observer { player?.removeTimeObserver(observer) }
        observer = nil; status = nil; player = nil
    }
}

/// A YouTube lesson inside the app, through YouTube's privacy-enhanced player.
/// It plays inline, can go full screen or into a floating window, and offers a way out when it fails.
struct YouTubeCard: View {
    let videoID: String
    let source: URL
    @State private var reload = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            YouTubeView(videoID: videoID).id(reload)
                .aspectRatio(16.0 / 9.0, contentMode: .fit).background(Palette.night).clipShape(RoundedRectangle(cornerRadius: 18))
                .accessibilityLabel("مشغل الدرس")
            HStack {
                Label("اضغط على الفيديو للتشغيل، أو كبّره لملء الشاشة.", systemImage: "play.rectangle").font(Palette.font(12)).foregroundStyle(Palette.muted)
                Spacer(minLength: 4)
                Menu {
                    Button("إعادة تحميل المشغل", systemImage: "arrow.clockwise") { reload += 1 }
                    Link(destination: URL(string: "https://www.youtube.com/watch?v=\(videoID)") ?? source) { Label("فتح في يوتيوب", systemImage: "arrow.up.forward.app") }
                } label: {
                    Label("مشكلة في التشغيل؟", systemImage: "questionmark.circle").font(Palette.font(12, bold: true)).foregroundStyle(Palette.brand).frame(minHeight: 44)
                }.accessibilityIdentifier("youtube.trouble")
            }
        }.onAppear { PlaybackAudio.activate() }
    }
}

struct YouTubeView: UIViewRepresentable {
    let videoID: String
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.allowsAirPlayForMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = .all
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false; view.backgroundColor = .black; view.scrollView.isScrollEnabled = false
        let origin = "https://alerteqaa.org"
        let html = """
        <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
        <style>html,body{margin:0;height:100%;background:#000;overflow:hidden}</style></head><body>
        <iframe width="100%" height="100%" style="position:absolute;inset:0;border:0"
          src="https://www.youtube-nocookie.com/embed/\(videoID)?playsinline=1&rel=0&origin=\(origin)"
          title="مشغل درس الارتقاء" allow="autoplay;encrypted-media;picture-in-picture;fullscreen" allowfullscreen></iframe>
        </body></html>
        """
        view.loadHTMLString(html, baseURL: URL(string: origin + "/mobile/youtube/"))
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

// MARK: - Lesson files

/// Which pages of a lesson file a student has opened, kept on the phone.
struct PageLedger {
    let key: String
    var seen: Set<Int> { Set(UserDefaults.standard.array(forKey: key + ".seen") as? [Int] ?? []) }
    var pageCount: Int { UserDefaults.standard.integer(forKey: key + ".pages") }
    func record(page: Int, of count: Int) {
        UserDefaults.standard.set(count, forKey: key + ".pages")
        var pages = seen; pages.insert(page)
        UserDefaults.standard.set(Array(pages).sorted(), forKey: key + ".seen")
    }
}

struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    final class Coordinator: NSObject, UIScrollViewDelegate {
        var imageView = UIImageView()
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UIScrollView {
        let view = UIScrollView()
        view.minimumZoomScale = 1; view.maximumZoomScale = 5; view.delegate = context.coordinator
        context.coordinator.imageView.image = image; context.coordinator.imageView.contentMode = .scaleAspectFit
        context.coordinator.imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(context.coordinator.imageView)
        return view
    }
    func updateUIView(_ view: UIScrollView, context: Context) {
        if view.zoomScale == 1 { context.coordinator.imageView.frame = view.bounds }
        context.coordinator.imageView.image = image
    }
}
struct NativeImageScreen: View {
    let url: URL
    @State private var image: UIImage?
    @State private var error: String?
    var body: some View {
        Group {
            if let image { ZoomableImage(image: image).background(.black) }
            else if let error { ContentUnavailableView("تعذّر فتح الصورة", systemImage: "photo", description: Text(error)) }
            else { BrandLoading(text: "جارٍ التحميل…") }
        }.navigationTitle("ملحق الدرس").navigationBarTitleDisplayMode(.inline).task {
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode), let image = UIImage(data: data) else { throw APIError.invalidResponse }
                self.image = image
            } catch { self.error = error.localizedDescription }
        }
    }
}
struct PDFCanvas: UIViewRepresentable {
    let document: PDFDocument
    var ledger: PageLedger?
    func makeCoordinator() -> Coordinator { Coordinator(ledger: ledger) }
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView(); view.autoScales = true; view.displayMode = .singlePageContinuous
        view.backgroundColor = UIColor(Palette.canvas); view.document = document
        context.coordinator.watch(view)
        return view
    }
    func updateUIView(_ view: PDFView, context: Context) { if view.document !== document { view.document = document } }
    final class Coordinator: NSObject {
        let ledger: PageLedger?
        private var token: NSObjectProtocol?
        init(ledger: PageLedger?) { self.ledger = ledger }
        func watch(_ view: PDFView) {
            record(view)
            token = NotificationCenter.default.addObserver(forName: .PDFViewPageChanged, object: view, queue: .main) { [weak self, weak view] _ in
                if let view { self?.record(view) }
            }
        }
        private func record(_ view: PDFView) {
            guard let ledger, let document = view.document, let page = view.currentPage else { return }
            ledger.record(page: document.index(for: page), of: document.pageCount)
        }
        deinit { if let token { NotificationCenter.default.removeObserver(token) } }
    }
}
struct PDFScreen: View {
    let url: URL
    var ledger: PageLedger? = nil
    var title = "ملف الدرس"
    @State private var document: PDFDocument?
    @State private var error: String?
    @ObservedObject private var offline = OfflineStore.shared
    var body: some View {
        Group {
            if let document { BookReader(document: document, ledger: ledger) }
            else if let error { ContentUnavailableView("تعذّر فتح الملف", systemImage: "doc", description: Text(error)) }
            else { BrandLoading(text: "جارٍ تحميل الملف…") }
        }.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top) {
                SaveOfflineButton(source: url, title: title, subtitle: "ملف درس", kind: "pdf")
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 6).background(Palette.canvas)
            }
            .task {
                // A saved copy opens at once and without the internet.
                if let local = offline.localURL(for: url), let saved = PDFDocument(url: local) { document = saved; return }
                do {
                    let (data, response) = try await URLSession.shared.data(from: url)
                    guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
                          let pdf = PDFDocument(data: data) else { throw APIError.invalidResponse }
                    document = pdf
                } catch { self.error = error.localizedDescription }
            }
    }
}

// MARK: - Recitation

@MainActor final class AudioRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate {
    @Published var recording = false
    @Published var file: URL?
    @Published var error: String?
    @Published var elapsed: TimeInterval = 0
    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    func start() async {
        let allowed = await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
        }
        guard allowed else { error = "فعّل إذن الميكروفون من إعدادات الآيفون لتسجيل الإجابة."; return }
        do {
            discard()
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetooth])
            try AVAudioSession.sharedInstance().setActive(true)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
            let audio = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64000])
            recorder = audio; audio.delegate = self
            guard audio.record() else { throw APIError.invalidResponse }
            file = url; recording = true; error = nil
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.elapsed = self.recorder?.currentTime ?? self.elapsed
                    if self.elapsed >= 600 { self.stop() }
                }
            }
        } catch { self.error = error.localizedDescription; stop() }
    }
    func stop() {
        if recording { elapsed = recorder?.currentTime ?? elapsed }
        recorder?.stop(); recording = false; timer?.invalidate(); timer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    func discard() {
        stop(); if let file { try? FileManager.default.removeItem(at: file) }
        file = nil; recorder = nil; elapsed = 0
    }
}

/// Listening back to a recording before it is sent.
struct AnswerPlayback: View {
    let url: URL
    @State private var player: AVAudioPlayer?
    @State private var playing = false
    private let tick = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
    var body: some View {
        Button {
            if playing { player?.pause(); playing = false; return }
            PlaybackAudio.activate()
            if player == nil { player = try? AVAudioPlayer(contentsOf: url) }
            playing = player?.play() ?? false
        } label: {
            Label(playing ? "إيقاف" : "استماع للتسجيل", systemImage: playing ? "pause.circle.fill" : "play.circle.fill")
                .font(Palette.font(15, bold: true)).frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(Palette.brand).background(Palette.indigoSoft, in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain)
            .onReceive(tick) { _ in if playing && player?.isPlaying == false { playing = false } }
            .onDisappear { player?.stop() }
    }
}

struct AudioAnswer: View {
    let lessonID: String
    var onUploaded: (JSON) -> Void
    @EnvironmentObject private var session: Session
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var recorder = AudioRecorder()
    @State private var uploading = false
    @State private var error: String?
    @State private var importing = false
    @State private var importedFile: URL?
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: recorder.recording ? "waveform" : "mic.fill").foregroundStyle(recorder.recording ? Palette.danger : Palette.brand)
                Text(recorder.recording ? "جارٍ التسجيل · \(Int(recorder.elapsed) / 60):\(String(format: "%02d", Int(recorder.elapsed) % 60))" : "إجابتك بصوتك").font(Palette.font(17, bold: true))
            }
            if recorder.recording {
                Button { recorder.stop() } label: {
                    Label("إيقاف التسجيل", systemImage: "stop.circle.fill").font(Palette.font(15, bold: true)).frame(maxWidth: .infinity, minHeight: 50)
                        .foregroundStyle(.white).background(Palette.danger, in: RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(.plain)
            } else {
                HStack(spacing: 10) {
                    Button { importedFile = nil; Task { await recorder.start() } } label: {
                        Label((importedFile ?? recorder.file) == nil ? "تسجيل" : "تسجيل جديد", systemImage: "mic").font(Palette.font(15, bold: true)).frame(maxWidth: .infinity, minHeight: 48)
                            .foregroundStyle(Palette.brand).background(Palette.indigoSoft, in: RoundedRectangle(cornerRadius: 16))
                    }.buttonStyle(.plain)
                    Button { importing = true } label: {
                        Label("اختيار ملف", systemImage: "paperclip").font(Palette.font(15, bold: true)).frame(maxWidth: .infinity, minHeight: 48)
                            .foregroundStyle(Palette.brand).background(Palette.indigoSoft, in: RoundedRectangle(cornerRadius: 16))
                    }.buttonStyle(.plain)
                }.disabled(uploading)
                Text("الحد الأقصى 10 دقائق.").font(Palette.font(12)).foregroundStyle(Palette.muted)
            }
            if let file = importedFile ?? recorder.file, !recorder.recording {
                Text("راجع تسجيلك قبل الرفع").font(Palette.font(14, bold: true)).foregroundStyle(Palette.muted)
                AnswerPlayback(url: file).id(file)
                PrimaryButton(title: uploading ? "جارٍ الإرسال…" : "إرسال الإجابة", icon: "arrow.up.circle", busy: uploading) {
                    let owner = session.token
                    uploading = true; error = nil
                    Task {
                        defer { uploading = false }
                        do {
                            let result = try await session.api.uploadAudio(lessonID: lessonID, file: file)
                            guard session.token == owner else { return }
                            onUploaded(result["progress"]); recorder.discard()
                            if let importedFile { try? FileManager.default.removeItem(at: importedFile) }
                            importedFile = nil
                        } catch { self.error = error.localizedDescription }
                    }
                }
            }
            if let issue = error ?? recorder.error { Text(issue).font(Palette.font(14)).foregroundStyle(Palette.danger) }
        }.fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard ["m4a", "mp4"].contains(url.pathExtension.lowercased()) else { throw APIError.server("audio_format_not_supported", 400) }
                let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard bytes <= 25 * 1024 * 1024 else { throw APIError.server("audio_too_large", 400) }
                let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
                try FileManager.default.copyItem(at: url, to: destination)
                if let importedFile { try? FileManager.default.removeItem(at: importedFile) }
                importedFile = destination
            } catch { self.error = error.localizedDescription }
        }.onChange(of: scenePhase) { _, phase in if phase == .background { recorder.stop() } }
            .onDisappear { recorder.discard(); if let importedFile { try? FileManager.default.removeItem(at: importedFile) } }
    }
}
