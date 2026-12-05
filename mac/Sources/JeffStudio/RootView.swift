import AppKit
import SwiftUI

enum NavItem: String, CaseIterable, Identifiable {
    case voices, sounds, mixer, mic, capture, virtualMic, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .voices: return L.t("الأصوات")
        case .sounds: return L.t("التفاعلات")
        case .mixer: return L.t("الميكسر")
        case .mic: return L.t("المايك")
        case .capture: return L.t("التسجيل")
        case .virtualMic: return L.t("المايك الافتراضي")
        case .settings: return L.t("الإعدادات")
        }
    }
    var icon: String {
        switch self {
        case .voices: return "waveform"
        case .sounds: return "face.smiling"
        case .mixer: return "slider.vertical.3"
        case .mic: return "mic.fill"
        case .capture: return "record.circle"
        case .virtualMic: return "cable.connector"
        case .settings: return "gearshape.fill"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var s: AppSettings
    @EnvironmentObject var toast: Toast
    @State private var nav: NavItem = .voices
    @State private var splash = true

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                Sidebar(nav: $nav)
                Rectangle().fill(T.line).frame(width: 1)
                Group {
                    switch nav {
                    case .voices: VoicesView()
                    case .sounds: SoundsView()
                    case .mixer: MixerView()
                    case .mic: MicView()
                    case .capture: CaptureView()
                    case .virtualMic: VirtualMicView()
                    case .settings: SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(T.bg)
            }
            .background(T.bg)
            .id(s.lang)

            VStack {
                Spacer()
                if let t = toast.text {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill").foregroundColor(T.red)
                        Text(t).foregroundColor(T.text).font(.system(size: 13, weight: .semibold))
                        if let url = toast.reveal {
                            Button(L.t("فتح المجلد")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                                .buttonStyle(RedButtonStyle(filled: false))
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Capsule().fill(T.card).shadow(color: .black.opacity(0.15), radius: 12, y: 4))
                    .padding(.bottom, 22)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.35), value: toast.text)

            if splash { Splash(show: $splash).transition(.opacity) }
        }
        .environment(\.layoutDirection, s.lang == .ar ? .rightToLeft : .leftToRight)
    }
}

struct Sidebar: View {
    @Binding var nav: NavItem
    @EnvironmentObject var s: AppSettings
    @EnvironmentObject var engine: VoiceEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(T.red)
                    JMark().fill(.white).padding(7)
                }
                .frame(width: 36, height: 36)
                Text("JeffStudio").font(.system(size: 17, weight: .heavy)).foregroundColor(T.text)
            }
            .padding(.top, 34).padding(.bottom, 22).padding(.horizontal, 6)

            ForEach(NavItem.allCases) { item in
                Button {
                    s.click()
                    withAnimation(.easeOut(duration: 0.15)) { nav = item }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: item.icon).frame(width: 20)
                        Text(item.title).font(.system(size: 13.5, weight: nav == item ? .bold : .medium))
                        Spacer()
                    }
                    .foregroundColor(nav == item ? T.red : T.text)
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(nav == item ? T.soft : Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Spacer()

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Circle().fill(engine.running ? Color.green : Color.gray).frame(width: 8, height: 8)
                    Text(s.voiceOn ? (s.currentVoice.map { $0.icon + " " + $0.title } ?? L.t("معدّل")) : L.t("إيقاف"))
                        .font(.system(size: 12, weight: .semibold)).foregroundColor(T.text).lineLimit(1)
                }
                LevelMeter(level: s.micMuted ? 0 : engine.level)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(T.field))
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 12)
        .frame(width: 220)
        .background(T.side)
    }
}

/// White J intro on red, like the Windows splash.
struct Splash: View {
    @Binding var show: Bool
    @State private var trim: CGFloat = 0
    @State private var filled = false
    @State private var fade = false

    var body: some View {
        ZStack {
            T.red
            ZStack {
                JMark().trim(from: 0, to: trim).stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                JMark().fill(Color.white).opacity(filled ? 1 : 0).scaleEffect(filled ? 1 : 0.9)
            }
            .frame(width: 120, height: 130)
            .scaleEffect(fade ? 1.25 : 1)
        }
        .opacity(fade ? 0 : 1)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9)) { trim = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { filled = true } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { withAnimation(.easeIn(duration: 0.35)) { fade = true } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { show = false }
        }
    }
}
