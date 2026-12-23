import WidgetKit
import SwiftUI
import UIKit

/// The student's day on the home screen, as on Android: the lesson to study, how many
/// lessons and quizzes wait, and the next lesson. Cairo, dark indigo from the logo,
/// and every text shown whole: it wraps and shrinks instead of being cut off.
@main struct ErteqaaWidgetBundle: WidgetBundle {
    var body: some Widget { LearningWidget() }
}

struct LearningWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ErteqaaLearning", provider: LearningProvider()) { entry in
            LearningWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("يومك الدراسي")
        .description("الدرس المطلوب، وما ينتظرك من دروس واختبارات.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

struct LearningEntry: TimelineEntry { let date: Date; let snapshot: WidgetSnapshot }

struct LearningProvider: TimelineProvider {
    func placeholder(in context: Context) -> LearningEntry { LearningEntry(date: Date(), snapshot: .preview) }
    func getSnapshot(in context: Context, completion: @escaping (LearningEntry) -> Void) {
        completion(LearningEntry(date: Date(), snapshot: context.isPreview ? .preview : WidgetStore.read()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LearningEntry>) -> Void) {
        // The app writes fresh data whenever it runs or refreshes in the background.
        completion(Timeline(entries: [LearningEntry(date: Date(), snapshot: WidgetStore.read())], policy: .after(Date(timeIntervalSinceNow: 30 * 60))))
    }
}

enum WidgetPalette {
    static let top = Color(red: 36 / 255, green: 29 / 255, blue: 92 / 255)
    static let bottom = Color(red: 60 / 255, green: 50 / 255, blue: 136 / 255)
    static let green = Color(red: 0x5F / 255, green: 0xAA / 255, blue: 0x43 / 255)
    static let soft = Color.white.opacity(0.72)
    static let tile = Color.white.opacity(0.1)
    static let greenTile = green.opacity(0.2)
    /// Cairo is a variable font; the weight is set on its axis.
    static func cairo(_ size: CGFloat, weight: CGFloat = 400) -> Font {
        guard let base = UIFont(name: "Cairo-Regular", size: size) else { return .system(size: size, weight: weight >= 600 ? .bold : .regular) }
        let axis = UIFontDescriptor.AttributeName(rawValue: "NSCTFontVariationAttribute")
        let descriptor = base.fontDescriptor.addingAttributes([axis: [0x77676874: weight]])
        return Font(UIFont(descriptor: descriptor, size: size) as CTFont)
    }
}

struct LearningWidgetView: View {
    let snapshot: WidgetSnapshot
    @Environment(\.widgetFamily) private var family
    private var lessonURL: URL {
        if let id = snapshot.lessonID, let url = URL(string: "erteqaa://lesson/\(id)") { return url }
        return URL(string: snapshot.loggedIn ? "erteqaa://lessons" : "erteqaa://login")!
    }
    var body: some View {
        content
            .environment(\.layoutDirection, .rightToLeft)
            .widgetURL(lessonURL)
            .containerBackground(for: .widget) {
                LinearGradient(colors: [WidgetPalette.top, WidgetPalette.bottom], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
    }
    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryInline:
            Text(snapshot.loggedIn ? "\(snapshot.label): \(snapshot.title)" : snapshot.title).minimumScaleFactor(0.5)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text(snapshot.label).font(.caption2.bold()).widgetAccentable()
                Text(snapshot.title).font(.headline).lineLimit(3).minimumScaleFactor(0.45)
            }.frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium: medium
        default: small
        }
    }
    private var header: some View {
        HStack(spacing: 6) {
            BrandMark().frame(width: 15, height: 15)
            Text("الارتقاء").font(WidgetPalette.cairo(12, weight: 700)).foregroundStyle(.white)
            Spacer(minLength: 4)
            if snapshot.loggedIn && snapshot.todayPending > 0 {
                Text("اليوم: \(snapshot.todayPending)").font(WidgetPalette.cairo(10, weight: 600)).foregroundStyle(.white)
                    .padding(.horizontal, 7).padding(.vertical, 2).background(WidgetPalette.tile, in: Capsule())
            }
        }
    }
    private var lesson: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(snapshot.label).font(WidgetPalette.cairo(11, weight: 600)).foregroundStyle(WidgetPalette.green).lineLimit(1).minimumScaleFactor(0.6)
            Text(snapshot.title).font(WidgetPalette.cairo(family == .systemSmall ? 16 : 17, weight: 700)).foregroundStyle(.white)
                .lineLimit(4).minimumScaleFactor(0.35).fixedSize(horizontal: false, vertical: false)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            lesson
            if snapshot.loggedIn {
                HStack(spacing: 6) {
                    metric(snapshot.pending, "متبقية", WidgetPalette.tile, .white)
                    metric(snapshot.quizzes, "اختبارات", WidgetPalette.greenTile, WidgetPalette.green)
                }.frame(height: 38)
            }
        }.padding(12)
    }
    private var medium: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            HStack(alignment: .top, spacing: 10) {
                lesson
                if snapshot.loggedIn {
                    VStack(spacing: 6) {
                        metric(snapshot.pending, "دروس متبقية", WidgetPalette.tile, .white)
                        Link(destination: URL(string: "erteqaa://quizzes")!) { metric(snapshot.quizzes, "اختبارات", WidgetPalette.greenTile, WidgetPalette.green) }
                    }.frame(width: 92)
                }
            }
            if let next = snapshot.nextTitle {
                Rectangle().fill(.white.opacity(0.15)).frame(height: 0.8)
                HStack(spacing: 6) {
                    Circle().fill(WidgetPalette.green).frame(width: 5, height: 5)
                    Text("التالي · \(next)").font(WidgetPalette.cairo(11)).foregroundStyle(WidgetPalette.soft).lineLimit(2).minimumScaleFactor(0.5)
                }
            }
        }.padding(14)
    }
    private func metric(_ value: Int, _ label: String, _ fill: Color, _ color: Color) -> some View {
        VStack(spacing: 0) {
            Text("\(value)").font(WidgetPalette.cairo(17, weight: 700)).foregroundStyle(color).minimumScaleFactor(0.5)
            Text(label).font(WidgetPalette.cairo(9, weight: 600)).foregroundStyle(WidgetPalette.soft).lineLimit(1).minimumScaleFactor(0.5)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(.horizontal, 3).background(fill, in: RoundedRectangle(cornerRadius: 11))
            .accessibilityElement(children: .combine)
    }
}

/// The rising bars and green curve of the logo, drawn in white for the dark widget.
struct BrandMark: View {
    var body: some View {
        Canvas { context, size in
            let s = size.width, bar = s * 0.13, gap = s * 0.065, floor = s * 0.86
            for (index, ratio) in ([0.28, 0.43, 0.58, 0.73] as [CGFloat]).enumerated() {
                let x = CGFloat(index) * (bar + gap)
                context.fill(Path(roundedRect: CGRect(x: x, y: floor - s * ratio, width: bar, height: s * ratio), cornerRadius: bar * 0.35), with: .color(.white))
            }
            var curve = Path()
            curve.move(to: CGPoint(x: 0, y: s * 0.45))
            curve.addCurve(to: CGPoint(x: s * 0.62, y: s * 0.30), control1: CGPoint(x: s * 0.27, y: s * 0.52), control2: CGPoint(x: s * 0.40, y: s * 0.20))
            curve.addCurve(to: CGPoint(x: s, y: s * 0.18), control1: CGPoint(x: s * 0.75, y: s * 0.36), control2: CGPoint(x: s * 0.84, y: s * 0.14))
            context.stroke(curve, with: .color(WidgetPalette.green), style: StrokeStyle(lineWidth: s * 0.075, lineCap: .round))
        }.accessibilityHidden(true)
    }
}
