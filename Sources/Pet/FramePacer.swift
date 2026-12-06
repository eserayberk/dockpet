import SwiftUI

/// Pet penceresinin kare hızı kademesi. Ekran saati (tick) ve çizim aynı hızda koşar: boşta durup ekranın tam hızında
/// (ProMotion'da 120 Hz) çizmek bir çekirdeğin yarısını yiyordu. En alt 20 Hz: tick'in dt'si 1/20 sn'de kırpılır,
/// daha yavaşta yaylar, parçacıklar ve sayaçlar ağırlaşırdı.
enum PetPace: Int, Comparable {
    case sleep      // 20 Hz: uyuyor (nefes, Z'ler)
    case calm       // 30 Hz: sakin (nefes, göz kırpma, bakış, süzülen zerreler)
    case lively     // 60 Hz: ritmik döngü (yazarken tempo, müzik, el sallama, esneme, çiğneme), yaylar ya da hızlı uçan parçacık
    case full       // ekranın tam hızı: gövde ya da pencere yer değiştiriyor, tuhaflık, efekt

    var range: CAFrameRateRange {
        switch self {
        case .full: return .default
        case .lively: return CAFrameRateRange(minimum: 20, maximum: 60, preferred: 60)
        case .calm: return CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        case .sleep: return CAFrameRateRange(minimum: 20, maximum: 20, preferred: 20)
        }
    }
    static func < (a: PetPace, b: PetPace) -> Bool { a.rawValue < b.rawValue }
}

/// Bu karenin istediği kademe (çizimin okuduğu durumdan). `moving`: pencere kıpırdadı ya da controller'da çizime
/// yansımayan bir hareket var (giden ziyaret, pencere oyunu); `chewing`: ağız çiğniyor. Emin olunmayan tam hız sayılır.
func petPace(_ s: PetState, moving: Bool, chewing: Bool) -> PetPace {
    let springs = abs(s.squash) > 0.002 || abs(s.headDY) > 0.3 || abs(s.brainDY) > 0.5 || abs(s.brainTilt) > 0.3 || abs(s.tilt) > 0.3
    if moving || s.dragging || s.grab != nil || s.bodyInFx || s.airborne || s.walking || s.spin != 0
        || s.act != nil || s.gesture != nil || s.rage > 0 || s.anger > 0.5 || s.stomping || s.dizzy > 0.01 || s.camFlash > 0.01
        || !s.fx.isEmpty || s.guest != nil || s.bomb != nil || s.swarm > 0 || s.tickle > 0 || s.pushing || s.menuT > 0 || s.dropHover {
        return .full
    }
    // ortamdaki zerreler, kabarcıklar, Z'ler ve beyindeki parıltı yavaş (≤ ~45 pt/sn × boyut); toz, salya, ter, kıvılcım hızlı
    let fastParticle = s.particles.contains { hypot($0.v.dx, $0.v.dy) > 60 * max(1, gSize) }
    // yaylar (iniş ezilmesi, kafa ve obje sekmesi) 60 Hz'de de akar: müzikte her vuruş onları oynatır, pet tam hızda kalıyordu
    if springs || chewing || fastParticle || s.typing > 0.01 || s.music > 0.01 || s.tapping || s.waving || s.stretching || s.posing
        || s.yawn > 0.01 || s.anger > 0.2 {
        return .lively
    }
    return s.sleep > 0.5 ? .sleep : .calm
}

/// Pet penceresinin saati: controller her karenin sonunda kademeyi seçer ve `t`'yi yazar, pencere buna bakıp çizer.
/// Daha hızlı kademe hemen gelir; daha yavaşına, hızlısı `hold` sn istenmeyince inilir (yay sıfırdan geçerken,
/// hareketler arasındaki kısa boşlukta hız inip çıkmasın).
final class FramePacer: ObservableObject {
    @Published var t = Date().timeIntervalSinceReferenceDate
    private(set) var pace = PetPace.full
    let hold: CFTimeInterval = 0.5
    private var holdUntil: CFTimeInterval = 0
    private var lastOrigin: CGPoint?

    /// Bu karenin kademesi
    func update(_ s: PetState, moving: Bool, chewing: Bool, now: CFTimeInterval) -> PetPace {
        let moved = lastOrigin.map { $0 != s.origin } ?? false
        lastOrigin = s.origin
        let want = petPace(s, moving: moving || moved, chewing: chewing)
        if want > pace || now >= holdUntil { pace = want }
        if want >= pace { holdUntil = now + hold }
        return pace
    }
}
