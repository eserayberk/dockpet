import SwiftUI

/// Can sıkıntısı ve uykunun görünür anları (görseli `MoodHost.moodCue` çizer)
enum MoodCue: Equatable {
    case sleep                  // uykuya daldı: yürüyorsa durur
    case wake(startle: Bool)    // uyandı; startle: dürtülüp irkildi (gözler açılır, zıplar, beyin fırlar)
    case sigh                   // iç çeker: kafa düşer, ağızdan küçük bir puf
    case z                      // uyurken kafadan Z yükselir
}

/// Can sıkıntısı ve uykunun karakterden istedikleri: "ilgi var" bilgisi, görünüm ve görsel etkiler. `PetController` sağlar
protocol MoodHost: AnyObject {
    /// İlgi var sayılır: sürükleniyor, havada, menü ya da panel açık, ziyarette, hatırlatma, Claude, dosya, YouTube teklifi
    func moodBusy(now: CFTimeInterval) -> Bool
    /// Fare karakterin üstünde
    var mouseOnPet: Bool { get }
    /// Şimdi uyuyamaz: misafir karşısında ya da elde bomba
    var sleepBlocked: Bool { get }
    var walking: Bool { get }
    /// Pil azaldı (bilgisayara tepkiler açıkken): sıkılmış gibi somurtur
    var lowBattery: Bool { get }
    /// Görünen uyku, can sıkıntısı, ayak tıpırdatma ve esneme (PetState: çizim bunları okur)
    var sleepShown: CGFloat { get set }
    var boredShown: CGFloat { get set }
    var tappingShown: Bool { get set }
    var yawnShown: CGFloat { get set }
    var flash: (text: String, color: UInt32, until: CFTimeInterval)? { get set }
    /// El sallama süresi (hoş geldin)
    var greetUntil: CFTimeInterval { get set }
    func addAnger(_ amount: CGFloat, reason: AngerReason)
    func moodCue(_ c: MoodCue, now: CFTimeInterval)
}

/// Can sıkıntısı ve uyku. 75 sn kimse ilgilenmezse sıkılır (esner, iç çeker, ayağını tıpırdatır, boşluğa bakar), sıkılmaya
/// başladıktan 150–300 sn sonra 150–330 sn kestirir. Kullanıcı 150 sn'den uzun boştaysa "uzakta" uyur; dönünce (boşta < 2 sn)
/// esneyip "Hoş geldin!" der. Uyurken dürtülürse irkilip huysuz uyanır.
final class MoodEngine {
    weak var host: MoodHost?
    private let defaults: UserDefaults
    private let clock: () -> CFTimeInterval
    /// Sistem boşta süresi (sn): klavye ya da fareye en son ne zaman dokunuldu
    var idleSeconds: () -> Double = { ReminderStore.idleSeconds }
    /// Zamanlamalar ve can sıkıntısı hareketinin seçimi için
    var random: (ClosedRange<Double>) -> Double = { .random(in: $0) }

    var on: Bool {
        didSet { defaults.set(!on, forKey: "moodOff"); if !on { wake(startle: false) } }
    }
    var lastPoke: CFTimeInterval                // biri en son ne zaman ilgilendi
    var boredSince: CFTimeInterval?
    private var sleepAt: CFTimeInterval = 0
    private var moodNext: CFTimeInterval = 0
    private(set) var sleeping = false
    private(set) var sleptAway = false          // kullanıcı bilgisayardan uzaklaştığı için mi uyudu
    private var sleepUntil: CFTimeInterval = 0
    var yawnStart: CFTimeInterval?
    private var tapUntil: CFTimeInterval = 0
    private var nextZ: CFTimeInterval = 0
    private var lastSighText: CFTimeInterval = 0
    private(set) var boredLook = CGPoint(x: 0.4, y: 0.6)
    private var sysIdle: Double = 0
    private var lastIdleCheck: CFTimeInterval = 0

    init(defaults: UserDefaults = .standard, clock: @escaping () -> CFTimeInterval = CACurrentMediaTime) {
        self.defaults = defaults
        self.clock = clock
        on = !defaults.bool(forKey: "moodOff")
        lastPoke = clock()
    }

    /// İlgi gördü: sıkıntı sayacı baştan başlar, uyuyorsa uyanır
    func poke() {
        lastPoke = clock()
        if sleeping { wake(startle: false) }
    }

    func fallAsleep(away: Bool) {
        guard !sleeping, host?.sleepBlocked != true else { return }    // misafir karşısındayken ya da elde bombayla uyumaz
        let now = clock()
        host?.moodCue(.sleep, now: now)
        sleeping = true
        sleptAway = away
        sleepUntil = now + random(150...330)
        yawnStart = nil
        tapUntil = 0
        boredLook = CGPoint(x: 0, y: 0.4)
        nextZ = now + 1.4
    }

    func wake(startle: Bool) {
        guard sleeping else { return }
        sleeping = false
        let now = clock()
        lastPoke = now
        boredSince = nil
        host?.moodCue(.wake(startle: startle), now: now)
        if startle {
            host?.addAnger(0.45, reason: .woken)                 // uykudan dürtülen zombi huysuz uyanır
            host?.flash = (["Uyuyordum ama! 😠", "Ne var?! 😤", "Uykumu böldün! 💢"].randomElement()!, 0xFF6B4A, now + 2.6)
        } else {
            yawnStart = now + 0.6
            if sleptAway {
                host?.greetUntil = now + 2.6
                host?.flash = ("Hoş geldin! 👋", 0x9BE04A, now + 3)
            } else {
                host?.flash = ("Hıh… uyanığım 🥱", 0xB49CFF, now + 2.6)
            }
        }
    }

    /// Sıkılınca ara ara yaptığı şeyler
    private func boredAct(_ now: CFTimeInterval) {
        moodNext = now + random(6...12)
        let r = random(0...1)
        if r < 0.3 {
            yawnStart = now
        } else if r < 0.55 {
            host?.moodCue(.sigh, now: now)
            if now - lastSighText > 45 && Bool.random() {
                lastSighText = now
                host?.flash = (["Sıkıldım… 😮‍💨", "Of… 🥱", "Kimse benimle oynamıyor 🧠"].randomElement()!, 0xB49CFF, now + 2.8)
            }
        } else if r < 0.78 {
            tapUntil = now + .random(in: 2.5...4)
        } else {
            boredLook = CGPoint(x: (boredLook.x > 0 ? -1 : 1) * .random(in: 0.6...0.95), y: .random(in: -0.2...0.5))
        }
    }

    func update(now: CFTimeInterval, dt: CGFloat) {
        guard let h = host else { return }
        if now - lastIdleCheck >= 1 {
            lastIdleCheck = now
            sysIdle = idleSeconds()
        }
        let busy = !on || h.moodBusy(now: now)
        if busy {
            poke()
        } else if !sleeping && h.mouseOnPet {
            lastPoke = now                                   // fare üstündeyse ilgi var demektir
        }

        if sleeping {
            if sleptAway ? sysIdle < 2 : now > sleepUntil { wake(startle: false) }
        } else if !busy {                                    // meşgulken uyumaz: yoksa her kare uyanıp "Hoş geldin!" der
            if sysIdle > 150 {
                fallAsleep(away: true)                       // kullanıcı uzaklaştı: kestirme vakti
            } else if now - lastPoke > 75 {
                if boredSince == nil {
                    boredSince = now
                    sleepAt = now + random(150...300)
                    moodNext = now + 1.5
                }
                if now > sleepAt { fallAsleep(away: false) } else if now > moodNext { boredAct(now) }
            } else if boredSince != nil {
                boredSince = nil
                tapUntil = 0
            }
        }

        // görünümü yumuşakça güncelle
        let sTarget: CGFloat = sleeping ? 1 : 0
        h.sleepShown += (sTarget - h.sleepShown) * min(1, dt * (sleeping ? 0.9 : 4))
        let bTarget: CGFloat = ((boredSince != nil || h.lowBattery) && !sleeping) ? 1 : 0
        h.boredShown += (bTarget - h.boredShown) * min(1, dt * 2)
        h.tappingShown = now < tapUntil && !sleeping && !h.walking
        if let y = yawnStart {
            let k = (now - y) / 2.4
            if k >= 1 { yawnStart = nil; h.yawnShown = 0 } else { h.yawnShown = k < 0 ? 0 : CGFloat(pow(sin(k * .pi), 0.8)) }
        } else {
            h.yawnShown = 0
        }
        if h.yawnShown > 0.5 && !sleeping { boredLook.y = -0.3 }

        // uyurken kafadan yükselen Zzz
        if sleeping && h.sleepShown > 0.5 && now > nextZ {
            nextZ = now + .random(in: 1.1...1.7)
            h.moodCue(.z, now: now)
        }
    }
}
