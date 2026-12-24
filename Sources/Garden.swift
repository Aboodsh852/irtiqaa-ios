import SwiftUI
import WebKit

/*
 * «بستاني»: the website's 3D garden, packed offline (the same build the
 * Android app ships in assets/garden), drawn in a WKWebView, with every
 * control native around it (GardenUi.kt). The page talks back through the
 * "Garden" bridge: ready, drawn, select/pick, cell, error.
 */

/// A student's garden for their program manager or the super admin: the same scene, read only.
struct StaffGardenScreen: View {
    let studentID: String
    var body: some View { GardenScreen(staffStudentID: studentID) }
}

struct GardenScreen: View {
    var hostID: String? = nil
    /// Set when staff open a student's garden (staff-tools view=garden): nothing can be done in it.
    var staffStudentID: String? = nil
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var data: JSON = .null
    @State private var error: String?
    @State private var visiting: String?
    @State private var selected: String?
    @State private var moving: String?
    @State private var drawn = false
    @State private var busy = false
    @State private var toast: String?
    @State private var sheet: GardenSheet?
    @State private var tick = 0
    @State private var confirmUproot: JSON?
    @State private var gifting: JSON?
    @StateObject private var bridge = GardenBridge()

    enum GardenSheet: String, Identifiable { case land, peers, visits, dua; var id: String { rawValue } }

    private var garden: JSON { data["garden"] }
    private var state: JSON { garden["state"] }
    private var own: Bool { data["own"].exists ? data["own"].flag : true }
    private var plants: [JSON] { garden["plants"].rows }
    private var now: Double { data["server_now"].double > 0 ? data["server_now"].double : Date().timeIntervalSince1970 }
    private func harvestable(_ p: JSON) -> Bool {
        let mature = p["stage"].int >= max(1, p["species_max_stage"].exists ? p["species_max_stage"].int : 4)
        return mature && ["tree", "legendary"].contains(p["species_category"].text) && p["next_harvest_at"].double <= now
    }

    var body: some View {
        ZStack {
            Color(hex: 0xCFE0EE).ignoresSafeArea()
            GardenWebView(bridge: bridge).ignoresSafeArea()
            if !drawn || !data.exists {
                ZStack {
                    LinearGradient(colors: [Color(hex: 0xDCEBF6), Color(hex: 0xB9D7A8)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                    if let error {
                        VStack(spacing: 12) {
                            Text(error).font(Palette.font(16)).foregroundStyle(Palette.night).multilineTextAlignment(.center)
                            Button("إعادة المحاولة") { tick += 1 }.buttonStyle(.borderedProminent).tint(Palette.logoIndigo)
                        }.padding(28)
                    } else {
                        VStack(spacing: 12) {
                            ErteqaaLoader(size: 52, color: Palette.logoIndigo, accent: Palette.green)
                            Text("يتفتّح بستانك…").font(Palette.font(16, bold: true)).foregroundStyle(Palette.night)
                        }
                    }
                }.transition(.opacity)
            }
            VStack(spacing: 0) {
                topBar
                Spacer()
                if let toast {
                    Text(toast).font(Palette.font(14, bold: true)).foregroundStyle(.white).multilineTextAlignment(.center)
                        .padding(.horizontal, 16).padding(.vertical, 11).background(Palette.night.opacity(0.92), in: Capsule())
                        .padding(.bottom, 8).transition(.move(edge: .bottom).combined(with: .opacity))
                }
                bottomPanel
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: selected)
        .animation(.easeOut(duration: 0.35), value: drawn)
        .animation(.spring(response: 0.35), value: toast)
        .task(id: "\(visiting ?? "me"):\(tick)") { await load() }
        .onAppear { visiting = hostID }
        .onChange(of: bridge.event) { _, event in handle(event) }
        .onChange(of: selected) { _, _ in push() }
        .onChange(of: moving) { _, _ in push() }
        .onChange(of: bridge.ready) { _, _ in push() }
        .sheet(item: $sheet) { which in sheetView(which).presentationDetents([.medium, .large]) }
        .sheet(item: $gifting) { plant in
            NavigationStack {
                GiftComposer(plant: plant, peers: data["peers"].rows, busy: busy) { recipient, message in
                    act("garden_gift", ["plant_id": .string(plant.id), "recipient_id": .string(recipient), "message": .string(message)]) { _ in
                        gifting = nil; selected = nil
                        return "أُهديت \(plant["species_arabic_name"].text)"
                    }
                }.toolbar { ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { gifting = nil } } }
            }.presentationDetents([.medium, .large])
        }
        .confirmationDialog("قلع «\(confirmUproot?["species_arabic_name"].text ?? "النبتة")»؟", isPresented: Binding(get: { confirmUproot != nil }, set: { if !$0 { confirmUproot = nil } }), titleVisibility: .visible) {
            Button("اقلعها", role: .destructive) {
                if let plant = confirmUproot { act("garden_uproot", ["plant_id": .string(plant.id)]) { _ in selected = nil; return "قُلعت النبتة" } }
            }
        } message: { Text("لا يمكن التراجع عن القلع.") }
        .accessibilityIdentifier("garden.screen")
    }

    // MARK: Parts

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                if visiting != hostID { visiting = hostID; selected = nil } else { dismiss() }
            } label: {
                Image(systemName: "chevron.backward").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(.black.opacity(0.25), in: Circle())
            }.accessibilityLabel("رجوع")
            VStack(alignment: .leading, spacing: 1) {
                Text(own ? "بستاني" : "بستان \(data["owner"]["full_name"].text)").font(Palette.font(18, bold: true)).foregroundStyle(.white)
                Text(staffStudentID != nil ? "عرض فقط" : own ? "ينمو مع كل درس تُتمّه" : "زائر · اترك دعاءً من القلب").font(Palette.font(12)).foregroundStyle(.white.opacity(0.92))
            }
            Spacer()
            if data.exists {
                GlassChip(icon: "leaf.fill", text: "\(plants.count)").accessibilityLabel(arabicCount(plants.count, one: "نبتة واحدة", two: "نبتتان", few: "نباتات", many: "نبتة"))
                if own { GlassChip(icon: "star.fill", text: "\(data["owner"]["points"].int)").accessibilityLabel(pointCount(data["owner"]["points"].int)) }
            }
        }
        .padding(.horizontal, 14).padding(.top, 6).padding(.bottom, 26)
        .background(LinearGradient(colors: [.black.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom).ignoresSafeArea(edges: .top))
    }

    @ViewBuilder private var bottomPanel: some View {
        VStack(spacing: 10) {
            if let id = moving ?? selected, let plant = plants.first(where: { $0.id == id }) {
                plantCard(plant)
            }
            if staffStudentID == nil {
            HStack(spacing: 8) {
                if own {
                    let ready = plants.filter(harvestable)
                    DockButton(icon: "basket", title: ready.isEmpty ? "لا ثمار" : "اقطف \(ready.count)", enabled: !ready.isEmpty && !busy) {
                        if let first = ready.first {
                            act("garden_harvest", ["plant_id": .string(first.id)]) { r in "قطفت ثمار \(first["species_arabic_name"].text): \(pointCount(r["reward"].int, plus: true))" }
                        }
                    }
                    DockButton(icon: "hands.and.sparkles", title: "الدعوات", dot: garden["recent_visits"].rows.contains { $0["is_read"].int == 0 }) { sheet = .visits }
                    DockButton(icon: "square.resize", title: "أرضي") { sheet = .land }
                    DockButton(icon: "person.3", title: "زملائي") { sheet = .peers }
                } else {
                    DockButton(icon: "hands.and.sparkles", title: "ادعُ له") { sheet = .dua }
                    DockButton(icon: "house", title: "بستاني") { visiting = hostID; selected = nil }
                }
            }
            }
        }
        .padding(.horizontal, 14).padding(.bottom, 10)
    }

    private func plantCard(_ plant: JSON) -> some View {
        let maxStage = plant["species_max_stage"].exists ? plant["species_max_stage"].int : 4
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Insignia(glyph: plant["species_category"].text == "tree" ? .tree : plant["species_category"].text == "flower" ? .flower : .seedling, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(plant["species_arabic_name"].text.nonempty ?? "نبتة").font(Palette.font(17, bold: true)).foregroundStyle(Palette.ink)
                    Text("المرحلة \(plant["stage"].int) من \(maxStage) · الصحة \(plant["health"].exists ? plant["health"].int : 100)٪")
                        .font(Palette.font(12)).foregroundStyle(Palette.muted)
                    if !plant["note"].text.isEmpty { Text("«\(plant["note"].text)»").font(Palette.font(12)).foregroundStyle(Palette.greenDeep).lineLimit(2) }
                    if !plant["gifted_by"].text.isEmpty { Text("هدية من \(plant["gifted_by"].text)").font(Palette.font(12)).foregroundStyle(Palette.brand) }
                }
                Spacer()
                Button { selected = nil; moving = nil } label: { Image(systemName: "xmark").foregroundStyle(Palette.muted).frame(width: 44, height: 44) }
                    .accessibilityLabel("إغلاق")
            }
            ProgressView(value: Double(plant["stage"].int), total: Double(max(1, maxStage))).tint(Palette.green)
            if own {
                if moving != nil {
                    Text("اضغط موضعًا فارغًا في الأرض لتنقلها إليه.").font(Palette.font(13, bold: true)).foregroundStyle(Palette.brand)
                    OutlineButton(title: "إلغاء النقل", icon: "xmark") { moving = nil }
                } else {
                    HStack(spacing: 8) {
                        if harvestable(plant) {
                            StaffButton(title: "اقطف", icon: "basket", tone: Palette.greenFill, busy: busy) {
                                act("garden_harvest", ["plant_id": .string(plant.id)]) { r in "قطفت الثمار: \(pointCount(r["reward"].int, plus: true))" }
                            }
                        }
                        OutlineButton(title: "انقل", icon: "arrow.up.and.down.and.arrow.left.and.right") { moving = plant.id }
                        OutlineButton(title: "أهدِ", icon: "gift", tone: Palette.greenDeep) { gifting = plant }
                        OutlineButton(title: "اقلع", icon: "trash", tone: Palette.danger) { confirmUproot = plant }
                    }
                }
            }
        }
        .padding(16).background(Palette.paper, in: RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.15), radius: 14, y: 6)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    @ViewBuilder private func sheetView(_ which: GardenSheet) -> some View {
        NavigationStack {
            Group {
                switch which {
                case .land: landSheet
                case .peers: peersSheet
                case .visits: visitsSheet
                case .dua: DuaComposer(name: data["owner"]["full_name"].text, busy: busy) { template, text in
                    act("garden_visit", ["host_id": .string(visiting ?? ""), "template": .string(template), "dua": .string(text)]) { _ in
                        sheet = nil
                        return "وصل دعاؤك إلى \(data["owner"]["full_name"].text)"
                    }
                }
                }
            }
            .background(Palette.canvas)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("تم") { sheet = nil } } }
        }
    }

    private var landSheet: some View {
        List {
            Section("مساحة الأرض") {
                Text("\(state["land_cols"].exists ? state["land_cols"].int : 14) × \(state["land_rows"].exists ? state["land_rows"].int : 8) خانة").font(Palette.font(16, bold: true))
                Button("وسّع الأرض عمودًا") { act("garden_expand", ["axis": .string("col")]) { _ in "اتسعت أرضك عمودًا" } }
                Button("وسّع الأرض صفًا") { act("garden_expand", ["axis": .string("row")]) { _ in "اتسعت أرضك صفًا" } }
            }
            Section {
                Toggle("بستاني ظاهر لزملائي", isOn: Binding(get: { (state["is_public"].exists ? state["is_public"].int : 1) == 1 }, set: { on in
                    act("garden_public", ["is_public": .bool(on)]) { _ in on ? "صار بستانك ظاهرًا لزملائك" : "صار بستانك خاصًّا" }
                })).tint(Palette.green)
            } footer: { Text("يراه زملاؤك في دفعتك ويتركون لك دعاءً.") }
        }
        .font(Palette.font(15)).scrollContentBackground(.hidden).navigationTitle("أرضي")
    }

    private var peersSheet: some View {
        List(data["peers"].rows) { peer in
            Button {
                sheet = nil; selected = nil; drawn = false; data = .null
                visiting = peer.id
            } label: {
                HStack(spacing: 12) {
                    StaffAvatar(name: peer["full_name"].text, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(peer["full_name"].text).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                        Text("\(peer["alive_plants"].int) نبتة · \(peer["mature_plants"].int) مثمرة").font(Palette.font(12)).foregroundStyle(Palette.muted)
                    }
                }
            }.listRowBackground(Palette.paper)
        }
        .overlay { if data["peers"].rows.isEmpty { Text("لا بساتين ظاهرة لزملائك بعد.").font(Palette.font(15)).foregroundStyle(Palette.muted) } }
        .scrollContentBackground(.hidden).navigationTitle("بساتين زملائي")
    }

    private var visitsSheet: some View {
        List(garden["recent_visits"].rows) { visit in
            VStack(alignment: .leading, spacing: 4) {
                Text(visit["visitor_name"].text).font(Palette.font(14, bold: true)).foregroundStyle(Palette.greenDeep)
                Text(visit["dua_text"].text.nonempty ?? duaTemplate(visit["dua_template"].text)).font(Palette.font(15)).foregroundStyle(Palette.ink)
            }.listRowBackground(Palette.paper)
        }
        .overlay { if garden["recent_visits"].rows.isEmpty { Text("لم يصلك دعاء بعد.").font(Palette.font(15)).foregroundStyle(Palette.muted) } }
        .scrollContentBackground(.hidden).navigationTitle("الدعوات")
    }

    // MARK: Data

    private func load() async {
        do {
            let path = staffStudentID.map { apiQuery("/api/mobile/staff-tools", ["view": "garden", "student_id": $0]) }
                ?? ("/api/mobile/student?view=garden" + (visiting.map { "&id=" + ($0.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0) } ?? ""))
            data = try await session.call(path)
            error = nil
            push()
        } catch { self.error = error.localizedDescription }
    }
    private func push() {
        guard bridge.ready, data.exists else { return }
        // The tests see the garden by day in light and by night in dark, whatever the clock says.
        let hour = ProcessInfo.processInfo.arguments.contains("--ui-fixtures")
            ? (UITraitCollection.current.userInterfaceStyle == .dark ? 21 : 10) : ammanCalendar.component(.hour, from: Date())
        let list: [JSON] = plants.map { p in
            .object(["id": .string(p.id), "species_id": p["species_id"], "stage": p["stage"], "health": p["health"], "x_pos": p["x_pos"], "y_pos": p["y_pos"],
                     "variant": p["variant"], "bonus_glow": p["bonus_glow"], "withered_since": p["withered_since"], "species_category": p["species_category"]])
        }
        let scene: JSON = .object(["plants": .array(list), "hour": .number(Double(hour)),
                                   "landCols": .number(Double(state["land_cols"].exists ? state["land_cols"].int : 14)),
                                   "landRows": .number(Double(state["land_rows"].exists ? state["land_rows"].int : 8)),
                                   "editMode": .bool(moving != nil),
                                   "selectedPlantId": (moving ?? selected).map { .string($0) } ?? .null])
        bridge.send(scene)
        bridge.lift(night: hour < 5 || hour > 19)
    }
    private func handle(_ event: JSON) {
        switch event["type"].text {
        case "drawn": drawn = true
        case "select", "pick":
            let id = event["id"].text
            if moving == nil { selected = id.isEmpty ? nil : id } else if id != moving { show("اختر موضعًا فارغًا") }
        case "cell":
            if let plant = moving {
                act("garden_move", ["plant_id": .string(plant), "x": event["x"], "y": event["y"]]) { _ in moving = nil; return "نُقلت النبتة" }
            }
        case "error": show("تعذّر عرض بعض البستان")
        default: break
        }
    }
    private func act(_ action: String, _ fields: [String: JSON], success: @escaping (JSON) -> String?) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                var body = fields; body["action"] = .string(action)
                let result = try await session.call("/api/mobile/student", body: body)
                if let message = success(result) { show(message) }
                tick += 1
                await MotivationCenter.shared.refresh(session)
            } catch { show(error.localizedDescription) }
        }
    }
    private func show(_ message: String) {
        toast = message
        Task { try? await Task.sleep(nanoseconds: 3_000_000_000); if toast == message { toast = nil } }
    }
}

/// The ready-made duas the platform knows (src/lib/garden-dua.ts); the first four are offered.
let gardenDuas: [(String, String)] = [("barakah", "بارك الله في علمك وزادك من فضله"), ("thabat", "ثبّتك الله على طريق العلم"),
                                       ("nur", "نوّر الله قلبك بالقرآن"), ("jannah", "جعل الله بستانك هذا في الجنة")]
func duaTemplate(_ code: String) -> String {
    let older = ["sabr": "رزقك الله الصبر على طلب العلم", "tawfeeq": "وفّقك الله لكل خير", "hidayah": "زادك الله هدى وتقوى"]
    return gardenDuas.first { $0.0 == code }?.1 ?? older[code] ?? "دعا لك بالخير"
}

/// «إهداء»: the plant moves to a classmate's garden as it stands (three gifts a day).
struct GiftComposer: View {
    let plant: JSON
    let peers: [JSON]
    let busy: Bool
    var send: (String, String) -> Void
    @State private var to: String?
    @State private var message = ""
    var body: some View {
        Form {
            Section {
                if peers.isEmpty { Text("لا زملاء ظاهرون في دفعتك بعد.").foregroundStyle(Palette.muted) }
                ForEach(peers) { peer in
                    Button { to = peer.id } label: {
                        HStack {
                            Text(peer["full_name"].text).foregroundStyle(Palette.ink)
                            Spacer()
                            Image(systemName: to == peer.id ? "largecircle.fill.circle" : "circle").foregroundStyle(to == peer.id ? Palette.green : Palette.sand)
                        }
                    }.accessibilityAddTraits(to == peer.id ? .isSelected : [])
                }
            } header: { Text("إلى من؟") } footer: { Text("تنتقل النبتة إلى بستان زميلك بنموّها كما هي. لك ثلاث هدايا في اليوم.") }
            Section("رسالة مع الهدية (اختياري)") {
                TextField("كلمة طيبة", text: $message, axis: .vertical).lineLimit(2...4)
                    .onChange(of: message) { _, value in if value.count > 200 { message = String(value.prefix(200)) } }
            }
            Section {
                StaffButton(title: "أهدِها", icon: "gift", tone: Palette.greenFill, busy: busy, enabled: to != nil) {
                    if let to { send(to, message.trimmingCharacters(in: .whitespacesAndNewlines)) }
                }.listRowBackground(Color.clear)
            }
        }
        .font(Palette.font(15)).scrollContentBackground(.hidden).background(Palette.canvas)
        .navigationTitle("إهداء \(plant["species_arabic_name"].text)").navigationBarTitleDisplayMode(.inline)
    }
}

struct DuaComposer: View {
    let name: String
    let busy: Bool
    var send: (String, String) -> Void
    @State private var template = "barakah"
    @State private var text = ""
    var body: some View {
        Form {
            Section("اختر دعاءً") {
                ForEach(gardenDuas.map(\.0), id: \.self) { code in
                    Button { template = code } label: {
                        HStack {
                            Text(duaTemplate(code)).foregroundStyle(Palette.ink)
                            Spacer()
                            if template == code { Image(systemName: "checkmark").foregroundStyle(Palette.green) }
                        }
                    }
                }
            }
            Section("أو بكلماتك (اختياري)") {
                TextField("دعاء من القلب", text: $text, axis: .vertical).lineLimit(2...5)
            }
            Section {
                StaffButton(title: "أرسل الدعاء", icon: "hands.and.sparkles", tone: Palette.greenFill, busy: busy) {
                    send(template, text.trimmingCharacters(in: .whitespacesAndNewlines))
                }.listRowBackground(Color.clear)
            }
        }
        .font(Palette.font(15)).scrollContentBackground(.hidden)
        .navigationTitle("دعاء لـ\(name)")
    }
}

struct GlassChip: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.onPurple)
            Text(text).font(Palette.font(13, bold: true)).foregroundStyle(.white)
        }
            .accessibilityElement(children: .ignore)
            .padding(.horizontal, 10).padding(.vertical, 6).background(.black.opacity(0.25), in: Capsule())
    }
}

struct DockButton: View {
    let icon: String
    let title: String
    var enabled = true
    var dot = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 19, weight: .semibold))
                    .overlay(alignment: .topTrailing) { if dot { Circle().fill(Palette.green).frame(width: 9, height: 9).offset(x: 6, y: -3) } }
                Text(title).font(Palette.font(11, bold: true)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .foregroundStyle(enabled ? Palette.ink : Palette.muted)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(PressStyle()).disabled(!enabled)
    }
}

// MARK: - The web scene

@MainActor final class GardenBridge: NSObject, ObservableObject, WKScriptMessageHandler {
    @Published var ready = false
    @Published var event: JSON = .null
    weak var view: WKWebView?
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let text = message.body as? String ?? ""
        guard let value = try? JSON.decode(Data(text.utf8)) else { return }
        if value["type"].text == "ready" { ready = true }
        event = value.setting("_seq", .number(Date().timeIntervalSince1970))
    }
    /// The night scene is almost black on a phone screen: raise its light so the plants can be seen.
    func lift(night: Bool) {
        view?.evaluateJavaScript("document.body.style.filter = '\(night ? "brightness(2.6)" : "none")'")
    }
    func send(_ scene: JSON) {
        guard let data = try? JSONEncoder().encode(scene), let text = String(data: data, encoding: .utf8),
              let quoted = try? JSONEncoder().encode(text), let argument = String(data: quoted, encoding: .utf8) else { return }
        view?.evaluateJavaScript("window.gardenSet && window.gardenSet(\(argument))")
    }
}

struct GardenWebView: UIViewRepresentable {
    let bridge: GardenBridge
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let content = WKUserContentController()
        // The packed scene calls window.Garden.postMessage, as on Android.
        content.addUserScript(WKUserScript(source: "window.Garden={postMessage:function(m){window.webkit.messageHandlers.Garden.postMessage(String(m))}};",
                                           injectionTime: .atDocumentStart, forMainFrameOnly: true))
        content.add(bridge, name: "Garden")
        config.userContentController = content
        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = UIColor(hex: 0xCFE0EE)
        view.scrollView.isScrollEnabled = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.navigationDelegate = context.coordinator
        bridge.view = view
        if let index = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "garden") {
            view.loadFileURL(index, allowingReadAccessTo: index.deletingLastPathComponent())
        }
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.configuration.userContentController.removeScriptMessageHandler(forName: "Garden")
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator: NSObject, WKNavigationDelegate {
        // The scene never leaves the app.
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            decisionHandler(action.request.url?.isFileURL == true ? .allow : .cancel)
        }
    }
}
