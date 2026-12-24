import Foundation

/// Synthetic motivation, store, plan and garden data for UI tests (--ui-fixtures).
extension Fixtures {
    static func more(_ path: String) -> JSON? {
        if path.contains("/api/mobile/motivation") {
            if path.contains("view=extras") { return extras() }
            return motivation()
        }
        if path.contains("student?view=programs") {
            return json(#"{"required":{"conflict":false,"program_name":"رحلة العلم","batch_name":"دفعة الأثر","tracks":[{"enrollment_id":"e9","id":"t8","name":"المسار التأسيسي"},{"enrollment_id":"e9","id":"t9","name":"المسار المتقدم"}]},"programs":[{"id":"p7","name":"برنامج المتون","description":"حفظ متون مختصرة مع شرحها، بمتابعة أسبوعية.","is_paid":0},{"id":"p8","name":"برنامج الحفاظ","description":"مراجعة القرآن في مجموعات صغيرة.","is_paid":0,"my_status":"PENDING"},{"id":"p9","name":"برنامج برسوم","is_paid":1,"price":20}],"batches":[{"id":"b7","program_id":"p7","name":"الدفعة الأولى"}],"tracks":[{"id":"t7","program_id":"p7","batch_id":"b7","name":"مسار الحفظ"},{"id":"t3","program_id":"p1","batch_id":"b1","name":"مسار اللغة"}],"mine":[{"program_id":"p1","batch_id":"b1","program_name":"رحلة العلم","batch_name":"دفعة الارتقاء","reg_open":1}],"my_tracks":[{"program_id":"p1","track_id":"t1"}]}"#)
        }
        if path.contains("view=study") {
            let now = Int(Date().timeIntervalSince1970)
            let active = ProcessInfo.processInfo.arguments.contains("--ui-sitting")
                ? #"{"id":"ss1","ends_at":\#(now + 1500),"duration_min":45}"# : "null"
            return json(#"{"active":\#(active),"members":[{"user_id":"ui-student","full_name":"طالب ارتقاء"},{"user_id":"u1","full_name":"أحمد سالم"}],"invitations":[{"id":"si1","duration_min":45,"from_name":"خالد يوسف"}],"peers":[{"id":"u1","full_name":"أحمد سالم","academic_number":"100210"},{"id":"u2","full_name":"عمر ياسين","academic_number":"100211"},{"id":"u3","full_name":"يوسف علي","academic_number":"100212"}],"server_now":\#(now)}"#)
        }
        if path.hasPrefix("/api/conversations") {
            return json(#"{"conversations":[{"id":"sc1","other_names":"سعيد المشرف","other_id":"sv1","other_role":"SUPERVISOR","last_message":"أحسنت، تسجيلك واضح."},{"id":"sc2","other_names":"أحمد سالم","other_id":"u1","other_role":"STUDENT","last_message":"هل نذاكر بعد الدرس؟"}]}"#)
        }
        if path.hasPrefix("/api/messages") {
            let now = Int(Date().timeIntervalSince1970)
            if path.contains("sc2") { return json(#"{"messages":[{"id":"sm3","sender_id":"u1","sender_name":"أحمد سالم","sender_role":"STUDENT","body":"هل نذاكر بعد الدرس؟","created_at":\#(now - 900)}]}"#) }
            return json(#"{"messages":[{"id":"sm1","sender_id":"ui-student","body":"السلام عليكم، أرسلت تسجيل الدرس الثاني.","created_at":\#(now - 7200)},{"id":"sm2","sender_id":"sv1","sender_name":"سعيد المشرف","sender_role":"SUPERVISOR","body":"وعليكم السلام، أحسنت، تسجيلك واضح.","created_at":\#(now - 3600)}]}"#)
        }
        if path.hasPrefix("/api/users/search") { return json(#"{"users":[{"id":"sv1","full_name":"سعيد المشرف","role":"SUPERVISOR"}]}"#) }
        if path.contains("view=garden") { return garden(visiting: path.contains("&id=")) }
        if path.contains("view=journey") {
            return json(#"{"certificates":[{"id":"ec1","cert_name":"شهادة إتمام المسار التأسيسي","program_name":"رحلة العلم","grade":"ممتاز","score":94,"issued_at":1789000000}],"tasbih":[{"phrase":"سبحان الله","count":40},{"phrase":"الحمد لله","count":12},{"phrase":"الله أكبر","count":0},{"phrase":"أستغفر الله","count":7}],"intention":{"sealed":false,"unlocked":false,"text":"","unlocking_quizzes":["الاختبار النهائي"]},"mistakes":2}"#)
        }
        if path.contains("view=covenant") {
            return json(#"{"items":[{"id":"wa1","question_text":"ما أول ما يبدأ به طالب العلم؟","type":"MCQ","options":["جمع الكتب","إخلاص النية","كثرة الأسئلة"],"correct_answer":1,"explanation":"قال ﷺ: «إنما الأعمال بالنيات»."},{"id":"wa2","question_text":"العلم يسبق القول والعمل.","type":"TRUE_FALSE","correct_answer":"true"}]}"#)
        }
        return nil
    }
    /// Writes in UI tests answer like the server without doing anything.
    static func write(_ path: String, _ body: [String: JSON]) -> JSON {
        if path.hasPrefix("/api/conversations") { return json(#"{"conversation":{"id":"sc1"}}"#) }
        switch body["action"]?.text ?? "" {
        case "quiz_start": liveStarted = Date().timeIntervalSince1970; return json(#"{"ok":true}"#)
        case "quiz_submit": liveStarted = nil; return json(#"{"ok":true,"attempt":{"score":90,"passed":1}}"#)
        case "quick_answer": return json(#"{"ok":true,"correct":true,"message":"إجابة صحيحة! أنت من أوائل الفائزين، +50 نقطة"}"#)
        case "daily_claim": return json(#"{"ok":true,"points":20}"#)
        case "garden_harvest": return json(#"{"ok":true,"reward":15}"#)
        default: return json(#"{"ok":true}"#)
        }
    }

    private static func day(_ back: Int) -> String {
        planDayKey(Date().addingTimeInterval(-Double(back) * 86_400))
    }

    static func motivation() -> JSON {
        let pattern = [1, 1, 0, 1, 1, 1, 0, 1, 0, 1, 1, 1, 1, 0, 1, 1, 0, 0, 1, 1, 1, 0, 1, 1, 1, 1, 1, 0, 1, 1, 1, 0, 1, 1, 1]
        let calendar = (0..<35).map { i in #"{"day":"\#(day(34 - i))","done":\#(pattern[i] == 1)}"# }.joined(separator: ",")
        let now = Int(Date().timeIntervalSince1970)
        return json(#"""
        {"points":{"total":1240,"program":980,"level":3,"level_floor":1000,"level_ceiling":1500,
          "tier":{"code":"SILVER","label":"فضي","emoji":"🥈","min":1000},"next_tier":{"code":"GOLD","label":"ذهبي","emoji":"🥇","min":2500,"remaining":1260},
          "tiers":[{"code":"BRONZE","label":"برونزي","emoji":"🥉","min":0},{"code":"SILVER","label":"فضي","emoji":"🥈","min":1000},{"code":"GOLD","label":"ذهبي","emoji":"🥇","min":2500},{"code":"DIAMOND","label":"ماسي","emoji":"💎","min":5000}]},
         "streak":{"current":4,"best":9,"today_done":true,"calendar":[\#(calendar)]},
         "stats":{"lessons":18,"quizzes":6,"excellent":3,"certificates":1},
         "badges":[{"id":"b1","name":"أول درس","description":"أتممت أول درس في رحلتك.","icon":"📖","code":"FIRST_LESSON","points":20,"earned_at":1789000000},
                   {"id":"b2","name":"سلسلة أسبوع","description":"تعلّم سبعة أيام متتالية.","icon":"🔥","code":"STREAK_7","points":50,"progress":{"current":4,"target":7}},
                   {"id":"b3","name":"المجتهد","description":"اجتز خمسة اختبارات.","icon":"📝","code":"QUIZ_PASS_5","points":40,"earned_at":1789500000},
                   {"id":"b4","name":"صوت القرآن","description":"سجّل عشر إجابات صوتية.","icon":"🎙️","code":"AUDIO_10","points":40,"progress":{"current":3,"target":10}},
                   {"id":"b5","name":"وسام سرّي","icon":"🔒","code":"SECRET","points":100,"secret":true},
                   {"id":"b6","name":"الممتاز","description":"احصل على ممتاز في ثلاثة اختبارات.","icon":"🌟","code":"EXCELLENT_3","points":60,"earned_at":1789700000}],
         "challenges":[{"id":"c1","kind":"CHALLENGE","title":"اجتز ثلاثة اختبارات هذا الأسبوع","points":60,"automatic":true,"status":"OPEN","due_at":\#(now + 4 * 86_400),"progress":{"current":2,"target":3}},
                       {"id":"c2","kind":"TASK","title":"لخّص درس «العلم قبل القول»","description":"في خمسة أسطر، بأسلوبك.","points":30,"automatic":false,"status":"OPEN"},
                       {"id":"c3","kind":"TASK","title":"اكتب فائدتين من آداب طالب العلم","points":20,"automatic":false,"status":"REJECTED","review_note":"أحسنت البداية؛ أضف الفائدة الثانية."},
                       {"id":"c4","kind":"CHALLENGE","title":"أتمّ خمسة دروس","points":50,"automatic":true,"status":"APPROVED"}],
         "quick_challenges":[{"id":"q1","kind":"FIRST_N_QUIZ","title":"سؤال الجمعة","points":50,"ends_at":\#(now + 7200),"done":false,"max_winners":5,"winners":2,
                              "question":{"text":"ما أول ما يبدأ به طالب العلم؟","type":"MCQ","options":["إخلاص النية","جمع الكتب","كثرة الأسئلة"]}}],
         "board":{"program_name":"رحلة العلم","batch_name":"دفعة الارتقاء","my_rank":3,"top":[{"rank":1,"name":"أحمد","points":1610},{"rank":2,"name":"يوسف","points":1385},{"rank":3,"name":"طالب","points":1240,"me":true},{"rank":4,"name":"خالد","points":1100}]},
         "events":[],"bonus":{"label":"نقاط مضاعفة في العطلة حتى منتصف الليل"},
         "daily":{"date":"\#(day(0))","quests":[{"code":"LESSON","title":"أتمّ درسًا","hint":"درس واحد يكفي","icon":"📖","done":true},{"code":"QUIZ","title":"أدِّ اختبارًا أو تمرينًا","hint":"ولو تمرين الدرس","icon":"📝","done":true},{"code":"TASBIH","title":"سبّح مئة مرة","hint":"من بستانك","icon":"📿","done":false}],
                  "all_done":false,"claimed":false,"bonus":20,"week_done":3}}
        """#)
    }

    static func extras() -> JSON {
        let weekday = ammanCalendar.component(.weekday, from: Date()) // 1 = Sunday … 7 = Saturday
        let start = planDayKey(Date().addingTimeInterval(-Double(weekday % 7) * 86_400))
        return json(#"""
        {"store":{"points":1240,"rewards":[{"id":"r1","title":"كتاب «الأربعون النووية» مع إهداء","description":"نسخة مجلدة يسلّمها المشرف في اللقاء.","cost_points":800,"stock":4},
                                          {"id":"r2","title":"جلسة خاصة مع الشيخ","cost_points":2000,"stock":-1},
                                          {"id":"r3","title":"شهادة شكر","cost_points":300,"my_status":"PENDING"}],
                  "claims":[{"id":"cl1","title":"شهادة شكر","status":"PENDING"},{"id":"cl2","title":"مصحف التجويد","status":"APPROVED"}]},
         "weekly":[{"id":"w1","week_start":"\#(start)","program_name":"رحلة العلم","supervisor_name":"سعيد المشرف",
                    "days":{"saturday":"احفظ الحديث الأول وراجع معناه.","sunday":"استمع إلى درس «العلم والعمل» واكتب فائدتين.","monday":"تسميع الحديث الأول للمشرف.",
                            "tuesday":"اقرأ الملحق واختبر نفسك في التمرين.","wednesday":"مراجعة عامة للأسبوع.","thursday":"اللقاء الأسبوعي المباشر."}}]}
        """#)
    }

    static func garden(visiting: Bool) -> JSON {
        let now = Int(Date().timeIntervalSince1970)
        return json(#"""
        {"own":\#(!visiting),"owner":{"full_name":"\#(visiting ? "أحمد سالم" : "طالب ارتقاء")","points":1240},"server_now":\#(now),
         "garden":{"state":{"land_cols":14,"land_rows":8,"is_public":1,"total_duas_received":5},
           "plants":[{"id":"g1","species_id":"olive","species_arabic_name":"زيتونة","species_emoji":"🫒","species_category":"tree","stage":4,"species_max_stage":4,"health":96,"x_pos":3,"y_pos":2,"next_harvest_at":\#(now - 60),"note":"درس العلم والعمل"},
                     {"id":"g2","species_id":"rose_damask","species_arabic_name":"وردة","species_emoji":"🌹","species_category":"flower","stage":2,"species_max_stage":3,"health":88,"x_pos":6,"y_pos":4},
                     {"id":"g3","species_id":"palm_date","species_arabic_name":"نخلة","species_emoji":"🌴","species_category":"tree","stage":3,"species_max_stage":4,"health":100,"x_pos":8,"y_pos":2,"gifted_by":"يوسف"}],
           "recent_visits":[{"id":"v1","visitor_name":"يوسف","dua_template":"barakah","is_read":0},{"id":"v2","visitor_name":"خالد","dua_text":"نفع الله بك وبعلمك","is_read":1}]},
         "peers":[{"id":"u1","full_name":"أحمد سالم","alive_plants":7,"mature_plants":3},{"id":"u2","full_name":"يوسف علي","alive_plants":4,"mature_plants":1}]}
        """#)
    }
}
