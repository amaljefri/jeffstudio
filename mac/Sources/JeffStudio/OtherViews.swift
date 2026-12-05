import AppKit
import SwiftUI

struct CaptureView: View {
    @EnvironmentObject var s: AppSettings
    @EnvironmentObject var cap: ScreenCapture

    var body: some View {
        Page(title: L.t("التسجيل واللقطات"), sub: L.t("سجّل الشاشة، واحفظ آخر اللحظات، والتقط صوراً.")) {
            if cap.needsPermission {
                Card {
                    Label(L.t("يحتاج إذن «تسجيل الشاشة». افتح الإعدادات وفعّل JeffStudio ثم أعد فتح التطبيق."), systemImage: "lock.fill")
                        .foregroundColor(T.text)
                    JButton(title: L.t("فتح إعدادات الخصوصية"), icon: "gear") { Privacy.open("Privacy_ScreenCapture") }
                }
            }
            Card(title: L.t("تسجيل الشاشة"), icon: "record.circle") {
                HStack(spacing: 14) {
                    JButton(title: cap.recording ? L.t("إيقاف التسجيل") : L.t("بدء التسجيل"), icon: cap.recording ? "stop.fill" : "record.circle") {
                        cap.toggleRecording()
                    }
                    if let start = cap.recordStart {
                        TimelineView(.periodic(from: start, by: 1)) { ctx in
                            let t = Int(ctx.date.timeIntervalSince(start))
                            HStack(spacing: 6) {
                                Circle().fill(T.red).frame(width: 8, height: 8)
                                Text(L.t("يتم التسجيل…") + String(format: " %02d:%02d", t / 60, t % 60))
                                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit()).foregroundColor(T.text)
                            }
                        }
                    }
                    Spacer()
                    KeyField(action: "rec")
                }
            }
            Card(title: L.t("اللحظات"), icon: "clock.arrow.circlepath") {
                JToggle(title: L.t("تسجيل مستمر لآخر اللحظات"), isOn: Binding(get: { cap.replayOn }, set: { cap.setReplay($0) }))
                HStack(spacing: 12) {
                    Text(L.t("مدة اللحظة")).font(.system(size: 12.5)).foregroundColor(T.text)
                    Picker("", selection: $s.replaySeconds) {
                        ForEach([15, 30, 60, 120], id: \.self) { Text("\($0) " + L.t("ثانية")).tag($0) }
                    }
                    .labelsHidden().frame(width: 130)
                    Spacer()
                    JButton(title: L.t("حفظ آخر لحظة"), icon: "square.and.arrow.down") { cap.saveMoment() }
                    KeyField(action: "moment")
                }
            }
            Card(title: L.t("لقطة شاشة"), icon: "camera.viewfinder") {
                HStack(spacing: 12) {
                    JButton(title: L.t("لقطة شاشة"), icon: "camera.fill") { cap.screenshot() }
                    JButton(title: L.t("فتح المجلد"), icon: "folder", filled: false) { NSWorkspace.shared.open(ScreenCapture.moviesDir) }
                    Spacer()
                    KeyField(action: "shot")
                }
            }
        }
    }
}

enum Privacy {
    static func open(_ pane: String) {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(u) }
    }
}

struct VirtualMicView: View {
    @EnvironmentObject var s: AppSettings
    @State private var bh: AudioDevice? = AudioDevices.blackHole
    static let brew = "brew install blackhole-2ch"

    var body: some View {
        Page(title: L.t("المايك الافتراضي"), sub: L.t("اجعل ديسكورد والألعاب تسمع صوتك المعدّل")) {
            Card {
                Text(L.t("macOS لا يسمح للتطبيقات بإنشاء مايك وهمي بنفسها، لذلك نستخدم BlackHole المجاني (مثل VB-CABLE في ويندوز)."))
                    .foregroundColor(T.text).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Image(systemName: bh != nil ? "checkmark.seal.fill" : "xmark.octagon.fill").foregroundColor(bh != nil ? .green : T.red)
                    Text(bh != nil ? L.t("BlackHole مثبّت ✓") : L.t("BlackHole غير مثبّت")).font(.system(size: 14, weight: .bold)).foregroundColor(T.text)
                    Spacer()
                    JButton(title: L.t("أعد الفحص"), icon: "arrow.clockwise", filled: false) { bh = AudioDevices.blackHole }
                }
            }
            Card(title: L.t("١. ثبّت BlackHole 2ch"), icon: "1.circle.fill") {
                Text(L.t("حمّله من الموقع الرسمي (مجاني)، أو بالأمر:")).foregroundColor(T.sub)
                HStack(spacing: 10) {
                    Text(Self.brew).font(.system(size: 12.5, design: .monospaced)).padding(8)
                        .background(RoundedRectangle(cornerRadius: 8).fill(T.field)).environment(\.layoutDirection, .leftToRight)
                    JButton(title: L.t("نسخ الأمر"), icon: "doc.on.doc", filled: false) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(Self.brew, forType: .string)
                        Toast.shared.show(L.t("تم النسخ"))
                    }
                    JButton(title: L.t("صفحة التحميل"), icon: "arrow.down.circle") {
                        NSWorkspace.shared.open(URL(string: "https://existential.audio/blackhole/")!)
                    }
                }
            }
            Card(title: L.t("٢. وجّه JeffStudio إلى BlackHole"), icon: "2.circle.fill") {
                HStack(spacing: 12) {
                    JButton(title: L.t("استخدم BlackHole كمخرج"), icon: "arrow.triangle.branch") {
                        bh = AudioDevices.blackHole
                        guard let bh else { return }
                        if s.monitorUID.isEmpty || s.monitorUID == bh.uid {
                            s.monitorUID = AudioDevices.defaultOutputUID() == bh.uid ? "" : (AudioDevices.defaultOutputUID() ?? "")
                        }
                        s.outputUID = bh.uid
                        Toast.shared.show(L.t("صوتك المعدّل والتفاعلات تذهب الآن إلى BlackHole، وتسمع التفاعلات من سماعتك."))
                    }
                    .disabled(bh == nil)
                    Spacer()
                }
                HStack {
                    Text(L.t("سماعتي (للاستماع)")).font(.system(size: 12.5)).foregroundColor(T.text).frame(width: 160, alignment: .leading)
                    DevicePicker(selection: $s.monitorUID, input: false)
                }
                JToggle(title: L.t("اسمع صوتي"), isOn: $s.hearSelf)
            }
            Card(title: L.t("٣. اختر المايك في ديسكورد أو اللعبة"), icon: "3.circle.fill") {
                Text(L.t("في ديسكورد: إعدادات المستخدم ← الصوت والفيديو ← جهاز الإدخال ← BlackHole 2ch.")).foregroundColor(T.text)
            }
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var s: AppSettings
    @EnvironmentObject var engine: VoiceEngine

    var body: some View {
        Page(title: L.t("الإعدادات"), sub: "JeffStudio 3.11 — macOS") {
            Card(title: L.t("الأجهزة"), icon: "hifispeaker.2.fill") {
                row(L.t("جهاز الإدخال")) { DevicePicker(selection: $s.inputUID, input: true) }
                row(L.t("المخرج (المايك الافتراضي)")) { DevicePicker(selection: $s.outputUID, input: false) }
                row(L.t("سماعتي (للاستماع)")) { DevicePicker(selection: $s.monitorUID, input: false) }
                HStack {
                    JButton(title: L.t("إعادة تشغيل الصوت"), icon: "arrow.clockwise", filled: false) { engine.start() }
                    Text(engine.status).font(.system(size: 11.5)).foregroundColor(T.sub)
                }
            }
            Card(title: L.t("المظهر"), icon: "paintbrush.fill") {
                row(L.t("المظهر")) {
                    Picker("", selection: $s.theme) {
                        Text(L.t("النظام")).tag(0)
                        Text(L.t("فاتح")).tag(1)
                        Text(L.t("داكن")).tag(2)
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 260)
                }
                row(L.t("اللغة")) {
                    Picker("", selection: $s.lang) {
                        Text("العربية").tag(AppLang.ar)
                        Text("English").tag(AppLang.en)
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 260)
                }
                JToggle(title: L.t("صوت النقر"), sub: L.t("تشغيل صوت خفيف عند الضغط على الأزرار"), isOn: $s.clickSound)
            }
            Card(title: L.t("الاختصارات العامة"), icon: "keyboard") {
                Text(L.t("تعمل حتى والتطبيق في الخلفية.")).font(.system(size: 12)).foregroundColor(T.sub)
                ForEach(Actions.global, id: \.id) { a in
                    row(L.t(a.title)) { KeyField(action: a.id) }
                }
            }
            Card(title: L.t("الأذونات"), icon: "lock.shield.fill") {
                HStack(spacing: 10) {
                    JButton(title: L.t("الميكروفون"), icon: "mic", filled: false) { Privacy.open("Privacy_Microphone") }
                    JButton(title: L.t("تسجيل الشاشة والصوت"), icon: "rectangle.dashed.badge.record", filled: false) { Privacy.open("Privacy_ScreenCapture") }
                }
            }
            Card(title: L.t("حول"), icon: "info.circle.fill") {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(T.red)
                        JMark().fill(.white).padding(9)
                    }
                    .frame(width: 44, height: 44)
                    VStack(alignment: .leading) {
                        Text("JeffStudio 3.11").font(.system(size: 14, weight: .bold)).foregroundColor(T.text)
                        Text("macOS 13+ · Apple Silicon & Intel").font(.system(size: 11.5)).foregroundColor(T.sub)
                    }
                    Spacer()
                    JButton(title: L.t("الموقع"), icon: "globe") { NSWorkspace.shared.open(URL(string: "https://amaljefri.github.io/jeffstudio/")!) }
                }
            }
        }
    }

    private func row<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        HStack {
            Text(title).font(.system(size: 12.5)).foregroundColor(T.text).frame(width: 190, alignment: .leading)
            c()
            Spacer()
        }
    }
}
