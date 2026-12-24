import SwiftUI

/*
 * «رحلتي» pages the website had (StudentJourneyUi.kt): my certificates, the
 * tasbih counter, the intention vault and the review of my mistakes. All read
 * /api/mobile/student (views journey and covenant) under the website's rules.
 */

@MainActor final class JourneyLoad: ObservableObject {
    @Published var value: JSON = .null
    @Published var error: String?
    func load(_ session: Session, view: String = "journey") async {
        do { value = try await session.call("/api/mobile/student?view=\(view)"); error = nil }
        catch { if !value.exists { self.error = "تعذّر التحميل. تحقق من الاتصال ثم أعد المحاولة." } }
    }
}

private struct JourneyState<Content: View>: View {
    @ObservedObject var load: JourneyLoad
    var retry: () -> Void
    @ViewBuilder var content: (JSON) -> Content
    var body: some View {
        if load.value.exists { content(load.value) }
        else if let error = load.error {
            VStack(spacing: 12) {
                EmptyState(title: "تعذّر التحميل", subtitle: error, icon: "wifi.exclamationmark")
                Button("إعادة المحاولة", action: retry).font(Palette.font(15, bold: true))
            }.padding(20)
        } else { BrandLoading() }
    }
}

private struct JourneyEmpty: View {
    let glyph: Glyph, title: String, detail: String
    var body: some View {
        VStack(spacing: 6) {
            Insignia(glyph: glyph, size: 96, earned: false)
            Text(title).font(Palette.font(18, bold: true)).foregroundStyle(Palette.ink).multilineTextAlignment(.center).padding(.top, 8)
            Text(detail).font(Palette.font(13)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
        }.padding(32).frame(maxWidth: .infinity)
    }
}

// MARK: - Certificates

struct MyCertificatesScreen: View {
    @EnvironmentObject private var session: Session
    @Environment(\.openURL) private var openURL
    @StateObject private var load = JourneyLoad()
    @State private var opening: String?
    var body: some View {
        ScrollView {
            JourneyState(load: load, retry: { Task { await load.load(session) } }) { data in
                let certs = data["certificates"].rows
                if certs.isEmpty {
                    JourneyEmpty(glyph: .cert, title: "لا شهادات بعد", detail: "تُمنح شهادتك تلقائيًا حين تجتاز الاختبار النهائي للبرنامج.")
                }
                LazyVStack(spacing: 12) {
                    ForEach(certs) { cert in card(cert) }
                }.padding(18)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(Palette.canvas)
        .navigationTitle("شهاداتي").navigationBarTitleDisplayMode(.inline)
        .task { await load.load(session) }
    }
    private func card(_ cert: JSON) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Insignia(glyph: .cert, size: 64, level: 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(cert["cert_name"].text.nonempty ?? "شهادة").font(Palette.font(17, bold: true)).foregroundStyle(.white)
                    if !cert["program_name"].text.isEmpty { Text(cert["program_name"].text).font(Palette.font(13)).foregroundStyle(.white.opacity(0.92)) }
                }
                Spacer(minLength: 0)
            }
            .padding(18).background(Palette.hero)
            HStack(spacing: 8) {
                if !cert["grade"].text.isEmpty { fact("التقدير", cert["grade"].text) }
                if cert["score"].exists { fact("الدرجة", percent(Int(cert["score"].double.rounded()))) }
                if cert["issued_at"].double > 0 { fact("التاريخ", platformDate(cert["issued_at"].double, "d MMMM yyyy")) }
            }.padding(.horizontal, 16).padding(.vertical, 12)
            StaffButton(title: "تحميل الشهادة", icon: "arrow.down.circle", busy: opening == cert.id, enabled: opening == nil) { open(cert) }
                .padding(.horizontal, 16).padding(.bottom, 16)
        }
        .background(Palette.paper).clipShape(RoundedRectangle(cornerRadius: 26))
    }
    private func fact(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(Palette.font(10)).foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 8).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
    /// The certificate is drawn by the website's certificate studio; a one-time link opens it signed in.
    private func open(_ cert: JSON) {
        opening = cert.id
        Task {
            defer { opening = nil }
            if let link = try? await session.call("/api/mobile/web-handoff", body: ["next": .string("/dashboard/student/certificates/\(cert.id)/generate")]),
               let url = safeURL(link["url"].text) { openURL(url) }
        }
    }
}

// MARK: - Tasbih

/// Taps count on this phone first and are kept there, then leave in small batches, one request at a time:
/// a new tap never cancels a request on its way (the server may have counted it already),
/// and leaving the screen or losing the network loses nothing.
@MainActor final class TasbihCounter: ObservableObject {
    static let shared = TasbihCounter()
    @Published private var saved: [String: Int] = [:]
    @Published private var waiting: [String: Int] = [:]
    @Published private(set) var offline = false
    private var owner: String?
    private var job: Task<Void, Never>?
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    private func key(_ owner: String) -> String { "erteqaa.tasbih." + owner }
    func count(_ phrase: String) -> Int { (saved[phrase] ?? 0) + (waiting[phrase] ?? 0) }
    var unsaved: Int { waiting.values.reduce(0, +) }

    func load(_ session: Session, _ items: [(String, Int)]) {
        if session.userID != owner {
            job?.cancel(); job = nil; saved = [:]; offline = false
            owner = session.userID
            waiting = session.demo ? [:] : (defaults.dictionary(forKey: key(session.userID)) as? [String: Int]) ?? [:]
        }
        for (phrase, n) in items { saved[phrase] = n }
        flush(session)
    }
    func tap(_ phrase: String, _ session: Session) {
        waiting[phrase, default: 0] += 1
        keep(session); flush(session)
    }
    func reset(_ phrase: String, _ session: Session) async throws {
        _ = try await session.call("/api/mobile/student", body: ["action": .string("tasbih"), "phrase": .string(phrase), "reset": .bool(true)])
        waiting[phrase] = nil; saved[phrase] = 0
        keep(session)
    }
    private func keep(_ session: Session) {
        guard let owner, !session.demo else { return }
        defaults.set(waiting.filter { $0.value > 0 }, forKey: key(owner))
    }
    private func flush(_ session: Session) {
        guard job == nil, unsaved > 0, let who = owner else { return }
        job = Task {
            defer { if owner == who { job = nil } }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                guard !Task.isCancelled, session.userID == who, let (phrase, n) = waiting.first(where: { $0.value > 0 }) else { return }
                let batch = min(n, 100)
                let body: [String: JSON] = ["action": .string("tasbih"), "phrase": .string(phrase), "delta": .number(Double(batch))]
                guard let reply = try? await session.call("/api/mobile/student", body: body) else { offline = true; return }
                guard owner == who else { return }
                offline = false
                // The server takes only a human pace; what it did not take stays for the next round.
                let added = reply["added"].exists ? min(batch, max(0, reply["added"].int)) : batch
                saved[phrase] = reply["count"].exists ? reply["count"].int : (saved[phrase] ?? 0) + added
                waiting[phrase] = max(0, (waiting[phrase] ?? 0) - added)
                keep(session)
                if added == 0 { return }
            }
        }
    }
}

/// One big circle to tap, the phrase above it, a ring that closes every 33.
struct TasbihScreen: View {
    @EnvironmentObject private var session: Session
    @StateObject private var load = JourneyLoad()
    @State private var selected = 0
    @ObservedObject private var counter = TasbihCounter.shared
    @State private var resetFailed = false
    @State private var resetAsk = false
    @State private var pressed = false
    var body: some View {
        ScrollView {
            JourneyState(load: load, retry: { Task { await load.load(session) } }) { data in
                let phrases = data["tasbih"].rows.map { $0["phrase"].text }
                if let phrase = phrases[safe: selected] {
                    let count = counter.count(phrase), pending = counter.unsaved
                    VStack(spacing: 10) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(Array(phrases.enumerated()), id: \.offset) { index, item in
                                    StaffChip(title: item.count > 28 ? String(item.prefix(28)) + "…" : item, selected: selected == index) { selected = index }
                                }
                            }.padding(.horizontal, 18)
                        }
                        Text(phrase).font(Palette.font(24, bold: true)).foregroundStyle(Palette.brand).multilineTextAlignment(.center)
                            .padding(.horizontal, 28).padding(.vertical, 8).contentTransition(.opacity)
                        Button { tap(phrase) } label: { bead(count) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("سبّح: \(phrase)، العدد \(count)")
                            .accessibilityIdentifier("tasbih.tap")
                            .sensoryFeedback(.impact(weight: (count % 33 == 0 && count > 0) ? .heavy : .light), trigger: count)
                        Text("المس الدائرة لكل تسبيحة").font(Palette.font(13)).foregroundStyle(Palette.muted)
                        Text(resetFailed ? "تعذّر التصفير. تحقق من الاتصال." : pending == 0 ? "محفوظ في حسابك" : counter.offline ? "محفوظ على هاتفك، ويُرسل حين يعود الاتصال" : "يُحفظ…").font(Palette.font(12, bold: true)).foregroundStyle(pending > 0 ? Palette.muted : Palette.greenDeep)
                        Button { resetAsk = true } label: { Label("ابدأ العدّ من الصفر", systemImage: "arrow.counterclockwise") }
                            .font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand).disabled(pending > 0 || count == 0).padding(.top, 6)
                        Text("الأوسمة تُحسب من مجموع تسبيحك.").font(Palette.font(11)).foregroundStyle(Palette.muted).padding(.bottom, 24)
                    }
                    .padding(.top, 8)
                    .alert("تصفير العدّاد؟", isPresented: $resetAsk) {
                        Button("صفّر", role: .destructive) { reset(phrase) }
                        Button("إلغاء", role: .cancel) {}
                    } message: { Text("يعود عدّ «\(phrase)» إلى الصفر.") }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(Palette.canvas)
        .navigationTitle("المسبحة").navigationBarTitleDisplayMode(.inline)
        .task {
            await load.load(session)
            if load.value.exists { counter.load(session, load.value["tasbih"].rows.map { ($0["phrase"].text, $0["count"].int) }) }
        }
    }
    private func bead(_ count: Int) -> some View {
        let round = Double(count % 33) / 33
        return ZStack {
            Circle().fill(Palette.paper)
            Circle().stroke(Palette.indigoSoft, lineWidth: 14).padding(17)
            Circle().trim(from: 0, to: max(0.001, round)).stroke(Palette.green, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                .rotationEffect(.degrees(-90)).padding(17).animation(.easeOut(duration: 0.2), value: count)
            // 33 beads around the ring; the ones already counted in this round are filled.
            ForEach(0..<33, id: \.self) { i in
                Circle().fill(i < count % 33 ? Palette.brand : Palette.sand).frame(width: 6.5, height: 6.5)
                    .offset(y: -96).rotationEffect(.degrees(Double(i) * 360 / 33))
            }
            VStack(spacing: 0) {
                Text("\(count)").font(Palette.font(56, bold: true)).foregroundStyle(Palette.brand).monospacedDigit().contentTransition(.numericText())
                Text("الجولة \(count / 33 + 1)").font(Palette.font(13, bold: true)).foregroundStyle(Palette.muted)
            }
        }
        .frame(width: 250, height: 250)
        .scaleEffect(pressed ? 0.95 : 1)
        .shadow(color: Palette.brand.opacity(0.12), radius: 18, y: 8)
    }
    private func tap(_ phrase: String) {
        resetFailed = false
        counter.tap(phrase, session)
        withAnimation(.easeOut(duration: 0.06)) { pressed = true }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5).delay(0.06)) { pressed = false }
    }
    private func reset(_ phrase: String) {
        Task { do { try await counter.reset(phrase, session); resetFailed = false } catch { resetFailed = true } }
    }
}

// MARK: - Intention vault

struct IntentionScreen: View {
    @EnvironmentObject private var session: Session
    @StateObject private var load = JourneyLoad()
    @State private var text: String?
    @State private var busy = false
    @State private var sealAsk = false
    @State private var note: String?
    var body: some View {
        ScrollView {
            JourneyState(load: load, retry: { Task { await load.load(session) } }) { data in
                let v = data["intention"]
                let sealed = v["sealed"].flag, unlocked = v["unlocked"].flag
                VStack(spacing: 12) {
                    Insignia(glyph: sealed && !unlocked ? .lock : .heart, size: 104, level: unlocked ? 3 : 2)
                    if sealed && !unlocked {
                        Text("نيّتك مختومة").font(Palette.font(24, bold: true)).foregroundStyle(Palette.ink)
                        let quizzes = v["unlocking_quizzes"].rows.map(\.text).filter { !$0.isEmpty }
                        Text("تُفتح حين تجتاز الاختبار الختامي" + (quizzes.isEmpty ? "" : ": " + quizzes.joined(separator: "، ")))
                            .font(Palette.font(15)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                        Text("«إنما الأعمال بالنيات»").font(Palette.font(16, bold: true)).foregroundStyle(Palette.brand)
                            .padding(.horizontal, 16).padding(.vertical, 10).background(Palette.indigoSoft, in: RoundedRectangle(cornerRadius: 16)).padding(.top, 8)
                    } else if unlocked {
                        Text("هذه نيّتك يوم بدأت").font(Palette.font(24, bold: true)).foregroundStyle(Palette.ink)
                        Text(v["text"].text).font(Palette.font(17)).foregroundStyle(Palette.ink).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(18).background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
                            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Palette.green))
                        Text("تقبّل الله منك، وجعل ما تعلّمت حجة لك.").font(Palette.font(15)).foregroundStyle(Palette.greenDeep)
                    } else {
                        Text("اكتب نيّتك").font(Palette.font(24, bold: true)).foregroundStyle(Palette.ink)
                        Text("لماذا تطلب هذا العلم؟ اكتبها لنفسك؛ لا يقرؤها أحد غيرك. احفظها مسودة، أو اختمها فلا تُفتح إلا بعد اجتياز الاختبار الختامي.")
                            .font(Palette.font(13)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                        TextField("نويت بطلب هذا العلم…", text: Binding(get: { text ?? v["text"].text }, set: { text = String($0.prefix(4000)); note = nil }), axis: .vertical)
                            .lineLimit(5...14).font(Palette.font(16)).fieldStyle().accessibilityIdentifier("intention.text")
                        if let note { Text(note).font(Palette.font(13)).foregroundStyle(Palette.greenDeep) }
                        let current = (text ?? v["text"].text).trimmingCharacters(in: .whitespacesAndNewlines)
                        HStack(spacing: 10) {
                            OutlineButton(title: "احفظ مسودة") { save(current, seal: false) }.disabled(busy || current.isEmpty)
                            StaffButton(title: "اختمها", icon: "lock", busy: busy, enabled: !current.isEmpty) { sealAsk = true }
                        }
                        .alert("ختم النية", isPresented: $sealAsk) {
                            Button("اختمها") { save(current, seal: true) }
                            Button("ليس الآن", role: .cancel) {}
                        } message: { Text("بعد الختم لا تُعدَّل ولا تُقرأ حتى تجتاز الاختبار الختامي. أتختمها؟") }
                    }
                }.padding(20).frame(maxWidth: 620).frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(Palette.canvas)
        .navigationTitle("خزانة النية").navigationBarTitleDisplayMode(.inline)
        .task { await load.load(session) }
    }
    private func save(_ value: String, seal: Bool) {
        busy = true
        Task {
            defer { busy = false }
            do {
                _ = try await session.call("/api/mobile/student", body: ["action": .string("intention_save"), "text": .string(value), "seal": .bool(seal)])
                if seal { await load.load(session) } else { note = "حُفظت مسودتك." }
            } catch { note = error.localizedDescription }
        }
    }
}

// MARK: - Mistakes to review

/// The questions answered wrongly lately, each with its right answer and explanation (view=covenant).
struct MistakesScreen: View {
    @EnvironmentObject private var session: Session
    @StateObject private var load = JourneyLoad()
    @State private var shown: Set<String> = []
    var body: some View {
        ScrollView {
            JourneyState(load: load, retry: { Task { await load.load(session, view: "covenant") } }) { data in
                let items = data["items"].rows
                if items.isEmpty {
                    JourneyEmpty(glyph: .shield, title: "لا أخطاء تنتظر المراجعة", detail: "حين تخطئ في سؤال يظهر هنا مع إجابته الصحيحة لتراجعه.")
                } else {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        Text("فكّر في الإجابة أولًا، ثم اكشفها.").font(Palette.font(13)).foregroundStyle(Palette.muted)
                        ForEach(items) { q in card(q) }
                    }.padding(18)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(Palette.canvas)
        .navigationTitle("مراجعة أخطائي").navigationBarTitleDisplayMode(.inline)
        .task { await load.load(session, view: "covenant") }
    }
    private func correct(_ q: JSON) -> String {
        let answer = q["correct_answer"]
        switch q["type"].text {
        case "MCQ":
            let options = q["options"].rows.map(\.text)
            return options[safe: answer.int] ?? answer.text
        case "TRUE_FALSE": return answer.flag || answer.text == "true" ? "صح" : "خطأ"
        default: return answer.text
        }
    }
    private func card(_ q: JSON) -> some View {
        let open = shown.contains(q.id)
        return Button {
            withAnimation(.snappy) { if open { shown.remove(q.id) } else { shown.insert(q.id) } }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                Text(q["question_text"].text).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                let options = q["type"].text == "MCQ" ? q["options"].rows.map(\.text) : q["type"].text == "TRUE_FALSE" ? ["صح", "خطأ"] : []
                ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                    let right = open && option == correct(q)
                    HStack(spacing: 8) {
                        Text(option).font(Palette.font(15, bold: right)).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if right { Image(systemName: "checkmark.circle.fill") }
                    }
                    .foregroundStyle(right ? Palette.greenDeep : Palette.ink).padding(.horizontal, 12).padding(.vertical, 9)
                    .background(right ? Palette.greenSoft : Palette.canvas, in: RoundedRectangle(cornerRadius: 12))
                }
                if open && options.isEmpty {
                    Label(correct(q), systemImage: "checkmark.circle.fill").font(Palette.font(15)).foregroundStyle(Palette.greenDeep)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(10).background(Palette.greenSoft, in: RoundedRectangle(cornerRadius: 14))
                    if !q["explanation"].text.isEmpty { Text(q["explanation"].text).font(Palette.font(13)).foregroundStyle(Palette.ink).multilineTextAlignment(.leading) }
                } else {
                    Text("اضغط لترى الإجابة الصحيحة").font(Palette.font(13, bold: true)).foregroundStyle(Palette.brand)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(16)
            .background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(PressStyle())
    }
}
