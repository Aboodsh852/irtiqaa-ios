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
                    .buttonStyle(.plain).disabled(!LessonLogic.available(quiz) && !quiz["retry_approved"].flag && !quiz["is_recovery_quiz"].flag)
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
                Text([quiz["duration_minutes"].int > 0 ? "\(quiz["duration_minutes"].int) دقيقة" : "", quiz["program_name"].text].filter { !$0.isEmpty }.joined(separator: " · "))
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
    private var answered: Int { questions.filter { !(draft.answers[$0.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count }
    var body: some View {
        Page {
            ResourceStatus(resource: resource) { Task { await load() } }
            if quiz.exists {
                VStack(alignment: .leading, spacing: 4) {
                    Text(inline.exists ? "تمرين الدرس" : "على بركة الله").font(Palette.font(14, bold: true)).foregroundStyle(Palette.greenDeep)
                    Text(quiz["title"].text).font(Palette.font(23, bold: true)).foregroundStyle(Palette.ink)
                    if !quiz["description"].text.isEmpty { Text(quiz["description"].text).font(Palette.font(14)).foregroundStyle(Palette.muted) }
                }
                if result.exists { resultCard(result) }
                else if review.exists && review["passed"].flag {
                    resultCard(review)
                    ForEach(questions) { q in Paper { Text(q["text"].text).font(Palette.font(18, bold: true)); Text("إجابتك: \(answerText(q, review["answers"][q.id].text))"); Text("الصواب: \(answerText(q, review["correct_answers"][q.id].text))").foregroundStyle(Palette.greenDeep) } }
                } else if started && !questions.isEmpty {
                    HStack { Pill(text: "\(answered) / \(questions.count) إجابة"); Spacer(); if !inline.exists { Label(String(format: "%02d:%02d", remaining / 60, remaining % 60), systemImage: "timer").monospacedDigit().foregroundStyle(remaining < 60 ? Palette.danger : Palette.brand) } }
                    Text("تُحفظ الإجابات على جهازك تلقائيًا حتى تسليمها.").font(Palette.font(12)).foregroundStyle(Palette.muted)
                    ForEach(Array(questions.enumerated()), id: \.element.id) { index, question in questionCard(question, index: index) }
                    PrimaryButton(title: "تسليم الإجابات", icon: "paperplane.fill", busy: resource.busy) { confirm = true }
                    if remaining == 0 { Text("انتهى الوقت. نرسل إجاباتك المحفوظة؛ إذا تعذّر الاتصال أعد المحاولة بزر التسليم.").foregroundStyle(Palette.danger) }
                } else if !resource.value["can_take"].flag && (quiz["score"].exists || resource.value["expired"].flag || resource.value["performance_expired"].flag) {
                    if quiz["score"].exists { resultCard(quiz) }
                    else { EmptyState(title: "انتهت فترة الأداء", subtitle: "يمكنك طلب فرصة استثنائية من إدارة البرنامج.", icon: "calendar") }
                    if !inline.exists {
                        Paper {
                            Text(quiz["retry_pending"].flag ? "طلب الإعادة قيد المراجعة" : "طلب فرصة أخرى").font(Palette.font(20, bold: true))
                            if !quiz["retry_pending"].flag {
                                TextField("سبب طلب الإعادة", text: $retryReason, axis: .vertical).fieldStyle()
                                PrimaryButton(title: "إرسال طلب الإعادة", icon: "arrow.clockwise", busy: resource.busy) {
                                    Task { if await resource.perform(session, body: ["action": .string("quiz_retry_request"), "quiz_id": .string(id), "reason": .string(retryReason)]) != nil { await load() } }
                                }.disabled(retryReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                        }
                    }
                } else {
                    Paper {
                        Label("المدة: \(quiz["duration_minutes"].int) دقيقة", systemImage: "timer")
                        Label("الأسئلة: \(resource.value["question_count"].int) سؤال", systemImage: "list.number")
                        Label("درجة الاجتياز: \(percent(quiz["pass_score"].int))", systemImage: "checkmark.seal")
                        if quiz["close_at"].double > 0 {
                            let left = quiz["close_at"].double - now.timeIntervalSince1970
                            Label(closeLine(quiz["close_at"].double, left: left), systemImage: "calendar.badge.clock").foregroundStyle(left > 0 && left < 86_400 ? Palette.danger : Palette.ink)
                        }
                        if quiz["attempts"].int > 0 || quiz["score"].exists {
                            Label("المحاولة \(quiz["attempts"].int + 1)\(quiz["score"].exists ? " · درجتك السابقة \(percent(quiz["score"].int))" : "")", systemImage: "arrow.counterclockwise")
                        }
                        Text("قبل أن تبدأ").font(Palette.font(15, bold: true)).foregroundStyle(Palette.greenDeep).padding(.top, 4)
                        Text("يبدأ الوقت عند الضغط على بدء الاختبار، ويستمر حتى لو أغلقت التطبيق. تُحفظ إجاباتك على الجهاز أولًا بأول، فاختر وقتًا هادئًا واتصالًا ثابتًا.").foregroundStyle(Palette.muted)
                        if resource.value["can_take"].flag {
                            PrimaryButton(title: "بدء الاختبار", icon: "play.fill", busy: resource.busy) {
                                Task {
                                    _ = await resource.perform(session, body: ["action": .string("quiz_start"), "quiz_id": .string(id), "question_set_id": resource.value["question_set_id"]], success: "بدأ الاختبار")
                                    // Reconcile even when the network response was lost after committing.
                                    await load()
                                }
                            }
                        } else { Text("الاختبار غير متاح للمحاولة الآن.").foregroundStyle(Palette.muted) }
                    }
                }
            }
        }.navigationTitle("الاختبار").navigationBarTitleDisplayMode(.inline)
            .task { await load() }
            .onChange(of: draft) { _, _ in if !draftKey.isEmpty { draft.save(draftKey) } }
            .onReceive(timer) { time in
                now = time
                if remaining == 0, !questions.isEmpty, !result.exists, !resource.busy, !attemptedExpirySubmit {
                    attemptedExpirySubmit = true; Task { await submit() }
                }
            }
            .confirmationDialog("تسليم الاختبار؟", isPresented: $confirm, titleVisibility: .visible) {
                Button("تسليم الآن") { Task { await submit() } }
                Button("مراجعة الإجابات", role: .cancel) {}
            } message: { Text("أجبت عن \(answered) من \(questions.count) سؤال. لا يمكن تعديل الإجابات بعد التسليم.") }
    }
    private func closeLine(_ close: Double, left: Double) -> String {
        guard left > 0 else { return "أُغلق موعد الاختبار" }
        let date = "يُغلق " + platformDate(close, "EEEE d MMMM · h:mm a")
        guard left < 86_400 else { return date }
        let hours = Int(left / 3600), minutes = Int(left.truncatingRemainder(dividingBy: 3600) / 60)
        return date + " · بعد \(hours) س \(minutes) د"
    }
    private func questionCard(_ q: JSON, index: Int) -> some View {
        Paper {
            HStack(alignment: .top) {
                Pill(text: "\(index + 1)", color: Palette.brand)
                Text(q["text"].text).font(Palette.font(18, bold: true))
                Spacer(minLength: 0)
                Button {
                    if draft.bookmarks.contains(q.id) { draft.bookmarks.remove(q.id) } else { draft.bookmarks.insert(q.id) }
                } label: { Image(systemName: draft.bookmarks.contains(q.id) ? "bookmark.fill" : "bookmark").foregroundStyle(Palette.brand).frame(width: 44, height: 44) }.accessibilityLabel("وضع علامة للمراجعة")
            }
            if q["type"].text == "SHORT" {
                TextField("اكتب إجابتك…", text: Binding(get: { draft.answers[q.id] ?? "" }, set: { draft.answers[q.id] = String($0.prefix(5000)) }), axis: .vertical).lineLimit(3...8).fieldStyle().disabled(resource.busy || remaining == 0)
            } else {
                let options = q["options"].rows.isEmpty ? [JSON.string("صحيح"), JSON.string("خطأ")] : q["options"].rows
                ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                    Button { draft.answers[q.id] = String(index) } label: {
                        HStack { Image(systemName: draft.answers[q.id] == String(index) ? "checkmark.circle.fill" : "circle"); Text(option.text).multilineTextAlignment(.leading); Spacer() }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(draft.answers[q.id] == String(index) ? Palette.indigoSoft : Palette.canvas, in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain).disabled(resource.busy || remaining == 0)
                }
            }
        }
    }
    private func resultCard(_ value: JSON) -> some View {
        Paper {
            Image(systemName: value["passed"].flag ? "checkmark.seal.fill" : "arrow.clockwise.circle.fill").font(.system(size: 48)).foregroundStyle(value["passed"].flag ? Palette.greenDeep : Palette.brand)
            Text(value["passed"].flag ? "أحسنت، اجتزت الاختبار" : "تحتاج إلى مراجعة").font(Palette.font(23, bold: true))
            Text("\(value["score"].text)%").font(Palette.font(48, bold: true))
            Text("تم حفظ النتيجة في المنصة").foregroundStyle(Palette.muted)
            if inline.exists && !value["passed"].flag {
                Button("مراجعة وإعادة المحاولة") { result = .null; draft.submissionID = "qa_" + UUID().uuidString; draft.save(draftKey) }.buttonStyle(.bordered)
            }
            if inline.exists && value["passed"].flag { PrimaryButton(title: "متابعة الدرس", icon: "checkmark") { dismiss() } }
        }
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
            result = response["attempt"]; QuizDraft.clear(draftKey)
            if response["lesson_progress"].exists { onLessonProgress?(response["lesson_progress"]) }
        }
    }
}
