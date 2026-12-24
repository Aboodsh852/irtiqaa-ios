import SwiftUI

/*
 * «المزيد»: the student's own corner (MoreUi.kt). The motivation card on top
 * opens «محفزاتي»; below it the garden, the weekly plan and the rewards store,
 * the appearance, what is kept on this phone, and the academic profile.
 */

struct MoreScreen: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var center = MotivationCenter.shared
    @ObservedObject private var vault = AccountVault.shared
    @ObservedObject private var downloads = OfflineStore.shared
    @State private var switching = false
    var body: some View {
        let m = center.value
        Page {
            ScreenHeader(eyebrow: nil, title: "المزيد")
            NavigationLink { MotivationScreen() } label: { MotivationTeaser(name: session.user["full_name"].text) }
                .buttonStyle(PressStyle()).accessibilityIdentifier("more.motivation").entrance(0)
            if center.ready {
                HStack(spacing: 8) {
                    QuickStat(glyph: .cert, value: "\(center.earnedBadges)/\(center.badges.count)", label: "أوسمة")
                    QuickStat(glyph: .target, value: "\(center.openChallenges)", label: "تحديات")
                    QuickStat(glyph: .trophy, value: center.myRank.map { "#\($0)" } ?? "—", label: "ترتيبي")
                }.entrance(1)
            }
            SectionHeading(title: "رحلتي")
            NavigationLink { GardenScreen() } label: {
                MoreRow(icon: "leaf", title: "بستاني", subtitle: "بستانك ثلاثي الأبعاد: يُزرع مع كل درس، وتُقطف ثماره", tint: Palette.greenDeep)
            }.buttonStyle(PressStyle()).accessibilityIdentifier("more.garden")
            NavigationLink { StudentWeeklyScreen() } label: {
                MoreRow(icon: "calendar", title: "خطة الأسبوع", subtitle: "ما كتبه مشرفك لهذا الأسبوع، يومًا بيوم")
            }.buttonStyle(PressStyle()).accessibilityIdentifier("more.weekly")
            NavigationLink { MyCertificatesScreen() } label: {
                MoreRow(icon: "rosette", title: "شهاداتي", subtitle: "شهادات البرامج التي أتممتها، جاهزة للتحميل")
            }.buttonStyle(PressStyle()).accessibilityIdentifier("more.certificates")
            NavigationLink { MistakesScreen() } label: {
                MoreRow(icon: "checklist", title: "مراجعة أخطائي", subtitle: "الأسئلة التي أخطأت فيها مع إجاباتها الصحيحة")
            }.buttonStyle(PressStyle()).accessibilityIdentifier("more.mistakes")
            NavigationLink { RewardStoreScreen() } label: {
                MoreRow(icon: "gift", title: "متجر المكافآت",
                        subtitle: center.ready ? "رصيدك \(pointCount(m["points"]["total"].int)) · استبدلها بما يسرّك" : "استبدل نقاطك بمكافآت حقيقية", tint: Palette.greenDeep)
            }.buttonStyle(PressStyle()).accessibilityIdentifier("more.store")
            SectionHeading(title: "قلبي")
            NavigationLink { IntentionScreen() } label: {
                MoreRow(icon: "lock", title: "خزانة النية", subtitle: "اكتب نيّتك واختمها، وتُفتح يوم تتمّ رحلتك", tint: Palette.greenDeep)
            }.buttonStyle(PressStyle()).accessibilityIdentifier("more.intention")
            NavigationLink { TasbihScreen() } label: {
                MoreRow(icon: "hand.tap", title: "المسبحة", subtitle: "عدّاد تسبيح يُحفظ في حسابك وتُحسب به الأوسمة", tint: Palette.greenDeep)
            }.buttonStyle(PressStyle()).accessibilityIdentifier("more.tasbih")
            SectionHeading(title: "مع الناس")
            NavigationLink { StudentMessagesScreen() } label: {
                MoreRow(icon: "message", title: "الرسائل", subtitle: "راسل مشرفك وزملاء دفعتك")
            }.buttonStyle(PressStyle()).accessibilityIdentifier("more.messages")
            NavigationLink { StudyRoomScreen() } label: {
                MoreRow(icon: "person.3", title: "ديوان المذاكرة", subtitle: "جلسة مذاكرة بوقت واحد مع زملائك")
            }.buttonStyle(PressStyle()).accessibilityIdentifier("more.study")
            SectionHeading(title: "المظهر")
            ThemeSwitcherCard()
            SectionHeading(title: "على هذا الجهاز")
            NavigationLink { DownloadsScreen() } label: {
                MoreRow(icon: "arrow.down.circle", title: "التنزيلات",
                        subtitle: downloads.items.isEmpty ? "احفظ ملفات الدروس وصوتياتها للقراءة والاستماع دون إنترنت"
                            : "\(downloads.items.count) ملفًا · \(byteText(downloads.items.reduce(0) { $0 + $1.bytes }))")
            }.buttonStyle(PressStyle()).accessibilityIdentifier("more.downloads")
            Button { switching = true } label: {
                MoreRow(icon: "person.2", title: "حساباتي",
                        subtitle: vault.accounts.count > 1 ? "\(vault.accounts.count) حسابات على هذا الجهاز · بدّل بلمسة" : "أضف حسابًا آخر وبدّل بينها دون إعادة الدخول")
            }.buttonStyle(PressStyle()).accessibilityIdentifier("more.accounts")
            SectionHeading(title: "حسابي")
            NavigationLink { AccountScreen() } label: {
                MoreRow(icon: "person.text.rectangle", title: "ملفي الأكاديمي", subtitle: "بياناتي وتعديلها، برامجي، الخصوصية وتسجيل الخروج")
            }.buttonStyle(PressStyle()).accessibilityIdentifier("more.profile")
            NavigationLink { JoinProgramScreen() } label: {
                MoreRow(icon: "graduationcap", title: "انضمام لبرنامج أو مسار", subtitle: "ما هو مفتوح للتسجيل الآن، بحسابك نفسه")
            }.buttonStyle(PressStyle()).accessibilityIdentifier("more.join")
        }
        .clockStrip().toolbar(.hidden, for: .navigationBar)
        .task { await center.refresh(session) }
        .refreshable { await center.refresh(session) }
        .sheet(isPresented: $switching) { AccountSwitcherSheet().presentationDetents([.medium, .large]) }
    }
}

struct MotivationTeaser: View {
    let name: String
    @ObservedObject private var center = MotivationCenter.shared
    var body: some View {
        let m = center.value
        HStack(spacing: 14) {
            LevelRing(progress: center.levelProgress, level: max(1, m["points"]["level"].int), size: 80)
            VStack(alignment: .leading, spacing: 3) {
                Text("محفزاتي").font(Palette.font(13, bold: true)).foregroundStyle(Palette.onPurple)
                Text(name).font(Palette.font(17, bold: true)).foregroundStyle(.white).lineLimit(1)
                Text(center.ready ? "\(pointCount(m["points"]["total"].int)) · الدرجة \(m["points"]["tier"]["label"].text) · سلسلة \(m["streak"]["current"].int)"
                     : "النقاط والأوسمة والتحديات")
                    .font(Palette.font(12)).foregroundStyle(.white.opacity(0.92)).lineLimit(1).minimumScaleFactor(0.8)
                if let next = center.nextBadge {
                    HStack(spacing: 6) {
                        Insignia(glyph: badgeGlyph(next), size: 22, earned: false, progress: MotivationCenter.progress(next))
                        ProgressView(value: MotivationCenter.progress(next)).tint(Palette.green)
                        Text("\(next["progress"]["current"].int)/\(next["progress"]["target"].int)").font(Palette.font(10)).foregroundStyle(.white.opacity(0.92))
                    }.padding(.top, 4)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.left").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
        }
        .padding(18)
        .background { ZStack { Palette.hero; IslamicLattice(cell: 44, opacity: 0.12, fadeTo: 1.4, tint: .white) } }
        .clipShape(RoundedRectangle(cornerRadius: 30))
        .accessibilityElement(children: .combine)
    }
}

struct QuickStat: View {
    let glyph: Glyph, value: String, label: String
    var body: some View {
        VStack(spacing: 2) {
            Insignia(glyph: glyph, size: 38)
            Text(value).font(Palette.font(17, bold: true)).foregroundStyle(Palette.brand).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(Palette.font(11)).foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }
}

func byteText(_ bytes: Int64) -> String {
    switch bytes {
    case 1_000_000_000...: return String(format: "%.1f غ.ب", Double(bytes) / 1e9)
    case 1_000_000...: return String(format: "%.1f م.ب", Double(bytes) / 1e6)
    case 1_000...: return "\(bytes / 1000) ك.ب"
    default: return "\(bytes) بايت"
    }
}

// MARK: - The rewards store

struct RewardStoreScreen: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var center = MotivationCenter.shared
    @State private var confirm: JSON?
    @State private var busy = false
    @State private var message: String?
    @State private var failed: String?
    var body: some View {
        let store = center.extras["store"]
        Group {
            if store.exists {
                let points = store["points"].int
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        HeroCard {
                            Text("رصيدك").font(Palette.font(13, bold: true)).foregroundStyle(Palette.onPurple)
                            Text("\(pointCount(points))").font(Palette.font(30, bold: true)).foregroundStyle(.white)
                            Text("تُخصم النقاط عند الطلب، وتُعاد إليك كاملة إن لم يُعتمد.").font(Palette.font(13)).foregroundStyle(.white.opacity(0.92))
                        }.entrance(0)
                        if store["rewards"].rows.isEmpty {
                            EmptyState(title: "لا مكافآت في برنامجك بعد", subtitle: "تابع جمع النقاط؛ ستظهر هنا حين يضيفها المشرف.", icon: "gift")
                        }
                        ForEach(Array(store["rewards"].rows.enumerated()), id: \.element.id) { index, reward in
                            RewardRow(reward: reward, points: points, busy: busy) { confirm = reward }.entrance(index + 1)
                        }
                        if !store["claims"].rows.isEmpty {
                            SectionHeading(title: "طلباتي", subtitle: "ما طلبته من مكافآت وحالته")
                            ForEach(store["claims"].rows) { claim in
                                let status = claim["status"].text
                                HStack {
                                    Text(claim["title"].text).font(Palette.font(15)).foregroundStyle(Palette.ink)
                                    Spacer()
                                    Text(status == "APPROVED" ? "سُلِّمت" : status == "REJECTED" ? "لم تُعتمد · أُعيدت النقاط" : "تنتظر المشرف")
                                        .font(Palette.font(12, bold: true))
                                        .foregroundStyle(status == "APPROVED" ? Palette.greenDeep : status == "REJECTED" ? Palette.danger : Palette.brand)
                                }.padding(14).background(Palette.paper, in: RoundedRectangle(cornerRadius: 18))
                            }
                        }
                    }.padding(18).frame(maxWidth: 720).frame(maxWidth: .infinity)
                }
            } else if let failed {
                VStack(spacing: 12) {
                    EmptyState(title: "تعذّر التحميل", subtitle: failed, icon: "wifi.exclamationmark")
                    Button("إعادة المحاولة") { Task { await load() } }.font(Palette.font(15, bold: true))
                }.padding(20)
            } else { BrandLoading() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(Palette.canvas)
        .navigationTitle("متجر المكافآت").navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .alert("طلب «\(confirm?["title"].text ?? "")»", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            Button("اطلبها") { if let reward = confirm { claim(reward) } }
            Button("إلغاء", role: .cancel) {}
        } message: { Text("تُخصم \(pointCount(confirm?["cost_points"].int ?? 0)) الآن، ويصل طلبك إلى المشرف ليسلّمك المكافأة.") }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("حسنًا") {} }
    }
    private func load() async {
        do { try await center.reloadExtras(session); failed = nil }
        catch { if !center.extras.exists { failed = "تعذّر التحميل. تحقق من الاتصال ثم أعد المحاولة." } }
    }
    private func claim(_ reward: JSON) {
        busy = true
        Task {
            defer { busy = false }
            do { try await center.claimReward(reward.id, session); message = "وصل طلبك إلى المشرف. بارك الله في جهدك!" }
            catch { message = error.localizedDescription }
            await load()
        }
    }
}

struct RewardRow: View {
    let reward: JSON
    let points: Int
    let busy: Bool
    var ask: () -> Void
    var body: some View {
        let cost = reward["cost_points"].int
        let stock = reward["stock"].exists ? reward["stock"].int : -1
        let pending = reward["my_status"].text == "PENDING"
        let affordable = points >= cost
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Insignia(glyph: .gift, size: 48, earned: points >= cost || pending)
                VStack(alignment: .leading, spacing: 2) {
                    Text(reward["title"].text).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                    if !reward["description"].text.isEmpty { Text(reward["description"].text).font(Palette.font(13)).foregroundStyle(Palette.muted).lineLimit(3) }
                }
                Spacer(minLength: 4)
                VStack(spacing: 0) {
                    Text("\(cost)").font(Palette.font(18, bold: true)).foregroundStyle(Palette.brand)
                    Text("نقطة").font(Palette.font(10)).foregroundStyle(Palette.muted)
                }
            }
            if !affordable && !pending {
                ProgressView(value: cost > 0 ? min(1, Double(points) / Double(cost)) : 1).tint(Palette.green)
                Text("ينقصك \(pointCount(cost - points))").font(Palette.font(11)).foregroundStyle(Palette.muted)
            }
            HStack {
                Text(stock < 0 ? "" : stock == 0 ? "نفدت" : "متبقٍّ \(stock)").font(Palette.font(12)).foregroundStyle(stock == 0 ? Palette.danger : Palette.muted)
                Spacer()
                if pending {
                    Text("طلبك ينتظر المشرف").font(Palette.font(13, bold: true)).foregroundStyle(Palette.greenDeep)
                } else {
                    Button("اطلبها", action: ask).font(Palette.font(15, bold: true)).buttonStyle(.borderedProminent).tint(Palette.brand)
                        .disabled(!affordable || stock == 0 || busy)
                }
            }
        }
        .padding(16).background(Palette.paper, in: RoundedRectangle(cornerRadius: 24))
    }
}

// MARK: - The supervisor's weekly plan

struct StudentWeeklyScreen: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var center = MotivationCenter.shared
    @State private var failed: String?
    var body: some View {
        let plans = center.extras["weekly"]
        Group {
            if plans.exists && plans.rows.isEmpty {
                VStack(spacing: 10) {
                    Insignia(glyph: .calendar, size: 86, earned: false)
                    Text("لم يكتب مشرفك خطة هذا الأسبوع بعد").font(Palette.font(18, bold: true)).foregroundStyle(Palette.ink)
                    Text("ستظهر هنا يومًا بيوم حين يكتبها.").font(Palette.font(14)).foregroundStyle(Palette.muted)
                }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(32)
            } else if plans.exists {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(plans.rows) { plan in WeekPlanBlock(plan: plan) }
                    }.padding(18).frame(maxWidth: 720).frame(maxWidth: .infinity)
                }
            } else if let failed {
                EmptyState(title: "تعذّر التحميل", subtitle: failed, icon: "wifi.exclamationmark").padding(20)
            } else { BrandLoading() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(Palette.canvas)
        .navigationTitle("خطة الأسبوع").navigationBarTitleDisplayMode(.inline)
        .task {
            do { try await center.reloadExtras(session) }
            catch { if !center.extras.exists { failed = "تعذّر التحميل. تحقق من الاتصال ثم أعد المحاولة." } }
        }
    }
}

struct WeekPlanBlock: View {
    let plan: JSON
    var body: some View {
        let start = planDate(plan["week_start"].text) ?? Date()
        let today = ammanCalendar.startOfDay(for: Date())
        let end = ammanCalendar.date(byAdding: .day, value: 6, to: start) ?? start
        let thisWeek = today >= start && today <= end
        VStack(alignment: .leading, spacing: 8) {
            HeroCard {
                Text(thisWeek ? "هذا الأسبوع" : start > today ? "الأسبوع القادم" : "الأسبوع الماضي").font(Palette.font(13, bold: true)).foregroundStyle(Palette.onPurple)
                Text("من \(shortArabicDate(start)) إلى \(shortArabicDate(end))").font(Palette.font(22, bold: true)).foregroundStyle(.white)
                Text("\(plan["program_name"].text) · \(plan["supervisor_name"].text)").font(Palette.font(13)).foregroundStyle(.white.opacity(0.92))
            }
            ForEach(Array(planDays.enumerated()), id: \.offset) { index, day in
                let text = plan["days"][day.0].text
                if !text.isEmpty {
                    let date = ammanCalendar.date(byAdding: .day, value: index, to: start) ?? start
                    let isToday = ammanCalendar.isDate(date, inSameDayAs: today)
                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 4) {
                            Text("\(ammanCalendar.component(.day, from: date))").font(Palette.font(15, bold: true))
                                .foregroundStyle(isToday ? .white : Palette.brand).frame(width: 40, height: 40)
                                .background(isToday ? Palette.green : Palette.indigoSoft, in: Circle())
                            Text(day.1).font(Palette.font(11)).foregroundStyle(isToday ? Palette.greenDeep : Palette.muted)
                        }.frame(width: 58)
                        VStack(alignment: .leading, spacing: 2) {
                            if isToday { Text("اليوم").font(Palette.font(12, bold: true)).foregroundStyle(Palette.greenDeep) }
                            Text(text).font(Palette.font(16)).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14).background(isToday ? Palette.greenSoft : Palette.paper, in: RoundedRectangle(cornerRadius: 20))
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

// MARK: - Downloads

struct DownloadsScreen: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var store = OfflineStore.shared
    @State private var opened: OfflineItem?
    var body: some View {
        Group {
            if store.items.isEmpty {
                VStack(spacing: 12) {
                    EmptyState(title: "لا تنزيلات بعد", subtitle: "افتح ملف الدرس أو صوته واضغط «حفظ على الجهاز»؛ يبقى هنا للقراءة والاستماع دون إنترنت.", icon: "arrow.down.circle")
                }.padding(20)
            } else {
                List {
                    Section {
                        ForEach(store.items) { item in
                            Button { opened = item } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: item.kind == "pdf" ? "doc.richtext" : "waveform").foregroundStyle(Palette.brand)
                                        .frame(width: 40, height: 40).background(Palette.indigoSoft, in: RoundedRectangle(cornerRadius: 12))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).lineLimit(2)
                                        Text("\(item.subtitle) · \(byteText(item.bytes))").font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(1)
                                    }
                                }
                            }
                            .listRowBackground(Palette.paper)
                            .swipeActions { Button("حذف", role: .destructive) { store.remove(item) } }
                        }
                    } footer: {
                        Text("\(store.items.count) ملفًا · \(byteText(store.items.reduce(0) { $0 + $1.bytes })) على هذا الجهاز. اسحب الملف لحذفه.").font(Palette.font(12))
                    }
                }.scrollContentBackground(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(Palette.canvas)
        .navigationTitle("التنزيلات").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $opened) { item in OfflineViewer(item: item) }
    }
}

// MARK: - Accounts on this phone

struct AccountSwitcherSheet: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var vault = AccountVault.shared
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(vault.accounts) { account in
                        let current = account.token == session.token
                        Button {
                            guard !current else { return }
                            dismiss()
                            session.switchTo(account)
                        } label: {
                            HStack(spacing: 12) {
                                StaffAvatar(name: account.name, size: 42)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(account.name).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                                    Text([roleWord(account.role), account.email].filter { !$0.isEmpty }.joined(separator: " · ")).font(Palette.font(12)).foregroundStyle(Palette.muted)
                                }
                                Spacer()
                                if current { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.green) }
                            }
                        }
                        .listRowBackground(Palette.paper)
                        .swipeActions {
                            if !current { Button("إزالة", role: .destructive) { vault.remove(account) } }
                        }
                    }
                } footer: {
                    Text("تبقى الحسابات محفوظة بأمان في سلسلة مفاتيح هذا الجهاز وحده.").font(Palette.font(12))
                }
                Section {
                    Button { dismiss(); session.addAnotherAccount() } label: {
                        Label("إضافة حساب", systemImage: "person.badge.plus").font(Palette.font(16, bold: true)).foregroundStyle(Palette.brand)
                    }.listRowBackground(Palette.paper).accessibilityIdentifier("accounts.add")
                }
            }
            .scrollContentBackground(.hidden).background(Palette.canvas)
            .navigationTitle("حساباتي").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } } }
        }
    }
}

func roleWord(_ role: String) -> String {
    switch role {
    case "SUPER_ADMIN": return "المدير العام"
    case "PROGRAM_MANAGER": return "مدير برنامج"
    case "SUPERVISOR": return "مشرف"
    case "STUDENT", "": return "طالب"
    default: return ""
    }
}
