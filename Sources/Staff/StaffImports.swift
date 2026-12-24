import SwiftUI
import Compression
import UniformTypeIdentifiers

/*
 * The last website-only manager tools, native (StaffAdminUi.kt, StaffBankUi.kt):
 * students and scheduled YouTube lessons from an Excel workbook, bank
 * questions from a Word file, the matn sheet (PDF, topics) and «ساعة فتح
 * الدروس». Excel and Word files are ZIP archives: they are opened here with
 * Apple's Compression framework, and read with the website's own rules.
 */

// MARK: - ZIP (stored and deflated entries)

enum ZipReader {
    struct Failure: Error {}
    private static func u16(_ d: [UInt8], _ i: Int) -> Int { Int(d[i]) | Int(d[i + 1]) << 8 }
    private static func u32(_ d: [UInt8], _ i: Int) -> Int { u16(d, i) | u16(d, i + 2) << 16 }

    /// The entries whose names `want` accepts, by name.
    static func entries(_ data: Data, want: (String) -> Bool) throws -> [String: Data] {
        let d = [UInt8](data)
        guard d.count > 22 else { throw Failure() }
        var end = -1
        var i = d.count - 22
        while i >= max(0, d.count - 65_557) {
            if u32(d, i) == 0x06054b50 { end = i; break }
            i -= 1
        }
        guard end >= 0 else { throw Failure() }
        let count = u16(d, end + 10)
        var p = u32(d, end + 16)
        var out: [String: Data] = [:]
        for _ in 0..<count {
            guard p + 46 <= d.count, u32(d, p) == 0x02014b50 else { throw Failure() }
            let method = u16(d, p + 10), size = u32(d, p + 20), full = u32(d, p + 24)
            let nameLength = u16(d, p + 28), extra = u16(d, p + 30), comment = u16(d, p + 32), local = u32(d, p + 42)
            let name = String(decoding: d[(p + 46)..<(p + 46 + nameLength)], as: UTF8.self)
            p += 46 + nameLength + extra + comment
            guard want(name), local + 30 <= d.count, u32(d, local) == 0x04034b50 else { continue }
            let start = local + 30 + u16(d, local + 26) + u16(d, local + 28)
            guard start + size <= d.count else { throw Failure() }
            let slice = Array(d[start..<(start + size)])
            if method == 0 { out[name] = Data(slice); continue }
            guard method == 8 else { continue }
            var buffer = [UInt8](repeating: 0, count: max(full, 1))
            let written = slice.withUnsafeBufferPointer { src in
                buffer.withUnsafeMutableBufferPointer { dst in
                    compression_decode_buffer(dst.baseAddress!, full, src.baseAddress!, size, nil, COMPRESSION_ZLIB)
                }
            }
            guard written == full else { throw Failure() }
            out[name] = Data(buffer.prefix(written))
        }
        return out
    }
}

// MARK: - XML readers

/// Collects the text of an XML document by element, with the callbacks each reader needs.
private final class XMLWalker: NSObject, XMLParserDelegate {
    var start: (String, [String: String]) -> Void = { _, _ in }
    var text: (String) -> Void = { _ in }
    var end: (String) -> Void = { _ in }
    func run(_ data: Data) { let parser = XMLParser(data: data); parser.delegate = self; parser.parse() }
    private func local(_ name: String) -> String { name.split(separator: ":").last.map(String.init) ?? name }
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) { start(local(name), attributes) }
    func parser(_ parser: XMLParser, foundCharacters string: String) { text(string) }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) { end(local(name)) }
}

enum Xlsx {
    /// Rows of cell text, header first.
    static func read(_ data: Data) throws -> [[String]] {
        let files = try ZipReader.entries(data) { $0 == "xl/sharedStrings.xml" || $0.hasPrefix("xl/worksheets/sheet") }
        guard let sheetName = files.keys.filter({ $0.hasPrefix("xl/worksheets/sheet") }).min(by: { (Int($0.filter(\.isNumber)) ?? 99) < (Int($1.filter(\.isNumber)) ?? 99) }),
              let sheet = files[sheetName] else { throw ZipReader.Failure() }
        return rows(sheet, shared: files["xl/sharedStrings.xml"].map(sharedStrings) ?? [])
    }
    private static func sharedStrings(_ data: Data) -> [String] {
        var out: [String] = [], current = "", inSi = false, inT = false
        let w = XMLWalker()
        w.start = { name, _ in if name == "si" { inSi = true; current = "" } else if name == "t" { inT = inSi } else if name == "rPh" { inT = false } }
        w.text = { if inT { current += $0 } }
        w.end = { name in if name == "t" { inT = false } else if name == "si" { out.append(current); inSi = false } }
        w.run(data)
        return out
    }
    private static func column(_ ref: String) -> Int {
        ref.prefix { $0.isLetter }.uppercased().unicodeScalars.reduce(0) { $0 * 26 + Int($1.value) - 64 } - 1
    }
    private static func rows(_ data: Data, shared: [String]) -> [[String]] {
        var rows: [[String]] = [], row: [Int: String] = [:], col = 0, type = "", value = "", inValue = false
        let w = XMLWalker()
        w.start = { name, attrs in
            switch name {
            case "row": row = [:]
            case "c": col = attrs["r"].map(column) ?? ((row.keys.max() ?? -1) + 1); type = attrs["t"] ?? ""; value = ""
            case "v", "t": inValue = true
            default: break
            }
        }
        w.text = { if inValue { value += $0 } }
        w.end = { name in
            switch name {
            case "v", "t": inValue = false
            case "c":
                let v = value.trimmingCharacters(in: .whitespaces)
                row[col] = (type == "s" ? shared[safe: Int(v) ?? -1] ?? "" : type == "b" ? (v == "1" ? "TRUE" : "FALSE") : value).trimmingCharacters(in: .whitespacesAndNewlines)
            case "row": rows.append((0..<((row.keys.max() ?? -1) + 1)).map { row[$0] ?? "" })
            default: break
            }
        }
        w.run(data)
        return rows
    }
    /// The website's header matching: case, spaces, punctuation and diacritics do not matter.
    static func norm(_ text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespaces).lowercased()
        s = s.replacingOccurrences(of: "[\\u064B-\\u065F\\u0670]", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "[\\s_\\-–—/\\\\()\\[\\]{}:؛،,.]+", with: "", options: .regularExpression)
        return s.replacingOccurrences(of: "أ", with: "ا").replacingOccurrences(of: "إ", with: "ا").replacingOccurrences(of: "آ", with: "ا")
    }
    static func find(_ header: [String], _ aliases: [String]) -> Int {
        let normalized = header.map(norm)
        for alias in aliases { if let i = normalized.firstIndex(of: norm(alias)) { return i } }
        return -1
    }
    /// Dates typed as text stay; Excel serial numbers become YYYY-MM-DD.
    static func ymd(_ text: String) -> String {
        if let serial = Double(text), serial > 59, serial < 80_000 {
            var c = DateComponents(); c.year = 1899; c.month = 12; c.day = 30
            let base = Calendar(identifier: .gregorian).date(from: c) ?? Date()
            return planDayKey(Calendar(identifier: .gregorian).date(byAdding: .day, value: Int(serial), to: base) ?? base)
        }
        func pad(_ s: Substring) -> String { s.count == 1 ? "0" + s : String(s) }
        if let m = text.range(of: #"\d{4}[-/.]\d{1,2}[-/.]\d{1,2}"#, options: .regularExpression) {
            let p = text[m].split(whereSeparator: { "-/.".contains($0) })
            return "\(p[0])-\(pad(p[1]))-\(pad(p[2]))"
        }
        if let m = text.range(of: #"\d{1,2}[-/.]\d{1,2}[-/.]\d{4}"#, options: .regularExpression) {
            let p = text[m].split(whereSeparator: { "-/.".contains($0) })
            return "\(p[2])-\(pad(p[1]))-\(pad(p[0]))"
        }
        return text
    }
}

struct ImportIssue: Identifiable { let row: Int; let message: String; var id: String { "\(row):\(message)" } }

/// A picked file, copied out of its sandbox while access lasts.
func readPicked(_ url: URL) -> Data? {
    let access = url.startAccessingSecurityScopedResource()
    defer { if access { url.stopAccessingSecurityScopedResource() } }
    return try? Data(contentsOf: url)
}

private struct ImportFileCard: View {
    let fileName: String?
    let rows: Int
    let issues: [ImportIssue]
    let missing: [String]
    let hint: String
    var pick: () -> Void
    var body: some View {
        FormGroup(title: "الملف") {
            Text(hint).font(Palette.font(12)).foregroundStyle(Palette.muted)
            OutlineButton(title: fileName ?? "اختر ملف Excel (.xlsx)", icon: "doc.badge.plus", action: pick)
            if fileName != nil {
                if !missing.isEmpty { NoticeLine(text: "أعمدة ناقصة: " + missing.joined(separator: "، "), good: false) }
                else {
                    Text(arabicCount(rows, one: "صف واحد", two: "صفان", few: "صفوف", many: "صفًا") + " جاهزة" + (issues.isEmpty ? " · لا أخطاء" : " · \(issues.count) خطأ"))
                        .font(Palette.font(14, bold: true)).foregroundStyle(issues.isEmpty ? Palette.greenDeep : Palette.danger)
                    ForEach(issues.prefix(12)) { Text("الصف \($0.row): \($0.message)").font(Palette.font(12)).foregroundStyle(Palette.danger) }
                    if issues.count > 12 { Text("و\(issues.count - 12) أخطاء أخرى…").font(Palette.font(12)).foregroundStyle(Palette.muted) }
                }
            }
        }
    }
}

// MARK: - Students from Excel

private let studentColumns: [(String, [String])] = [
    ("full_name", ["الاسم الكامل", "اسم الطالب", "full name", "student name", "name"]),
    ("email", ["البريد الإلكتروني", "البريد الالكتروني", "email", "email address"]),
    ("password", ["كلمة المرور المؤقتة", "كلمة المرور", "temporary password", "password"]),
    ("birth_date", ["تاريخ الميلاد", "birth date", "date of birth"]),
    ("gender", ["الجنس", "gender"]),
    ("country", ["الدولة", "البلد", "country"]),
    ("whatsapp", ["رقم واتساب", "واتساب", "whatsapp", "phone"]),
    ("telegram_id", ["معرف تيليجرام", "تيليجرام", "telegram", "telegram id"]),
    ("referral_source", ["مصدر التعرف", "كيف عرفتنا", "referral source", "referral"]),
    ("track_name", ["اسم المسار", "المسار", "track name", "track"]),
    ("timezone", ["المنطقة الزمنية", "timezone", "time zone"]),
]
private let studentRequired: [(String, String)] = [("full_name", "الاسم الكامل"), ("email", "البريد الإلكتروني"), ("password", "كلمة المرور المؤقتة"),
                                                    ("birth_date", "تاريخ الميلاد"), ("gender", "الجنس"), ("country", "الدولة"), ("whatsapp", "رقم واتساب")]

func parseStudentRows(_ sheet: [[String]]) -> (rows: [JSON], issues: [ImportIssue], missing: [String]) {
    guard let header = sheet.first else { return ([], [], studentRequired.map(\.1)) }
    var columns: [String: Int] = [:]
    for (key, aliases) in studentColumns { columns[key] = Xlsx.find(header, aliases) }
    let missing = studentRequired.filter { (columns[$0.0] ?? -1) < 0 }.map(\.1)
    guard missing.isEmpty else { return ([], [], missing) }
    var rows: [JSON] = [], issues: [ImportIssue] = [], seen = Set<String>()
    for (i, source) in sheet.dropFirst().enumerated() where !source.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
        let row = i + 2
        func cell(_ key: String) -> String { let c = columns[key] ?? -1; return c >= 0 ? (source[safe: c] ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : "" }
        let email = cell("email").lowercased()
        let gender: String = { switch Xlsx.norm(cell("gender")) { case "m", "male", "ذكر", "ولد": return "M"; case "f", "female", "انثى", "انثي", "بنت": return "F"; default: return "" } }()
        let birth = Xlsx.ymd(cell("birth_date"))
        if cell("full_name").count < 3 { issues.append(ImportIssue(row: row, message: "الاسم الكامل مطلوب ولا يقل عن 3 أحرف.")) }
        if email.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) == nil { issues.append(ImportIssue(row: row, message: "البريد الإلكتروني غير صالح.")) }
        if cell("password").count < 6 { issues.append(ImportIssue(row: row, message: "كلمة المرور المؤقتة يجب ألا تقل عن 6 أحرف.")) }
        if birth.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) == nil { issues.append(ImportIssue(row: row, message: "تاريخ الميلاد يجب أن يكون بصيغة YYYY-MM-DD.")) }
        if gender.isEmpty { issues.append(ImportIssue(row: row, message: "الجنس يجب أن يكون ذكر أو أنثى.")) }
        if cell("country").count < 2 { issues.append(ImportIssue(row: row, message: "الدولة مطلوبة.")) }
        if cell("whatsapp").filter(\.isNumber).count < 5 { issues.append(ImportIssue(row: row, message: "رقم واتساب غير صالح.")) }
        if !email.isEmpty && !seen.insert(email).inserted { issues.append(ImportIssue(row: row, message: "البريد الإلكتروني مكرر داخل الملف.")) }
        rows.append(.object(["row": .number(Double(row)), "full_name": .string(cell("full_name")), "email": .string(email), "password": .string(cell("password")),
                             "birth_date": .string(birth), "gender": .string(gender), "country": .string(cell("country")), "whatsapp": .string(cell("whatsapp")),
                             "telegram_id": .string(cell("telegram_id")), "referral_source": .string(cell("referral_source")),
                             "track_name": .string(cell("track_name")), "timezone": .string(cell("timezone").nonempty ?? "Asia/Amman")]))
    }
    return (rows, issues, [])
}

private func serverRowIssue(_ code: String, track: String) -> String {
    switch code {
    case "track_name_required": return "اكتب اسم المسار أو اختر مسارًا افتراضيًا."
    case "unknown_track_name": return "المسار «\(track)» غير موجود ضمن البرنامج والدفعة المحددين."
    case "ambiguous_track_name": return "الاسم «\(track)» يطابق أكثر من مسار."
    case "invalid_email": return "البريد الإلكتروني غير صالح."
    case "duplicate_email_in_file": return "البريد الإلكتروني مكرر داخل الملف."
    case "invalid_timezone": return "المنطقة الزمنية غير صالحة."
    default: return "تعذّر التحقق من بيانات هذا الصف."
    }
}

struct StudentImportScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @StateObject private var students = StaffLoad()
    @State private var program: String?
    @State private var batch: String?
    @State private var track: String?
    @State private var supervisor: String?
    @State private var picking = false
    @State private var fileName: String?
    @State private var rows: [JSON] = []
    @State private var issues: [ImportIssue] = []
    @State private var missing: [String] = []
    @State private var created: [JSON]?
    var body: some View {
        let programs = staff.overview?.managedPrograms ?? []
        let current = programs.first { $0.id == program }
        let batchNeeded = !(current?.batches.isEmpty ?? true)
        let supervisors = students.value["supervisors"].rows.filter { $0["program_id"].text == program }
        FormScreen(title: "استيراد طلاب", subtitle: current?.name, save: rows.isEmpty ? "استيراد الطلاب" : "استيراد \(studentCount(rows.count))",
                   valid: program != nil && (!batchNeeded || batch != nil) && !rows.isEmpty && issues.isEmpty && missing.isEmpty && rows.count <= 100, onSave: save) {
            FormGroup(title: "التسجيل") {
                PickerField(label: "البرنامج", choices: programChoices(programs), value: program) { program = $0; batch = nil; track = nil; supervisor = nil }
                if batchNeeded, let current { PickerField(label: "الدفعة", choices: current.batchChoices, value: batch) { batch = $0; track = nil } }
                if let current, !current.tracksFor(batch).isEmpty {
                    PickerField(label: "المسار الافتراضي", choices: [Choice(id: nil, name: "من عمود «اسم المسار»")] + current.trackChoices(batch), value: track) { track = $0 }
                }
                PickerField(label: "المشرف (اختياري)", choices: [Choice(id: nil, name: "بدون مشرف الآن")] + supervisors.map { Choice(id: $0.id, name: $0["full_name"].text) }, value: supervisor) { supervisor = $0 }
            }
            ImportFileCard(fileName: fileName, rows: rows.count, issues: issues, missing: missing,
                           hint: "الأعمدة: الاسم الكامل، البريد الإلكتروني، كلمة المرور المؤقتة، تاريخ الميلاد، الجنس، الدولة، رقم واتساب (ومعها اختياريًا: تيليجرام، مصدر التعرف، اسم المسار). حتى 100 طالب في المرة.") { picking = true }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [UTType(filenameExtension: "xlsx") ?? .data]) { result in
            guard case .success(let url) = result, let data = readPicked(url) else { return }
            fileName = url.lastPathComponent
            do {
                let result = parseStudentRows(try Xlsx.read(data))
                rows = result.rows; issues = result.issues; missing = result.missing
            }
            catch { rows = []; issues = []; missing = []; staff.notify("اختر ملف Excel بصيغة ‎.xlsx.") }
        }
        .task { await students.load("/api/staff-app?view=students", staff); if program == nil, programs.count == 1 { program = programs[0].id } }
        .alert("أُضيف \(studentCount(created?.count ?? 0))", isPresented: Binding(get: { created != nil }, set: { if !$0 { created = nil; dismiss() } })) {
            Button("تم") { created = nil; dismiss() }
        } message: { Text((created ?? []).prefix(8).map { "\($0["full_name"].text): \($0["academic_number"].text)" }.joined(separator: "\n")) }
    }
    private func save() {
        let body: [String: JSON] = ["program_id": .string(program ?? ""), "batch_id": batch.map { .string($0) } ?? .null, "track_id": track.map { .string($0) } ?? .null,
                                    "supervisor_id": supervisor.map { .string($0) } ?? .null, "rows": .array(rows)]
        Task {
            guard !staff.busy else { return }
            staff.busy = true
            defer { staff.busy = false }
            do {
                let result = try await staff.send("/api/students/bulk-import", "POST", body)
                staff.invalidate("students", "overview", "progress"); staff.changed()
                created = result["students"].rows
            } catch let APIError.rows(code, _, bad) {
                // The server names each wrong row: show them beside the file's own checks.
                issues = bad.map { r in
                    let track = rows.first { $0["row"].int == r["row"].int }?["track_name"].text ?? ""
                    let message = code == "emails_already_registered" ? "البريد \(r["email"].text) مسجّل مسبقًا." : serverRowIssue(r["message"].text, track: track)
                    return ImportIssue(row: r["row"].int, message: message)
                }
                staff.notify(staffMessage(APIError.server(code, 400)))
            } catch {
                staff.notify(staffMessage(error))
            }
        }
    }
}

// MARK: - YouTube lessons from Excel, scheduled

struct YoutubeImportScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var program: String?
    @State private var batch: String?
    @State private var general = false
    @State private var track: String?
    @State private var matn: String?
    @State private var start = Date()
    @State private var days: Set<Int> = [0, 1, 2, 3, 4]
    @State private var perDay = "1"
    @State private var openTime = "06:00"
    @State private var holidays: [String] = []
    @State private var holiday = Date()
    @State private var picking = false
    @State private var fileName: String?
    @State private var rows: [JSON] = []
    @State private var issues: [ImportIssue] = []
    @State private var missing: [String] = []
    private let weekdays = [(0, "الأحد"), (1, "الاثنين"), (2, "الثلاثاء"), (3, "الأربعاء"), (4, "الخميس"), (5, "الجمعة"), (6, "السبت")]
    var body: some View {
        let programs = staff.overview?.managedPrograms ?? []
        let current = programs.first { $0.id == program }
        let valid = program != nil && (batch != nil || general) && !rows.isEmpty && issues.isEmpty && missing.isEmpty && !days.isEmpty
            && openTime.range(of: #"^\d{2}:\d{2}$"#, options: .regularExpression) != nil
        FormScreen(title: "دروس يوتيوب من Excel", subtitle: current?.name, save: rows.isEmpty ? "إنشاء الدروس وجدولتها" : "إنشاء \(lessonCount(rows.count)) وجدولتها", valid: valid, onSave: save) {
            FormGroup(title: "لمن") {
                PickerField(label: "البرنامج", choices: programChoices(programs), value: program) { program = $0; batch = nil; track = nil; matn = nil }
                if let current {
                    PickerField(label: "الدفعة", choices: [Choice(id: nil, name: "لجميع الدفعات")] + current.batchChoices, value: batch) { batch = $0; track = nil; general = false }
                    if batch == nil { ToggleRow(title: "دروس عامة لكل الدفعات", subtitle: "أؤكد أنها لجميع دفعات البرنامج", isOn: general) { general = $0 } }
                    if !current.tracksFor(batch).isEmpty {
                        PickerField(label: "المسار (اختياري)", choices: [Choice(id: nil, name: "كل المسارات")] + current.trackChoices(batch), value: track) { track = $0 }
                    }
                    if !current.matns.isEmpty {
                        PickerField(label: "المتن (اختياري)", choices: [Choice(id: nil, name: "بلا متن")] + current.matnChoices, value: matn) { matn = $0 }
                    }
                }
            }
            FormGroup(title: "الجدولة") {
                DatePicker("تاريخ البدء", selection: $start, displayedComponents: .date).environment(\.timeZone, staffZone)
                Text("أيام الدراسة").font(Palette.font(12, bold: true)).foregroundStyle(Palette.muted)
                FlowLayout {
                    ForEach(weekdays, id: \.0) { day in
                        StaffChip(title: day.1, selected: days.contains(day.0)) { if days.contains(day.0) { days.remove(day.0) } else { days.insert(day.0) } }
                    }
                }
                HStack(spacing: 8) {
                    FormField(text: $perDay, label: "دروس في اليوم", keyboard: .numberPad)
                    FormField(text: $openTime, label: "ساعة الفتح", keyboard: .numbersAndPunctuation, hint: "مثل 06:00")
                }
                HStack {
                    DatePicker("إجازة", selection: $holiday, displayedComponents: .date).environment(\.timeZone, staffZone)
                    Button("إضافة") { let d = planDayKey(holiday); if !holidays.contains(d) { holidays.append(d) } }.font(Palette.font(14, bold: true))
                }
                if !holidays.isEmpty {
                    ChipFlow(options: holidays.map { ($0, "✕ " + $0) }, selected: "") { d in holidays.removeAll { $0 == d } }
                }
            }
            ImportFileCard(fileName: fileName, rows: rows.count, issues: issues, missing: missing,
                           hint: "عمودان: «اسم الدرس» و«رابط يوتيوب». تُفتح الدروس بالترتيب على الأيام المختارة.") { picking = true }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [UTType(filenameExtension: "xlsx") ?? .data]) { result in
            guard case .success(let url) = result, let data = readPicked(url) else { return }
            fileName = url.lastPathComponent
            do { parse(try Xlsx.read(data)) } catch { rows = []; staff.notify("اختر ملف Excel بصيغة ‎.xlsx.") }
        }
        .onAppear { if program == nil, programs.count == 1 { program = programs[0].id } }
    }
    private func parse(_ sheet: [[String]]) {
        rows = []; issues = []; missing = []
        guard let header = sheet.first else { missing = ["اسم الدرس", "رابط يوتيوب"]; return }
        let title = Xlsx.find(header, ["اسم الدرس", "عنوان الدرس", "lesson name", "lesson title", "title"])
        let url = Xlsx.find(header, ["رابط يوتيوب", "رابط الفيديو", "youtube url", "video url", "url"])
        if title < 0 { missing.append("اسم الدرس") }
        if url < 0 { missing.append("رابط يوتيوب") }
        guard missing.isEmpty else { return }
        for (i, source) in sheet.dropFirst().enumerated() {
            let t = (source[safe: title] ?? "").trimmingCharacters(in: .whitespacesAndNewlines), u = (source[safe: url] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty && u.isEmpty { continue }
            if t.count < 2 { issues.append(ImportIssue(row: i + 2, message: "اسم الدرس مطلوب.")) }
            if youtubeID(u) == nil { issues.append(ImportIssue(row: i + 2, message: "رابط يوتيوب غير صالح.")) }
            rows.append(.object(["row": .number(Double(i + 2)), "title": .string(t), "video_url": .string(u)]))
        }
    }
    private func save() {
        let body: [String: JSON] = ["program_id": .string(program ?? ""), "batch_id": batch.map { .string($0) } ?? .null, "confirm_general_scope": .bool(general),
                                    "track_id": track.map { .string($0) } ?? .null, "matn_id": matn.map { .string($0) } ?? .null, "rows": .array(rows),
                                    "schedule": .object(["start_date": .string(planDayKey(start)), "working_days": .array(days.sorted().map { .number(Double($0)) }),
                                                         "lessons_per_day": .number(Double(Int(perDay) ?? 1)), "open_time": .string(openTime),
                                                         "holidays": .array(holidays.sorted().map { .string($0) })])]
        staff.run("أُنشئت الدروس وجُدولت", then: { staff.invalidate("lessons", "overview", "attendance"); staff.changed(); dismiss() }) {
            try await staff.send("/api/lessons/bulk-youtube", "POST", body)
        }
    }
}

// MARK: - Bank questions from Word

struct ParsedBankQuestion: Identifiable { let index: Int, text: String, difficulty: String, options: [String], correct: Int; var id: Int { index } }
struct BankParseError: Identifiable { let index: Int, excerpt: String, reason: String; var id: Int { index } }

enum WordQuestions {
    /// Paragraph lines of a .docx (word/document.xml) or a .txt file.
    static func lines(_ data: Data, name: String) throws -> [String] {
        let lower = name.lowercased()
        if lower.hasSuffix(".txt") { return String(decoding: data, as: UTF8.self).components(separatedBy: CharacterSet.newlines) }
        guard let xml = try ZipReader.entries(data, want: { $0 == "word/document.xml" })["word/document.xml"] else { throw ZipReader.Failure() }
        var out: [String] = [], para = "", inPara = false, inText = false, skip = 0
        let w = XMLWalker()
        w.start = { name, _ in
            switch name {
            case "p": inPara = true; para = ""
            case "t": inText = skip == 0
            case "br", "cr": if inPara { para += "\n" }
            case "tab": if inPara { para += " " }
            case "delText", "instrText": skip += 1
            default: break
            }
        }
        w.text = { if inText && inPara { para += $0 } }
        w.end = { name in
            switch name {
            case "t": inText = false
            case "delText", "instrText": skip -= 1
            case "p": out += para.components(separatedBy: "\n"); inPara = false
            default: break
            }
        }
        w.run(xml)
        return out
    }
    static func normalize(_ raw: String) -> String {
        raw.replacingOccurrences(of: "[\\u200B-\\u200F\\u202A-\\u202E\\u2060\\u2066-\\u2069\\uFEFF]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\u{00A0}", with: " ").trimmingCharacters(in: .whitespaces)
    }
    private static let levels: [String: String] = ["سهل": "EASY", "سهلة": "EASY", "easy": "EASY", "متوسط": "MEDIUM", "متوسطة": "MEDIUM", "وسط": "MEDIUM",
                                                    "medium": "MEDIUM", "صعب": "HARD", "صعبة": "HARD", "hard": "HARD"]
    private static func difficulty(_ line: String) -> String? {
        levels[line.replacingOccurrences(of: "[.:۔。]+$", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces).lowercased()]
    }
    /// An option ends with «.» (or «*» for the right one).
    private static func option(_ line: String) -> (String, Bool)? {
        var chars = Array(line), star = false, period = false
        while let last = chars.last {
            if "*٭＊".contains(last) { star = true; chars.removeLast() }
            else if ".۔。".contains(last) { period = true; chars.removeLast() }
            else if last == " " || last == "\t" { chars.removeLast() }
            else { break }
        }
        let text = String(chars).trimmingCharacters(in: .whitespaces)
        return (star || period) && !text.isEmpty ? (text, star) : nil
    }
    /// The website's parser: question, difficulty, then options ending with «.» and the right one with «*».
    static func parse(_ raw: [String]) -> ([ParsedBankQuestion], [BankParseError]) {
        var blocks: [[String]] = [], current: [String]? = nil
        for line in raw.map(normalize) {
            if line.isEmpty { if let c = current { blocks.append(c) }; current = nil } else { current = (current ?? []) + [line] }
        }
        if let c = current { blocks.append(c) }
        var questions: [ParsedBankQuestion] = [], errors: [BankParseError] = []
        for (bi, b) in blocks.enumerated() {
            let index = bi + 1, excerpt = b[0].count > 60 ? String(b[0].prefix(60)) + "…" : b[0]
            guard b.count >= 4 else { errors.append(BankParseError(index: index, excerpt: excerpt, reason: "السؤال ناقص (\(b.count) أسطر فقط) — المطلوب: سطر للسؤال، سطر للصعوبة، وخياران على الأقل.")); continue }
            guard let level = difficulty(b[1]) else { errors.append(BankParseError(index: index, excerpt: excerpt, reason: "الصعوبة غير معروفة: «\(b[1])» — اكتب: سهل أو متوسط أو صعب.")); continue }
            var options: [String] = [], correct = -1, stars = 0, broken: String?
            for line in b[2...] {
                guard let parsed = option(line) else { broken = line; break }
                if parsed.1 { stars += 1; correct = options.count }
                options.append(parsed.0)
            }
            if let broken { errors.append(BankParseError(index: index, excerpt: excerpt, reason: "الخيار «\(broken)» لا ينتهي بنقطة (.) — كل خيار يجب أن ينتهي بنقطة، والصحيح بنجمة (*).")); continue }
            if stars == 0 { errors.append(BankParseError(index: index, excerpt: excerpt, reason: "لا توجد إجابة صحيحة — ضع نجمة (*) في نهاية الخيار الصحيح.")); continue }
            if stars > 1 { errors.append(BankParseError(index: index, excerpt: excerpt, reason: "هناك \(stars) خيارات منتهية بنجمة — يجب أن تكون الإجابة الصحيحة واحدة فقط.")); continue }
            questions.append(ParsedBankQuestion(index: index, text: b[0], difficulty: level, options: options, correct: correct))
        }
        return (questions, errors)
    }
    static func tfValue(_ option: String) -> String? {
        switch normalize(option).lowercased() {
        case "صح", "صحيح", "صواب", "نعم", "true": return "true"
        case "خطأ", "خاطئ", "خطا", "غلط", "لا", "false": return "false"
        default: return nil
        }
    }
}

struct BankImportScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var program: String?
    @State private var matn: String?
    @State private var section: String?
    @State private var type = "MCQ"
    @State private var picking = false
    @State private var fileName: String?
    @State private var parsed: ([ParsedBankQuestion], [BankParseError])?
    @State private var readError: String?
    var body: some View {
        let programs = staff.overview?.managedPrograms ?? []
        let current = programs.first { $0.id == program }
        let questions = parsed?.0 ?? [], bad = parsed?.1 ?? []
        let tfBad = type == "TRUE_FALSE" ? questions.filter { $0.options.count != 2 || WordQuestions.tfValue($0.options[$0.correct]) == nil }.map(\.index) : []
        FormScreen(title: "أسئلة من ملف Word", subtitle: current?.name, save: questions.isEmpty ? "إضافة الأسئلة للبنك" : "إضافة \(arabicCount(questions.count, one: "سؤال", two: "سؤالين", few: "أسئلة", many: "سؤالًا")) للبنك",
                   valid: program != nil && !questions.isEmpty && tfBad.isEmpty, onSave: save) {
            FormGroup(title: "إلى أين") {
                PickerField(label: "البرنامج", choices: programChoices(programs), value: program) { program = $0; matn = nil; section = nil }
                if let current, !current.matns.isEmpty {
                    PickerField(label: "المتن", choices: [Choice(id: nil, name: "بلا متن")] + current.matnChoices, value: matn) { matn = $0; section = nil }
                    let sections = current.matn(matn)?["sections"].rows ?? []
                    if !sections.isEmpty {
                        PickerField(label: "الموضوع", choices: [Choice(id: nil, name: "بلا موضوع")] + sections.map { Choice(id: $0.id, name: $0["name"].text) }, value: section) { section = $0 }
                    }
                }
                ChipFlow(options: [("MCQ", "اختيار من متعدد"), ("TRUE_FALSE", "صح أو خطأ")], selected: type) { type = $0 }
            }
            FormGroup(title: "الملف") {
                Text("السطر الأول: نص السؤال. السطر الثاني: سهل أو متوسط أو صعب. ثم الخيارات: كل خيار ينتهي بنقطة (.)، والصحيح بنجمة (*). سطر فارغ بين كل سؤال وآخر.")
                    .font(Palette.font(12)).foregroundStyle(Palette.muted)
                OutlineButton(title: fileName ?? "اختر ملف Word (docx) أو نصًا (txt)", icon: "doc.badge.plus") { picking = true }
                if let readError { NoticeLine(text: readError, good: false) }
                if parsed != nil {
                    Text(arabicCount(questions.count, one: "سؤال واحد صحيح", two: "سؤالان صحيحان", few: "أسئلة صحيحة", many: "سؤالًا صحيحًا") + (bad.isEmpty ? "" : " · \(bad.count) بها خطأ وتُتخطّى"))
                        .font(Palette.font(14, bold: true)).foregroundStyle(bad.isEmpty ? Palette.greenDeep : Palette.amber)
                    if !tfBad.isEmpty { NoticeLine(text: "أسئلة صح/خطأ يجب أن يكون لها خياران: صح وخطأ (\(tfBad.map(String.init).joined(separator: "، ")))", good: false) }
                    ForEach(bad.prefix(10)) { Text("السؤال \($0.index) («\($0.excerpt)»): \($0.reason)").font(Palette.font(12)).foregroundStyle(Palette.danger) }
                    ForEach(questions.prefix(3)) { q in Text("• \(q.text) — \(q.options[safe: q.correct] ?? "")").font(Palette.font(12)).foregroundStyle(Palette.ink).lineLimit(2) }
                }
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [UTType(filenameExtension: "docx") ?? .data, .plainText]) { result in
            guard case .success(let url) = result, let data = readPicked(url) else { return }
            fileName = url.lastPathComponent; readError = nil
            if url.pathExtension.lowercased() == "doc" { parsed = nil; readError = "هذا ملف Word قديم (doc.) — احفظه بصيغة docx ثم أعد اختياره."; return }
            do {
                parsed = WordQuestions.parse(try WordQuestions.lines(data, name: url.lastPathComponent))
                if parsed?.0.isEmpty == true && parsed?.1.isEmpty == true { readError = "الملف فارغ — لم يُعثر على أي سؤال." }
            } catch { parsed = nil; readError = "تعذرت قراءة الملف — تأكد أنه ملف Word (docx) سليم." }
        }
        .onAppear { if program == nil, programs.count == 1 { program = programs[0].id } }
    }
    private func save() {
        let questions = parsed?.0 ?? []
        let list: [JSON] = questions.map { q in .object(["text": .string(q.text), "difficulty": .string(q.difficulty), "options": .array(q.options.map { .string($0) }), "correct": .number(Double(q.correct))]) }
        staff.run("أُضيفت الأسئلة إلى البنك", then: { staff.invalidate("questions"); staff.changed(); dismiss() }) {
            try await staff.send("/api/questions/bulk", "POST", ["program_id": .string(program ?? ""), "matn_id": matn.map { .string($0) } ?? .null,
                                                                 "matn_section_id": section.map { .string($0) } ?? .null, "type": .string(type), "questions": .array(list)])
        }
    }
}

// MARK: - The matn sheet and the lessons' opening hour

/// A matn's name and PDF, and its topics renamed or deleted (opened from the program page).
struct MatnSheet: View {
    let matn: JSON
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var pdf: String?
    @State private var renaming: JSON?
    @State private var newName = ""
    @State private var deleting: JSON?
    var body: some View {
        NavigationStack {
            Form {
                Section("المتن") {
                    TextField("الاسم", text: $name)
                    UploadField(label: "ملف المتن (PDF)", key: pdf, kind: "pdf", types: [.pdf], icon: "doc.richtext") { pdf = $0 }
                    StaffButton(title: "حفظ المتن", busy: staff.busy, enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty) {
                        staff.run("حُفظ المتن", then: { staff.invalidate("overview"); staff.changed() }) {
                            try await staff.send("/api/matns", "PATCH", ["id": .string(matn.id), "name": .string(name.trimmingCharacters(in: .whitespaces)), "pdf_key": pdf.map { .string($0) } ?? .null])
                        }
                    }.listRowBackground(Color.clear)
                }
                Section("الموضوعات (\(matn["sections"].rows.count))") {
                    if matn["sections"].rows.isEmpty { Text("لا موضوعات. أضفها من «قسم +».").foregroundStyle(Palette.muted) }
                    ForEach(matn["sections"].rows) { s in
                        HStack {
                            Text(s["name"].text)
                            Spacer()
                            Button { newName = s["name"].text; renaming = s } label: { Image(systemName: "pencil") }.buttonStyle(.borderless).accessibilityLabel("إعادة التسمية")
                            Button(role: .destructive) { deleting = s } label: { Image(systemName: "trash") }.buttonStyle(.borderless).accessibilityLabel("حذف")
                        }
                    }
                }
            }
            .font(Palette.font(15)).scrollContentBackground(.hidden).background(Palette.canvas)
            .navigationTitle(matn["name"].text).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } } }
        }
        .onAppear { name = matn["name"].text; pdf = matn["pdf_key"].text.nonempty }
        .alert("إعادة تسمية الموضوع", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("الاسم", text: $newName)
            Button("حفظ") {
                guard let s = renaming else { return }
                staff.run("حُفظ الاسم", then: { staff.invalidate("overview"); staff.changed() }) {
                    try await staff.send("/api/matn-sections", "PATCH", ["id": .string(s.id), "name": .string(newName.trimmingCharacters(in: .whitespaces))])
                }
            }
            Button("إلغاء", role: .cancel) {}
        }
        .confirmationDialog("حذف «\(deleting?["name"].text ?? "")»؟", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("حذف الموضوع", role: .destructive) {
                guard let s = deleting else { return }
                staff.run("حُذف الموضوع", then: { staff.invalidate("overview"); staff.changed() }) { try await staff.send(apiQuery("/api/matn-sections", ["id": s.id]), "DELETE") }
            }
        } message: { Text("لا يُحذف موضوع مرتبطة به أسئلة.") }
    }
}

/// «ضبط ساعة فتح جميع الدروس»: every lesson opens at this hour (Jordan time), dates unchanged.
struct LessonOpenTimeScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var time = "06:00"
    var body: some View {
        FormScreen(title: "ساعة فتح الدروس", save: "ضبط الساعة", valid: time.range(of: #"^([01]\d|2[0-3]):[0-5]\d$"#, options: .regularExpression) != nil, onSave: save) {
            FormGroup(title: "الساعة") {
                FormField(text: $time, label: "ساعة الفتح", keyboard: .numbersAndPunctuation, hint: "بصيغة 24 ساعة، مثل 06:00")
                Text("تُضبط ساعة فتح كل الدروس على هذه الساعة بالضبط (بتوقيت الأردن)، ويبقى تاريخ كل درس كما هو.").font(Palette.font(12)).foregroundStyle(Palette.muted)
            }
        }
    }
    private func save() {
        staff.run(nil, then: { staff.invalidate("lessons", "overview"); staff.changed(); dismiss() }) {
            let result = try await staff.send("/api/lessons/set-open-time", "POST", ["time": .string(time.trimmingCharacters(in: .whitespaces))])
            staff.notify("ضُبطت ساعة فتح \(lessonCount(result["count"].int))")
        }
    }
}
