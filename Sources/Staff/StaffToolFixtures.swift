import Foundation

/// Synthetic data for the tools of «الأدوات» in UI tests (--ui-fixtures --ui-staff).
extension StaffFixtures {
    static let archiveIndex = Fixtures.json(#"{"stats":{"yrs":[2013,2026]},"domains":[{"id":"q","n":"القرآن"},{"id":"s","n":"العلم الشرعي"}],"series":[{"s":"a","dm":"q"},{"s":"b","dm":"s"}],"editions":[{"s":"a","y":2019,"t":"ملتقى الحفاظ"},{"s":"b","y":2025,"t":"دورة آداب طلب العلم"}]}"#)
    static func tool(_ path: String) -> JSON? {
        let j = Fixtures.json
        let t = Int(Date().timeIntervalSince1970)
        if path.hasPrefix("/api/mobile/staff-tasks") {
            if path.contains("view=tasks") {
                return j(#"""
                {"tasks":[{"id":"t1","kind":"CHALLENGE","title":"اجتز ثلاثة اختبارات هذا الأسبوع","points":60,"due_at":\#(t + 4 * 86_400),"trigger_code":"QUIZ_PASS_3","program_name":"رحلة العلم","batch_name":"دفعة الارتقاء","mine":true,"done":14,"waiting":0,"eligible":24,"creator_name":"خالد المشرف"},
                          {"id":"t2","kind":"TASK","title":"لخّص درس «العلم قبل القول»","points":30,"program_name":"رحلة العلم","mine":true,"done":9,"waiting":3,"eligible":24},
                          {"id":"t3","kind":"CHALLENGE","title":"أتمّ خمسة دروس","points":50,"due_at":\#(t - 86_400),"trigger_code":"LESSONS_5","program_name":"رحلة العلم","done":20,"waiting":0,"eligible":24}],
                 "triggers":[{"code":"QUIZ_PASS_3","label":"اجتياز ثلاثة اختبارات","description":"يكتمل حين يجتاز الطالب ثلاثة اختبارات"},{"code":"LESSONS_5","label":"إتمام خمسة دروس","description":"يكتمل حين يتمّ الطالب خمسة دروس"}]}
                """#)
            }
            return j(#"{"submissions":[{"id":"s1","title":"لخّص درس «العلم قبل القول»","kind":"TASK","points":30,"program_name":"رحلة العلم","student_id":"u1","student_name":"أحمد سالم","proof_text":"العلم يسبق القول والعمل؛ فمن عمل بلا علم أفسد أكثر مما يصلح.","completed_at":\#(t - 1500),"whatsapp":"15550100001"}]}"#)
        }
        if path.contains("staff-tools?view=progress") {
            return j(#"""
            {"students":[{"enrollment_id":"e1","id":"u1","full_name":"أحمد سالم","academic_number":"10021","program_id":"p1","program_name":"رحلة العلم","batch_name":"دفعة الارتقاء","track_name":"المسار التأسيسي","points":1610,"level":4,"done_lessons":17,"total_lessons":18,"quiz_avg":92,"quiz_attempts":6},
                         {"enrollment_id":"e2","id":"u2","full_name":"محمد العلي","academic_number":"10022","program_id":"p1","program_name":"رحلة العلم","batch_name":"دفعة الارتقاء","points":1385,"level":3,"done_lessons":14,"total_lessons":18,"quiz_avg":81},
                         {"enrollment_id":"e3","id":"u3","full_name":"خالد يوسف","academic_number":"10023","program_id":"p1","program_name":"رحلة العلم","batch_name":"دفعة الأثر","points":420,"level":1,"done_lessons":0,"total_lessons":18}]}
            """#)
        }
        if path.contains("staff-tools?view=incomplete") {
            return j(#"{"rows":[{"enrollment_id":"e9","student_id":"u9","full_name":"سلمان أحمد","program_id":"p1","program_name":"رحلة العلم","whatsapp":"15550100009"}],"batches":[{"id":"b1","name":"دفعة الارتقاء","program_id":"p1"},{"id":"b2","name":"دفعة الأثر","program_id":"p1"}],"tracks":[{"id":"t1","name":"المسار التأسيسي","program_id":"p1","batch_id":"b1"}]}"#)
        }
        if path.contains("staff-tools?view=certificates") {
            return j(#"{"certificates":[{"id":"cf1","name":"شهادة إتمام المسار التأسيسي","program_name":"رحلة العلم","batch_name":"دفعة الارتقاء","template_image_key":"certs/a.png","designed":1,"earned_count":12},{"id":"cf2","name":"شهادة التفوق","program_name":"رحلة العلم","template_image_key":"pending","designed":0,"earned_count":0}]}"#)
        }
        if path.contains("staff-tools?view=payments") {
            return j(#"{"totals":{"sum_approved":1450,"total":32,"approved":29,"pending":3},"payments":[{"id":"pm1","user_name":"أحمد سالم","program_name":"رحلة العلم","amount":50,"currency":"JOD","status":"APPROVED","created_at":\#(t - 7200)},{"id":"pm2","user_name":"خالد يوسف","program_name":"رحلة العلم","amount":50,"currency":"JOD","status":"PENDING","created_at":\#(t - 86_400)}]}"#)
        }
        if path.hasPrefix("/api/certificates") {
            return j(#"{"id":"cf1","name":"شهادة إتمام المسار التأسيسي","template_image_key":"certs/a.png","design_json":{"vars":[{"key":"student_name","label":"اسم الطالب"},{"key":"grade","label":"التقدير"},{"key":"sign","label":"التوقيع"}]},"field_mappings_json":{"student_name":"student_name","grade":"grade","sign":"إدارة الارتقاء"}}"#)
        }
        if path.hasPrefix("/api/users/u") {
            return j(#"{"user":{"id":"u1","full_name":"أحمد سالم","email":"student@example.invalid","academic_number":"100210","gender":"M","birth_date":"2009-04-12","country":"الأردن","whatsapp":"15550100001","telegram_id":"ahmad"}}"#)
        }
        if path.contains("staff-tools?view=programs") {
            return j(#"{"today":{"lessons_done_today":12,"quizzes_done_today":5,"new_students_today":2},"programs":[{"id":"p1","name":"رحلة العلم","description":"برنامج تأسيسي في العلم الشرعي","is_open":1,"features_json":"[\"متابعة أسبوعية\",\"شهادة\"]","is_paid":0,"students":42,"pending_students":3,"batches_count":2,"lessons_count":18,"quizzes_count":6,"supervisors_count":4}],"batches":[{"id":"b1","program_id":"p1","name":"دفعة الارتقاء","is_open":1,"academic_prefix":"10","students":28},{"id":"b2","program_id":"p1","name":"دفعة الأثر","is_open":0,"students":14}],"tracks":[]}"#)
        }
        if path.contains("staff-tools?view=notifications") {
            return j(#"{"notifications":[{"id":"bn1","title":"تذكير باللقاء","body":"اللقاء الأسبوعي يوم الخميس بإذن الله.","created_by":"ui-manager","creator_name":"خالد المشرف","program_name":"رحلة العلم","created_at":\#(t - 7200)}],"batches":[],"tracks":[]}"#)
        }
        if path.contains("staff-tools?view=garden") { return Fixtures.garden(visiting: true) }
        if path.hasPrefix("/api/quick-challenges") {
            return j(#"[{"id":"qc1","kind":"FIRST_N_QUIZ","title":"سؤال الجمعة","program_name":"رحلة العلم","points_reward":50,"is_active":1,"ends_at":\#(t + 7200),"max_winners":5,"total_completions":2},{"id":"qc2","kind":"WEEKEND_BONUS","title":"مضاعفة نقاط العطلة","program_name":"رحلة العلم","points_reward":20,"is_active":0,"total_completions":31}]"#)
        }
        if path.hasPrefix("/api/rewards/claims") {
            return j(#"{"claims":[{"id":"rc1","reward_title":"شهادة شكر","cost_points":300,"status":"PENDING","created_at":\#(t - 3600),"student_name":"أحمد سالم","student_points":1610,"student_wa":"15550100001","program_name":"رحلة العلم"},{"id":"rc2","reward_title":"مصحف التجويد","cost_points":900,"status":"APPROVED","created_at":\#(t - 5 * 86_400),"student_name":"محمد العلي","student_points":1385}]}"#)
        }
        if path.hasPrefix("/api/rewards") {
            return j(#"{"rewards":[{"id":"r1","title":"كتاب «الأربعون النووية» مع إهداء","description":"نسخة مجلدة تُسلّم في اللقاء.","cost_points":800,"stock":4,"program_name":"رحلة العلم","batch_name":"دفعة الارتقاء"},{"id":"r2","title":"شهادة شكر","cost_points":300,"stock":-1,"program_name":"رحلة العلم"}]}"#)
        }
        if path.hasPrefix("/api/coupons") {
            return j(#"{"coupons":[{"id":"cp1","code":"IRT-7KQ2MZ","program_id":"p1","discount_pct":100,"max_uses":20,"uses_count":7,"expires_at":\#(t + 30 * 86_400)},{"id":"cp2","code":"IRT-RAMADAN","program_id":"p1","discount_pct":50,"uses_count":40,"expires_at":\#(t - 86_400)}]}"#)
        }
        if path.hasPrefix("/api/badges") {
            return j(#"{"badges":[{"id":"bd1","name":"أول درس","description":"أتمّ أول درس.","icon":"📖","points":20,"published":1,"earned_count":140},{"id":"bd2","name":"سلسلة أسبوع","description":"سبعة أيام متتالية.","icon":"🔥","points":50,"published":1,"earned_count":38},{"id":"bd3","name":"وسام سرّي","icon":"🌙","points":100,"published":0,"earned_count":0,"is_secret":1}]}"#)
        }
        if path.hasPrefix("/api/weekly-plans") {
            if path.contains("manager=1") {
                let weekday = ammanCalendar.component(.weekday, from: Date())
                let start = planDayKey(Date().addingTimeInterval(-Double(weekday % 7) * 86_400))
                return j(#"{"plans":[{"id":"wp1","week_start":"\#(start)","supervisor_name":"سعيد المشرف","plan_json":"{\"saturday\":\"احفظ الحديث الأول\",\"monday\":\"تسميع الحديث للمشرف\"}"}]}"#)
            }
            return j(#"{"plan":{"plan_json":"{\"saturday\":\"احفظ الحديث الأول وراجع معناه.\",\"sunday\":\"استمع إلى درس «العلم والعمل».\",\"thursday\":\"اللقاء الأسبوعي المباشر.\"}"}}"#)
        }
        if path.contains("staff-tools?view=grade_setup") {
            return j(#"{"quizzes":[{"id":"q1","title":"اختبار آداب طلب العلم","program_id":"p1","batch_id":"b1","batch_name":"دفعة الارتقاء","matn_ids":["m1"]}],"availability":[{"program_id":"p1","difficulty":"EASY","count":12},{"program_id":"p1","difficulty":"MEDIUM","count":9},{"program_id":"p1","difficulty":"HARD","count":5}]}"#)
        }
        if path.hasPrefix("/api/reports") {
            return j(#"{"period":{"from":\#(t - 7 * 86_400),"to":\#(t)},"kpis":{"students":42,"lessonsCompleted":168,"newEnrollments":5,"activeDays":6,"learningAchievements":37,"quizzesTaken":61,"passedQuizzes":52,"avgScore":78.4,"passRate":85.2,"attendanceRate":71,"voiceAnswers":88},"grades":[{"label":"ممتاز","count":14},{"label":"جيد جدًا","count":19},{"label":"جيد","count":11},{"label":"دون ذلك","count":4}],"upcoming":{"lessons":[{"id":"l7","title":"ثمرة العلم والعمل","openAt":\#(t + 2 * 86_400)}]},"methodology":"تُحسب الأرقام من نشاط الطلاب في المدة المختارة فقط."}"#)
        }
        return nil
    }

    static func toolWrite(_ path: String) -> JSON? {
        if path.contains("view=grade_sheet") { return Fixtures.json(#"{"html":"<html dir=\"rtl\"><body><h1>كشف علامات المجتازين</h1></body></html>"}"#) }
        guard path.hasPrefix("/api/grade-calculator") else { return nil }
        return Fixtures.json(#"""
        {"rule":"الدروس 30٪ · التمارين 20٪ · الاختبارات 40٪ · الالتزام 10٪ — النجاح من 60٪","passMark":60,"generatedAt":1789900000,
         "scope":{"type":"batch","name":"دفعة الارتقاء","programName":"رحلة العلم","matnIds":[]},
         "criteria":[{"id":"lessons","type":"LESSONS","label":"إنجاز الدروس","weight":30},{"id":"exercises","type":"EXERCISES","label":"إنجاز التمارين","weight":20},
                     {"id":"quizzes","type":"QUIZ_AVERAGE","label":"متوسط الاختبارات","weight":40},{"id":"attendance","type":"ON_TIME","label":"الالتزام بالموعد","weight":10}],
         "students":[{"id":"u1","fullName":"أحمد سالم","academicNumber":"10021","email":"a@example.invalid","scores":[{"score":94,"detail":"دروس 17/18"},{"score":90},{"score":92,"detail":"اختبارات 92٪"},{"score":88}]},
                     {"id":"u2","fullName":"محمد العلي","academicNumber":"10022","scores":[{"score":78},{"score":70},{"score":81},{"score":66}]},
                     {"id":"u3","fullName":"خالد يوسف","academicNumber":"10023","scores":[{"score":10},{"score":0},{"score":35},{"score":null}]}]}
        """#)
    }
}
