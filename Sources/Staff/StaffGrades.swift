import SwiftUI
import UIKit

/*
 * «حاسبة العلامات», field for field the website's calculator (StaffGradesUi.kt):
 * a scale of any criteria (eight kinds, labels and weights, attempt policy,
 * exercise mode, a chosen quiz), a batch or track, all subjects or chosen
 * matns; then the marks with manual criteria filled in on the phone, the
 * passing sheet as a PDF (the website's own renderer) or CSV, and the academic
 * exclusion of those below the mark with a recovery quiz (and undoing it).
 */

private struct CriterionType { let type: String, label: String, hint: String, icon: String }
private let criterionTypes: [CriterionType] = [
    CriterionType(type: "QUIZ", label: "اختبار محدد", hint: "أفضل أو أحدث محاولة في اختبار تختاره", icon: "checkmark.seal"),
    CriterionType(type: "LESSONS", label: "إنجاز الدروس", hint: "المنجز من دروس نطاق الطالب المتاحة", icon: "book"),
    CriterionType(type: "EXERCISES", label: "إنجاز التمارين", hint: "تمارين الدروس: بنسبة إنجازها أو بمتوسط علاماتها", icon: "checklist"),
    CriterionType(type: "QUIZ_AVERAGE", label: "متوسط الاختبارات", hint: "متوسط اختبارات النطاق مع احتساب غير المؤدى صفرًا", icon: "gauge"),
    CriterionType(type: "ON_TIME", label: "الالتزام بالموعد", hint: "الدروس المنجزة في يوم فتحها", icon: "calendar.badge.checkmark"),
    CriterionType(type: "VOICE", label: "الإجابات الصوتية", hint: "المسلّم من التكليفات الصوتية المطلوبة", icon: "mic"),
    CriterionType(type: "TASKS", label: "المهام المعتمدة", hint: "المهام التي اعتمدتها الإدارة", icon: "checkmark.circle"),
    CriterionType(type: "MANUAL", label: "تقييم يدوي", hint: "مشاركة أو شفهي أو أي معيار تقدّره بنفسك", icon: "slider.horizontal.3"),
]
private func typeOf(_ type: String) -> CriterionType { criterionTypes.first { $0.type == type } ?? criterionTypes[1] }

struct CriterionDraft: Identifiable, Equatable {
    let id: String
    var type: String
    var label: String
    var weight: String
    var quizID: String? = nil
    var policy = "BEST"
    var mode = "COMPLETION"
    var json: JSON {
        var o: [String: JSON] = ["id": .string(id), "type": .string(type), "label": .string(label.trimmingCharacters(in: .whitespaces).nonempty ?? typeOf(type).label),
                                 "weight": .number(Double(Int(weight) ?? 0))]
        if type == "QUIZ" { o["quizId"] = quizID.map { .string($0) } ?? .null }
        if type == "QUIZ" || type == "QUIZ_AVERAGE" || (type == "EXERCISES" && mode == "SCORE") { o["attemptPolicy"] = .string(policy) }
        if type == "EXERCISES" { o["exerciseMode"] = .string(mode) }
        return .object(o)
    }
}

private func round2(_ v: Double) -> Double { (v * 100).rounded() / 100 }
private func mark(_ v: Double) -> String { v.rounded() == v ? String(Int(v)) : String(format: "%.2f", v).replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression) }
func gradeName(_ score: Double) -> String { score >= 90 ? "ممتاز" : score >= 80 ? "جيد جدًا" : score >= 70 ? "جيد" : score >= 60 ? "مقبول" : "دون حد الاجتياز" }

/// One student's row after the manual marks are applied (the website's calculateWeightedGrade).
struct GradeRow: Identifiable {
    let raw: JSON
    let scores: [Double?]
    let points: [Double?]
    let applicable: Double
    let final: Double
    let passed: Bool
    var id: String { raw.id }
    var name: String { raw["fullName"].text }
    var excluded: Bool { raw["excluded"].flag }
}

struct GradeCalculatorScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var setup = StaffLoad()
    @State private var program: String?
    @State private var scopeType = "batch"
    @State private var scopeID: String?
    @State private var matnIDs: Set<String> = []
    @State private var criteria: [CriterionDraft] = [
        CriterionDraft(id: "lessons", type: "LESSONS", label: "إنجاز الدروس", weight: "30"),
        CriterionDraft(id: "exercises", type: "EXERCISES", label: "إنجاز التمارين", weight: "20"),
        CriterionDraft(id: "quizzes", type: "QUIZ_AVERAGE", label: "متوسط الاختبارات", weight: "40"),
        CriterionDraft(id: "attendance", type: "ON_TIME", label: "الالتزام بالموعد", weight: "10"),
    ]
    @State private var passMark = "60"
    @State private var report: JSON = .null
    @State private var manual: [String: String] = [:]
    @State private var search = ""
    @State private var adding = false
    @State private var excluding = false
    @State private var restoring: GradeRow?
    @State private var csv: URL?

    var body: some View {
        let programs = staff.overview?.managedPrograms ?? []
        let current = programs.first { $0.id == program }
        let total = criteria.reduce(0) { $0 + (Int($1.weight) ?? 0) }
        let quizzes = scopedQuizzes(current)
        let rows = gradeRows()
        let passing = rows.filter { $0.passed && !$0.excluded && $0.applicable > 0 }
        let failing = rows.filter { !$0.passed && !$0.excluded && $0.applicable > 0 }
        let quizMissing = criteria.contains { $0.type == "QUIZ" && $0.quizID == nil }
        VStack(spacing: 0) {
            DetailHeader(title: "حاسبة العلامات", subtitle: current?.name)
            StaffScroll(eager: true) {
                FormGroup(title: "النطاق") {
                    PickerField(label: "البرنامج", choices: programChoices(programs), value: program) { program = $0; scopeID = nil; matnIDs = []; report = .null }
                    ChipFlow(options: [("batch", "دفعة"), ("track", "مسار")], selected: scopeType) { scopeType = $0; scopeID = nil; report = .null }
                    if let current {
                        let options = scopeChoices(current)
                        PickerField(label: scopeType == "batch" ? "الدفعة" : "المسار", choices: options, value: scopeID) { scopeID = $0; report = .null }
                        if !current.matns.isEmpty {
                            Text("المادة / المتون (فارغ = جميع المواد)").font(Palette.font(12, bold: true)).foregroundStyle(Palette.muted)
                            ChipFlow(options: matnOptions(current), selected: "") { id in
                                if matnIDs.contains(id) { matnIDs.remove(id) } else { matnIDs.insert(id) }
                                report = .null
                            }
                        }
                    }
                }
                FormGroup(title: "ميزان التقييم") {
                    HStack {
                        Text("\(criteria.count) معايير").font(Palette.font(12)).foregroundStyle(Palette.muted)
                        Spacer()
                        Pill(text: "المجموع \(percent(total))", color: total == 100 ? Palette.greenDeep : Palette.danger)
                    }
                    ForEach($criteria) { $c in
                        CriterionCard(criterion: $c, quizzes: quizzes) { criteria.removeAll { $0.id == c.id } }
                    }
                    OutlineButton(title: "إضافة معيار", icon: "plus") { adding = true }
                    FormField(text: $passMark, label: "علامة الاجتياز ٪", keyboard: .numberPad)
                    if quizMissing { Text("اختر الاختبار لكل معيار «اختبار محدد».").font(Palette.font(12)).foregroundStyle(Palette.amber) }
                    StaffButton(title: "احسب العلامات", icon: "function", busy: staff.busy, enabled: scopeID != nil && total == 100 && !quizMissing && !criteria.isEmpty) { calculate() }
                        .accessibilityIdentifier("grades.calculate")
                }
                if report.exists {
                    ToolHero(headline: "\(passing.count) مجتازًا من \(rows.count)", detail: report["rule"].text, icon: "function",
                             stats: summaryStats(rows: rows, failing: failing.count))
                    HStack(spacing: 8) {
                        OutlineButton(title: "كشف PDF", icon: "doc.richtext") { printSheet(passing: passing, total: rows.count) }.disabled(passing.isEmpty)
                        if let csv {
                            ShareLink(item: csv) {
                                Label("مشاركة CSV", systemImage: "square.and.arrow.up").font(Palette.font(15, bold: true)).foregroundStyle(Palette.brand)
                                    .frame(maxWidth: .infinity, minHeight: 48).overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.brand.opacity(0.35)))
                            }
                        } else {
                            OutlineButton(title: "ملف CSV", icon: "tablecells") { csv = writeCSV(passing) }.disabled(passing.isEmpty)
                        }
                    }
                    if !failing.isEmpty {
                        StaffButton(title: "إقصاء غير المجتازين (\(failing.count))", icon: "person.crop.circle.badge.xmark", tone: Palette.danger) { excluding = true }
                    }
                    if report["criteria"].rows.contains(where: { $0["type"].text == "MANUAL" }) {
                        Text("أدخل علامة كل معيار يدوي من بطاقة الطالب؛ تُحسب النتيجة فورًا.").font(Palette.font(12)).foregroundStyle(Palette.muted)
                    }
                    SearchField(text: $search, prompt: "ابحث بالاسم أو البريد أو الرقم الأكاديمي…").padding(.horizontal, -16)
                    let shown = rows.filter { matchesSearch(search, $0.name, $0.raw["email"].text, $0.raw["academicNumber"].text) }
                    if shown.isEmpty { StaffEmpty(title: "لا طلاب", subtitle: "لا أحد في هذا النطاق، أو لا نتيجة لبحثك.", icon: "person.3") }
                    LazyVStack(spacing: 10) {
                        ForEach(shown) { g in
                            GradeStudentCard(rank: (rows.firstIndex { $0.id == g.id } ?? 0) + 1, row: g, criteria: report["criteria"].rows, manual: $manual) { restoring = g }
                        }
                    }
                }
            }
        }
        .task { await setup.load("/api/mobile/staff-tools?view=grade_setup", staff); if program == nil { program = programs.first?.id } }
        // Any change of the scale makes the shown marks stale.
        .onChange(of: criteria) { _, _ in if report.exists { report = .null } }
        .onChange(of: passMark) { _, _ in if report.exists { report = .null } }
        .onChange(of: manual) { _, _ in csv = nil }
        .sheet(isPresented: $adding) { CriterionTypeSheet { t in
            adding = false
            criteria.append(CriterionDraft(id: "criterion_\(Int(Date().timeIntervalSince1970 * 1000))", type: t.type, label: t.label, weight: "0",
                                           quizID: t.type == "QUIZ" ? quizzes.first?.id : nil))
            report = .null
        }.presentationDetents([.medium, .large]) }
        .sheet(isPresented: $excluding) {
            ExclusionSheet(report: report, failing: failing, manual: manual, programID: program ?? "", scopeType: scopeType, scopeID: scopeID ?? "",
                           trackBatch: current?.track(scopeType == "track" ? scopeID : nil)?["batch_id"].text.nonempty, quizzes: quizzes,
                           available: availability(program)) { ids, title in
                var students = report["students"].rows
                for i in students.indices where ids.contains(students[i].id) { students[i] = students[i].setting("excluded", .bool(true)).setting("recoveryQuizTitle", .string(title)) }
                report = report.setting("students", .array(students))
                excluding = false
            }.environmentObject(staff).presentationDetents([.large])
        }
        .confirmationDialog("إلغاء إقصاء \(restoring?.name ?? "")؟", isPresented: Binding(get: { restoring != nil }, set: { if !$0 { restoring = nil } }), titleVisibility: .visible) {
            Button("إلغاء الإقصاء") {
                guard let g = restoring else { return }
                staff.run("عاد حساب \(greetingName(g.name) ?? "")") {
                    try await staff.send("/api/grade-exclusions", "PATCH", ["id": g.raw["exclusionId"]])
                    var students = report["students"].rows
                    for i in students.indices where students[i].id == g.id { students[i] = students[i].setting("excluded", .bool(false)).setting("exclusionId", .null) }
                    report = report.setting("students", .array(students))
                }
            }
        }
    }

    // MARK: Data

    private func scopeChoices(_ current: StaffProgram) -> [Choice] {
        if scopeType == "batch" { return current.batchChoices }
        return current.tracks.map { t in
            let batchName = current.batch(t["batch_id"].text)?["name"].text ?? ""
            let name = batchName.isEmpty ? t["name"].text : batchName + " · " + t["name"].text
            return Choice(id: t.id, name: name)
        }
    }
    private func matnOptions(_ current: StaffProgram) -> [(String, String)] {
        current.matns.map { m -> (String, String) in
            let mark = matnIDs.contains(m.id) ? "✓ " : ""
            return (m.id, mark + m["name"].text)
        }
    }
    private func summaryStats(rows: [GradeRow], failing: Int) -> [(String, String)] {
        let scores = rows.filter { $0.applicable > 0 }.map(\.final)
        let average = scores.isEmpty ? 0 : Int((scores.reduce(0, +) / Double(scores.count)).rounded())
        let excluded = rows.filter(\.excluded).count
        return [(percent(average), "المتوسط"), (String(failing), "دون الاجتياز"), (String(excluded), "مُقصَون")]
    }

    private func scopedQuizzes(_ current: StaffProgram?) -> [JSON] {
        let trackBatch = current?.track(scopeType == "track" ? scopeID : nil)?["batch_id"].text
        return setup.value["quizzes"].rows.filter { q in
            guard q["program_id"].text == program else { return false }
            let inScope: Bool
            if scopeType == "batch" { inScope = q["batch_id"].text.isEmpty || q["batch_id"].text == scopeID }
            else { inScope = (q["track_id"].text.isEmpty || q["track_id"].text == scopeID) && (q["batch_id"].text.isEmpty || q["batch_id"].text == trackBatch) }
            let matns = q["matn_ids"].rows.map(\.text)
            return inScope && (matnIDs.isEmpty || (!matns.isEmpty && matns.allSatisfy { matnIDs.contains($0) }))
        }
    }
    private func availability(_ program: String?) -> [String: Int] {
        var out: [String: Int] = [:]
        for row in setup.value["availability"].rows where row["program_id"].text == program { out[row["difficulty"].text] = row["count"].int }
        return out
    }
    private func gradeRows() -> [GradeRow] {
        let criteria = report["criteria"].rows
        let weights = criteria.map { $0["weight"].double }
        let pass = report["passMark"].exists ? report["passMark"].double : 60
        let rows: [GradeRow] = report["students"].rows.map { s in
            let scores: [Double?] = s["scores"].rows.enumerated().map { i, sc in
                if i < criteria.count, criteria[i]["type"].text == "MANUAL" {
                    return min(100, max(0, Double(manual["\(s.id):\(criteria[i].id)"] ?? "") ?? 0))
                }
                return sc["score"].exists ? sc["score"].double : nil
            }
            let applicable = scores.indices.filter { scores[$0] != nil }.reduce(0.0) { $0 + (weights[safe: $1] ?? 0) }
            let points: [Double?] = scores.enumerated().map { i, v in v.map { round2($0 * (weights[safe: i] ?? 0) / 100) } }
            let final = applicable > 0 ? round2(points.compactMap { $0 }.reduce(0, +) / applicable * 100) : 0
            return GradeRow(raw: s, scores: scores, points: points, applicable: applicable, final: final, passed: final >= pass)
        }
        return rows.sorted { $0.final != $1.final ? $0.final > $1.final : $0.name < $1.name }
    }
    private func calculate() {
        let body: [String: JSON] = ["scopeType": .string(scopeType), "scopeId": .string(scopeID ?? ""), "matnIds": .array(matnIDs.sorted().map { .string($0) }),
                                    "criteria": .array(criteria.map(\.json)), "passMark": .number(Double(Int(passMark) ?? 60))]
        staff.run { manual = [:]; csv = nil; report = try await staff.send("/api/grade-calculator", "POST", body) }
    }

    // MARK: Exports

    private func printSheet(passing: [GradeRow], total: Int) {
        let scope = report["scope"], criteria = report["criteria"].rows
        let scopeName = scope["type"].text == "track" && !scope["batchName"].text.isEmpty && scope["batchName"].text != scope["name"].text
            ? "\(scope["batchName"].text) · \(scope["name"].text)" : scope["name"].text
        let rows: [JSON] = passing.map { g in
            .object(["name": .string(g.name.trimmingCharacters(in: .whitespaces)), "academicNumber": g.raw["academicNumber"], "finalScore": .number(g.final),
                     "cells": .array(g.scores.enumerated().map { i, s in
                         guard let s else { return .null }
                         return .object(["points": .number(g.points[i] ?? 0), "weight": criteria[safe: i]?["weight"] ?? .number(0), "percent": .number(s),
                                         "detail": g.raw["scores"].rows[safe: i]?["detail"] ?? .string("")])
                     })])
        }
        let body: [String: JSON] = ["programName": scope["programName"], "logoUrl": scope["logoUrl"], "scopeLabel": .string(scope["type"].text == "track" ? "المسار" : "الدفعة"),
                                    "scopeName": .string(scopeName), "matnLabel": .string(scope["matnIds"].rows.count > 1 ? "المتون" : "المتن"), "matnName": scope["matnName"],
                                    "issuedOn": .string(platformDate(report["generatedAt"].double > 0 ? report["generatedAt"].double : Date().timeIntervalSince1970, "d MMMM yyyy")),
                                    "passMark": .number(report["passMark"].exists ? report["passMark"].double : 60), "totalStudents": .number(Double(total)),
                                    "criteria": .array(criteria.map { .object(["label": $0["label"], "weight": $0["weight"]]) }), "rows": .array(rows)]
        staff.run {
            let html = try await staff.send("/api/mobile/staff-tools?view=grade_sheet", "POST", body)["html"].text
            printHTML(html, title: "كشف علامات المجتازين - \(scope["name"].text)")
        }
    }
    private func writeCSV(_ passing: [GradeRow]) -> URL? {
        let criteria = report["criteria"].rows
        func cell(_ v: String) -> String { "\"" + v.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        let header = ["الترتيب", "الرقم الأكاديمي", "اسم الطالب", "البريد"] + criteria.map { "\($0["label"].text) (من \($0["weight"].int))" } + ["العلامة النهائية (من 100)", "التقدير"]
        var lines = [header]
        for (i, g) in passing.enumerated() {
            let cells = g.scores.enumerated().map { k, s in s == nil ? "غير منطبق" : mark(g.points[k] ?? 0) }
            lines.append(["\(i + 1)", g.raw["academicNumber"].text, g.name, g.raw["email"].text] + cells + [mark(g.final), gradeName(g.final)])
        }
        let text = "\u{FEFF}" + lines.map { $0.map(cell).joined(separator: ",") }.joined(separator: "\r\n")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("علامات المجتازين - \(report["scope"]["name"].text.replacingOccurrences(of: "/", with: "-")).csv")
        do { try text.write(to: url, atomically: true, encoding: .utf8); return url } catch { staff.notify("تعذّر تجهيز الملف."); return nil }
    }
}

/// Prints an HTML document through the system sheet (where «حفظ في الملفات» makes a PDF).
@MainActor func printHTML(_ html: String, title: String) {
    let controller = UIPrintInteractionController.shared
    let info = UIPrintInfo(dictionary: nil); info.jobName = title; info.outputType = .general
    controller.printInfo = info
    controller.printFormatter = UIMarkupTextPrintFormatter(markupText: html)
    controller.present(animated: true)
}

private struct CriterionCard: View {
    @Binding var criterion: CriterionDraft
    let quizzes: [JSON]
    var remove: () -> Void
    var body: some View {
        let t = typeOf(criterion.type)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                IconBadge(icon: t.icon, size: 38)
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.label).font(Palette.font(14, bold: true)).foregroundStyle(Palette.ink)
                    Text(t.hint).font(Palette.font(11)).foregroundStyle(Palette.muted).lineLimit(2)
                }
                Spacer()
                TextField("0", text: $criterion.weight).keyboardType(.numberPad).multilineTextAlignment(.center).font(Palette.font(16, bold: true))
                    .frame(width: 56, height: 40).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.sand))
                    .accessibilityLabel("وزن \(t.label)")
                Text("٪").foregroundStyle(Palette.muted)
                Button(action: remove) { Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted) }.buttonStyle(.plain).accessibilityLabel("حذف المعيار")
            }
            TextField("اسم المعيار في الكشف", text: $criterion.label).font(Palette.font(14)).padding(10)
                .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 12))
            if criterion.type == "QUIZ" {
                PickerField(label: "الاختبار", choices: quizzes.map { q in Choice(id: q.id, name: [q["title"].text, q["track_name"].text.nonempty ?? q["batch_name"].text].filter { !$0.isEmpty }.joined(separator: " — ")) },
                            value: criterion.quizID) { criterion.quizID = $0 }
            }
            if criterion.type == "EXERCISES" {
                ChipFlow(options: [("COMPLETION", "بنسبة الإنجاز"), ("SCORE", "بمتوسط العلامات")], selected: criterion.mode) { criterion.mode = $0 }
            }
            if criterion.type == "QUIZ" || criterion.type == "QUIZ_AVERAGE" || (criterion.type == "EXERCISES" && criterion.mode == "SCORE") {
                ChipFlow(options: [("BEST", "أفضل محاولة"), ("LATEST", "أحدث محاولة")], selected: criterion.policy) { criterion.policy = $0 }
            }
        }
        .padding(12).background(Palette.paper, in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(Palette.sand.opacity(0.6)))
    }
}

private struct CriterionTypeSheet: View {
    var pick: (CriterionType) -> Void
    var body: some View {
        NavigationStack {
            List(criterionTypes, id: \.type) { t in
                Button { pick(t) } label: {
                    HStack(spacing: 12) {
                        IconBadge(icon: t.icon, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.label).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                            Text(t.hint).font(Palette.font(12)).foregroundStyle(Palette.muted)
                        }
                    }
                }.listRowBackground(Palette.paper)
            }
            .scrollContentBackground(.hidden).background(Palette.canvas)
            .navigationTitle("معيار جديد").navigationBarTitleDisplayMode(.inline)
        }
    }
}

private struct GradeStudentCard: View {
    let rank: Int
    let row: GradeRow
    let criteria: [JSON]
    @Binding var manual: [String: String]
    var restore: () -> Void
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.snappy) { open.toggle() } } label: {
                HStack(spacing: 10) {
                    RankMedal(rank: rank)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.name).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).lineLimit(1)
                        Text([row.raw["academicNumber"].text, row.excluded ? "مُقصى" + (row.raw["recoveryQuizTitle"].text.isEmpty ? "" : " · " + row.raw["recoveryQuizTitle"].text) : gradeName(row.final)]
                                .filter { !$0.isEmpty }.joined(separator: " · ")).font(Palette.font(11)).foregroundStyle(Palette.muted).lineLimit(1)
                    }
                    Spacer()
                    Text(percent(mark(row.final))).font(Palette.font(16, bold: true)).foregroundStyle(row.excluded ? Palette.muted : row.passed ? Palette.greenDeep : Palette.danger)
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 12)).foregroundStyle(Palette.muted)
                }
            }.buttonStyle(.plain)
            if open {
                ForEach(Array(criteria.enumerated()), id: \.offset) { i, c in
                    HStack {
                        Text(c["label"].text).font(Palette.font(13)).foregroundStyle(Palette.ink)
                        Spacer()
                        if c["type"].text == "MANUAL" {
                            TextField("0", text: Binding(get: { manual["\(row.id):\(c.id)"] ?? "" }, set: { manual["\(row.id):\(c.id)"] = String($0.filter { $0.isNumber || $0 == "." }.prefix(5)) }))
                                .keyboardType(.decimalPad).multilineTextAlignment(.center).frame(width: 64, height: 34)
                                .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 10)).accessibilityLabel("علامة \(c["label"].text)")
                            Text("٪").foregroundStyle(Palette.muted)
                        } else if let s = row.scores[safe: i] ?? nil {
                            Text("\(mark(s))٪ · \(mark(row.points[i] ?? 0)) من \(c["weight"].int)").font(Palette.font(12, bold: true)).foregroundStyle(Palette.brand)
                        } else {
                            Text("غير منطبق").font(Palette.font(12)).foregroundStyle(Palette.muted)
                        }
                    }
                    if let detail = row.raw["scores"].rows[safe: i]?["detail"].text.nonempty {
                        Text(detail).font(Palette.font(11)).foregroundStyle(Palette.muted)
                    }
                }
                if !row.raw["exclusionId"].text.isEmpty {
                    Button("إلغاء الإقصاء", action: restore).font(Palette.font(13, bold: true)).foregroundStyle(Palette.brand)
                }
            }
        }
        .padding(12).background(Palette.paper, in: RoundedRectangle(cornerRadius: 18))
    }
}

private struct ExclusionSheet: View {
    let report: JSON
    let failing: [GradeRow]
    let manual: [String: String]
    let programID: String, scopeType: String, scopeID: String
    let trackBatch: String?
    let quizzes: [JSON]
    let available: [String: Int]
    var done: (Set<String>, String) -> Void
    @EnvironmentObject private var staff: StaffContext
    @State private var mode = "CREATE"
    @State private var quizID: String?
    @State private var title = ""
    @State private var easy = 0
    @State private var medium = 0
    @State private var hard = 0
    @State private var duration = "20"
    @State private var pass = "60"
    @State private var created: JSON = .null
    private let operationID = UUID().uuidString
    var body: some View {
        let criteria = report["criteria"].rows
        let missingManual = criteria.contains { c in c["type"].text == "MANUAL" && failing.contains { Double(manual["\($0.id):\(c.id)"] ?? "") == nil } }
        let ready = !missingManual && (mode == "EXISTING" ? quizID != nil : !title.trimmingCharacters(in: .whitespaces).isEmpty && easy + medium + hard > 0)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("يتوقف وصولهم إلى البرنامج، ويُتاح لهم اختبار استعادة: من ينجح فيه يعود حسابه.").font(Palette.font(13)).foregroundStyle(Palette.muted)
                    if missingManual { NoticeLine(text: "أدخل علامة كل معيار يدوي لهؤلاء الطلاب أولًا، حتى إن كانت صفرًا.", good: false) }
                    ChipFlow(options: [("CREATE", "اختبار جديد من البنك"), ("EXISTING", "اختبار موجود")], selected: mode) { mode = $0 }
                    if mode == "EXISTING" {
                        if quizzes.isEmpty { Text("لا اختبار مناسب لهذا النطاق؛ أنشئ اختبارًا مخصصًا.").font(Palette.font(12)).foregroundStyle(Palette.muted) }
                        else { PickerField(label: "اختبار الاستعادة", choices: quizzes.map { Choice(id: $0.id, name: $0["title"].text) }, value: quizID) { quizID = $0 } }
                    } else {
                        FormField(text: $title, label: "عنوان اختبار الاستعادة")
                        Text("من بنك الأسئلة: متاح سهل \(available["EASY"] ?? 0) · متوسط \(available["MEDIUM"] ?? 0) · صعب \(available["HARD"] ?? 0)").font(Palette.font(11)).foregroundStyle(Palette.muted)
                        Stepper("سهل: \(easy)", value: $easy, in: 0...max(0, available["EASY"] ?? 0))
                        Stepper("متوسط: \(medium)", value: $medium, in: 0...max(0, available["MEDIUM"] ?? 0))
                        Stepper("صعب: \(hard)", value: $hard, in: 0...max(0, available["HARD"] ?? 0))
                        HStack(spacing: 8) {
                            FormField(text: $duration, label: "المدة (دقيقة)", keyboard: .numberPad)
                            FormField(text: $pass, label: "النجاح ٪", keyboard: .numberPad)
                        }
                    }
                    StaffButton(title: "تأكيد الإقصاء", icon: "person.crop.circle.badge.xmark", tone: Palette.danger, busy: staff.busy, enabled: ready) { confirm() }
                }.font(Palette.font(15)).padding(20)
            }
            .background(Palette.canvas)
            .navigationTitle("إقصاء \(studentCount(failing.count)) دون الاجتياز").navigationBarTitleDisplayMode(.inline)
        }
        .onAppear {
            let total = (available["EASY"] ?? 0) + (available["MEDIUM"] ?? 0) + (available["HARD"] ?? 0)
            mode = total > 0 ? "CREATE" : "EXISTING"
            quizID = quizzes.first?.id
            title = "اختبار استعادة الحساب — \(report["scope"]["name"].text)"
            easy = min(available["EASY"] ?? 0, 3); medium = min(available["MEDIUM"] ?? 0, 4); hard = min(available["HARD"] ?? 0, 3)
            pass = report["passMark"].exists ? report["passMark"].text : "60"
        }
    }
    private func confirm() {
        staff.run(nil) {
            var quiz: JSON
            if mode == "EXISTING" { quiz = quizzes.first { $0.id == quizID } ?? .null }
            else if created.exists { quiz = created }
            else {
                let config: JSON = .object(["count": .number(Double(easy + medium + hard)),
                                            "difficulty_split": .object(["EASY": .number(Double(easy)), "MEDIUM": .number(Double(medium)), "HARD": .number(Double(hard))]),
                                            "matn_splits": .array([.object(["matn_id": .string("*"), "matn_section_id": .string("*"), "easy": .number(Double(easy)),
                                                                            "medium": .number(Double(medium)), "hard": .number(Double(hard))])])])
                let result = try await staff.send("/api/quizzes", "POST", [
                    "program_id": .string(programID), "batch_id": scopeType == "batch" ? .string(scopeID) : (trackBatch.map { .string($0) } ?? .null),
                    "track_id": scopeType == "track" ? .string(scopeID) : .null, "title": .string(title.trimmingCharacters(in: .whitespacesAndNewlines)),
                    "description": .string("اختبار مخصص لاستعادة حسابات الطلبة المقصيين لعدم اجتياز التقييم النهائي."), "is_recovery_only": .bool(true),
                    "duration_minutes": .number(Double(Int(duration) ?? 20)), "pass_score": .number(Double(Int(pass) ?? 60)), "open_at": .null, "close_at": .null, "config": config])
                quiz = result["quiz"].exists ? result["quiz"] : result
                created = quiz
            }
            var manualJSON: [String: JSON] = [:]
            for (k, v) in manual { if let d = Double(v) { manualJSON[k] = .number(d) } }
            _ = try await staff.send("/api/grade-exclusions", "POST", [
                "scopeType": .string(scopeType), "scopeId": .string(scopeID), "matnIds": report["scope"]["matnIds"].exists ? report["scope"]["matnIds"] : .array([]),
                "passMark": report["passMark"], "criteria": report["criteria"], "recoveryQuizId": .string(quiz.id), "operationId": .string(operationID),
                "manual": .object(manualJSON), "students": .array(failing.map { .object(["id": .string($0.id), "score": .number($0.final)]) })])
            staff.notify("أُقصي \(studentCount(failing.count)) وأُتيح لهم اختبار الاستعادة")
            done(Set(failing.map(\.id)), quiz["title"].text)
        }
    }
}
