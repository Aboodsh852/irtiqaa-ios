import SwiftUI
import WebKit
import UniformTypeIdentifiers

/*
 * The manager and super-admin pages of the December parity pass (Android
 * StaffManageUi.kt, StaffAdminUi.kt, the supervisor round of StaffOrgUi.kt):
 * full account edit, adding a student, programs and batches with their
 * registration, adding an existing member, the broadcasts sent, the archive
 * PDF, and the numbers on the home screen. Every write is a website route.
 */

private let genders: [Choice] = [Choice(id: nil, name: "غير محدد"), Choice(id: "M", name: "ذكر"), Choice(id: "F", name: "أنثى")]

// MARK: - Home cards

/// Supervisor home: «أعلى طلابك نقاطًا», as on the website.
struct TopStudentsCard: View {
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    var body: some View {
        let top = Self.topFive(load.value["students"].rows)
        // A stack, not a Group: an empty Group has nothing to hang .task on, so the card would never load.
        VStack(alignment: .leading, spacing: 0) {
            if !top.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(title: "أعلى طلابك نقاطًا", actionTitle: "الصدارة") { staff.open(StaffRoute.tool("progress")) }
                    VStack(spacing: 0) {
                        ForEach(Array(top.enumerated()), id: \.offset) { index, s in
                            Button { staff.open(StaffRoute.student(s.id)) } label: {
                                HStack(spacing: 12) {
                                    RankMedal(rank: index + 1)
                                    Text(s["full_name"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).lineLimit(1)
                                    Spacer()
                                    Text("\(s["points"].int)").font(Palette.font(15, bold: true)).foregroundStyle(Palette.brand)
                                    Text("نقطة").font(Palette.font(11)).foregroundStyle(Palette.muted)
                                }.padding(.horizontal, 14).padding(.vertical, 9)
                            }.buttonStyle(PressStyle())
                        }
                    }.background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
                }
            }
        }
        .task { await load.load("/api/staff-app?view=students", staff) }
    }
    static func topFive(_ rows: [JSON]) -> [JSON] {
        var seen = Set<String>()
        let approved = rows.filter { ($0["enrollment_status"].text.nonempty ?? "APPROVED") == "APPROVED" }
        return Array(approved.sorted { $0["points"].int > $1["points"].int }.filter { seen.insert($0.id).inserted }.prefix(5))
    }
}

/// Manager home: today's activity and the programs in numbers (staff-tools view=programs).
struct ProgramsNumbersCard: View {
    @EnvironmentObject private var staff: StaffContext
    @StateObject private var load = StaffLoad()
    var body: some View {
        let today = load.value["today"]
        let programs = load.value["programs"].rows
        VStack(alignment: .leading, spacing: 0) {
            if load.value.exists {
                StaffCard {
                    Text("برامجك بالأرقام").font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                    if today.exists {
                        Text("اليوم").font(Palette.font(12, bold: true)).foregroundStyle(Palette.greenDeep)
                        HStack(spacing: 8) {
                            cell(today["lessons_done_today"].int, "درس أُنجز")
                            cell(today["quizzes_done_today"].int, "اختبار أُدّي")
                            cell(today["new_students_today"].int, "انضمام جديد")
                        }
                    }
                    Text("الإجمالي").font(Palette.font(12, bold: true)).foregroundStyle(Palette.greenDeep).padding(.top, 4)
                    HStack(spacing: 8) {
                        cell(programs.reduce(0) { $0 + $1["students"].int }, "طالبًا")
                        cell(programs.reduce(0) { $0 + $1["pending_students"].int }, "طلب انضمام")
                        cell(programs.reduce(0) { $0 + $1["lessons_count"].int }, "درسًا")
                    }
                }
            }
        }
        .task { await load.load("/api/mobile/staff-tools?view=programs", staff) }
    }
    private func cell(_ value: Int, _ label: String) -> some View {
        VStack(spacing: 1) {
            Text("\(value)").font(Palette.font(18, bold: true)).foregroundStyle(Palette.brand)
            Text(label).font(Palette.font(11)).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8)
        }.frame(maxWidth: .infinity).padding(.vertical, 10).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 14))
    }
}

// MARK: - «برامجي» with the website's counts

struct MyProgramsScreen: View {
    @EnvironmentObject private var staff: StaffContext
    var body: some View {
        ToolPage(title: staff.role == .admin ? "البرامج" : "برامجي", subtitle: "أرقام كل برنامج كما في الموقع", path: "/api/mobile/staff-tools?view=programs",
                 addTitle: staff.role == .admin ? "برنامج جديد" : nil, onAdd: { staff.open(StaffRoute.tool("program_edit:new")) }) { data in
            let programs = data["programs"].rows
            if programs.isEmpty { StaffEmpty(title: "لا برامج بعد", subtitle: "تظهر هنا البرامج المسندة إليك.", icon: "point.3.connected.trianglepath.dotted") }
            ForEach(programs) { p in
                StaffCard {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p["name"].text).font(Palette.font(17, bold: true)).foregroundStyle(Palette.ink)
                            if !p["description"].text.isEmpty { Text(p["description"].text).font(Palette.font(12)).foregroundStyle(Palette.muted).lineLimit(2) }
                        }
                        Spacer()
                        if staff.manages {
                            Button { staff.open(StaffRoute.tool("program_edit:\(p.id)")) } label: {
                                Image(systemName: "pencil").foregroundStyle(Palette.brand).frame(width: 40, height: 40).background(Palette.indigoSoft, in: Circle())
                            }.buttonStyle(.plain).accessibilityLabel("تعديل البرنامج")
                        }
                    }
                    EvenRows(items: figures(p), spacing: 6) { f in count(f.value, f.label) }
                    if staff.manages {
                        ToggleRow(title: "التسجيل العام مفتوح", subtitle: p["is_open"].flag ? "يظهر البرنامج في صفحة التسجيل" : "مخفي من صفحة التسجيل", isOn: p["is_open"].flag) { on in
                            staff.run(on ? "فُتح التسجيل" : "أُغلق التسجيل", then: { staff.invalidate("view=programs"); staff.changed() }) {
                                try await staff.send("/api/programs", "PATCH", ["id": .string(p.id), "is_registration_open": .number(on ? 1 : 0)])
                            }
                        }
                        let batches = data["batches"].rows.filter { $0["program_id"].text == p.id }
                        if !batches.isEmpty {
                            Text("الدفعات").font(Palette.font(12, bold: true)).foregroundStyle(Palette.greenDeep).padding(.top, 4)
                            ForEach(batches) { b in
                                Button { staff.open(StaffRoute.tool("batch_edit:\(b.id)")) } label: {
                                    HStack {
                                        Text(b["name"].text).font(Palette.font(14, bold: true)).foregroundStyle(Palette.ink)
                                        Spacer()
                                        Text(studentCount(b["students"].int)).font(Palette.font(12)).foregroundStyle(Palette.muted)
                                        if !b["is_open"].flag { Pill(text: "التسجيل مغلق", color: Palette.muted) }
                                        Image(systemName: "chevron.left").font(.system(size: 12)).foregroundStyle(Palette.muted)
                                    }.padding(10).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 14))
                                }.buttonStyle(PressStyle())
                            }
                        }
                    }
                    OutlineButton(title: "تفاصيل البرنامج", icon: "chevron.left") { staff.open(StaffRoute.program(p.id)) }
                }
            }
        }
    }
    private func figures(_ p: JSON) -> [Figure] {
        let labels = [("students", staff.role == .supervisor ? "طلابي" : "طلاب"), ("pending_students", "طلبات"), ("batches_count", "دفعات"),
                      ("lessons_count", "دروس"), ("quizzes_count", "اختبارات"), ("supervisors_count", "مشرفون")]
        return labels.map { Figure(label: $0.1, value: "\(p[$0.0].int)") }
    }
    private func count(_ value: String, _ label: String) -> some View {
        VStack(spacing: 1) {
            Text(value).font(Palette.font(17, bold: true)).foregroundStyle(Palette.brand)
            Text(label).font(Palette.font(11)).foregroundStyle(Palette.muted)
        }.frame(maxWidth: .infinity).padding(.vertical, 8).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Program (full card) and batch

struct ProgramEditScreen: View {
    let programID: String   // "new" creates one (super admin)
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var details = ""
    @State private var long = ""
    @State private var features = ""
    @State private var channel = ""
    @State private var price = ""
    @State private var currency = "JOD"
    @State private var logo: String?
    @State private var paid = false
    @State private var open = true
    @State private var loaded = false
    @State private var confirmDelete = false
    private var creating: Bool { programID == "new" }
    var body: some View {
        FormScreen(title: creating ? "برنامج جديد" : "تعديل البرنامج", subtitle: creating ? nil : name, save: creating ? "إنشاء البرنامج" : "حفظ البرنامج",
                   valid: (creating || loaded) && name.trimmingCharacters(in: .whitespaces).count >= 2 && (!paid || Double(price) != nil), onSave: save) {
            FormGroup(title: "البطاقة") {
                FormField(text: $name, label: "اسم البرنامج")
                FormField(text: $details, label: "وصف قصير", lines: 2)
                FormField(text: $long, label: "الوصف التفصيلي", lines: 4)
                FormField(text: $features, label: "المميزات", lines: 3, hint: "ميزة في كل سطر")
                UploadField(label: "شعار البرنامج", key: logo, kind: "image", types: [.image], icon: "photo") { logo = $0 }
            }
            FormGroup(title: "التسجيل والرسوم") {
                ToggleRow(title: "التسجيل العام مفتوح", isOn: open) { open = $0 }
                ToggleRow(title: "برنامج مدفوع", isOn: paid) { paid = $0 }
                if paid {
                    HStack(spacing: 8) {
                        FormField(text: $price, label: "السعر", keyboard: .decimalPad)
                        FormField(text: $currency, label: "العملة")
                    }
                }
                FormField(text: $channel, label: "قناة البرنامج (تيليجرام)", keyboard: .URL)
            }
            if !creating && staff.role == .admin {
                Button(role: .destructive) { confirmDelete = true } label: { Label("حذف البرنامج", systemImage: "trash") }
                    .font(Palette.font(15, bold: true)).foregroundStyle(Palette.danger).padding(.top, 8)
            }
        }
        .task {
            guard !creating, !loaded, let data = try? await staff.get("/api/mobile/staff-tools?view=programs"),
                  let p = data["programs"].rows.first(where: { $0.id == programID }) else { return }
            loaded = true
            name = p["name"].text; details = p["description"].text; long = p["long_description"].text; channel = p["telegram_channel"].text
            logo = p["logo_url"].text.nonempty; paid = p["is_paid"].flag; open = p["is_open"].exists ? p["is_open"].flag : true
            price = p["price"].exists ? p["price"].text : ""; currency = p["currency"].text.nonempty ?? "JOD"
            let list = (try? JSON.decode(Data(p["features_json"].text.utf8)))?.rows.map(\.text) ?? []
            features = list.joined(separator: "\n")
        }
        .confirmationDialog("حذف «\(name)»؟", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("حذف البرنامج", role: .destructive) {
                staff.run("حُذف البرنامج", then: { staff.invalidate("view=programs", "overview"); staff.changed(); staff.paths[staff.tab] = NavigationPath() }) {
                    try await staff.send(apiQuery("/api/programs", ["id": programID]), "DELETE")
                }
            }
        } message: { Text("يُحذف البرنامج نهائيًا. لا يمكن التراجع.") }
    }
    private func save() {
        let list = features.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var body: [String: JSON] = ["name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)), "description": .string(details),
                                    "long_description": .string(long), "features_json": .array(list.map { .string($0) }), "telegram_channel": .string(channel),
                                    "logo_url": logo.map { .string($0.hasPrefix("http") ? $0 : API.origin.absoluteString + ($0.hasPrefix("/") ? $0 : staff.mediaPath($0))) } ?? .null,
                                    "is_paid": .number(paid ? 1 : 0), "price": paid ? .number(Double(price) ?? 0) : .null, "currency": .string(currency),
                                    "is_registration_open": .number(open ? 1 : 0)]
        if creating {
            staff.run("أُنشئ «\(name)»", then: { staff.invalidate("view=programs", "overview"); staff.changed(); dismiss() }) { try await staff.send("/api/programs", "POST", body) }
        } else {
            body["id"] = .string(programID)
            staff.run("حُفظ البرنامج", then: { staff.invalidate("view=programs", "overview"); staff.changed(); dismiss() }) { try await staff.send("/api/programs", "PATCH", body) }
        }
    }
}

struct BatchEditScreen: View {
    let batchID: String
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var batch: JSON = .null
    @State private var name = ""
    @State private var prefix = ""
    @State private var channel = ""
    @State private var male = ""
    @State private var female = ""
    @State private var open = true
    @State private var confirmDelete = false
    @State private var cloning = false
    var body: some View {
        FormScreen(title: "تعديل الدفعة", subtitle: batch["name"].text, save: "حفظ الدفعة", valid: !name.trimmingCharacters(in: .whitespaces).isEmpty && batch.exists, onSave: save) {
            FormGroup(title: "الدفعة") {
                FormField(text: $name, label: "الاسم")
                FormField(text: $prefix, label: "رمز الأرقام الأكاديمية", keyboard: .numberPad, hint: "رقمان يبدأ بهما الرقم الأكاديمي لطلابها")
                ToggleRow(title: "التسجيل العام مفتوح", subtitle: open ? "تظهر الدفعة في صفحة التسجيل" : "مخفية من صفحة التسجيل", isOn: open) { open = $0 }
            }
            FormGroup(title: "تيليجرام") {
                FormField(text: $channel, label: "قناة الدفعة", keyboard: .URL, hint: "يُحوَّل إليها الطالب بعد التسجيل")
                FormField(text: $male, label: "المجموعة التفاعلية للطلاب", keyboard: .URL)
                FormField(text: $female, label: "المجموعة التفاعلية للطالبات", keyboard: .URL)
            }
            OutlineButton(title: "استنساخ دروس واختبارات دفعة أخرى إليها", icon: "plus.square.on.square") { cloning = true }
            Text("\(studentCount(batch["students"].int)) في هذه الدفعة. لا تُحذف دفعة فيها طلاب.").font(Palette.font(12)).foregroundStyle(Palette.muted)
            Button(role: .destructive) { confirmDelete = true } label: { Label("حذف الدفعة", systemImage: "trash") }
                .font(Palette.font(15, bold: true)).foregroundStyle(Palette.danger)
        }
        .task {
            guard !batch.exists, let data = try? await staff.get("/api/mobile/staff-tools?view=programs"),
                  let b = data["batches"].rows.first(where: { $0.id == batchID }) else { return }
            batch = b
            name = b["name"].text; prefix = b["academic_prefix"].text; channel = b["telegram_channel"].text
            male = b["telegram_interactive_male"].text; female = b["telegram_interactive_female"].text
            open = b["is_open"].exists ? b["is_open"].flag : true
        }
        .sheet(isPresented: $cloning) { BatchCloneSheet(target: batch).environmentObject(staff).presentationDetents([.medium]) }
        .confirmationDialog("حذف «\(name)»؟", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("حذف الدفعة", role: .destructive) {
                staff.run("حُذفت الدفعة", then: { staff.invalidate("view=programs", "overview"); staff.changed(); dismiss() }) {
                    try await staff.send(apiQuery("/api/batches", ["id": batchID]), "DELETE")
                }
            }
        }
    }
    private func save() {
        func link(_ text: String) -> JSON { text.trimmingCharacters(in: .whitespaces).isEmpty ? .null : .string(text.trimmingCharacters(in: .whitespaces)) }
        var body: [String: JSON] = ["id": .string(batchID), "name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)),
                                    "telegram_channel": .string(channel.trimmingCharacters(in: .whitespaces)),
                                    "telegram_interactive_male": link(male), "telegram_interactive_female": link(female), "is_registration_open": .number(open ? 1 : 0)]
        if !prefix.isEmpty { body["academic_prefix"] = .string(String(prefix.filter(\.isNumber).prefix(2))) }
        staff.run("حُفظت الدفعة", then: { staff.invalidate("view=programs", "overview"); staff.changed(); dismiss() }) { try await staff.send("/api/batches", "PATCH", body) }
    }
}

private struct BatchCloneSheet: View {
    let target: JSON
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var source: String?
    @State private var lessons = true
    @State private var quizzes = true
    var body: some View {
        let program = staff.overview?.program(target["program_id"].text)
        let others = (program?.batches ?? []).filter { $0.id != target.id }
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                PickerField(label: "من الدفعة", choices: others.map { Choice(id: $0.id, name: $0["name"].text) }, value: source) { source = $0 }
                ToggleRow(title: "الدروس", subtitle: "تُنسخ بمحتواها ومواعيدها", isOn: lessons) { lessons = $0 }
                ToggleRow(title: "الاختبارات", subtitle: "تُنسخ بإعداداتها", isOn: quizzes) { quizzes = $0 }
                StaffButton(title: "استنساخ", icon: "plus.square.on.square", busy: staff.busy, enabled: source != nil && (lessons || quizzes)) {
                    staff.run("نُسخ المحتوى إلى «\(target["name"].text)»", then: { staff.invalidate("lessons", "quizzes", "overview"); staff.changed(); dismiss() }) {
                        try await staff.send("/api/batches/clone", "POST", ["source_batch_id": .string(source ?? ""), "target_batch_id": .string(target.id),
                                                                            "program_id": target["program_id"], "clone_lessons": .bool(lessons), "clone_quizzes": .bool(quizzes)])
                    }
                }
                Spacer()
            }
            .padding(20).background(Palette.canvas)
            .navigationTitle("استنساخ إلى «\(target["name"].text)»").navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Accounts

/// The website's edit window for a student or a staff member (PATCH /api/users/[id]).
/// Supervisors change the name, country and contacts only; managers everything.
struct AccountEditScreen: View {
    let userID: String
    let kind: String   // "student" | "staff"
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var user: JSON = .null
    @State private var name = ""
    @State private var email = ""
    @State private var number = ""
    @State private var country = ""
    @State private var whatsapp = ""
    @State private var telegram = ""
    @State private var birth = ""
    @State private var referral = ""
    @State private var password = ""
    @State private var gender: String?
    @State private var confirmDelete = false
    private var manager: Bool { staff.manages }
    private var student: Bool { kind == "student" }
    var body: some View {
        FormScreen(title: student ? "تعديل بيانات الطالب" : "تعديل بيانات العضو", subtitle: user["full_name"].text, save: "حفظ البيانات",
                   valid: user.exists && name.trimmingCharacters(in: .whitespaces).count >= 3 && (password.isEmpty || password.count >= 6), onSave: save) {
            FormGroup(title: "البيانات") {
                FormField(text: $name, label: "الاسم الكامل")
                if manager { FormField(text: $email, label: "البريد الإلكتروني", keyboard: .emailAddress, hint: "يدخل به إلى المنصة") }
                if manager && student { FormField(text: $number, label: "الرقم الأكاديمي", keyboard: .numberPad, hint: "ستة أرقام") }
                if manager {
                    PickerField(label: "الجنس", choices: genders, value: gender) { gender = $0 }
                    FormField(text: $birth, label: "تاريخ الميلاد", hint: "مثل 2009-04-12")
                }
                FormField(text: $country, label: "الدولة")
            }
            FormGroup(title: "التواصل") {
                FormField(text: $whatsapp, label: "واتساب", keyboard: .phonePad)
                FormField(text: $telegram, label: "تيليجرام", hint: "مع @ أو بدونها")
                if manager && student { FormField(text: $referral, label: "كيف تعرّف على البرنامج؟") }
            }
            if manager {
                FormGroup(title: "كلمة المرور") {
                    SecureField("كلمة مرور جديدة (اختياري)", text: $password).font(Palette.font(16)).padding(12)
                        .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.sand))
                    Text("اتركها فارغة لتبقى كما هي. 6 أحرف على الأقل.").font(Palette.font(12)).foregroundStyle(Palette.muted)
                }
            } else {
                Text("البريد والرقم الأكاديمي وكلمة المرور يعدّلها مدير البرنامج.").font(Palette.font(12)).foregroundStyle(Palette.muted)
            }
            if (manager && !student) || (staff.role == .admin && student) {
                Button(role: .destructive) { confirmDelete = true } label: { Label("حذف الحساب", systemImage: "trash") }
                    .font(Palette.font(15, bold: true)).foregroundStyle(Palette.danger).padding(.top, 6)
            }
        }
        .task {
            guard !user.exists, let value = try? await staff.get("/api/users/\(userID)") else { return }
            let u = value["user"].exists ? value["user"] : value
            user = u
            name = u["full_name"].text; email = u["email"].text; number = u["academic_number"].text; country = u["country"].text
            whatsapp = u["whatsapp"].text; telegram = u["telegram_id"].text; birth = u["birth_date"].text; referral = u["referral_source"].text
            gender = u["gender"].text.nonempty
        }
        .confirmationDialog("حذف حساب «\(name)»؟", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("حذف الحساب", role: .destructive) {
                staff.run("حُذف الحساب", then: { staff.invalidate("students", "team"); staff.changed(); staff.paths[staff.tab] = NavigationPath() }) {
                    try await staff.send("/api/users/\(userID)", "DELETE")
                }
            }
        } message: { Text("يُحذف الحساب ومعه تقدّمه. لا يمكن التراجع.") }
    }
    private func save() {
        var body: [String: JSON] = ["full_name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)), "country": .string(country.trimmingCharacters(in: .whitespaces)),
                                    "whatsapp": .string(whatsapp.trimmingCharacters(in: .whitespaces)), "telegram_id": .string(telegram.trimmingCharacters(in: .whitespaces))]
        if manager {
            body["gender"] = gender.map { .string($0) } ?? .null
            body["birth_date"] = birth.trimmingCharacters(in: .whitespaces).isEmpty ? .null : .string(birth.trimmingCharacters(in: .whitespaces))
            let mail = email.trimmingCharacters(in: .whitespaces)
            if !mail.isEmpty && mail != user["email"].text { body["email"] = .string(mail) }
            if student {
                body["referral_source"] = .string(referral.trimmingCharacters(in: .whitespaces))
                let n = number.trimmingCharacters(in: .whitespaces)
                if !n.isEmpty && n != user["academic_number"].text { body["academic_number"] = .string(n) }
            }
            if !password.isEmpty { body["password"] = .string(password) }
        }
        staff.run("حُفظت بيانات \(greetingName(name) ?? "")", then: { staff.invalidate("students", "student", "team", "/api/users/"); staff.changed(); dismiss() }) {
            try await staff.send("/api/users/\(userID)", "PATCH", body)
        }
    }
}

/// «إضافة طالب مباشرة»: one row of the website's bulk import.
struct StudentAddScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @StateObject private var students = StaffLoad()
    @State private var program: String?
    @State private var batch: String?
    @State private var track: String?
    @State private var supervisor: String?
    @State private var name = ""
    @State private var email = ""
    @State private var password = StudentAddScreen.randomPassword()
    @State private var birth = ""
    @State private var country = "الأردن"
    @State private var whatsapp = ""
    @State private var telegram = ""
    @State private var referral = ""
    @State private var gender: String? = "M"
    @State private var created: String?
    static func randomPassword() -> String {
        let letters = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789")
        return String((0..<8).map { _ in letters.randomElement()! })
    }
    var body: some View {
        let programs = staff.overview?.managedPrograms ?? []
        let current = programs.first { $0.id == program }
        let batchNeeded = !(current?.batches.isEmpty ?? true)
        let trackNeeded = !(current?.tracksFor(batch).isEmpty ?? true)
        let supervisors = students.value["supervisors"].rows.filter { $0["program_id"].text == program }
        let valid = program != nil && (!batchNeeded || batch != nil) && (!trackNeeded || track != nil) && name.trimmingCharacters(in: .whitespaces).count >= 3
            && email.contains("@") && password.count >= 6 && birth.count == 10 && gender != nil && !country.isEmpty && !whatsapp.isEmpty
        FormScreen(title: "إضافة طالب", subtitle: current?.name, save: "إضافة الطالب", valid: valid, onSave: save) {
            FormGroup(title: "التسجيل") {
                PickerField(label: "البرنامج", choices: programChoices(programs), value: program) { program = $0; batch = nil; track = nil; supervisor = nil }
                if batchNeeded, let current { PickerField(label: "الدفعة", choices: current.batchChoices, value: batch) { batch = $0; track = nil } }
                if trackNeeded, let current { PickerField(label: "المسار", choices: current.trackChoices(batch), value: track) { track = $0 } }
                PickerField(label: "المشرف", choices: [Choice(id: nil, name: "بدون مشرف الآن")] + supervisors.map { Choice(id: $0.id, name: $0["full_name"].text) }, value: supervisor) { supervisor = $0 }
            }
            FormGroup(title: "الطالب") {
                FormField(text: $name, label: "الاسم الكامل")
                FormField(text: $email, label: "البريد الإلكتروني", keyboard: .emailAddress)
                FormField(text: $password, label: "كلمة المرور المؤقتة", hint: "يُطلب منه تغييرها عند أول دخول")
                HStack(alignment: .top, spacing: 8) {
                    FormField(text: $birth, label: "تاريخ الميلاد", hint: "2009-04-12")
                    PickerField(label: "الجنس", choices: Array(genders.dropFirst()), value: gender) { gender = $0 }
                }
                FormField(text: $country, label: "الدولة")
                FormField(text: $whatsapp, label: "واتساب", keyboard: .phonePad)
                FormField(text: $telegram, label: "تيليجرام (اختياري)")
                FormField(text: $referral, label: "مصدر التعرّف (اختياري)")
            }
        }
        .task { await students.load("/api/staff-app?view=students", staff); if program == nil, programs.count == 1 { program = programs[0].id } }
        .alert("أُضيف \(greetingName(name) ?? "الطالب")", isPresented: Binding(get: { created != nil }, set: { if !$0 { created = nil; dismiss() } })) {
            if let url = whatsappURL(whatsapp, message: credentials) { Button("أرسلها واتساب") { openURL(url); created = nil; dismiss() } }
            Button("تم") { created = nil; dismiss() }
        } message: { Text(credentials + "\n\nأرسلها له؛ سيُطلب منه تغييرها.") }
    }
    private var credentials: String { "الرقم الأكاديمي: \(created ?? "—")\nالبريد: \(email.trimmingCharacters(in: .whitespaces))\nكلمة المرور المؤقتة: \(password)" }
    private func save() {
        let row: [String: JSON] = ["row": .number(1), "full_name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)),
                                   "email": .string(email.trimmingCharacters(in: .whitespaces).lowercased()), "password": .string(password),
                                   "birth_date": .string(birth), "gender": .string(gender ?? "M"), "country": .string(country),
                                   "whatsapp": .string(whatsapp), "telegram_id": .string(telegram), "referral_source": .string(referral), "timezone": .string("Asia/Amman")]
        staff.run(nil, then: { staff.invalidate("students", "overview", "progress"); staff.changed() }) {
            let result = try await staff.send("/api/students/bulk-import", "POST", ["program_id": .string(program ?? ""), "batch_id": batch.map { .string($0) } ?? .null,
                                                                                    "track_id": track.map { .string($0) } ?? .null, "supervisor_id": supervisor.map { .string($0) } ?? .null,
                                                                                    "rows": .array([.object(row)])])
            created = result["students"].rows.first?["academic_number"].text.nonempty ?? "—"
        }
    }
}

/// «أضف عضوًا لديه حساب»: search, then the program, the role and the scope (POST /api/staff).
struct AddMemberScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var hits: [JSON] = []
    @State private var picked: JSON?
    @State private var program: String?
    @State private var role = "SUPERVISOR"
    @State private var batch: String?
    @State private var track: String?
    var body: some View {
        let programs = staff.overview?.managedPrograms ?? []
        VStack(spacing: 0) {
            DetailHeader(title: "إضافة عضو لديه حساب", subtitle: "مشرف أو مدير في برنامجك")
            StaffScroll {
                if let picked {
                    StaffCard {
                        PersonHeader(name: picked["full_name"].text, subtitle: [roleWord(picked["role"].text), picked["email"].text].filter { !$0.isEmpty }.joined(separator: " · "))
                        ChipFlow(options: [("SUPERVISOR", "مشرف"), ("PROGRAM_MANAGER", "مدير برنامج")], selected: role) { role = $0 }
                        ScopePickers(programs: programs, program: $program, batch: $batch, track: $track)
                        StaffButton(title: "إضافة إلى الفريق", icon: "person.badge.plus", busy: staff.busy, enabled: program != nil) {
                            staff.run("أُضيف \(picked["full_name"].text) إلى الفريق", then: { staff.invalidate("team", "students"); staff.changed(); dismiss() }) {
                                try await staff.send("/api/staff", "POST", ["user_id": .string(picked.id), "program_id": .string(program ?? ""), "role": .string(role),
                                                                            "batch_id": role == "SUPERVISOR" ? (batch.map { .string($0) } ?? .null) : .null,
                                                                            "track_id": role == "SUPERVISOR" ? (track.map { .string($0) } ?? .null) : .null])
                            }
                        }
                        Button("اختيار شخص آخر") { self.picked = nil }.font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand)
                    }
                } else {
                    SearchField(text: $query, prompt: "اسم أو بريد…").padding(.horizontal, -16)
                    ForEach(hits) { hit in
                        PersonRow(name: hit["full_name"].text, subtitle: [roleWord(hit["role"].text), hit["email"].text].filter { !$0.isEmpty }.joined(separator: " · ")) {
                            picked = hit
                            if program == nil { program = programs.first?.id }
                        }
                    }
                    if query.count >= 2 && hits.isEmpty { StaffEmpty(title: "لا نتائج", subtitle: "جرّب جزءًا آخر من الاسم أو البريد.", icon: "magnifyingglass") }
                }
            }
        }
        .task(id: query) {
            guard query.trimmingCharacters(in: .whitespaces).count >= 2 else { hits = []; return }
            try? await Task.sleep(nanoseconds: 350_000_000)
            hits = (try? await staff.get(apiQuery("/api/users/search", ["q": query.trimmingCharacters(in: .whitespaces)])))?["users"].rows ?? []
        }
    }
}

// MARK: - Broadcasts sent

/// «البث والمُرسَل»: what the caller sent and what addresses their role (staff-tools view=notifications).
struct BroadcastsScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @State private var query = ""
    @State private var mine = false
    @State private var withdraw: JSON?
    var body: some View {
        ToolPage(title: "البث والمُرسَل", subtitle: "ما أرسلته وما وصل الفريق", path: "/api/mobile/staff-tools?view=notifications",
                 addTitle: "إشعار جديد", onAdd: { staff.open(StaffRoute.compose(nil)) }) { data in
            let rows = data["notifications"].rows.filter { n in
                (!mine || n["created_by"].text == staff.meID) && matchesSearch(query, n["title"].text, n["body"].text, n["program_name"].text, n["creator_name"].text)
            }
            SearchField(text: $query, prompt: "ابحث في الإشعارات…").padding(.horizontal, -16)
            ChipRow {
                StaffChip(title: "الكل", selected: !mine) { mine = false }
                StaffChip(title: "ما أرسلته", selected: mine) { mine = true }
            }.padding(.horizontal, -16)
            if rows.isEmpty { StaffEmpty(title: "لا إشعارات هنا", subtitle: "ما ترسله لطلابك وما يصل الفريق يظهر هنا.", icon: "megaphone") }
            ForEach(rows) { n in
                StaffCard {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(n["title"].text).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                            Text(n["body"].text).font(Palette.font(14)).foregroundStyle(Palette.muted).lineLimit(4)
                        }
                        Spacer()
                        if n["popup"].flag { Pill(text: "منبثق", color: Palette.brand) }
                    }
                    let scope = [n["program_name"].text, n["batch_name"].text, n["track_name"].text].filter { !$0.isEmpty }.joined(separator: " · ")
                    Text([n["creator_name"].text, scope.nonempty ?? "الجميع", relativeTime(n["created_at"].double)].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(Palette.font(11)).foregroundStyle(Palette.muted)
                    if n["created_by"].text == staff.meID {
                        Button(role: .destructive) { withdraw = n } label: { Label("سحب الإشعار", systemImage: "arrow.uturn.backward") }
                            .font(Palette.font(13, bold: true)).foregroundStyle(Palette.danger)
                    }
                }
            }
        }
        .confirmationDialog("سحب «\(withdraw?["title"].text ?? "")»؟", isPresented: Binding(get: { withdraw != nil }, set: { if !$0 { withdraw = nil } }), titleVisibility: .visible) {
            Button("سحب", role: .destructive) {
                guard let n = withdraw else { return }
                staff.run("سُحب الإشعار", then: { staff.invalidate("view=notifications"); staff.changed() }) {
                    try await staff.send(apiQuery("/api/notifications", ["id": n.id]), "DELETE")
                }
            }
        } message: { Text("يختفي من إشعارات من وصله.") }
    }
}

// MARK: - The archive PDF (super admin)

/// «تحميل الأرشيف»: the website's options natively, then the signed-in book
/// page drawn off screen and handed to the system print sheet (save as PDF).
struct ArchivePdfScreen: View {
    @EnvironmentObject private var staff: StaffContext
    @State private var index: JSON = .null
    @State private var failed = false
    @State private var from = 2013
    @State private var to = Calendar.current.component(.year, from: Date())
    @State private var domains: Set<String> = []
    @State private var query = ""
    @State private var order = "asc"
    @State private var group = "year"
    @State private var photos = "2"
    @State private var condense = false
    @State private var busy = false
    @State private var printer: ArchivePrinter?
    private var years: ClosedRange<Int> {
        let list = index["stats"]["yrs"].rows.map(\.int)
        let first = list.first ?? 2013, last = list.last ?? Calendar.current.component(.year, from: Date())
        return min(first, last)...max(first, last)
    }
    /// The works the chosen options would put in the file.
    private var works: [JSON] {
        var domainOf: [String: String] = [:]
        for series in index["series"].rows { domainOf[series["s"].text] = series["dm"].text }
        let words = Xlsx.norm(query)
        return index["editions"].rows.filter { e in
            guard e["y"].int >= from, e["y"].int <= to else { return false }
            guard domains.isEmpty || domains.contains(domainOf[e["s"].text] ?? "") else { return false }
            return words.isEmpty || Xlsx.norm([e["t"].text, e["sm"].text, e["dt"].text, e["pl"].text].joined(separator: " ")).contains(words)
        }
    }
    var body: some View {
        let count = works.count
        FormScreen(title: "تحميل الأرشيف", subtitle: "ملف PDF مروّس بالبسملة والشعار", save: busy ? "نجهّز الملف…" : "تجهيز ملف PDF (\(arabicCount(count, one: "عمل واحد", two: "عملان", few: "أعمال", many: "عملًا")))",
                   valid: !busy && count > 0, onSave: start) {
            if failed { NoticeLine(text: "تعذّر تحميل فهرس الأرشيف. تحقق من الاتصال ثم أعد فتح الصفحة.", good: false) }
            FormGroup(title: "الفترة") {
                Stepper("من سنة \(String(from))", value: $from, in: years.lowerBound...max(years.lowerBound, to))
                Stepper("إلى سنة \(String(to))", value: $to, in: min(from, years.upperBound)...years.upperBound)
            }
            FormGroup(title: "المجالات (فارغ = الكل)") {
                ChipFlow(options: domainOptions, selected: "") { id in if domains.contains(id) { domains.remove(id) } else { domains.insert(id) } }
                FormField(text: $query, label: "كلمة بحث (اختياري)")
            }
            FormGroup(title: "الترتيب والتقسيم") {
                ChipFlow(options: [("asc", "من الأقدم"), ("desc", "من الأحدث")], selected: order) { order = $0 }
                ChipFlow(options: [("year", "حسب السنوات"), ("project", "حسب المشاريع")], selected: group) { group = $0 }
                ToggleRow(title: "كلّ مشروع ممتد في بطاقة واحدة", subtitle: "ثلاثة أعمال فأكثر في سنتين فأكثر", isOn: condense) { condense = $0 }
                ChipFlow(options: [("2", "صورتان لكل عمل"), ("1", "صورة واحدة"), ("0", "بلا صور")], selected: photos) { photos = $0 }
            }
            Text("يُفتح بعد التجهيز نافذة الطباعة؛ اختر «حفظ في الملفات» لتحفظه PDF.").font(Palette.font(12)).foregroundStyle(Palette.muted)
        }
        .font(Palette.font(15))
        .background { if let printer { ArchiveWebView(printer: printer).frame(width: 10, height: 10).opacity(0.01) } }
        .task { await loadIndex() }
    }
    private var domainOptions: [(String, String)] {
        index["domains"].rows.map { d in (d.id, (domains.contains(d.id) ? "✓ " : "") + d["n"].text) }
    }
    private func loadIndex() async {
        guard !index.exists else { return }
        if staff.session.demo { index = StaffFixtures.archiveIndex }
        else {
            // A public file of the website: the same index its archive page reads.
            let url = API.origin.appendingPathComponent("archive-data/index.json")
            guard let (data, _) = try? await URLSession.shared.data(from: url), let value = try? JSON.decode(data) else { failed = true; return }
            index = value
        }
        from = years.lowerBound; to = years.upperBound
    }
    private func start() {
        var options = ["from": String(from), "to": String(to), "o": order, "g": group, "i": photos]
        if !domains.isEmpty { options["d"] = domains.sorted().joined(separator: ",") }
        let words = query.trimmingCharacters(in: .whitespaces)
        if !words.isEmpty { options["q"] = words }
        if condense { options["c"] = "1" }
        let next = apiQuery("/archive-book", options)
        busy = true
        Task {
            do {
                let link = try await staff.send("/api/mobile/web-handoff", "POST", ["next": .string(next)])
                guard let url = safeURL(link["url"].text) else { throw APIError.invalidResponse }
                printer = ArchivePrinter(url: url) { busy = false; printer = nil }
            } catch { busy = false; staff.notify(staffMessage(error)) }
        }
    }
}

final class ArchivePrinter: NSObject, WKNavigationDelegate {
    let url: URL
    let done: () -> Void
    init(url: URL, done: @escaping () -> Void) { self.url = url; self.done = done }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Let the book lay out its images before printing.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            let controller = UIPrintInteractionController.shared
            let info = UIPrintInfo(dictionary: nil); info.jobName = "ذاكرة الارتقاء"; info.outputType = .general
            controller.printInfo = info
            controller.printFormatter = webView.viewPrintFormatter()
            controller.present(animated: true) { _, _, _ in self.done() }
        }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { done() }
}

private struct ArchiveWebView: UIViewRepresentable {
    let printer: ArchivePrinter
    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 794, height: 1123))
        view.navigationDelegate = printer
        view.load(URLRequest(url: printer.url))
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
}
