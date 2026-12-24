import SwiftUI

struct QuizzesScreen: View {
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var navigation: AppNavigation
    @StateObject private var resource = Resource()
    @State private var filter = "الكل"
    private func isOpen(_ row: JSON) -> Bool {
        row["retry_approved"].flag || row["is_recovery_quiz"].flag || (!row["score"].exists && !row["performance_expired"].flag && LessonLogic.available(row) && (!row["close_at"].exists || row["close_at"].double > Date().timeIntervalSince1970))
    }
    private var open: [JSON] { resource.value["quizzes"].rows.filter { isOpen($0) } }
    private var shown: [JSON] {
        resource.value["quizzes"].rows.filter { row in
            if filter == "النتائج" { return row["score"].exists }
            if filter == "متاحة الآن" { return isOpen(row) }
            return true
        }
    }
    var body: some View {
        Page {
            ScreenHeader(eyebrow: resource.value.exists ? (open.isEmpty ? "لا اختبار ينتظرك الآن" : "\(quizCount(open.count)) بانتظارك") : nil, title: "الاختبارات")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { ForEach(["الكل", "متاحة الآن", "النتائج"], id: \.self) { value in FilterPill(title: value, selected: filter == value) { filter = value } } }.padding(.vertical, 2)
            }
            ResourceStatus(resource: resource) { Task { await load() } }
            if resource.value.exists && shown.isEmpty {
                VStack(spacing: 12) {
                    EmptyState(title: "لا توجد اختبارات هنا", subtitle: "لا شيء في هذا التصنيف الآن.", icon: "checkmark.seal")
                    if filter != "الكل" { Button("عرض الكل") { filter = "الكل" }.font(Palette.font(15, bold: true)) }
                }
            }
            ForEach(shown) { quiz in
                NavigationLink { QuizScreen(id: quiz.id) } label: { QuizRow(quiz: quiz, status: quizStatus(quiz)) }
                    .buttonStyle(PressStyle()).disabled(!LessonLogic.available(quiz) && !quiz["retry_approved"].flag && !quiz["is_recovery_quiz"].flag)
            }
        }.clockStrip().toolbar(.hidden, for: .navigationBar).task { await load() }.refreshable { await load() }
            .navigationDestination(item: $navigation.openQuizID) { id in QuizScreen(id: id) }
    }
    private func load() async { await resource.load(session, path: "/api/mobile/student?view=quizzes") }
    private func quizStatus(_ row: JSON) -> String {
        if row["retry_approved"].flag { return "فرصة استثنائية مفتوحة" }
        if row["retry_pending"].flag { return "طلب الإعادة قيد المراجعة" }
        if row["score"].exists { return "النتيجة \(percent(row["score"].text))" }
        if !LessonLogic.available(row) { return "يفتح \(arabicDate(row["open_at"]))" }
        if row["performance_expired"].flag { return "انتهت مدة محاولتك · يمكن طلب إعادة" }
        if row["close_at"].double > 0 && row["close_at"].double <= Date().timeIntervalSince1970 { return "انتهت الفترة · يمكن طلب إعادة" }
        return row["close_at"].exists ? "متاح حتى \(arabicDate(row["close_at"]))" : "متاح الآن"
    }
}

/// One quiz: a badge that says what it needs from the student, then its title and state.
struct QuizRow: View {
    let quiz: JSON
    let status: String
    private var now: TimeInterval { Date().timeIntervalSince1970 }
    private var retry: Bool { quiz["retry_approved"].flag || quiz["is_recovery_quiz"].flag }
    private var locked: Bool { !LessonLogic.available(quiz, now: now) && !retry }
    private var expired: Bool { ((quiz["close_at"].double > 0 && quiz["close_at"].double <= now) || quiz["performance_expired"].flag) && !retry }
    private var badge: (Color, Color, String) {
        if quiz["score"].exists { return quiz["passed"].flag ? (Palette.greenSoft, Palette.greenDeep, "checkmark.circle") : (Palette.dangerSoft, Palette.danger, "arrow.clockwise") }
        if locked { return (Palette.sand.opacity(0.5), Palette.muted, "lock") }
        if expired { return (Palette.sand.opacity(0.5), Palette.muted, "calendar.badge.exclamationmark") }
        return (Palette.indigoSoft, Palette.brand, "square.and.pencil")
    }
    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: badge.2).font(.system(size: 18, weight: .semibold)).foregroundStyle(badge.1)
                .frame(width: 48, height: 48).background(badge.0, in: RoundedRectangle(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 3) {
                Text([quiz["duration_minutes"].int > 0 ? arabicCount(quiz["duration_minutes"].int, one: "دقيقة واحدة", two: "دقيقتان", few: "دقائق", many: "دقيقة") : "", quiz["program_name"].text].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(Palette.font(12, bold: true)).foregroundStyle(Palette.greenDeep).lineLimit(1)
                Text(quiz["title"].text).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink).lineLimit(2).multilineTextAlignment(.leading)
                Text(status).font(Palette.font(13)).foregroundStyle(retry ? Palette.greenDeep : Palette.muted)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if !locked { Image(systemName: "chevron.left").foregroundStyle(Palette.muted) }
        }.padding(16).background(Palette.paper, in: RoundedRectangle(cornerRadius: 23))
    }
}

struct QuizScreen: View {
    let id: String
    var inline: JSON = .null
    var lessonID: String? = nil
    var onLessonProgress: ((JSON) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: Session
    @StateObject private var resource = Resource()
    @State private var draft = QuizDraft()
    @State private var draftKey = ""
    @State private var result: JSON = .null
    @State private var confirm = false
    @State private var retryReason = ""
    @State private var attemptedExpirySubmit = false
    @State private var now = Date()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private var quiz: JSON { inline.exists ? inline : resource.value["quiz"] }
    private var questions: [JSON] { inline.exists ? inline["questions"].rows : resource.value["questions"].rows }
    private var review: JSON { inline["review"] }
    private var started: Bool { inline.exists || resource.value["started_at"].double > 0 }
    private var remaining: Int {
        guard !inline.exists, started else { return Int.max }
        let duration = Double(max(1, quiz["duration_minutes"].int) * 60)
        return QuizClock.remaining(start: resource.value["started_at"].double, duration: duration,
            close: quiz["close_at"].double, ignoresClose: quiz["retry_approved"].flag || quiz["is_recovery_quiz"].flag,
            now: now.timeIntervalSince1970)
    }
    private func isAnswered(_ q: JSON) -> Bool { !(draft.answers[q.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var answered: Int { questions.filter { isAnswered($0) }.count }
    private var passedReview: Bool { review.exists && review["passed"].flag }
    /// The questions are on screen and being answered.
    private var live: Bool { quiz.exists && !result.exists && !passedReview && started && !questions.isEmpty }
    var body: some View {
        ScrollViewReader { proxy in
            Page {
                ResourceStatus(resource: resource) { Task { await load() } }
                if quiz.exists {
                    heading.id("top")
                    stage(proxy)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if live {
                    QuizStrip(questions: questions.map { QuizStrip.Mark(id: $0.id, answered: isAnswered($0), saved: draft.bookmarks.contains($0.id)) },
                              remaining: inline.exists ? nil : remaining) { id in
                        withAnimation(.snappy) { proxy.scrollTo("q." + id, anchor: .top) }
                    }
                }
            }
            .onChange(of: result.exists) { _, shown in if shown { withAnimation { proxy.scrollTo("top", anchor: .top) } } }
        }
        // Nothing but the questions while they are being answered.
        .toolbar(live ? .hidden : .automatic, for: .tabBar)
        .navigationTitle(inline.exists ? "التمرين" : "الاختبار").navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .onChange(of: draft) { _, _ in if !draftKey.isEmpty { draft.save(draftKey) } }
        .onReceive(timer) { time in
            now = time
            if live, !inline.exists, remaining == 60 {
                Feel.warn()
                UIAccessibility.post(notification: .announcement, argument: "بقيت دقيقة واحدة")
            }
            if remaining == 0, !questions.isEmpty, !result.exists, !resource.busy, !attemptedExpirySubmit {
                attemptedExpirySubmit = true; Task { await submit() }
            }
        }
    }
    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(inline.exists ? "تمرين الدرس" : "على بركة الله").font(Palette.font(14, bold: true)).foregroundStyle(Palette.greenDeep)
            Text(quiz["title"].text).font(Palette.font(23, bold: true)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            if !quiz["description"].text.isEmpty { Text(quiz["description"].text).font(Palette.font(14)).foregroundStyle(Palette.muted) }
        }
    }
    @ViewBuilder private func stage(_ proxy: ScrollViewProxy) -> some View {
        if result.exists { resultCard(result) }
        else if passedReview {
            resultCard(review)
            ForEach(questions) { q in reviewCard(q) }
        } else if live { answering(proxy) }
        else if !resource.value["can_take"].flag && (quiz["score"].exists || resource.value["expired"].flag || resource.value["performance_expired"].flag) { closed }
        else { intro }
    }
    @ViewBuilder private func answering(_ proxy: ScrollViewProxy) -> some View {
        ForEach(Array(questions.enumerated()), id: \.element.id) { index, question in questionCard(question, index: index).id("q." + question.id) }
        Label("تُحفظ إجاباتك على جهازك أولًا بأول حتى تسليمها.", systemImage: "lock.iphone").font(Palette.font(12)).foregroundStyle(Palette.muted)
        if remaining == 0 { NoticeLine(text: "انتهى الوقت. نرسل إجاباتك المحفوظة؛ إذا تعذّر الاتصال أعد المحاولة بزر التسليم.", good: false) }
        PrimaryButton(title: "تسليم الإجابات", icon: "paperplane.fill", busy: resource.busy) { confirm = true }.accessibilityIdentifier("quiz.submit")
            .confirmationDialog("تسليم الاختبار؟", isPresented: $confirm, titleVisibility: .visible) {
                if let first = questions.first(where: { !isAnswered($0) }) {
                    Button("إلى أول سؤال بلا إجابة") { withAnimation(.snappy) { proxy.scrollTo("q." + first.id, anchor: .top) } }
                }
                Button("تسليم الآن") { Task { await submit() } }
                Button("مراجعة الإجابات", role: .cancel) {}
            } message: { Text("أجبت عن \(answered) من \(questions.count). لا يمكن تعديل الإجابات بعد التسليم.") }
    }
    private func reviewCard(_ q: JSON) -> some View {
        let mine = review["answers"][q.id].text, right = review["correct_answers"][q.id].text
        return Paper {
            Text(q["text"].text).font(Palette.font(17, bold: true)).foregroundStyle(Palette.ink)
            Label("إجابتك: \(answerText(q, mine))", systemImage: mine == right ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(Palette.font(15)).foregroundStyle(mine == right ? Palette.greenDeep : Palette.danger)
            if mine != right { Label("الصواب: \(answerText(q, right))", systemImage: "checkmark.circle.fill").font(Palette.font(15)).foregroundStyle(Palette.greenDeep) }
        }
    }
    @ViewBuilder private var closed: some View {
        if quiz["score"].exists { resultCard(quiz) }
        else { EmptyState(title: "انتهت فترة الأداء", subtitle: "يمكنك طلب فرصة استثنائية من إدارة البرنامج.", icon: "calendar") }
        if !inline.exists {
            Paper {
                Text(quiz["retry_pending"].flag ? "طلب الإعادة قيد المراجعة" : "طلب فرصة أخرى").font(Palette.font(20, bold: true))
                if !quiz["retry_pending"].flag {
                    TextField("سبب طلب الإعادة", text: $retryReason, axis: .vertical).fieldStyle()
                    PrimaryButton(title: "إرسال طلب الإعادة", icon: "arrow.clockwise", busy: resource.busy) {
                        Task { if await resource.perform(session, body: ["action": .string("quiz_retry_request"), "quiz_id": .string(id), "reason": .string(retryReason)]) != nil { Feel.success(); await load() } }
                    }.disabled(retryReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
    private var minutes: Int { quiz["duration_minutes"].int }
    @ViewBuilder private var intro: some View {
        let count = resource.value["question_count"].int
        HStack(spacing: 10) {
            QuizFigure(icon: "timer", value: "\(minutes)", label: (3...10).contains(minutes) ? "دقائق" : "دقيقة")
            if count > 0 { QuizFigure(icon: "list.number", value: "\(count)", label: (3...10).contains(count) ? "أسئلة" : "سؤالًا") }
            QuizFigure(icon: "checkmark.seal", value: percent(quiz["pass_score"].int), label: "درجة الاجتياز")
        }
        Paper {
            if quiz["close_at"].double > 0 {
                let left = quiz["close_at"].double - now.timeIntervalSince1970
                Label(closeLine(quiz["close_at"].double, left: left), systemImage: "calendar.badge.clock").font(Palette.font(15)).foregroundStyle(left > 0 && left < 86_400 ? Palette.danger : Palette.ink)
            }
            if quiz["attempts"].int > 0 || quiz["score"].exists {
                Label("المحاولة \(quiz["attempts"].int + 1)\(quiz["score"].exists ? " · درجتك السابقة \(percent(quiz["score"].int))" : "")", systemImage: "arrow.counterclockwise").font(Palette.font(15))
            }
            Text("قبل أن تبدأ").font(Palette.font(15, bold: true)).foregroundStyle(Palette.greenDeep)
            tip("timer", "يبدأ الوقت عند الضغط على بدء الاختبار، ويستمر حتى لو أغلقت التطبيق.")
            tip("lock.iphone", "تُحفظ إجاباتك على الجهاز أولًا بأول.")
            tip("wifi", "اختر وقتًا هادئًا واتصالًا ثابتًا.")
        }
        if resource.value["can_take"].flag {
            PrimaryButton(title: "بدء الاختبار", icon: "play.fill", busy: resource.busy) {
                Task {
                    if await resource.perform(session, body: ["action": .string("quiz_start"), "quiz_id": .string(id), "question_set_id": resource.value["question_set_id"]], success: "") != nil { Feel.tap() }
                    // Reconcile even when the network response was lost after committing.
                    await load()
                }
            }.accessibilityIdentifier("quiz.start")
        } else if resource.value.exists {
            Text("الاختبار غير متاح للمحاولة الآن.").font(Palette.font(14)).foregroundStyle(Palette.muted).frame(maxWidth: .infinity)
        }
    }
    private func tip(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.brand).frame(width: 20).accessibilityHidden(true)
            Text(text).font(Palette.font(14)).foregroundStyle(Palette.muted)
        }
    }
    private func closeLine(_ close: Double, left: Double) -> String {
        guard left > 0 else { return "أُغلق موعد الاختبار" }
        let date = "يُغلق " + platformDate(close, "EEEE d MMMM · h:mm a")
        guard left < 86_400 else { return date }
        let hours = Int(left / 3600), minutes = Int(left.truncatingRemainder(dividingBy: 3600) / 60)
        return date + " · بعد \(hours) س \(minutes) د"
    }
    private func questionCard(_ q: JSON, index: Int) -> some View {
        let saved = draft.bookmarks.contains(q.id)
        return Paper {
            HStack {
                Text("السؤال \(index + 1) من \(questions.count)").font(Palette.font(13, bold: true)).foregroundStyle(Palette.greenDeep)
                Spacer(minLength: 0)
                Button {
                    Feel.select()
                    if saved { draft.bookmarks.remove(q.id) } else { draft.bookmarks.insert(q.id) }
                } label: {
                    Image(systemName: saved ? "bookmark.fill" : "bookmark").foregroundStyle(Palette.brand).frame(width: 44, height: 44).contentShape(Rectangle())
                        .contentTransition(.symbolEffect(.replace))
                }.buttonStyle(.plain).accessibilityLabel(saved ? "إزالة علامة المراجعة" : "وضع علامة للمراجعة")
            }.padding(.vertical, -8)
            Text(q["text"].text).font(Palette.font(18, bold: true)).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
            if q["type"].text == "SHORT" {
                TextField("اكتب إجابتك…", text: Binding(get: { draft.answers[q.id] ?? "" }, set: { draft.answers[q.id] = String($0.prefix(5000)) }), axis: .vertical).lineLimit(3...8).fieldStyle().disabled(resource.busy || remaining == 0)
            } else {
                let options = q["options"].rows.isEmpty ? [JSON.string("صحيح"), JSON.string("خطأ")] : q["options"].rows
                ForEach(Array(options.enumerated()), id: \.offset) { place, option in
                    AnswerOption(letter: AnswerOption.letters[place % AnswerOption.letters.count], text: option.text, selected: draft.answers[q.id] == String(place)) {
                        withAnimation(.snappy(duration: 0.2)) { draft.answers[q.id] = String(place) }
                    }.disabled(resource.busy || remaining == 0).accessibilityIdentifier("quiz.option.\(index).\(place)")
                }
            }
        }
    }
    private func resultCard(_ value: JSON) -> some View {
        let passed = value["passed"].flag
        return VStack(spacing: 14) {
            ScoreRing(score: value["score"].double, passed: passed)
            Text(passed ? "أحسنت، اجتزت الاختبار" : "تحتاج إلى مراجعة").font(Palette.font(23, bold: true)).foregroundStyle(Palette.ink).multilineTextAlignment(.center)
            Text("حُفظت نتيجتك في المنصة").font(Palette.font(14)).foregroundStyle(Palette.muted)
            if inline.exists && !passed {
                Button("مراجعة وإعادة المحاولة") { result = .null; draft.submissionID = "qa_" + UUID().uuidString; draft.save(draftKey) }
                    .font(Palette.font(15, bold: true)).buttonStyle(.bordered).tint(Palette.brand)
            }
            if !inline.exists && result.exists { PrimaryButton(title: "العودة إلى الاختبارات", icon: "list.bullet") { dismiss() } }
            if inline.exists && passed { PrimaryButton(title: "متابعة الدرس", icon: "checkmark") { dismiss() } }
        }
        .frame(maxWidth: .infinity).padding(24).background(Palette.paper, in: RoundedRectangle(cornerRadius: 26))
    }
    private func answerText(_ q: JSON, _ value: String) -> String {
        if q["type"].text == "SHORT" { return value }
        let choices = q["options"].rows.isEmpty ? [.string("صحيح"), .string("خطأ")] : q["options"].rows
        if let index = Int(value), choices.indices.contains(index) { return choices[index].text }
        return value
    }
    private func load() async {
        if !inline.exists { await resource.load(session, path: apiQuery("/api/mobile/student", ["view": "quiz", "id": id])) }
        guard quiz.exists else { return }
        let key = QuizDraft.key(user: session.userID, quiz: id, set: resource.value["question_set_id"].text, attempt: resource.value["attempt_number"].int)
        if draftKey != key { draftKey = key; draft = QuizDraft.read(key); draft.save(key) }
    }
    private func submit() async {
        guard !questions.isEmpty, !result.exists else { return }
        let ids = Set(questions.map(\.id))
        let answers = draft.answers.filter { ids.contains($0.key) }.mapValues { value -> JSON in
            if let number = Int(value) { return .number(Double(number)) }; return .string(value)
        }
        // Persist the id before sending; a manual network retry must reuse it.
        draft.save(draftKey)
        var body: [String: JSON] = ["action": .string("quiz_submit"), "quiz_id": .string(id),
            "question_set_id": resource.value["question_set_id"], "attempt_number": resource.value["attempt_number"],
            "question_ids": .array(questions.map { .string($0.id) }), "answers": .object(answers), "submission_id": .string(draft.submissionID)]
        if let lessonID { body["lesson_id"] = .string(lessonID) }
        if let response = await resource.perform(session, body: body, success: "تم تسليم الاختبار") {
            withAnimation { result = response["attempt"] }
            QuizDraft.clear(draftKey)
            if result["passed"].flag { Feel.success() } else { Feel.warn() }
            if response["lesson_progress"].exists { onLessonProgress?(response["lesson_progress"]) }
        }
    }
}

// MARK: - Pieces

/// Always in view while answering: the time left, how much is answered, and a
/// number for every question that leads to it.
struct QuizStrip: View {
    struct Mark: Identifiable { let id: String, answered: Bool, saved: Bool }
    let questions: [Mark]
    /// Nil for a lesson exercise, which has no clock.
    let remaining: Int?
    var jump: (String) -> Void
    private var answered: Int { questions.filter(\.answered).count }
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("أجبت عن \(answered) من \(questions.count)").font(Palette.font(14, bold: true)).foregroundStyle(Palette.ink)
                    .contentTransition(.numericText())
                Spacer()
                if let remaining {
                    let urgent = remaining <= 60
                    Label(String(format: "%02d:%02d", remaining / 60, remaining % 60), systemImage: "timer")
                        .font(Palette.font(16, bold: true)).monospacedDigit().foregroundStyle(urgent ? Palette.danger : Palette.brand)
                        .padding(.horizontal, 12).padding(.vertical, 5).background(urgent ? Palette.dangerSoft : Palette.indigoSoft, in: Capsule())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(remaining < 60 ? "بقي أقل من دقيقة" : "الوقت المتبقي: \(arabicCount(remaining / 60, one: "دقيقة واحدة", two: "دقيقتان", few: "دقائق", many: "دقيقة"))")
                        .accessibilityIdentifier("quiz.clock")
                }
            }.padding(.horizontal, 20)
            if questions.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(questions.enumerated()), id: \.element.id) { index, mark in
                            Button { Feel.select(); jump(mark.id) } label: {
                                Text("\(index + 1)").font(Palette.font(13, bold: true)).foregroundStyle(mark.answered ? .white : Palette.muted)
                                    .frame(width: 34, height: 34).background(mark.answered ? Palette.greenFill : Palette.paper, in: Circle())
                                    .overlay(Circle().stroke(mark.answered ? .clear : Palette.sand, lineWidth: 1.2))
                                    .overlay(alignment: .topTrailing) {
                                        if mark.saved { Image(systemName: "bookmark.fill").font(.system(size: 11)).foregroundStyle(Palette.brand).offset(x: 3, y: -4) }
                                    }
                                    .frame(width: 40, height: 44).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                                .accessibilityLabel("السؤال \(index + 1)، \(mark.answered ? "أُجيب" : "بلا إجابة")\(mark.saved ? "، عليه علامة مراجعة" : "")")
                        }
                    }.padding(.horizontal, 17)
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.top, 8).padding(.bottom, questions.count > 1 ? 2 : 10).background(Palette.canvas)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.sand.opacity(0.7)).frame(height: 1) }
    }
}

/// One choice: its letter, its words, and a clear mark once chosen.
struct AnswerOption: View {
    static let letters = ["أ", "ب", "ج", "د", "هـ", "و", "ز", "ح"]
    let letter: String, text: String, selected: Bool
    var pick: () -> Void
    var body: some View {
        Button { if !selected { Feel.select() }; pick() } label: {
            HStack(spacing: 12) {
                Text(letter).font(Palette.font(15, bold: true)).foregroundStyle(selected ? .white : Palette.brand)
                    .frame(width: 34, height: 34).background(selected ? Palette.brand : Palette.indigoSoft, in: Circle()).dynamicTypeSize(...DynamicTypeSize.xLarge)
                Text(text).font(Palette.font(16, bold: selected)).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if selected { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Palette.brand) }
            }
            .padding(12).frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            .background(selected ? Palette.indigoSoft : Palette.canvas, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? Palette.brand : .clear, lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(PressStyle()).accessibilityElement(children: .ignore).accessibilityLabel(text).accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// A figure before the quiz starts: how long, how many, what passes.
struct QuizFigure: View {
    let icon: String, value: String, label: String
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.brand)
            Text(value).font(Palette.font(22, bold: true)).foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.6)
        }.frame(maxWidth: .infinity).padding(.vertical, 16).background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
            .accessibilityElement(children: .combine)
    }
}

/// The mark, drawn as a ring that fills once.
struct ScoreRing: View {
    let score: Double, passed: Bool
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            Circle().stroke(Palette.sand.opacity(0.6), lineWidth: 11)
            Circle().trim(from: 0, to: max(0.001, shown)).stroke(passed ? Palette.green : Palette.brand, style: StrokeStyle(lineWidth: 11, lineCap: .round)).rotationEffect(.degrees(-90))
            Text(percent(Int(score.rounded()))).font(Palette.font(34, bold: true)).foregroundStyle(passed ? Palette.greenDeep : Palette.brand)
        }
        .frame(width: 142, height: 142).dynamicTypeSize(...DynamicTypeSize.large)
        .onAppear {
            let end = min(1, max(0, score / 100))
            if reduceMotion { shown = end } else { withAnimation(.easeOut(duration: 0.9)) { shown = end } }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("الدرجة \(Int(score.rounded())) بالمئة")
    }
}
