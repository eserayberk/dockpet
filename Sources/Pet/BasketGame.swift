import SwiftUI

/// Top oyunlarının görünür anları (görseli `BasketHost.basketCue` çizer)
enum BasketCue: Equatable {
    case started                                    // oyun açıldı: top (basketbolda pota da) çıktı
    case stopped(at: [CGPoint])                     // kapatıldı: bu noktalardaki pota ve top kaybolur
    case score(at: CGPoint, score: Int)             // top filenin içinden geçti, sayaç arttı (99'dan sonra 00)
    case rim(at: CGPoint)                           // top çembere sertçe çarptı
    case petStuck(at: CGPoint)                      // karakter potaya atıldı, fileye takıldı
    case kick(at: CGPoint, count: Int)              // top sektirme: düşen topa vuruldu, seri `count`
    case miss(count: Int, best: Int, record: Bool)  // top sektirme: top yere düştü, seri bitti (`record`: yeni rekor)
    case pop(at: CGPoint, points: Int, color: UInt32)   // balon patlatma: tıklanan balon patladı
    case roundOver(score: Int, best: Int, record: Bool) // balon patlatma: süre bitti
}

/// Balon patlatma: Dock'tan yükselen balon (ekran koordinatı); sağa sola salınır
struct Balloon: Equatable {
    let x0: CGFloat, r: CGFloat, vy: CGFloat, phase: CGFloat, color: UInt32, points: Int
    var y: CGFloat, age: CGFloat = 0
    var p: CGPoint { pt(x0 + sin(age * 1.4 + phase) * r * 0.7, y) }
}

/// Balon patlatma: ekranın üst ortasındaki gösterge ve yanındaki kapatma düğmesi (ekran koordinatı)
struct BalloonHUD: Equatable {
    let at: CGPoint
    let time: Int, score: Int, best: Int, over: Bool
    var closeAt: CGPoint = .zero, close: CGFloat = 0, closeHover = false
}

/// Basketbolun karakterden istedikleri: ekran, karakterin hâli ve görsel etkiler. `PetController` sağlar
protocol BasketHost: AnyObject {
    /// Bir noktanın ekranı: çerçeve ve Dock ile menü çubuğu dışındaki alan (Cocoa, y yukarı)
    func basketScreen(for p: CGPoint) -> (frame: CGRect, visible: CGRect)
    /// Karakter havada aşağı düşüyor, kimse tutmuyor: potadan geçerse fileye takılır
    var petFalling: Bool { get }
    /// Karakter tutuldu ya da yerinde değil (başka Mac'te, gizli): fileden kurtulur
    var petFreed: Bool { get }
    /// Fileye takılı karakter bu kare yerinde durur (hızı sıfırlanır)
    func basketHoldsPet()
    func basketCue(_ c: BasketCue, now: CFTimeInterval)
}

/// Top oyunları (radyal menü › Oyunlar), aynı anda biri açık:
/// - Basketbol: taşınabilir pota, atılabilen top, sayaç. Top filenin içinden geçer ve sayı olur; karakter potaya atılırsa
///   fileye takılır, tutulup çekilince kurtulur.
/// - Top sektirme: düşen topa tıklayınca top yukarı fırlar, topun neresine vurulduysa öbür yana kayar; yükselen topa
///   vurulmaz. Top yere düşene kadar vuruşlar sayılır, en iyi seri saklanır. Seri uzadıkça top daha hızlı düşer.
/// - Balon patlatma: 60 saniyelik tur. Dock'tan farklı hız ve boyda balonlar yükselir, tıklanan balon patlar (büyük 1,
///   küçük ve hızlı 2 puan); tur ilerledikçe balonlar sıklaşır ve hızlanır. Süre bitince en iyi tur saklanır; göstergeye
///   tıklayınca yeni tur. Top yok: tam ekran katmanı tıklamayı yalnız balonun, göstergenin ve düğmenin üstünde alır.
/// Pota ve top ekran koordinatındadır (Cocoa, y yukarı), ölçüleri 1× boyutta nokta; karakterle birlikte büyür (`k`).
/// Pencereler ve çizim ev sahibinde (`PetController+Games`).
final class BasketGame {
    weak var host: BasketHost?
    private let clock: () -> CFTimeInterval
    private let defaults: UserDefaults
    var mouseLocation: () -> NSPoint = { NSEvent.mouseLocation }

    // ölçüler (1×, pt): çember merkezi `hoop`, pano çemberin arkasında
    static let rimR: CGFloat = 36, netDepth: CGFloat = 46, ballR: CGFloat = 26
    static let board = CGRect(x: -56, y: -8, width: 112, height: 76)
    static let counter = CGPoint(x: 0, y: 88)
    static let close = CGPoint(x: 88, y: 98), closeR: CGFloat = 12
    /// Pota pencereleri: çemberin etrafındaki kutu (sayaç ve kapatma düğmesi dahil)
    static let rig = CGRect(x: -112, y: -60, width: 224, height: 176)
    /// Top penceresi: topun etrafındaki kutu (top sektirmede üstünde seri sayacı, yanında kapatma düğmesi)
    static let ballRig = CGRect(x: -72, y: -36, width: 144, height: 130)
    static let juggleCounter = CGPoint(x: 0, y: 56), juggleClose = CGPoint(x: 50, y: 40)
    static let balloonRound: Double = 60
    /// Karakterin fileye takılan yeri (SVG y): göğüs
    static let chestY: CGFloat = 520

    private(set) var on = false
    private(set) var game: GameKind = .basketball
    private(set) var hoop = CGPoint.zero
    private(set) var ball = CGPoint.zero
    private(set) var ballV = CGVector.zero
    private(set) var spin: CGFloat = 0              // topun dönüşü (radyan), yuvarlandıkça
    private(set) var score = 0
    private(set) var swish: CGFloat = 0             // file sallanıyor (1 → 0)
    private(set) var closeShown: CGFloat = 0        // kapatma düğmesi (0 → 1): fare potaya yaklaşınca
    private(set) var petStuck = false
    private var prevChest: CGPoint?
    private(set) var streak = 0                     // top sektirme: bu serideki vuruş
    private(set) var best: Int                      // top sektirme: en iyi seri (ayarda saklanır)
    private(set) var balloons: [Balloon] = []
    private(set) var timeLeft: Double = 0           // balon patlatma: turun kalan süresi
    private(set) var roundOver = false
    private(set) var balloonBest: Int               // balon patlatma: en iyi tur (ayarda saklanır)
    private var nextBalloon: CFTimeInterval = 0
    var random: (ClosedRange<CGFloat>) -> CGFloat = { .random(in: $0) }

    enum Held: Equatable { case hoop(CGVector), ball(CGVector) }
    private(set) var held: Held?
    private var samples: [(t: CFTimeInterval, p: CGPoint)] = []

    init(clock: @escaping () -> CFTimeInterval = CACurrentMediaTime, defaults: UserDefaults = .standard) {
        self.clock = clock
        self.defaults = defaults
        best = defaults.integer(forKey: "juggleBest")
        balloonBest = defaults.integer(forKey: "balloonBest")
    }

    var k: CGFloat { max(0.5, gSize) }
    /// Kare hızı: top uçuyor, bir şey tutuluyor, file sallanıyor ya da düğme beliriyor
    var busy: Bool {
        on && (held != nil || ballV != .zero || swish > 0 || petStuck || (closeShown > 0 && closeShown < 1)
               || (game == .balloons && (!roundOver || !balloons.isEmpty)))
    }

    /// Balon patlatma göstergesi: ekranın üst ortasında; oyun başka ya da kapalıysa nil
    var balloonHUD: BalloonHUD? {
        guard on, game == .balloons else { return nil }
        let m = mouseLocation()
        return BalloonHUD(at: hudCenter, time: Int(timeLeft.rounded(.up)), score: score, best: balloonBest, over: roundOver,
                          closeAt: closePoint, close: closeShown, closeHover: hitsClose(m))
    }

    /// Balon patlatmada oyunun yeri `ball`'dur (top çizilmez): ekranı ve göstergeyi o belirler
    private var hudCenter: CGPoint {
        let v = host?.basketScreen(for: ball).visible ?? .zero
        return pt(v.midX, v.maxY - 34)
    }

    func hitsHUD(_ p: CGPoint) -> Bool {
        on && game == .balloons && abs(p.x - hudCenter.x) < 160 && abs(p.y - hudCenter.y) < 30
    }

    /// Tıklanan noktadaki balon (öndeki, yani en son doğan önce)
    func balloonIndex(at p: CGPoint) -> Int? {
        guard on, game == .balloons, !roundOver else { return nil }
        return balloons.indices.reversed().first { i in
            let b = balloons[i], c = b.p
            let dx = (p.x - c.x) / b.r, dy = (p.y - c.y) / (b.r * 1.15)
            return dx * dx + dy * dy < 1.15
        }
    }

    // MARK: Aç / kapat

    /// `g`'yi açar (açık başka oyun kapanır). Basketbol: pota karakterin geniş tarafında, ekranın ortalarında; top karakterin
    /// yanından zıplayarak çıkar. Top sektirme: top karakterin yanında, havaya atılmış olarak çıkar
    func start(_ g: GameKind = .basketball, near pet: NSRect) {
        guard g != .typing, !(on && game == g), let h = host else { return }        // hızlı yazma top oyunu değil: TypeRunner
        if on { stop() }
        let scr = h.basketScreen(for: pt(pet.midX, pet.minY))
        let v = scr.visible
        let side: CGFloat = pet.midX < v.midX ? 1 : -1
        on = true
        game = g
        switch g {
        case .basketball:
            hoop = clampHoop(pt(pet.midX + side * 260 * k, v.minY + v.height * 0.42))
            ball = pt(pet.midX + side * 95 * k, v.minY + Self.ballR * k)
            ballV = CGVector(dx: side * 60 * k, dy: 420 * k)
        case .juggle:
            ball = clampBall(pt(pet.midX + side * 110 * k, pet.minY + kFootPad + 170 * k))
            ballV = CGVector(dx: 0, dy: 260 * k)
        case .balloons:
            ball = pt(pet.midX, v.minY)                                     // çizilmez: oyunun ekranını belirler
            ballV = .zero
        case .typing:
            break
        }
        spin = 0; swish = 0; closeShown = 0; petStuck = false; held = nil; prevChest = nil; streak = 0
        score = 0; balloons = []; newRound()
        h.basketCue(.started, now: clock())
    }

    /// Kapatma düğmesi: pota ve top kaybolur, fileye takılı karakter düşer
    func stop() {
        guard on else { return }
        on = false
        held = nil
        petStuck = false
        streak = 0
        balloons = []
        host?.basketCue(.stopped(at: game == .basketball ? [pt(hoop.x, hoop.y + 30 * k), ball] : game == .juggle ? [ball] : []), now: clock())
    }

    // MARK: Fare

    /// Kapatma düğmesinin yeri: basketbolda panonun sağ üstü, top sektirmede yerdeki topun sağ üstü, balonlarda göstergenin sağı
    var closePoint: CGPoint {
        switch game {
        case .basketball: return pt(hoop.x + Self.close.x * k, hoop.y + Self.close.y * k)
        case .balloons: return pt(hudCenter.x + 182, hudCenter.y)
        case .juggle, .typing: return pt(ball.x + Self.juggleClose.x * k, ball.y + Self.juggleClose.y * k)
        }
    }

    func hitsClose(_ p: CGPoint) -> Bool {
        on && closeShown > 0.5 && hypot(p.x - closePoint.x, p.y - closePoint.y) < (Self.closeR + 4) * k
    }

    func hitsHoop(_ p: CGPoint) -> Bool {
        guard on, game == .basketball else { return false }
        let q = CGPoint(x: (p.x - hoop.x) / k, y: (p.y - hoop.y) / k)
        return Self.board.contains(q) || CGRect(x: -Self.rimR - 4, y: -Self.netDepth, width: (Self.rimR + 4) * 2, height: Self.netDepth + 10).contains(q)
            || CGRect(x: -26, y: 74, width: 52, height: 30).contains(q)
    }

    func hitsBall(_ p: CGPoint) -> Bool { on && game != .balloons && hypot(p.x - ball.x, p.y - ball.y) < (Self.ballR + 5) * k }

    /// Basıldı: kapatma düğmesi oyunu bitirir, top ya da pota tutulur. Bir şeye denk geldiyse true
    @discardableResult
    func press(at p: CGPoint) -> Bool {
        if hitsClose(p) { stop(); return true }
        if game == .balloons {
            if roundOver {                                                    // süre bitti: göstergeye tıklayınca yeni tur
                guard hitsHUD(p) else { return false }
                score = 0; balloons = []; newRound()
                return true
            }
            guard let i = balloonIndex(at: p) else { return false }
            let b = balloons.remove(at: i)
            score += b.points
            host?.basketCue(.pop(at: b.p, points: b.points, color: b.color), now: clock())
            return true
        }
        if game == .juggle {
            guard hitsBall(p) else { return false }
            kick(at: p)
            return true
        }
        if hitsBall(p) {
            held = .ball(CGVector(dx: ball.x - p.x, dy: ball.y - p.y))
            ballV = .zero
            samples = [(clock(), p)]
            return true
        }
        if hitsHoop(p) { held = .hoop(CGVector(dx: hoop.x - p.x, dy: hoop.y - p.y)); return true }
        return false
    }

    func drag(to p: CGPoint) {
        switch held {
        case .ball(let o):
            ball = clampBall(pt(p.x + o.dx, p.y + o.dy))
            samples.append((clock(), p))
            if samples.count > 10 { samples.removeFirst(samples.count - 10) }
        case .hoop(let o):
            hoop = clampHoop(pt(p.x + o.dx, p.y + o.dy))
        case nil:
            break
        }
    }

    /// Bırakıldı: top son ~0,1 sn'lik fare hareketinin hızıyla fırlar (karakterin fırlatılması gibi)
    func release(at p: CGPoint) {
        guard let h = held else { return }
        drag(to: p)
        held = nil
        guard case .ball = h else { return }
        let now = clock()
        let recent = samples.filter { now - $0.t < 0.1 }
        if let a = recent.first, let b = recent.last, b.t - a.t > 0.01, now - b.t < 0.06 {
            let s = 1 / CGFloat(b.t - a.t)
            var v = CGVector(dx: (b.p.x - a.p.x) * s, dy: (b.p.y - a.p.y) * s)
            let sp = hypot(v.dx, v.dy), cap: CGFloat = 3200
            if sp > cap { v.dx *= cap / sp; v.dy *= cap / sp }
            ballV = v
        }
        if ballV == .zero { ballV = CGVector(dx: 0, dy: -1) }                 // havada bırakıldıysa düşsün
        samples = []
    }

    private func newRound() {
        timeLeft = Self.balloonRound
        roundOver = false
        nextBalloon = clock() + 0.6
    }

    /// Top sektirme: düşen (ya da yerde duran) topa vuruş. Topun solundan vurulursa sağa, sağından vurulursa sola gider
    private func kick(at p: CGPoint) {
        guard ballV.dy < 150 * k else { return }                              // yükselen topa vurulmaz: zamanlama beceridir
        let side = max(-1, min(1, (ball.x - p.x) / (Self.ballR * k)))
        ballV = CGVector(dx: side * 420 * k + ballV.dx * 0.25, dy: 980 * k)
        streak += 1
        host?.basketCue(.kick(at: ball, count: streak), now: clock())
    }

    // MARK: Her kare

    /// Top uçar ve seker, sayı sayılır, düğme belirir; karakter potadan düşerse fileye takılır (`f`: karakterin çerçevesi)
    func update(now: CFTimeInterval, dt: CGFloat, f: inout NSRect) {
        guard on, host != nil else { return }
        swish = max(0, swish - dt / 0.7)
        let m = mouseLocation()
        let near: Bool
        switch game {
        case .basketball: near = held != nil || hitsHoop(m) || hypot(m.x - hoop.x, m.y - (hoop.y + 40 * k)) < 150 * k
        case .balloons: near = hypot(m.x - (hudCenter.x + 90), m.y - hudCenter.y) < 200                   // göstergenin yanında
        case .juggle, .typing: near = ballV == .zero && hypot(m.x - ball.x, m.y - ball.y) < 110 * k       // top yerdeyken
        }
        closeShown = near ? min(1, closeShown + dt / 0.18) : max(0, closeShown - dt / 0.3)
        if case .ball = held {} else if game != .balloons { moveBall(now: now, dt: dt) }    // pota taşınırken top uçmaya devam eder
        if game == .basketball { catchPet(now: now, f: &f) }
        if game == .balloons { moveBalloons(now: now, dt: dt) }
    }

    private func moveBall(now: CFTimeInterval, dt: CGFloat) {
        guard ballV != .zero, let h = host else { return }
        let r = Self.ballR * k
        let scr = h.basketScreen(for: ball)
        let prev = ball
        let heavier = game == .juggle ? 1 + CGFloat(min(streak, 40)) * 0.015 : 1   // seri uzadıkça top hızlanır (en çok 1,6×)
        ballV.dy -= 1700 * k * heavier * dt
        ballV.dx *= pow(0.9, dt)
        ball.x += ballV.dx * dt
        ball.y += ballV.dy * dt
        // çemberin iki ucu: top onlardan seker
        for side in (game == .basketball ? [-1, 1] : []) as [CGFloat] {
            let c = pt(hoop.x + side * Self.rimR * k, hoop.y)
            let dx = ball.x - c.x, dy = ball.y - c.y, d = max(0.01, hypot(dx, dy)), minD = r + 3 * k
            guard d < minD else { continue }
            let n = CGVector(dx: dx / d, dy: dy / d)
            ball = pt(c.x + n.dx * minD, c.y + n.dy * minD)
            let vn = ballV.dx * n.dx + ballV.dy * n.dy
            if vn < 0 {
                ballV.dx -= 1.35 * vn * n.dx                                // çember enerjiyi yutar: top çoğu kez içeri yuvarlanır
                ballV.dy -= 1.35 * vn * n.dy
                if -vn > 220 * k { h.basketCue(.rim(at: c), now: now) }
            }
        }
        // sayı: top çemberin içinden aşağı geçti
        if game == .basketball && prev.y > hoop.y && ball.y <= hoop.y && ballV.dy < 0 && abs(ball.x - hoop.x) < (Self.rimR - Self.ballR * 0.5) * k {
            score = (score + 1) % 100
            swish = 1
            ballV.dx *= 0.3                                                    // file topu yavaşlatır
            ballV.dy *= 0.5
            h.basketCue(.score(at: hoop, score: score), now: now)
        }
        // ekran kenarları, tavan, zemin (Dock'un üstü)
        let lo = scr.frame.minX + r, hi = scr.frame.maxX - r
        if ball.x < lo && ballV.dx < 0 { ball.x = lo; ballV.dx = -ballV.dx * 0.5 }
        if ball.x > hi && ballV.dx > 0 { ball.x = hi; ballV.dx = -ballV.dx * 0.5 }
        let top = scr.visible.maxY - r, floor = scr.visible.minY + r
        if ball.y > top && ballV.dy > 0 { ball.y = top; ballV.dy = -ballV.dy * 0.4 }
        if ball.y <= floor {
            ball.y = floor
            if ballV.dy < 0 && streak > 0 { missed(now: now) }
            if ballV.dy < 0 { ballV.dy = -ballV.dy * 0.5 }                     // ağır top: her sekişte hızının yarısını kaybeder
            if ballV.dy < 150 * k { ballV.dy = 0 }
            ballV.dx *= pow(0.25, dt)                                          // yerde yuvarlanırken yavaşlar
            if abs(ballV.dx) < 6 && ballV.dy == 0 { ballV = .zero }
        }
        spin -= (ball.x - prev.x) / r
    }

    /// Balon patlatma: süre akar, balonlar doğar ve yükselir (tur ilerledikçe sıklaşır ve hızlanır), tepeden çıkan kaybolur
    private func moveBalloons(now: CFTimeInterval, dt: CGFloat) {
        guard let h = host else { return }
        let v = h.basketScreen(for: ball).visible
        if !roundOver {
            timeLeft -= Double(dt)
            if timeLeft <= 0 {
                timeLeft = 0
                roundOver = true
                let record = score > balloonBest
                if record { balloonBest = score; defaults.set(score, forKey: "balloonBest") }
                h.basketCue(.roundOver(score: score, best: balloonBest, record: record), now: now)
            } else if now >= nextBalloon {
                let ramp = 1 + 0.6 * CGFloat(1 - timeLeft / Self.balloonRound)    // turun sonunda 1,6×
                nextBalloon = now + Double(random(0.45...0.95) / ramp)
                let small = random(0...1) < 0.35
                let r = (small ? 20 : 30) * k
                let colors: [UInt32] = [0xFF5A5F, 0xFFB547, 0x5AC8FA, 0x9BE04A, 0xC57BFF, 0xFF7CC0]
                balloons.append(Balloon(x0: random((v.minX + 60 * k)...(v.maxX - 60 * k)), r: r,
                                        vy: (small ? random(130...180) : random(70...115)) * k * ramp, phase: random(0...6.28),
                                        color: colors[min(colors.count - 1, Int(random(0...CGFloat(colors.count))))],
                                        points: small ? 2 : 1, y: v.minY - r))
            }
        }
        for i in balloons.indices {
            balloons[i].age += dt
            balloons[i].y += balloons[i].vy * dt
        }
        balloons.removeAll { $0.y - $0.r * 1.2 > v.maxY }                    // tepeden çıkan kaybolur (puan götürmez)
    }

    /// Top sektirme: top yere değdi, seri biter; en iyi seri saklanır
    private func missed(now: CFTimeInterval) {
        let n = streak, record = n > best
        streak = 0
        if record { best = n; defaults.set(n, forKey: "juggleBest") }
        host?.basketCue(.miss(count: n, best: best, record: record), now: now)
    }

    private func catchPet(now: CFTimeInterval, f: inout NSRect) {
        guard let h = host else { return }
        if petStuck {
            if h.petFreed { petStuck = false; prevChest = nil; return }
            f.origin = NSPoint(x: hoop.x - f.width / 2, y: hoop.y - 4 * k - kFootPad - svgHeight(Self.chestY))
            h.basketHoldsPet()
            return
        }
        let chest = pt(f.midX, f.minY + kFootPad + svgHeight(Self.chestY))
        defer { prevChest = chest }
        guard h.petFalling, let p = prevChest, p.y > hoop.y, chest.y <= hoop.y, abs(chest.x - hoop.x) < Self.rimR * k else { return }
        petStuck = true
        f.origin = NSPoint(x: hoop.x - f.width / 2, y: hoop.y - 4 * k - kFootPad - svgHeight(Self.chestY))
        h.basketHoldsPet()
        h.basketCue(.petStuck(at: hoop), now: now)
    }

    // MARK: Sınırlar

    /// Pota (pano, sayaç ve düğme dahil) ekrandan taşmaz
    private func clampHoop(_ p: CGPoint) -> CGPoint {
        guard let h = host else { return p }
        let v = h.basketScreen(for: p).visible
        return pt(max(v.minX + 70 * k, min(v.maxX - 110 * k, p.x)), max(v.minY + 70 * k, min(v.maxY - 120 * k, p.y)))
    }

    private func clampBall(_ p: CGPoint) -> CGPoint {
        guard let h = host else { return p }
        let s = h.basketScreen(for: p), r = Self.ballR * k
        return pt(max(s.frame.minX + r, min(s.frame.maxX - r, p.x)), max(s.visible.minY + r, min(s.visible.maxY - r, p.y)))
    }
}
