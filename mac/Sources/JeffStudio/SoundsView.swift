import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SoundsView: View {
    @EnvironmentObject var s: AppSettings

    var body: some View {
        Page(title: L.t("لوحة التفاعلات"), sub: L.t("اضغط على أي تفاعل ليسمعه الجميع — أنت ومن في المكالمة.")) {
            Card {
                HStack(spacing: 14) {
                    ParamSlider(title: L.t("حجم التفاعلات"), value: Binding(get: { s.soundVolume * 100 }, set: { s.soundVolume = $0 / 100 }), range: 0...150, unit: "%")
                    JButton(title: L.t("إيقاف كل الأصوات"), icon: "stop.fill", filled: false) { VoiceEngine.shared.stopSounds() }
                    JButton(title: L.t("إضافة صوت من ملف"), icon: "plus") { addFile() }
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                ForEach(s.allSounds) { item in SoundTile(item: item) }
            }
        }
    }

    private func addFile() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.audio]
        p.allowsMultipleSelection = true
        guard p.runModal() == .OK else { return }
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("JeffStudio/Sounds")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for u in p.urls {
            let id = "u_" + UUID().uuidString
            let dest = dir.appendingPathComponent(id + "." + u.pathExtension)
            guard (try? FileManager.default.copyItem(at: u, to: dest)) != nil, Synth.load(dest) != nil else { continue }
            s.userSounds.append(SoundItem(id: id, icon: "🎵", name: u.deletingPathExtension().lastPathComponent, file: dest.path))
        }
    }
}

struct SoundTile: View {
    let item: SoundItem
    @EnvironmentObject var s: AppSettings
    @State private var hit = false

    var body: some View {
        VStack(spacing: 8) {
            Button {
                s.click()
                VoiceEngine.shared.play(item)
                hit = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { hit = false }
            } label: {
                VStack(spacing: 6) {
                    Text(item.icon).font(.system(size: 32))
                    Text(item.title).font(.system(size: 12.5, weight: .bold)).foregroundColor(T.text).lineLimit(1)
                }
                .frame(maxWidth: .infinity, minHeight: 78)
                .contentShape(Rectangle())
                .scaleEffect(hit ? 0.93 : 1)
                .animation(.spring(response: 0.2, dampingFraction: 0.5), value: hit)
            }
            .buttonStyle(.plain)
            KeyField(action: "sound:" + item.id)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(hit ? T.soft : T.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(hit ? T.red : T.line, lineWidth: 1))
        .contextMenu {
            if item.file != nil {
                Button(L.t("حذف")) {
                    s.userSounds.removeAll { $0.id == item.id }
                    s.hotkeys["sound:" + item.id] = nil
                    Synth.forget(item.id)
                    if let f = item.file { try? FileManager.default.removeItem(atPath: f) }
                    Actions.registerAll()
                }
            }
        }
    }
}
