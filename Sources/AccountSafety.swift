import SwiftUI

/// The store-required pages, on the website so they also open without the app.
enum LegalLinks {
    static let privacy = URL(string: "https://alerteqaa.org/privacy")!
    static let terms = URL(string: "https://alerteqaa.org/terms")!
    static let accountDeletion = URL(string: "https://alerteqaa.org/account-deletion")!
}

extension Session {
    /// «Delete my account» (App Store 5.1.1(v)): the server anonymises the account, then this phone signs out.
    func deleteAccount(password: String) async throws {
        if !demo {
            _ = try await api.request("/api/mobile/me", body: ["action": .string("delete_account"), "password": .string(password)])
        }
        logout()
    }
}

/// Privacy, terms, blocked people and «delete my account»: the part of the
/// account screen the App Store and Google Play look for. Shared by the
/// student account tab and the staff profile.
struct AccountSafetySection: View {
    @EnvironmentObject private var session: Session
    @Environment(\.openURL) private var openURL
    @State private var showingBlocks = false
    @State private var deleting = false
    var body: some View {
        VStack(spacing: 0) {
            row("hand.raised.square", Palette.brand, "سياسة الخصوصية", "ما نجمعه ولماذا ومن يراه") { openURL(LegalLinks.privacy) }
            Divider().padding(.horizontal, 16)
            row("doc.text", Palette.brand, "شروط الاستخدام", "آداب القنوات والإبلاغ عن الإساءة") { openURL(LegalLinks.terms) }
            Divider().padding(.horizontal, 16)
            row("hand.raised.slash", Palette.brand, "المحظورون", "من حظرتهم في القنوات") { showingBlocks = true }
            Divider().padding(.horizontal, 16)
            row("trash", Palette.danger, "حذف الحساب", "يُحذف حسابك وبياناتك الشخصية نهائيًا") { deleting = true }
                .accessibilityIdentifier("account.delete")
        }
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
        .sheet(isPresented: $showingBlocks) { BlockedPeopleSheet().environmentObject(session).presentationDetents([.medium, .large]) }
        .sheet(isPresented: $deleting) { DeleteAccountSheet().environmentObject(session).presentationDetents([.large]) }
    }
    private func row(_ icon: String, _ tone: Color, _ title: String, _ subtitle: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(tone).frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Palette.font(15, bold: true)).foregroundStyle(tone == Palette.danger ? Palette.danger : Palette.ink)
                    Text(subtitle).font(Palette.font(12)).foregroundStyle(Palette.muted)
                }
                Spacer()
                Image(systemName: "chevron.left").font(.footnote).foregroundStyle(Palette.muted)
            }.padding(.horizontal, 16).frame(minHeight: 58).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

private struct BlockedPeopleSheet: View {
    @EnvironmentObject private var session: Session
    @State private var people: [BlockedPerson] = []
    @State private var loaded = false
    @State private var problem: String?
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(people) { person in
                        HStack {
                            Text(person.name).font(Palette.font(16)).foregroundStyle(Palette.ink)
                            Spacer()
                            Button("إلغاء الحظر") { unblock(person) }.font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand)
                        }.frame(minHeight: 44)
                    }
                    if loaded && people.isEmpty {
                        Text("لم تحظر أحدًا. لحظر شخص اضغط مطوّلًا على رسالته في القناة.").foregroundStyle(Palette.muted)
                    }
                    if !loaded { ErteqaaLoader(size: 30).frame(maxWidth: .infinity) }
                } footer: {
                    Text(problem ?? "لا تظهر لك رسائلهم في القنوات.")
                }
            }
            .navigationTitle("المحظورون").navigationBarTitleDisplayMode(.inline)
            .task { await load() }
        }
    }
    private func load() async {
        do { people = try await ChannelAPI(session: session).blocks() } catch { problem = channelErrorText(error) }
        loaded = true
    }
    private func unblock(_ person: BlockedPerson) {
        let api = ChannelAPI(session: session)
        Task {
            do { try await api.setBlocked(person.id, false); people.removeAll { $0.id == person.id } }
            catch { problem = channelErrorText(error) }
        }
    }
}

private struct DeleteAccountSheet: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var busy = false
    @State private var problem: String?
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("حذف حسابك نهائيًا", systemImage: "exclamationmark.triangle.fill").font(Palette.font(17, bold: true)).foregroundStyle(Palette.danger)
                    Text("يُمحى اسمك وبريدك وأرقام تواصلك وتاريخ ميلادك، ورسائلك في القنوات، وتسجيلاتك الصوتية وملاحظاتك، وتخرج من التطبيق على كل أجهزتك. تبقى أرقام التقدّم دون اسم. لا يمكن التراجع عن هذا.")
                        .font(Palette.font(14)).foregroundStyle(Palette.ink)
                }
                Section("اكتب كلمة المرور للتأكيد") {
                    SecureField("كلمة المرور", text: $password).textContentType(.password).accessibilityIdentifier("account.delete.password")
                    if let problem { Text(problem).font(Palette.font(13)).foregroundStyle(Palette.danger) }
                }
                Section {
                    Button(role: .destructive) { delete() } label: {
                        HStack { Spacer(); if busy { ErteqaaLoader(size: 22) } else { Text("حذف الحساب").font(Palette.font(16, bold: true)) }; Spacer() }
                    }.disabled(password.isEmpty || busy).accessibilityIdentifier("account.delete.confirm")
                }
            }
            .navigationTitle("حذف الحساب").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() }.disabled(busy) } }
        }
    }
    private func delete() {
        busy = true; problem = nil
        Task {
            do { try await session.deleteAccount(password: password) }
            catch { problem = error.localizedDescription; busy = false }
        }
    }
}

/// Remembers, per account on this phone, that the channel rules were accepted.
enum ChannelTerms {
    static func accepted(_ userID: String) -> Bool { UserDefaults.standard.bool(forKey: "channel_terms_v1:" + userID) }
    static func accept(_ userID: String) { UserDefaults.standard.set(true, forKey: "channel_terms_v1:" + userID) }
}

/// The App Store asks that people accept the rules before they can write to others (Guideline 1.2).
struct ChannelTermsGate<Content: View>: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var agreed = false
    @ViewBuilder let content: () -> Content
    var body: some View {
        if agreed || ChannelTerms.accepted(session.userID) {
            content()
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Image(systemName: "checkmark.shield").font(.system(size: 40)).foregroundStyle(Palette.brand)
                    Text("قبل أن تشارك في القنوات").font(Palette.font(22, bold: true)).foregroundStyle(Palette.ink)
                    Text("القنوات مجلس علم، فلا تسامح فيها مع:").font(Palette.font(16)).foregroundStyle(Palette.ink)
                    ForEach(["المحتوى المسيء أو الفاحش أو غير اللائق", "السبّ والتنمّر والتحرّش والتهديد", "الإعلانات والرسائل المزعجة"], id: \.self) { item in
                        Label(item, systemImage: "xmark.circle").font(Palette.font(15)).foregroundStyle(Palette.ink)
                    }
                    Text("اضغط مطوّلًا على أي رسالة لتُبلغ عنها أو تحظر صاحبها. يراجع المشرفون البلاغات خلال 24 ساعة، ويُخرَج المخالف.")
                        .font(Palette.font(14)).foregroundStyle(Palette.muted)
                    Button("قراءة شروط الاستخدام كاملة") { openURL(LegalLinks.terms) }.font(Palette.font(15, bold: true)).foregroundStyle(Palette.brand)
                    Button {
                        ChannelTerms.accept(session.userID); agreed = true
                    } label: {
                        Text("أوافق على الشروط").font(Palette.font(16, bold: true)).foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 52).background(Palette.brand, in: RoundedRectangle(cornerRadius: 18))
                    }.buttonStyle(.plain).padding(.top, 8).accessibilityIdentifier("channel.terms.agree")
                    Button("ليس الآن") { dismiss() }.font(Palette.font(15)).foregroundStyle(Palette.muted).frame(maxWidth: .infinity, minHeight: 44)
                }.padding(24)
            }.background(Palette.canvas)
        }
    }
}
