import SwiftUI

/// «اليوم»: what is waiting, what opens today, and one tap to every daily job.
/// A staff member who opens the app knows in two seconds whether there is anything to do.
struct StaffHomeScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @EnvironmentObject private var session: Session
    var body: some View {
        let overview = staff.overview ?? StaffOverview(raw: .null)
        VStack(spacing: 0) {
            StaffHeader(title: greetingName(overview.fullName).map { "أهلًا، \($0)" } ?? "أهلًا بك",
                        eyebrow: "\(overview.role.label) · \(platformDate(Date().timeIntervalSince1970, "EEEE d MMMM"))") {
                HStack(spacing: 8) {
                    HeaderIcon(icon: "message", label: "الرسائل") { staff.open(StaffRoute.messages) }
                    HeaderIcon(icon: "bell", label: "الإشعارات", badge: staff.unreadAlerts) { staff.open(StaffRoute.notifications) }
                    Button { staff.open(StaffRoute.profile) } label: { StaffAvatar(name: overview.fullName, size: 46) }
                        .buttonStyle(.plain).accessibilityLabel("حسابي").accessibilityIdentifier("staff.profile")
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if overview.mustChangePassword {
                        StaffCard(action: { staff.open(StaffRoute.profile) }) {
                            HStack(spacing: 12) {
                                Image(systemName: "key.fill").foregroundStyle(Palette.brand).frame(width: 40, height: 40).background(Palette.indigoSoft, in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("اختر كلمة مرور خاصة بك").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                                    Text("حسابك يعمل بكلمة مرور مؤقتة. غيّرها من حسابي.").font(Palette.font(13)).foregroundStyle(Palette.muted)
                                }
                                Spacer()
                                Image(systemName: "chevron.forward").foregroundStyle(Palette.muted)
                            }
                        }
                    }
                    WaitingBoard(overview: overview)
                    if overview.role.manages { ProgramsNumbersCard() } else { TopStudentsCard() }
                    ChannelsHomeCard { route in staff.open(route) }
                    QuickActions(manages: overview.role.manages)
                    if !overview.todayLessons.isEmpty || !overview.todayQuizzes.isEmpty {
                        SectionTitle(title: "يُفتح اليوم")
                        ForEach(overview.todayLessons) { lesson in
                            TodayRow(icon: "play.circle", title: lesson["title"].text,
                                     subtitle: [lesson["program_name"].text, lesson["batch_name"].text].filter { !$0.isEmpty }.joined(separator: " · "),
                                     time: platformDate(lesson["open_at"].double, "h:mm a")) { staff.open(StaffRoute.lesson(lesson.id)) }
                        }
                        ForEach(overview.todayQuizzes) { quiz in
                            TodayRow(icon: "checkmark.seal", title: quiz["title"].text, subtitle: quiz["program_name"].text,
                                     time: platformDate(quiz["open_at"].double, "h:mm a")) { staff.open(StaffRoute.quiz(quiz.id)) }
                        }
                    }
                    WeekCard(week: overview.week, students: overview.students)
                    if !overview.programs.isEmpty {
                        SectionTitle(title: "برامجي", actionTitle: "عرض الكل") { staff.open(StaffRoute.tool("programs")) }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(overview.programs) { program in
                                    Button { staff.open(StaffRoute.program(program.id)) } label: {
                                        VStack(alignment: .leading, spacing: 6) {
                                            Text(program.name).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).lineLimit(2, reservesSpace: true)
                                            Text(programLine(program))
                                                .font(Palette.font(12)).foregroundStyle(Palette.muted)
                                        }.frame(width: 190, alignment: .leading).padding(14)
                                            .background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
                                    }.buttonStyle(PressStyle())
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 110)
                .frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
            .refreshable { await staff.refreshOverview(); await ChannelHub.shared.refresh(session) }
            .accessibilityIdentifier("staff.home")
        }
    }
}

private struct WaitingBoard: View {
    let overview: StaffOverview
    @EnvironmentObject private var staff: StaffContext
    private var requests: Int { (overview.role.manages ? overview.requests : 0) + staff.taskInbox }
    private var waiting: Int { overview.waiting + staff.taskInbox }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(waiting == 0 ? "لا شيء ينتظرك الآن" : "بانتظارك الآن").font(Palette.font(22, bold: true)).foregroundStyle(.white)
                    Text(waiting == 0 ? "راجعت كل شيء. ستصلك الإشعارات فور وصول جديد." : "كلها في «الوارد»، بالترتيب.")
                        .font(Palette.font(13)).foregroundStyle(.white.opacity(0.92))
                }
                Spacer(minLength: 8)
                if waiting > 0 {
                    Button { staff.show(.review, segment: overview.voice > 0 ? 0 : overview.questions > 0 ? 1 : 2) } label: {
                        HStack(spacing: 4) { Text("ابدأ").font(Palette.font(15, bold: true)); Image(systemName: "chevron.left").font(.system(size: 12, weight: .bold)) }
                            .foregroundStyle(Palette.logoIndigo).padding(.horizontal, 16).frame(minHeight: 44).background(.white, in: Capsule())
                    }.buttonStyle(PressStyle()).accessibilityIdentifier("staff.start")
                }
            }
            HStack(spacing: 10) {
                tile(overview.voice, (3...10).contains(overview.voice) ? "تسجيلات" : "تسجيل", "mic.fill") { staff.show(.review, segment: 0) }
                tile(overview.questions, (3...10).contains(overview.questions) ? "أسئلة" : "سؤال", "questionmark.bubble.fill") { staff.show(.review, segment: 1) }
                tile(requests, (3...10).contains(requests) ? (overview.role.manages ? "طلبات" : "مهام") : (overview.role.manages ? "طلب" : "مهمة"), "tray.full.fill") { staff.show(.review, segment: 2) }
            }.padding(.top, 12)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                Palette.hero
                IslamicLattice(cell: 50, opacity: 0.15, fadeTo: 1.3, tint: .white)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .accessibilityElement(children: .contain).accessibilityIdentifier("staff.waiting")
    }
    private func tile(_ count: Int, _ label: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: count > 0 ? icon : "checkmark.circle.fill").font(.system(size: 19))
                    .foregroundStyle(count > 0 ? Color.white : Color(hex: 0xBFE6AE))
                Text("\(count)").font(Palette.font(28, bold: true)).foregroundStyle(.white).contentTransition(.numericText())
                Text(label).font(Palette.font(12, bold: true)).foregroundStyle(.white.opacity(0.92)).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .background(.white.opacity(count > 0 ? 0.16 : 0.07), in: RoundedRectangle(cornerRadius: 20))
        }.buttonStyle(PressStyle()).accessibilityLabel("\(label): \(count)")
    }
}

private struct QuickActions: View {
    let manages: Bool
    @EnvironmentObject private var staff: StaffContext
    private struct Item: Identifiable { let id: String; let icon: String; let tone: Color; let run: () -> Void }
    var body: some View {
        let items = actions
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(items) { item in
                    Button(action: item.run) {
                        VStack(spacing: 7) {
                            Image(systemName: item.icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(LinearGradient(colors: [item.tone.opacity(0.82), item.tone], startPoint: .top, endPoint: .bottom), in: Circle())
                            Text(item.id).font(Palette.font(12, bold: true)).foregroundStyle(Palette.ink).lineLimit(1)
                        }.frame(width: 86).padding(.vertical, 12).background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
                    }.buttonStyle(PressStyle())
                }
            }
        }
    }
    private var actions: [Item] {
        var list: [Item] = []
        if manages {
            list.append(Item(id: "درس جديد", icon: "video.badge.plus", tone: Palette.brand) { staff.open(StaffRoute.lessonEdit(nil)) })
            list.append(Item(id: "اختبار جديد", icon: "doc.badge.plus", tone: Palette.greenFill) { staff.open(StaffRoute.quizEdit(nil)) })
        } else {
            list.append(Item(id: "الحضور", icon: "checklist", tone: Palette.brand) { staff.show(.students, segment: 1) })
            list.append(Item(id: "الخطة", icon: "calendar", tone: Palette.greenFill) { staff.openTool("weekly") })
        }
        list.append(Item(id: "إشعار", icon: "megaphone.fill", tone: Palette.brand) { staff.open(StaffRoute.compose(nil)) })
        list.append(Item(id: "التحديات", icon: "trophy.fill", tone: Palette.greenFill) { staff.openTool("challenges") })
        list.append(Item(id: "الصدارة", icon: "chart.bar.fill", tone: Palette.brand) { staff.openTool("progress") })
        if manages {
            list.append(Item(id: "الفريق", icon: "person.3.fill", tone: Palette.greenFill) { staff.open(StaffRoute.team) })
            list.append(Item(id: "التقارير", icon: "chart.pie.fill", tone: Palette.brand) { staff.openTool("reports") })
        } else {
            list.append(Item(id: "مجموعاتي", icon: "bubble.left.and.bubble.right.fill", tone: Palette.greenFill) { staff.open(ChannelRoute.list) })
            list.append(Item(id: "رسالة", icon: "square.and.pencil", tone: Palette.brand) { staff.open(StaffRoute.messages) })
        }
        list.append(Item(id: "كل الأدوات", icon: "square.grid.2x2.fill", tone: Palette.greenFill) { staff.show(.tools) })
        return list
    }
}

private struct TodayRow: View {
    let icon: String
    let title: String
    let subtitle: String
    let time: String
    var action: () -> Void
    var body: some View {
        StaffCard(padding: 14, action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 18)).foregroundStyle(Palette.greenDeep)
                    .frame(width: 42, height: 42).background(Palette.greenSoft, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).lineLimit(2)
                    Text(subtitle).font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer()
                if !time.isEmpty { Pill(text: time, color: Palette.brand) }
            }
        }
    }
}

/// Lessons completed by the staff member's students over the last seven days.
private struct WeekCard: View {
    let week: [JSON]
    let students: Int
    @State private var shown = false
    var body: some View {
        let days = lastSevenDays()
        let values = days.map { day in week.first { $0["day"].text == day }?["cnt"].int ?? 0 }
        let top = max(values.max() ?? 0, 1)
        let total = values.reduce(0, +)
        StaffCard {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("نشاط طلابك هذا الأسبوع").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                    Text("\(total == 0 ? "لا دروس" : lessonCount(total)) مكتملة · \(studentCount(students))").font(Palette.font(12)).foregroundStyle(Palette.muted)
                }
                Spacer()
                Image(systemName: "chart.bar.xaxis").foregroundStyle(Palette.brand)
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                    VStack(spacing: 4) {
                        if values[index] > 0 { Text("\(values[index])").font(Palette.font(11)).foregroundStyle(Palette.muted) }
                        RoundedRectangle(cornerRadius: 7)
                            .fill(index == days.count - 1 ? Palette.green : Palette.brand.opacity(0.75))
                            .frame(height: shown ? max(4, 64 * CGFloat(values[index]) / CGFloat(top)) : 4)
                        Text(dayName(day)).font(Palette.font(10)).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.7)
                    }.frame(maxWidth: .infinity)
                }
            }.frame(height: 104, alignment: .bottom).padding(.top, 6)
        }
        .onAppear { withAnimation(.easeOut(duration: 0.7)) { shown = true } }
    }
    private func lastSevenDays() -> [String] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = staffZone; formatter.dateFormat = "yyyy-MM-dd"
        let now = Date()
        return (0..<7).reversed().map { back in formatter.string(from: now.addingTimeInterval(-Double(back) * 86_400)) }
    }
    private func dayName(_ day: String) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX"); parser.timeZone = staffZone; parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: day) else { return "" }
        return platformDate(date.timeIntervalSince1970 + 43_200, "EEE")
    }
}

/// «دفعتان · 3 مسارات · متن واحد», leaving out what a program does not have yet.
func programLine(_ program: StaffProgram, tracks: Bool = false) -> String {
    var parts: [String] = []
    if !program.batches.isEmpty { parts.append(arabicCount(program.batches.count, one: "دفعة واحدة", two: "دفعتان", few: "دفعات", many: "دفعة")) }
    if tracks && !program.tracks.isEmpty { parts.append(arabicCount(program.tracks.count, one: "مسار واحد", two: "مساران", few: "مسارات", many: "مسارًا")) }
    if !program.matns.isEmpty { parts.append(arabicCount(program.matns.count, one: "متن واحد", two: "متنان", few: "متون", many: "متنًا")) }
    return parts.isEmpty ? "لا دفعات ولا متون بعد" : parts.joined(separator: " · ")
}
