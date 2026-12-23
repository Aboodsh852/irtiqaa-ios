import Foundation

/// Synthetic staff data for UI tests and screenshots (DEBUG --ui-fixtures --ui-staff).
/// Never reaches the platform; writes answer «ok» without doing anything.
enum StaffFixtures {
    /// --ui-role SUPERVISOR or SUPER_ADMIN shows the same data to another role.
    private static let role: String = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let i = arguments.firstIndex(of: "--ui-role"), i + 1 < arguments.count else { return "PROGRAM_MANAGER" }
        return arguments[i + 1]
    }()
    private static func json(_ text: String) -> JSON { Fixtures.json(text.replacingOccurrences(of: "PROGRAM_MANAGER", with: role)) }
    private static var now: Int { Int(Date().timeIntervalSince1970) }

    static let account = json(#"{"user":{"id":"ui-manager","full_name":"خالد المشرف","email":"staff@example.invalid","role":"PROGRAM_MANAGER"},"programs":[]}"#)

    private static let programs = #"""
    [{"id":"p1","name":"رحلة العلم","my_role":"PROGRAM_MANAGER",
      "batches":[{"id":"b1","name":"دفعة الارتقاء","start_date":"2026-09-01","end_date":"2027-01-30"},{"id":"b2","name":"دفعة الأثر","start_date":"2026-10-15","end_date":""}],
      "tracks":[{"id":"t1","name":"المسار التأسيسي","batch_id":"b1"},{"id":"t2","name":"المسار المتقدم","batch_id":"b1"},{"id":"t3","name":"مسار الأثر","batch_id":"b2"}],
      "matns":[{"id":"m1","name":"آداب طلب العلم","sections":[{"id":"s1","name":"النية"},{"id":"s2","name":"الصبر"}]},{"id":"m2","name":"الأربعون النووية","sections":[]}]},
     {"id":"p2","name":"برنامج الحفاظ","my_role":"SUPERVISOR","batches":[],"tracks":[{"id":"t9","name":"مسار الحفظ","batch_id":""}],"matns":[]}]
    """#

    static func response(_ path: String) -> JSON {
        if let extra = tool(path) { return extra }
        let t = now
        if path.contains("view=overview") {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = staffZone; formatter.dateFormat = "yyyy-MM-dd"
            let counts = [4, 7, 3, 9, 6, 11, 5]
            let week = (0..<7).map { back in
                "{\"day\":\"\(formatter.string(from: Date().addingTimeInterval(-Double(6 - back) * 86_400)))\",\"cnt\":\(counts[back])}"
            }.joined(separator: ",")
            return json(#"{"me":{"id":"ui-manager","full_name":"خالد المشرف","email":"staff@example.invalid","role":"PROGRAM_MANAGER","must_change_password":0},"role":"PROGRAM_MANAGER","programs":\#(programs),"counts":{"voice_pending":6,"questions_pending":3,"retry_pending":1,"withdrawal_pending":1,"students":42},"today":{"lessons":[{"id":"l1","title":"العلم والعمل: بداية الأثر","program_name":"رحلة العلم","batch_name":"دفعة الارتقاء","open_at":\#(t - 3600)}],"quizzes":[{"id":"q1","title":"اختبار آداب طلب العلم","program_name":"رحلة العلم","open_at":\#(t + 7200)}]},"week":[\#(week)]}"#)
        }
        if path.contains("view=voice_lessons") {
            return json(#"{"lessons":[{"id":"l1","title":"العلم والعمل: بداية الأثر","program_name":"رحلة العلم","batch_name":"دفعة الارتقاء","pending":4,"recorded":18,"expected":24,"open_at":\#(t - 86_400)}]}"#)
        }
        if path.contains("view=voice_lesson") {
            return json(#"{"lesson":{"id":"l1","title":"العلم والعمل: بداية الأثر","audio_question":"اذكر ثمرتين من ثمرات العمل بالعلم."},"recorded":[\#(recording("r1", "أحمد سالم", t - 1800))],"missing":[{"id":"u3","full_name":"خالد يوسف","whatsapp":"15550100000","telegram_id":""}]}"#)
        }
        if path.contains("view=voice") {
            if path.contains("status=reviewed") { return json(#"{"recordings":[]}"#) }
            let list: [String] = [recording("r1", "أحمد سالم", t - 1800), recording("r2", "محمد العلي", t - 5400)]
            return json(#"{"recordings":[\#(list.joined(separator: ","))]}"#)
        }
        if path.contains("lesson-comments/queue") {
            return json(#"{"questions":[{"id":"c1","lesson_id":"l1","lesson_title":"العلم والعمل: بداية الأثر","program_name":"رحلة العلم","author_id":"u1","author_name":"أحمد سالم","content":"هل يدخل في العمل بالعلم تعليمه للناس؟","created_at":\#(t - 2400),"reply_count":0,"is_answered":0,"is_pinned":0}]}"#)
        }
        if path.contains("/api/lesson-comments") {
            return json(#"{"comments":[{"id":"c1","author_id":"u1","author_name":"أحمد سالم","content":"هل يدخل في العمل بالعلم تعليمه للناس؟","created_at":\#(t - 2400),"is_answered":0,"is_pinned":0,"replies":[]}]}"#)
        }
        if path.contains("/api/quiz-retry") {
            return json(#"[{"id":"rq1","student_name":"محمد العلي","quiz_title":"اختبار آداب طلب العلم","program_name":"رحلة العلم","reason":"انقطع الاتصال أثناء الاختبار.","previous_score":45,"previous_passed":0,"status":"PENDING","created_at":\#(t - 7200)}]"#)
        }
        if path.contains("/api/track-withdrawal") {
            return json(#"[{"id":"w1","student_name":"خالد يوسف","program_name":"رحلة العلم","track_name":"المسار المتقدم","request_type":"WITHDRAW","reason":"ظروف العمل.","status":"PENDING","created_at":\#(t - 9000)}]"#)
        }
        if path.contains("view=students") {
            let rows: [String] = [
                student("u1", "أحمد سالم", "10021", "APPROVED", t - 3600),
                student("u2", "محمد العلي", "10022", "PENDING", t - 86_400),
                student("u3", "خالد يوسف", "10023", "APPROVED", t - 10 * 86_400),
            ]
            return json(#"{"students":[\#(rows.joined(separator: ","))],"supervisors":[{"id":"sv1","full_name":"سعيد المشرف","program_id":"p1"}]}"#)
        }
        if path.contains("view=student") {
            return json(#"{"user":{"id":"u1","full_name":"أحمد سالم","email":"student@example.invalid","academic_number":"10021","country":"الأردن","whatsapp":"15550100001","telegram_id":"ahmad","last_active":\#(t - 3600)},"enrollments":[{"enrollment_id":"e1","program_id":"p1","program_name":"رحلة العلم","batch_id":"b1","batch_name":"دفعة الارتقاء","track_id":"t1","track_name":"المسار التأسيسي","enrollment_status":"APPROVED","supervisor_id":"sv1","supervisor_name":"سعيد المشرف"}],"lessons":[{"id":"l1","title":"العلم والعمل: بداية الأثر","open_at":\#(t - 86_400),"video_done":1,"pdf_done":1,"audio_done":1,"quiz_done":0,"completed_at":null}],"quizzes":[{"id":"q1","title":"اختبار آداب طلب العلم","best_score":82,"passed":1,"attempts":1}]}"#)
        }
        if path.contains("view=attendance_lesson") {
            return json(#"{"lesson":{"id":"l1","title":"العلم والعمل: بداية الأثر","program_name":"رحلة العلم"},"present":[{"id":"u1","full_name":"أحمد سالم","completed_at":\#(t - 3000)}],"absent":[{"id":"u3","full_name":"خالد يوسف","whatsapp":"15550100000","telegram_id":""}]}"#)
        }
        if path.contains("view=attendance") {
            return json(#"{"lessons":[{"id":"l1","title":"العلم والعمل: بداية الأثر","program_name":"رحلة العلم","batch_name":"دفعة الارتقاء","completed":18,"expected":24,"open_at":\#(t - 86_400)}]}"#)
        }
        if path.contains("view=team") {
            return json(#"{"members":[{"user_id":"sv1","full_name":"سعيد المشرف","email":"sv@example.invalid","role":"SUPERVISOR","program_id":"p1","program_name":"رحلة العلم","batch_ids":"b1","batch_names":"دفعة الارتقاء","track_ids":"t1","track_names":"المسار التأسيسي","students":18,"whatsapp":"15550100002","telegram_id":""},{"user_id":"ui-manager","full_name":"خالد المشرف","email":"staff@example.invalid","role":"PROGRAM_MANAGER","program_id":"p1","program_name":"رحلة العلم","students":0}],"performance":[{"id":"sv1","name":"سعيد المشرف","students":18,"pending_reviews":4,"pending_questions":1,"pending_requests":0,"pass_rate":78,"attendance_rate":71,"at_risk":2,"last_active":\#(t - 7200)}]}"#)
        }
        if path.hasPrefix("/api/lessons/") {
            return json(#"{"enrolled":24,"completed":18,"on_time":15,"avg_rating":4.6,"video_done":22,"pdf_done":20,"audio_done":18,"quiz_done":17}"#)
        }
        if path.hasPrefix("/api/lessons") {
            return json(#"[{"id":"l1","title":"العلم والعمل: بداية الأثر","program_id":"p1","program_name":"رحلة العلم","batch_id":"b1","matn_id":"m1","matn_name":"آداب طلب العلم","description":"درس في إخلاص النية وحسن العمل.","audio_question":"اذكر ثمرتين من ثمرات العمل بالعلم.","video_url":"https://example.invalid/v","open_at":\#(t - 86_400)},{"id":"l2","title":"آداب طالب العلم","program_id":"p1","program_name":"رحلة العلم","matn_id":"m1","matn_name":"آداب طلب العلم","open_at":\#(t + 86_400)}]"#)
        }
        if path.hasPrefix("/api/quizzes/") {
            return json(#"{"total_attempts":20,"avg_score":74,"passed":16,"highest":98,"lowest":35,"buckets":{"0-49":2,"50-59":2,"60-69":4,"70-79":5,"80-89":4,"90-100":3},"attempts":[{"student_name":"أحمد سالم","score":82,"passed":1},{"student_name":"محمد العلي","score":45,"passed":0}]}"#)
        }
        if path.hasPrefix("/api/quizzes") {
            return json(#"{"quizzes":[{"id":"q1","title":"اختبار آداب طلب العلم","program_id":"p1","program_name":"رحلة العلم","duration_minutes":30,"pass_score":60,"total":20,"open_at":\#(t + 7200),"close_at":\#(t + 86_400 * 3)}]}"#)
        }
        if path.hasPrefix("/api/questions") {
            return json(#"{"questions":[{"id":"qb1","program_id":"p1","matn_id":"m1","matn_name":"آداب طلب العلم","matn_section_name":"النية","type":"mcq","difficulty":"easy","text":"ما أول ما يبدأ به طالب العلم؟","options_json":"[\"إخلاص النية\",\"جمع الكتب\",\"الرحلة\"]","correct_answer":"إخلاص النية"},{"id":"qb2","program_id":"p1","matn_id":"m1","matn_name":"آداب طلب العلم","type":"true_false","difficulty":"medium","text":"العمل بالعلم من ثمرات العلم.","correct_answer":"true"}],"next_cursor":null}"#)
        }
        if path.hasPrefix("/api/conversations") {
            return json(#"{"conversations":[{"id":"conv-1","other_names":"سعيد المشرف","last_message":"تمت مراجعة تسجيلات الدفعة."},{"id":"conv-2","other_names":"أحمد سالم","last_message":"جزاكم الله خيرًا"}]}"#)
        }
        if path.hasPrefix("/api/messages") {
            return json(#"{"messages":[{"id":"m1","sender_id":"sv1","sender_name":"سعيد المشرف","body":"السلام عليكم، تمت مراجعة تسجيلات الدفعة.","created_at":\#(t - 3600)},{"id":"m2","sender_id":"ui-manager","body":"وعليكم السلام، بارك الله فيك.","created_at":\#(t - 3000)}]}"#)
        }
        if path.hasPrefix("/api/users/search") {
            return json(#"{"users":[{"id":"u1","full_name":"أحمد سالم","role":"STUDENT","academic_number":"10021"},{"id":"sv1","full_name":"سعيد المشرف","role":"SUPERVISOR","email":"sv@example.invalid"}]}"#)
        }
        if path.hasPrefix("/api/audio-notes") { return json(#"{"notes":[]}"#) }
        if path.contains("notifications") {
            return json(#"{"notifications":[{"id":"n1","title":"تذكير بالاجتماع الشهري","body":"اجتماع المشرفين يوم الخميس بإذن الله.","is_read":0,"program_name":"رحلة العلم","created_at":\#(t - 5000)},{"id":"n2","title":"أهلًا بك في مساحة الطاقم","body":"كل أدوات المراجعة بين يديك.","is_read":1,"created_at":\#(t - 90_000)}]}"#)
        }
        return json(#"{"items":[]}"#)
    }

    static func write(_ path: String, method: String, body: [String: JSON]) -> JSON {
        if let extra = toolWrite(path) { return extra }
        if path.hasPrefix("/api/conversations") { return json(#"{"conversation":{"id":"conv-1"}}"#) }
        if path.hasPrefix("/api/staff"), method == "POST", body["full_name"] != nil {
            return json(#"{"ok":true,"temp_password":"Irtiqa-4821","email_sent":false}"#)
        }
        return json(#"{"ok":true}"#)
    }

    private static func recording(_ id: String, _ name: String, _ at: Int) -> String {
        #"{"progress_id":"\#(id)","student_id":"u-\#(id)","student_name":"\#(name)","lesson_id":"l1","lesson_title":"العلم والعمل: بداية الأثر","program_name":"رحلة العلم","batch_name":"دفعة الارتقاء","audio_key":"demo/\#(id).m4a","audio_question":"اذكر ثمرتين من ثمرات العمل بالعلم.","created_at":\#(at),"note_count":0,"student_wa":"15550100001","student_tg":""}"#
    }

    private static func student(_ id: String, _ name: String, _ number: String, _ status: String, _ active: Int) -> String {
        #"{"id":"\#(id)","full_name":"\#(name)","academic_number":"\#(number)","enrollment_id":"e-\#(id)","enrollment_status":"\#(status)","program_id":"p1","program_name":"رحلة العلم","batch_id":"b1","batch_name":"دفعة الارتقاء","track_id":"t1","track_name":"المسار التأسيسي","supervisor_name":"سعيد المشرف","points":120,"last_active":\#(active),"whatsapp":"15550100001","telegram_id":""}"#
    }

    /// A quiet half-second tone, so the voice player has something to play.
    static func tone() -> Data {
        let rate = 8000, count = rate / 2
        var samples = Data(capacity: count * 2)
        for i in 0..<count {
            let value = Int16(sin(Double(i) * 2 * .pi * 440 / Double(rate)) * 3000)
            withUnsafeBytes(of: value.littleEndian) { samples.append(contentsOf: $0) }
        }
        var header = Data()
        func add<T>(_ v: T) { withUnsafeBytes(of: v) { header.append(contentsOf: $0) } }
        header.append(contentsOf: Array("RIFF".utf8)); add(UInt32(36 + samples.count).littleEndian)
        header.append(contentsOf: Array("WAVEfmt ".utf8)); add(UInt32(16).littleEndian); add(UInt16(1).littleEndian); add(UInt16(1).littleEndian)
        add(UInt32(rate).littleEndian); add(UInt32(rate * 2).littleEndian); add(UInt16(2).littleEndian); add(UInt16(16).littleEndian)
        header.append(contentsOf: Array("data".utf8)); add(UInt32(samples.count).littleEndian)
        return header + samples
    }
}
