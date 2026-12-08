import SwiftUI

/// Basketbol oyununun görünür anları (görseli `BasketHost.basketCue` çizer)
enum BasketCue: Equatable {
    case started                                    // pota ve top çıktı
    case stopped(hoop: CGPoint, ball: CGPoint)      // kapatıldı: ikisi de kaybolur
    case score(at: CGPoint, score: Int)             // top filenin içinden geçti, sayaç arttı (99'dan sonra 00)
    case rim(at: CGPoint)                           // top çembere sertçe çarptı
    case petStuck(at: CGPoint)                      // karakter potaya atıldı, fileye takıldı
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

/// Basketbol: taşınabilir pota, atılabilen top, sayaç. Pota ve top ekran koordinatındadır (Cocoa, y yukarı), ölçüleri
/// 1× boyutta nokta; karakterle birlikte büyür (`k`). Top filenin içinden geçer ve sayı olur; karakter potaya atılırsa
/// fileye takılır, tutulup çekilince kurtulur. Pencereler ve çizim ev sahibinde (`PetController+Basket`).
final class BasketGame {
    weak var host: BasketHost?
    private let clock: () -> CFTimeInterval
    var mouseLocation: () -> NSPoint = { NSEvent.mouseLocation }

    // ölçüler (1×, pt): çember merkezi `hoop`, pano çemberin arkasında
    static let rimR: CGFloat = 36, netDepth: CGFloat = 46, ballR: CGFloat = 26
    static let board = CGRect(x: -56, y: -8, width: 112, height: 76)
    static let counter = CGPoint(x: 0, y: 88)
    static let close = CGPoint(x: 88, y: 98), closeR: CGFloat = 12
    /// Pota pencereleri: çemberin etrafındaki kutu (sayaç ve kapatma düğmesi dahil)
    static let rig = CGRect(x: -112, y: -60, width: 224, height: 176)
    /// Karakterin fileye takılan yeri (SVG y): göğüs
    static let chestY: CGFloat = 520

    private(set) var on = false
    private(set) var hoop = CGPoint.zero
    private(set) var ball = CGPoint.zero
    private(set) var ballV = CGVector.zero
    private(set) var spin: CGFloat = 0              // topun dönüşü (radyan), yuvarlandıkça
    private(set) var score = 0
    private(set) var swish: CGFloat = 0             // file sallanıyor (1 → 0)
    private(set) var closeShown: CGFloat = 0        // kapatma düğmesi (0 → 1): fare potaya yaklaşınca
    private(set) var petStuck = false
    private var prevChest: CGPoint?

    enum Held: Equatable { case hoop(CGVector), ball(CGVector) }
    private(set) var held: Held?
    private var samples: [(t: CFTimeInterval, p: CGPoint)] = []

    init(clock: @escaping () -> CFTimeInterval = CACurrentMediaTime) { self.clock = clock }

    var k: CGFloat { max(0.5, gSize) }
    /// Kare hızı: top uçuyor, bir şey tutuluyor, file sallanıyor ya da düğme beliriyor
    var busy: Bool { on && (held != nil || ballV != .zero || swish > 0 || petStuck || (closeShown > 0 && closeShown < 1)) }

    // MARK: Aç / kapat

    /// Pota karakterin geniş tarafında, ekranın ortalarında; top karakterin yanından zıplayarak çıkar
    func start(near pet: NSRect) {
        guard !on, let h = host else { return }
        let scr = h.basketScreen(for: pt(pet.midX, pet.minY))
        let v = scr.visible
        let side: CGFloat = pet.midX < v.midX ? 1 : -1
        on = true
        hoop = clampHoop(pt(pet.midX + side * 260 * k, v.minY + v.height * 0.42))
        ball = pt(pet.midX + side * 95 * k, v.minY + Self.ballR * k)
        ballV = CGVector(dx: side * 60 * k, dy: 420 * k)
        spin = 0; swish = 0; closeShown = 0; petStuck = false; held = nil; prevChest = nil
        h.basketCue(.started, now: clock())
    }

    /// Kapatma düğmesi: pota ve top kaybolur, fileye takılı karakter düşer
    func stop() {
        guard on else { return }
        on = false
        held = nil
        petStuck = false
        host?.basketCue(.stopped(hoop: hoop, ball: ball), now: clock())
    }

    // MARK: Fare

    func hitsClose(_ p: CGPoint) -> Bool {
        on && closeShown > 0.5 && hypot(p.x - (hoop.x + Self.close.x * k), p.y - (hoop.y + Self.close.y * k)) < (Self.closeR + 4) * k
    }

    func hitsHoop(_ p: CGPoint) -> Bool {
        guard on else { return false }
        let q = CGPoint(x: (p.x - hoop.x) / k, y: (p.y - hoop.y) / k)
        return Self.board.contains(q) || CGRect(x: -Self.rimR - 4, y: -Self.netDepth, width: (Self.rimR + 4) * 2, height: Self.netDepth + 10).contains(q)
            || CGRect(x: -26, y: 74, width: 52, height: 30).contains(q)
    }

    func hitsBall(_ p: CGPoint) -> Bool { on && hypot(p.x - ball.x, p.y - ball.y) < (Self.ballR + 5) * k }

    /// Basıldı: kapatma düğmesi oyunu bitirir, top ya da pota tutulur. Bir şeye denk geldiyse true
    @discardableResult
    func press(at p: CGPoint) -> Bool {
        if hitsClose(p) { stop(); return true }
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

    // MARK: Her kare

    /// Top uçar ve seker, sayı sayılır, düğme belirir; karakter potadan düşerse fileye takılır (`f`: karakterin çerçevesi)
    func update(now: CFTimeInterval, dt: CGFloat, f: inout NSRect) {
        guard on, host != nil else { return }
        swish = max(0, swish - dt / 0.7)
        let m = mouseLocation()
        let near = held != nil || hitsHoop(m) || hypot(m.x - hoop.x, m.y - (hoop.y + 40 * k)) < 150 * k
        closeShown = near ? min(1, closeShown + dt / 0.18) : max(0, closeShown - dt / 0.3)
        if case .ball = held {} else { moveBall(now: now, dt: dt) }        // pota taşınırken top uçmaya devam eder
        catchPet(now: now, f: &f)
    }

    private func moveBall(now: CFTimeInterval, dt: CGFloat) {
        guard ballV != .zero, let h = host else { return }
        let r = Self.ballR * k
        let scr = h.basketScreen(for: ball)
        let prev = ball
        ballV.dy -= 1700 * k * dt
        ballV.dx *= pow(0.9, dt)
        ball.x += ballV.dx * dt
        ball.y += ballV.dy * dt
        // çemberin iki ucu: top onlardan seker
        for side in [-1, 1] as [CGFloat] {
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
        if prev.y > hoop.y && ball.y <= hoop.y && ballV.dy < 0 && abs(ball.x - hoop.x) < (Self.rimR - Self.ballR * 0.5) * k {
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
            if ballV.dy < 0 { ballV.dy = -ballV.dy * 0.5 }                     // ağır top: her sekişte hızının yarısını kaybeder
            if ballV.dy < 150 * k { ballV.dy = 0 }
            ballV.dx *= pow(0.25, dt)                                          // yerde yuvarlanırken yavaşlar
            if abs(ballV.dx) < 6 && ballV.dy == 0 { ballV = .zero }
        }
        spin -= (ball.x - prev.x) / r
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
