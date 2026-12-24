import SwiftUI

/*
 * «محفزاتي»: points, level and tier, the real streak, badges with their
 * progress, challenges, the batch honour board, today's quests — and the
 * achievements still waiting to be celebrated on screen. Everything comes from
 * /api/mobile/motivation; the server owns every rule (Motivation.kt).
 */

struct PlanLine: Identifiable, Hashable {
    let id: String
    let source: String
    let text: String
}

@MainActor final class MotivationCenter: ObservableObject {
    static let shared = MotivationCenter()
    @Published private(set) var value: JSON = .null
    @Published private(set) var error: String?
    @Published private(set) var refreshing = false
    /// The rewards store and the supervisors' weekly plans (?view=extras).
    @Published private(set) var extras: JSON = .null
    /// Achievements waiting to be shown, oldest first.
    @Published private(set) var queue: [JSON] = []
    private var shown = Set<String>()

    var ready: Bool { value.exists }
    var points: JSON { value["points"] }
    var streak: JSON { value["streak"] }
    var badges: [JSON] { value["badges"].rows }
    var earnedBadges: Int { badges.filter(Self.earned).count }
    var challenges: [JSON] { value["challenges"].rows }
    var openChallenges: Int { challenges.filter { $0["status"].text == "OPEN" }.count + value["quick_challenges"].rows.filter { !$0["done"].flag }.count }
    var myRank: Int? { value["board"]["my_rank"].exists ? value["board"]["my_rank"].int : nil }
    var levelProgress: Double {
        let floor = points["level_floor"].double, ceiling = points["level_ceiling"].double, total = points["total"].double
        return ceiling <= floor ? 1 : min(1, max(0, (total - floor) / (ceiling - floor)))
    }
    /// The locked badge closest to being earned: the next goal to show.
    var nextBadge: JSON? {
        badges.filter { !Self.earned($0) && !$0["secret"].flag && $0["progress"]["target"].int > 0 }
            .max { Self.progress($0) < Self.progress($1) }
    }
    static func earned(_ badge: JSON) -> Bool { badge["earned_at"].double > 0 }
    static func progress(_ item: JSON) -> Double {
        let target = item["progress"]["target"].double
        return target <= 0 ? 0 : min(1, item["progress"]["current"].double / target)
    }
    /// What the student's supervisors planned for today, from the weekly plans.
    var todayPlan: [PlanLine] {
        let today = ammanCalendar.startOfDay(for: Date())
        let weekday = ammanCalendar.component(.weekday, from: today) // 1 = Sunday
        let key = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"][weekday - 1]
        return extras["weekly"].rows.compactMap { plan in
            guard let start = planDate(plan["week_start"].text),
                  let end = ammanCalendar.date(byAdding: .day, value: 7, to: start), today >= start, today < end else { return nil }
            let text = plan["days"][key].text
            guard !text.isEmpty else { return nil }
            return PlanLine(id: plan.id + key, source: "\(plan["program_name"].text) · \(plan["supervisor_name"].text)", text: text)
        }
    }

    func refresh(_ session: Session) async {
        guard !refreshing, let owner = session.token else { return }
        if !value.exists, !session.demo {
            let cached = SnapshotStore.read("motivation", token: owner)
            if cached.exists { value = cached.setting("events", .array([])) }
        }
        refreshing = true
        defer { refreshing = false }
        do {
            let fresh = try await session.call("/api/mobile/motivation")
            guard session.token == owner else { return }
            value = fresh; error = nil
            enqueue(fresh["events"].rows)
            if !session.demo { SnapshotStore.save(fresh.setting("events", .array([])), name: "motivation", token: owner) }
            if let more = try? await session.call("/api/mobile/motivation?view=extras"), session.token == owner { extras = more }
        } catch {
            if !value.exists { self.error = "تعذّر إحضار محفزاتك الآن. تحقق من الاتصال ثم اسحب للتحديث." }
        }
    }
    /// Light check for new celebrations only (after a lesson or a quiz).
    func poll(_ session: Session) async {
        guard let owner = session.token, !session.demo,
              let json = try? await session.call("/api/mobile/motivation?events=1"), session.token == owner else { return }
        enqueue(json["events"].rows)
        if json["points"].exists, value.exists {
            var p = points
            for key in ["total", "level", "level_floor", "level_ceiling"] where json["points"][key].exists { p = p.setting(key, json["points"][key]) }
            value = value.setting("points", p)
        }
    }
    func reloadExtras(_ session: Session) async throws {
        let owner = session.token
        let more = try await session.call("/api/mobile/motivation?view=extras")
        if session.token == owner { extras = more }
    }
    private func enqueue(_ events: [JSON]) {
        let fresh = events.filter { event in !shown.contains(event.id) && !queue.contains { $0.id == event.id } }
            .sorted { $0["created_at"].double < $1["created_at"].double }
        if !fresh.isEmpty { queue += fresh }
    }
    /// The card on screen was seen: drop it and tell the server.
    func dismiss(_ id: String, _ session: Session) {
        shown.insert(id)
        queue.removeAll { $0.id == id }
        Task { _ = try? await session.call("/api/mobile/motivation", body: ["action": .string("seen"), "ids": .array([.string(id)])]) }
    }
    /// "Later": everything waiting is marked seen at once.
    func dismissAll(_ session: Session) {
        let ids = queue.map(\.id)
        ids.forEach { shown.insert($0) }
        queue = []
        guard !ids.isEmpty else { return }
        Task { _ = try? await session.call("/api/mobile/motivation", body: ["action": .string("seen"), "ids": .array(ids.map { .string($0) })]) }
    }
    func answerQuick(_ id: String, answer: JSON, _ session: Session) async throws -> JSON {
        let result = try await session.call("/api/mobile/motivation", body: ["action": .string("quick_answer"), "challenge_id": .string(id), "answer": answer])
        await refresh(session); await poll(session)
        return result
    }
    func claimDaily(_ session: Session) async throws -> Int {
        let result = try await session.call("/api/mobile/motivation", body: ["action": .string("daily_claim")])
        await refresh(session)
        return result["points"].int
    }
    func claimReward(_ id: String, _ session: Session) async throws {
        _ = try await session.call("/api/mobile/motivation", body: ["action": .string("reward_claim"), "reward_id": .string(id)])
        await refresh(session)
    }
    func submitTask(_ id: String, proof: String, _ session: Session) async throws {
        _ = try await session.call("/api/mobile/motivation", body: ["action": .string("task_submit"), "task_id": .string(id), "proof_text": .string(proof)])
        await refresh(session)
    }
    func clear() { value = .null; extras = .null; queue = []; shown = []; error = nil }
}

// MARK: - The screen

struct MotivationScreen: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var session: Session
    @ObservedObject private var center = MotivationCenter.shared
    @State private var badgeFilter = 0
    @State private var page = 0
    @State private var openBadge: JSON?
    @State private var submitting: JSON?
    var body: some View {
        Group {
            if center.ready { content }
            else if let error = center.error {
                VStack(spacing: 12) {
                    EmptyState(title: "تعذّر التحميل", subtitle: error, icon: "wifi.exclamationmark")
                    Button("إعادة المحاولة") { Task { await center.refresh(session) } }.font(Palette.font(15, bold: true))
                }.padding(20)
            } else { BrandLoading(text: "نجمع إنجازاتك…") }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Palette.canvas)
        .navigationTitle("محفزاتي").navigationBarTitleDisplayMode(.inline)
        // The purple card passing under the bar must not turn it black.
        .toolbarBackground(Palette.canvas, for: .navigationBar).toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(scheme, for: .navigationBar)
        .task { await center.refresh(session) }
        .sheet(item: $openBadge) { badge in BadgeSheet(badge: badge).presentationDetents([.medium]) }
        .sheet(item: $submitting) { task in SubmitTaskSheet(task: task).presentationDetents([.medium, .large]) }
    }

    private var content: some View {
        let m = center.value
        let open = center.challenges.filter { ["OPEN", "SUBMITTED", "REJECTED"].contains($0["status"].text) }
            .sorted { ($0["due_at"].double > 0 ? $0["due_at"].double : .greatestFiniteMagnitude) < ($1["due_at"].double > 0 ? $1["due_at"].double : .greatestFiniteMagnitude) }
        let done = center.challenges.filter { $0["status"].text == "APPROVED" }
        let quick = m["quick_challenges"].rows
        let live = quick.filter { !$0["done"].flag }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12, pinnedViews: [.sectionHeaders]) {
                LevelHero(name: session.user["full_name"].text, m: m, progress: center.levelProgress, badges: center.earnedBadges).entrance(0)
                // Four calm pages instead of one endless one: today, challenges, badges, the board.
                Section {
                    switch page {
                    case 0:
                        if !m["bonus"]["label"].text.isEmpty {
                            HStack(spacing: 10) {
                                Insignia(glyph: .star, size: 34)
                                Text(m["bonus"]["label"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.greenDeep)
                                Spacer(minLength: 0)
                            }.padding(14).background(Palette.greenSoft, in: RoundedRectangle(cornerRadius: 18))
                        }
                        if m["daily"].exists { DailyQuestsCard().entrance(1) }
                        StreakCard(streak: m["streak"]).entrance(2)
                        if let next = center.nextBadge {
                            Button { openBadge = next } label: { NextGoal(badge: next) }.buttonStyle(PressStyle()).entrance(3)
                        }
                        if !open.isEmpty || !live.isEmpty {
                            PageLink(glyph: .target, text: challengeSubtitle(open: open, quick: quick), action: "التحديات") { withAnimation(.snappy) { page = 1 } }
                        }
                    case 1:
                        if center.challenges.isEmpty && quick.isEmpty {
                            EmptyMotivation(glyph: .target, title: "لا تحديات الآن", detail: "يضيفها مشرفك ومدير البرنامج؛ ستجدها هنا فور نشرها.")
                        }
                        if !live.isEmpty {
                            SectionHeading(title: "تحدٍّ سريع الآن", subtitle: "أول من يجيب يفوز")
                            ForEach(live) { item in QuickChallengeCard(item: item) }
                        }
                        if !open.isEmpty {
                            SectionHeading(title: "تحدياتك ومهامك", subtitle: "الأقرب موعدًا أولًا")
                            ForEach(open) { item in ChallengeCard(item: item) { submitting = item } }
                        }
                        let past = quick.filter { $0["done"].flag }
                        if !past.isEmpty || !done.isEmpty { SectionHeading(title: "ما أنجزته") }
                        if !done.isEmpty { DoneChallenges(done: done) }
                        ForEach(past) { item in QuickChallengeCard(item: item) }
                    case 2:
                        TierRoad(points: m["points"])
                        SectionHeading(title: "الأوسمة", subtitle: "\(center.earnedBadges) من \(center.badges.count) — اضغط على أي وسام لترى شرطه")
                        HStack(spacing: 8) {
                            ForEach(Array(["الكل", "نلتها", "قريبة"].enumerated()), id: \.offset) { index, label in
                                StaffChip(title: label, selected: badgeFilter == index) { withAnimation(.snappy) { badgeFilter = index } }
                            }
                        }
                        if shownBadges.isEmpty {
                            EmptyMotivation(glyph: .cert, title: badgeFilter == 1 ? "لم تنل وسامًا بعد" : "لا أوسمة هنا", detail: "أول وسام قريب: أتمّ درسًا اليوم.")
                        }
                        EvenRows(items: shownBadges) { badge in
                            Button { openBadge = badge } label: { BadgeTile(badge: badge) }.buttonStyle(PressStyle())
                        }
                    default:
                        if !m["board"]["top"].rows.isEmpty { HonourBoard(board: m["board"]) }
                        else { EmptyMotivation(glyph: .trophy, title: "لوحة الشرف فارغة بعد", detail: "تظهر حين يبدأ زملاء دفعتك بجمع النقاط.") }
                        StatsStrip(stats: m["stats"])
                    }
                } header: {
                    MotivationPages(selected: page, pages: [("اليوم", 0), ("التحديات", open.count + live.count), ("الأوسمة", 0), ("الترتيب", 0)]) { index in
                        withAnimation(.snappy) { page = index }
                    }
                    .padding(.vertical, 4).background(Palette.canvas)
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 10).padding(.bottom, 24)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .refreshable { await center.refresh(session) }
        .accessibilityIdentifier("motivation.list")
    }

    private func challengeSubtitle(open: [JSON], quick: [JSON]) -> String {
        let waiting = open.count + quick.filter { !$0["done"].flag }.count
        if waiting == 0 { return "أنجزت كل التحديات المتاحة" }
        return arabicCount(waiting, one: "تحدٍّ واحد", two: "تحدّيان", few: "تحديات", many: "تحديًا") + " بانتظارك"
    }

    private var shownBadges: [JSON] {
        switch badgeFilter {
        case 1: return center.badges.filter(MotivationCenter.earned)
        case 2: return center.badges.filter { !MotivationCenter.earned($0) }.sorted { MotivationCenter.progress($0) > MotivationCenter.progress($1) }
        default: return center.badges
        }
    }
}

struct LevelHero: View {
    let name: String
    let m: JSON
    let progress: Double
    var badges = 0
    var body: some View {
        let p = m["points"]
        HeroCard {
            HStack(alignment: .center, spacing: 16) {
                LevelRing(progress: progress, level: max(1, p["level"].int), size: 96)
                VStack(alignment: .leading, spacing: 3) {
                    Text(greetingName(name) ?? "رحلتك").font(Palette.font(14, bold: true)).foregroundStyle(Palette.onPurple)
                    Text("\(p["total"].int)").font(Palette.font(38, bold: true)).foregroundStyle(.white).monospacedDigit()
                        .contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.5)
                    Text("نقطة في رحلتك").font(Palette.font(13)).foregroundStyle(.white.opacity(0.92))
                }
                Spacer(minLength: 0)
            }
            FlowLayout {
                HeroChip(text: p["tier"]["label"].text.nonempty ?? "برونزي", glyph: tierGlyph(p["tier"]["code"].text))
                HeroChip(text: "\(m["streak"]["current"].int) \(dayWord(m["streak"]["current"].int))", glyph: .flame)
                HeroChip(text: "\(badges)", glyph: .cert)
                let left = max(0, p["level_ceiling"].int - p["total"].int)
                if left > 0 { HeroChip(text: "\(left) للمستوى التالي") }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct HeroChip: View {
    let text: String
    var glyph: Glyph? = nil
    var body: some View {
        HStack(spacing: 4) {
            if let symbol = glyph?.symbol { Image(systemName: symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.green) }
            Text(text).font(Palette.font(12, bold: true)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 10).padding(.vertical, 6).background(.white.opacity(0.14), in: Capsule())
    }
}

/// The page switch under the hero: four pills, the active one filled with the logo indigo.
struct MotivationPages: View {
    let selected: Int
    let pages: [(String, Int)]
    var onPick: (Int) -> Void
    @Namespace private var space
    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(pages.enumerated()), id: \.offset) { index, page in
                let on = index == selected
                Button { if !on { Feel.select() }; onPick(index) } label: {
                    HStack(spacing: 5) {
                        Text(page.0).font(Palette.font(14, bold: true)).lineLimit(1).minimumScaleFactor(0.75)
                        if page.1 > 0 {
                            Text("\(page.1)").font(Palette.font(11, bold: true)).foregroundStyle(on ? Palette.brand : .white)
                                .padding(.horizontal, 6).background(on ? Color.white : Palette.greenFill, in: Capsule())
                        }
                    }
                    .foregroundStyle(on ? .white : Palette.muted)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background { if on { RoundedRectangle(cornerRadius: 14).fill(Palette.brand).matchedGeometryEffect(id: "page", in: space) } }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("motivation.page.\(index)")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(4).background(Palette.paper, in: RoundedRectangle(cornerRadius: 18))
    }
}

struct PageLink: View {
    let glyph: Glyph
    let text: String
    let action: String
    var onTap: () -> Void
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Insignia(glyph: glyph, size: 36)
                Text(text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.brand)
                Spacer()
                Text(action).font(Palette.font(13, bold: true)).foregroundStyle(Palette.brand)
                Image(systemName: "chevron.left").foregroundStyle(Palette.brand)
            }
            .padding(.horizontal, 14).padding(.vertical, 12).background(Palette.indigoSoft, in: RoundedRectangle(cornerRadius: 20))
        }.buttonStyle(PressStyle())
    }
}

struct EmptyMotivation: View {
    let glyph: Glyph
    let title: String
    let detail: String
    var body: some View {
        VStack(spacing: 6) {
            Insignia(glyph: glyph, size: 86, earned: false)
            Text(title).font(Palette.font(18, bold: true)).foregroundStyle(Palette.ink).multilineTextAlignment(.center).padding(.top, 6)
            Text(detail).font(Palette.font(13)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).padding(28)
    }
}

func dayWord(_ n: Int) -> String { (3...10).contains(n) ? "أيام" : "يومًا" }

/// «درجات الارتقاء»: the tiers on one road, the current one lit.
struct TierRoad: View {
    let points: JSON
    var body: some View {
        let tiers = points["tiers"].rows
        let current = points["tier"]["code"].text
        let total = points["total"].int
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("درجات الارتقاء").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                Spacer()
                if points["next_tier"].exists {
                    Text("بقي \(pointCount(points["next_tier"]["remaining"].int)) لتبلغ الدرجة \(points["next_tier"]["label"].text)")
                        .font(Palette.font(12, bold: true)).foregroundStyle(Palette.greenDeep)
                }
            }
            HStack(spacing: 4) {
                ForEach(Array(tiers.enumerated()), id: \.offset) { _, tier in
                    let reached = total >= tier["min"].int
                    let here = tier["code"].text == current
                    VStack(spacing: 4) {
                        TierEmblem(code: tier["code"].text, size: here ? 50 : 40, earned: reached)
                        Capsule().fill(reached ? Palette.green : Palette.sand).frame(height: 5)
                        Text(tier["label"].text).font(Palette.font(11, bold: here)).foregroundStyle(here ? Palette.brand : Palette.muted).lineLimit(1).minimumScaleFactor(0.7)
                        Text("\(tier["min"].int)").font(Palette.font(10)).foregroundStyle(Palette.muted)
                    }.frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(tier["label"].text)\(here ? "، درجتك الحالية" : reached ? "، بلغتها" : "، من \(pointCount(tier["min"].int))")")
                }
            }
        }
        .padding(16).background(Palette.paper, in: RoundedRectangle(cornerRadius: 24))
    }
}

/// The streak and the last five weeks, a dot per day.
struct StreakCard: View {
    let streak: JSON
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let current = streak["current"].int
        let days = Array(streak["calendar"].rows.suffix(35))
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "flame").font(.system(size: 28, weight: .semibold)).foregroundStyle(current > 0 ? Palette.greenDeep : Palette.muted)
                    .scaleEffect(pulse && current > 0 ? 1.12 : 1)
                VStack(alignment: .leading, spacing: 1) {
                    Text(current > 0 ? arabicCount(current, one: "يوم واحد في السلسلة", two: "يومان متتاليان", few: "أيام متتالية", many: "يومًا متتاليًا") : "ابدأ سلسلتك اليوم").font(Palette.font(17, bold: true)).foregroundStyle(Palette.ink)
                    Text(streak["today_done"].flag ? "أنجزت اليوم، أحسنت" : "أتمّ درسًا اليوم لتبقى السلسلة").font(Palette.font(13))
                        .foregroundStyle(streak["today_done"].flag ? Palette.greenDeep : Palette.muted)
                }
                Spacer()
                VStack(spacing: 0) {
                    Text("\(streak["best"].int)").font(Palette.font(20, bold: true)).foregroundStyle(Palette.brand)
                    Text("الأطول").font(Palette.font(11)).foregroundStyle(Palette.muted)
                }
            }
            if !days.isEmpty {
                VStack(spacing: 5) {
                    ForEach(0..<((days.count + 6) / 7), id: \.self) { week in
                        HStack(spacing: 5) {
                            ForEach(0..<7, id: \.self) { slot in
                                let day = days[safe: week * 7 + slot]
                                let done = day?["done"].flag ?? false
                                RoundedRectangle(cornerRadius: 5).fill(done ? Palette.green : Palette.canvas)
                                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(Palette.sand.opacity(done ? 0 : 1)))
                                    .frame(height: 16).opacity(day == nil ? 0 : 1)
                            }
                        }
                    }
                }.accessibilityElement(children: .ignore)
                    .accessibilityLabel("أنجزت في \(days.filter { $0["done"].flag }.count) من آخر \(days.count) يومًا")
                Text("آخر خمسة أسابيع").font(Palette.font(11)).foregroundStyle(Palette.muted)
            }
        }
        .padding(16).background(Palette.paper, in: RoundedRectangle(cornerRadius: 24))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatCount(5, autoreverses: true)) { pulse = true }
        }
    }
}

struct NextGoal: View {
    let badge: JSON
    var body: some View {
        HStack(spacing: 14) {
            BadgeMedal(badge: badge, size: 58)
            VStack(alignment: .leading, spacing: 4) {
                Text("هدفك التالي").font(Palette.font(12, bold: true)).foregroundStyle(Palette.greenDeep)
                Text(badge["name"].text).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                ProgressView(value: MotivationCenter.progress(badge)).tint(Palette.green)
                Text("\(badge["progress"]["current"].int) من \(badge["progress"]["target"].int)").font(Palette.font(11)).foregroundStyle(Palette.muted)
            }
            Image(systemName: "chevron.left").foregroundStyle(Palette.muted)
        }
        .padding(16).background(Palette.paper, in: RoundedRectangle(cornerRadius: 24))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Challenges

struct ChallengeCard: View {
    let item: JSON
    var submit: () -> Void
    var body: some View {
        let status = item["status"].text
        let task = !item["automatic"].flag
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: task ? "checklist" : "target").font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.brand)
                    .frame(width: 42, height: 42).background(Palette.indigoSoft, in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 2) {
                    Text(item["title"].text).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                    if !item["description"].text.isEmpty { Text(item["description"].text).font(Palette.font(13)).foregroundStyle(Palette.muted).lineLimit(3) }
                    let due = item["due_at"].double
                    if due > 0 { Text("حتى \(platformDate(due, "d MMMM · h:mm a"))").font(Palette.font(11)).foregroundStyle(Palette.muted) }
                }
                Spacer(minLength: 4)
                Text("+\(item["points"].int)").font(Palette.font(16, bold: true)).foregroundStyle(Palette.greenDeep)
            }
            if item["progress"]["target"].int > 0 {
                ProgressView(value: MotivationCenter.progress(item)).tint(Palette.green)
                Text("\(item["progress"]["current"].int) من \(item["progress"]["target"].int)").font(Palette.font(11)).foregroundStyle(Palette.muted)
            }
            if status == "SUBMITTED" {
                Label("سُلّم، بانتظار اعتماد المشرف", systemImage: "hourglass").font(Palette.font(13, bold: true)).foregroundStyle(Palette.greenDeep)
            } else if status == "REJECTED" {
                if !item["review_note"].text.isEmpty {
                    Text("ملاحظة المشرف: \(item["review_note"].text)").font(Palette.font(13)).foregroundStyle(Palette.brand)
                        .padding(10).frame(maxWidth: .infinity, alignment: .leading).background(Palette.indigoSoft, in: RoundedRectangle(cornerRadius: 14))
                }
                OutlineButton(title: "لم يُعتمد؛ عدّله وسلّمه من جديد", icon: "arrow.uturn.backward", action: submit)
            } else if task {
                StaffButton(title: "سلّم المهمة", icon: "paperplane", action: submit).accessibilityIdentifier("challenge.submit.\(item.id)")
            }
        }
        .padding(16).background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
    }
}

struct QuickChallengeCard: View {
    let item: JSON
    @EnvironmentObject private var session: Session
    @State private var text = ""
    @State private var choice: Int?
    @State private var confirm = false
    @State private var busy = false
    @State private var verdict: String?
    var body: some View {
        let q = item["question"]
        Group {
            if item["done"].flag {
                HStack(spacing: 12) {
                    Insignia(glyph: item["won"].flag ? .trophy : .bolt, size: 36, earned: item["won"].flag)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item["title"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                        Text(item["won"].flag ? "فزت في هذا التحدي" : "شاركت؛ تابع التحديات القادمة").font(Palette.font(12)).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    if item["won"].flag && item["earned"].int > 0 { Text("+\(item["earned"].int)").font(Palette.font(15, bold: true)).foregroundStyle(Palette.greenDeep) }
                }
                .padding(14).background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "bolt").font(.system(size: 20, weight: .bold)).foregroundStyle(Palette.green)
                            .frame(width: 42, height: 42).background(.white.opacity(0.14), in: Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text("تحدٍّ سريع").font(Palette.font(12, bold: true)).foregroundStyle(Palette.onPurple)
                            Text(item["title"].text).font(Palette.font(16, bold: true)).foregroundStyle(.white)
                        }
                        Spacer()
                        Text("+\(item["points"].int)").font(Palette.font(17, bold: true)).foregroundStyle(Palette.green)
                    }
                    let meta = [item["max_winners"].exists ? "\(item["winners"].int) من \(item["max_winners"].int) فائزين" : nil,
                                item["ends_at"].double > 0 ? "ينتهي \(platformDate(item["ends_at"].double, "d MMMM · h:mm a"))" : nil].compactMap { $0 }
                    if !meta.isEmpty { Text(meta.joined(separator: " · ")).font(Palette.font(12)).foregroundStyle(.white.opacity(0.92)) }
                    if q.exists {
                        Text(q["text"].text).font(Palette.font(15)).foregroundStyle(.white)
                        if q["type"].text == "TEXT" {
                            TextField("", text: $text, prompt: Text("اكتب إجابتك").foregroundStyle(.white.opacity(0.92)))
                                .font(Palette.font(15)).foregroundStyle(.white).padding(12)
                                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                        } else {
                            let options = q["type"].text == "TRUE_FALSE" ? ["صح", "خطأ"] : q["options"].rows.map(\.text)
                            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                                Button { Feel.select(); withAnimation(.snappy(duration: 0.2)) { choice = index } } label: {
                                    HStack {
                                        Image(systemName: choice == index ? "largecircle.fill.circle" : "circle")
                                        Text(option).font(Palette.font(15)).multilineTextAlignment(.leading)
                                        Spacer()
                                    }
                                    .foregroundStyle(choice == index ? Palette.logoIndigo : .white)
                                    .padding(12).background(choice == index ? Color.white : .white.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
                                }.buttonStyle(PressStyle()).accessibilityAddTraits(choice == index ? .isSelected : [])
                            }
                        }
                        Button { confirm = true } label: {
                            HStack { if busy { ErteqaaLoader(size: 18, color: Palette.logoIndigo, accent: Palette.green) }; Text("أرسل إجابتك").font(Palette.font(15, bold: true)) }
                                .frame(maxWidth: .infinity, minHeight: 46).foregroundStyle(Palette.logoIndigo).background(.white, in: RoundedRectangle(cornerRadius: 14))
                        }.buttonStyle(PressStyle()).disabled(busy || (q["type"].text == "TEXT" ? text.trimmingCharacters(in: .whitespaces).isEmpty : choice == nil))
                    }
                }
                .padding(16).background(Palette.hero, in: RoundedRectangle(cornerRadius: 24))
            }
        }
        .alert("إجابة واحدة فقط", isPresented: $confirm) {
            Button("أرسل") { send() }
            Button("لحظة", role: .cancel) {}
        } message: { Text("لكل طالب محاولة واحدة في التحدي السريع، والفائز أسرعهم. أترسل إجابتك؟") }
        .alert(verdict ?? "", isPresented: Binding(get: { verdict != nil }, set: { if !$0 { verdict = nil } })) { Button("حسنًا") {} }
    }
    private func send() {
        let q = item["question"]
        let answer: JSON
        switch q["type"].text {
        case "TEXT": answer = .string(text.trimmingCharacters(in: .whitespacesAndNewlines))
        case "TRUE_FALSE": answer = .bool(choice == 0)
        default: answer = .number(Double(choice ?? 0))
        }
        busy = true
        Task {
            defer { busy = false }
            do {
                let result = try await MotivationCenter.shared.answerQuick(item.id, answer: answer, session)
                if result["correct"].flag { Feel.success() } else { Feel.warn() }
                verdict = result["message"].text.nonempty ?? (result["correct"].flag ? "إجابة صحيحة، بارك الله فيك!" : "سُجّلت إجابتك.")
            } catch { verdict = error.localizedDescription }
        }
    }
}

struct DoneChallenges: View {
    let done: [JSON]
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { withAnimation(.snappy) { open.toggle() } } label: {
                HStack {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(Palette.green)
                    Text("أنجزت \(arabicCount(done.count, one: "تحديًا واحدًا", two: "تحدّيين", few: "تحديات", many: "تحديًا")) · +\(done.reduce(0) { $0 + $1["points"].int }) نقطة")
                        .font(Palette.font(14, bold: true)).foregroundStyle(Palette.greenDeep)
                    Spacer()
                    Image(systemName: open ? "chevron.up" : "chevron.down").foregroundStyle(Palette.muted)
                }
            }.buttonStyle(.plain)
            if open { ForEach(done) { Text("• \($0["title"].text)").font(Palette.font(14)).foregroundStyle(Palette.ink) } }
        }
        .padding(14).background(Palette.greenSoft, in: RoundedRectangle(cornerRadius: 18))
    }
}

struct SubmitTaskSheet: View {
    let task: JSON
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var busy = false
    @State private var error: String?
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("اكتب ما أنجزته باختصار؛ يصل إلى مشرفك ليعتمده.").font(Palette.font(14)).foregroundStyle(Palette.muted)
                TextField("ما الذي أنجزته؟", text: $text, axis: .vertical).lineLimit(4...10).font(Palette.font(16)).fieldStyle()
                    .accessibilityIdentifier("task.proof")
                if let error { NoticeLine(text: error, good: false) }
                StaffButton(title: "سلّم المهمة", icon: "paperplane", busy: busy, enabled: text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3) {
                    busy = true
                    Task {
                        defer { busy = false }
                        do { try await MotivationCenter.shared.submitTask(task.id, proof: text.trimmingCharacters(in: .whitespacesAndNewlines), session); dismiss() }
                        catch { self.error = error.localizedDescription }
                    }
                }
                Spacer()
            }
            .padding(20).background(Palette.canvas)
            .navigationTitle("تسليم: \(task["title"].text)").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } } }
        }
    }
}

// MARK: - Badges

struct BadgeMedal: View {
    let badge: JSON
    var size: CGFloat = 64
    var body: some View {
        let earned = MotivationCenter.earned(badge)
        // The app's own drawn insignia (rosette + glyph), the way still to go as a green arc.
        Insignia(glyph: badgeGlyph(badge), size: size * 0.9, earned: earned,
                 progress: !earned && badge["progress"]["target"].int > 0 ? MotivationCenter.progress(badge) : nil, level: badgeLevel(badge))
            .frame(width: size, height: size)
    }
}

struct BadgeTile: View {
    let badge: JSON
    var body: some View {
        VStack(spacing: 6) {
            BadgeMedal(badge: badge, size: 58)
            Text(badge["name"].text).font(Palette.font(12, bold: true)).foregroundStyle(Palette.ink).lineLimit(2).multilineTextAlignment(.center)
                .frame(minHeight: 32, alignment: .top)
            let showsProgress = !MotivationCenter.earned(badge) && badge["progress"]["target"].int > 0
            Text(showsProgress ? "\(badge["progress"]["current"].int)/\(badge["progress"]["target"].int)" : MotivationCenter.earned(badge) ? "نلته" : " ")
                .font(Palette.font(10, bold: !showsProgress)).foregroundStyle(showsProgress ? Palette.muted : Palette.greenDeep)
        }
        .frame(maxWidth: .infinity, minHeight: 138, alignment: .top).padding(.vertical, 12).padding(.horizontal, 4)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(badge["name"].text)، \(MotivationCenter.earned(badge) ? "نلته" : "لم تنله بعد")")
    }
}

struct BadgeSheet: View {
    let badge: JSON
    var body: some View {
        let earned = MotivationCenter.earned(badge)
        VStack(spacing: 10) {
            BadgeMedal(badge: badge, size: 96).padding(.top, 24)
            Text(badge["name"].text).font(Palette.font(22, bold: true)).foregroundStyle(Palette.ink)
            if !badge["description"].text.isEmpty {
                Text(badge["description"].text).font(Palette.font(15)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
            }
            if badge["points"].int > 0 { Pill(text: "\(pointCount(badge["points"].int, plus: true))") }
            if earned {
                Text("نلته في \(platformDate(badge["earned_at"].double, "d MMMM yyyy"))").font(Palette.font(15, bold: true)).foregroundStyle(Palette.greenDeep)
            } else if badge["progress"]["target"].int > 0 {
                ProgressView(value: MotivationCenter.progress(badge)).tint(Palette.green).frame(maxWidth: 240)
                Text("أنجزت \(badge["progress"]["current"].int) من \(badge["progress"]["target"].int)").font(Palette.font(14)).foregroundStyle(Palette.muted)
            } else {
                Text("يُمنح تلقائيًا عند تحقق شرطه.").font(Palette.font(14)).foregroundStyle(Palette.muted)
            }
            Spacer()
        }
        .padding(.horizontal, 24).frame(maxWidth: .infinity).background(Palette.canvas)
    }
}

struct HonourBoard: View {
    let board: JSON
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeading(title: "لوحة الشرف", subtitle: [board["batch_name"].text, board["program_name"].text].filter { !$0.isEmpty }.joined(separator: " · "))
            VStack(spacing: 0) {
                ForEach(Array(board["top"].rows.enumerated()), id: \.offset) { _, row in
                    let rank = row["rank"].int
                    HStack(spacing: 12) {
                        Text("\(rank)").font(Palette.font(14, bold: true)).foregroundStyle(rank <= 3 ? .white : Palette.muted)
                            .frame(width: 32, height: 32)
                            .background(rank == 1 ? Palette.green : rank <= 3 ? Palette.brand : Palette.canvas, in: Circle())
                        Text(row["name"].text + (row["me"].flag ? " (أنت)" : "")).font(Palette.font(15, bold: row["me"].flag)).foregroundStyle(Palette.ink)
                        Spacer()
                        Text("\(row["points"].int)").font(Palette.font(15, bold: true)).foregroundStyle(Palette.brand).monospacedDigit()
                    }
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(row["me"].flag ? Palette.greenSoft : .clear)
                }
                if board["my_rank"].exists, !board["top"].rows.contains(where: { $0["me"].flag }) {
                    Text("ترتيبك: \(board["my_rank"].int)").font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand).padding(14)
                }
            }
            .background(Palette.paper, in: RoundedRectangle(cornerRadius: 22)).clipShape(RoundedRectangle(cornerRadius: 22))
            Text("الترتيب بين زملاء دفعتك، بالاسم الأول فقط.").font(Palette.font(11)).foregroundStyle(Palette.muted)
        }
    }
}

struct StatsStrip: View {
    let stats: JSON
    var body: some View {
        let items: [(Glyph, String, Int)] = [(.books, "دروس أتممتها", stats["lessons"].int), (.target, "اختبارات اجتزتها", stats["quizzes"].int),
                                             (.star, "بدرجة ممتاز", stats["excellent"].int), (.cert, "شهادات", stats["certificates"].int)]
        VStack(alignment: .leading, spacing: 8) {
            SectionHeading(title: "رحلتك بالأرقام")
            HStack(alignment: .top, spacing: 8) {
                ForEach(items, id: \.1) { item in
                    VStack(spacing: 3) {
                        Insignia(glyph: item.0, size: 40, earned: item.2 > 0)
                        Text("\(item.2)").font(Palette.font(20, bold: true)).foregroundStyle(Palette.brand)
                        Text(item.1).font(Palette.font(11)).foregroundStyle(Palette.muted).multilineTextAlignment(.center).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 12).padding(.horizontal, 4)
                    .background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

// MARK: - Today's quests

/// «مهام اليوم»: three goals renewed daily, with a bonus once all are done.
struct DailyQuestsCard: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var center = MotivationCenter.shared
    @State private var busy = false
    @State private var message: String?
    var body: some View {
        let daily = center.value["daily"]
        let quests = daily["quests"].rows
        let doneCount = quests.filter { $0["done"].flag }.count
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("مهام اليوم").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                    Text("\(doneCount) من \(quests.count) · مكافأة \(pointCount(daily["bonus"].int)) عند إتمامها").font(Palette.font(12)).foregroundStyle(Palette.muted)
                }
                Spacer()
                Text("الأسبوع: \(daily["week_done"].int) من 7").font(Palette.font(12, bold: true)).foregroundStyle(Palette.greenDeep)
                    .padding(.horizontal, 9).padding(.vertical, 4).background(Palette.greenSoft, in: Capsule())
                    .accessibilityLabel("أتممت مهام \(daily["week_done"].int) أيام هذا الأسبوع")
            }
            ForEach(Array(quests.enumerated()), id: \.offset) { _, quest in
                HStack(spacing: 10) {
                    Insignia(glyph: glyphFor(quest["code"].text), size: 38, earned: quest["done"].flag)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(quest["title"].text).font(Palette.font(14, bold: true)).foregroundStyle(quest["done"].flag ? Palette.greenDeep : Palette.ink)
                        if !quest["hint"].text.isEmpty { Text(quest["hint"].text).font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(2) }
                    }
                    Spacer()
                    Image(systemName: quest["done"].flag ? "checkmark.circle.fill" : "circle").font(.system(size: 20))
                        .foregroundStyle(quest["done"].flag ? Palette.green : Palette.sand)
                }.accessibilityElement(children: .combine)
            }
            if daily["all_done"].flag && !daily["claimed"].flag {
                StaffButton(title: "استلم مكافأة اليوم", icon: "gift", tone: Palette.greenFill, busy: busy) {
                    busy = true
                    Task {
                        defer { busy = false }
                        do { let points = try await center.claimDaily(session); message = "أُضيفت \(pointCount(points)) إلى رصيدك"; Feel.success() }
                        catch { message = error.localizedDescription }
                    }
                }.accessibilityIdentifier("daily.claim")
            } else if daily["claimed"].flag {
                Label("استلمت مكافأة اليوم", systemImage: "gift.fill").font(Palette.font(13, bold: true)).foregroundStyle(Palette.greenDeep)
            }
            if let message { NoticeLine(text: message) }
        }
        .padding(16).background(Palette.paper, in: RoundedRectangle(cornerRadius: 24))
    }
}

// MARK: - «يومك» on the lessons home

/// The motivators where the student already is: the last seven days, the
/// streak, the way to the next level and the closest badge.
struct DailyPulse: View {
    @ObservedObject private var center = MotivationCenter.shared
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let m = center.value
        let week = Array(m["streak"]["calendar"].rows.suffix(7))
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("يومك").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                Spacer()
                GlyphCount(glyph: .flame, text: "\(m["streak"]["current"].int)")
                GlyphCount(glyph: tierGlyph(m["points"]["tier"]["code"].text), text: "\(m["points"]["total"].int)", color: Palette.muted).padding(.leading, 8)
            }
            HStack(spacing: 6) {
                ForEach(Array(week.enumerated()), id: \.offset) { index, day in
                    let date = planDate(day["day"].text)
                    let today = index == week.count - 1
                    VStack(spacing: 4) {
                        Image(systemName: day["done"].flag ? "checkmark" : today ? "sun.max" : "circle.dotted")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(day["done"].flag ? .white : today ? Palette.brand : Palette.sand)
                            .frame(width: 32, height: 32)
                            .background(day["done"].flag ? Palette.green : today ? Palette.indigoSoft : Palette.canvas, in: Circle())
                        Text(date.map { weekdayShort($0) } ?? "").font(Palette.font(10, bold: today)).foregroundStyle(today ? Palette.brand : Palette.muted)
                    }.frame(maxWidth: .infinity)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("أنجزت في \(week.filter { $0["done"].flag }.count) من آخر سبعة أيام")
            HStack(spacing: 10) {
                Text("المستوى \(max(1, m["points"]["level"].int))").font(Palette.font(12, bold: true)).foregroundStyle(Palette.muted)
                ProgressView(value: center.levelProgress).tint(Palette.green)
                if let next = center.nextBadge {
                    Insignia(glyph: badgeGlyph(next), size: 24, earned: false, progress: MotivationCenter.progress(next))
                    Text("\(next["progress"]["current"].int)/\(next["progress"]["target"].int)").font(Palette.font(12, bold: true)).foregroundStyle(Palette.muted)
                }
            }
            // Today's three quests, as one compact row (the full card lives in «محفزاتي»).
            let quests = m["daily"]["quests"].rows
            if !quests.isEmpty {
                // Side by side and equally tall; one above another once the words need the width.
                let layout = typeSize >= .xxxLarge ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
                layout {
                    ForEach(Array(quests.enumerated()), id: \.offset) { _, quest in
                        let done = quest["done"].flag
                        HStack(spacing: 5) {
                            if done { Image(systemName: "checkmark.circle.fill").font(.system(size: 14)).foregroundStyle(Palette.greenDeep) }
                            else if let symbol = glyphFor(quest["code"].text).symbol { Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.brand) }
                            Text(quest["title"].text).font(Palette.font(11, bold: true)).foregroundStyle(done ? Palette.greenDeep : Palette.ink).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).padding(8)
                        .accessibilityElement(children: .ignore).accessibilityLabel("\(quest["title"].text)، \(done ? "تمت" : "لم تتم بعد")")
                        .background(done ? Palette.greenSoft : Palette.canvas, in: RoundedRectangle(cornerRadius: 14))
                    }.fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16).background(Palette.paper, in: RoundedRectangle(cornerRadius: 24))
    }
}

func weekdayShort(_ date: Date) -> String {
    let index = ammanCalendar.component(.weekday, from: date) - 1
    return ["أحد", "اثنين", "ثلاثاء", "أربعاء", "خميس", "جمعة", "سبت"][index]
}

/// «المطلوب منك اليوم»: today's line of each supervisor's weekly plan.
struct TodayPlanCard: View {
    let lines: [PlanLine]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("المطلوب منك اليوم", systemImage: "calendar.badge.checkmark").font(Palette.font(16, bold: true)).foregroundStyle(Palette.greenDeep)
            ForEach(lines) { line in
                VStack(alignment: .leading, spacing: 3) {
                    Text(line.text).font(Palette.font(15)).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                    Text(line.source).font(Palette.font(11)).foregroundStyle(Palette.muted)
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.greenSoft, in: RoundedRectangle(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Celebrations

/// One achievement at a time, over everything, until the student has seen it.
struct CelebrationLayer: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var center = MotivationCenter.shared
    @State private var glow = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            if let event = center.queue.first {
                Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { center.dismiss(event.id, session) }
                    .transition(.opacity)
                VStack(spacing: 12) {
                    ZStack {
                        Circle().fill(Palette.green.opacity(0.22)).frame(width: 130, height: 130).scaleEffect(glow ? 1.12 : 0.92)
                        Circle().fill(Palette.paper).frame(width: 100, height: 100)
                        if event["kind"].text == "LEVEL", let level = event["title"].text.range(of: "[0-9]+", options: .regularExpression) {
                            Text(String(event["title"].text[level])).font(Palette.font(48, bold: true)).foregroundStyle(.white)
                                .frame(width: 100, height: 100).background(Palette.hero, in: Circle())
                        } else {
                            Insignia(glyph: celebrationGlyph(event), size: 96, level: 3)
                        }
                    }
                    Text(kindLabel(event["kind"].text)).font(Palette.font(13, bold: true)).foregroundStyle(Palette.greenDeep)
                    Text(noEmoji(event["title"].text)).font(Palette.font(22, bold: true)).foregroundStyle(Palette.ink).multilineTextAlignment(.center)
                    if !event["body"].text.isEmpty { Text(noEmoji(event["body"].text)).font(Palette.font(15)).foregroundStyle(Palette.muted).multilineTextAlignment(.center) }
                    if event["points"].int > 0 { Pill(text: "\(pointCount(event["points"].int, plus: true))") }
                    StaffButton(title: "الحمد لله", icon: "heart") { center.dismiss(event.id, session) }.accessibilityIdentifier("celebration.ok")
                    if center.queue.count > 1 {
                        Button("لاحقًا (\(center.queue.count))") { center.dismissAll(session) }.font(Palette.font(14, bold: true)).foregroundStyle(Palette.muted)
                    }
                }
                .padding(24).frame(maxWidth: 360)
                .background(Palette.paper, in: RoundedRectangle(cornerRadius: 30))
                .shadow(color: .black.opacity(0.2), radius: 24, y: 10)
                .padding(24)
                .id(event.id)
                .transition(.scale(scale: 0.86).combined(with: .opacity))
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { glow = true }
                }
                .accessibilityAddTraits(.isModal)
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.8), value: center.queue.first?.id)
    }
    private func celebrationGlyph(_ event: JSON) -> Glyph {
        switch event["kind"].text {
        case "CHALLENGE", "TASK": return .target
        case "TIER": return .crown
        case "STREAK": return .flame
        case "LEVEL": return .trophy
        case "DAILY": return .calendar
        default: return glyphFor(event["code"].text.nonempty, name: event["title"].text)
        }
    }
    private func kindLabel(_ kind: String) -> String {
        switch kind {
        case "BADGE": return "وسام جديد"
        case "LEVEL": return "مستوى جديد"
        case "STREAK": return "سلسلة متصلة"
        case "TIER": return "درجة جديدة"
        case "CHALLENGE", "TASK": return "أنجزت تحديًا"
        case "DAILY": return "مهام اليوم"
        default: return "إنجاز جديد"
        }
    }
}

/// The server's titles still carry emoji; the app draws its own insignia instead.
func noEmoji(_ text: String) -> String {
    let kept = text.unicodeScalars.filter { !($0.properties.isEmojiPresentation || $0.value == 0xFE0F || ($0.properties.isEmoji && $0.value > 0x2000)) }
    return String(String.UnicodeScalarView(kept)).split(separator: " ").joined(separator: " ")
}
