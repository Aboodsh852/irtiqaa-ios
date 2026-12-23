import SwiftUI

/// The update window (UpdatePrompt.kt): the newest build the server knows of
/// (table app_releases, /api/mobile/app-version?platform=ios). A newer build
/// shows a quiet card; one below min_code covers the app until it is updated.
struct UpdateBanner: View {
    @State private var release: JSON = .null
    @AppStorage("ios.update.dismissed") private var dismissed = 0
    @Environment(\.openURL) private var openURL
    private var current: Int { Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0 }
    var body: some View {
        let latest = release["latest_code"].int
        let forced = release["min_code"].int > current
        ZStack(alignment: .bottom) {
            if forced {
                Palette.canvas.ignoresSafeArea()
                card(forced: true).padding(24).frame(maxHeight: .infinity)
            } else if latest > current && latest != dismissed {
                card(forced: false).padding(.horizontal, 16).padding(.bottom, 90)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4), value: release)
        .task {
            if ProcessInfo.processInfo.arguments.contains("--ui-fixtures") { return }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if let value = try? await API().request("/api/mobile/app-version?platform=ios") { release = value }
        }
    }
    private func card(forced: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.app.fill").font(.system(size: 26)).foregroundStyle(Palette.green)
                VStack(alignment: .leading, spacing: 1) {
                    Text(forced ? "حدّث التطبيق للمتابعة" : "نسخة جديدة من الارتقاء").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                    if !release["latest_name"].text.isEmpty { Text("الإصدار \(release["latest_name"].text)").font(Palette.font(12)).foregroundStyle(Palette.muted) }
                }
                Spacer()
                if !forced {
                    Button { dismissed = release["latest_code"].int } label: { Image(systemName: "xmark").foregroundStyle(Palette.muted).frame(width: 36, height: 36) }
                        .accessibilityLabel("لاحقًا")
                }
            }
            if !release["notes"].text.isEmpty { Text(release["notes"].text).font(Palette.font(14)).foregroundStyle(Palette.muted).lineLimit(forced ? 8 : 3) }
            // The store page is known once the app is on the App Store (app_releases.url).
            if let store = safeURL(release["url"].text) {
                StaffButton(title: "التحديث من App Store", icon: "arrow.down.circle") { openURL(store) }
            } else {
                Text("حدّث التطبيق من App Store.").font(Palette.font(13, bold: true)).foregroundStyle(Palette.brand)
            }
        }
        .padding(16).background(Palette.paper, in: RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
    }
}
