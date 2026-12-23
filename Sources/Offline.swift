import SwiftUI
import PDFKit
import AVKit
import CryptoKit

/*
 * Downloads kept on this phone (Offline.kt): a lesson's file or its audio,
 * saved per account in Application Support (never backed up to iCloud),
 * opened without the internet and removed with a swipe.
 */

struct OfflineItem: Codable, Identifiable, Hashable {
    let id: String          // a hash of the source address
    let title: String
    let subtitle: String
    let kind: String        // "pdf" | "audio"
    let file: String        // the file name inside the account's folder
    let source: String
    let bytes: Int64
    let savedAt: Double
}

@MainActor final class OfflineStore: ObservableObject {
    static let shared = OfflineStore()
    @Published private(set) var items: [OfflineItem] = []
    @Published private(set) var saving: Set<String> = []
    private var owner = ""

    /// Every account keeps its own folder; switching accounts switches the list.
    func use(account: String) {
        guard owner != account else { return }
        owner = account
        items = (try? JSONDecoder().decode([OfflineItem].self, from: Data(contentsOf: indexURL))) ?? []
    }
    private var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let name = SHA256.hash(data: Data(owner.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        var url = base.appendingPathComponent("downloads/\(name.isEmpty ? "guest" : name)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        return url
    }
    private var indexURL: URL { folder.appendingPathComponent("index.json") }
    static func key(_ source: URL) -> String { SHA256.hash(data: Data(source.absoluteString.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() }

    func item(for source: URL) -> OfflineItem? { items.first { $0.id == Self.key(source) } }
    func localURL(for source: URL) -> URL? {
        guard let item = item(for: source) else { return nil }
        let url = folder.appendingPathComponent(item.file)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
    func localURL(_ item: OfflineItem) -> URL { folder.appendingPathComponent(item.file) }

    func save(_ source: URL, title: String, subtitle: String, kind: String) async throws {
        let id = Self.key(source)
        guard !saving.contains(id), item(for: source) == nil else { return }
        saving.insert(id)
        defer { saving.remove(id) }
        let (temp, response) = try await URLSession.shared.download(from: source)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw APIError.invalidResponse }
        let ext = kind == "pdf" ? "pdf" : (source.pathExtension.isEmpty ? "m4a" : source.pathExtension)
        let target = folder.appendingPathComponent("\(id).\(ext)")
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: temp, to: target)
        let size = (try? FileManager.default.attributesOfItem(atPath: target.path)[.size] as? NSNumber)?.int64Value ?? 0
        items.insert(OfflineItem(id: id, title: title, subtitle: subtitle, kind: kind, file: target.lastPathComponent,
                                 source: source.absoluteString, bytes: size, savedAt: Date().timeIntervalSince1970), at: 0)
        persist()
    }
    func remove(_ item: OfflineItem) {
        try? FileManager.default.removeItem(at: localURL(item))
        items.removeAll { $0.id == item.id }
        persist()
    }
    private func persist() { try? JSONEncoder().encode(items).write(to: indexURL, options: .atomic) }
}

/// «حفظ على الجهاز» beside a lesson's file or audio.
struct SaveOfflineButton: View {
    let source: URL
    let title: String
    let subtitle: String
    let kind: String
    @ObservedObject private var store = OfflineStore.shared
    @State private var failed = false
    var body: some View {
        let saved = store.item(for: source)
        let busy = store.saving.contains(OfflineStore.key(source))
        Button {
            guard saved == nil else { return }
            Task {
                do { try await store.save(source, title: title, subtitle: subtitle, kind: kind); failed = false }
                catch { failed = true }
            }
        } label: {
            HStack(spacing: 6) {
                if busy { ProgressView().controlSize(.small) }
                else { Image(systemName: saved != nil ? "checkmark.circle.fill" : "arrow.down.circle") }
                Text(saved != nil ? "محفوظ على الجهاز" : failed ? "تعذّر الحفظ، أعد المحاولة" : "حفظ على الجهاز").font(Palette.font(13, bold: true))
            }
            .foregroundStyle(saved != nil ? Palette.greenDeep : failed ? Palette.danger : Palette.brand)
            .padding(.horizontal, 12).frame(minHeight: 36)
            .background(saved != nil ? Palette.greenSoft : Palette.indigoSoft, in: Capsule())
        }
        .buttonStyle(.plain).disabled(busy)
        .accessibilityIdentifier("offline.save")
    }
}

/// Opens a saved file: the book reader for a PDF, the system player for audio.
struct OfflineViewer: View {
    let item: OfflineItem
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Group {
                if item.kind == "pdf", let document = PDFDocument(url: OfflineStore.shared.localURL(item)) {
                    BookReader(document: document)
                } else if item.kind == "audio" {
                    VStack(spacing: 16) {
                        Image(systemName: "waveform").font(.system(size: 40)).foregroundStyle(Palette.brand)
                        Text(item.title).font(Palette.font(18, bold: true)).foregroundStyle(Palette.ink).multilineTextAlignment(.center)
                        NativePlayer(url: OfflineStore.shared.localURL(item), title: item.title, audioOnly: true)
                    }.padding(20).frame(maxHeight: .infinity, alignment: .top)
                } else {
                    ContentUnavailableView("تعذّر فتح الملف", systemImage: "doc", description: Text("احذفه ونزّله من جديد."))
                }
            }
            .background(Palette.canvas)
            .navigationTitle(item.title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } } }
        }
    }
}

// MARK: - The book reader

/// A lesson's PDF as a book (BookReader.kt): pages turn with the system's page
/// curl, a slider jumps through them, and night reading softens white paper.
struct BookReader: View {
    let document: PDFDocument
    var ledger: PageLedger? = nil
    @AppStorage("ios.reader.book") private var bookMode = true
    @AppStorage("ios.reader.night") private var night = false
    @State private var page = 0
    @State private var jump: Int?
    var body: some View {
        VStack(spacing: 0) {
            PDFBookCanvas(document: document, book: bookMode, ledger: ledger, page: $page, jump: $jump)
                .colorInvert(night).hueRotation(.degrees(night ? 180 : 0))
                .background(night ? Color.black : Palette.canvas)
                .id(bookMode)
            if document.pageCount > 1 {
                HStack(spacing: 10) {
                    Text("\(page + 1) / \(document.pageCount)").font(Palette.font(13, bold: true)).foregroundStyle(Palette.muted).monospacedDigit()
                    Slider(value: Binding(get: { Double(page) }, set: { jump = Int($0.rounded()) }), in: 0...Double(max(1, document.pageCount - 1)), step: 1)
                        .tint(Palette.brand)
                        .accessibilityLabel("الصفحة")
                }
                .padding(.horizontal, 16).padding(.vertical, 10).background(Palette.paper)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { night.toggle() } label: { Image(systemName: night ? "sun.max" : "moon") }
                    .accessibilityLabel(night ? "القراءة النهارية" : "القراءة الليلية")
                Button { bookMode.toggle() } label: { Image(systemName: bookMode ? "scroll" : "book") }
                    .accessibilityLabel(bookMode ? "تمرير متصل" : "تقليب كالكتاب")
            }
        }
    }
}

private extension View {
    @ViewBuilder func colorInvert(_ on: Bool) -> some View { if on { self.colorInvert() } else { self } }
}

struct PDFBookCanvas: UIViewRepresentable {
    let document: PDFDocument
    let book: Bool
    var ledger: PageLedger?
    @Binding var page: Int
    @Binding var jump: Int?
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayDirection = .horizontal
        // Arabic books open from the right.
        view.displaysRTL = true
        if book { view.displayMode = .singlePage; view.usePageViewController(true, withViewOptions: nil) }
        else { view.displayMode = .singlePageContinuous; view.displayDirection = .vertical }
        view.backgroundColor = .clear
        view.document = document
        context.coordinator.watch(view)
        return view
    }
    func updateUIView(_ view: PDFView, context: Context) {
        context.coordinator.parent = self
        if let jump, let target = document.page(at: jump) {
            view.go(to: target)
            DispatchQueue.main.async { self.jump = nil }
        }
    }
    final class Coordinator: NSObject {
        var parent: PDFBookCanvas
        private var token: NSObjectProtocol?
        init(_ parent: PDFBookCanvas) { self.parent = parent }
        func watch(_ view: PDFView) {
            record(view)
            token = NotificationCenter.default.addObserver(forName: .PDFViewPageChanged, object: view, queue: .main) { [weak self, weak view] _ in
                if let view { self?.record(view) }
            }
        }
        private func record(_ view: PDFView) {
            guard let document = view.document, let current = view.currentPage else { return }
            let index = document.index(for: current)
            parent.page = index
            parent.ledger?.record(page: index, of: document.pageCount)
        }
        deinit { if let token { NotificationCenter.default.removeObserver(token) } }
    }
}
