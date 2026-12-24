import SwiftUI
import UIKit

/// One identity, the same as the Android app: the logo's indigo and green,
/// white surfaces on the warm page background, neutral greys for secondary
/// text — and a night version of each, used when the student or the system
/// chooses dark (Theme.kt's DarkPalette). Every colour follows the trait
/// collection, so UIKit bars and SwiftUI views switch together.
enum Palette {
    static let brand = dynamic(0x4A3E97, 0x7A6CE0), indigo = brand, indigoSoft = dynamic(0xEEECF7, 0x2C2558)
    static let green = Color(hex: 0x5FAA43), greenDeep = dynamic(0x3B7D2A, 0x86CC6A), greenSoft = dynamic(0xEAF4E5, 0x1D3220)
    /// Under white words in both looks, and small labels on the purple cards.
    static let greenFill = Color(hex: 0x3B7D2A), onPurple = Color(hex: 0xBFE6AE)
    static let ink = dynamic(0x1E1B3A, 0xEEECF8), muted = dynamic(0x66647A, 0x9F9BB9)
    static let canvas = dynamic(0xF7F6F1, 0x110E1F), paper = dynamic(0xFFFFFF, 0x1B1730), sand = dynamic(0xE6E4DD, 0x332D52)
    static let danger = dynamic(0xB03F3F, 0xF08A8A), dangerSoft = dynamic(0xFCECEC, 0x3B1F27)
    static let amber = dynamic(0xB7791F, 0xE3AE4F), amberSoft = dynamic(0xFFF4E0, 0x3A2D14)
    /// Always dark: toasts, video frames and overlays read the same in both looks.
    static let night = Color(hex: 0x1E1B3A)
    /// The logo's own indigo, for text on surfaces that stay white in both looks.
    static let logoIndigo = Color(hex: 0x4A3E97)
    /// The chat wall behind the bubbles.
    static let wall = dynamic(0xEFEDF4, 0x0C0A17)
    /// The big brand cards (level, account, tool heroes).
    static var hero: LinearGradient {
        LinearGradient(colors: [dynamic(0x5B4FB0, 0x4A3E97), dynamic(0x4A3E97, 0x34297A), dynamic(0x342B74, 0x1F1950)],
                       startPoint: .topTrailing, endPoint: .bottomLeading)
    }
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color { Color(uiColor: UIColor.dynamic(light, dark)) }
    static func font(_ size: CGFloat = 16, bold: Bool = false) -> Font {
        .custom(bold ? BrandTypography.bold : BrandTypography.regular, size: size, relativeTo: .body)
    }
}

/// System, light or dark, chosen in «المظهر» and kept on this device.
enum ThemeMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "تلقائي"
        case .light: return "فاتح"
        case .dark: return "داكن"
        }
    }
    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon.stars"
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
    static let key = "ios.theme"
}

enum BrandTypography {
    static let regular = "IBMPlexSansArabic"
    static let semibold = "IBMPlexSansArabic-SmBld"
    static let bold = "IBMPlexSansArabic-Bold"
    static let light = "IBMPlexSansArabic-Light"
    static func configure() {
        let titleFont = UIFont(name: bold, size: 16) ?? UIFont.boldSystemFont(ofSize: 16)
        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = UIColor.dynamic(0xF7F6F1, 0x110E1F)
        nav.shadowColor = .clear
        nav.titleTextAttributes = [.font: titleFont, .foregroundColor: UIColor.dynamic(0x1E1B3A, 0xEEECF8)]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UIBarButtonItem.appearance().setTitleTextAttributes([.font: UIFont(name: regular, size: 16) ?? titleFont], for: .normal)
        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground(); tab.backgroundColor = UIColor.dynamic(0xFFFFFF, 0x1B1730)
        for style in [tab.stackedLayoutAppearance, tab.inlineLayoutAppearance, tab.compactInlineLayoutAppearance] {
            style.normal.titleTextAttributes = [.font: UIFont(name: regular, size: 11) ?? titleFont, .foregroundColor: UIColor.dynamic(0x66647A, 0x9F9BB9)]
            style.selected.titleTextAttributes = [.font: UIFont(name: bold, size: 11) ?? titleFont, .foregroundColor: UIColor.dynamic(0x4A3E97, 0x7A6CE0)]
            style.normal.iconColor = UIColor.dynamic(0x66647A, 0x9F9BB9); style.selected.iconColor = UIColor.dynamic(0x4A3E97, 0x7A6CE0)
        }
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab
    }
}

extension UIColor {
    convenience init(hex: UInt32) { self.init(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1) }
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> UIColor { UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) } }
}
extension Color {
    init(hex: UInt32) { self.init(.sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1) }
}

/// What the student navigates between; also the target of notification taps.
@MainActor final class AppNavigation: ObservableObject {
    @Published var selection = 0
    /// A lesson a notification or widget asked to open.
    @Published var openLessonID: String?
    @Published var openQuizID: String?
    @Published var openNotificationID: String?
    /// Staff accounts: taps lead into the staff workspace («staff/voice», «staff/messages/<id>»…).
    var staffMode = false
    @Published var staffRoute: String?
    static let lessons = 0, quizzes = 1, notifications = 2, account = 3, channels = 4

    /// Routes a tapped notification or widget link (erteqaa://lesson/<id>, erteqaa://quizzes, …).
    func open(kind: String, id: String?) {
        if staffMode {
            switch kind {
            case "channel", "channels":
                if let id, !id.isEmpty { ChannelHub.shared.requestedChannel = id } else { staffRoute = "staff/channels" }
            case "staff": staffRoute = id ?? "staff/home"
            default: staffRoute = "staff/notifications"
            }
            return
        }
        switch kind {
        case "channel", "channels":
            selection = Self.channels
            if let id, !id.isEmpty { ChannelHub.shared.requestedChannel = id }
        case "lesson": selection = Self.lessons; openLessonID = id
        case "lessons": selection = Self.lessons
        case "quiz": selection = Self.quizzes; openQuizID = id
        case "quizzes": selection = Self.quizzes
        default: selection = Self.notifications; openNotificationID = id
        }
    }
}

/// The compact page title used on every tab: a short green line above a large title,
/// with the app-wide search button.
struct ScreenHeader: View {
    let eyebrow: String?
    let title: String
    var search: (() -> Void)? = nil
    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                if let eyebrow, !eyebrow.isEmpty { Text(eyebrow).font(Palette.font(14, bold: true)).foregroundStyle(Palette.greenDeep).lineLimit(1) }
                Text(title).font(Palette.font(28, bold: true)).foregroundStyle(Palette.ink)
            }
            Spacer()
            if let search {
                Button(action: search) {
                    Image(systemName: "magnifyingglass").font(.system(size: 19, weight: .semibold)).foregroundStyle(Palette.ink)
                        .frame(width: 48, height: 48).background(Palette.paper, in: Circle())
                }.accessibilityLabel("بحث في الدروس والاختبارات").accessibilityIdentifier("header.search")
            }
        }.padding(.top, 4)
    }
}

struct Paper<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14) { content }
            .frame(maxWidth: .infinity, alignment: .leading).padding(18)
            .background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
    }
}
struct Page<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 16) { content }.frame(maxWidth: 720).padding(.horizontal, 20).padding(.vertical, 12).frame(maxWidth: .infinity) }
            .background(Palette.canvas).scrollDismissesKeyboard(.interactively)
    }
}
struct PrimaryButton: View {
    let title: String
    var icon = "arrow.left"
    var busy = false
    var action: () -> Void
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if busy { ErteqaaLoader(size: 20, color: .white, accent: .white.opacity(0.75)) } else { Image(systemName: icon) }
                Text(title).font(Palette.font(16, bold: true))
            }.frame(maxWidth: .infinity).padding(.vertical, 15)
                .foregroundStyle(.white).background(Palette.brand, in: RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(PressStyle()).disabled(busy).opacity(enabled ? 1 : 0.5)
    }
}
/// A finished step: a quiet green line instead of a button.
struct StepDone: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "checkmark.circle.fill").font(Palette.font(15, bold: true)).foregroundStyle(Palette.greenDeep)
            .frame(maxWidth: .infinity, alignment: .leading).padding(14).background(Palette.greenSoft, in: RoundedRectangle(cornerRadius: 16))
    }
}
struct Pill: View {
    let text: String
    var color = Palette.greenDeep
    var body: some View { Text(text).font(Palette.font(12, bold: true)).padding(.horizontal, 11).padding(.vertical, 5).foregroundStyle(color).background(color.opacity(0.1), in: Capsule()) }
}
struct FilterPill: View {
    let title: String, selected: Bool
    var action: () -> Void
    var body: some View {
        Button { if !selected { Feel.select() }; withAnimation(.snappy(duration: 0.25)) { action() } } label: {
            HStack(spacing: 6) {
                if selected { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)) }
                Text(title).font(Palette.font(14, bold: true))
            }.padding(.horizontal, 16).frame(minHeight: 46)
                .foregroundStyle(selected ? .white : Palette.muted)
                .background(selected ? Palette.brand : Palette.paper, in: Capsule())
                .overlay(Capsule().stroke(selected ? Palette.brand : Palette.sand, lineWidth: 1))
        }.buttonStyle(PressStyle()).accessibilityAddTraits(selected ? .isSelected : [])
    }
}
struct ResourceStatus: View {
    @ObservedObject var resource: Resource
    var retry: (() -> Void)? = nil
    var body: some View {
        if resource.loading && !resource.value.exists { BrandLoading() }
        if let error = resource.error {
            Paper {
                Label(error, systemImage: "exclamationmark.circle").foregroundStyle(Palette.danger)
                if let retry { Button("إعادة المحاولة", action: retry).buttonStyle(.bordered) }
            }.accessibilityIdentifier("resource.error")
        }
        if let notice = resource.notice, !notice.isEmpty { Label(notice, systemImage: "checkmark.circle.fill").foregroundStyle(Palette.greenDeep).font(Palette.font(14)) }
    }
}
struct EmptyState: View {
    var title = "لا يوجد محتوى بعد"
    var subtitle = "سيظهر المحتوى هنا عندما يصبح متاحًا لحسابك."
    var icon = "tray"
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 26)).foregroundStyle(Palette.greenDeep).frame(width: 60, height: 60).background(Palette.greenSoft, in: Circle())
            Text(title).font(Palette.font(19, bold: true))
            Text(subtitle).font(Palette.font(14)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).padding(24).background(Palette.paper, in: RoundedRectangle(cornerRadius: 24))
    }
}
struct FieldStyle: ViewModifier {
    func body(content: Content) -> some View { content.padding(14).background(Palette.paper, in: RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.sand)) }
}
extension View { func fieldStyle() -> some View { modifier(FieldStyle()) } }

// MARK: - Islamic ornament

/// An eight-pointed star (two overlapping squares) as one closed outline.
func eightPointStar(center: CGPoint, outer: CGFloat) -> Path {
    let inner = outer * 0.765
    var path = Path()
    for index in 0..<16 {
        let radius = index % 2 == 0 ? outer : inner
        let angle = -Double.pi / 2 + Double(index) * Double.pi / 8
        let point = CGPoint(x: center.x + radius * CGFloat(cos(angle)), y: center.y + radius * CGFloat(sin(angle)))
        if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
    }
    path.closeSubpath()
    return path
}

/// The star-and-cross tiling of Islamic panels, drawn faintly in the logo's
/// indigo and fading out towards [fadeTo] of the height.
struct IslamicLattice: View {
    var cell: CGFloat = 58
    var opacity: Double = 0.07
    var fadeTo: CGFloat = 0.62
    /// White on the indigo and green heroes, the logo's indigo on light pages.
    var tint: Color = Palette.brand
    var body: some View {
        Canvas { context, size in
            let fadeEnd = size.height * fadeTo
            var y: CGFloat = 0
            while y < fadeEnd + cell {
                let strength = max(0, 1 - y / fadeEnd)
                var x = (size.width / 2).truncatingRemainder(dividingBy: cell)
                while x < size.width + cell {
                    context.stroke(eightPointStar(center: CGPoint(x: x, y: y), outer: cell / 2),
                                   with: .color(tint.opacity(opacity * Double(strength * strength))), lineWidth: 0.9)
                    x += cell
                }
                y += cell
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A fine green rule with a small indigo diamond at its heart, both from the logo.
struct BrandRule: View {
    var width: CGFloat = 140
    var body: some View {
        HStack(spacing: 6) {
            Rectangle().fill(Palette.green).frame(height: 1.2)
            Rectangle().fill(Palette.brand).frame(width: 7, height: 7).rotationEffect(.degrees(45))
            Rectangle().fill(Palette.green).frame(height: 1.2)
        }.frame(width: width).accessibilityHidden(true)
    }
}

// MARK: - Arabic wording

/// Arabic counted nouns: «درس واحد»، «درسان»، «3 دروس»، «11 درسًا».
func arabicCount(_ n: Int, one: String, two: String, few: String, many: String) -> String {
    switch n {
    case 1: return one
    case 2: return two
    case 3...10: return "\(n) \(few)"
    default: return "\(n) \(many)"
    }
}
/// A percentage that reads "60%" inside an Arabic sentence, never "%60".
func percent(_ value: CustomStringConvertible) -> String { "\u{2066}\(value)%\u{2069}" }
/// «نقطة واحدة»، «نقطتان»، «5 نقاط»، «20 نقطة»; with a plus for what was earned.
func pointCount(_ n: Int, plus: Bool = false) -> String {
    if plus { return "+\(n) " + ((3...10).contains(n) ? "نقاط" : "نقطة") }
    return n == 0 ? "0 نقطة" : arabicCount(n, one: "نقطة واحدة", two: "نقطتان", few: "نقاط", many: "نقطة")
}
func memberCount(_ n: Int) -> String { arabicCount(n, one: "عضو واحد", two: "عضوان", few: "أعضاء", many: "عضوًا") }
func lessonCount(_ n: Int) -> String { arabicCount(n, one: "درس واحد", two: "درسان", few: "دروس", many: "درسًا") }
func quizCount(_ n: Int) -> String { arabicCount(n, one: "اختبار واحد", two: "اختباران", few: "اختبارات", many: "اختبارًا") }

/// The name to greet with: compound first names such as «عبد الرحمن» stay whole.
func greetingName(_ fullName: String) -> String? {
    let parts = fullName.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init)
    guard let first = parts.first else { return nil }
    if ["عبد", "أبو", "ابو", "أم", "ام"].contains(first), parts.count > 1 { return "\(first) \(parts[1])" }
    return first
}

/// Where the title bar is hidden, lists pass under the clock: a strip of the page colour keeps it readable.
private struct ClockStrip: ViewModifier {
    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            GeometryReader { frame in
                Palette.canvas.frame(height: frame.safeAreaInsets.top).offset(y: -frame.safeAreaInsets.top)
            }.allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}
extension View { func clockStrip() -> some View { modifier(ClockStrip()) } }
