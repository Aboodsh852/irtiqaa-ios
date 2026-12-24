import SwiftUI

struct LessonsScreen: View {
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var library: LessonLibrary
    @EnvironmentObject private var navigation: AppNavigation
    @ObservedObject private var plan = MotivationCenter.shared
    @ObservedObject private var required = RequiredTrack.shared
    @State private var filter = LessonFilter.all
    @State private var showDone = false
    @State private var order = LessonOrder.time
    @State private var search = ""
    @State private var searching = false
    private var now: TimeInterval { Date().timeIntervalSince1970 }
    private var ordered: [JSON] { LessonLogic.ordered(library.lessons) }
    private var available: [JSON] { ordered.filter { LessonLogic.available($0, now: now) } }
    private var filtered: [JSON] { LessonLogic.filtered(library.lessons, filter: filter, search: search, now: now) }
    private var home: Bool { filter == .all && search.isEmpty }
    var body: some View {
        Page {
            ScreenHeader(eyebrow: greetingName(session.user["full_name"].text).map { "السلام عليكم، \($0)" }, title: "دروسك") { withAnimation { searching.toggle() } }
            if searching {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                    TextField("ابحث في الدروس أو المتون", text: $search).submitLabel(.search).accessibilityIdentifier("lessons.search")
                    if !search.isEmpty { Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted) }.accessibilityLabel("مسح البحث") }
                }.fieldStyle()
            }
            if library.cached || library.pendingCount > 0 {
                Label(library.pendingCount > 0 ? "حُفظ تقدمك على الجهاز، ويُرسل فور عودة الاتصال." : "تعرض نسخة محفوظة من قائمة الدروس إلى حين الاتصال.", systemImage: "wifi.slash")
                    .font(Palette.font(13)).foregroundStyle(Palette.muted)
            }
            if home && required.value.exists { RequiredTrackCard(required: required.value) }
            if home, let next = LessonLogic.resume(library.lessons, lastOpened: ResumeStore.lastOpened(session.userID), now: now) {
                NavigationLink { LessonScreen(id: next.id) } label: { NextLessonHero(lesson: next) }.buttonStyle(PressStyle()).accessibilityIdentifier("lessons.continue")
            }
            if home && !plan.todayPlan.isEmpty { TodayPlanCard(lines: plan.todayPlan) }
            if home && plan.ready {
                NavigationLink { MotivationScreen() } label: { DailyPulse() }.buttonStyle(PressStyle()).accessibilityIdentifier("lessons.pulse")
            }
            if home && !available.isEmpty { JourneyOverview(done: available.filter { $0["completed_at"].exists }.count, total: available.count) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(LessonFilter.allCases, id: \.self) { item in
                        FilterPill(title: item.rawValue, selected: filter == item) { filter = item }.accessibilityIdentifier("lessons.filter.\(item)")
                    }
                }.padding(.vertical, 2)
            }
            LessonOrderMenu(order: $order)
            if let error = library.error, library.lessons.isEmpty {
                Paper {
                    Label(error, systemImage: "exclamationmark.circle").foregroundStyle(Palette.danger)
                    Button("إعادة المحاولة") { Task { await library.load(session) } }.buttonStyle(.bordered)
                }
            }
            if library.loading && library.lessons.isEmpty { BrandLoading() }
            if filtered.isEmpty && !library.loading && library.error == nil {
                VStack(spacing: 12) {
                    EmptyState(title: "لا توجد دروس هنا", subtitle: "لا شيء في هذا التصنيف الآن.", icon: "books.vertical")
                    if filter != .all || !search.isEmpty { Button("عرض كل الدروس") { filter = .all; search = "" }.font(Palette.font(15, bold: true)) }
                }
            }
            // On the home list, finished lessons fold into one line so what is left stays in view.
            let doneCount = filtered.filter { $0["completed_at"].exists }.count
            let foldDone = home && order == .time && doneCount > 2 && doneCount < filtered.count
            if foldDone {
                Button { withAnimation(.snappy) { showDone.toggle() } } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle").font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.greenDeep)
                        Text("أتممت \(lessonCount(doneCount))").font(Palette.font(15, bold: true)).foregroundStyle(Palette.greenDeep)
                        Spacer()
                        Text(showDone ? "إخفاؤها" : "عرضها").font(Palette.font(13, bold: true)).foregroundStyle(Palette.greenDeep)
                        Image(systemName: showDone ? "chevron.up" : "chevron.down").foregroundStyle(Palette.greenDeep)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12).background(Palette.greenSoft, in: RoundedRectangle(cornerRadius: 20))
                }.buttonStyle(PressStyle()).accessibilityIdentifier("lessons.doneFold")
            }
            ForEach(LessonLogic.grouped(foldDone && !showDone ? filtered.filter { !$0["completed_at"].exists } : filtered, by: order)) { group in
                if order != .time {
                    HStack(spacing: 9) {
                        Circle().fill(Palette.green).frame(width: 8, height: 8)
                        Text(group.title).font(Palette.font(17, bold: true)).foregroundStyle(Palette.ink)
                        Spacer()
                        Text(lessonCount(group.rows.count)).font(Palette.font(13)).foregroundStyle(Palette.muted)
                    }.padding(.top, 6).accessibilityAddTraits(.isHeader)
                }
                ForEach(group.rows) { row in
                    NavigationLink { LessonScreen(id: row.id) } label: { LessonRow(lesson: row, showSource: order != .matn, now: now) }
                        .buttonStyle(PressStyle()).disabled(!LessonLogic.available(row, now: now)).accessibilityIdentifier("lesson.\(row.id)")
                }
            }
        }.clockStrip().toolbar(.hidden, for: .navigationBar)
            .task { await library.load(session) }.task(id: session.account) { await required.check(session) }.refreshable { await library.load(session) }
            .navigationDestination(item: $navigation.openLessonID) { id in LessonScreen(id: id) }
    }
}

/// A quiet line above the list: the current arrangement, and a short menu to
/// group lessons by program or by matn instead.
struct LessonOrderMenu: View {
    @Binding var order: LessonOrder
    var body: some View {
        HStack {
            Text("دروسك").font(Palette.font(14, bold: true)).foregroundStyle(Palette.muted)
            Spacer()
            Menu {
                Picker("الترتيب", selection: $order) {
                    ForEach(LessonOrder.allCases, id: \.self) { option in Text(option.rawValue).tag(option) }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.arrow.down").font(.system(size: 13, weight: .semibold))
                    Text(order.rawValue).font(Palette.font(14, bold: true))
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                }.foregroundStyle(Palette.brand).frame(minHeight: 44)
            }.accessibilityLabel("تغيير الترتيب، الحالي \(order.rawValue)").accessibilityIdentifier("lessons.order")
        }
    }
}

/// How far the student is among the lessons open to them.
struct JourneyOverview: View {
    let done: Int, total: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("أنجزت \(done) من \(total)").font(Palette.font(14, bold: true)).foregroundStyle(Palette.ink)
                Spacer()
                Text("\(total == 0 ? 0 : done * 100 / total)%").font(Palette.font(14, bold: true)).foregroundStyle(Palette.greenDeep)
            }
            ProgressView(value: Double(done), total: Double(max(1, total))).tint(Palette.green)
        }.padding(16).background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
            .accessibilityElement(children: .combine)
    }
}

struct NextLessonHero: View {
    let lesson: JSON
    private var steps: [(String, String, Bool)] { LessonLogic.summarySteps(lesson) }
    private var started: Bool { steps.contains { $0.2 } }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(started ? "تابع من حيث توقفت" : "درسك التالي").font(Palette.font(14, bold: true)).foregroundStyle(Palette.onPurple)
            Text(lesson["title"].text).font(Palette.font(22, bold: true)).foregroundStyle(.white).multilineTextAlignment(.leading).lineLimit(3)
            Text(lesson["matn_name"].text.nonempty ?? lesson["program_name"].text).font(Palette.font(14)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
            if !steps.isEmpty {
                // One segment per required step: filled when done, labelled underneath.
                HStack(spacing: 6) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                        VStack(alignment: .leading, spacing: 5) {
                            Capsule().fill(step.2 ? Palette.green : .white.opacity(0.18)).frame(height: 5)
                            Text(step.0).font(Palette.font(11, bold: true)).foregroundStyle(.white.opacity(step.2 ? 0.95 : 0.6)).lineLimit(1)
                        }.frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel(step.2 ? "\(step.0): منجزة" : "\(step.0): لم تُنجز")
                    }
                }.padding(.top, 14).dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
            HStack {
                Text(started ? "أكمل الدرس" : "ابدأ الدرس").font(Palette.font(15, bold: true))
                Spacer(); Image(systemName: "chevron.left").font(.system(size: 14, weight: .bold))
            }.foregroundStyle(Palette.logoIndigo).padding(.horizontal, 16).frame(minHeight: 50)
                .background(.white, in: RoundedRectangle(cornerRadius: 16)).padding(.top, 14)
        }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.hero, in: RoundedRectangle(cornerRadius: 28))
    }
}

struct LessonRow: View {
    let lesson: JSON
    var showSource = true
    var now: TimeInterval = Date().timeIntervalSince1970
    private var done: Bool { lesson["completed_at"].exists }
    private var locked: Bool { !LessonLogic.available(lesson, now: now) }
    private var steps: [(String, String, Bool)] { LessonLogic.summarySteps(lesson) }
    private var finished: Int { steps.filter { $0.2 }.count }
    private var status: String {
        if done && lesson["has_audio_question"].flag && LessonLogic.awaitingReview(lesson) { return "اكتمل · التسميع بانتظار المراجعة" }
        if done { return "اكتمل الدرس" }
        if locked { return "يفتح \(arabicDate(lesson["open_at"]))" }
        if finished == 0 { return "لم تبدأ بعد" }
        return "أنجزت \(finished) من \(steps.count)"
    }
    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: done ? "checkmark" : locked ? "lock" : "book")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(done ? Palette.greenDeep : locked ? Palette.muted : Palette.brand)
                .frame(width: 50, height: 50)
                .background(done ? Palette.greenSoft : locked ? Palette.sand.opacity(0.5) : Palette.indigoSoft, in: RoundedRectangle(cornerRadius: 17))
            VStack(alignment: .leading, spacing: 3) {
                if showSource { Text(lesson["matn_name"].text.nonempty ?? lesson["program_name"].text).font(Palette.font(12, bold: true)).foregroundStyle(locked ? Palette.muted : Palette.greenDeep).lineLimit(1) }
                Text(lesson["title"].text).font(Palette.font(16, bold: true)).foregroundStyle(locked ? Palette.muted : Palette.ink).lineLimit(2).multilineTextAlignment(.leading)
                Text(status).font(Palette.font(13)).foregroundStyle(Palette.muted)
                if !locked && steps.count > 1 {
                    // The lesson's parts, green once done (مشاهدة · ملحق · تسميع · تمرين).
                    FlowLayout(spacing: 4) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                            HStack(spacing: 3) {
                                if step.2 { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)) }
                                Text(step.0).font(Palette.font(11, bold: true)).lineLimit(1)
                            }
                            .foregroundStyle(step.2 ? Palette.greenDeep : Palette.muted)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(step.2 ? Palette.greenSoft : Palette.canvas, in: Capsule())
                        }
                    }.accessibilityElement(children: .ignore)
                    .accessibilityLabel(steps.map { "\($0.0) \($0.2 ? "منجز" : "لم يُنجز")" }.joined(separator: "، "))
                }
                if !locked && !done && finished > 0 && !steps.isEmpty {
                    ProgressView(value: Double(finished), total: Double(steps.count)).tint(Palette.greenDeep).padding(.top, 5)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.left").foregroundStyle(locked ? Palette.sand : Palette.muted)
        }.padding(15).background(Palette.paper, in: RoundedRectangle(cornerRadius: 23))
    }
}
