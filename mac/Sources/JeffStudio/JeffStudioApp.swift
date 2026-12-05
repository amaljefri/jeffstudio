import AppKit
import AVFoundation
import SwiftUI

@main
struct JeffStudioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var settings = AppSettings.shared
    @StateObject private var engine = VoiceEngine.shared
    @StateObject private var mixer = AppMixer.shared
    @StateObject private var capture = ScreenCapture.shared
    @StateObject private var toast = Toast.shared

    var body: some Scene {
        WindowGroup("JeffStudio") {
            RootView()
                .environmentObject(settings)
                .environmentObject(engine)
                .environmentObject(mixer)
                .environmentObject(capture)
                .environmentObject(toast)
                .frame(minWidth: 960, minHeight: 640)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        MenuBarExtra("JeffStudio", systemImage: "waveform.circle.fill") {
            MenuContent()
                .environmentObject(settings)
                .environmentObject(capture)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        AppSettings.shared.applyTheme()
        HotKeys.shared.install()
        Actions.registerAll()
        AVCaptureDevice.requestAccess(for: .audio) { ok in
            DispatchQueue.main.async { VoiceEngine.shared.boot(micAllowed: ok) }
        }
        AppMixer.shared.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        AppMixer.shared.removeAll()
        if ScreenCapture.shared.recording { ScreenCapture.shared.stopRecording() }
        VoiceEngine.shared.stop()
    }
}

struct MenuContent: View {
    @EnvironmentObject var s: AppSettings
    @EnvironmentObject var cap: ScreenCapture

    var body: some View {
        Toggle(L.t("تشغيل مغيّر الصوت"), isOn: $s.voiceOn)
        Toggle(L.t("كتم المايك"), isOn: $s.micMuted)
        Divider()
        Menu(L.t("الأصوات")) {
            ForEach(s.allVoices) { v in
                Button((v.id == s.voiceId ? "✓ " : "") + v.icon + "  " + v.title) { s.pick(v) }
            }
        }
        Menu(L.t("التفاعلات")) {
            ForEach(s.allSounds) { item in
                Button(item.icon + "  " + item.title) { VoiceEngine.shared.play(item) }
            }
        }
        Divider()
        Button(cap.recording ? L.t("إيقاف التسجيل") : L.t("بدء التسجيل")) { cap.toggleRecording() }
        Button(L.t("حفظ آخر لحظة")) { cap.saveMoment() }
        Button(L.t("لقطة شاشة")) { cap.screenshot() }
        Divider()
        Button(L.t("فتح JeffStudio")) {
            NSApp.activate(ignoringOtherApps: true)
            NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
        }
        Button(L.t("خروج")) { NSApp.terminate(nil) }
    }
}
