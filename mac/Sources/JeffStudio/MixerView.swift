import AppKit
import SwiftUI

struct MixerView: View {
    @EnvironmentObject var s: AppSettings
    @EnvironmentObject var mixer: AppMixer

    var body: some View {
        Page(title: L.t("ميكسر التطبيقات"), sub: L.t("تحكّم في صوت كل تطبيق وقسّمها إلى قنوات.")) {
            if !mixer.supported {
                Card {
                    Label(L.t("ميكسر التطبيقات يحتاج macOS 14.4 أو أحدث. حدّث نظامك لاستخدامه."), systemImage: "exclamationmark.triangle.fill")
                        .foregroundColor(T.text)
                }
            } else {
                HStack(spacing: 12) {
                    ForEach(0..<4, id: \.self) { ch in ChannelStrip(ch: ch) }
                }
                Card(title: L.t("التطبيقات التي تُصدر صوتاً"), icon: "app.badge") {
                    if mixer.apps.isEmpty {
                        Text(L.t("لا توجد تطبيقات تُصدر صوتاً الآن.")).foregroundColor(T.sub)
                    } else {
                        ForEach(mixer.apps) { app in AppRow(app: app) }
                    }
                    Text(L.t("عند أول تغيير سيطلب macOS إذن «تسجيل صوت النظام».")).font(.system(size: 11)).foregroundColor(T.sub)
                }
            }
        }
        .onAppear { mixer.refresh() }
    }
}

struct ChannelStrip: View {
    let ch: Int
    @EnvironmentObject var s: AppSettings
    @EnvironmentObject var mixer: AppMixer

    var body: some View {
        let count = mixer.apps.filter { mixer.mix(for: $0).channel == ch }.count
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: AppMixer.channelIcons[ch]).foregroundColor(T.red)
                Text(L.t(AppMixer.channels[ch])).font(.system(size: 14, weight: .bold)).foregroundColor(T.text)
                Spacer()
                Text("\(count)").font(.system(size: 11, weight: .bold)).foregroundColor(T.sub)
            }
            Slider(value: Binding(get: { s.channelVol[ch] }, set: { s.channelVol[ch] = $0; mixer.applyAll() }), in: 0...1.5).tint(T.red)
            HStack {
                Text("\(Int(s.channelVol[ch] * 100))%").font(.system(size: 12).monospacedDigit()).foregroundColor(T.sub)
                Spacer()
                Button {
                    s.click()
                    s.channelMute[ch].toggle()
                    mixer.applyAll()
                } label: {
                    Image(systemName: s.channelMute[ch] ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .foregroundColor(s.channelMute[ch] ? .white : T.red)
                        .frame(width: 30, height: 26)
                        .background(RoundedRectangle(cornerRadius: 7).fill(s.channelMute[ch] ? T.red : T.soft))
                }
                .buttonStyle(.plain)
                .help(L.t("كتم"))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(T.line, lineWidth: 1))
    }
}

struct AppRow: View {
    let app: AudioApp
    @EnvironmentObject var mixer: AppMixer

    var body: some View {
        let m = mixer.mix(for: app)
        HStack(spacing: 12) {
            if let icon = NSRunningApplication(processIdentifier: app.pid)?.icon {
                Image(nsImage: icon).resizable().frame(width: 26, height: 26)
            } else {
                Image(systemName: "app.fill").frame(width: 26, height: 26).foregroundColor(T.sub)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name).font(.system(size: 13, weight: .semibold)).foregroundColor(T.text).lineLimit(1)
                if app.playing { Text("♪").font(.system(size: 10)).foregroundColor(T.red) }
            }
            .frame(width: 150, alignment: .leading)
            Picker("", selection: Binding(get: { m.channel }, set: { var n = m; n.channel = $0; mixer.setMix(n, for: app) })) {
                ForEach(0..<4, id: \.self) { Text(L.t(AppMixer.channels[$0])).tag($0) }
            }
            .labelsHidden()
            .frame(width: 120)
            Slider(value: Binding(get: { m.volume }, set: { var n = m; n.volume = $0; mixer.setMix(n, for: app) }), in: 0...1.5).tint(T.red)
            Text("\(Int(m.volume * 100))%").font(.system(size: 12).monospacedDigit()).foregroundColor(T.sub).frame(width: 44)
            Button {
                AppSettings.shared.click()
                var n = m; n.muted.toggle(); mixer.setMix(n, for: app)
            } label: {
                Image(systemName: m.muted ? "speaker.slash.fill" : "speaker.wave.2.fill").foregroundColor(m.muted ? T.red : T.sub)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }
}
