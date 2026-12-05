import Foundation

/// Everything that shapes a voice. Mirrors the Windows app's parameters where macOS has a matching Audio Unit.
struct VoiceParams: Codable, Equatable {
    var pitch: Double = 0        // semitones, -12...12
    var bass: Double = 0         // dB
    var mid: Double = 0          // dB
    var treble: Double = 0       // dB
    var lowCut: Double = 0       // Hz, 0 = off
    var highCut: Double = 0      // Hz, 0 = off
    var reverb: Double = 0       // 0...100
    var echoMs: Double = 0       // 0...800
    var echoFb: Double = 0       // 0...90
    var echoMix: Double = 0      // 0...100
    var dist: Double = 0         // 0...100
    var crush: Double = 0        // 0...100
    var ringHz: Double = 0       // 0...400
    var ringMix: Double = 0      // 0...100
    var chorus: Double = 0       // 0...100
    var volume: Double = 100     // percent, 0...200
    var robot: Bool = false
    var whisper: Bool = false
}

struct Voice: Identifiable, Equatable {
    let id: String
    let icon: String
    let name: String      // Arabic key, or the user's own name for custom voices
    let cat: String
    let params: VoiceParams
    var custom = false
    var title: String { custom ? name : L.t(name) }
}

struct CustomVoice: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var params: VoiceParams
}

struct MicParams: Codable, Equatable {
    var noise = false
    var lowCut = true
    var bass: Double = 0
    var mid: Double = 0
    var treble: Double = 0
    var gate = false
    var gateDb: Double = -50
    var comp = false
    var compDb: Double = -20
    var makeup: Double = 0
}

struct HotKey: Codable, Equatable {
    var keyCode: UInt32
    var mods: UInt32
    var label: String
}

struct AppMix: Codable, Equatable {
    var channel: Int     // 0 game, 1 chat, 2 media, 3 aux
    var volume: Double   // 0...1.5
    var muted: Bool
}

struct SoundItem: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var icon: String
    var name: String
    var file: String?    // custom sounds only
    var title: String { file == nil ? L.t(name) : name }
}

enum Catalog {
    static let cats = ["الكل", "بشري", "مخلوقات", "أجهزة", "أماكن", "مؤثرات", "أصواتي"]

    private static func v(_ id: String, _ icon: String, _ name: String, _ cat: String, _ f: (inout VoiceParams) -> Void) -> Voice {
        var p = VoiceParams()
        f(&p)
        return Voice(id: id, icon: icon, name: name, cat: cat, params: p)
    }

    static let normal = Voice(id: "normal", icon: "🎤", name: "صوت عادي", cat: "بشري", params: VoiceParams())

    static let voices: [Voice] = [
        normal,
        v("deep", "🎙", "صوت عميق", "بشري") { $0.bass = 4; $0.pitch = -6 },
        v("narrator", "📖", "الراوي", "بشري") { $0.bass = 5; $0.treble = 2; $0.reverb = 12; $0.pitch = -5 },
        v("female", "👩", "صوت نسائي", "بشري") { $0.bass = -4; $0.treble = 2; $0.pitch = 9 },
        v("male", "👨", "صوت رجالي", "بشري") { $0.bass = 3; $0.pitch = -8 },
        v("child", "👶", "طفل", "بشري") { $0.bass = -6; $0.pitch = 12 },
        v("old", "👴", "عجوز", "بشري") { $0.lowCut = 180; $0.pitch = 3; $0.chorus = 20 },
        v("giant", "🗿", "العملاق", "مخلوقات") { $0.bass = 6; $0.reverb = 18; $0.pitch = -11 },
        v("chipmunk", "🐿", "السنجاب", "مخلوقات") { $0.pitch = 12 },
        v("demon", "😈", "الشيطان", "مخلوقات") { $0.volume = 70; $0.dist = 18; $0.chorus = 35; $0.reverb = 25; $0.bass = 5; $0.pitch = -12 },
        v("monster", "👹", "الوحش", "مخلوقات") { $0.ringHz = 38; $0.ringMix = 45; $0.dist = 12; $0.pitch = -10 },
        v("alien", "👽", "فضائي", "مخلوقات") { $0.ringHz = 120; $0.ringMix = 40; $0.chorus = 30; $0.pitch = 7 },
        v("ghost", "👻", "شبح", "مخلوقات") { $0.whisper = true; $0.reverb = 65; $0.echoMs = 300; $0.echoFb = 40; $0.echoMix = 35; $0.volume = 130 },
        v("zombie", "🧟", "زومبي", "مخلوقات") { $0.volume = 75; $0.dist = 25; $0.highCut = 4500; $0.pitch = -8 },
        v("robot", "🤖", "روبوت", "أجهزة") { $0.robot = true; $0.treble = 3; $0.volume = 120 },
        v("cyborg", "🦾", "سايبورغ", "أجهزة") { $0.ringHz = 70; $0.ringMix = 50; $0.crush = 15; $0.chorus = 30; $0.pitch = -5 },
        v("radio", "📻", "جهاز لاسلكي", "أجهزة") { $0.lowCut = 450; $0.highCut = 2900; $0.dist = 22; $0.volume = 130 },
        v("phone", "☎", "هاتف قديم", "أجهزة") { $0.lowCut = 350; $0.highCut = 3200; $0.dist = 6; $0.mid = 5 },
        v("mega", "📣", "مكبر صوت", "أجهزة") { $0.lowCut = 550; $0.highCut = 4200; $0.dist = 40; $0.mid = 6; $0.echoMs = 110; $0.echoFb = 10; $0.echoMix = 18 },
        v("8bit", "👾", "ألعاب 8-بت", "أجهزة") { $0.crush = 62; $0.pitch = 3 },
        v("cathedral", "⛪", "قاعة ضخمة", "أماكن") { $0.reverb = 80 },
        v("cave", "🕳", "كهف", "أماكن") { $0.reverb = 50; $0.echoMs = 260; $0.echoFb = 45; $0.echoMix = 40 },
        v("stadium", "🏟", "ملعب", "أماكن") { $0.echoMs = 420; $0.echoFb = 35; $0.echoMix = 38; $0.reverb = 28; $0.lowCut = 180 },
        v("water", "🌊", "تحت الماء", "أماكن") { $0.highCut = 1000; $0.chorus = 50; $0.volume = 150 },
        v("bathroom", "🚿", "حمّام", "أماكن") { $0.reverb = 38; $0.treble = 4; $0.bass = -2 },
        v("whisper", "🤫", "همس", "مؤثرات") { $0.whisper = true; $0.treble = 2; $0.volume = 130 },
        v("choir", "👥", "جوقة", "مؤثرات") { $0.chorus = 85; $0.reverb = 28 },
        v("drunk", "🥴", "دوخة", "مؤثرات") { $0.chorus = 60; $0.pitch = -4 },
        v("anon", "🕶", "مجهول الهوية", "مؤثرات") { $0.highCut = 5500; $0.chorus = 15; $0.pitch = -8 },
        v("studio", "🎧", "ستوديو", "مؤثرات") { $0.lowCut = 80; $0.bass = 2; $0.mid = -1; $0.treble = 4; $0.volume = 115 },
        v("rage", "🔥", "غضب", "مؤثرات") { $0.volume = 60; $0.dist = 70; $0.bass = 6; $0.pitch = -5 },
    ]

    static let sounds: [SoundItem] = {
        let t = ["airhorn", "📢", "بوق الهواء", "rimshot", "🥁", "با دوم تس", "clap", "👏", "تصفيق", "sad", "🎺", "بوق حزين",
                 "boom", "💥", "بوم", "ding", "🔔", "إجابة صحيحة", "buzzer", "❌", "إجابة خاطئة", "cricket", "🦗", "صراصير الصمت",
                 "laser", "🔫", "ليزر", "coin", "💰", "عملة", "levelup", "⭐", "مستوى جديد", "siren", "🚨", "صفارة إنذار",
                 "drumroll", "🎯", "طبول التشويق", "heart", "❤", "نبض القلب", "boing", "🌀", "بوينغ", "slide", "📉", "سقوط",
                 "pop", "🎈", "فرقعة", "phone", "☎", "هاتف يرن", "gameover", "💀", "انتهت اللعبة", "tada", "🎉", "تادا!", "thunder", "⚡", "رعد"]
        var l: [SoundItem] = []
        var i = 0
        while i < t.count { l.append(SoundItem(id: "b_" + t[i], icon: t[i + 1], name: t[i + 2], file: nil)); i += 3 }
        return l
    }()
}
