import SwiftUI

/*
 * Supervisor groups (GroupsUi.kt): a small chat a supervisor runs with their
 * OWN students — all of them, a batch or track, or a hand-picked few. The
 * program's managers and the administration can always open and moderate them.
 */

struct GroupCreateScreen: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var setup: JSON = .null
    @State private var error: String?
    @State private var program: String?
    @State private var supervisor: String?
    @State private var supervisorStudents: [JSON]?
    @State private var batch: String?
    @State private var track: String?
    @State private var name = ""
    @State private var details = ""
    @State private var announcements = false
    @State private var pickAll = true
    @State private var picked: Set<String> = []
    @State private var busy = false
    @State private var notice: String?
    private var api: ChannelAPI { ChannelAPI(session: session) }

    var body: some View {
        let programs = setup["programs"].rows
        let current = programs.first { $0.id == program } ?? programs.first
        let managerMode = setup["role"].text.nonempty.map { $0 != "SUPERVISOR" } ?? false
        let source = managerMode ? (supervisorStudents ?? []) : (current?["students"].rows ?? [])
        let pool = source.filter { (batch == nil || $0["batch_id"].text == batch) && (track == nil || $0["track_id"].text == track) }
        Form {
            if let current {
                Section("أين") {
                    if programs.count > 1 {
                        Picker("البرنامج", selection: Binding(get: { current.id }, set: { program = $0; batch = nil; track = nil; supervisor = nil; picked = [] })) {
                            ForEach(programs) { Text($0["name"].text).tag($0.id) }
                        }
                    }
                    if managerMode {
                        Picker("المشرف الذي تتبع له", selection: Binding(get: { supervisor ?? "" }, set: { supervisor = $0.isEmpty ? nil : $0; picked = [] })) {
                            Text("اختر").tag("")
                            ForEach(current["supervisors"].rows) { Text($0["name"].text).tag($0.id) }
                        }
                    }
                    if !current["batches"].rows.isEmpty {
                        Picker("الدفعة", selection: Binding(get: { batch ?? "" }, set: { batch = $0.isEmpty ? nil : $0; track = nil; picked = [] })) {
                            Text("كل طلابي في البرنامج").tag("")
                            ForEach(current["batches"].rows) { Text($0["name"].text).tag($0.id) }
                        }
                    }
                    let tracks = current["tracks"].rows.filter { batch == nil || $0["batch_id"].text.isEmpty || $0["batch_id"].text == batch }
                    if !tracks.isEmpty {
                        Picker("المسار", selection: Binding(get: { track ?? "" }, set: { track = $0.isEmpty ? nil : $0; picked = [] })) {
                            Text("كل المسارات").tag("")
                            ForEach(tracks) { Text($0["name"].text).tag($0.id) }
                        }
                    }
                }
                Section {
                    TextField("اسم المجموعة", text: $name).accessibilityIdentifier("group.name")
                    TextField("وصف قصير (اختياري)", text: $details, axis: .vertical).lineLimit(2...4)
                    Toggle(isOn: $announcements) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("للإعلانات فقط")
                            Text("يكتب المشرف وحده، ويقرأ الطلاب ويتفاعلون.").font(Palette.font(12)).foregroundStyle(Palette.muted)
                        }
                    }.tint(Palette.brand)
                } header: { Text("المجموعة") } footer: { Text("مثل: حلقة الحفظ، متابعة الأسبوع…") }
                Section {
                    Picker("الأعضاء", selection: $pickAll) {
                        Text("كل طلابي (\(pool.count))").tag(true)
                        Text("أختارهم بنفسي").tag(false)
                    }.pickerStyle(.segmented)
                    if !pickAll {
                        ForEach(pool) { student in
                            Button { toggle(student.id) } label: {
                                HStack {
                                    StaffAvatar(name: student["name"].text, size: 34)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(student["name"].text).foregroundStyle(Palette.ink)
                                        if !student["academic_number"].text.isEmpty { Text(student["academic_number"].text).font(Palette.font(11)).foregroundStyle(Palette.muted) }
                                    }
                                    Spacer()
                                    Image(systemName: picked.contains(student.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(picked.contains(student.id) ? Palette.greenDeep : Palette.sand)
                                }
                            }
                        }
                    }
                    if pool.isEmpty && (!managerMode || supervisor != nil) {
                        Text(managerMode && supervisorStudents == nil ? "جارٍ تحميل طلاب المشرف…" : "لا طلاب مسندين في هذا النطاق بعد.").foregroundStyle(Palette.muted)
                    }
                } header: { Text("الأعضاء") } footer: {
                    Text(pickAll ? "ينضم تلقائيًا كل طالب يُسند إليك لاحقًا في هذا النطاق." : "اختر من طلابك؛ \(picked.count) مختار.")
                }
                Section {
                    if let notice { Text(notice).foregroundStyle(Palette.danger) }
                    StaffButton(title: busy ? "جارٍ الإنشاء…" : "إنشاء المجموعة", icon: "person.3.sequence", tone: Palette.greenFill, busy: busy,
                                enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty && !pool.isEmpty && (pickAll || !picked.isEmpty) && (!managerMode || supervisor != nil)) {
                        create(programID: current.id)
                    }.listRowBackground(Color.clear).accessibilityIdentifier("group.create")
                }
            } else if let error {
                Text(error).foregroundStyle(Palette.danger)
            } else if setup.exists {
                Text("تُنشأ المجموعات داخل برنامج أنت مشرف فيه.").foregroundStyle(Palette.muted)
            } else {
                HStack { Spacer(); ProgressView(); Spacer() }
            }
        }
        .scrollContentBackground(.hidden).background(Palette.canvas)
        .font(Palette.font(15)).scrollContentBackground(.hidden).background(Palette.canvas)
        .navigationTitle("مجموعة جديدة").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task {
            do { setup = try await api.get(["view": "group_setup"]) } catch { self.error = error.localizedDescription }
        }
        .task(id: "\(program ?? ""):\(supervisor ?? "")") {
            supervisorStudents = nil
            guard let supervisor, let id = program ?? setup["programs"].rows.first?.id else { return }
            supervisorStudents = (try? await api.get(["view": "group_students", "program_id": id, "supervisor_id": supervisor]))?["students"].rows ?? []
        }
    }
    private func toggle(_ id: String) { if picked.contains(id) { picked.remove(id) } else { picked.insert(id) } }
    private func create(programID: String) {
        busy = true; notice = nil
        Task {
            defer { busy = false }
            do {
                var fields: [String: JSON] = ["program_id": .string(programID), "name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)),
                                              "description": .string(details.trimmingCharacters(in: .whitespacesAndNewlines)), "announcements_only": .bool(announcements),
                                              "supervisor_id": supervisor.map { .string($0) } ?? .null, "batch_id": batch.map { .string($0) } ?? .null,
                                              "track_id": track.map { .string($0) } ?? .null]
                fields["member_ids"] = pickAll ? .null : .array(picked.sorted().map { .string($0) })
                let result = try await api.post("create_group", fields)
                await ChannelHub.shared.refresh(session)
                dismiss()
                if let id = result.id.nonempty { ChannelHub.shared.requestedChannel = id }
            } catch { notice = error.localizedDescription }
        }
    }
}

/// Opened from a group's info page: the group owner changes who is in it.
struct GroupMembersScreen: View {
    @ObservedObject var store: ChatStore
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var all = true
    @State private var pool: [JSON]?
    @State private var picked: Set<String> = []
    @State private var query = ""
    @State private var busy = false
    @State private var notice: String?
    private var api: ChannelAPI { ChannelAPI(session: session) }
    var body: some View {
        List {
            if let pool {
                Section {
                    Picker("الأعضاء", selection: $all) {
                        Text("كل طلابي (\(pool.count))").tag(true)
                        Text("المختارون (\(picked.count))").tag(false)
                    }.pickerStyle(.segmented)
                }
                if all {
                    Text("كل طالب مسند إليك في نطاق المجموعة عضو فيها تلقائيًا.").foregroundStyle(Palette.muted)
                } else {
                    Section {
                        TextField("ابحث باسم الطالب…", text: $query)
                        ForEach(pool.filter { matchesSearch(query, $0["name"].text, $0["academic_number"].text) }) { student in
                            Button { if picked.contains(student.id) { picked.remove(student.id) } else { picked.insert(student.id) } } label: {
                                HStack {
                                    Text(student["name"].text).foregroundStyle(Palette.ink)
                                    Spacer()
                                    Image(systemName: picked.contains(student.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(picked.contains(student.id) ? Palette.greenDeep : Palette.sand)
                                }
                            }
                        }
                    }
                }
                Section {
                    if let notice { Text(notice).foregroundStyle(Palette.danger) }
                    StaffButton(title: busy ? "جارٍ الحفظ…" : "حفظ الأعضاء", tone: Palette.greenFill, busy: busy, enabled: all || !picked.isEmpty) { save() }
                        .listRowBackground(Color.clear)
                }
            } else {
                HStack { Spacer(); ProgressView(); Spacer() }
            }
        }
        .font(Palette.font(15)).scrollContentBackground(.hidden).background(Palette.canvas)
        .navigationTitle("أعضاء المجموعة").navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                let value = try await api.get(["view": "group_members", "id": store.channelID])
                all = value["all"].exists ? value["all"].flag : true
                pool = value["students"].rows
                picked = Set(value["picked"].rows.map(\.text))
            } catch { notice = error.localizedDescription; pool = [] }
        }
    }
    private func save() {
        busy = true; notice = nil
        Task {
            defer { busy = false }
            do {
                _ = try await api.post("group_members", ["channel_id": .string(store.channelID), "member_ids": .array(all ? [] : picked.sorted().map { .string($0) })])
                store.refreshMeta()
                await ChannelHub.shared.refresh(session)
                dismiss()
            } catch { notice = error.localizedDescription }
        }
    }
}
