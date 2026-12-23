import SwiftUI

/*
 * The app's own insignia (Insignia.kt), drawn in the logo's two colours in
 * place of emoji: an eight-pointed rosette — the star of the Irtiqa lattice —
 * carrying one glyph per kind of deed. Tiers are told by the rosette itself
 * (more points and rings as one rises), never by another hue.
 */

enum Glyph: String {
    case book, books, flame, target, star, crown, shield, moon, sunrise, night, mosque, seedling, tree, flower
    case hands, gift, chat, mic, video, page, cert, chair, heart, lock, check, eye, pen, bolt, trophy, calendar
    /// Drawn by hand: a ring of prayer beads with its tassel.
    case beads

    var symbol: String? {
        switch self {
        case .book: return "book"
        case .books: return "books.vertical"
        case .flame: return "flame"
        case .target: return "target"
        case .star: return "star"
        case .crown: return "crown"
        case .shield: return "shield"
        case .moon: return "moon"
        case .sunrise: return "sunrise"
        case .night: return "moon.stars"
        case .mosque: return "building.columns"
        case .seedling: return "leaf"
        case .tree: return "tree"
        case .flower: return "camera.macro"
        case .hands: return "hands.and.sparkles"
        case .gift: return "gift"
        case .chat: return "bubble.left.and.bubble.right"
        case .mic: return "mic"
        case .video: return "play.circle"
        case .page: return "doc.text"
        case .cert: return "rosette"
        case .chair: return "person.3"
        case .heart: return "heart"
        case .lock: return "lock"
        case .check: return "checkmark.circle"
        case .eye: return "eye"
        case .pen: return "square.and.pencil"
        case .bolt: return "bolt"
        case .trophy: return "trophy"
        case .calendar: return "calendar.badge.checkmark"
        case .beads: return nil
        }
    }
}

/// Which glyph a badge (by its trigger code) or a deed carries.
func glyphFor(_ code: String?, name: String? = nil) -> Glyph {
    let c = (code ?? "").uppercased()
    func number() -> Int { Int(c.split(separator: "_").last ?? "") ?? 0 }
    if c.isEmpty { return name.map(glyphFromName) ?? .star }
    if c == "SECRET" { return .lock }
    if c.hasPrefix("LESSONS_") { return number() >= 50 ? .books : .book }
    if c == "FIRST_LESSON" || c == "LESSON" { return .book }
    if c.hasPrefix("STREAK") { return .flame }
    if c.hasPrefix("PERFECT") { return .crown }
    if c.hasPrefix("EXCELLENT") { return .star }
    if c.hasPrefix("NO_FAIL") { return .shield }
    if c.contains("QUIZ") { return .target }
    if c == "NIGHT_OWL" || c == "POST_ISHA" { return .night }
    if ["EARLY_BIRD", "POST_FAJR", "POST_ASR"].contains(c) { return .sunrise }
    if c == "FRIDAY_LEARNER" { return .mosque }
    if c == "MONDAY_THURSDAY" || c == "RAMADAN_LEARNER" { return .moon }
    if c == "DHUL_HIJJAH_TEN" { return .star }
    if c == "LESSON_NOTE" { return .pen }
    if c.hasPrefix("COMMENTS") || c.hasPrefix("CHATTER") { return .chat }
    if c.hasPrefix("AUDIO") { return .mic }
    if c.hasPrefix("WATCHED") { return .video }
    if c.hasPrefix("READ_") { return .page }
    if c.hasPrefix("TASBIH") { return .beads }
    if c == "GARDEN_FIRST_TREE" { return .seedling }
    if c.hasPrefix("GARDEN_10") { return .tree }
    if c == "GARDEN_BLOOM" { return .flower }
    if c == "GARDEN_VISITOR" || c == "GARDEN_DUA" { return .hands }
    if c.contains("GIFT") { return .gift }
    if c == "STUDY_BUDDY" || c == "INTENTION_SEALED" { return .heart }
    if c.hasPrefix("DIWAN") { return .chair }
    if c.contains("CERT") { return .cert }
    if c == "PROFILE_COMPLETE" { return .check }
    if c.hasPrefix("ATTENTIVE") { return .eye }
    if c == "DAILY" { return .calendar }
    if c == "CHALLENGE" || c == "TASK" { return .target }
    if c == "LEVEL" || c == "TIER" { return .trophy }
    return name.map(glyphFromName) ?? .star
}

private func glyphFromName(_ name: String) -> Glyph {
    if name.contains("درس") || name.contains("دروس") { return .book }
    if name.contains("سلسل") || name.contains("متتال") { return .flame }
    if name.contains("اختبار") { return .target }
    if name.contains("تسبيح") { return .beads }
    if name.contains("بستان") || name.contains("شجر") { return .tree }
    if name.contains("شهاد") { return .cert }
    return .star
}

/// A badge's glyph and level (the strongest badges get a fuller rosette).
func badgeGlyph(_ badge: JSON) -> Glyph { glyphFor(badge["code"].text.nonempty ?? (badge["secret"].flag ? "SECRET" : nil), name: badge["name"].text) }
func badgeLevel(_ badge: JSON) -> Int {
    let points = badge["points"].int
    return points >= 100 ? 3 : points >= 50 ? 2 : 1
}

/// The four tiers as rosettes that grow: برونزي، فضي، ذهبي، ألماسي.
func tierLevel(_ code: String?) -> Int {
    switch (code ?? "").uppercased() {
    case "SILVER": return 2
    case "GOLD": return 3
    case "DIAMOND": return 4
    default: return 1
    }
}
func tierGlyph(_ code: String?) -> Glyph {
    switch tierLevel(code) {
    case 4: return .crown
    case 3: return .trophy
    case 2: return .star
    default: return .seedling
    }
}

private func rosettePath(points: Int, outer: CGFloat, inner: CGFloat, center: CGPoint, rotation: Double = 0) -> Path {
    var path = Path()
    for i in 0..<(points * 2) {
        let r = i % 2 == 0 ? outer : inner
        let a = Double.pi * Double(i) / Double(points) - Double.pi / 2 + rotation
        let p = CGPoint(x: center.x + r * CGFloat(cos(a)), y: center.y + r * CGFloat(sin(a)))
        if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
    }
    path.closeSubpath()
    return path
}

/// One insignia. `earned` false draws it quiet (sand, the glyph faint);
/// `progress` adds a green arc of the way already done; `level` 1–4 adds
/// rings and points (tiers and the strongest badges).
struct Insignia: View {
    let glyph: Glyph
    var size: CGFloat = 56
    var earned = true
    var progress: Double? = nil
    var level = 1
    var body: some View {
        ZStack {
            Canvas { context, canvasSize in
                let c = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
                let r = min(canvasSize.width, canvasSize.height) / 2
                let points = level == 1 ? 8 : level == 2 ? 10 : level == 3 ? 12 : 16
                let indigo = Palette.brand, green = Palette.green, sand = Palette.sand
                if level >= 3 {
                    context.fill(rosettePath(points: points, outer: r, inner: r * 0.8, center: c, rotation: Double.pi / Double(points)),
                                 with: .color(earned ? green : sand))
                }
                let face = rosettePath(points: points, outer: r * (level >= 3 ? 0.93 : 1), inner: r * 0.78, center: c)
                context.fill(face, with: .linearGradient(Gradient(colors: earned ? [indigo, indigo.opacity(0.82)] : [sand, sand.opacity(0.7)]),
                                                         startPoint: .zero, endPoint: CGPoint(x: canvasSize.width, y: canvasSize.height)))
                let disk = Path(ellipseIn: CGRect(x: c.x - r * 0.6, y: c.y - r * 0.6, width: r * 1.2, height: r * 1.2))
                context.fill(disk, with: .color(Palette.paper))
                context.stroke(disk, with: .color(earned ? green : sand), lineWidth: r * 0.07)
                if level >= 2 {
                    context.stroke(Path(ellipseIn: CGRect(x: c.x - r * 0.5, y: c.y - r * 0.5, width: r, height: r)),
                                   with: .color(earned ? indigo.opacity(0.35) : sand), lineWidth: r * 0.03)
                }
                if level >= 4 {
                    for i in 0..<8 {
                        let a = Double.pi / 4 * Double(i) - Double.pi / 2
                        let p = CGPoint(x: c.x + r * 0.7 * CGFloat(cos(a)), y: c.y + r * 0.7 * CGFloat(sin(a)))
                        context.fill(Path(ellipseIn: CGRect(x: p.x - r * 0.045, y: p.y - r * 0.045, width: r * 0.09, height: r * 0.09)), with: .color(earned ? green : sand))
                    }
                }
                if let progress, !earned, progress > 0 {
                    var arc = Path()
                    arc.addArc(center: c, radius: r * 0.6, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * min(1, progress)), clockwise: false)
                    context.stroke(arc, with: .color(green), style: StrokeStyle(lineWidth: r * 0.09, lineCap: .round))
                }
                if glyph == .beads {
                    let br = r * 0.27, bc = CGPoint(x: c.x, y: c.y - r * 0.1)
                    let tone = earned ? indigo : sand
                    for i in 0..<11 {
                        let a = 2 * Double.pi * Double(i) / 11 - Double.pi / 2 + Double.pi / 11
                        let p = CGPoint(x: bc.x + br * CGFloat(cos(a)), y: bc.y + br * 0.9 * CGFloat(sin(a)) - br * 0.1)
                        context.fill(Path(ellipseIn: CGRect(x: p.x - br * 0.2, y: p.y - br * 0.2, width: br * 0.4, height: br * 0.4)), with: .color(tone))
                    }
                    var tassel = Path(); tassel.move(to: CGPoint(x: bc.x, y: bc.y + br * 0.8)); tassel.addLine(to: CGPoint(x: bc.x, y: bc.y + br * 1.45))
                    context.stroke(tassel, with: .color(tone), style: StrokeStyle(lineWidth: br * 0.16, lineCap: .round))
                    context.fill(Path(ellipseIn: CGRect(x: bc.x - br * 0.25, y: bc.y + br * 1.25, width: br * 0.5, height: br * 0.5)), with: .color(tone))
                }
            }
            if let symbol = glyph.symbol {
                Image(systemName: symbol).font(.system(size: size * 0.3, weight: .semibold))
                    .foregroundStyle(earned ? Palette.brand : Palette.muted.opacity(0.7))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct TierEmblem: View {
    let code: String?
    var size: CGFloat = 46
    var earned = true
    var body: some View { Insignia(glyph: tierGlyph(code), size: size, earned: earned, level: tierLevel(code)) }
}

/// A small glyph and a number, in place of «🔥 5» in text lines.
struct GlyphCount: View {
    let glyph: Glyph
    let text: String
    var color: Color = Palette.brand
    var body: some View {
        HStack(spacing: 4) {
            if glyph == .beads { Insignia(glyph: glyph, size: 18) }
            else if let symbol = glyph.symbol { Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(color) }
            Text(text).font(Palette.font(14, bold: true)).foregroundStyle(color)
        }
    }
}
