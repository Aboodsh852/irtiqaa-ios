import SwiftUI

struct LessonScreen: View {
    let id: String
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var library: LessonLibrary
    @StateObject private var resource = Resource()
    @State private var replacementID: String?
    @State private var active: LessonStage?
    @State private var question = ""
    @State private var lecture: String?
    @State private var spot = ""
    @State private var feedback = ""
    @State private var composer = false
    @State private var rating = 0
    @State private var stepBusy = false
    @State private var stepError: String?
    @State private var queued = false
    @State private var ratingSaved = false
    @State private var pageTick = 0
    private var currentID: String { replacementID ?? id }
    private var lesson: JSON { resource.value["lesson"] }
    private var progress: JSON { resource.value["progress"] }
    private var steps: [LessonStep] { LessonLogic.steps(resource.value) }
    private var required: [LessonStep] { steps.filter(\.required) }
    private var completed: Bool { progress["completed_at"].exists }
    private var current: LessonStep? { steps.first { $0.id == (active ?? .finish) } }
    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ResourceStatus(resource: resource) { Task { await load() } }
                if lesson.exists {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(lesson["title"].text).font(Palette.font(23, bold: true)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                        if !lesson["description"].text.isEmpty {
                            Text(lesson["description"].text).font(Palette.font(14)).foregroundStyle(Palette.muted).lineLimit(3)
                        }
                    }
                    JourneyRail(steps: steps, progress: progress, active: active ?? .finish) { step in withAnimation(.snappy(duration: 0.3)) { active = step } }.id("rail")
                    if queued { Label("حُفظ إنجازك على الجهاز، ويُرسل فور عودة الاتصال.", systemImage: "wifi.slash").font(Palette.font(13)).foregroundStyle(Palette.muted) }
                    // One step gives way to the next with a soft fade.
                    VStack(alignment: .leading, spacing: 16) { stageContent }.id(active ?? .finish).transition(.opacity)
                }
            }.frame(maxWidth: 720).padding(.horizontal, 20).padding(.vertical, 12).frame(maxWidth: .infinity)
        }.onChange(of: active) { old, _ in if old != nil { withAnimation(.snappy(duration: 0.3)) { proxy.scrollTo("rail", anchor: .center) } } }
        }.background(Palette.canvas)
            .safeAreaInset(edge: .bottom) {
                if lesson.exists, let current, current.id != .finish {
                    StepFooter(step: current, done: current.required && progress[current.key].flag, next: nextStep(after: current)) { advance() }
                }
            }
            .navigationTitle(lesson["matn_name"].text.nonempty ?? lesson["program_name"].text.nonempty ?? "الدرس")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
            .task(id: currentID) { await load(); if library.lessons.isEmpty { await library.load(session) } }
            .refreshable { await load() }
            .onChange(of: library.celebration) { _, value in if value?.lessonID == currentID { withAnimation { active = .finish } } }
            .onDisappear { if library.celebration?.lessonID == currentID { library.celebration = nil } }
    }
    private func nextStep(after step: LessonStep) -> LessonStep? {
        guard let index = steps.firstIndex(where: { $0.id == step.id }), index + 1 < steps.count else { return nil }
        return steps[index + 1]
    }
    @ViewBuilder private var stageContent: some View {
        switch active ?? .finish {
        case .media: mediaStep
        case .reading: readingStep
        case .voice: voiceStep
        case .exercise: exerciseStep
        case .questions: comments
        case .finish: finish
        }
    }
    private func stageHeading(_ title: String, _ subtitle: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(Palette.font(19, bold: true)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            if let subtitle { Text(subtitle).font(Palette.font(14)).foregroundStyle(Palette.muted) }
        }
    }
    @ViewBuilder private var mediaStep: some View {
        stageHeading("ابدأ بالمحتوى")
        let video = lesson["video_src"].text.nonempty ?? lesson["video_url"].text
        let audio = lesson["audio_src"].text
        if let url = safeURL(video.nonempty ?? audio) {
            let source = url.absoluteString
            LessonMedia(url: url, title: lesson["title"].text, resumeKey: PlaybackBookmark.key(user: session.userID, lesson: currentID, url: source), audioOnly: video.isEmpty)
                .id(source)
        }
        if progress["video_done"].flag { StepDone(text: "اعتُمدت المشاهدة") }
        else { completeButton("أنهيت المشاهدة", field: "video_done") }
        stepErrorRow("video_done")
    }
    @ViewBuilder private var readingStep: some View {
        stageHeading("ملحق الدرس")
        let pdf = lesson["pdf_src"].text
        let done = progress["pdf_done"].flag
        if let url = safeURL(pdf) {
            let ledger = PageLedger(key: PlaybackBookmark.key(user: session.userID, lesson: currentID, url: pdf) + ".pages")
            let _ = pageTick
            let pages = ledger.pageCount
            let seen = ledger.seen.filter { $0 < max(1, pages) }.count
            NavigationLink { PDFScreen(url: url, ledger: ledger).onDisappear { pageTick += 1; approveIfRead(ledger) } } label: {
                HStack(spacing: 12) {
                    Image(systemName: done ? "checkmark.circle.fill" : "doc.richtext").font(.system(size: 26)).foregroundStyle(done ? Palette.greenDeep : Palette.brand)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ملف الدرس").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                        Text(done ? "اعتُمد الاطلاع · اضغط للرجوع إليه" : stepBusy ? "جارٍ اعتماد الاطلاع…" : pages > 0 ? "تصفحت \(seen) من \(pages) صفحات" : "اضغط لفتحه وتكبيره")
                            .font(Palette.font(13)).foregroundStyle(done ? Palette.greenDeep : Palette.muted)
                        if !done && pages > 0 { ProgressView(value: Double(min(seen, pages)), total: Double(pages)).tint(Palette.green) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.left").foregroundStyle(Palette.brand)
                }.padding(16).frame(minHeight: 64).background(done ? Palette.greenSoft : Palette.indigoSoft, in: RoundedRectangle(cornerRadius: 18))
            }.buttonStyle(PressStyle()).accessibilityIdentifier("lesson.pdf")
        }
        ForEach(Array(lesson["image_srcs"].rows.enumerated()), id: \.offset) { index, item in
            if let url = safeURL(item.text) {
                NavigationLink { NativeImageScreen(url: url) } label: {
                    ZStack(alignment: .bottom) {
                        AsyncImage(url: url) { image in image.resizable().scaledToFit() } placeholder: { ErteqaaLoader(size: 34).frame(maxWidth: .infinity, minHeight: 160) }
                        Label("اضغط للتكبير وملء الشاشة", systemImage: "photo").font(Palette.font(12, bold: true)).foregroundStyle(.white)
                            .frame(maxWidth: .infinity).padding(10).background(Palette.brand.opacity(0.72))
                    }.background(Palette.paper).clipShape(RoundedRectangle(cornerRadius: 20))
                }.buttonStyle(.plain).accessibilityLabel("صفحة \(index + 1)")
            }
        }
        if !done { completeButton("اطلعت على الملحق", field: "pdf_done") }
        stepErrorRow("pdf_done")
    }
    @ViewBuilder private var voiceStep: some View {
        stageHeading("التسميع", "سجّل إجابتك، استمع إليها، ثم أرسلها للمراجعة.")
        Paper {
            Text(lesson["audio_question"].text).font(Palette.font(17, bold: true)).foregroundStyle(Palette.ink)
            if progress["audio_done"].flag {
                if progress["audio_reviewed_at"].exists { StepDone(text: "راجع المشرف تسميعك") }
                else { Label("وصل تسميعك · بانتظار مراجعة المشرف", systemImage: "clock").font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(14).background(Palette.indigoSoft, in: RoundedRectangle(cornerRadius: 16)) }
            }
            AudioAnswer(lessonID: currentID) { updated in apply(updated); if active == .voice { advance() } }
        }
    }
    @ViewBuilder private var exerciseStep: some View {
        stageHeading("تمرين", "أجب عن تمرين الدرس لتثبيت ما تعلمته.")
        NavigationLink {
            QuizScreen(id: resource.value["inline_quiz"].id, inline: resource.value["inline_quiz"], lessonID: currentID, onLessonProgress: { apply($0) })
        } label: {
            HStack {
                Image(systemName: progress["quiz_done"].flag ? "checkmark.seal.fill" : "square.and.pencil").font(.system(size: 24))
                Text(progress["quiz_done"].flag ? "مراجعة إجابات التمرين" : "ابدأ التمرين").font(Palette.font(17, bold: true))
                Spacer(); Image(systemName: "chevron.left")
            }.foregroundStyle(progress["quiz_done"].flag ? Palette.greenDeep : .white).padding(18)
                .background(progress["quiz_done"].flag ? Palette.greenSoft : Palette.brand, in: RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(PressStyle()).accessibilityIdentifier("lesson.exercise")
    }
    private func completeButton(_ title: String, field: String) -> some View {
        PrimaryButton(title: stepBusy ? "جارٍ الحفظ…" : title, icon: "checkmark.circle", busy: stepBusy) { Task { await complete(field) } }
            .accessibilityIdentifier("lesson.complete.\(field)")
    }
    @ViewBuilder private func stepErrorRow(_ field: String) -> some View {
        if let stepError {
            HStack {
                Text(stepError).font(Palette.font(14)).foregroundStyle(Palette.danger)
                Spacer()
                Button("إعادة المحاولة") { Task { await complete(field) } }.font(Palette.font(14, bold: true))
            }
        }
    }
    private var askHasVideo: Bool { ["video_src", "video_url", "audio_src"].contains { !resource.value["lesson"][$0].text.isEmpty } }
    private var askHasPages: Bool { !resource.value["lesson"]["pdf_src"].text.isEmpty || !resource.value["lesson"]["image_srcs"].rows.isEmpty }
    private var spotLabel: String { askHasVideo && askHasPages ? "الدقيقة أو الصفحة" : askHasPages ? "رقم الصفحة" : "الدقيقة" }
    private var askHint: String {
        let place = askHasVideo && askHasPages ? "الدقيقة في المقطع أو رقم الصفحة" : askHasPages ? "رقم الصفحة" : "الدقيقة في المقطع"
        return "ليصلك الجواب أسرع: اذكر اسم المحاضرة، و" + place + "."
    }
    /// The lecture and the spot lead the question, so staff see them before reading.
    private var questionText: String {
        let name = (lecture ?? resource.value["lesson"]["title"].text).trimmingCharacters(in: .whitespacesAndNewlines)
        let place = spot.trimmingCharacters(in: .whitespacesAndNewlines)
        var lead: [String] = []
        if !name.isEmpty { lead.append("المحاضرة: " + name) }
        if !place.isEmpty {
            let kind = place.contains(":") || (askHasVideo && !askHasPages) ? "الدقيقة: " : askHasPages && !askHasVideo ? "الصفحة: " : "الموضع: "
            lead.append(kind + place)
        }
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        return lead.isEmpty ? text : "[" + lead.joined(separator: " · ") + "]\n" + text
    }
    private var comments: some View {
        VStack(alignment: .leading, spacing: 16) {
            stageHeading("هل بقي لديك استفسار؟", "هذه الخطوة اختيارية ولا تدخل في إتمام الدرس.")
            Paper {
                Label("لا يلزمك كتابة سؤال", systemImage: "checkmark.circle").font(Palette.font(15)).foregroundStyle(Palette.greenDeep)
                Button(composer ? "إخفاء خانة السؤال" : "لدي سؤال للمشرف") { withAnimation { composer.toggle() } }.font(Palette.font(15, bold: true)).foregroundStyle(Palette.brand)
                if composer {
                    // So the supervisor finds the spot at once: which lecture, and which page or minute.
                    Label(askHint, systemImage: "lightbulb").font(Palette.font(13)).foregroundStyle(Palette.brand)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12).background(Palette.indigoSoft, in: RoundedRectangle(cornerRadius: 16))
                    HStack(spacing: 8) {
                        TextField("اسم المحاضرة", text: Binding(get: { lecture ?? resource.value["lesson"]["title"].text }, set: { lecture = String($0.prefix(120)) })).fieldStyle()
                            .accessibilityIdentifier("question.lecture")
                        TextField(spotLabel, text: Binding(get: { spot }, set: { spot = String($0.prefix(20)) })).fieldStyle().frame(maxWidth: 150)
                            .accessibilityIdentifier("question.spot")
                    }
                    TextField("اكتب سؤالك بوضوح", text: $question, axis: .vertical).lineLimit(3...6).fieldStyle().onChange(of: question) { _, value in question = String(value.prefix(2000)) }
                    PrimaryButton(title: "إرسال السؤال", icon: "paperplane", busy: resource.busy) {
                        Task { if await resource.perform(session, body: ["action": .string("lesson_question"), "lesson_id": .string(currentID), "content": .string(questionText)], success: "وصل سؤالك") != nil { question = ""; spot = ""; composer = false; await load() } }
                    }.disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            if !resource.value["comments"].rows.isEmpty {
                Text("الأسئلة والإجابات السابقة").font(Palette.font(15, bold: true)).foregroundStyle(Palette.muted)
                ForEach(resource.value["comments"].rows) { comment in
                    Paper {
                        HStack { Text(comment["author_name"].text.nonempty ?? "طالب").font(Palette.font(14, bold: true)); Spacer(); if comment["is_answered"].flag { Pill(text: "تمت الإجابة") } }
                        Text(comment["content"].text).font(Palette.font(15))
                        ForEach(comment["replies"].rows) { reply in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(reply["author_name"].text.nonempty ?? "الإدارة").font(Palette.font(13, bold: true)).foregroundStyle(Palette.greenDeep)
                                Text(reply["content"].text).font(Palette.font(14))
                            }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Palette.greenSoft, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
            }
        }
    }
    private var finish: some View {
        let celebrating = library.celebration?.lessonID == currentID
        return VStack(alignment: .leading, spacing: 18) {
            VStack(spacing: 10) {
                CelebrationBadge(done: completed, celebrating: celebrating)
                Text(completed ? "أحسنت، اكتمل الدرس" : "بقيت خطوات قليلة").font(Palette.font(24, bold: true)).foregroundStyle(Palette.ink)
                Text(completed ? "تمت مزامنة تقدمك مع المنصة، ويمكنك العودة إليه متى شئت." : "أكمل الأجزاء غير المنجزة من الشريط العلوي.")
                    .font(Palette.font(15)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity)
            Paper {
                Text("ملخص الدرس").font(Palette.font(14, bold: true)).foregroundStyle(Palette.greenDeep)
                Text(lesson["title"].text).font(Palette.font(19, bold: true))
                ForEach(required) { step in
                    HStack {
                        Image(systemName: progress[step.key].flag ? "checkmark.circle.fill" : step.icon)
                        Text(step.title).foregroundStyle(progress[step.key].flag ? Palette.ink : Palette.muted)
                        Spacer()
                        Text(progress[step.key].flag ? "تم" : "متبقٍ").font(Palette.font(13, bold: true))
                    }.font(Palette.font(15)).foregroundStyle(progress[step.key].flag ? Palette.greenDeep : Palette.muted)
                }
            }
            if !completed {
                Button { withAnimation(.snappy(duration: 0.3)) { active = LessonLogic.firstRemaining(resource.value) } } label: {
                    Label("العودة إلى أول خطوة متبقية", systemImage: "arrow.left").font(Palette.font(16, bold: true)).frame(maxWidth: .infinity, minHeight: 54)
                        .foregroundStyle(Palette.brand).overlay(RoundedRectangle(cornerRadius: 18).stroke(Palette.brand, lineWidth: 1.2))
                }.buttonStyle(PressStyle()).accessibilityIdentifier("lesson.reviewRemaining")
            } else {
                if let next = LessonLogic.next(library.lessons, after: currentID) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("التالي في مسارك").font(Palette.font(14, bold: true)).foregroundStyle(Palette.onPurple)
                        Text(next["title"].text).font(Palette.font(19, bold: true)).foregroundStyle(.white)
                        Text(next["matn_name"].text.nonempty ?? next["program_name"].text).font(Palette.font(12)).foregroundStyle(.white.opacity(0.67))
                        Button { resource.value = .null; active = nil; replacementID = next.id } label: {
                            Label("ابدأ الدرس التالي", systemImage: "arrow.left").font(Palette.font(16, bold: true)).frame(maxWidth: .infinity, minHeight: 50)
                                .foregroundStyle(Palette.night).background(Palette.green, in: RoundedRectangle(cornerRadius: 16))
                        }.buttonStyle(PressStyle()).padding(.top, 6).accessibilityIdentifier("lesson.next")
                    }.padding(18).background(Palette.hero, in: RoundedRectangle(cornerRadius: 26))
                } else {
                    HStack(spacing: 11) {
                        Image(systemName: "checkmark.circle").foregroundStyle(Palette.greenDeep)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(library.loading ? "جارٍ تحديث قائمة الدروس…" : "لا يوجد درس لاحق متاح الآن").font(Palette.font(15, bold: true)).foregroundStyle(Palette.greenDeep)
                            Text("يمكنك الرجوع لقائمة الدروس لمراجعة ما سبق.").font(Palette.font(12)).foregroundStyle(Palette.muted)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(17).background(Palette.greenSoft, in: RoundedRectangle(cornerRadius: 22))
                }
                Paper {
                    Text("كيف كانت تجربة الدرس؟").font(Palette.font(18, bold: true))
                    Text("تقييمك يساعد الإدارة على تحسين المادة وطريقة عرضها.").font(Palette.font(13)).foregroundStyle(Palette.muted)
                    HStack(spacing: 4) {
                        ForEach(1...5, id: \.self) { value in
                            Button { Feel.select(); withAnimation(.snappy(duration: 0.2)) { rating = value }; ratingSaved = false } label: {
                                Image(systemName: value <= rating ? "star.fill" : "star").font(.system(size: 24)).foregroundStyle(value <= rating ? Palette.green : Palette.sand).frame(minWidth: 44, minHeight: 44)
                            }.accessibilityLabel(arabicCount(value, one: "نجمة واحدة", two: "نجمتان", few: "نجوم", many: "نجمة")).accessibilityAddTraits(value == rating ? .isSelected : [])
                        }
                    }
                    TextField("ملاحظة اختيارية عن الدرس", text: $feedback, axis: .vertical).lineLimit(2...5).fieldStyle().onChange(of: feedback) { _, value in feedback = String(value.prefix(2000)); ratingSaved = false }
                    if ratingSaved { StepDone(text: "تم حفظ تقييمك") }
                    else {
                        PrimaryButton(title: "حفظ التقييم", icon: "star", busy: resource.busy) {
                            Task { if await saveProgress(["rating": .number(Double(rating)), "feedback": .string(feedback)]) { ratingSaved = true; Feel.success() } }
                        }.disabled(rating == 0)
                    }
                }
            }
        }
    }
    private func advance() {
        guard let active, let index = steps.firstIndex(where: { $0.id == active }), index + 1 < steps.count else { return }
        Feel.tap()
        withAnimation(.snappy(duration: 0.3)) { self.active = steps[index + 1].id }
    }
    private func apply(_ updated: JSON) {
        guard updated.exists else { return }
        resource.value = resource.value.setting("progress", updated); library.apply(updated, to: currentID)
    }
    private func load() async {
        await resource.load(session, path: apiQuery("/api/mobile/student", ["view": "lesson", "id": currentID]))
        guard lesson.exists else { return }
        // Preview data must not change what a later test run resumes.
        if !session.demo { ResumeStore.opened(currentID, by: session.userID) }
        // Steps kept on the phone while offline still count until the server confirms them.
        var merged = progress
        for item in PendingSteps.all(session.userID) where item.lesson == currentID { merged = merged.setting(item.field, .bool(true)) }
        queued = merged != progress
        if queued { resource.value = resource.value.setting("progress", merged) }
        library.apply(progress, to: currentID)
        if active == nil { active = LessonLogic.firstRemaining(resource.value) }
        rating = progress["rating"].int; feedback = progress["feedback"].text; ratingSaved = rating > 0
    }
    private func complete(_ field: String) async {
        guard !stepBusy, !progress[field].flag else { return }
        stepBusy = true; stepError = nil
        defer { stepBusy = false }
        guard let result = await library.complete(session, lesson: currentID, field: field) else {
            Feel.warn()
            stepError = field == "pdf_done" ? "تعذر حفظ الاطلاع على الملحق؛ تحقق من الاتصال." : "تعذر حفظ الإنجاز؛ تحقق من الاتصال."
            return
        }
        Feel.success()
        if result.queued {
            queued = true
            resource.value = resource.value.setting("progress", progress.setting(field, .bool(true)))
        } else { resource.value = resource.value.setting("progress", result.progress) }
    }
    /// A lesson file is approved by opening its pages, as a recording is by playing it.
    private func approveIfRead(_ ledger: PageLedger) {
        let pages = ledger.pageCount
        guard !progress["pdf_done"].flag, readEnough(seen: ledger.seen.filter { $0 < pages }.count, pages: pages) else { return }
        Task { await complete("pdf_done") }
    }
    private func saveProgress(_ fields: [String: JSON]) async -> Bool {
        let body = fields.merging(["action": .string("lesson_progress"), "lesson_id": .string(currentID)]) { _, new in new }
        if let result = await resource.perform(session, body: body, success: "") { apply(result["progress"]); return true }
        return false
    }
}

/// The finished-lesson badge; it grows in once when the lesson was completed just now.
struct CelebrationBadge: View {
    let done: Bool, celebrating: Bool
    @State private var scale: CGFloat = 1
    var body: some View {
        Image(systemName: done ? "checkmark.circle" : "clock").font(.system(size: 43)).foregroundStyle(done ? Palette.greenDeep : Palette.brand)
            .frame(width: 92, height: 92).background(done ? Palette.greenSoft : Palette.indigoSoft, in: Circle())
            .scaleEffect(scale)
            .onAppear {
                guard celebrating else { return }
                scale = 0.4
                withAnimation(.spring(response: 0.5, dampingFraction: 0.45)) { scale = 1 }
            }
            .accessibilityHidden(true)
    }
}

/// The lesson's steps as one bar that always fits the screen: no sideways
/// scrolling, a check on finished steps, and the current step named.
struct JourneyRail: View {
    let steps: [LessonStep]
    let progress: JSON
    let active: LessonStage
    var select: (LessonStage) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Namespace private var space
    var body: some View {
        GeometryReader { proxy in
            let roomy = proxy.size.width / CGFloat(max(1, steps.count)) >= (typeSize.isAccessibilitySize ? 110 : 74)
            // On a narrow screen the current step is a little over twice as wide as the rest.
            let count = CGFloat(max(1, steps.count))
            let unit = max(30, (proxy.size.width - 8 - 2 * (count - 1)) / (roomy ? count : count + 1.2))
            HStack(spacing: 2) {
                ForEach(steps) { step in
                    let selected = step.id == active
                    let done = step.required ? progress[step.key].flag : (step.id == .finish && progress["completed_at"].exists)
                    Button { if !selected { Feel.select() }; select(step.id) } label: {
                        VStack(spacing: 3) {
                            Image(systemName: done ? "checkmark.circle.fill" : step.icon).font(.system(size: 17, weight: .medium))
                                .foregroundStyle(selected ? (done ? Palette.green : .white) : done ? Palette.greenDeep : Palette.muted)
                            if selected || roomy {
                                Text(step.title).font(Palette.font(11, bold: true)).foregroundStyle(selected ? .white : Palette.muted).lineLimit(1).fixedSize()
                            }
                        }.frame(width: selected && !roomy ? unit * 2.2 : unit).frame(minHeight: 52)
                            .background { if selected { RoundedRectangle(cornerRadius: 16).fill(Palette.brand).matchedGeometryEffect(id: "step", in: space) } }
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityLabel("\(step.title) · \(done ? "منجزة" : step.required ? "متبقية" : "اختيارية")")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("stage.\(step.id.rawValue)")
                }
            }.padding(4).background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
        }.frame(height: 60).dynamicTypeSize(...DynamicTypeSize.xLarge).accessibilityElement(children: .contain).accessibilityIdentifier("lesson.stages")
    }
}

/// Always on screen below a step: where the student stands in it, and the way on.
/// The way on is the strong button once the step is done; before that it is a
/// quiet one, since moving around the lesson freely is allowed.
struct StepFooter: View {
    let step: LessonStep
    let done: Bool
    let next: LessonStep?
    var onNext: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(step.title).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).lineLimit(1)
                Text(done ? "منجزة" : step.required ? "لم تُعتمد بعد" : "اختيارية").font(Palette.font(12)).foregroundStyle(done ? Palette.greenDeep : Palette.muted)
            }
            Spacer(minLength: 8)
            if let next {
                let ready = done || !step.required
                Button(action: onNext) {
                    HStack(spacing: 4) {
                        Text("التالي: \(next.title)").font(Palette.font(15, bold: true)).lineLimit(1)
                        Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold))
                    }.padding(.horizontal, 16).frame(minHeight: 48)
                        .foregroundStyle(ready ? .white : Palette.brand)
                        .background(ready ? Palette.brand : Palette.indigoSoft, in: RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(PressStyle()).accessibilityIdentifier("lesson.footer.next")
            }
        }.dynamicTypeSize(...DynamicTypeSize.xxxLarge).padding(.horizontal, 18).padding(.vertical, 10).background(Palette.paper.shadow(.drop(color: .black.opacity(0.06), radius: 8, y: -3)))
    }
}
