import SwiftUI

/// Bomba oyununun görsel etkileri: `PetController` sağlar
protocol BombHost: AnyObject {
    /// Bomba avuca düştü: uyanır, işini bırakır, irkilir, "Bomba sende!" der
    func bombCaught(now: CFTimeInterval)
    /// Elde bomba, her kare: avuçta çizilen bomba (`held`), sekişin evresi `u` (0 … 1),
    /// `hop` avuca yeni düştü, `count` son üç saniyeden biri yeni başladı
    func bombTick(_ held: (lift: CGFloat, fuse: CGFloat, side: CGFloat), u: CGFloat, hop: Bool, count: Int?, now: CFTimeInterval)
    /// Süre doldu, `side` elinde patladı
    func bombExploded(side: CGFloat, now: CFTimeInterval)
}

/// Bomba oyunu: elde bomba varken fitil, hangi el, avuçta sekiş ve son üç saniyenin sayımı.
/// Bomba avuca düşünce kBombTime başlar; bu sürede başkasına atılmazsa (pass) elde patlar.
final class BombGame {
    weak var host: BombHost?
    var clock: () -> CFTimeInterval = CACurrentMediaTime
    /// Patlama anı; nil: elde bomba yok
    private(set) var until: CFTimeInterval?
    private(set) var side: CGFloat = 1
    private var phase = 0.0
    private var hops = 0
    private var count = 0

    /// Elde bomba var: uyumaz, yürümez, tuhaflık yapmaz, başka ziyarete gidemez
    var holding: Bool { until != nil }

    /// Bomba ev sahibinin avucuna düştü: süre başlar (yeniden atılınca karşıda baştan başlar)
    func catchBomb(side: CGFloat) {
        let now = clock()
        until = now + kBombTime; self.side = side; phase = 0; hops = 0; count = 0
        host?.bombCaught(now: now)
    }

    /// Bomba başkasına atıldı: elden çıktı, patlamaz
    func pass() { until = nil }

    /// Elde bomba: korkuyla avucunda sektirir, süre azaldıkça hızlanır; süre dolunca patlar
    func update(now: CFTimeInterval, dt: CGFloat) {
        guard let end = until else { return }
        let left = end - now
        guard left > 0 else { explode(now); return }
        let hurry = CGFloat(1 - left / kBombTime)
        phase += Double(dt * (1.6 + 2.4 * hurry))
        let u = CGFloat(phase.truncatingRemainder(dividingBy: 1))
        let hop = Int(phase) != hops                                          // avuca her düşüşte irkilir
        if hop { hops = Int(phase) }
        let sec = Int(ceil(left))
        let counted = sec <= 3 && sec != count                                // son üç saniye sayılır
        if counted { count = sec }
        host?.bombTick((lift: 4 * u * (1 - u) * (18 + 12 * hurry), fuse: CGFloat(left / kBombTime), side: side),
                       u: u, hop: hop, count: counted ? sec : nil, now: now)
    }

    /// Süre doldu: elde patlar
    private func explode(_ now: CFTimeInterval) {
        until = nil
        host?.bombExploded(side: side, now: now)
    }
}
