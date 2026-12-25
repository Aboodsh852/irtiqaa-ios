import SwiftUI

/*
 * What a student does with their programs and people (StudentProgramsUi.kt):
 * join a program or one more track, choose a required track, leave a track,
 * switch the active program, edit their own data, write to their supervisor,
 * and study with a friend. Every write goes to the website's own route.
 *
 * Programs with a fee are not offered here: they are joined on the website.
 */

extension Session {
    /// One of the website's routes that a student's app may call. A refusal here never signs the student out.
    @discardableResult func site(_ path: String, _ method: String = "GET", _ body: [String: JSON]? = nil) async throws -> JSON {
        if demo { return method == "GET" ? Fixtures.response(path) : Fixtures.write(path, body ?? [:]) }
        return try await api.request(path, method: method, body: body.map { .object($0) })
    }
}

func studentMessage(_ error: Error) -> String {
    guard let api = error as? APIError else { return staffMessage(error) }
    if case .explained = api { return api.localizedDescription }
    switch api.code {
    case "already_enrolled": return "سبق أن سجّلت هنا، أو أن طلبك قيد المراجعة."
    case "closed", "closed_batch": return "التسجيل مغلق الآن."
    case "already_pending": return "لديك طلب انسحاب قيد المراجعة."
    case "wrong_current", "wrong_password", "invalid_current": return "كلمة المرور الحالية غير صحيحة."
    case "weak_password": return "كلمة المرور الجديدة من 8 خانات فأكثر."
    case "missing_peers", "no_valid_invitees": return "اختر زميلًا واحدًا على الأقل."
    case "blocked": return "لا يمكنك مراسلة هذا الشخص."
    case "own_message": return "هذه رسالتك أنت."
    case "not_found": return "لم تعد هذه الرسالة موجودة."
    case "staff_not_blockable": return "لا يُحظر المشرفون. أبلغ إدارة المنصة إن أساء إليك أحد."
    case "no_gender": return "أكمل بياناتك (الجنس) لتستعمل ديوان المذاكرة."
    default: break
    }
    if api.status == 401 || api.status == 404 { return "هذه الخدمة غير متاحة في التطبيق الآن. حاول لاحقًا." }
    return staffMessage(error)
}

/// Reads one of the student's pages and keeps what was shown when a refresh fails.
@MainActor final class SiteLoad: ObservableObject {
    @Published var value: JSON = .null
    @Published var error: String?
    func load(_ session: Session, _ path: String) async {
        let owner = session.token
        do {
            let result = try await session.site(path)
            guard session.token == owner else { return }
            value = result; error = nil
        } catch {
            if session.token == owner, !value.exists, !(error is CancellationError), (error as? URLError)?.code != .cancelled { self.error = studentMessage(error) }
        }
    }
}

struct SiteState<Content: View>: View {
    @ObservedObject var load: SiteLoad
    let retry: () -> Void
    @ViewBuilder var content: (JSON) -> Content
    var body: some View {
        if load.value.exists { content(load.value) }
        else if let error = load.error {
            VStack(spacing: 12) {
                EmptyState(title: "تعذّر العرض", subtitle: error, icon: "wifi.exclamationmark")
                Button("إعادة المحاولة", action: retry).font(Palette.font(15, bold: true)).foregroundStyle(Palette.brand)
            }
        } else { SkeletonRows() }
    }
}

// MARK: - Join a program, or one more track

private struct ExtraTrack: Identifiable {
    let mine: JSON, track: JSON
    var id: String { mine["program_id"].text + "/" + mine["batch_id"].text + "/" + track.id }
}

struct JoinProgramScreen: View {
    @EnvironmentObject private var session: Session
    @StateObject private var load = SiteLoad()
    @State private var joining: JSON?
    @State private var asking: ExtraTrack?
    @State private var busy = false
    @State private var note: String?
    @State private var good = true
    private let path = "/api/mobile/student?view=programs"
    var body: some View {
        Page {
            SiteState(load: load, retry: { reload() }) { data in
                if data["required"].exists {
                    RequiredTrackCard(required: data["required"]) { note = "حُفظ مسارك."; good = true; reload() }
                }
                if let note { NoticeLine(text: note, good: good) }
                SectionHeading(title: "برامج مفتوحة للتسجيل")
                let programs = data["programs"].rows.filter { !$0["is_paid"].flag }
                if programs.isEmpty { EmptyState(title: "لا برامج مفتوحة الآن", subtitle: "حين يُفتح التسجيل في برنامج جديد تجده هنا.", icon: "graduationcap") }
                ForEach(programs) { p in card(p) }
                let extra = extras(data)
                if !extra.isEmpty { SectionHeading(title: "مسار إضافي", subtitle: "في برامجك الحالية") }
                ForEach(extra) { item in
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.triangle.branch").foregroundStyle(Palette.brand)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.track["name"].text).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink)
                            Text([item.mine["program_name"].text, item.mine["batch_name"].text].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(Palette.font(12)).foregroundStyle(Palette.muted)
                        }
                        Spacer(minLength: 4)
                        Button("انضم") { asking = item }.font(Palette.font(15, bold: true)).foregroundStyle(Palette.brand).frame(minWidth: 44, minHeight: 44).disabled(busy)
                    }.padding(.horizontal, 16).padding(.vertical, 8).background(Palette.paper, in: RoundedRectangle(cornerRadius: 18))
                }
            }
        }
        .navigationTitle("انضمام لبرنامج أو مسار").navigationBarTitleDisplayMode(.inline)
        .task { await load.load(session, path) }.refreshable { await load.load(session, path) }
        .sheet(item: $joining) { program in
            JoinForm(program: program, data: load.value) { joining = nil; good = true; note = "وصل طلبك إلى إدارة البرنامج، وسيصلك إشعار بالقبول إن شاء الله."; reload() }
        }
        .alert("الانضمام إلى «\(asking?.track["name"].text ?? "")»؟", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), presenting: asking) { item in
            Button("أرسل الطلب") { join(item) }
            Button("إلغاء", role: .cancel) {}
        } message: { item in Text("يُرسل طلبك إلى مدير برنامج «\(item.mine["program_name"].text)»، ويبقى مسارك الحالي كما هو.") }
    }
    private func reload() { Task { await load.load(session, path) } }
    private func card(_ p: JSON) -> some View {
        Paper {
            Text(p["name"].text).font(Palette.font(18, bold: true)).foregroundStyle(Palette.ink)
            if !p["description"].text.isEmpty { Text(p["description"].text).font(Palette.font(14)).foregroundStyle(Palette.muted).lineLimit(3) }
            HStack {
                Text("مجاني").font(Palette.font(14, bold: true)).foregroundStyle(Palette.greenDeep)
                Spacer()
                switch p["my_status"].text {
                case "PENDING": Pill(text: "طلبك قيد المراجعة", color: Palette.amber)
                case "REJECTED": Pill(text: "طلب سابق لم يُقبل", color: Palette.muted)
                default:
                    Button { note = nil; joining = p } label: {
                        Text("اطلب الانضمام").font(Palette.font(15, bold: true)).foregroundStyle(.white).padding(.horizontal, 18).frame(minHeight: 44)
                            .background(Palette.brand, in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(PressStyle()).accessibilityIdentifier("join.\(p.id)")
                }
            }
        }
    }
    /// Tracks of the student's own programs that they are not in yet.
    private func extras(_ data: JSON) -> [ExtraTrack] {
        let taken = Set(data["my_tracks"].rows.map { $0["program_id"].text + "/" + $0["track_id"].text })
        var result: [ExtraTrack] = [], seen: Set<String> = []
        for mine in data["mine"].rows where !mine["reg_open"].exists || mine["reg_open"].flag {
            for t in data["tracks"].rows {
                let program = mine["program_id"].text, batch = t["batch_id"].text
                guard t["program_id"].text == program, batch.isEmpty || batch == mine["batch_id"].text, !taken.contains(program + "/" + t.id) else { continue }
                let item = ExtraTrack(mine: mine, track: t)
                if seen.insert(item.id).inserted { result.append(item) }
            }
        }
        return result
    }
    private func join(_ item: ExtraTrack) {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await session.site("/api/enrollments", "PUT", ["program_id": item.mine["program_id"], "batch_id": item.mine["batch_id"], "track_id": .string(item.track.id)])
                good = true; note = "وصل طلبك إلى مدير البرنامج."; reload()
            } catch { good = false; note = studentMessage(error) }
        }
    }
}

private struct JoinForm: View {
    let program: JSON, data: JSON
    let sent: () -> Void
    @EnvironmentObject private var session: Session
    @State private var batch: String?
    @State private var track: String?
    @State private var busy = false
    @State private var error: String?
    private var batches: [JSON] { data["batches"].rows.filter { $0["program_id"].text == program.id } }
    private var tracks: [JSON] {
        var seen: Set<String> = []
        return data["tracks"].rows.filter { t in
            t["program_id"].text == program.id && (t["batch_id"].text.isEmpty || t["batch_id"].text == batch) && seen.insert(t.id).inserted
        }
    }
    var body: some View {
        let missing = [batches.isEmpty || batch != nil ? nil : "الدفعة", tracks.isEmpty || track != nil ? nil : "المسار"].compactMap { $0 }
        Page {
            Text("طلب انضمام").font(Palette.font(13, bold: true)).foregroundStyle(Palette.greenDeep).padding(.top, 12)
            Text(program["name"].text).font(Palette.font(22, bold: true)).foregroundStyle(Palette.ink)
            if let error { NoticeLine(text: error, good: false) }
            if batches.isEmpty && tracks.isEmpty {
                Text("يُرسل طلبك إلى مدير البرنامج ليعتمده.").font(Palette.font(15)).foregroundStyle(Palette.muted)
            } else {
                FormGroup(title: "مكانك في البرنامج") {
                    if !batches.isEmpty { PickerField(label: "الدفعة", choices: batches.map { Choice(id: $0.id, name: $0["name"].text) }, value: batch) { batch = $0; track = nil } }
                    if !tracks.isEmpty { PickerField(label: "المسار", choices: tracks.map { Choice(id: $0.id, name: $0["name"].text) }, value: track) { track = $0 } }
                }
            }
            PrimaryButton(title: missing.isEmpty ? "أرسل الطلب" : "ينقص: " + missing.joined(separator: "، "), icon: "paperplane", busy: busy, action: send)
                .disabled(busy || !missing.isEmpty).opacity(missing.isEmpty ? 1 : 0.55).accessibilityIdentifier("join.send")
        }
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        .onAppear { if batches.count == 1 { batch = batches[0].id } }
    }
    private func send() {
        busy = true; error = nil
        Task {
            defer { busy = false }
            do {
                try await session.site("/api/enrollments", "PUT", ["program_id": .string(program.id), "batch_id": batch.json, "track_id": track.json,
                                                                    "coupon_code": .null, "payment_method": .null, "payment_ref": .null])
                sent()
            } catch { self.error = studentMessage(error) }
        }
    }
}

// MARK: - The track still to choose

/// Asks the server only when the enrolments say a choice may be waiting.
@MainActor final class RequiredTrack: ObservableObject {
    static let shared = RequiredTrack()
    @Published var value: JSON = .null
    func check(_ session: Session) async {
        guard !session.demo else { value = .null; return }
        let programs = session.account["programs"].rows
        let undecided = programs.contains {
            $0["enrollment_status"].text == "APPROVED" && $0["track_name"].text.isEmpty && $0["track_description"].text.hasPrefix("لم يُحدد مسارك")
        }
        let slices = Dictionary(grouping: programs.filter { !$0["batch_name"].text.isEmpty && !$0["track_name"].text.isEmpty }) { $0["program_id"].text + "/" + $0["batch_name"].text }
        let twice = slices.values.contains { Set($0.map { $0["track_name"].text }).count > 1 }
        guard undecided || twice else { value = .null; return }
        let owner = session.token
        guard let data = try? await session.site("/api/mobile/student?view=programs"), session.token == owner else { return }
        value = data["required"]
    }
}

/// Until a track is chosen its lessons do not show, so the choice comes first on the home screen.
struct RequiredTrackCard: View {
    let required: JSON
    var chosen: () -> Void = {}
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var library: LessonLibrary
    @State private var picked: String?
    @State private var busy = false
    @State private var confirming = false
    @State private var error: String?
    private var track: JSON? { required["tracks"].rows.first { $0.id == picked } }
    var body: some View {
        Paper {
            HStack(spacing: 12) {
                Image(systemName: "arrow.triangle.branch").font(.system(size: 19, weight: .semibold)).foregroundStyle(Palette.brand)
                    .frame(width: 44, height: 44).background(Palette.indigoSoft, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("اختر مسارك لتظهر دروسه").font(Palette.font(17, bold: true)).foregroundStyle(Palette.ink)
                    Text([required["program_name"].text, required["batch_name"].text].filter { !$0.isEmpty }.joined(separator: " · ")).font(Palette.font(13)).foregroundStyle(Palette.muted)
                }
            }
            ForEach(required["tracks"].rows) { t in
                let on = picked == t.id
                Button { picked = t.id } label: {
                    HStack(spacing: 10) {
                        Image(systemName: on ? "largecircle.fill.circle" : "circle").foregroundStyle(on ? Palette.brand : Palette.muted)
                        Text(t["name"].text).font(Palette.font(16, bold: true)).foregroundStyle(on ? Palette.brand : Palette.ink)
                        Spacer(minLength: 0)
                    }.padding(.horizontal, 14).frame(minHeight: 50).background(on ? Palette.indigoSoft : Palette.canvas, in: RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
            if let error { NoticeLine(text: error, good: false) }
            PrimaryButton(title: "اعتمد المسار", icon: "checkmark", busy: busy) { confirming = true }.disabled(picked == nil || busy).opacity(picked == nil ? 0.55 : 1)
        }
        .alert("اعتماد المسار؟", isPresented: $confirming) {
            Button("نعم، هذا مساري") { save() }
            Button("أراجع", role: .cancel) {}
        } message: { Text("تختار «\(track?["name"].text ?? "")». تغييره لاحقًا يحتاج إلى طلب من إدارة البرنامج.") }
    }
    private func save() {
        guard let track else { return }
        busy = true; error = nil
        var body: [String: JSON] = ["enrollment_id": track["enrollment_id"], "track_id": .string(track.id)]
        if required["conflict"].flag { body["resolve_cohort_conflict"] = .bool(true) }
        Task {
            defer { busy = false }
            do {
                try await session.site("/api/enrollments/select-track", "POST", body)
                RequiredTrack.shared.value = .null
                try? await session.refresh()
                await library.load(session)
                chosen()
            } catch { self.error = studentMessage(error) }
        }
    }
}

/// Under an open program card: make it the active one, or ask to leave its track.
struct ProgramCardActions: View {
    let program: JSON
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var library: LessonLibrary
    @State private var busy = false
    @State private var leaving = false
    @State private var reason = ""
    @State private var sent = false
    @State private var note: String?
    @State private var good = true
    private var several: Bool {
        Set(session.account["programs"].rows.filter { $0["enrollment_status"].text == "APPROVED" }.map { $0["program_id"].text }).count > 1
    }
    var body: some View {
        if program["enrollment_status"].text == "APPROVED" {
            if several && !program["is_active"].flag {
                OutlineButton(title: "اجعله برنامجي النشط", icon: "star") { activate() }.disabled(busy)
            }
            if !program["track_name"].text.isEmpty {
                if sent || program["withdraw_pending"].flag {
                    Text("طلب انسحابك من المسار قيد المراجعة.").font(Palette.font(13)).foregroundStyle(Palette.amber)
                } else {
                    Button("طلب الانسحاب من المسار") { leaving = true }.font(Palette.font(14)).foregroundStyle(Palette.muted).frame(minHeight: 44).disabled(busy).accessibilityIdentifier("program.leave")
                        .alert("الانسحاب من «\(program["track_name"].text)»", isPresented: $leaving) {
                TextField("السبب (اختياري)", text: $reason)
                Button("أرسل الطلب", role: .destructive) { leave() }
                Button("إلغاء", role: .cancel) {}
            } message: { Text("يراجع مدير البرنامج طلبك، ويبقى مسارك كما هو حتى يُعتمد.") }
                }
            }
            if let note { NoticeLine(text: note, good: good) }
        }
    }
    private func activate() {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await session.site("/api/me/active-program", "POST", ["program_id": program["program_id"]])
                good = true; note = "صار برنامجك النشط."
                try? await session.refresh()
                await library.load(session)
                await MotivationCenter.shared.refresh(session)
            } catch { good = false; note = studentMessage(error) }
        }
    }
    private func leave() {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await session.site("/api/track-withdrawal", "POST", ["enrollment_id": program["enrollment_id"], "reason": .string(String(reason.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500)))])
                sent = true; note = nil
                try? await session.refresh()
            } catch { good = false; note = studentMessage(error) }
        }
    }
}

// MARK: - My data and password

struct EditMyDataScreen: View {
    @EnvironmentObject private var session: Session
    @State private var ready = false
    @State private var name = ""
    @State private var country = ""
    @State private var birth = ""
    @State private var whatsapp = ""
    @State private var telegram = ""
    @State private var current = ""
    @State private var next = ""
    @State private var again = ""
    @State private var busy = false
    @State private var note: String?
    @State private var good = true
    private var changing: Bool { !(current + next + again).isEmpty }
    private var birthText: String { birth.trimmingCharacters(in: .whitespaces) }
    private var problem: String? {
        if name.trimmingCharacters(in: .whitespaces).count < 3 { return "الاسم" }
        if !birthText.isEmpty && (birthText.count != 10 || planDate(birthText) == nil) { return "تاريخ ميلاد مثل 2009-04-12" }
        guard changing else { return nil }
        if current.isEmpty { return "كلمة المرور الحالية" }
        if next.count < 8 { return "كلمة مرور جديدة من 8 خانات فأكثر" }
        return next == again ? nil : "تطابق كلمتي المرور"
    }
    var body: some View {
        Page {
            if let note { NoticeLine(text: note, good: good) }
            FormGroup(title: "بياناتي") {
                FormField(text: $name, label: "الاسم الكامل")
                FormField(text: $country, label: "الدولة")
                FormField(text: $birth, label: "تاريخ الميلاد", keyboard: .numbersAndPunctuation, hint: "مثل 2009-04-12")
            }
            FormGroup(title: "التواصل") {
                FormField(text: $whatsapp, label: "واتساب", keyboard: .phonePad, hint: "مع رمز الدولة، دون أصفار في أوله")
                FormField(text: $telegram, label: "تيليجرام", keyboard: .asciiCapable, hint: "مع @ أو بدونها")
            }
            FormGroup(title: "كلمة المرور (اتركها فارغة إن لم تغيّرها)") {
                SecureField("الحالية", text: $current).textContentType(.password).fieldStyle()
                SecureField("الجديدة", text: $next).textContentType(.newPassword).fieldStyle()
                SecureField("أعد كتابة الجديدة", text: $again).textContentType(.newPassword).fieldStyle()
            }
            Text("البريد والرقم الأكاديمي والجنس تعدّلها إدارة البرنامج.").font(Palette.font(13)).foregroundStyle(Palette.muted)
            PrimaryButton(title: problem.map { "ينقص: " + $0 } ?? "احفظ", icon: "checkmark", busy: busy, action: save)
                .disabled(busy || problem != nil).opacity(problem == nil ? 1 : 0.55).accessibilityIdentifier("mydata.save")
        }
        .navigationTitle("تعديل بياناتي").navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: fill)
    }
    private func fill() {
        guard !ready else { return }
        ready = true
        let user = session.user
        name = user["full_name"].text; country = user["country"].text; birth = String(user["birth_date"].text.prefix(10))
        whatsapp = user["whatsapp"].text; telegram = user["telegram_id"].text
    }
    private func save() {
        busy = true; note = nil
        let path = "/api/users/" + session.userID, password = changing
        func clean(_ text: String) -> JSON { .string(text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        let body: [String: JSON] = ["full_name": clean(name), "country": clean(country), "whatsapp": clean(whatsapp), "telegram_id": clean(telegram), "birth_date": birthText.nonempty.json]
        Task {
            defer { busy = false }
            do {
                try await session.site(path, "PATCH", body)
                if password { try await session.site(path + "/password", "POST", ["current": .string(current), "next": .string(next)]) }
                current = ""; next = ""; again = ""
                good = true; note = password ? "حُفظت بياناتك وكلمة مرورك." : "حُفظت بياناتك."
                try? await session.refresh()
            } catch { good = false; note = studentMessage(error) }
        }
    }
}

// MARK: - Messages

/// The server lists only the student's own staff and batch mates.
struct StudentMessagesScreen: View {
    @EnvironmentObject private var session: Session
    @StateObject private var load = SiteLoad()
    @State private var searching = false
    @State private var opened: OpenedChat?
    @State private var problem: String?
    private let path = "/api/conversations"
    var body: some View {
        Page {
            if let problem { NoticeLine(text: problem, good: false) }
            OutlineButton(title: "محادثة جديدة", icon: "square.and.pencil") { problem = nil; searching = true }.accessibilityIdentifier("messages.new")
            SiteState(load: load, retry: { Task { await load.load(session, path) } }) { data in
                let list = data["conversations"].rows
                if list.isEmpty { EmptyState(title: "لا رسائل بعد", subtitle: "راسل مشرفك أو زميلًا في دفعتك.", icon: "message") }
                ForEach(list) { c in
                    let title = conversationTitle(c)
                    NavigationLink { ChannelTermsGate { StudentChatScreen(id: c.id, title: title, peerID: c["other_id"].text.nonempty, withStudent: c["other_role"].text == "STUDENT") } } label: { person(title, c["last_message"].text.nonempty ?? "لا رسائل بعد") }
                        .buttonStyle(PressStyle()).accessibilityIdentifier("messages.\(c.id)")
                }
            }
        }
        .navigationTitle("الرسائل").navigationBarTitleDisplayMode(.inline)
        .task {
            while !Task.isCancelled {
                await load.load(session, path)
                try? await Task.sleep(nanoseconds: 20_000_000_000)
            }
        }
        .refreshable { await load.load(session, path) }
        .sheet(isPresented: $searching) { PeopleSearch { hit in searching = false; start(hit) } }
        .navigationDestination(item: $opened) { chat in ChannelTermsGate { StudentChatScreen(id: chat.id, title: chat.title, peerID: chat.peerID, withStudent: chat.student) } }
    }
    private func start(_ hit: JSON) {
        Task {
            do {
                let result = try await session.site("/api/conversations", "POST", ["user_id": .string(hit.id)])
                guard let id = result["conversation"].id.nonempty ?? result.id.nonempty else { throw APIError.invalidResponse }
                opened = OpenedChat(id: id, title: hit["full_name"].text, peerID: hit.id, student: hit["role"].text == "STUDENT")
            } catch { problem = studentMessage(error) }
        }
    }
}

private struct OpenedChat: Identifiable, Hashable { let id: String, title: String, peerID: String, student: Bool }

@MainActor private func person(_ name: String, _ detail: String) -> some View {
    HStack(spacing: 12) {
        StaffAvatar(name: name, size: 44)
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink).lineLimit(1)
            Text(detail).font(Palette.font(13)).foregroundStyle(Palette.muted).lineLimit(1)
        }
        Spacer(minLength: 0)
    }.padding(14).background(Palette.paper, in: RoundedRectangle(cornerRadius: 20)).contentShape(Rectangle())
}

private struct PeopleSearch: View {
    let onPick: (JSON) -> Void
    @EnvironmentObject private var session: Session
    @State private var query = ""
    @State private var hits: [JSON] = []
    @State private var searched = false
    private let roles = ["STUDENT": "طالب", "SUPERVISOR": "مشرف", "PROGRAM_MANAGER": "مدير برنامج", "SUPER_ADMIN": "الإدارة العامة"]
    var body: some View {
        Page {
            Text("محادثة جديدة").font(Palette.font(21, bold: true)).foregroundStyle(Palette.ink).padding(.top, 14)
            TextField("اكتب حرفين من الاسم…", text: $query).fieldStyle().accessibilityIdentifier("messages.search")
            ForEach(hits) { hit in
                Button { onPick(hit) } label: { person(hit["full_name"].text, roles[hit["role"].text] ?? "") }.buttonStyle(PressStyle())
            }
            if searched && hits.isEmpty { Text("لا نتائج ضمن من يمكنك مراسلتهم.").font(Palette.font(14)).foregroundStyle(Palette.muted) }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .task(id: query) {
            let text = query.trimmingCharacters(in: .whitespaces)
            searched = false
            guard text.count >= 2 else { hits = []; return }
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            let found = (try? await session.site(apiQuery("/api/users/search", ["q": text])))?["users"].rows ?? []
            guard !Task.isCancelled else { return }
            hits = found; searched = true
        }
    }
}

struct StudentChatScreen: View {
    let id: String, title: String
    /// The other person, when the list already told us; otherwise read from their messages.
    var peerID: String? = nil
    var withStudent = false
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var reporting: JSON?
    @State private var blocking = false
    @State private var thanks: String?
    @StateObject private var load = SiteLoad()
    @State private var text = ""
    @State private var sending = false
    @State private var problem: String?
    private var path: String { apiQuery("/api/messages", ["conversation_id": id]) }
    private var theirs: [JSON] { load.value["messages"].rows.filter { $0["sender_id"].text != session.userID } }
    /// A plain string: interpolated straight into a label, SwiftUI wraps the name in invisible direction marks.
    private var blockTitle: String { "حظر " + title }
    /// Only a fellow student can be blocked: a supervisor must always be able to reach the student.
    private var blockable: String? {
        guard withStudent || theirs.contains(where: { $0["sender_role"].text == "STUDENT" }) else { return nil }
        return peerID ?? theirs.last?["sender_id"].text.nonempty
    }
    var body: some View {
        let messages = load.value["messages"].rows
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 8) {
                    if load.value.exists && messages.isEmpty { EmptyState(title: "ابدأ المحادثة", subtitle: "اكتب رسالتك الأولى بالأسفل.", icon: "message") }
                    if !load.value.exists {
                        if let error = load.error { NoticeLine(text: error, good: false) } else { SkeletonRows(rows: 3) }
                    }
                    ForEach(messages) { m in bubble(m).id(m.id) }
                }.padding(16).frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.bottom).scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.count) { _, _ in if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } } }
        }
        .background(Palette.canvas)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                if let problem { NoticeLine(text: problem, good: false) }
                if let thanks { NoticeLine(text: thanks) }
                HStack(spacing: 8) {
                    TextField("اكتب رسالة…", text: $text, axis: .vertical).lineLimit(1...5).font(Palette.font(16)).padding(12)
                        .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 20)).accessibilityIdentifier("chat.input")
                    Button(action: send) {
                        Image(systemName: "paperplane.fill").foregroundStyle(.white).frame(width: 50, height: 50).background(Palette.brand, in: Circle()).opacity(sending ? 0.5 : 1)
                    }.disabled(sending || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty).accessibilityLabel("إرسال").accessibilityIdentifier("chat.send")
                }
            }.padding(.horizontal, 12).padding(.vertical, 8).background(Palette.paper)
        }
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
        .toolbar {
            if blockable != nil || !theirs.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        if let last = theirs.last { Button { reporting = last } label: { Label("الإبلاغ عن آخر رسالة", systemImage: "flag") } }
                        if blockable != nil { Button(role: .destructive) { blocking = true } label: { Label(blockTitle, systemImage: "hand.raised") } }
                    } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("خيارات المحادثة").accessibilityIdentifier("chat.options")
                }
            }
        }
        .sheet(item: $reporting) { message in
            ReportMessageSheet(name: title, footer: "يصل البلاغ إلى إدارة المنصة وحدها وتراجعه خلال 24 ساعة، ولا يعرف صاحب الرسالة من أبلغ.") { reason, note in report(message, reason, note) }
        }
        .confirmationDialog(blockTitle + "؟", isPresented: $blocking, titleVisibility: .visible) {
            Button("حظر", role: .destructive) { block() }
            Button("إلغاء", role: .cancel) {}
        } message: { Text("تختفي المحادثة ولا تصلك رسائله. يمكنك رفع الحظر من «ملفي الأكاديمي».") }
        .task {
            while !Task.isCancelled {
                await load.load(session, path)
                try? await Task.sleep(nanoseconds: 8_000_000_000)
            }
        }
    }
    private func bubble(_ m: JSON) -> some View {
        let mine = m["sender_id"].text == session.userID
        return VStack(alignment: .leading, spacing: 3) {
            Text(m["body"].text).font(Palette.font(16)).foregroundStyle(mine ? .white : Palette.ink)
            Text(relativeTime(m["created_at"].double)).font(Palette.font(11)).foregroundStyle(mine ? .white.opacity(0.75) : Palette.muted)
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(mine ? Color(hex: 0x4A3E97) : Palette.paper, in: RoundedRectangle(cornerRadius: 18))
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 18))
        .contextMenu {
            Button { UIPasteboard.general.string = m["body"].text } label: { Label("نسخ", systemImage: "doc.on.doc") }
            if !mine {
                Button { reporting = m } label: { Label("إبلاغ عن الرسالة", systemImage: "flag") }
                if blockable != nil { Button(role: .destructive) { blocking = true } label: { Label(blockTitle, systemImage: "hand.raised") } }
            }
        }
        .frame(maxWidth: .infinity, alignment: mine ? .leading : .trailing).padding(mine ? .trailing : .leading, 44)
    }
    private func report(_ message: JSON, _ reason: String, _ note: String) {
        problem = nil; thanks = nil
        Task {
            do {
                try await session.site("/api/messages", "POST", ["action": .string("report"), "message_id": .string(message.id), "reason": .string(reason), "note": .string(note)])
                Feel.success(); withAnimation { thanks = "وصل بلاغك، شكرًا لك." }
            } catch { Feel.warn(); problem = studentMessage(error) }
        }
    }
    private func block() {
        guard let person = blockable else { return }
        Task {
            do { try await ChannelAPI(session: session).setBlocked(person, true); Feel.success(); dismiss() }
            catch { Feel.warn(); problem = channelErrorText(error) }
        }
    }
    private func send() {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty, !sending else { return }
        sending = true; problem = nil
        Task {
            defer { sending = false }
            do {
                try await session.site("/api/messages", "POST", ["conversation_id": .string(id), "body": .string(words)])
                text = ""
                if session.demo {
                    let mine: JSON = .object(["id": .string(UUID().uuidString), "sender_id": .string(session.userID), "body": .string(words), "created_at": .number(Date().timeIntervalSince1970)])
                    load.value = .object(["messages": .array(load.value["messages"].rows + [mine])])
                } else { await load.load(session, path) }
            } catch { problem = studentMessage(error) }
        }
    }
}

// MARK: - Study room

/// «ديوان المذاكرة»: up to four friends in one quiet timed sitting; no points, as on the website.
struct StudyRoomScreen: View {
    @EnvironmentObject private var session: Session
    @StateObject private var load = SiteLoad()
    @State private var skew: Double = 0
    @State private var query = ""
    @State private var picked: [String] = []
    @State private var minutes = 45
    @State private var busy = false
    @State private var ending = false
    @State private var note: String?
    @State private var good = true
    private let path = "/api/mobile/student?view=study"
    private func length(_ n: Int) -> String { arabicCount(n, one: "دقيقة", two: "دقيقتان", few: "دقائق", many: "دقيقة") }
    var body: some View {
        Page {
            if let note { NoticeLine(text: note, good: good) }
            SiteState(load: load, retry: { Task { await reload() } }) { data in
                let active = data["active"]
                if active.exists && active["ends_at"].double > Date().timeIntervalSince1970 + skew { sitting(active, data["members"].rows) }
                else { invitations(data["invitations"].rows); planner(data["peers"].rows) }
            }
        }
        .navigationTitle("ديوان المذاكرة").navigationBarTitleDisplayMode(.inline)
        .task {
            while !Task.isCancelled {
                await reload()
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
        .alert("إنهاء الجلسة؟", isPresented: $ending) {
            Button("إنهاء", role: .destructive) {
                act("انتهت الجلسة. بارك الله في وقتكم.", apiQuery("/api/study-sessions", ["id": load.value["active"].id]), "DELETE", nil)
            }
            Button("نكمل", role: .cancel) {}
        } message: { Text("تنتهي الجلسة عند كل من فيها.") }
    }
    private func reload() async {
        await load.load(session, path)
        if load.value["server_now"].double > 0 { skew = load.value["server_now"].double - Date().timeIntervalSince1970 }
    }
    private func sitting(_ active: JSON, _ members: [JSON]) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { moment in
            let left = max(0, Int(active["ends_at"].double - moment.date.timeIntervalSince1970 - skew))
            let total = max(1, active["duration_min"].int * 60)
            VStack(spacing: 10) {
                Text(left > 0 ? "جلسة جارية" : "انتهى الوقت").font(Palette.font(14, bold: true)).foregroundStyle(Palette.onPurple)
                Text(String(format: "%d:%02d", left / 60, left % 60)).font(Palette.font(56, bold: true)).monospacedDigit().foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.6).environment(\.layoutDirection, .leftToRight)
                ProgressView(value: Double(min(total, max(0, total - left))), total: Double(total)).tint(Palette.green)
                Text(members.map { $0["full_name"].text }.joined(separator: "، ")).font(Palette.font(15)).foregroundStyle(.white.opacity(0.92)).multilineTextAlignment(.center)
                Button("إنهاء الجلسة") { ending = true }.font(Palette.font(15, bold: true)).foregroundStyle(.white).frame(minHeight: 44).disabled(busy)
            }
            .frame(maxWidth: .infinity).padding(24).background(Palette.hero).clipShape(RoundedRectangle(cornerRadius: 30))
        }
    }
    @ViewBuilder private func invitations(_ rows: [JSON]) -> some View {
        if !rows.isEmpty { SectionHeading(title: "دعوات وصلتك") }
        ForEach(rows) { i in
            let target = apiQuery("/api/study-invitations", ["id": i.id])
            VStack(alignment: .leading, spacing: 8) {
                Text(i["from_name"].text).font(Palette.font(16, bold: true)).foregroundStyle(Palette.greenDeep)
                Text("يدعوك إلى جلسة مدتها \(length(i["duration_min"].int))").font(Palette.font(15)).foregroundStyle(Palette.ink)
                HStack(spacing: 10) {
                    Button { act(nil, target, "PATCH", ["status": .string("ACCEPTED")]) } label: {
                        Text("أنضم").font(Palette.font(15, bold: true)).foregroundStyle(.white).padding(.horizontal, 24).frame(minHeight: 44).background(Color(hex: 0x3B7D2A), in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(PressStyle())
                    Button("أعتذر") { act(nil, target, "PATCH", ["status": .string("REJECTED")]) }.font(Palette.font(15)).foregroundStyle(Palette.muted).frame(minWidth: 60, minHeight: 44)
                }.disabled(busy)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(16).background(Palette.greenSoft, in: RoundedRectangle(cornerRadius: 22))
        }
    }
    @ViewBuilder private func planner(_ peers: [JSON]) -> some View {
        SectionHeading(title: "جلسة جديدة", subtitle: "اختر المدة ومن تدعو (حتى أربعة). تبدأ حين يقبل أولهم.")
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) { ForEach([25, 45, 60, 90], id: \.self) { m in FilterPill(title: length(m), selected: minutes == m) { minutes = m } } }
        }
        TextField("ابحث عن زميل…", text: $query).fieldStyle().accessibilityIdentifier("study.search")
        let shown = Array(peers.filter { picked.contains($0.id) || query.isEmpty || matchesSearch(query, $0["full_name"].text, $0["academic_number"].text) }.prefix(40))
        if shown.isEmpty { EmptyState(title: "لا زملاء بهذا الاسم", subtitle: "جرّب جزءًا آخر من الاسم.", icon: "person.2") }
        ForEach(shown) { p in
            let on = picked.contains(p.id)
            Button {
                if on { picked.removeAll { $0 == p.id } } else if picked.count < 4 { picked.append(p.id) }
            } label: {
                HStack(spacing: 12) {
                    StaffAvatar(name: p["full_name"].text, size: 38)
                    Text(p["full_name"].text).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: on ? "checkmark.square.fill" : "square").font(.system(size: 20)).foregroundStyle(on ? Palette.brand : Palette.muted)
                }.padding(.horizontal, 12).padding(.vertical, 8).background(on ? Palette.indigoSoft : Palette.paper, in: RoundedRectangle(cornerRadius: 16))
            }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("study.peer.\(p.id)")
        }
        PrimaryButton(title: picked.isEmpty ? "اختر زميلًا أولًا" : "أرسل الدعوة", icon: "paperplane", busy: busy) {
            act("وصلت الدعوة إلى زملائك، وتبدأ الجلسة حين يقبل أولهم.", "/api/study-invitations", "POST",
                ["duration_minutes": .number(Double(minutes)), "to_users": .array(picked.map { JSON.string($0) })]) { picked = [] }
        }.disabled(picked.isEmpty || busy).opacity(picked.isEmpty ? 0.55 : 1).accessibilityIdentifier("study.send")
    }
    private func act(_ done: String?, _ path: String, _ method: String, _ body: [String: JSON]?, then: @escaping () -> Void = {}) {
        busy = true; note = nil
        Task {
            defer { busy = false }
            do { try await session.site(path, method, body); good = true; note = done; then(); await reload() }
            catch { good = false; note = studentMessage(error) }
        }
    }
}
