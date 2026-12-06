import SwiftUI

/// Tuhaflığın görünür anları (görseli `QuirkHost.quirkCue` çizer)
enum QuirkCue: Equatable {
    case start(PetAct)                          // başladı: yürüyorsa durur
    case step(PetAct, p: CGFloat, dt: CGFloat)  // her kare (p 0…1): karakterin tick'i bakış, ağız, parçacık, yazı
    case end                                    // bitti ya da kesildi (tuhaflık yokken de: görünüm sıfırlanır)
}

/// Tuhaflıkların karakterden istedikleri: seçili karakter, meşguliyet ve görsel etkiler. `PetController` sağlar
protocol QuirkHost: AnyObject {
    /// Seçili karakter: yalnız onun boşta tuhaflıkları oynar
    var character: CharKind { get }
    var dragging: Bool { get }
    /// Menü, ayarlar, pano, dosya ya da sohbet paneli açık
    var panelOpen: Bool { get }
    /// Boşta ve meşgul değil: kendiliğinden bir numara başlayabilir
    var idleFree: Bool { get }
    func quirkCue(_ c: QuirkCue, now: CFTimeInterval)
}

/// Boşta tuhaflıklar: karakter boştayken (can sıkıntısı açık) ilki 35–70 sn, sonra 50–110 sn arayla seçili karakterin
/// tuhaflıklarından rastgele biri kendiliğinden oynar. Sürüklenince, uyuyunca, karakter değişince ya da bir panel açılınca
/// (elle başlatılan sürer) yarıda kalır. Kısayolla elle de başlar; o zaman bir sonraki kendiliğinden olan 50–110 sn ertelenir.
final class QuirkPlayer {
    weak var host: QuirkHost?
    let mood: MoodEngine
    private let clock: () -> CFTimeInterval
    private let random: (ClosedRange<Double>) -> Double

    private(set) var act: PetAct?
    private(set) var manual = false             // kısayolla ya da Ayarlar'daki düğmeyle başladı: panel açıkken de oynar
    private var started: CFTimeInterval = 0
    private(set) var next: CFTimeInterval       // bir sonraki kendiliğinden tuhaflık
    private var fired: Set<Int> = []
    /// Bu karedeki bakış ve ağız (tick'ler ve pencere oyunları yazar, çizim okur); tuhaflık sürerken her karede ve bitince silinir
    var look: CGPoint?
    var mouth: CGFloat?
    /// Tick'lerin ter/toz sıklığı
    var nextSweat: CFTimeInterval = 0

    init(mood: MoodEngine, clock: @escaping () -> CFTimeInterval = CACurrentMediaTime,
         random: @escaping (ClosedRange<Double>) -> Double = { .random(in: $0) }) {
        self.mood = mood
        self.clock = clock
        self.random = random
        next = clock() + random(35...70)
    }

    /// Başlatır (uyurken ya da başka tuhaflık sürerken başlamaz)
    func start(_ a: PetAct) {
        guard act == nil, !mood.sleeping else { return }
        act = a
        started = clock()
        fired = []
        host?.quirkCue(.start(a), now: started)
    }

    func end() {
        manual = false
        act = nil
        look = nil
        mouth = nil
        host?.quirkCue(.end, now: clock())
    }

    /// Kısayol ya da Ayarlar'daki düğme: süreni keser, bunu baştan başlatır. Yalnız seçili karakterin tuhaflığı; değilse false
    @discardableResult func startManual(_ a: PetAct) -> Bool {
        guard let h = host, a.owner == h.character else { return false }
        end()
        start(a)
        manual = act == a
        next = clock() + random(50...110)       // biter bitmez kendiliğinden bir tane daha başlamasın
        return true
    }

    /// Her eşik bir kez tetiklenir (her başlangıçta sıfırlanır)
    func once(_ id: Int, _ cond: Bool) -> Bool {
        guard cond, !fired.contains(id) else { return false }
        fired.insert(id)
        return true
    }

    func update(now: CFTimeInterval, dt: CGFloat) {
        guard let h = host else { return }
        guard let a = act else {
            // boşta, meşgul değilken ara ara bir tuhaflık
            let free = mood.on && h.idleFree
            if !free { next = max(next, now + 12) }
            if free && now > next {
                next = now + random(50...110)
                if let a = PetAct.forChar(h.character).randomElement() { start(a) }
            }
            return
        }
        // sürüklenince, panel açılınca ya da uyuyunca yarıda kalır (elle başlatılan panel açıkken de sürer)
        if h.dragging || mood.sleeping || !PetAct.forChar(h.character).contains(a) || (!manual && h.panelOpen) {
            end(); return
        }
        let p = CGFloat((now - started) / a.duration)
        if p >= 1 { end(); return }
        look = nil
        mouth = nil
        h.quirkCue(.step(a, p: p, dt: dt), now: now)
    }
}
