import SwiftUI

struct VoicesView: View {
    @EnvironmentObject var s: AppSettings
    @EnvironmentObject var engine: VoiceEngine
    @State private var cat = "الكل"
    @State private var newName = ""

    private var shown: [Voice] {
        let all = s.allVoices
        return cat == "الكل" ? all : all.filter { $0.cat == cat }
    }

    var body: some View {
        Page(title: L.t("مغيّر الصوت"), sub: L.t("اختر صوتاً وتحدّث — يسمعك الآخرون به في ديسكورد والألعاب.")) {
            Card {
                HStack(spacing: 24) {
                    JToggle(title: L.t("تشغيل مغيّر الصوت"), isOn: $s.voiceOn).fixedSize()
                    JToggle(title: L.t("اسمع صوتي"), isOn: $s.hearSelf).fixedSize()
                    JToggle(title: L.t("كتم المايك"), isOn: $s.micMuted).fixedSize()
                    Spacer()
                }
                HStack(spacing: 10) {
                    Text(L.t("مستوى المايك")).font(.system(size: 12)).foregroundColor(T.sub)
                    LevelMeter(level: s.micMuted ? 0 : engine.level)
                }
                if !engine.status.isEmpty {
                    Text(engine.status).font(.system(size: 11.5)).foregroundColor(T.sub)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Catalog.cats, id: \.self) { c in
                        Button {
                            s.click(); cat = c
                        } label: {
                            Text(L.t(c)).font(.system(size: 12.5, weight: .semibold))
                                .padding(.horizontal, 14).padding(.vertical, 7)
                                .foregroundColor(cat == c ? .white : T.text)
                                .background(Capsule().fill(cat == c ? T.red : T.card))
                                .overlay(Capsule().stroke(T.line, lineWidth: cat == c ? 0 : 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 12)], spacing: 12) {
                ForEach(shown) { v in VoiceCard(v: v) }
            }

            Card(title: L.t("ضبط الصوت"), icon: "slider.horizontal.3") {
                Group {
                    ParamSlider(title: L.t("طبقة الصوت"), value: $s.custom.pitch, range: -12...12, step: 0.5)
                    ParamSlider(title: L.t("جهير"), value: $s.custom.bass, range: -12...12, unit: " dB")
                    ParamSlider(title: L.t("وسط"), value: $s.custom.mid, range: -12...12, unit: " dB")
                    ParamSlider(title: L.t("حدّة"), value: $s.custom.treble, range: -12...12, unit: " dB")
                    ParamSlider(title: L.t("قص المنخفض"), value: $s.custom.lowCut, range: 0...1000, unit: " Hz", step: 10)
                    ParamSlider(title: L.t("قص المرتفع"), value: $s.custom.highCut, range: 0...12000, unit: " Hz", step: 100)
                }
                Group {
                    ParamSlider(title: L.t("صدى القاعة"), value: $s.custom.reverb, range: 0...100, unit: "%")
                    ParamSlider(title: L.t("زمن الصدى"), value: $s.custom.echoMs, range: 0...800, unit: " ms", step: 10)
                    ParamSlider(title: L.t("تكرار الصدى"), value: $s.custom.echoFb, range: 0...90, unit: "%")
                    ParamSlider(title: L.t("كمية الصدى"), value: $s.custom.echoMix, range: 0...100, unit: "%")
                    ParamSlider(title: L.t("تشويش"), value: $s.custom.dist, range: 0...100, unit: "%")
                    ParamSlider(title: L.t("تقطيع رقمي"), value: $s.custom.crush, range: 0...100, unit: "%")
                }
                Group {
                    ParamSlider(title: L.t("تردد الرنين"), value: $s.custom.ringHz, range: 0...400, unit: " Hz")
                    ParamSlider(title: L.t("كمية الرنين"), value: $s.custom.ringMix, range: 0...100, unit: "%")
                    ParamSlider(title: L.t("جوقة"), value: $s.custom.chorus, range: 0...100, unit: "%")
                    ParamSlider(title: L.t("الحجم"), value: $s.custom.volume, range: 0...200, unit: "%")
                    HStack(spacing: 24) {
                        JToggle(title: L.t("روبوت"), isOn: $s.custom.robot).fixedSize()
                        JToggle(title: L.t("همس"), isOn: $s.custom.whisper).fixedSize()
                    }
                }
                Divider()
                HStack(spacing: 10) {
                    TextField(L.t("اسم الصوت"), text: $newName).textFieldStyle(.roundedBorder).frame(maxWidth: 220)
                    JButton(title: L.t("حفظ كصوت خاص"), icon: "star.fill") {
                        let name = newName.trimmingCharacters(in: .whitespaces)
                        let cv = CustomVoice(id: "c_" + UUID().uuidString, name: name.isEmpty ? L.t("أصواتي") + " \(s.customVoices.count + 1)" : name, params: s.custom)
                        s.customVoices.append(cv)
                        s.voiceId = cv.id
                        newName = ""
                    }
                    JButton(title: L.t("إعادة الضبط"), icon: "arrow.counterclockwise", filled: false) {
                        s.custom = s.currentVoice?.params ?? VoiceParams()
                    }
                    Spacer()
                }
            }
        }
    }
}

struct VoiceCard: View {
    let v: Voice
    @EnvironmentObject var s: AppSettings
    @State private var hover = false

    var body: some View {
        let selected = s.voiceId == v.id && s.voiceOn
        Button {
            s.click()
            s.pick(v)
        } label: {
            VStack(spacing: 8) {
                Text(v.icon).font(.system(size: 34))
                Text(v.title).font(.system(size: 12.5, weight: .bold)).foregroundColor(selected ? T.red : T.text).lineLimit(1)
                if selected && s.custom != v.params {
                    Text(L.t("معدّل")).font(.system(size: 10)).foregroundColor(T.sub)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 104)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(selected ? T.soft : T.card))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(selected ? T.red : T.line, lineWidth: selected ? 2 : 1))
            .scaleEffect(hover ? 1.03 : 1)
            .animation(.easeOut(duration: 0.12), value: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .contextMenu {
            if v.custom {
                Button(L.t("حذف")) {
                    s.customVoices.removeAll { $0.id == v.id }
                    if s.voiceId == v.id { s.pick(Catalog.normal) }
                }
            }
        }
    }
}
