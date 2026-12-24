import SwiftUI

/// The staff workspace: five tabs in a floating dock, each with its own stack.
struct StaffApp: View {
    @EnvironmentObject private var session: Session
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var staff: StaffContext
    @StateObject private var navigation = AppNavigation()
    @ObservedObject private var hub = ChannelHub.shared
    @State private var visited: Set<StaffTab> = [.home]

    init(session: Session) { _staff = StateObject(wrappedValue: StaffContext(session: session)) }

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()
            if staff.overview != nil {
                ForEach(StaffTab.allCases, id: \.self) { tab in
                    if visited.contains(tab) {
                        let shown = staff.tab == tab
                        stack(tab).opacity(shown ? 1 : 0).allowsHitTesting(shown).accessibilityHidden(!shown)
                    }
                }
                if (staff.paths[staff.tab]?.isEmpty ?? true) {
                    VStack { Spacer(); StaffDock() }.transition(.move(edge: .bottom).combined(with: .opacity))
                }
            } else if let error = staff.overviewError {
                VStack(spacing: 14) {
                    EmptyState(title: "تعذّر فتح مساحة العمل", subtitle: error, icon: "wifi.exclamationmark")
                    Button("إعادة المحاولة") { Task { await staff.refreshOverview() } }.buttonStyle(.borderedProminent).tint(Palette.brand)
                    Button("تسجيل الخروج") { session.logout() }.foregroundStyle(Palette.danger)
                }.padding(24).frame(maxWidth: 480)
            } else {
                BrandLoading(text: "نجهّز مساحة عملك…")
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = staff.toast {
                StaffToast(text: toast).padding(.bottom, (staff.paths[staff.tab]?.isEmpty ?? true) ? 96 : 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: staff.paths[staff.tab]?.count ?? 0)
        .environmentObject(staff).environmentObject(navigation)
        .onChange(of: staff.tab) { _, tab in visited.insert(tab) }
        .task {
            navigation.staffMode = true
            PushCenter.shared.navigation = navigation
            await staff.refreshOverview()
            await hub.refresh(session)
            #if DEBUG
            // UI tests open any tool straight away: --ui-open grades
            let arguments = ProcessInfo.processInfo.arguments
            if session.demo, let i = arguments.firstIndex(of: "--ui-open"), i + 1 < arguments.count { staff.openTool(arguments[i + 1]) }
            #endif
            guard !session.demo else { return }
            await PushCenter.shared.signedIn()
            await StaffPoller.poll()
        }
        .task {
            // Counts stay live while the app is open: every visit and every minute.
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                guard scenePhase == .active, !session.demo else { continue }
                await staff.refreshOverview()
                await hub.refresh(session)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, !session.demo else { return }
            Task { await staff.refreshOverview(); await hub.refresh(session); await StaffPoller.poll() }
        }
        .onChange(of: staff.revision) { _, _ in Task { await staff.refreshOverview() } }
        .onChange(of: navigation.staffRoute) { _, route in
            guard let route else { return }
            navigation.staffRoute = nil
            staff.handle(route: route)
            visited.insert(staff.tab)
        }
        .onChange(of: hub.requestedChannel) { _, id in
            guard let id else { return }
            hub.requestedChannel = nil
            staff.show(.home)
            staff.open(ChannelRoute.chat(id))
        }
        .onReceive(NotificationCenter.default.publisher(for: .erteqaaStaffPush)) { _ in Task { await staff.refreshOverview() } }
        .onReceive(NotificationCenter.default.publisher(for: .erteqaaChannelPush)) { _ in Task { await hub.refresh(session) } }
        .onDisappear { if PushCenter.shared.navigation === navigation { PushCenter.shared.navigation = nil } }
    }

    private func stack(_ tab: StaffTab) -> some View {
        NavigationStack(path: staff.path(tab)) {
            root(tab)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(Palette.canvas.ignoresSafeArea())
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: StaffRoute.self) { route in StaffDestination(route: route) }
                .channelDestinations()
        }
    }

    @ViewBuilder private func root(_ tab: StaffTab) -> some View {
        switch tab {
        case .home: StaffHomeScreen()
        case .review: StaffReviewScreen()
        case .students: StaffStudentsScreen()
        case .content: StaffContentScreen()
        case .tools: StaffToolsHub()
        }
    }
}

/// The floating dock: the selected tab grows into an indigo pill with its name.
struct StaffDock: View {
    @EnvironmentObject private var staff: StaffContext
    /// With a large text size only the selected tab keeps its name, so none is cut.
    @Environment(\.dynamicTypeSize) private var typeSize
    private var largeText: Bool { typeSize >= .accessibility1 }
    @Namespace private var space
    var body: some View {
        HStack(spacing: 4) {
            ForEach(StaffTab.allCases, id: \.self) { tab in
                let selected = staff.tab == tab
                let badge = tab == .review ? (staff.overview?.waiting ?? 0) + staff.taskInbox : 0
                Button {
                    if staff.tab == tab { staff.paths[tab] = NavigationPath() } else { Feel.select() }
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { staff.tab = tab }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon).font(.system(size: 19, weight: selected ? .bold : .regular))
                            .overlay(alignment: .topTrailing) {
                                if badge > 0 {
                                    Text(badge > 99 ? "99+" : "\(badge)").font(Palette.font(10, bold: true))
                                        .foregroundStyle(selected ? Palette.brand : .white)
                                        .padding(.horizontal, 4).frame(minWidth: 17, minHeight: 17)
                                        .background(selected ? Color.white : Palette.greenFill, in: Capsule())
                                        .offset(x: 11, y: -7)
                                }
                            }
                        if selected || !largeText { Text(tab.label).font(Palette.font(11, bold: selected)).lineLimit(1).minimumScaleFactor(0.7) }
                    }
                    .foregroundStyle(selected ? .white : Palette.muted)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 20)
                                .fill(LinearGradient(colors: [Color(hex: 0x5B4BC4), Palette.brand], startPoint: .top, endPoint: .bottom))
                                .matchedGeometryEffect(id: "dock", in: space)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(badge > 0 ? "\(tab.label)، \(badge) بانتظارك" : tab.label)
                .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
                .accessibilityIdentifier("staff.tab.\(tab.rawValue)")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(5)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 25))
        .overlay(RoundedRectangle(cornerRadius: 25).stroke(Palette.sand.opacity(0.7)))
        .shadow(color: Palette.ink.opacity(0.1), radius: 14, y: 6)
        .frame(maxWidth: 600)
        .padding(.horizontal, 10).padding(.bottom, 6)
    }
}

/// Screens opened on top of the tabs.
struct StaffDestination: View {
    let route: StaffRoute
    var body: some View {
        Group {
            switch route {
            case .voiceLesson(let id): VoiceLessonScreen(id: id)
            case .question(let question): QuestionThreadScreen(question: question)
            case .student(let id): StudentProfileScreen(id: id)
            case .attendance(let id): AttendanceLessonScreen(id: id)
            case .lesson(let id): LessonDetailScreen(id: id)
            case .lessonEdit(let item): LessonEditor(item: item)
            case .quiz(let id): QuizStatsScreen(id: id)
            case .quizEdit(let item): QuizEditor(item: item)
            case .bankEdit(let item): BankEditor(item: item)
            case .program(let id): ProgramDetailScreen(id: id)
            case .team: TeamScreen()
            case .messages: ConversationsScreen()
            case .chat(let id, let title): StaffChatScreen(id: id, title: title)
            case .notifications: StaffAlertsScreen()
            case .compose(let target): ComposeNotificationScreen(target: target)
            case .profile: StaffProfileScreen()
            case .tool(let id): StaffToolScreen(id: id)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Palette.canvas)
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// Screens that hide the bar keep the edge swipe back.
extension UINavigationController: UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}
