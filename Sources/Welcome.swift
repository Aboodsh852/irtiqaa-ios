import SwiftUI

/// The logo exactly as drawn, with its dark caption, on the light page.
struct WelcomeLogo: View {
    var size: CGFloat = 170
    var body: some View {
        Image("LogoOnLight").resizable().scaledToFit().frame(width: size, height: size)
            .accessibilityLabel("شعار الارتقاء")
    }
}

/// Shown while the saved session is restored: the logo writes itself in on the
/// plain launch colour, then its minaret keeps climbing until the app is ready.
struct NativeLaunch: View {
    @State private var words = false
    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()
            IslamicLattice(fadeTo: 0.55).ignoresSafeArea()
            VStack(spacing: 14) {
                ErteqaaMarkAnimated(width: 250, loop: true)
                Text("جمعية الارتقاء الخيرية").font(Palette.font(14, bold: true)).foregroundStyle(Palette.muted).opacity(words ? 1 : 0)
                BrandRule().opacity(words ? 1 : 0)
                Text("رفيق رحلتك في طلب العلم").font(Palette.font(19, bold: true)).foregroundStyle(Palette.ink).opacity(words ? 1 : 0)
            }
        }
        .accessibilityElement(children: .combine).accessibilityLabel("الارتقاء، جارٍ الفتح")
        .onAppear { withAnimation(.easeOut(duration: 0.7).delay(1.05)) { words = true } }
    }
}

private struct IntroPage { let icon: String, title: String, body: String }
private let introPages = [
    IntroPage(icon: "books.vertical", title: "أهلًا بك في الارتقاء",
              body: "منصة لطلب العلم الشرعي، تجمع دروسك واختباراتك ومتابعة مشرفك في مكان واحد."),
    IntroPage(icon: "point.topleft.down.to.point.bottomright.curvepath", title: "دروسك خطوة بخطوة",
              body: "شاهد، واقرأ الملحق، وسمّع، ثم ثبّت ما تعلمته بتمرين قصير، ويحفظ التطبيق موضعك لتكمل من حيث توقفت."),
    IntroPage(icon: "bell.badge", title: "لا يفوتك شيء",
              body: "اختبارات بمواعيدها، ومشرف يراجع تسميعك، وتنبيهات تصلك بكل درس جديد."),
]
private let hadith = "«مَنْ سَلَكَ طَرِيقًا يَلْتَمِسُ فِيهِ عِلْمًا، سَهَّلَ اللَّهُ لَهُ بِهِ طَرِيقًا إِلَى الْجَنَّةِ»"

/// First run only: three short pages about the app, then the sign-in.
/// Also opened from «عن التطبيق» on the sign-in screen.
struct IntroScreen: View {
    var finishTitle = "ابدأ رحلتك"
    var onFinish: () -> Void
    @State private var page = 0
    private var last: Bool { page == introPages.count - 1 }
    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()
            IslamicLattice(fadeTo: 0.5).ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    if !last { Button("تخطَّ") { onFinish() }.font(Palette.font(15)).foregroundStyle(Palette.muted).frame(minHeight: 44).accessibilityIdentifier("intro.skip") }
                }.frame(height: 48).padding(.horizontal, 20)
                WelcomeLogo(size: 150)
                TabView(selection: $page) {
                    ForEach(introPages.indices, id: \.self) { index in
                        let item = introPages[index]
                        VStack(spacing: 16) {
                            Image(systemName: item.icon).font(.system(size: 28, weight: .medium)).foregroundStyle(Palette.brand)
                                .frame(width: 68, height: 68).background(Palette.indigoSoft, in: Circle())
                            Text(item.title).font(Palette.font(25, bold: true)).foregroundStyle(Palette.ink).multilineTextAlignment(.center)
                            Text(item.body).font(Palette.font(16)).foregroundStyle(Palette.muted).multilineTextAlignment(.center).lineSpacing(5)
                                .fixedSize(horizontal: false, vertical: true)
                        }.padding(.horizontal, 30).frame(maxWidth: 520).tag(index)
                    }
                }.tabViewStyle(.page(indexDisplayMode: .never))
                HStack(spacing: 7) {
                    ForEach(introPages.indices, id: \.self) { index in
                        Capsule().fill(index == page ? Palette.brand : Palette.sand).frame(width: index == page ? 22 : 8, height: 8)
                    }
                }.animation(.easeOut(duration: 0.2), value: page).accessibilityHidden(true)
                VStack(spacing: 6) {
                    BrandRule(width: 110)
                    Text(hadith).font(Palette.font(14, bold: true)).foregroundStyle(Palette.greenDeep).multilineTextAlignment(.center)
                    Text("رواه مسلم").font(Palette.font(12)).foregroundStyle(Palette.muted)
                }.padding(.horizontal, 28).padding(.top, 18)
                PrimaryButton(title: last ? finishTitle : "التالي", icon: "arrow.left") {
                    if last { onFinish() } else { withAnimation { page += 1 } }
                }.frame(maxWidth: 480).padding(.horizontal, 24).padding(.vertical, 18).accessibilityIdentifier("intro.next")
            }
        }
    }
}

/// Sign-in: the logo on the warm page above, the form on a white sheet below.
struct LoginScreen: View {
    @EnvironmentObject private var session: Session
    @ObservedObject private var vault = AccountVault.shared
    @State private var email = ""
    @State private var password = ""
    @State private var passwordVisible = false
    @State private var forgot = false
    @State private var resetDone = false
    @State private var about = false
    @FocusState private var focus: Field?
    private enum Field { case email, password }
    private var canSubmit: Bool { !email.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty && !session.busy }
    var body: some View {
        ZStack(alignment: .bottom) {
            Palette.canvas.ignoresSafeArea()
            IslamicLattice(fadeTo: 0.45).ignoresSafeArea()
            // Keeps the white sheet reaching the bottom edge when the form is short.
            VStack(spacing: 0) { Spacer(); Palette.paper.frame(height: 300) }.ignoresSafeArea()
            GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: 6) {
                        WelcomeLogo(size: 160)
                        Text("أهلًا بك").font(Palette.font(27, bold: true)).foregroundStyle(Palette.ink)
                        BrandRule().padding(.top, 4)
                    }.padding(.top, 12).padding(.bottom, 20)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("تسجيل الدخول").font(Palette.font(22, bold: true)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                        Text("ادخل بحساب الطالب في منصة الارتقاء").font(Palette.font(14)).foregroundStyle(Palette.muted).padding(.bottom, 6)
                        if !vault.accounts.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("حسابات محفوظة على هذا الجهاز").font(Palette.font(13, bold: true)).foregroundStyle(Palette.greenDeep)
                                ForEach(vault.accounts) { saved in
                                    Button { session.switchTo(saved) } label: {
                                        HStack(spacing: 10) {
                                            StaffAvatar(name: saved.name, size: 36)
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(saved.name).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                                                Text(roleWord(saved.role)).font(Palette.font(12)).foregroundStyle(Palette.muted)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.left").foregroundStyle(Palette.muted)
                                        }.padding(10).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 16))
                                    }.buttonStyle(PressStyle())
                                }
                            }.padding(.bottom, 8)
                        }
                        HStack {
                            Image(systemName: "envelope").foregroundStyle(Palette.muted)
                            TextField("البريد الإلكتروني", text: $email).keyboardType(.emailAddress).textContentType(.username)
                                .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.next)
                                .focused($focus, equals: .email).onSubmit { focus = .password }
                                .accessibilityIdentifier("login.email")
                        }.fieldStyle()
                        HStack {
                            Image(systemName: "lock").foregroundStyle(Palette.muted)
                            Group {
                                if passwordVisible { TextField("كلمة المرور", text: $password) }
                                else { SecureField("كلمة المرور", text: $password) }
                            }.textContentType(.password).submitLabel(.done).focused($focus, equals: .password)
                                .onSubmit { if canSubmit { submit() } }.accessibilityIdentifier("login.password")
                            Button { passwordVisible.toggle() } label: { Image(systemName: passwordVisible ? "eye.slash" : "eye").foregroundStyle(Palette.muted).frame(width: 44, height: 44) }
                                .accessibilityLabel(passwordVisible ? "إخفاء كلمة المرور" : "إظهار كلمة المرور")
                        }.padding(.vertical, -8).fieldStyle()
                        if let problem = session.problem { Text(problem).foregroundStyle(Palette.danger).font(Palette.font(14)).fixedSize(horizontal: false, vertical: true) }
                        if resetDone { Text("تم تغيير كلمة المرور. ادخل بكلمتك الجديدة.").foregroundStyle(Palette.greenDeep).font(Palette.font(14)) }
                        PrimaryButton(title: session.busy ? "جارٍ الدخول…" : "دخول", icon: "arrow.left", busy: session.busy) { submit() }
                            .disabled(!canSubmit).opacity(canSubmit || session.busy ? 1 : 0.55).padding(.top, 6).accessibilityIdentifier("login.submit")
                        Button("نسيت كلمة المرور؟") { resetDone = false; forgot = true }.font(Palette.font(15, bold: true)).foregroundStyle(Palette.brand)
                            .frame(maxWidth: .infinity, minHeight: 48).accessibilityIdentifier("login.forgot")
                        Divider().overlay(Palette.sand)
                        HStack {
                            Button { about = true } label: { Label("عن التطبيق", systemImage: "info.circle") }.frame(minHeight: 48)
                            Spacer()
                            Link("سياسة الخصوصية", destination: LegalLinks.privacy).frame(minHeight: 48)
                        }.font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand)
                    }.frame(maxWidth: 480).padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 46).frame(maxWidth: .infinity)
                        // The sheet always reaches the bottom edge, whatever the screen height.
                        .frame(maxHeight: .infinity, alignment: .top)
                        .background {
                            UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32).fill(Palette.paper)
                                .shadow(color: Palette.brand.opacity(0.08), radius: 16, y: -4).ignoresSafeArea(edges: .bottom)
                        }
                }.frame(minHeight: proxy.size.height)
            }.scrollDismissesKeyboard(.interactively).scrollBounceBehavior(.basedOnSize)
            }.ignoresSafeArea(.container, edges: .bottom)
        }
        .sheet(isPresented: $forgot) { ForgotPasswordSheet(email: email) { newEmail in email = newEmail; password = ""; forgot = false; resetDone = true } }
        .fullScreenCover(isPresented: $about) { IntroScreen(finishTitle: "العودة لتسجيل الدخول") { about = false } }
    }
    private func submit() { focus = nil; Task { await session.login(email: email, password: password) } }
}

/// Self-service reset with the registered email and birth date, as on Android.
struct ForgotPasswordSheet: View {
    @State var email: String
    var onDone: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var birth = Calendar.current.date(byAdding: .year, value: -15, to: Date()) ?? Date()
    @State private var newPassword = ""
    @State private var confirm = ""
    @State private var busy = false
    @State private var error: String?
    private var valid: Bool { email.contains("@") && newPassword.count >= 8 && newPassword == confirm }
    var body: some View {
        NavigationStack {
            Page {
                Text("استعادة كلمة المرور").font(Palette.font(22, bold: true))
                Text("أدخل بريدك وتاريخ ميلادك كما سُجّلا في المنصة، ثم اختر كلمة مرور جديدة.").font(Palette.font(14)).foregroundStyle(Palette.muted)
                TextField("البريد الإلكتروني", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled().fieldStyle()
                DatePicker("تاريخ الميلاد", selection: $birth, in: ...Date(), displayedComponents: .date)
                    .font(Palette.font(15)).environment(\.locale, Locale(identifier: "ar-u-nu-latn")).fieldStyle()
                SecureField("كلمة المرور الجديدة (8 خانات على الأقل)", text: $newPassword).textContentType(.newPassword).fieldStyle()
                SecureField("تأكيد كلمة المرور", text: $confirm).textContentType(.newPassword).fieldStyle()
                if !confirm.isEmpty && confirm != newPassword { Text("كلمتا المرور غير متطابقتين.").font(Palette.font(13)).foregroundStyle(Palette.danger) }
                if let error { Text(error).font(Palette.font(14)).foregroundStyle(Palette.danger) }
                PrimaryButton(title: "تغيير كلمة المرور", icon: "checkmark", busy: busy) { Task { await reset() } }.disabled(!valid).opacity(valid ? 1 : 0.55)
            }.toolbar { ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } } }
        }.environment(\.layoutDirection, .rightToLeft).presentationDetents([.large])
    }
    private func reset() async {
        busy = true; error = nil
        defer { busy = false }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        let clean = email.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            _ = try await API().request("/api/mobile/auth/forgot-password", body: [
                "email": .string(clean), "birth_date": .string(formatter.string(from: birth)), "new_password": .string(newPassword)])
            onDone(clean)
        } catch { self.error = error.localizedDescription }
    }
}
