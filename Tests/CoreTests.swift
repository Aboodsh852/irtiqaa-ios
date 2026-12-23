import XCTest
@testable import Erteqaa

final class CoreTests: XCTestCase {
    func testSQLiteBooleanAndNullableFields() throws {
        let row = try JSON.decode(Data(#"{"yes":1,"no":0,"boolean":true,"missing":null,"score":87.5}"#.utf8))
        XCTAssertTrue(row["yes"].flag); XCTAssertFalse(row["no"].flag); XCTAssertTrue(row["boolean"].flag)
        XCTAssertFalse(row["missing"].exists); XCTAssertFalse(row["absent"].exists)
        XCTAssertEqual(row["score"].double, 87.5)
    }
    func testRoundTripPreservesAnswerTypes() throws {
        let value = JSON.object(["answers": .object(["a": .number(0), "b": .string("إجابة قصيرة")]), "set": .null])
        XCTAssertEqual(try JSON.decode(JSONEncoder().encode(value)), value)
    }
    func testQueryCannotInjectAdditionalParameters() {
        let path = apiQuery("/api/mobile/student", ["view": "garden", "id": "x&view=account ?/ع"])
        let query = URLComponents(string: path)?.queryItems
        XCTAssertEqual(query?.count, 2)
        XCTAssertEqual(query?.first(where: { $0.name == "id" })?.value, "x&view=account ?/ع")
    }
    func testRejectsUnsafeLinks() {
        XCTAssertNil(safeURL("javascript:alert(1)")); XCTAssertNil(safeURL("file:///secret")); XCTAssertNil(safeURL("/relative"))
        XCTAssertNotNil(safeURL("https://alerteqaa.org/path"))
    }
    func testServerErrorIsLocalized() {
        let response = HTTPURLResponse(url: API.origin, statusCode: 403, httpVersion: nil, headerFields: nil)!
        XCTAssertThrowsError(try API.parse(Data(#"{"error":"account_not_active"}"#.utf8), response)) { error in
            XCTAssertTrue(error.localizedDescription.contains("غير مفعّل"))
        }
    }
    func testDegradedModuleIsNotPresentedAsEmptySuccess() {
        let response = HTTPURLResponse(url: API.origin, statusCode: 200, httpVersion: nil, headerFields: nil)!
        XCTAssertThrowsError(try API.parse(Data(#"{"items":[],"degraded":true}"#.utf8), response))
    }
    func testInvalidResponseIsNotPresentedAsSuccess() {
        let response = HTTPURLResponse(url: API.origin, statusCode: 200, httpVersion: nil, headerFields: nil)!
        XCTAssertThrowsError(try API.parse(Data("<html>maintenance</html>".utf8), response))
    }
    func testDraftIsIsolatedByUserQuestionSetAndAttempt() {
        let keys = [QuizDraft.key(user: "a", quiz: "q", set: "s", attempt: 1), QuizDraft.key(user: "b", quiz: "q", set: "s", attempt: 1), QuizDraft.key(user: "a", quiz: "q", set: "s2", attempt: 1), QuizDraft.key(user: "a", quiz: "q", set: "s", attempt: 2)]
        XCTAssertEqual(Set(keys).count, 4)
    }
    func testDraftKeepsSubmissionIDAcrossNetworkRetry() {
        let name = "erteqaa-test-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        var draft = QuizDraft(); draft.answers["question"] = "0"; draft.bookmarks.insert("question")
        draft.save("draft", defaults: defaults)
        let restored = QuizDraft.read("draft", defaults: defaults)
        XCTAssertEqual(restored, draft); XCTAssertTrue(restored.submissionID.hasPrefix("qa_"))
    }
    func testYouTubeLinksPlayInsideTheApp() {
        for link in ["https://www.youtube.com/watch?v=aqz-KE-bpKQ", "https://youtu.be/aqz-KE-bpKQ?t=3", "https://m.youtube.com/shorts/aqz-KE-bpKQ",
                     "https://www.youtube-nocookie.com/embed/aqz-KE-bpKQ", "https://youtube.com/live/aqz-KE-bpKQ"] {
            XCTAssertEqual(youtubeID(link), "aqz-KE-bpKQ", link)
        }
        XCTAssertNil(youtubeID("https://example.com/watch?v=aqz-KE-bpKQ"))
        XCTAssertNil(youtubeID("https://www.youtube.com/watch?v=short"))
        XCTAssertNil(youtubeID("https://alerteqaa.org/media/lesson.mp4"))
    }
    func testManyNewNotificationsAreSummarizedNotDropped() {
        XCTAssertEqual(NotificationRules.shownCount(3), 3)
        XCTAssertEqual(NotificationRules.shownCount(4), 4)
        XCTAssertEqual(NotificationRules.shownCount(9), 3)
        XCTAssertEqual(NotificationRules.summary(1), "إشعار آخر بانتظارك في التطبيق")
        XCTAssertEqual(NotificationRules.summary(6), "6 إشعارات أخرى بانتظارك في التطبيق")
    }
    func testNotificationTapsOpenTheirTarget() {
        XCTAssertEqual(NotificationRules.route(["notification_id": "n1", "route": "notifications"]).id, "n1")
        let lesson = NotificationRules.route(["target_kind": "lesson", "target_id": "l1"])
        XCTAssertEqual(lesson.kind, "lesson"); XCTAssertEqual(lesson.id, "l1")
        XCTAssertNil(NotificationRules.route(["target_kind": "quizzes", "target_id": ""]).id)
    }
    func testOfflineStepsAreQueuedPerStudentUntilConfirmed() {
        let name = "erteqaa-test-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        PendingSteps.add("a", lesson: "l1", field: "video_done", defaults: defaults)
        PendingSteps.add("a", lesson: "l1", field: "quiz_done", defaults: defaults)
        XCTAssertEqual(PendingSteps.all("a", defaults: defaults).map { $0.field }, ["video_done"])
        XCTAssertTrue(PendingSteps.all("b", defaults: defaults).isEmpty)
        PendingSteps.remove("a", lesson: "l1", field: "video_done", defaults: defaults)
        XCTAssertTrue(PendingSteps.all("a", defaults: defaults).isEmpty)
    }
    func testLessonFileCountsAsReadOnceMostPagesWereOpened() {
        XCTAssertFalse(readEnough(seen: 0, pages: 0))
        XCTAssertTrue(readEnough(seen: 3, pages: 3)); XCTAssertFalse(readEnough(seen: 2, pages: 3))
        XCTAssertTrue(readEnough(seen: 8, pages: 10)); XCTAssertFalse(readEnough(seen: 7, pages: 10))
    }
    func testArabicWordingAndGreeting() {
        XCTAssertEqual(lessonCount(1), "درس واحد"); XCTAssertEqual(lessonCount(2), "درسان")
        XCTAssertEqual(lessonCount(5), "5 دروس"); XCTAssertEqual(lessonCount(12), "12 درسًا")
        XCTAssertEqual(greetingName("عبد الرحمن محمد"), "عبد الرحمن"); XCTAssertEqual(greetingName("أحمد علي"), "أحمد")
        XCTAssertNil(greetingName(""))
    }
    func testWidgetShowsTheLessonOfTheDayThenTheNextOne() {
        let agenda = Fixtures.json(#"{"today_lesson":{"id":"t","title":"درس اليوم الطويل"},"next_lesson":{"id":"n","title":"التالي"},"pending_lessons":4,"today_pending_lessons":1,"open_quizzes":2}"#)
        let snapshot = WidgetSnapshot(agenda)
        XCTAssertTrue(snapshot.loggedIn); XCTAssertEqual(snapshot.label, "درس اليوم"); XCTAssertEqual(snapshot.lessonID, "t")
        XCTAssertEqual(snapshot.nextID, "n"); XCTAssertEqual(snapshot.pending, 4); XCTAssertEqual(snapshot.quizzes, 2)
        let empty = WidgetSnapshot(Fixtures.json(#"{"pending_lessons":0}"#))
        XCTAssertEqual(empty.title, "لا توجد دروس مطلوبة الآن"); XCTAssertNil(empty.lessonID)
        XCTAssertFalse(WidgetSnapshot.signedOut.loggedIn)
    }
    func testDefaultOrderIsTimeAndGroupsKeepTimeOrder() {
        let rows = Fixtures.lessons["lessons"].rows
        XCTAssertEqual(LessonOrder.allCases.first, .time)
        XCTAssertEqual(LessonLogic.grouped(rows, by: .time).count, 1)
        let byMatn = LessonLogic.grouped(LessonLogic.ordered(rows), by: .matn)
        XCTAssertEqual(byMatn.first?.title, "آداب طلب العلم")
        XCTAssertEqual(byMatn.first?.rows.map { $0.id }, ["ui-lesson", "ui-lesson-2"])
    }
    func testResumeFavoursTheLessonLastOpened() {
        let rows = Fixtures.lessons["lessons"].rows
        XCTAssertEqual(LessonLogic.resume(rows, lastOpened: "ui-lesson-3", now: 1000)?.id, "ui-lesson-3")
        XCTAssertEqual(LessonLogic.resume(rows, lastOpened: "ui-lesson-2", now: 1000)?.id, "ui-lesson")
        XCTAssertEqual(LessonLogic.resume(rows, lastOpened: nil, now: 1000)?.id, "ui-lesson")
    }
    func testRegularQuizHonorsPublicCloseTime() {
        XCTAssertEqual(QuizClock.remaining(start: 100, duration: 1800, close: 200, ignoresClose: false, now: 150), 50)
    }
    func testApprovedRetryCanRunAfterPublicClose() {
        XCTAssertEqual(QuizClock.remaining(start: 300, duration: 1800, close: 200, ignoresClose: true, now: 350), 1750)
    }
    func testExpiredQuizNeverShowsNegativeTime() {
        XCTAssertEqual(QuizClock.remaining(start: 100, duration: 60, close: 0, ignoresClose: false, now: 200), 0)
    }
    func testSnapshotsCannotCrossSessionsOrStoreExamQuestions() {
        let name = "erteqaa-test-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        SnapshotStore.save(.string("private"), name: "account", token: "a", defaults: defaults)
        XCTAssertEqual(SnapshotStore.read("account", token: "a", defaults: defaults), .string("private"))
        XCTAssertFalse(SnapshotStore.read("account", token: "b", defaults: defaults).exists)
        SnapshotStore.save(.string("questions"), name: "quiz", token: "a", defaults: defaults)
        XCTAssertFalse(SnapshotStore.read("quiz", token: "a", defaults: defaults).exists)
        SnapshotStore.clear(token: "a", defaults: defaults)
        XCTAssertFalse(SnapshotStore.read("account", token: "a", defaults: defaults).exists)
    }
}
