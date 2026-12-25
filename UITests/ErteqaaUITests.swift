import XCTest

final class ErteqaaUITests: XCTestCase {
    @MainActor func testIntroductionPages() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-intro"]
        app.launch()
        let next = app.buttons["intro.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 15), "next.waitForExistence(timeout: 15)")
        XCTAssertTrue(app.staticTexts["أهلًا بك في الارتقاء"].exists, "app.staticTexts['أهلًا بك في الارتقاء'].exists")
        capture("00-intro-1")
        next.tap()
        XCTAssertTrue(app.staticTexts["دروسك خطوة بخطوة"].waitForExistence(timeout: 5), "app.staticTexts['دروسك خطوة بخطوة'].waitForExistence(timeout: 5)")
        capture("00-intro-2")
        next.tap()
        XCTAssertTrue(app.staticTexts["لا يفوتك شيء"].waitForExistence(timeout: 5), "app.staticTexts['لا يفوتك شيء'].waitForExistence(timeout: 5)")
        capture("00-intro-3")
    }
    @MainActor func testNativeLogin() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-login"]
        app.launch()
        XCTAssertTrue(app.textFields["login.email"].waitForExistence(timeout: 15), "app.textFields['login.email'].waitForExistence(timeout: 15)")
        XCTAssertTrue(app.secureTextFields["login.password"].exists, "app.secureTextFields['login.password'].exists")
        XCTAssertFalse(app.buttons["login.submit"].isEnabled)
        XCTAssertEqual(app.webViews.count, 0)
        capture("01-login")
        app.buttons["login.forgot"].tap()
        XCTAssertTrue(app.staticTexts["استعادة كلمة المرور"].waitForExistence(timeout: 5), "app.staticTexts['استعادة كلمة المرور'].waitForExistence(timeout: 5)")
        capture("02-forgot-password")
    }
    @MainActor func testNativeStudentJourney() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-fixtures"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["الدروس"].waitForExistence(timeout: 15), "app.tabBars.buttons['الدروس'].waitForExistence(timeout: 15)")
        XCTAssertEqual(app.tabBars.buttons.count, 5)
        XCTAssertTrue(app.buttons["lessons.continue"].waitForExistence(timeout: 5), "app.buttons['lessons.continue'].waitForExistence(timeout: 5)")
        capture("10-lessons")
        let order = app.buttons["lessons.order"]
        for _ in 0..<4 { if order.isHittable { break }; app.swipeUp() }
        order.tap()
        XCTAssertTrue(app.buttons["حسب المتن"].waitForExistence(timeout: 5), "app.buttons['حسب المتن'].waitForExistence(timeout: 5)")
        capture("11-lessons-order-menu")
        app.buttons["حسب المتن"].tap()
        capture("12-lessons-by-matn")
        app.tabBars.buttons["الاختبارات"].tap()
        XCTAssertTrue(app.staticTexts["اختبار آداب طلب العلم"].waitForExistence(timeout: 5), "app.staticTexts['اختبار آداب طلب العلم'].waitForExistence(timeout: 5)")
        capture("20-quizzes")
        app.tabBars.buttons["الإشعارات"].tap()
        XCTAssertTrue(app.staticTexts["أهلًا بك في رحلة الارتقاء"].waitForExistence(timeout: 5), "app.staticTexts['أهلًا بك في رحلة الارتقاء'].waitForExistence(timeout: 5)")
        capture("30-notifications")
        app.tabBars.buttons["المزيد"].tap()
        XCTAssertTrue(app.buttons["more.profile"].waitForExistence(timeout: 5), "the more hub is shown")
        capture("40-more")
        let profile = app.buttons["more.profile"]
        for _ in 0..<4 { if profile.isHittable { break }; app.swipeUp() }
        profile.tap()
        XCTAssertTrue(app.staticTexts["بياناتي"].waitForExistence(timeout: 5), "app.staticTexts['بياناتي'].waitForExistence(timeout: 5)")
        capture("40-account")
    }
    @MainActor func testScreenshotsOfDetails() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-fixtures"]
        app.launch()
        XCTAssertTrue(app.buttons["lessons.continue"].waitForExistence(timeout: 15), "app.buttons['lessons.continue'].waitForExistence(timeout: 15)")
        app.buttons["lessons.continue"].tap()
        // The lesson opens on its first unfinished step: the file, since watching is done.
        XCTAssertTrue(app.staticTexts["ملحق الدرس"].waitForExistence(timeout: 5), "app.staticTexts['ملحق الدرس'].waitForExistence(timeout: 5)")
        XCTAssertTrue(app.buttons["lesson.complete.pdf_done"].exists, "app.buttons['lesson.complete.pdf_done'].exists")
        XCTAssertTrue(app.buttons["lesson.footer.next"].exists, "app.buttons['lesson.footer.next'].exists")
        capture("50-lesson-reading")
        app.buttons["stage.media"].tap()
        XCTAssertTrue(app.staticTexts["ابدأ بالمحتوى"].waitForExistence(timeout: 5), "app.staticTexts['ابدأ بالمحتوى'].waitForExistence(timeout: 5)")
        XCTAssertTrue(app.staticTexts["اعتُمدت المشاهدة"].exists, "app.staticTexts['اعتُمدت المشاهدة'].exists")
        sleep(3)
        capture("51-lesson-youtube")
        app.buttons["stage.questions"].tap()
        XCTAssertTrue(app.staticTexts["لا يلزمك كتابة سؤال"].waitForExistence(timeout: 5), "app.staticTexts['لا يلزمك كتابة سؤال'].waitForExistence(timeout: 5)")
        capture("52-lesson-question")
        app.buttons["stage.finish"].tap()
        XCTAssertTrue(app.staticTexts["بقيت خطوات قليلة"].waitForExistence(timeout: 5), "app.staticTexts['بقيت خطوات قليلة'].waitForExistence(timeout: 5)")
        capture("53-lesson-summary")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.tabBars.buttons["الاختبارات"].tap()
        app.staticTexts["اختبار آداب طلب العلم"].tap()
        XCTAssertTrue(app.staticTexts["الاختبار غير متاح للمحاولة الآن."].waitForExistence(timeout: 5), "app.staticTexts['الاختبار غير متاح للمحاولة الآن.'].waitForExistence(timeout: 5)")
        capture("54-quiz-detail")
        app.tabBars.buttons["الإشعارات"].tap()
        app.staticTexts["أهلًا بك في رحلة الارتقاء"].tap()
        XCTAssertTrue(app.buttons["إغلاق"].waitForExistence(timeout: 5), "app.buttons['إغلاق'].waitForExistence(timeout: 5)")
        capture("55-notification-detail")
    }
    @MainActor func testCompletedLessonContinuesForwardAndFiltersWork() throws {
        let app = XCUIApplication(); app.launchArguments = ["--ui-fixtures"]; app.launch()
        XCTAssertTrue(app.buttons["lessons.continue"].waitForExistence(timeout: 15), "app.buttons['lessons.continue'].waitForExistence(timeout: 15)")
        let complete = app.buttons["lessons.filter.complete"]
        for _ in 0..<4 { if complete.isHittable { break }; app.swipeUp() }
        complete.tap()
        XCTAssertTrue(app.buttons["lesson.ui-lesson-2"].waitForExistence(timeout: 5), "app.buttons['lesson.ui-lesson-2'].waitForExistence(timeout: 5)")
        capture("60-lesson-filters")
        app.buttons["lesson.ui-lesson-2"].tap()
        XCTAssertTrue(app.staticTexts["أحسنت، اكتمل الدرس"].waitForExistence(timeout: 5), "app.staticTexts['أحسنت، اكتمل الدرس'].waitForExistence(timeout: 5)")
        for _ in 0..<3 { if app.buttons["lesson.next"].isHittable { break }; app.swipeUp() }
        capture("61-next-lesson")
        app.buttons["lesson.next"].tap()
        XCTAssertTrue(app.staticTexts["التسميع"].waitForExistence(timeout: 5), "app.staticTexts['التسميع'].waitForExistence(timeout: 5)")
        XCTAssertTrue(app.staticTexts["ثمرة العلم والعمل"].exists, "app.staticTexts['ثمرة العلم والعمل'].exists")
        capture("62-lesson-voice")
    }
    @MainActor func testBatchChannels() throws {
        let app = XCUIApplication(); app.launchArguments = ["--ui-fixtures"]; app.launch()
        XCTAssertTrue(app.tabBars.buttons["قناتي"].waitForExistence(timeout: 15), "app.tabBars.buttons['قناتي'].waitForExistence(timeout: 15)")
        app.tabBars.buttons["قناتي"].tap()
        let channel = app.buttons["channel.c1"]
        XCTAssertTrue(channel.waitForExistence(timeout: 10), "app.buttons['channel.c1'].waitForExistence(timeout: 10)")
        capture("70-channels")
        channel.tap()
        // The channel rules are accepted once per account (App Store 1.2).
        let agree = app.buttons["channel.terms.agree"]
        if agree.waitForExistence(timeout: 5) { capture("69-channel-terms"); agree.tap() }
        // A bubble reads as one element (sender, text, time), so match on part of its label.
        func containing(_ text: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        }
        let input = app.descendants(matching: .any)["chat.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 10), "the composer is shown")
        XCTAssertTrue(containing("اللقاء المباشر").waitForExistence(timeout: 5), "the poll is shown")
        capture("71-chat")
        input.tap()
        input.typeText("جزاكم الله خيرًا")
        app.buttons["chat.send"].tap()
        XCTAssertTrue(containing("جزاكم الله خيرًا").waitForExistence(timeout: 5), "the sent message appears")
        capture("72-chat-sent")
        // Any member can report someone else's message and block its sender.
        containing("هل يلزم حفظ المتن").press(forDuration: 0.8)
        let report = app.buttons["إبلاغ عن الرسالة"]
        XCTAssertTrue(report.waitForExistence(timeout: 5), "the report action is offered")
        XCTAssertTrue(containing("عندي").exists, "the block action is offered")
        capture("74-message-actions")
        report.tap()
        XCTAssertTrue(app.buttons["channel.report.send"].waitForExistence(timeout: 5), "the report sheet opens")
        capture("75-report")
        app.buttons["إلغاء"].firstMatch.tap()
        app.buttons["chat.header"].tap()
        XCTAssertTrue(app.staticTexts["فريق القناة"].waitForExistence(timeout: 5), "app.staticTexts['فريق القناة'].waitForExistence(timeout: 5)")
        capture("73-channel-info")
    }
    @MainActor func testStaffWorkspace() throws {
        let app = XCUIApplication(); app.launchArguments = ["--ui-fixtures", "--ui-staff"]; app.launch()
        func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }
        func containing(_ text: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        }
        XCTAssertTrue(element("staff.tab.0").waitForExistence(timeout: 15), "the staff dock is shown")
        XCTAssertTrue(element("staff.waiting").waitForExistence(timeout: 5), "the waiting board is shown")
        XCTAssertTrue(containing("برامجك بالأرقام").waitForExistence(timeout: 8), "the numbers card loads")
        capture("80-staff-home")
        element("staff.tab.1").tap()
        XCTAssertTrue(containing("أحمد سالم").waitForExistence(timeout: 5), "a recording is listed")
        capture("81-staff-review")
        element("staff.tab.2").tap()
        XCTAssertTrue(element("student.u1").waitForExistence(timeout: 5), "a student is listed")
        capture("82-staff-students")
        element("student.u1").tap()
        XCTAssertTrue(containing("رحلة العلم").waitForExistence(timeout: 5), "the student profile is shown")
        capture("83-staff-student")
        element("staff.back").tap()
        element("staff.tab.3").tap()
        XCTAssertTrue(containing("العلم والعمل").waitForExistence(timeout: 5), "a lesson is listed")
        capture("84-staff-content")
        element("staff.tab.4").tap()
        XCTAssertTrue(containing("أداة في مكان واحد").waitForExistence(timeout: 5), "the tools hub is shown")
        capture("85-staff-tools")
        let programs = element("tool.programs")
        for _ in 0..<18 { if programs.exists && programs.isHittable && programs.frame.maxY < app.frame.maxY - 140 { break }; nudge(app) }
        programs.tap()
        XCTAssertTrue(element("programs.team").waitForExistence(timeout: 5), "the team card is shown")
        capture("85-staff-programs")
        element("programs.team").tap()
        XCTAssertTrue(containing("سعيد المشرف").waitForExistence(timeout: 5), "a supervisor is listed")
        capture("86-staff-team")
    }
    @MainActor func testStudentMoreAndMotivation() throws {
        let app = XCUIApplication(); app.launchArguments = ["--ui-fixtures"]; app.launch()
        func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }
        func open(_ id: String) {
            let target = element(id)
            bring(app, target)
            target.tap()
        }
        func back() { app.navigationBars.buttons.element(boundBy: 0).tap() }
        XCTAssertTrue(app.tabBars.buttons["المزيد"].waitForExistence(timeout: 15))
        XCTAssertTrue(element("lessons.pulse").waitForExistence(timeout: 8), "the day card is on the lessons home")
        capture("13-lessons-home-motivation")
        app.tabBars.buttons["المزيد"].tap()
        XCTAssertTrue(element("more.motivation").waitForExistence(timeout: 8))
        capture("41-more")
        element("more.motivation").tap()
        XCTAssertTrue(app.staticTexts["مهام اليوم"].waitForExistence(timeout: 8), "today's quests are shown")
        capture("42-motivation")
        app.swipeUp(); capture("43-motivation-today")
        element("motivation.page.1").tap(); capture("44-motivation-challenges")
        element("motivation.page.2").tap(); capture("43b-motivation-badges-page")
        element("motivation.page.3").tap(); capture("43c-motivation-board-page")
        back()
        for (id, text, name) in [("more.certificates", "تحميل الشهادة", "4B-certificates"), ("more.mistakes", "فكّر في الإجابة", "4C-mistakes"),
                                 ("more.intention", "اكتب نيّتك", "4D-intention"), ("more.tasbih", "سبحان الله", "4E-tasbih")] {
            open(id)
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.waitForExistence(timeout: 8), "\(id) shows its content")
            if id == "more.tasbih" { for _ in 0..<5 { element("tasbih.tap").tap() } }
            capture(name)
            back()
        }
        open("more.store")
        XCTAssertTrue(app.staticTexts["رصيدك"].waitForExistence(timeout: 8), "the store shows the balance")
        capture("45-reward-store")
        back()
        open("more.weekly")
        XCTAssertTrue(app.staticTexts["هذا الأسبوع"].waitForExistence(timeout: 8), "the weekly plan is shown")
        capture("46-weekly-plan")
        back()
        open("more.downloads")
        XCTAssertTrue(app.staticTexts["لا تنزيلات بعد"].waitForExistence(timeout: 5))
        capture("47-downloads")
        back()
        open("more.accounts")
        XCTAssertTrue(element("accounts.add").waitForExistence(timeout: 5), "the account switcher opens")
        capture("48-accounts")
        app.buttons["تم"].tap()
        open("theme.dark")
        sleep(2)
        capture("49-theme-dark-chosen")
        open("theme.system")
        sleep(2)
        app.swipeDown(); app.swipeDown()
        open("more.garden")
        XCTAssertTrue(element("garden.screen").waitForExistence(timeout: 8))
        sleep(25)   // the simulator draws the 3D scene slowly
        capture("4A-garden")
    }
    /// Joining, own data, messages and the study room.
    @MainActor func testStudentPeopleAndPrograms() throws {
        let app = XCUIApplication(); app.launchArguments = ["--ui-fixtures"]; app.launch()
        func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }
        func open(_ id: String) { bring(app, element(id)); element(id).tap() }
        func shows(_ text: String) -> Bool {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR placeholderValue CONTAINS %@", text, text)).firstMatch.waitForExistence(timeout: 10)
        }
        func back() { app.navigationBars.buttons.element(boundBy: 0).tap() }
        XCTAssertTrue(app.tabBars.buttons["المزيد"].waitForExistence(timeout: 15))
        app.tabBars.buttons["المزيد"].tap()
        XCTAssertTrue(element("more.motivation").waitForExistence(timeout: 8))
        open("more.messages")
        XCTAssertTrue(shows("سعيد المشرف")); capture("51-messages")
        element("messages.sc1").tap()
        // The rules come before the first message (App Store 1.2).
        if element("channel.terms.agree").waitForExistence(timeout: 4) { element("channel.terms.agree").tap() }
        XCTAssertTrue(shows("تسجيلك واضح"))
        element("chat.input").tap(); element("chat.input").typeText("جزاك الله خيرا")
        element("chat.send").tap()
        XCTAssertTrue(shows("جزاك الله خيرا")); capture("52-chat")
        back()
        element("messages.sc2").tap()
        XCTAssertTrue(shows("هل نذاكر")); app.buttons["chat.options"].firstMatch.tap()
        let blocked = app.buttons["حظر أحمد سالم"].firstMatch.waitForExistence(timeout: 5); capture("52b-chat-options")
        XCTAssertTrue(blocked, "a fellow student can be blocked; shown: " + app.buttons.allElementsBoundByIndex.map(\.label).joined(separator: " | "))
        app.buttons["الإبلاغ عن آخر رسالة"].tap()
        XCTAssertTrue(app.buttons["محتوى مسيء"].waitForExistence(timeout: 5)); app.buttons["محتوى مسيء"].tap()
        app.buttons["channel.report.send"].firstMatch.tap()
        XCTAssertTrue(shows("وصل بلاغك")); capture("52c-chat-reported")
        app.buttons["chat.options"].firstMatch.tap(); app.buttons["حظر أحمد سالم"].firstMatch.tap()
        XCTAssertTrue(app.buttons["حظر"].firstMatch.waitForExistence(timeout: 5)); app.buttons["حظر"].firstMatch.tap()
        XCTAssertTrue(element("messages.new").waitForExistence(timeout: 6), "blocking closes the conversation")
        back()
        open("more.study")
        XCTAssertTrue(shows("خالد يوسف"), "an invitation is waiting"); capture("53-study-room")
        open("study.peer.u1"); bring(app, element("study.send")); XCTAssertTrue(element("study.send").isEnabled, "a chosen friend can be invited")
        capture("53b-study-room-chosen")
        back()
        open("more.join")
        XCTAssertTrue(shows("اختر مسارك")); capture("54-join")
        XCTAssertFalse(app.staticTexts["برنامج برسوم"].exists, "programs with a fee stay on the website")
        open("join.p7")
        XCTAssertTrue(shows("مكانك في البرنامج")); capture("55-join-form")
        app.swipeDown(velocity: .fast)
        if element("join.send").waitForExistence(timeout: 2) { app.swipeDown(velocity: .fast) }
        back()
        open("more.profile"); open("account.edit")
        XCTAssertTrue(shows("تاريخ الميلاد")); capture("56-my-data")
        back()
        bring(app, element("program.leave")); capture("57-my-program")
        element("program.leave").tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5), "leaving a track asks first")
        app.alerts.buttons["إلغاء"].tap()
    }
    /// A quiz from the first tap to the mark: the clock and the question map stay in view.
    @MainActor func testTakingAQuiz() throws {
        let app = XCUIApplication(); app.launchArguments = ["--ui-fixtures"]; app.launch()
        func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }
        XCTAssertTrue(app.tabBars.buttons["الاختبارات"].waitForExistence(timeout: 15))
        app.tabBars.buttons["الاختبارات"].tap()
        let row = app.staticTexts["اختبار باب النية"]
        XCTAssertTrue(row.waitForExistence(timeout: 6)); row.tap()
        XCTAssertTrue(element("quiz.start").waitForExistence(timeout: 6)); capture("56-quiz-intro")
        element("quiz.start").tap()
        XCTAssertTrue(element("quiz.option.0.0").waitForExistence(timeout: 6), "the questions open")
        element("quiz.option.0.0").tap()
        XCTAssertTrue(element("quiz.option.0.0").isSelected, "the choice is marked")
        capture("56b-quiz-answering")
        app.swipeUp()
        XCTAssertTrue(element("quiz.clock").isHittable, "the clock stays in view while scrolling")
        capture("56c-quiz-scrolled")
        for _ in 0..<5 { if element("quiz.submit").isHittable { break }; app.swipeUp() }
        element("quiz.submit").tap()
        XCTAssertTrue(app.buttons["إلى أول سؤال بلا إجابة"].firstMatch.waitForExistence(timeout: 5)); capture("56d-quiz-confirm")
        app.buttons["تسليم الآن"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["أحسنت، اجتزت الاختبار"].waitForExistence(timeout: 6)); sleep(1)
        capture("56e-quiz-result")
    }
    /// The main pages with the text enlarged as far as people with weak sight set it.
    @MainActor func testLargeText() throws {
        for (arguments, wait, name) in Self.pages {
            let app = XCUIApplication()
            app.launchArguments = ["--ui-fixtures", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] + arguments.dropFirst()
            app.launch(); visit(app, arguments[0], wait)
            capture("T" + name); app.swipeUp(); capture("T" + name + "-below")
        }
    }
    /// Apple's own accessibility check on the main pages. What it finds is written to the log and joined to the results.
    @MainActor func testAccessibilityAudit() throws {
        for (arguments, wait, name) in Self.pages {
            let app = XCUIApplication(); app.launchArguments = ["--ui-fixtures"] + arguments.dropFirst(); app.launch(); visit(app, arguments[0], wait)
            var unnamed: [String] = []
            try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .contrast, .textClipped, .trait]) { issue in
                let label = issue.element?.label ?? "", id = issue.element?.identifier ?? "", frame = issue.element?.frame ?? .zero
                print("A11Y | \(name) | \(issue.compactDescription) | \(label.prefix(60)) | \(id) | \(Int(frame.minX)),\(Int(frame.minY)) \(Int(frame.width))x\(Int(frame.height))")
                if issue.auditType == .sufficientElementDescription { unnamed.append(id + "@\(Int(frame.minX)),\(Int(frame.minY))") }
                return true
            }
            XCTAssertTrue(unnamed.isEmpty, "\(name): VoiceOver has no words for \(unnamed)")
        }
    }
    /// [where to go, launch arguments…], a word that must be there, the picture's name.
    private static let pages: [([String], String, String)] = [
        (["tab:الدروس"], "دروسك", "1-lessons"), (["lesson"], "ملحق الدرس", "2-lesson"), (["tab:الاختبارات"], "الاختبارات", "3-quizzes"), (["quiz"], "بدء الاختبار", "4-quiz"),
        (["more.motivation"], "مهام اليوم", "5-motivation"), (["tab:المزيد"], "رحلتي", "6-more"), (["tab:قناتي"], "قناتي", "7-channels"),
        (["", "--ui-staff"], "بانتظارك الآن", "8-staff-home"), (["", "--ui-staff", "--ui-open", "student:u1"], "البيانات", "9-student"),
        (["", "--ui-staff", "--ui-open", "challenges"], "اجتز ثلاثة اختبارات", "A-challenges"), (["staff.tab.4", "--ui-staff"], "المتابعة اليومية", "B-tools")]
    @MainActor private func visit(_ app: XCUIApplication, _ place: String, _ word: String) {
        func tap(_ found: XCUIElement) {
            XCTAssertTrue(found.waitForExistence(timeout: 15), "«\(place)» can be reached")
            for _ in 0..<6 where !found.isHittable { app.swipeUp() }
            found.tap()
        }
        if place.hasPrefix("tab:") { tap(app.tabBars.buttons[String(place.dropFirst(4))]) }
        else if place == "lesson" { tap(app.buttons["lessons.continue"]) }
        else if place == "quiz" { tap(app.tabBars.buttons["الاختبارات"]); tap(app.staticTexts["اختبار باب النية"]) }
        else if place.hasPrefix("more.") { tap(app.tabBars.buttons["المزيد"]); tap(app.descendants(matching: .any)[place]) }
        else if !place.isEmpty { tap(app.descendants(matching: .any)[place]) }
        let words = NSPredicate(format: "label CONTAINS %@", word)
        XCTAssertTrue(app.descendants(matching: .any).matching(words).firstMatch.waitForExistence(timeout: 12), "«\(word)» is shown")
        usleep(900_000)
    }
    /// The pictures of the store page, at full size, on the largest iPhone and the 13-inch iPad.
    @MainActor func testStorePictures() throws {
        let shots: [([String], String, String)] = [
            (["--ui-fixtures"], "دروسك", "S1-home"), (["--ui-fixtures", "tap:lessons.continue"], "ملحق الدرس", "S2-lesson"), (["--ui-fixtures", "label:الاختبارات", "label:اختبار باب النية", "tap:quiz.start", "tap:quiz.option.0.0"], "السؤال 1", "S3-quiz"),
            (["--ui-fixtures", "label:المزيد", "tap:more.motivation"], "مهام اليوم", "S4-motivation"), (["--ui-fixtures", "label:قناتي"], "قناة مسار التأسيس", "S5-channels"),
            (["--ui-fixtures", "--ui-staff"], "بانتظارك الآن", "S6-staff"), (["--ui-fixtures", "--ui-staff", "--ui-open", "student:u1"], "البيانات", "S7-student")]
        for (steps, word, name) in shots {
            let app = XCUIApplication(); app.launchArguments = steps.filter { !$0.hasPrefix("tap:") && !$0.hasPrefix("label:") }; app.launch()
            for step in steps where step.hasPrefix("tap:") || step.hasPrefix("label:") {
                let key = String(step.drop { $0 != ":" }.dropFirst())
                let found = step.hasPrefix("tap:") ? app.descendants(matching: .any)[key].firstMatch : app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", key)).firstMatch
                XCTAssertTrue(found.waitForExistence(timeout: 15), "\(name): \(key)")
                for _ in 0..<4 where !found.isHittable { app.swipeUp() }
                found.tap()
            }
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", word)).firstMatch.waitForExistence(timeout: 12), "\(name) shows «\(word)»")
            sleep(2); capture(name)
        }
    }
    @MainActor func testStudySitting() throws {
        let app = XCUIApplication(); app.launchArguments = ["--ui-fixtures", "--ui-sitting"]; app.launch()
        XCTAssertTrue(app.tabBars.buttons["المزيد"].waitForExistence(timeout: 15))
        app.tabBars.buttons["المزيد"].tap()
        let row = app.descendants(matching: .any)["more.study"]
        bring(app, row); row.tap()
        XCTAssertTrue(app.staticTexts["جلسة جارية"].waitForExistence(timeout: 10)); capture("58-study-sitting")
    }
    /// Scrolls down, then up, until the element is clear of the bars.
    @MainActor private func bring(_ app: XCUIApplication, _ target: XCUIElement) {
        func clear() -> Bool { target.exists && target.isHittable && target.frame.maxY < app.frame.maxY - 90 && target.frame.minY > 60 }
        for up in [true, false] { for _ in 0..<12 { if clear() { return }; nudge(app, up: up) } }
    }
    /// Goes into tools from a deep scroll position and back: the tools page once froze right after the
    /// grade calculator, so each return must be quick.
    @MainActor func testStaffToolsReturn() throws {
        let app = XCUIApplication(); app.launchArguments = ["--ui-fixtures", "--ui-staff"]; app.launch()
        func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }
        let hub = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "أداة في مكان واحد")).firstMatch
        XCTAssertTrue(element("staff.tab.4").waitForExistence(timeout: 20))
        element("staff.tab.4").tap()
        XCTAssertTrue(hub.waitForExistence(timeout: 10), "the tools hub is shown")
        for route in ["grades", "reports", "progress", "grades", "coupons"] {
            let tool = app.buttons["tool.\(route)"]
            for _ in 0..<14 { if tool.exists && tool.isHittable && tool.frame.maxY < app.frame.maxY - 140 { break }; nudge(app) }
            for _ in 0..<14 { if tool.exists && tool.isHittable && tool.frame.maxY < app.frame.maxY - 140 { break }; nudge(app, up: false) }
            tool.tap()
            XCTAssertTrue(element("staff.back").waitForExistence(timeout: 10), "\(route) opens")
            element("staff.back").tap()
            let start = Date()
            XCTAssertTrue(hub.waitForExistence(timeout: 20), "back on the tools hub after \(route)")
            XCTAssertLessThan(Date().timeIntervalSince(start), 12, "the hub answers quickly after \(route)")
        }
        capture("87-staff-tools-after")
    }
    /// Search and the queue of requests.
    @MainActor func testStaffInboxAndSearch() throws {
        let app = XCUIApplication(); app.launchArguments = ["--ui-fixtures", "--ui-staff"]; app.launch()
        func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }
        XCTAssertTrue(element("staff.start").waitForExistence(timeout: 20), "the start button is offered")
        element("staff.tab.1").tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "الطلبات")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["مهام مسلّمة (1)"].waitForExistence(timeout: 10), "a handed-in task waits in the inbox")
        XCTAssertTrue(app.buttons["رفض"].firstMatch.isHittable, "both decisions are offered")
        capture("90-inbox-requests")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "الأسئلة")).firstMatch.tap()
        XCTAssertTrue(app.buttons["حسب الدرس"].waitForExistence(timeout: 10))
        capture("90b-inbox-questions")
    }

    // Every staff screen, opened straight away, with a word it must show.
    @MainActor func testStaffScreensMotivation() throws {
        tour([("challenges", "اجتز ثلاثة اختبارات", "91-tool-challenges"), ("challenge_new", "يكتمل تلقائيًا", "91b-challenge-new"), ("qc", "سؤال الجمعة", "92-tool-quick"),
              ("qc_new", "نوع التحدي", "92b-quick-new"), ("rewards", "شهادة شكر", "93-tool-rewards"), ("reward_new", "السعر بالنقاط", "93b-reward-new"),
              ("certificates", "شهادة التفوق", "95-tool-certificates"), ("cert_new", "التقديرات", "95b-certificate-new"), ("cert_setup:cf1", "ماذا يُكتب", "95c-certificate-setup"),
              ("weekly", "السبت", "96-tool-weekly"), ("progress", "أحمد سالم", "97-tool-progress")])
    }
    @MainActor func testStaffScreensAdministration() throws {
        tour([("coupons", "IRT-7KQ2MZ", "94-tool-coupons"), ("coupon_new", "نسبة الخصم", "94b-coupon-new"), ("incomplete", "سلمان أحمد", "98-tool-incomplete"),
              ("grades", "ميزان التقييم", "99-tool-grades"), ("reports", "اختبارات أُدّيت", "9A-tool-reports"), ("my_programs", "رحلة العلم", "9C-my-programs"),
              ("program_edit:p1", "المميزات", "9D-program-edit"), ("batch_edit:b1", "رمز الأرقام", "9E-batch-edit"), ("broadcasts", "تذكير باللقاء", "9F-broadcasts"),
              ("add_member", "اسم أو بريد", "9G-add-member"), ("team", "سعيد المشرف", "9H-team")])
    }
    @MainActor func testStaffScreensStudentsAndContent() throws {
        tour([("student:u1", "البيانات", "9I-student"), ("account:u1:student", "الرقم الأكاديمي", "9J-account-edit"), ("student_new", "كلمة المرور المؤقتة", "9K-student-new"),
              ("import_students", "اختر ملف Excel", "9L-import-students"), ("import_youtube", "أيام الدراسة", "9M-import-youtube"), ("bank_import", "السطر الأول", "9N-bank-import"),
              ("open_time", "ساعة الفتح", "9O-open-time"), ("lesson_new", "ترتيب الدرس", "9P-lesson-new"), ("quiz_new", "عنوان الاختبار", "9Q-quiz-new"),
              ("bank_add", "نص السؤال", "9R-bank-add")])
    }
    @MainActor func testOtherRoles() throws {
        tour([("home", "أعلى طلابك نقاطًا", "9S-supervisor-home"), ("my_programs", "طلابي", "9T-supervisor-programs"), ("compose", "العنوان", "9U-supervisor-compose")], role: "SUPERVISOR")
        tour([("badges", "أول درس", "9V-admin-badges"), ("payments", "المقبوض", "9W-admin-payments"), ("backup", "استرجاع من نسخة", "9X-admin-backup"),
              ("archive", "المجالات", "9Y-admin-archive"), ("program_edit:new", "اسم البرنامج", "9Z-admin-program-new")], role: "SUPER_ADMIN")
    }
    /// Opens each screen in a fresh launch, checks its words, photographs it.
    @MainActor private func tour(_ screens: [(String, String, String)], role: String = "PROGRAM_MANAGER") {
        for (route, text, name) in screens {
            let app = XCUIApplication()
            app.launchArguments = ["--ui-fixtures", "--ui-staff", "--ui-role", role, "--ui-open", route]
            app.launch()
            let words = NSPredicate(format: "label CONTAINS %@ OR placeholderValue CONTAINS %@ OR value CONTAINS %@", text, text, text)
            var found = app.descendants(matching: .any).matching(words).firstMatch.waitForExistence(timeout: 15)
            for _ in 0..<4 where !found { nudge(app); found = app.descendants(matching: .any).matching(words).firstMatch.exists }
            XCTAssertTrue(found, "«\(route)» shows «\(text)»")
            capture(name)
        }
    }
    /// Scrolls a third of the screen, with no fling, so lazy cells are never skipped.
    @MainActor private func nudge(_ app: XCUIApplication, up: Bool = true) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.7 : 0.4))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.4 : 0.7)))
    }
    @MainActor private func capture(_ name: String) {
        // Cards arrive with a short entrance; let it settle.
        usleep(700_000)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
