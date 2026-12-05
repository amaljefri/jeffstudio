import SwiftUI

struct MicView: View {
    @EnvironmentObject var s: AppSettings
    @EnvironmentObject var engine: VoiceEngine

    var body: some View {
        Page(title: L.t("تنظيف المايك"), sub: L.t("إزالة الضجيج والصدى وتحسين وضوح صوتك.")) {
            Card(title: L.t("جهاز الإدخال"), icon: "mic.fill") {
                DevicePicker(selection: $s.inputUID, input: true)
                HStack(spacing: 10) {
                    Text(L.t("مستوى المايك")).font(.system(size: 12)).foregroundColor(T.sub)
                    LevelMeter(level: s.micMuted ? 0 : engine.level)
                }
            }
            Card(title: L.t("إزالة الضجيج"), icon: "wand.and.stars") {
                JToggle(title: L.t("إزالة الضجيج (معالجة أبل الصوتية)"), sub: L.t("تستخدم معالجة الصوت المدمجة في macOS لإزالة الضجيج والصدى."), isOn: $s.mic.noise)
                JToggle(title: L.t("إزالة الهمهمة المنخفضة"), isOn: $s.mic.lowCut)
            }
            Card(title: L.t("المعادل"), icon: "slider.horizontal.3") {
                ParamSlider(title: L.t("جهير"), value: $s.mic.bass, range: -12...12, unit: " dB")
                ParamSlider(title: L.t("وسط"), value: $s.mic.mid, range: -12...12, unit: " dB")
                ParamSlider(title: L.t("حدّة"), value: $s.mic.treble, range: -12...12, unit: " dB")
            }
            Card(title: L.t("بوابة الضجيج"), icon: "door.left.hand.closed") {
                JToggle(title: L.t("بوابة الضجيج"), isOn: $s.mic.gate)
                ParamSlider(title: L.t("حد البوابة"), value: $s.mic.gateDb, range: -80 ... -10, unit: " dB")
            }
            Card(title: L.t("الضاغط"), icon: "waveform.path") {
                JToggle(title: L.t("الضاغط"), isOn: $s.mic.comp)
                ParamSlider(title: L.t("حد الضاغط"), value: $s.mic.compDb, range: -40...0, unit: " dB")
                ParamSlider(title: L.t("تعويض الحجم"), value: $s.mic.makeup, range: 0...20, unit: " dB")
            }
        }
    }
}

struct DevicePicker: View {
    @Binding var selection: String
    let input: Bool
    @State private var devices: [AudioDevice] = []

    var body: some View {
        Picker("", selection: $selection) {
            Text(L.t("الافتراضي")).tag("")
            ForEach(devices) { d in Text(d.name).tag(d.uid) }
        }
        .labelsHidden()
        .frame(maxWidth: 360)
        .onAppear { devices = input ? AudioDevices.inputs : AudioDevices.outputs }
    }
}
