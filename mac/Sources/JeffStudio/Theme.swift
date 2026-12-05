import AppKit
import SwiftUI

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

/// Brand palette (red J), light + dark.
enum T {
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { ap in
            ap.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
    }
    static let red = Color(nsColor: NSColor(hex: 0xE80028))
    static let bg = dyn(0xF6F6F8, 0x111114)
    static let side = dyn(0xFFFFFF, 0x17171B)
    static let card = dyn(0xFFFFFF, 0x1E1E23)
    static let line = dyn(0xECECEF, 0x2C2C33)
    static let text = dyn(0x16161A, 0xF2F2F5)
    static let sub = dyn(0x6B6B75, 0xA8A8B0)
    static let soft = dyn(0xFFE9ED, 0x3A1A21)
    static let field = dyn(0xF3F3F6, 0x26262C)
}

/// The JeffStudio "J" mark (same path as the website and Windows app).
struct JMark: Shape {
    static func raw() -> CGPath {
        let p = CGMutablePath()
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        p.move(to: pt(498, 197))
        p.addLine(to: pt(792, 197))
        p.addCurve(to: pt(808, 218), control1: pt(804, 197), control2: pt(811, 206))
        p.addLine(to: pt(727, 603))
        p.addCurve(to: pt(420, 835), control1: pt(697, 741), control2: pt(575, 835))
        p.addCurve(to: pt(223, 668), control1: pt(294, 835), control2: pt(223, 771))
        p.addCurve(to: pt(229, 613), control1: pt(223, 649), control2: pt(225, 630))
        p.addCurve(to: pt(255, 592), control1: pt(233, 601), control2: pt(242, 592))
        p.addLine(to: pt(422, 592))
        p.addCurve(to: pt(439, 611), control1: pt(434, 592), control2: pt(441, 600))
        p.addCurve(to: pt(465, 650), control1: pt(435, 638), control2: pt(439, 650))
        p.addCurve(to: pt(508, 604), control1: pt(488, 650), control2: pt(501, 636))
        p.addLine(to: pt(553, 390))
        p.addLine(to: pt(457, 390))
        p.addCurve(to: pt(441, 369), control1: pt(446, 390), control2: pt(439, 381))
        p.addLine(to: pt(473, 217))
        p.addCurve(to: pt(498, 197), control1: pt(476, 206), control2: pt(486, 197))
        p.closeSubpath()
        return p
    }

    func path(in rect: CGRect) -> Path {
        let b = CGRect(x: 223, y: 197, width: 588, height: 638)
        let s = min(rect.width / b.width, rect.height / b.height)
        let t = CGAffineTransform(a: s, b: 0, c: 0, d: s, tx: rect.midX - b.midX * s, ty: rect.midY - b.midY * s)
        return Path(Self.raw()).applying(t)
    }
}

/// Small transient message at the bottom of the window.
final class Toast: ObservableObject {
    static let shared = Toast()
    @Published var text: String?
    var reveal: URL?
    private var work: DispatchWorkItem?

    func show(_ t: String, reveal: URL? = nil) {
        text = t
        self.reveal = reveal
        work?.cancel()
        let w = DispatchWorkItem { [weak self] in withAnimation { self?.text = nil } }
        work = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: w)
    }
}

// MARK: - Reusable pieces

struct Card<Content: View>: View {
    var title: String?
    var icon: String?
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                HStack(spacing: 8) {
                    if let icon { Image(systemName: icon).foregroundColor(T.red) }
                    Text(title).font(.system(size: 15, weight: .bold)).foregroundColor(T.text)
                }
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(T.line, lineWidth: 1))
    }
}

struct PageHeader: View {
    let title: String
    let sub: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 26, weight: .heavy)).foregroundColor(T.text)
            Text(sub).font(.system(size: 13)).foregroundColor(T.sub)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Page<Content: View>: View {
    let title: String
    let sub: String
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(title: title, sub: sub)
                content
            }
            .padding(28)
        }
    }
}

struct RedButtonStyle: ButtonStyle {
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .foregroundColor(filled ? .white : T.red)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(filled ? T.red : T.soft))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Button that plays the click sound (if enabled) before running its action.
struct JButton: View {
    let title: String
    var icon: String?
    var filled = true
    let action: () -> Void
    var body: some View {
        Button {
            AppSettings.shared.click()
            action()
        } label: {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
        }
        .buttonStyle(RedButtonStyle(filled: filled))
    }
}

struct LevelMeter: View {
    var level: Float
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(T.field)
                Capsule()
                    .fill(LinearGradient(colors: [T.red.opacity(0.7), T.red], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(4, geo.size.width * CGFloat(level)))
                    .animation(.linear(duration: 0.08), value: level)
            }
        }
        .frame(height: 8)
    }
}

struct ParamSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var unit = ""
    var step: Double = 1
    var body: some View {
        HStack(spacing: 12) {
            Text(title).font(.system(size: 12.5)).foregroundColor(T.text).frame(width: 120, alignment: .leading)
            Slider(value: $value, in: range, step: step).tint(T.red)
            Text(String(format: step < 1 ? "%.1f" : "%.0f", value) + unit)
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundColor(T.sub)
                .frame(width: 64, alignment: .trailing)
        }
    }
}

struct JToggle: View {
    let title: String
    var sub: String?
    @Binding var isOn: Bool
    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: { AppSettings.shared.click(); isOn = $0 })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundColor(T.text)
                if let sub { Text(sub).font(.system(size: 11.5)).foregroundColor(T.sub) }
            }
        }
        .toggleStyle(.switch)
        .tint(T.red)
    }
}

/// Click, then press a key combination to set a global hotkey. Esc cancels, Delete clears.
struct KeyField: View {
    let action: String
    @EnvironmentObject var s: AppSettings
    @State private var listening = false
    @State private var monitor: Any?

    var body: some View {
        Button(action: toggle) {
            Text(listening ? L.t("اضغط الاختصار…") : (s.hotkeys[action]?.label ?? L.t("بدون")))
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(listening ? .white : T.text)
                .frame(minWidth: 96)
                .padding(.vertical, 6).padding(.horizontal, 10)
                .background(RoundedRectangle(cornerRadius: 8).fill(listening ? T.red : T.field))
                .environment(\.layoutDirection, .leftToRight)
        }
        .buttonStyle(.plain)
        .onDisappear { stop() }
    }

    private func toggle() {
        if listening { stop(); return }
        listening = true
        HotKeys.shared.unregisterAll()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if e.keyCode == 53 { stop(); return nil }                         // Esc
            if e.keyCode == 51 || e.keyCode == 117 { s.hotkeys[action] = nil; stop(); return nil }
            let mods = HotKeys.carbonMods(e.modifierFlags)
            if mods == 0 && HotKeys.fKeys[e.keyCode] == nil { return nil }    // need a modifier (or an F-key)
            s.hotkeys[action] = HotKey(keyCode: UInt32(e.keyCode), mods: mods, label: HotKeys.label(e))
            stop()
            return nil
        }
    }

    private func stop() {
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
        if listening { listening = false }
        Actions.registerAll()
    }
}
