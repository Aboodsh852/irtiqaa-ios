import Foundation

/// Synthetic preview data, reachable only with the DEBUG-only --ui-fixtures flag.
/// Never creates or changes real platform accounts.
enum Fixtures {
    static func json(_ text: String) -> JSON { (try? JSON.decode(Data(text.utf8))) ?? .null }
    static let account = json(#"{"user":{"id":"ui-student","full_name":"طالب ارتقاء","email":"preview@example.invalid","academic_number":"10001","gender":"M","country":"الأردن"},"programs":[{"enrollment_id":"e1","program_id":"p1","enrollment_status":"APPROVED","is_active":1,"program_name":"رحلة العلم","track_name":"المسار التأسيسي","batch_name":"دفعة الارتقاء"}]}"#)
    static let lessons = json(#"{"lessons":[{"id":"ui-lesson","title":"العلم والعمل: بداية الأثر","program_name":"رحلة العلم","matn_name":"آداب طلب العلم","description":"درس في إخلاص النية وحسن العمل، وخطوة جديدة في رحلتك العلمية.","has_media":1,"has_reading":1,"has_audio_question":1,"quiz_id":"inline-ui","video_done":1,"open_at":100,"completed_at":null},{"id":"ui-lesson-2","title":"آداب طالب العلم","program_name":"رحلة العلم","matn_name":"آداب طلب العلم","open_at":200,"description":"ما يزيّن طريقك ويبارك في علمك.","completed_at":1726000000},{"id":"ui-lesson-3","title":"ثمرة العلم والعمل","program_name":"رحلة العلم","open_at":300,"has_audio_question":1},{"id":"ui-future","title":"درس يفتح لاحقًا","program_name":"رحلة العلم","open_at":4102444800}],"next_cursor":null}"#)
    static func response(_ path: String) -> JSON {
        if let extra = more(path) { return extra }
        if path.contains("view=quizzes") { return json(#"{"quizzes":[{"id":"ui-quiz","title":"اختبار آداب طلب العلم","program_name":"المسار التأسيسي","duration_minutes":30,"pass_score":60},{"id":"ui-quiz-2","title":"اختبار المدخل إلى العلم","program_name":"المسار التأسيسي","duration_minutes":20,"score":85,"passed":1}]}"#) }
        if path.contains("view=quiz") { return json(#"{"quiz":{"id":"ui-quiz","title":"اختبار آداب طلب العلم","duration_minutes":30,"pass_score":60},"can_take":false,"questions":[]}"#) }
        if path.contains("view=lesson") { return lessonDetail(path) }
        if path.contains("notifications") { return json(#"{"notifications":[{"id":"ui-alert","title":"أهلًا بك في رحلة الارتقاء","body":"يسعدنا أن نرافقك في رحلتك مع العلم. ابدأ درسك الأول من شاشة الدروس.","created_at":1789800000,"is_read":0}]}"#) }
        return json(#"{"items":[]}"#)
    }
    static func lessonDetail(_ path: String) -> JSON {
        let id = URLComponents(string: path)?.queryItems?.first { $0.name == "id" }?.value ?? "ui-lesson"
        if id == "ui-lesson-2" { return json(#"{"lesson":{"id":"ui-lesson-2","title":"آداب طالب العلم","program_name":"رحلة العلم"},"progress":{"completed_at":1726000000},"comments":[]}"#) }
        if id == "ui-lesson-3" { return json(#"{"lesson":{"id":"ui-lesson-3","title":"ثمرة العلم والعمل","program_name":"رحلة العلم","audio_question":"اذكر فائدة تعلمتها وكيف ستطبقها."},"progress":{},"comments":[]}"#) }
        return json(#"{"lesson":{"id":"ui-lesson","title":"العلم والعمل: بداية الأثر","program_name":"رحلة العلم","matn_name":"آداب طلب العلم","batch_name":"دفعة الارتقاء","track_name":"المسار التأسيسي","description":"بالنية الصادقة يبدأ الطريق، وبالعمل يثمر العلم.","video_url":"https://www.youtube.com/watch?v=aqz-KE-bpKQ","pdf_src":"https://example.invalid/lesson.pdf","audio_question":"اذكر فائدة تعلمتها وكيف ستطبقها."},"progress":{"video_done":1},"inline_quiz":{"id":"inline-ui","title":"تمرين تثبيت الفهم","pass_score":50,"questions":[{"id":"inline:q:0","type":"MCQ","text":"ما الذي يبارك في طلب العلم؟","options":["إخلاص النية والعمل بالعلم","كثرة الكتب فقط"]}]},"comments":[]}"#)
    }
}
