import Foundation

/// Synthetic channels for UI tests and screenshots, reachable only with the
/// DEBUG-only --ui-fixtures flag. Nothing here talks to the platform.
enum ChannelFixtures {
    private static let now = Date().timeIntervalSince1970
    private static func json(_ text: String) -> JSON { (try? JSON.decode(Data(text.utf8))) ?? .null }

    static var list: JSON {
        json("""
        {"can_create":true,"channels":[
         {"id":"c1","name":"قناة مسار التأسيس","color":"#4A3E97","program_name":"برنامج الارتقاء العلمي","track_name":"مسار التأسيس","batch_name":"الدفعة الثالثة","unread":4,"role":"MEMBER","topic":"","last_message_at":\(now - 120),"last_message":{"preview":"هل يلزم حفظ المتن كاملًا قبل الاختبار؟","sender_name":"يوسف خالد","sender_id":"u2"}},
         {"id":"c2","name":"إعلانات الدفعة الثالثة","color":"#3B7D2A","program_name":"برنامج الارتقاء العلمي","batch_name":"الدفعة الثالثة","unread":1,"role":"MEMBER","topic":"","last_message_at":\(now - 3 * 3600),"last_message":{"preview":"📣 تذكير: اختبار الوحدة الأولى يوم الأحد","sender_name":"أ. محمد","sender_id":"u1"}},
         {"id":"c3","name":"ملتقى البرنامج","color":"#6656D3","program_name":"برنامج الارتقاء العلمي","unread":0,"muted":true,"role":"MEMBER","topic":"","last_message_at":\(now - 2 * 86400),"last_message":{"preview":"بارك الله فيكم جميعًا","sender_name":"سارة الأحمد","sender_id":"u3"}}
        ]}
        """)
    }

    static func meta(_ id: String) -> JSON {
        json("""
        {"id":"\(id)","name":"قناة مسار التأسيس","description":"نقاش دروس مسار التأسيس وإعلاناته. اسأل بأدب، وأفد إخوتك.","color":"#4A3E97","archived":false,
         "program_id":"p1","program_name":"برنامج الارتقاء العلمي","batch_id":"b3","batch_name":"الدفعة الثالثة","track_id":"t1","track_name":"مسار التأسيس",
         "member_count":38,"topic":"","settings":{"members_can_send":true,"members_can_media":true,"members_can_voice":true,"members_can_react":true,"members_can_reply":true,"members_can_poll":false,"show_members":true,"slow_mode_seconds":0},
         "me":{"role":"OWNER","can":{"send":true,"media":true,"voice":true,"react":true,"reply":true,"poll":true,"delete":true,"pin":true,"restrict":true,"ban":true,"editInfo":true,"manageAdmins":true,"seeReaders":true,"seeMembers":true,"announce":true}},
         "pins":[{"id":"m1","seq":1,"sender_name":"أ. محمد","preview":"سنبدأ الوحدة الثانية يوم الأحد بإذن الله."}],
         "admins":[{"id":"u1","name":"أ. محمد","role":"ADMIN","title":"مشرف الحلقة"},{"id":"u4","name":"أ. خالد","role":"MODERATOR"}]}
        """)
    }

    static var messages: JSON {
        json("""
        [{"id":"m1","seq":1,"rev":1,"kind":"TEXT","sender":{"id":"u1","name":"أ. محمد","badge":"مشرف الحلقة"},"body":"سنبدأ الوحدة الثانية يوم الأحد بإذن الله.","announcement":true,"created_at":\(now - 86400),"reactions":[{"emoji":"🤲","count":12,"mine":true}]},
         {"id":"m2","seq":2,"rev":2,"kind":"TEXT","sender":{"id":"ui-student","name":"أنا"},"body":"شكرًا أستاذ، هل الملخص يكفي للاختبار؟","created_at":\(now - 7200),"reactions":[]},
         {"id":"m3","seq":3,"rev":3,"kind":"VOICE","sender":{"id":"u1","name":"أ. محمد","badge":"مشرف الحلقة"},"media":{"key":"demo/voice.m4a","duration":47},"reply":{"id":"m2","sender_id":"ui-student","sender_name":"أنا","preview":"شكرًا أستاذ، هل الملخص يكفي للاختبار؟","seq":2},"created_at":\(now - 6000),"reactions":[]},
         {"id":"m4","seq":4,"rev":4,"kind":"POLL","sender":{"id":"u1","name":"أ. محمد","badge":"مشرف الحلقة"},"body":"هل تفضّلون أن يكون اللقاء المباشر:","created_at":\(now - 3600),"reactions":[],"poll":{"multiple":false,"anonymous":false,"closed":false,"voters_total":23,"options":[{"text":"مساء الخميس","votes":12},{"text":"صباح الجمعة","votes":8},{"text":"مساء السبت","votes":3}]}},
         {"id":"m5","seq":5,"rev":5,"kind":"TEXT","sender":{"id":"u2","name":"يوسف خالد"},"body":"هل يلزم حفظ المتن كاملًا قبل الاختبار؟ 🤔","created_at":\(now - 120),"reactions":[{"emoji":"👍","count":3,"mine":false}]}]
        """)
    }

    static func response(_ parameters: [String: String]) -> JSON {
        let id = parameters["id"] ?? "c1"
        switch parameters["view"] {
        case "list": return list
        case "sync":
            if parameters["rev"] != "0" { return .object(["unchanged": .bool(true)]) }
            return .object(["reset": .bool(true), "rev": .number(5), "meta_rev": .number(1), "last_seq": .number(5), "read_seq": .number(1),
                            "has_more": .bool(false), "meta": meta(id), "messages": messages])
        case "members":
            return json("""
            {"total":38,"next_offset":null,"leaders":[{"id":"u1","name":"أ. محمد","role":"ADMIN","title":"مشرف الحلقة"},{"id":"u4","name":"أ. خالد","role":"MODERATOR"}],
             "members":[{"id":"u2","name":"يوسف خالد","academic_number":"10234","last_seen_at":\(now - 300)},{"id":"u3","name":"سارة الأحمد","academic_number":"10235","restricted_until":\(now + 3600)},{"id":"u5","name":"عمر ياسين","academic_number":"10236"}]}
            """)
        case "audit":
            return json(#"{"entries":[{"id":"a1","label":"قيّد عضوًا","actor_name":"أ. محمد","target_name":"سارة الأحمد","created_at":\#(now - 3000)},{"id":"a2","label":"ثبّت رسالة","actor_name":"أ. محمد","created_at":\#(now - 86000)}]}"#)
        case "readers":
            return json(#"{"count":2,"total":38,"readers":[{"id":"u2","name":"يوسف خالد","read_at":\#(now - 100)},{"id":"u3","name":"سارة الأحمد","read_at":\#(now - 50)}]}"#)
        case "search": return .object(["messages": .array(messages.rows.filter { $0["body"].text.contains(parameters["q"] ?? "") })])
        case "reports":
            return json(#"{"reports":[{"count":2,"message":{"id":"m5","seq":5,"rev":5,"kind":"TEXT","sender":{"id":"u2","name":"يوسف خالد"},"body":"هل يلزم حفظ المتن كاملًا قبل الاختبار؟","created_at":\#(now - 120)},"reasons":[{"label":"إزعاج أو إعلان","reporter":"سارة الأحمد"},{"label":"سبب آخر","note":"تكرّر السؤال","reporter":"عمر ياسين"}]}]}"#)
        case "blocks": return json(#"{"blocks":[{"id":"u5","name":"عمر ياسين"}]}"#)
        case "setup":
            return json(#"{"programs":[{"id":"p1","name":"برنامج الارتقاء العلمي","batches":[{"id":"b3","name":"الدفعة الثالثة"}],"tracks":[{"id":"t1","name":"مسار التأسيس","batch_id":"b3"}],"channels":[{"batch_id":"b3","track_id":"t1","id":"c1"}],"staff":[{"id":"u1","full_name":"أ. محمد","role":"SUPERVISOR","batch_id":"b3"}]}]}"#)
        default: return .object(["messages": .array([]), "has_more": .bool(false)])
        }
    }

    static func post(_ action: String, _ fields: [String: JSON]) -> JSON {
        if action == "create" { return .object(["id": .string("c-new")]) }
        return .object(["ok": .bool(true)])
    }
}
