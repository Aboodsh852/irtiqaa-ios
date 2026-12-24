import SwiftUI
import UniformTypeIdentifiers

// MARK: - Headers

/// A tab's title over a soft indigo-and-green wash with the lattice of the logo.
struct StaffHeader<Actions: View>: View {
    let title: String
    var eyebrow: String? = nil
    var subtitle: String? = nil
    @ViewBuilder var actions: Actions
    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                if let eyebrow, !eyebrow.isEmpty {
                    Text(eyebrow).font(Palette.font(13, bold: true)).foregroundStyle(Palette.greenDeep).lineLimit(1).minimumScaleFactor(0.65)
                }
                Text(title).font(Palette.font(27, bold: true)).foregroundStyle(Palette.ink).lineLimit(2).minimumScaleFactor(0.8)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(Palette.font(14)).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 4)
            actions
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 14)
        .background {
            ZStack {
                LinearGradient(colors: [Palette.brand.opacity(0.13), Palette.green.opacity(0.09), .clear], startPoint: .topLeading, endPoint: .bottom)
                IslamicLattice(cell: 52, opacity: 0.09, fadeTo: 1)
            }.ignoresSafeArea(edges: .top)
        }
    }
}

struct HeaderIcon: View {
    let icon: String
    let label: String
    var badge = 0
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.brand)
                .frame(width: 44, height: 44).background(Palette.paper, in: Circle())
                .overlay(Circle().stroke(Palette.sand.opacity(0.7)))
                .overlay(alignment: .topTrailing) {
                    if badge > 0 {
                        Text(badge > 99 ? "99+" : "\(badge)").font(Palette.font(11, bold: true)).foregroundStyle(.white)
                            .padding(.horizontal, 5).frame(minWidth: 19, minHeight: 19).background(Palette.greenFill, in: Capsule())
                            .offset(x: 5, y: -4)
                    }
                }
        }.buttonStyle(.plain)
            .accessibilityLabel(badge > 0 ? "\(label)، \(badge) جديدة" : label)
    }
}

/// The icons every tab header carries: channels, messages and notifications.
struct StaffHeaderActions: View {
    @EnvironmentObject private var staff: StaffContext
    @ObservedObject private var hub = ChannelHub.shared
    var body: some View {
        HStack(spacing: 8) {
            HeaderIcon(icon: "bubble.left.and.bubble.right", label: "القنوات", badge: hub.unread) { staff.open(ChannelRoute.list) }
                .accessibilityIdentifier("staff.channels")
            HeaderIcon(icon: "message", label: "الرسائل") { staff.open(StaffRoute.messages) }
            HeaderIcon(icon: "bell", label: "الإشعارات", badge: staff.unreadAlerts) { staff.open(StaffRoute.notifications) }
        }
    }
}

/// The title bar of an opened screen.
struct DetailHeader<Actions: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var actions: Actions
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        HStack(spacing: 10) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.backward").font(.system(size: 17, weight: .bold)).foregroundStyle(Palette.ink)
                    .frame(width: 44, height: 44).background(Palette.paper, in: Circle())
            }.buttonStyle(.plain).accessibilityLabel("رجوع").accessibilityIdentifier("staff.back")
            VStack(alignment: .leading, spacing: 1) {
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(Palette.font(12, bold: true)).foregroundStyle(Palette.greenDeep).lineLimit(1)
                }
                Text(title).font(Palette.font(19, bold: true)).foregroundStyle(Palette.ink).lineLimit(2)
            }
            Spacer(minLength: 4)
            actions
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Palette.canvas)
    }
}
extension DetailHeader where Actions == EmptyView {
    init(title: String, subtitle: String? = nil) { self.init(title: title, subtitle: subtitle) { EmptyView() } }
}

// MARK: - Cards and rows

struct StaffCard<Content: View>: View {
    var padding: CGFloat = 16
    var action: (() -> Void)? = nil
    @ViewBuilder var content: Content
    var body: some View {
        let card = VStack(alignment: .leading, spacing: 8) { content }
            .frame(maxWidth: .infinity, alignment: .leading).padding(padding)
            .background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(Palette.sand.opacity(0.55)))
        if let action {
            Button(action: action) { card.contentShape(RoundedRectangle(cornerRadius: 22)) }.buttonStyle(PressStyle())
        } else { card }
    }
}

/// A gentle press: the card sinks a little.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.985 : 1).opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct SectionTitle: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        HStack {
            Text(title).font(Palette.font(17, bold: true)).foregroundStyle(Palette.ink)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action).font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand)
            }
        }.padding(.top, 10)
    }
}

/// Initials on a brand tone chosen from the name, the same on every screen.
struct StaffAvatar: View {
    let name: String
    var size: CGFloat = 44
    private static let tones = [Palette.brand, Palette.greenFill, Color(hex: 0x6656D3), Color(hex: 0x2F6A22)]
    var body: some View {
        let words = name.split(separator: " ").prefix(2)
        let initials = words.compactMap { $0.first.map(String.init) }.joined(separator: " ")
        let hash = name.unicodeScalars.reduce(UInt(0)) { $0 &* 31 &+ UInt($1.value) }
        let tone = Self.tones[Int(hash % UInt(Self.tones.count))]
        Text(initials.isEmpty ? "؟" : initials).font(Palette.font(size * 0.34, bold: true)).foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [tone.opacity(0.85), tone], startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
            .dynamicTypeSize(...DynamicTypeSize.large).accessibilityHidden(true)
    }
}

struct PersonRow<Trailing: View>: View {
    let name: String
    var subtitle: String? = nil
    var action: (() -> Void)? = nil
    @ViewBuilder var trailing: Trailing
    var body: some View {
        let row = HStack(spacing: 12) {
            StaffAvatar(name: name, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(Palette.font(16, bold: true)).foregroundStyle(Palette.ink).lineLimit(1)
                if let subtitle, !subtitle.isEmpty { Text(subtitle).font(Palette.font(13)).foregroundStyle(Palette.muted).lineLimit(2) }
            }
            Spacer(minLength: 4)
            trailing
        }.padding(.horizontal, 14).padding(.vertical, 10)
            .background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
        if let action {
            Button(action: action) { row.contentShape(Rectangle()) }.buttonStyle(PressStyle())
        } else { row }
    }
}
extension PersonRow where Trailing == EmptyView {
    init(name: String, subtitle: String? = nil, action: (() -> Void)? = nil) {
        self.init(name: name, subtitle: subtitle, action: action) { EmptyView() }
    }
}

struct StatLine: View {
    let icon: String
    let label: String
    let value: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(Palette.brand).frame(width: 22)
            Text(label).font(Palette.font(14)).foregroundStyle(Palette.muted)
            Spacer()
            Text(value).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink).multilineTextAlignment(.trailing).lineLimit(value.contains("@") ? 1 : nil).minimumScaleFactor(0.6)
        }.padding(.vertical, 3).accessibilityElement(children: .ignore).accessibilityLabel("\(label): \(value)")
    }
}

/// WhatsApp and Telegram, when the person has them.
struct ContactButtons: View {
    let whatsapp: String
    let telegram: String
    var message = ""
    var compact = true
    @Environment(\.openURL) private var openURL
    var body: some View {
        HStack(spacing: 8) {
            if let url = whatsappURL(whatsapp, message: message) {
                button("واتساب", "phone.bubble", Palette.greenDeep) { openURL(url) }
            }
            if let url = telegramURL(telegram) {
                button("تيليجرام", "paperplane", Palette.brand) { openURL(url) }
            }
        }
    }
    @ViewBuilder private func button(_ label: String, _ icon: String, _ tone: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if compact {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(tone)
                    .frame(width: 44, height: 44).background(tone.opacity(0.1), in: Circle())
            } else {
                Label(label, systemImage: icon).font(Palette.font(14, bold: true)).foregroundStyle(tone)
                    .padding(.horizontal, 14).frame(minHeight: 42).overlay(Capsule().stroke(tone.opacity(0.35)))
            }
        }.buttonStyle(.plain).accessibilityLabel(label)
    }
}

func whatsappURL(_ number: String, message: String = "") -> URL? {
    var digits = number.filter { $0.isASCII && $0.isNumber }
    guard digits.count >= 7 else { return nil }
    if digits.hasPrefix("00") { digits.removeFirst(2) }
    if digits.hasPrefix("0") && digits.count == 10 { digits = "962" + digits.dropFirst() }
    var text = "https://wa.me/\(digits)"
    if !message.isEmpty, let encoded = message.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) { text += "?text=\(encoded)" }
    return URL(string: text)
}

func telegramURL(_ handle: String) -> URL? {
    var value = handle.trimmingCharacters(in: .whitespaces)
    if value.hasPrefix("@") { value.removeFirst() }
    guard !value.isEmpty else { return nil }
    return value.hasPrefix("http") ? safeURL(value) : URL(string: "https://t.me/\(value)")
}

// MARK: - Choosing

struct Segment: Identifiable {
    let title: String
    var count: Int? = nil
    var id: String { title }
}

/// A segmented control with the count beside each label.
struct SegmentBar: View {
    let items: [Segment]
    let selected: Int
    var onSelect: (Int) -> Void
    @Namespace private var space
    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let on = index == selected
                Button { if !on { Feel.select() }; withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { onSelect(index) } } label: {
                    HStack(spacing: 6) {
                        Text(item.title).font(Palette.font(14, bold: true)).lineLimit(1).minimumScaleFactor(0.8)
                        if let count = item.count, count > 0 {
                            Text(count > 99 ? "99+" : "\(count)").font(Palette.font(11, bold: true))
                                .foregroundStyle(on ? Palette.brand : .white)
                                .padding(.horizontal, 6).frame(minHeight: 18).background(on ? Color.white : Palette.greenFill, in: Capsule())
                        }
                    }
                    .foregroundStyle(on ? .white : Palette.muted)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background {
                        if on { RoundedRectangle(cornerRadius: 14).fill(Palette.brand).matchedGeometryEffect(id: "segment", in: space) }
                    }
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(4).background(Palette.paper, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Palette.sand.opacity(0.6)))
        .padding(.horizontal, 16).padding(.bottom, 6)
    }
}

struct ChipRow<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) { content }.padding(.horizontal, 16).padding(.vertical, 4)
        }
    }
}

struct StaffChip: View {
    let title: String
    let selected: Bool
    var action: () -> Void
    var body: some View {
        Button { Feel.select(); action() } label: {
            HStack(spacing: 5) {
                if selected { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)) }
                Text(title).font(Palette.font(13, bold: true)).lineLimit(1)
            }
            .padding(.horizontal, 13).frame(minHeight: 36)
            .foregroundStyle(selected ? .white : Palette.ink)
            .background(selected ? Palette.brand : Palette.paper, in: Capsule())
            .overlay(Capsule().stroke(selected ? Palette.brand : Palette.sand))
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct SearchField: View {
    @Binding var text: String
    let prompt: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
            TextField(prompt, text: $text).font(Palette.font(15)).submitLabel(.search).autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted) }
                    .buttonStyle(.plain).accessibilityLabel("مسح البحث")
            }
        }
        .padding(.horizontal, 14).frame(minHeight: 46)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.sand.opacity(0.8)))
        .padding(.horizontal, 16).padding(.vertical, 4)
    }
}

// MARK: - Measures

struct ProgressRing: View {
    let fraction: Double
    var size: CGFloat = 52
    var line: CGFloat = 6
    var label: String? = nil
    var body: some View {
        ZStack {
            Circle().stroke(Palette.indigoSoft, lineWidth: line)
            Circle().trim(from: 0, to: max(0.001, min(1, fraction)))
                .stroke(AngularGradient(colors: [Palette.green, Palette.greenDeep], center: .center), style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(label ?? "\(Int((fraction * 100).rounded()))%").font(Palette.font(size * 0.24, bold: true)).foregroundStyle(Palette.ink)
                .minimumScaleFactor(0.6).lineLimit(1).padding(line)
        }.frame(width: size, height: size).animation(.easeOut(duration: 0.6), value: fraction)
    }
}

struct RatioBar: View {
    let value: Int
    let whole: Int
    var color = Palette.green
    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.indigoSoft)
                Capsule().fill(color).frame(width: whole > 0 ? proxy.size.width * CGFloat(min(1, Double(value) / Double(whole))) : 0)
            }
        }.frame(height: 7).animation(.easeOut(duration: 0.5), value: value)
    }
}

// MARK: - Forms

struct FormGroup<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(Palette.font(14, bold: true)).foregroundStyle(Palette.greenDeep)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(16)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 22))
    }
}

struct FormField: View {
    @Binding var text: String
    let label: String
    var lines = 1
    var keyboard: UIKeyboardType = .default
    var hint: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(Palette.font(13, bold: true)).foregroundStyle(Palette.muted)
            Group {
                if lines > 1 { TextField(label, text: $text, axis: .vertical).lineLimit(lines...max(lines, 8)) }
                else { TextField(label, text: $text) }
            }
            .font(Palette.font(16)).keyboardType(keyboard)
            .textInputAutocapitalization(keyboard == .default ? .sentences : .never)
            .padding(12).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.sand))
            if let hint { Text(hint).font(Palette.font(12)).foregroundStyle(Palette.muted) }
        }
    }
}

struct PickerField: View {
    let label: String
    let choices: [Choice]
    let value: String?
    var enabled = true
    var onPick: (String?) -> Void
    var body: some View {
        Menu {
            ForEach(choices) { choice in
                Button { onPick(choice.id) } label: {
                    if choice.id == value { Label(choice.name, systemImage: "checkmark") } else { Text(choice.name) }
                }
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).font(Palette.font(12, bold: true)).foregroundStyle(Palette.muted)
                    Text(choices.first { $0.id == value }?.name ?? "اختر").font(Palette.font(16)).foregroundStyle(Palette.ink).lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
            }
            .padding(12).background(Palette.canvas, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.sand))
            .opacity(enabled ? 1 : 0.55)
        }.disabled(!enabled).accessibilityLabel(label)
    }
}

struct ToggleRow: View {
    let title: String
    var subtitle: String? = nil
    let isOn: Bool
    var onChange: (Bool) -> Void
    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: { onChange($0) })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                if let subtitle { Text(subtitle).font(Palette.font(12)).foregroundStyle(Palette.muted) }
            }
        }.tint(Palette.green).padding(.vertical, 2)
    }
}

/// Date and time on the platform clock, stored as epoch seconds.
struct DateTimeField: View {
    let label: String
    let value: Double?
    var unset = "يُفتح فور الحفظ"
    var onChange: (Double?) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(Palette.font(13, bold: true)).foregroundStyle(Palette.muted)
                Spacer()
                if value != nil {
                    Button("بدون موعد") { onChange(nil) }.font(Palette.font(13, bold: true)).foregroundStyle(Palette.danger)
                } else {
                    Button("تحديد موعد") { onChange(Date().addingTimeInterval(3600).timeIntervalSince1970.rounded()) }
                        .font(Palette.font(13, bold: true)).foregroundStyle(Palette.brand)
                }
            }
            if let value {
                DatePicker(label, selection: Binding(get: { Date(timeIntervalSince1970: value) }, set: { onChange($0.timeIntervalSince1970.rounded()) }))
                    .labelsHidden().environment(\.timeZone, staffZone)
                Text("بتوقيت المنصة: \(platformDate(value))").font(Palette.font(12)).foregroundStyle(Palette.muted)
            } else {
                Text(unset).font(Palette.font(14)).foregroundStyle(Palette.muted)
            }
        }
    }
}

/// Picks a file and uploads it at once, showing its progress.
struct UploadField: View {
    let label: String
    let key: String?
    let kind: String
    let types: [UTType]
    let icon: String
    var onChange: (String?) -> Void
    @EnvironmentObject private var staff: StaffContext
    @State private var picking = false
    @State private var progress: Double?
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 18)).foregroundStyle(key == nil ? Palette.muted : .white)
                .frame(width: 44, height: 44).background(key == nil ? Palette.canvas : Palette.greenFill, in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(Palette.font(15, bold: true)).foregroundStyle(Palette.ink)
                if let progress {
                    ProgressView(value: progress).tint(Palette.green)
                    Text("جارٍ الرفع \(Int(progress * 100))%").font(Palette.font(12)).foregroundStyle(Palette.muted)
                } else {
                    Text(key == nil ? "لم يُرفع ملف" : "مرفوع · \(key?.split(separator: "/").last.map(String.init) ?? "")")
                        .font(Palette.font(12)).foregroundStyle(key == nil ? Palette.muted : Palette.greenDeep).lineLimit(1)
                }
            }
            Spacer()
            if key != nil && progress == nil {
                Button { onChange(nil) } label: { Image(systemName: "trash").foregroundStyle(Palette.danger).frame(width: 44, height: 44) }
                    .buttonStyle(.plain).accessibilityLabel("إزالة \(label)")
            }
            Button(key == nil ? "اختيار" : "تغيير") { picking = true }
                .font(Palette.font(14, bold: true)).foregroundStyle(Palette.brand).disabled(progress != nil)
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: types) { result in
            guard case .success(let url) = result else { return }
            upload(url)
        }
    }
    private func upload(_ url: URL) {
        progress = 0
        // iOS gives a started upload some time after the app is left; the screen stays awake meanwhile.
        var grace = UIBackgroundTaskIdentifier.invalid
        grace = UIApplication.shared.beginBackgroundTask(withName: "upload") {
            if grace != .invalid { UIApplication.shared.endBackgroundTask(grace); grace = .invalid }
        }
        UIApplication.shared.isIdleTimerDisabled = true
        Task {
            defer {
                UIApplication.shared.isIdleTimerDisabled = false
                if grace != .invalid { UIApplication.shared.endBackgroundTask(grace); grace = .invalid }
            }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            do {
                // A local copy: the picked file may vanish once access ends.
                let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
                try? FileManager.default.removeItem(at: copy)
                try FileManager.default.copyItem(at: url, to: copy)
                defer { try? FileManager.default.removeItem(at: copy) }
                let key = try await staff.upload(copy, kind: kind) { value in progress = value }
                onChange(key)
                staff.notify("رُفع «\(label)»")
            } catch {
                staff.notify(staffMessage(error))
            }
            progress = nil
        }
    }
}

struct StaffButton: View {
    let title: String
    var icon = "checkmark"
    var tone = Palette.brand
    var busy = false
    var enabled = true
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if busy { ErteqaaLoader(size: 20, color: .white, accent: .white.opacity(0.75)) } else { Image(systemName: icon) }
                Text(title).font(Palette.font(16, bold: true)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(.white)
            .background(tone.opacity(enabled ? 1 : 0.4), in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(PressStyle()).disabled(busy || !enabled)
    }
}

struct OutlineButton: View {
    let title: String
    var icon: String? = nil
    var tone = Palette.brand
    /// Leads to another screen: the arrow stands after the words.
    var leads = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon) }
                Text(title).font(Palette.font(15, bold: true)).lineLimit(1).minimumScaleFactor(0.6)
                if leads { Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold)) }
            }
            .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 48).foregroundStyle(tone)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(tone.opacity(0.35)))
            .contentShape(Rectangle())
        }.buttonStyle(PressStyle())
    }
}

/// A form screen: the fields scroll, the save button stays at the bottom.
struct FormScreen<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    let save: String
    let valid: Bool
    var onSave: () -> Void
    @ViewBuilder var content: Content
    @EnvironmentObject private var staff: StaffContext
    var body: some View {
        VStack(spacing: 0) {
            DetailHeader(title: title, subtitle: subtitle)
            ScrollView {
                VStack(spacing: 12) { content }.padding(.horizontal, 16).padding(.vertical, 8).frame(maxWidth: 720).frame(maxWidth: .infinity)
            }.scrollDismissesKeyboard(.interactively)
            StaffButton(title: save, busy: staff.busy, enabled: valid, action: onSave)
                .padding(.horizontal, 16).padding(.vertical, 10).background(Palette.paper)
                .accessibilityIdentifier("form.save")
        }
        .background(Palette.canvas)
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - States

struct StaffEmpty: View {
    let title: String
    let subtitle: String
    var icon = "checkmark.seal"
    var body: some View { EmptyState(title: title, subtitle: subtitle, icon: icon).padding(.top, 6) }
}

/// The list area of a screen backed by a StaffLoad: loading, error, then the content.
struct LoadView<Content: View>: View {
    @ObservedObject var load: StaffLoad
    var retry: () -> Void
    @ViewBuilder var content: (JSON) -> Content
    var body: some View {
        if load.value.exists {
            content(load.value)
        } else if let error = load.error {
            VStack(spacing: 12) {
                EmptyState(title: "تعذّر التحميل", subtitle: error, icon: "wifi.exclamationmark")
                Button("إعادة المحاولة", action: retry).font(Palette.font(15, bold: true)).buttonStyle(.bordered).tint(Palette.brand)
            }
        } else {
            SkeletonRows()
        }
    }
}

/// A scrolling page with the bottom room the floating dock needs.
struct StaffScroll<Content: View>: View {
    var refresh: (() async -> Void)? = nil
    /// Forms and short pages lay out at once; only long lists need laziness.
    var eager = false
    @ViewBuilder var content: Content
    var body: some View {
        let scroll = ScrollView {
            Group {
                if eager { VStack(alignment: .leading, spacing: 10) { content } }
                else { LazyVStack(alignment: .leading, spacing: 10) { content } }
            }
                .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 110)
                .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }.scrollDismissesKeyboard(.interactively)
        if let refresh { scroll.refreshable { await refresh() } } else { scroll }
    }
}

struct StaffToast: View {
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill").foregroundStyle(Palette.green)
            Text(text).font(Palette.font(14, bold: true)).foregroundStyle(.white).multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 18).padding(.vertical, 13)
        .background(Palette.night.opacity(0.96), in: RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
        .padding(.horizontal, 20)
        .accessibilityIdentifier("staff.toast")
    }
}

/// The floating «+» action of a list.
struct FloatingAction: View {
    let title: String
    var icon = "plus"
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(Palette.font(16, bold: true)).foregroundStyle(.white)
                .padding(.horizontal, 22).padding(.vertical, 15)
                .background(LinearGradient(colors: [Color(hex: 0x5B4BC4), Palette.brand], startPoint: .top, endPoint: .bottom), in: Capsule())
                .shadow(color: Palette.brand.opacity(0.32), radius: 12, y: 6)
        }.buttonStyle(PressStyle()).padding(.horizontal, 20).padding(.bottom, 92)
    }
}

// MARK: - Voice

/// Play, seek, skip and speed for one recording.
struct VoiceControls: View {
    @ObservedObject var player: StaffVoicePlayer
    let id: String
    let key: String
    @EnvironmentObject private var staff: StaffContext
    var body: some View {
        let active = player.current == id
        VStack(spacing: 4) {
            HStack(spacing: 10) {
                Button { player.play(id, key: key, staff: staff) } label: {
                    ZStack {
                        Circle().fill(Palette.brand)
                        if active && player.loading { ErteqaaLoader(size: 20, color: .white, accent: .white.opacity(0.75)) }
                        else { Image(systemName: active && player.playing ? "pause.fill" : "play.fill").font(.system(size: 18)).foregroundStyle(.white) }
                    }.frame(width: 48, height: 48)
                }.buttonStyle(.plain).accessibilityLabel(active && player.playing ? "إيقاف مؤقت" : "تشغيل التسجيل")
                if active && player.duration > 0 {
                    Slider(value: Binding(get: { player.position }, set: { player.seek($0) }), in: 0...max(player.duration, 0.1)).tint(Palette.brand)
                    Text("\(clock(player.position)) / \(clock(player.duration))").font(Palette.font(12)).foregroundStyle(Palette.muted).monospacedDigit()
                } else {
                    Text(player.failed == id ? "تعذّر تشغيل التسجيل" : "استمع إلى التسجيل").font(Palette.font(14))
                        .foregroundStyle(player.failed == id ? Palette.danger : Palette.muted)
                    Spacer()
                }
            }
            if active && player.duration > 0 {
                HStack {
                    Button { player.skip(-10) } label: { Label("10 ث", systemImage: "gobackward.10") }
                    Spacer()
                    Button { player.cycleSpeed() } label: {
                        Text("السرعة ×\(player.speed == player.speed.rounded() ? String(Int(player.speed)) : String(player.speed))")
                    }
                    Spacer()
                    Button { player.skip(10) } label: { Label("10 ث", systemImage: "goforward.10") }
                }.font(Palette.font(13, bold: true)).foregroundStyle(Palette.brand).padding(.horizontal, 6)
            }
        }
        .padding(8).background(active ? Palette.indigoSoft : Palette.canvas, in: RoundedRectangle(cornerRadius: 18))
        .animation(.easeOut(duration: 0.2), value: active)
    }
}
