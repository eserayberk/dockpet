import SwiftUI

enum AngerReason { case poke, shake, thrown, woken, ignored, test, hotkey }

/// Öfkenin görünür anları (görseli `AngerHost.angerCue` çizer)
enum AngerCue: Equatable {
    case levelUp                                // kademe atladı: işini bırakır, irkilir
    case rage                                   // öfke nöbeti: işini bırakır, kıvılcım, buhar, kırmızı kenar
    case rageEnd                                // nöbet bitti ya da kesildi
    case steam(count: Int, power: CGFloat)      // kulaklardan buhar
    case tantrumStomp(NSRect)                   // nöbette tepinir: bu karenin çerçevesinde ayağının dibinde toz
    case stomp                                  // sinirli: ayak vurur, toz
    case boil                                   // beyin fokurdar
    case gesture(PetGesture, side: CGFloat?)    // el hareketi başladı (side nil: imlecin olduğu taraf)
    case gestureStep(CGFloat, jab: Bool)        // el hareketi ilerliyor (0…1); jab: itişte sarsıntı ve kıvılcım
    case gestureEnd
    case heart                                  // okşanırken kalp
    case calmed(petted: Bool)                   // sakinleşti: okşanarak ya da kısayolla
}

/// Öfkenin karakterden istedikleri: durumu, görünümü ve görsel etkiler. `PetController` sağlar
protocol AngerHost: AnyObject {
    var dragging: Bool { get }
    var airborne: Bool { get }
    var menuIsOpen: Bool { get }
    /// Tuhaflık oynuyor
    var acting: Bool { get }
    /// Başka bir Mac'e ziyarette
    var visiting: Bool { get }
    /// Fare burada yavaşça gezinirse okşanıyor sayılır
    var strokeArea: NSRect { get }
    /// Görünen öfke, nöbet ve tepinme (PetState: çizim bunları okur)
    var angerShown: CGFloat { get set }
    var rageShown: CGFloat { get set }
    var stompingShown: Bool { get set }
    var flash: (text: String, color: UInt32, until: CFTimeInterval)? { get set }
    func angerCue(_ c: AngerCue, now: CFTimeInterval)
}

/// Öfke 0 … 1: 0.25 gıcık, 0.55 sinirli (kendiliğinden el hareketi çeker), 1 öfke nöbeti (kTantrum sn; sonra 6 sn yenisi olmaz).
/// Art arda dürtmek katlanarak sinirlendirir; 2 sn rahat bırakılınca kendi kendine soğur; okşamak yatıştırır.
/// İlgi görmek can sıkıntısını bitirir (`mood`); uzun süre ilgisiz kalınca gıcıklaşır.
final class AngerEngine {
    weak var host: AngerHost?
    let mood: MoodEngine
    private let defaults: UserDefaults
    private let clock: () -> CFTimeInterval
    var mouseLocation: () -> NSPoint = { NSEvent.mouseLocation }

    var rudeOn: Bool {                         // ayıp hareketler (nah, orta parmak); kapalıyken yerine yumruk sallar
        didSet { defaults.set(!rudeOn, forKey: "rudeOff") }
    }
    private(set) var anger: CGFloat = 0        // ham öfke 0 … 1 (görünen öfke buna yumuşakça yaklaşır)
    private var lastAngerAt: CFTimeInterval = 0
    private(set) var level = 0                 // 0 sakin, 1 gıcık, 2 sinirli
    private var pokeTimes: [CFTimeInterval] = []
    private var shakeSign: CGFloat = 0
    private(set) var rageStart: CFTimeInterval?
    private var rageCooldown: CFTimeInterval = 0
    private var nextSteam: CFTimeInterval = 0
    private var nextStomp: CFTimeInterval = 0
    private var nextBoil: CFTimeInterval = 0
    private var lastMouse: NSPoint
    private var petTime: CGFloat = 0           // fare karakterin üstünde yavaşça gezdikçe dolar
    private var nextHeart: CFTimeInterval = 0
    private var calmedByPet = false
    private var ignoredGrump = false
    var gestureStart: CFTimeInterval?          // el hareketinin başı (bomba elde: avuç açık durur, hareket ilerlemez)
    private var nextGesture: CFTimeInterval = 0
    private var lastGesture: PetGesture?

    init(mood: MoodEngine, defaults: UserDefaults = .standard, clock: @escaping () -> CFTimeInterval = CACurrentMediaTime) {
        self.mood = mood
        self.defaults = defaults
        self.clock = clock
        rudeOn = !defaults.bool(forKey: "rudeOff")
        lastMouse = NSEvent.mouseLocation
    }

    /// Öfkeyi artırır; kademe atlayınca söylenir, 1'e ulaşınca patlar
    func add(_ amount: CGFloat, reason: AngerReason) {
        guard rageStart == nil else { return }
        let now = clock()
        if reason != .ignored { mood.poke() }             // ilgi gördü: sıkıntı/uyku biter
        anger = min(1, anger + amount)
        lastAngerAt = now
        calmedByPet = false
        if anger >= 1 && (now > rageCooldown || reason == .hotkey) { startRage(); return }
        anger = min(anger, 0.97)
        let lv = anger >= 0.55 ? 2 : (anger >= 0.25 ? 1 : 0)
        if lv > level {
            host?.angerCue(.levelUp, now: now)
            if lv == 2 {
                nextGesture = now + 0.9
                host?.flash = (["Yeter ama! 😠", "Sinirlendim! 💢", "Bak kızarım ha! 😡", "Dokunma bana! 😤"].randomElement()!, 0xFF5A3C, now + 2.4)
            } else if reason != .woken {
                host?.flash = (["Hıh! 😒", "Dürtme beni 😤", "Ne oluyor? 😑", "Hop hop! 😒"].randomElement()!, 0xFF8A4A, now + 2)
            }
        }
        level = max(level, lv)
    }

    /// Tek tık hafif gıcıklık; kısa sürede art arda tıklamak katlanarak sinirlendirir
    func pokeAnger() {
        let now = clock()
        pokeTimes = pokeTimes.filter { now - $0 < 2.5 } + [now]
        let n = CGFloat(pokeTimes.count)
        add(0.05 + 0.05 * (n - 1), reason: .poke)         // 1. tık 0.05, 5. tık 0.25 …
    }

    /// Sürüklenirken sertçe sallanıyor (dir ±1; nil: sürükleme yeni başladı): her yön değişiminde biraz sinirlenir
    func shake(_ dir: CGFloat?) {
        if let d = dir, shakeSign != 0 && d != shakeSign { add(0.07, reason: .shake) }
        shakeSign = dir ?? 0
    }

    /// Yatıştırır (okşama, yemek)
    func soothe(_ amount: CGFloat) {
        guard anger > 0 else { return }
        anger = max(0, anger - amount)
        if anger < 0.25 { level = anger < 0.08 ? 0 : 1 }
    }

    /// Kısayol: hemen sakinleşir
    func calm() {
        let now = clock()
        if rageStart != nil { finishRage(now) }
        endGesture()
        anger = 0; level = 0
        host?.flash = (["Tamam, sakinim 😌", "Peki peki… 😌"].randomElement()!, 0x9BE04A, now + 2.2)
        host?.angerCue(.calmed(petted: false), now: now)
    }

    /// Kısayol / test: en az sinirli kademeye çıkar ve bu el hareketini hemen çeker (4 sn kendiliğinden yenisi gelmez)
    func provoke(_ g: PetGesture?) {
        let now = clock()
        anger = max(anger, 0.7); level = 2; lastAngerAt = now
        nextGesture = now + 4
        startGesture(g)
    }

    /// Öfke tavana vurdu: öfke nöbeti (yumruklar havada, tepinir, buhar, titreme), sonra sinirli kademeye iner
    func startRage() {
        guard let h = host, !h.dragging, !h.visiting else { return }    // ziyaretteyken patlamaz
        let now = clock()
        if rageStart != nil { finishRage(now) }
        endGesture()
        rageStart = now
        anger = 1
        level = 2
        pokeTimes = []
        h.angerCue(.rage, now: now)
        h.flash = (["GRRR! 😡", "Yeter artık! 🤬", "Çıldıracağım! 💢"].randomElement()!, 0xFF3B2F, now + 2.4)
    }

    func finishRage(_ now: CFTimeInterval) {
        rageStart = nil
        rageCooldown = now + 6
        anger = 0.6
        lastAngerAt = now
        host?.angerCue(.rageEnd, now: now)
    }

    /// İmlecin olduğu tarafa el hareketi çeker (ayıp hareketler kapalıysa yumruk sallar)
    func startGesture(_ forced: PetGesture? = nil, side: CGFloat? = nil) {
        let now = clock()
        var kind: PetGesture = .fist
        if let f = forced { kind = f } else if rudeOn {
            kind = [PetGesture.nah, .finger].filter { $0 != lastGesture }.randomElement() ?? .nah
        }
        if (kind == .nah || kind == .finger) && !rudeOn { kind = .fist }
        lastGesture = kind
        gestureStart = now
        host?.angerCue(.gesture(kind, side: side), now: now)
        switch kind {
        case .nah: host?.flash = (["Nah! 😝", "Al sana nah! 😜", "Nah yersin! 😝", "Bak bak, nah! 😛"].randomElement()!, 0xFF5A3C, now + 2)
        case .finger: host?.flash = (["Al bunu! 🖕", "Hıh! 🖕😤", "Sana da! 🖕"].randomElement()!, 0xFF5A3C, now + 2)
        case .fist: host?.flash = (["Gel gel! 👊", "Döverim ha! 👊", "Yaklaş da gör! 👊"].randomElement()!, 0xFF5A3C, now + 2)
        case .open, .point: break
        }
    }

    func endGesture() {
        gestureStart = nil
        host?.angerCue(.gestureEnd, now: clock())
    }

    /// `f`: karakterin bu karedeki çerçevesi (nöbette tepinirken toz ayağının dibinden kalkar)
    func update(now: CFTimeInterval, dt: CGFloat, f: NSRect) {
        guard let h = host else { return }
        // el hareketi: ~1.9 sn sürer; sürüklenince ya da uyuyunca yarıda kalır
        if let gs = gestureStart {
            let p = CGFloat((now - gs) / 1.9)
            if p >= 1 || h.dragging || mood.sleeping || h.menuIsOpen {
                endGesture()
            } else {
                // her itişte ufak sarsıntı ve kıvılcım
                h.angerCue(.gestureStep(p, jab: p > 0.18 && p < 0.85 && Int((p - 0.18) * 6.5) != Int((p - 0.18 - dt / 1.9) * 6.5)), now: now)
            }
        } else if anger > 0.55 && rageStart == nil && now > nextGesture && !h.acting
                    && !h.dragging && !h.airborne && !mood.sleeping && !h.menuIsOpen {
            nextGesture = now + .random(in: 3.2...5.5)
            startGesture()
        }

        // öfke nöbeti: kTantrum sn sürer, sonra sinirli kademeye iner
        if let r = rageStart {
            let p = CGFloat((now - r) / kTantrum)
            if p >= 1 || h.dragging {
                finishRage(now)                              // bitti ya da sürüklenip yarıda kesildi
            } else {
                h.rageShown = smooth01(p / 0.12) * (1 - smooth01(seg(p, 0.8, 1)))
                if now > nextSteam { nextSteam = now + 0.14; h.angerCue(.steam(count: 2, power: 1.6), now: now) }
                if now > nextStomp { nextStomp = now + 0.3; h.angerCue(.tantrumStomp(f), now: now) }
            }
        } else {
            h.rageShown = max(0, h.rageShown - dt * 3)
        }

        // ilgisiz kalınca huysuzlaşır (gıcık kademesini geçmez)
        if mood.boredSince.map({ now - $0 > 60 }) ?? false, !mood.sleeping, anger < 0.3 {
            anger = min(0.3, anger + 0.01 * dt)
            lastAngerAt = now
            if anger >= 0.25 && !ignoredGrump {
                ignoredGrump = true
                add(0, reason: .ignored)
                h.flash = (["Kimse ilgilenmiyor… 😒", "Hıh, unutuldum 😤"].randomElement()!, 0xFF8A4A, now + 2.8)
            }
        } else if mood.boredSince == nil {
            ignoredGrump = false
        }

        // okşama: fare karakterin üstünde yavaşça gezinir
        let m = mouseLocation()
        let speed = hypot(m.x - lastMouse.x, m.y - lastMouse.y) / max(dt, 1.0 / 240)
        lastMouse = m
        let hovering = h.strokeArea.contains(m) && !h.dragging && !h.menuIsOpen
        if hovering && speed > 25 && speed < 900 { petTime = min(1.5, petTime + dt) } else { petTime = max(0, petTime - dt * 0.8) }
        let petting = petTime > 0.35 && anger > 0.02 && rageStart == nil
        if petting {
            mood.lastPoke = now
            soothe(0.3 * dt)
            if now > nextHeart {
                nextHeart = now + .random(in: 0.25...0.45)
                h.angerCue(.heart, now: now)
            }
            if !calmedByPet && anger < 0.06 {
                calmedByPet = true
                anger = 0
                level = 0
                h.flash = (["Hmm… tamam, geçti 😌", "Peki, affettim 🥰", "Oh be… sakinim 😌"].randomElement()!, 0x9BE04A, now + 2.6)
                h.angerCue(.calmed(petted: true), now: now)
            }
        } else if rageStart == nil && now - lastAngerAt > 2 {
            anger = max(0, anger - 0.055 * dt)                  // kendi kendine yavaşça soğur (1 → 0 ≈ 18 sn)
        }
        if anger < 0.2 { level = anger < 0.08 ? 0 : min(level, 1) }
        if anger < 0.5 { level = min(level, 1) }

        // görünüm
        let target = rageStart != nil ? 1 : anger
        var shown = h.angerShown + (target - h.angerShown) * min(1, dt * 5)
        if shown < 0.003 { shown = 0 }
        h.angerShown = shown
        let busy = h.dragging || h.airborne || mood.sleeping
        h.stompingShown = !busy && rageStart == nil && shown > 0.55

        guard !busy || rageStart != nil else { return }
        // gıcık+: kulaklardan buhar
        if shown > 0.25 && now > nextSteam && rageStart == nil {
            nextSteam = now + Double(1.1 - 0.75 * shown) * .random(in: 0.8...1.2)
            h.angerCue(.steam(count: shown > 0.55 ? 2 : 1, power: 0.8 + shown), now: now)
        }
        // sinirli: ayak vurdukça toz
        if h.stompingShown && now > nextStomp {
            nextStomp = now + 0.36
            h.angerCue(.stomp, now: now)
        }
        // beyin fokurdar
        if shown > 0.5 && now > nextBoil {
            nextBoil = now + .random(in: 0.12...0.3)
            h.angerCue(.boil, now: now)
        }
    }
}
