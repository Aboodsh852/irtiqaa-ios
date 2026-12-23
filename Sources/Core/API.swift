import Foundation
import Security

enum APIError: LocalizedError {
    case server(String, Int), invalidResponse, sessionChanged, keychain(OSStatus)
    /// A refusal the server explained in Arabic (channels and the website's staff routes do).
    case explained(String, Int, String)
    /// A refused import, with the file rows that are wrong.
    case rows(String, Int, [JSON])
    var status: Int? {
        switch self {
        case .server(_, let status), .explained(_, let status, _), .rows(_, let status, _): return status
        default: return nil
        }
    }
    var code: String? {
        switch self {
        case .server(let code, _), .explained(let code, _, _), .rows(let code, _, _): return code
        default: return nil
        }
    }
    var errorDescription: String? {
        switch self {
        case .explained(_, _, let message): return message
        case .server(let code, _):
            return ["invalid_credentials": "البريد أو كلمة المرور غير صحيحة.",
                    "account_not_active": "الحساب غير مفعّل. يرجى مراجعة الإدارة لمعرفة السبب.",
                    "account_not_enrolled": "الحساب غير مسجل في برنامج دراسي.",
                    "student_only_beta": "هذه النسخة مخصصة لحسابات الطلبة.",
                    "unauthorized": "انتهت الجلسة؛ سجّل دخولك مجددًا.",
                    "too_many_attempts": "محاولات كثيرة. انتظر قليلًا ثم أعد المحاولة.",
                    "lesson_locked": "هذا الدرس لم يُفتح بعد.", "quiz_not_open": "لم يحن موعد الاختبار.",
                    "quiz_closed": "انتهى موعد الاختبار.", "quiz_time_expired": "انتهى وقت الاختبار.",
                    "already_attempted": "تم تسليم هذا الاختبار بالفعل.",
                    "invalid_question_set": "تغيرت جلسة الاختبار؛ أعد تحميله.",
                    "quiz_not_started": "ابدأ الاختبار أولًا.", "insufficient_points": "نقاطك لا تكفي لهذه المكافأة.",
                    "out_of_stock": "هذه المكافأة غير متاحة حاليًا.", "already_pending": "لديك طلب قيد المراجعة.",
                    "not_harvestable": "الثمرة ليست جاهزة للحصاد بعد.", "intention_sealed": "النية مختومة ولا يمكن تعديلها.",
                    "sealed": "النية مختومة ولا يمكن تعديلها.", "already_submitted": "تم تقديم المهمة مسبقًا.",
                    "audio_format_not_supported": "اختر ملفًا صوتيًا بصيغة M4A أو MP4.",
                    "audio_too_short": "التسجيل قصير جدًا.", "audio_too_large": "حجم التسجيل يتجاوز 25 ميغابايت.",
                    "not_found": "المحتوى غير موجود أو ليس متاحًا لحسابك.",
                    "no_match": "لم تتطابق البيانات. تأكّد من البريد الإلكتروني وتاريخ الميلاد المسجّلَين.",
                    "weak_password": "كلمة المرور يجب ألا تقل عن 8 خانات.", "missing": "أدخل البريد وتاريخ الميلاد.",
                    "rate_limited": "محاولات كثيرة. انتظر ثم أعد المحاولة."][code]
                ?? "تعذّر إتمام الطلب. حاول مجددًا. (\(code))"
        case .rows: return "في الملف صفوف تحتاج إلى تصحيح."
        case .invalidResponse: return "تعذّر قراءة استجابة الخادم. حاول مجددًا."
        case .sessionChanged: return "تغيرت جلسة الحساب."
        case .keychain: return "تعذّر حفظ الجلسة بأمان على هذا الجهاز."
        }
    }
}

enum SecureSession {
    static let service = "org.alerteqaa.student.session"
    static var query: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "token"] }
    static func read() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    static func save(_ token: String) throws {
        var q = query
        q[kSecValueData as String] = Data(token.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(q as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let update = SecItemUpdate(query as CFDictionary, [kSecValueData as String: Data(token.utf8)] as CFDictionary)
            guard update == errSecSuccess else { throw APIError.keychain(update) }
        } else if status != errSecSuccess { throw APIError.keychain(status) }
    }
    static func clear() { SecItemDelete(query as CFDictionary) }
}

struct API {
    static let origin = URL(string: "https://alerteqaa.org")!
    static let appVersion = "2.1.0-ios.5"
    var token: String?
    var session: URLSession = .shared
    func request(_ path: String, body: [String: JSON]? = nil) async throws -> JSON {
        try await request(path, method: body == nil ? "GET" : "POST", body: body.map { JSON.object($0) })
    }
    /// Any of the platform's own API routes. Staff call the website's routes with
    /// their app token, so every permission check is the website's own.
    func request(_ path: String, method: String, body: JSON?) async throws -> JSON {
        guard path.hasPrefix("/api/"), let url = URL(string: path, relativeTo: Self.origin)?.absoluteURL,
              url.host == Self.origin.host else { throw APIError.invalidResponse }
        var request = URLRequest(url: url)
        request.timeoutInterval = 45
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("ios-native", forHTTPHeaderField: "X-Platform")
        request.setValue(Self.appVersion, forHTTPHeaderField: "X-App-Version")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.httpMethod = method
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        let (data, response) = try await session.data(for: request)
        return try Self.parse(data, response)
    }
    static func parse(_ data: Data, _ response: URLResponse) throws -> JSON {
        guard let response = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        let payload = try? JSON.decode(data)
        guard (200..<300).contains(response.statusCode) else {
            let code = payload?["error"].text.nonempty ?? "http_\(response.statusCode)"
            if response.statusCode != 401, let message = payload?["message"].text.nonempty ?? (code.containsArabic ? code : nil) {
                throw APIError.explained(code, response.statusCode, message)
            }
            if let rows = payload?["rows"].rows, !rows.isEmpty { throw APIError.rows(code, response.statusCode, rows) }
            throw APIError.server(code, response.statusCode)
        }
        guard let payload else { throw APIError.invalidResponse }
        if payload["degraded"].flag { throw APIError.server("temporarily_unavailable", 503) }
        return payload
    }
    func uploadAudio(lessonID: String, file: URL) async throws -> JSON {
        let bytes = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard bytes >= 512 else { throw APIError.server("audio_too_short", 400) }
        guard bytes <= 25 * 1024 * 1024 else { throw APIError.server("audio_too_large", 400) }
        let audio = try Data(contentsOf: file)
        guard audio.count >= 512 else { throw APIError.server("audio_too_short", 400) }
        guard audio.count <= 25 * 1024 * 1024 else { throw APIError.server("audio_too_large", 400) }
        let boundary = UUID().uuidString
        var data = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"lesson_id\"\r\n\r\n\(lessonID)\r\n--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"answer.m4a\"\r\nContent-Type: audio/mp4\r\n\r\n".utf8)
        data.append(audio)
        data.append(Data("\r\n--\(boundary)--\r\n".utf8))
        var request = URLRequest(url: Self.origin.appendingPathComponent("api/mobile/student"))
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (result, response) = try await session.upload(for: request, from: data)
        return try Self.parse(result, response)
    }
    /// Sends one file as multipart form data to a platform route, reporting byte progress.
    func upload(_ path: String, fields: [String: String], file: URL, filename: String, mime: String,
                progress: (@Sendable (Double) -> Void)? = nil) async throws -> JSON {
        guard path.hasPrefix("/api/"), let url = URL(string: path, relativeTo: Self.origin)?.absoluteURL else { throw APIError.invalidResponse }
        let boundary = "erteqaa-" + UUID().uuidString
        var data = Data()
        for (key, value) in fields.sorted(by: { $0.key < $1.key }) {
            data.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(key)\"\r\n\r\n\(value)\r\n".utf8))
        }
        let safeName = filename.replacingOccurrences(of: "\"", with: "'")
        data.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(safeName)\"\r\nContent-Type: \(mime)\r\n\r\n".utf8))
        data.append(try Data(contentsOf: file))
        data.append(Data("\r\n--\(boundary)--\r\n".utf8))
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("ios-native", forHTTPHeaderField: "X-Platform")
        request.setValue(Self.appVersion, forHTTPHeaderField: "X-App-Version")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (result, response) = try await session.upload(for: request, from: data, delegate: UploadProgress(progress))
        progress?(1)
        return try Self.parse(result, response)
    }
    /// Raw bytes to a platform route (one part of a multipart upload).
    func put(_ path: String, bytes: Data) async throws -> JSON {
        guard path.hasPrefix("/api/"), let url = URL(string: path, relativeTo: Self.origin)?.absoluteURL,
              url.host == Self.origin.host else { throw APIError.invalidResponse }
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.timeoutInterval = 180
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.setValue("ios-native", forHTTPHeaderField: "X-Platform")
        request.setValue(Self.appVersion, forHTTPHeaderField: "X-App-Version")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (result, response) = try await session.upload(for: request, from: bytes)
        return try Self.parse(result, response)
    }
    /// A file the platform serves only to signed-in members (channel media), fetched with the session token.
    func download(_ path: String) async throws -> Data {
        guard path.hasPrefix("/api/"), let url = URL(string: path, relativeTo: Self.origin)?.absoluteURL else { throw APIError.invalidResponse }
        var request = URLRequest(url: url)
        request.timeoutInterval = 120
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw APIError.server("download_failed", (response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        return data
    }
}

/// Reports how much of an upload has left the phone.
private final class UploadProgress: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    let report: (@Sendable (Double) -> Void)?
    init(_ report: (@Sendable (Double) -> Void)?) { self.report = report }
    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard totalBytesExpectedToSend > 0 else { return }
        report?(min(0.99, Double(totalBytesSent) / Double(totalBytesExpectedToSend)))
    }
}

extension String {
    var nonempty: String? { isEmpty ? nil : self }
    var containsArabic: Bool { unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) } }
}
