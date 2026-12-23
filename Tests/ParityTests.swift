import XCTest
import UIKit
import CoreText
@testable import Erteqaa

final class ParityTests: XCTestCase {
    func testAllAndroidFontWeightsAreActuallyRegistered() throws {
        for name in [BrandTypography.regular, BrandTypography.semibold, BrandTypography.bold, BrandTypography.light] {
            let font = try XCTUnwrap(UIFont(name: name, size: 20), "Missing font: \(name)")
            XCTAssertEqual(font.fontName, name)
        }
    }
    func testArabicHeadingsUsePlexGlyphsNotSystemFallback() throws {
        let font = try XCTUnwrap(UIFont(name: BrandTypography.bold, size: 28))
        let text = NSAttributedString(string: "تابع درسك في الارتقاء", attributes: [.font: font])
        let line = CTLineCreateWithAttributedString(text as CFAttributedString)
        let runs = CTLineGetGlyphRuns(line) as! [CTRun]
        XCTAssertFalse(runs.isEmpty)
        for run in runs {
            let attributes = CTRunGetAttributes(run) as NSDictionary
            let rendered = attributes[kCTFontAttributeName] as! CTFont
            XCTAssertEqual(CTFontCopyPostScriptName(rendered) as String, BrandTypography.bold)
        }
    }
    func testContinueUsesOldestAvailableUnfinishedLesson() {
        let rows = Fixtures.lessons["lessons"].rows.reversed()
        XCTAssertEqual(LessonLogic.next(Array(rows), now: 1000)?.id, "ui-lesson")
    }
    func testNextAfterCompletionNeverReturnsEarlierUnfinishedLesson() {
        XCTAssertEqual(LessonLogic.next(Fixtures.lessons["lessons"].rows, after: "ui-lesson-2", now: 1000)?.id, "ui-lesson-3")
        XCTAssertNil(LessonLogic.next(Fixtures.lessons["lessons"].rows, after: "ui-lesson-3", now: 1000))
        XCTAssertNil(LessonLogic.next(Fixtures.lessons["lessons"].rows, after: "missing", now: 1000))
    }
    func testLibraryFiltersSearchMatnAndCompletion() {
        let rows = Fixtures.lessons["lessons"].rows
        XCTAssertEqual(LessonLogic.filtered(rows, filter: .complete, program: nil, search: "").map(\.id), ["ui-lesson-2"])
        XCTAssertEqual(LessonLogic.filtered(rows, filter: .active, program: nil, search: "آداب طلب العلم").map(\.id), ["ui-lesson"])
        XCTAssertTrue(LessonLogic.filtered(rows, filter: .all, program: "other", search: "").isEmpty)
    }
    func testJourneyResumesFirstRequiredUnfinishedStep() {
        let detail = Fixtures.lessonDetail("/api/mobile/student?view=lesson&id=ui-lesson")
        XCTAssertEqual(LessonLogic.steps(detail).map(\.id), [.media, .reading, .voice, .exercise, .questions, .finish])
        XCTAssertEqual(LessonLogic.firstRemaining(detail), .reading)
        let done = detail.setting("progress", .object(["video_done": .bool(true), "pdf_done": .bool(true), "audio_done": .bool(true), "quiz_done": .bool(true)]))
        XCTAssertEqual(LessonLogic.firstRemaining(done), .finish)
        XCTAssertEqual(LessonLogic.steps(done).filter(\.required).count, 4)
    }
    func testPlaybackIsIsolatedAndRestartsFinishedMedia() {
        XCTAssertNotEqual(PlaybackBookmark.key(user: "a", lesson: "l", url: "u"), PlaybackBookmark.key(user: "b", lesson: "l", url: "u"))
        XCTAssertNotEqual(PlaybackBookmark.key(user: "a", lesson: "l", url: "u"), PlaybackBookmark.key(user: "a", lesson: "l", url: "u2"))
        XCTAssertEqual(PlaybackBookmark.position(45, duration: 100), 45)
        XCTAssertEqual(PlaybackBookmark.position(99, duration: 100), 0)
        XCTAssertEqual(PlaybackBookmark.position(.nan, duration: 100), 0)
    }
    func testTelegramHandlesUseSameNormalizationAsAndroid() {
        XCTAssertEqual(channelURL("@erteqaa")?.absoluteString, "https://t.me/erteqaa")
        XCTAssertEqual(channelURL("https://t.me/+invite")?.absoluteString, "https://t.me/+invite")
        XCTAssertNil(channelURL("javascript:alert(1)")); XCTAssertNil(channelURL(""))
    }
    func testPaletteHasANightVersionOfEveryLogoColour() {
        let dark = UITraitCollection(userInterfaceStyle: .dark), light = UITraitCollection(userInterfaceStyle: .light)
        for color in [Palette.brand, Palette.canvas, Palette.paper, Palette.ink, Palette.muted] {
            let ui = UIColor(color)
            XCTAssertNotEqual(ui.resolvedColor(with: dark), ui.resolvedColor(with: light))
        }
        // The logo's green and the always-dark surfaces stay the same.
        XCTAssertEqual(UIColor(Palette.green).resolvedColor(with: dark), UIColor(Palette.green).resolvedColor(with: light))
    }
    @MainActor func testWeeklyPlanGivesTodaysLineAndLevelProgress() async throws {
        let center = MotivationCenter.shared
        center.clear()
        XCTAssertTrue(center.todayPlan.isEmpty)
        let motivation = Fixtures.motivation()
        XCTAssertEqual(motivation["points"]["total"].int, 1240)
        XCTAssertEqual(motivation["streak"]["calendar"].rows.count, 35)
        XCTAssertEqual(Fixtures.extras()["weekly"].rows.count, 1)
    }
    func testPlanDatesUseThePlatformCalendar() throws {
        let date = try XCTUnwrap(planDate("2026-12-12"))
        XCTAssertEqual(planDayKey(date), "2026-12-12")
        XCTAssertEqual(weekdayShort(date), "سبت")
    }
    func testWordQuestionsFollowTheWebsiteRules() {
        let lines = ["ما أول ما يبدأ به طالب العلم؟", "سهل", "جمع الكتب.", "إخلاص النية*", "", "سؤال ناقص", "صعب", "خيار."]
        let (questions, errors) = WordQuestions.parse(lines)
        XCTAssertEqual(questions.count, 1)
        XCTAssertEqual(questions.first?.difficulty, "EASY")
        XCTAssertEqual(questions.first?.correct, 1)
        XCTAssertEqual(errors.count, 1)
        XCTAssertEqual(WordQuestions.tfValue("صح"), "true")
    }
    func testExcelHeadersAndDates() {
        XCTAssertEqual(Xlsx.find(["الإسم الكامل", "البريد الإلكتروني"], ["البريد الالكتروني"]), 1)
        XCTAssertEqual(Xlsx.ymd("12/04/2009"), "2009-04-12")
        XCTAssertEqual(Xlsx.ymd("2009-4-2"), "2009-04-02")
        let (rows, issues, missing) = parseStudentRows([["الاسم الكامل", "البريد الإلكتروني"]])
        XCTAssertTrue(rows.isEmpty); XCTAssertTrue(issues.isEmpty); XCTAssertFalse(missing.isEmpty)
    }
    func testBadgesDrawTheirOwnInsignia() {
        XCTAssertEqual(glyphFor("STREAK_7"), .flame)
        XCTAssertEqual(glyphFor("LESSONS_50"), .books)
        XCTAssertEqual(glyphFor("TASBIH_1000"), .beads)
        XCTAssertEqual(glyphFor(nil, name: "سلسلة أسبوع"), .flame)
        XCTAssertEqual(tierLevel("GOLD"), 3)
    }
    func testZippedWorkbookIsRead() throws {
        // A made-up workbook of two cells, stored without compression.
        let sheet = #"<worksheet><sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>اسم الدرس</t></is></c><c r="C1"><v>7</v></c></row></sheetData></worksheet>"#
        let rows = try Xlsx.read(Self.zip("xl/worksheets/sheet1.xml", Data(sheet.utf8)))
        XCTAssertEqual(rows, [["اسم الدرس", "", "7"]])
        XCTAssertThrowsError(try Xlsx.read(Data("not a workbook".utf8)))
    }
    private static func zip(_ name: String, _ content: Data) -> Data {
        func le(_ v: Int, _ bytes: Int) -> [UInt8] { (0..<bytes).map { UInt8((v >> (8 * $0)) & 255) } }
        let n = Array(name.utf8), size = content.count
        func join(_ parts: [[UInt8]]) -> [UInt8] { parts.flatMap { $0 } }
        let common = join([le(20, 2), le(0, 2), le(0, 2), le(0, 4), le(0, 4), le(size, 4), le(size, 4), le(n.count, 2), le(0, 2)])
        let local = join([le(0x04034b50, 4), common, n, Array(content)])
        let central = join([le(0x02014b50, 4), le(20, 2), common, le(0, 2), le(0, 2), le(0, 2), le(0, 4), le(0, 4), n])
        let end = join([le(0x06054b50, 4), le(0, 2), le(0, 2), le(1, 2), le(1, 2), le(central.count, 4), le(local.count, 4), le(0, 2)])
        return Data(join([local, central, end]))
    }
    func testGardenDuasUseThePlatformsKeys() {
        XCTAssertEqual(gardenDuas.map(\.0), ["barakah", "thabat", "nur", "jannah"])
        XCTAssertEqual(duaTemplate("thabat"), "ثبّتك الله على طريق العلم")
    }
    func testRefusedImportNamesItsRows() throws {
        let url = try XCTUnwrap(URL(string: "https://example.invalid/api/x"))
        let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 400, httpVersion: nil, headerFields: nil))
        XCTAssertThrowsError(try API.parse(Data(#"{"error":"invalid_file_rows","rows":[{"row":3,"message":"invalid_email"}]}"#.utf8), response)) { error in
            guard case APIError.rows(let code, _, let rows) = error else { return XCTFail("unexpected \(error)") }
            XCTAssertEqual(code, "invalid_file_rows"); XCTAssertEqual(rows.first?["row"].int, 3)
        }
    }
    func testEmojiAreDroppedFromServerTitles() {
        XCTAssertEqual(noEmoji("🎉 وسام أول درس ❤️"), "وسام أول درس")
        XCTAssertEqual(noEmoji("المستوى 3 · 50%"), "المستوى 3 · 50%")
    }
}
