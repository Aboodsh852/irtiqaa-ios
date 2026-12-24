import SwiftUI
import UIKit

// MARK: - Calls

extension Session {
    /// One call to the platform, or the synthetic data in UI tests.
    func call(_ path: String, body: [String: JSON]? = nil) async throws -> JSON {
        if demo { return body == nil ? Fixtures.response(path) : Fixtures.write(path, body ?? [:]) }
        return try await api.request(path, body: body)
    }
}

// MARK: - Touch

/// Small taps the hand feels: a tick when a choice moves, a firmer one when
/// something is done or refused. iOS itself mutes them when the person turned
/// vibration off, so nothing is asked here.
@MainActor enum Feel {
    static func select() { UISelectionFeedbackGenerator().selectionChanged() }
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warn() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

// MARK: - Motion

/// Cards arrive one after another, rising a little; nothing moves when the
/// person asked iOS to reduce motion.
struct Entrance: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 14)
            .onAppear {
                guard !shown else { return }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.86).delay(Double(min(index, 8)) * 0.045)) { shown = true }
            }
    }
}
extension View {
    func entrance(_ index: Int) -> some View { modifier(Entrance(index: index)) }
}

// MARK: - Headings and rows

struct SectionHeading: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(Palette.font(20, bold: true)).foregroundStyle(Palette.ink)
            if let subtitle, !subtitle.isEmpty { Text(subtitle).font(Palette.font(13)).foregroundStyle(Palette.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 14).padding(.bottom, 2)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

/// A row of «المزيد» and of the tools hub: a soft icon tile, a title and a hint.
struct MoreRow: View {
    let icon: String
    let title: String
    let subtitle: String
    var tint: Color = Palette.brand
    var badge = 0
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 19, weight: .semibold)).foregroundStyle(tint)
                .frame(width: 46, height: 46)
                .background(tint == Palette.brand ? Palette.indigoSoft : Palette.greenSoft, in: RoundedRectangle(cornerRadius: 15))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                Text(subtitle).font(Palette.font(13)).foregroundStyle(Palette.muted).lineLimit(2).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 4)
            if badge > 0 {
                Text("\(badge)").font(Palette.font(12, bold: true)).foregroundStyle(.white)
                    .padding(.horizontal, 7).frame(minHeight: 22).background(Palette.greenFill, in: Capsule())
            }
            Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.muted)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
        .contentShape(RoundedRectangle(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }
}

/// The indigo card that opens a page: what it is about, with its key numbers.
struct HeroCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .frame(maxWidth: .infinity, alignment: .leading).padding(20)
            .background {
                ZStack {
                    Palette.hero
                    IslamicLattice(cell: 46, opacity: 0.12, fadeTo: 1.4, tint: .white)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 28))
    }
}

/// Small figures inside a hero card.
struct HeroStats: View {
    let stats: [(String, String)]
    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(stats.enumerated()), id: \.offset) { _, stat in
                VStack(alignment: .leading, spacing: 1) {
                    Text(stat.0).font(Palette.font(17, bold: true)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                    Text(stat.1).font(Palette.font(11)).foregroundStyle(.white.opacity(0.92)).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 15))
                .accessibilityElement(children: .combine)
            }
        }.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

// MARK: - The level ring

struct LevelRing: View {
    let progress: Double
    let level: Int
    var size: CGFloat = 86
    /// White text on the indigo hero; brand text on a light page.
    var light = true
    @State private var shown = 0.0
    var body: some View {
        ZStack {
            Circle().stroke((light ? Color.white : Palette.brand).opacity(0.16), lineWidth: size * 0.09)
            Circle().trim(from: 0, to: max(0.001, shown))
                .stroke(Palette.green, style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("المستوى").font(Palette.font(size * 0.12)).foregroundStyle(light ? .white.opacity(0.75) : Palette.muted)
                Text("\(level)").font(Palette.font(size * 0.3, bold: true)).foregroundStyle(light ? .white : Palette.brand)
            }
        }
        .frame(width: size, height: size).dynamicTypeSize(...DynamicTypeSize.large)
        .onAppear { withAnimation(.easeOut(duration: 0.9)) { shown = min(1, max(0, progress)) } }
        .onChange(of: progress) { _, value in withAnimation(.easeOut(duration: 0.6)) { shown = min(1, max(0, value)) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("المستوى \(level)، \(Int(progress * 100)) بالمئة نحو المستوى التالي")
    }
}

/// The shape of a list while it loads, with a soft light passing over it.
struct SkeletonRows: View {
    var rows = 4
    @State private var bright = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack(spacing: 10) {
            ForEach(0..<rows, id: \.self) { _ in
                HStack(spacing: 12) {
                    Circle().fill(Palette.sand).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 8) {
                        Capsule().fill(Palette.sand).frame(height: 12).padding(.trailing, 60)
                        Capsule().fill(Palette.sand.opacity(0.7)).frame(height: 10).padding(.trailing, 130)
                    }
                }.padding(16).background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
            }
        }
        .opacity(bright ? 1 : 0.55)
        .onAppear { if !reduceMotion { withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { bright = true } } else { bright = true } }
        .accessibilityElement(children: .ignore).accessibilityLabel("جارٍ التحميل")
    }
}

// MARK: - Grids

/// Equal columns laid out at once. A lazy grid inside a lazy scrolling list can
/// make SwiftUI re-measure forever when the page returns to a deep scroll
/// position (the staff tools page froze that way), so no page nests the two.
struct EvenRows<Item: Identifiable, Cell: View>: View {
    let items: [Item]
    var columns = 3
    var spacing: CGFloat = 8
    @ViewBuilder var cell: (Item) -> Cell
    @Environment(\.horizontalSizeClass) private var sizeClass
    var body: some View {
        let count = max(1, sizeClass == .regular ? columns * 2 : columns)
        let rows = stride(from: 0, to: items.count, by: count).map { Array(items[$0..<min($0 + count, items.count)]) }
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
            HStack(alignment: .top, spacing: spacing) {
                ForEach(row) { item in cell(item).frame(maxWidth: .infinity) }
                ForEach(0..<(count - row.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
            }
        }
    }
}

/// A label and its figure, for small grids of numbers.
struct Figure: Identifiable {
    let label: String
    let value: String
    var id: String { label }
}

/// Chips that wrap onto new lines, each as wide as its words.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let ideal = view.sizeThatFits(.unspecified)
            let size = CGSize(width: min(ideal.width, width), height: ideal.height)
            if x > 0, x + size.width > width { x = 0; y += line + spacing; line = 0 }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return (frames, CGSize(width: widest, height: y + line))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let limit = proposal.width ?? .greatestFiniteMagnitude
        let size = arrange(limit, subviews).size
        return CGSize(width: proposal.width ?? size.width, height: size.height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(bounds.width, subviews).frames
        for (view, frame) in zip(subviews, frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
}

// MARK: - Appearance

/// The chosen look and the circle that spreads from the finger when it changes.
@MainActor final class ThemeCenter: ObservableObject {
    static let shared = ThemeCenter()
    @Published private(set) var mode: ThemeMode
    @Published var reveal: Reveal?
    struct Reveal: Equatable { let origin: CGPoint; let dark: Bool; var grown: Bool }
    private init() { mode = ThemeMode(rawValue: UserDefaults.standard.string(forKey: ThemeMode.key) ?? "") ?? .system }

    func choose(_ next: ThemeMode, at origin: CGPoint) {
        guard next != mode, reveal == nil else { return }
        let systemDark = UIScreen.main.traitCollection.userInterfaceStyle == .dark
        let wasDark = mode == .dark || (mode == .system && systemDark)
        let willDark = next == .dark || (next == .system && systemDark)
        UserDefaults.standard.set(next.rawValue, forKey: ThemeMode.key)
        if wasDark == willDark || UIAccessibility.isReduceMotionEnabled {
            withAnimation(.easeInOut(duration: 0.3)) { mode = next }
            return
        }
        // The new page colour spreads from the tapped option, then the app switches under it.
        reveal = Reveal(origin: origin, dark: willDark, grown: false)
        withAnimation(.easeInOut(duration: 0.5)) { reveal?.grown = true } completion: {
            self.mode = next
            withAnimation(.easeOut(duration: 0.35)) { self.reveal = nil }
        }
    }
}

struct ThemeRevealLayer: View {
    @ObservedObject var center = ThemeCenter.shared
    var body: some View {
        GeometryReader { proxy in
            if let reveal = center.reveal {
                let far = hypot(max(reveal.origin.x, proxy.size.width - reveal.origin.x), max(reveal.origin.y, proxy.size.height - reveal.origin.y)) + 40
                Circle()
                    .fill(Color(uiColor: reveal.dark ? UIColor(hex: 0x110E1F) : UIColor(hex: 0xF7F6F1)))
                    .frame(width: far * 2, height: far * 2)
                    .scaleEffect(reveal.grown ? 1 : 0.001)
                    .position(reveal.origin)
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// «المظهر»: automatic, light or dark, each a big target with its icon.
struct ThemeSwitcherCard: View {
    @ObservedObject private var center = ThemeCenter.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "paintpalette").foregroundStyle(Palette.brand)
                Text("المظهر").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                Spacer()
                Text(center.mode == .system ? "يتبع إعداد الجهاز" : "ثابت على هذا الجهاز").font(Palette.font(12)).foregroundStyle(Palette.muted)
            }
            HStack(spacing: 8) {
                ForEach(ThemeMode.allCases) { mode in
                    GeometryReader { proxy in
                        let selected = center.mode == mode
                        Button {
                            Feel.select()
                            let frame = proxy.frame(in: .global)
                            center.choose(mode, at: CGPoint(x: frame.midX, y: frame.midY))
                        } label: {
                            VStack(spacing: 5) {
                                Image(systemName: mode.icon).font(.system(size: 20, weight: .semibold))
                                Text(mode.label).font(Palette.font(13, bold: true)).lineLimit(1).minimumScaleFactor(0.8)
                            }
                            .foregroundStyle(selected ? .white : Palette.ink)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(selected ? Palette.brand : Palette.canvas, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? Palette.brand : Palette.sand))
                            .contentShape(RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("theme.\(mode.rawValue)")
                    }
                    .frame(minHeight: 66)
                }
            }
        }
        .padding(16).background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: center.mode)
    }
}

// MARK: - Small pieces

/// A sheet's or dialog's verdict line: a quiet coloured card.
struct NoticeLine: View {
    let text: String
    var good = true
    var body: some View {
        Label(text, systemImage: good ? "checkmark.circle.fill" : "info.circle.fill")
            .font(Palette.font(14, bold: true)).foregroundStyle(good ? Palette.greenDeep : Palette.danger)
            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .background(good ? Palette.greenSoft : Palette.dangerSoft, in: RoundedRectangle(cornerRadius: 14))
    }
}

/// The platform's calendar (Amman) for plans and day boundaries.
let ammanCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Amman") ?? .current
    calendar.locale = Locale(identifier: "ar-u-nu-latn")
    return calendar
}()

/// "2026-12-12" on the platform calendar.
func planDate(_ text: String) -> Date? {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = ammanCalendar.timeZone; formatter.dateFormat = "yyyy-MM-dd"
    return formatter.date(from: String(text.prefix(10)))
}
func planDayKey(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = ammanCalendar.timeZone; formatter.dateFormat = "yyyy-MM-dd"
    return formatter.string(from: date)
}
func shortArabicDate(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "ar-u-nu-latn"); formatter.timeZone = ammanCalendar.timeZone; formatter.dateFormat = "d MMMM"
    return formatter.string(from: date)
}
let planDays: [(String, String)] = [("saturday", "السبت"), ("sunday", "الأحد"), ("monday", "الإثنين"), ("tuesday", "الثلاثاء"),
                                     ("wednesday", "الأربعاء"), ("thursday", "الخميس"), ("friday", "الجمعة")]
