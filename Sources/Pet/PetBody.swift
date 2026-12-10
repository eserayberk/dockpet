import SwiftUI

/// Gövdenin görünür anları (görseli `PetBodyHost.bodyCue` çizer)
enum BodyCue: Equatable {
    case grabbed                                    // sürükleme başladı: sarsma sayılmaya baştan başlar, çiğneme kesilir
    case shaken(CGFloat)                            // tutulmuşken sertçe sallanıyor (yön -1 / 1)
    case hanging                                    // tutulmuş, sarkıyor (her kare): gövde tam ekran katmanında çizilir
    case click(NSPoint)                             // sürüklemeden bırakıldı: basılan yer (ekran)
    case crouch                                     // zıplamak için çömeldi: ağzını açıp kapar
    case takeoff                                    // ayakları yerden kesildi: kıvılcım
    case bonk(at: CGPoint, k: CGFloat)              // ekran kenarına ya da tavana çarptı (k: gücü): kıvılcım
    case skid(at: CGPoint, vx: CGFloat)             // yerde kayıyor: toz
    case landed(impact: CGFloat, feet: CGPoint)     // yere indi: toz
    case step(at: CGPoint)                          // yürürken adım attı: toz
}

/// Gövdenin karakterden istedikleri: pencere, ölçüler, "şimdi yürüyemez" bilgisi ve görsel etkiler. `PetController` sağlar
protocol PetBodyHost: AnyObject {
    /// Karakter penceresinin gerçek çerçevesi; `movePanel` onu taşır
    var panelFrame: NSRect { get }
    func movePanel(to origin: NSPoint)
    /// Ayaktan kafa tepesine ve gövde ortasına yükseklik (pt)
    var headHeight: CGFloat { get }
    var midHeight: CGFloat { get }
    /// Başka bir Mac'e ziyarette; evdeki yeri (pencerenin sol kenarı)
    var visiting: Bool { get }
    var homeX: CGFloat? { get }
    /// Yaslandığı pencereye eğilme (derece)
    var leanTilt: CGFloat { get }
    /// Yürüyemez: pencere oyunu, uyku, ziyaret, misafir, elde bomba, tuhaflık, öfke, açık panel ya da süren iş
    var walkBlocked: Bool { get }
    var dizzyUntil: CFTimeInterval { get set }
    var flash: (text: String, color: UInt32, until: CFTimeInterval)? { get set }
    func addAnger(_ amount: CGFloat, reason: AngerReason)
    func bodyCue(_ c: BodyCue, now: CFTimeInterval)
}

/// Karakterin gövdesi: yaylar, zıplama, sürükleme ve sarkma (ragdoll), fırlatma, ekran kenarından ve tavandan sekme,
/// düşüp inme, gezinme, ekranlara yerleşme (yan yana monitörler arasında geçiş) ve yerinin (petX) saklanması.
/// Hareket kare süresiyle (dt) ilerler; poz `state`'e yazılır, pencereyi ev sahibi taşır.
final class PetBody {
    /// Bir ekranın çerçevesi ve Dock ile menü çubuğu dışındaki görünür alanı (Cocoa koordinatı, y yukarı)
    typealias Screen = (frame: CGRect, visible: CGRect)

    weak var host: PetBodyHost?
    let state: PetState
    private let defaults: UserDefaults
    private let clock: () -> CFTimeInterval
    var mouseLocation: () -> NSPoint = { NSEvent.mouseLocation }
    var screens: () -> [Screen] = { NSScreen.screens.map { ($0.frame, $0.visibleFrame) } }
    /// Hiçbir ekranda Dock görünmüyorsa (gizli Dock) karakterin evi
    var mainScreen: () -> Screen? = { NSScreen.main.map { ($0.frame, $0.visibleFrame) } }

    // yaylar ve zıplama
    var sqV: CGFloat = 0
    var headV: CGFloat = 0
    var brainV: CGFloat = 0
    var brainTiltV: CGFloat = 0
    private(set) var pendingJumpAt: CFTimeInterval?

    // sürükleme
    private var grab = CGPoint.zero
    private var dragStart = CGPoint.zero
    private var dragMoved = false
    private var dragArmed = false
    private var lastDragX: CGFloat = 0
    private var lastDragT: CFTimeInterval = 0
    private(set) var dragVX: CGFloat = 0
    private var dragSamples: [(t: CFTimeInterval, p: CGPoint)] = []
    private(set) var hangW: CGFloat = 0                // ragdoll: açısal hız (rad/sn)
    private var limbV: CGFloat = 0
    private var hangM = CGPoint.zero                   // farenin son konumu, hızı, (yumuşatılmış) ivmesi
    private var hangMV = CGVector.zero
    private var hangA = CGVector.zero
    private var exactOrigin: NSPoint?                  // AppKit pencere konumunu tam sayıya aşağı yuvarlar: yavaş adımlar (yürüme) kaybolmasın

    // fırlatma
    var vx: CGFloat = 0                                // yatay hız
    var vy: CGFloat = 0
    var thrown = false                                 // fırlatıldı, henüz durmadı
    var wallHits = 0
    var punchSpin: CGFloat = 0                         // misafirin yumruğuyla uçuyor: sabit yönde tek takla (°/sn), inince başı döner
    var twirlStart: CFTimeInterval?                    // tokat yedi: yerinde fırıldak gibi bir tur
    var twirlDir: CGFloat = 1
    private var lastBonk: CFTimeInterval = 0

    // gezinme
    private(set) var walkMode: Bool {
        didSet { defaults.set(walkMode, forKey: "walkMode") }
    }
    var walkingNow = false
    var nextSwitch: CFTimeInterval = 0                 // yürüme ile durma arasında bir sonraki geçiş

    init(state: PetState, defaults: UserDefaults = .standard, clock: @escaping () -> CFTimeInterval = CACurrentMediaTime) {
        self.state = state
        self.defaults = defaults
        self.clock = clock
        walkMode = defaults.bool(forKey: "walkMode")
    }

    // MARK: Ekran / Dock

    func dockScreen() -> Screen {
        let all = screens()
        return all.first { $0.visible.minY > $0.frame.minY + 1 } ?? mainScreen() ?? all[0]
    }

    func ground(of screen: Screen) -> CGFloat {
        screen.visible.minY - kFootPad
    }

    /// Ekranın sol (-1) / sağ (1) kenarında, ayak hizasını kapsayan bitişik bir monitör var mı (varsa kenar duvar değil, geçilir)
    func edgeOpen(_ s: Screen, _ side: CGFloat, _ f: NSRect) -> Bool {
        let footY = f.minY + kFootPad + 2
        return screens().contains { o in
            o.frame != s.frame && abs(side < 0 ? o.frame.maxX - s.frame.minX : o.frame.minX - s.frame.maxX) < 1
                && o.frame.minY <= footY && footY < o.frame.maxY
        }
    }

    /// Pencerenin sol kenarı için yatay sınırlar: bitişik monitör olan tarafta sınır yok
    func xLimits(_ s: Screen, _ f: NSRect) -> (lo: CGFloat, hi: CGFloat) {
        (edgeOpen(s, -1, f) ? -.greatestFiniteMagnitude : s.frame.minX - 60,
         edgeOpen(s, 1, f) ? .greatestFiniteMagnitude : s.frame.maxX - f.width + 60)
    }

    /// Karakterin ortada durduğu (sanal) pencere: gerçek pencere, ekranlar arası kenarda sıkıştırılınca kayabilir
    var petFrame: NSRect { (host?.panelFrame ?? .zero).offsetBy(dx: state.slide, dy: 0) }

    /// Sanal pencere konumunu gerçek pencereye uygular. macOS ("Ekranların ayrı Alanları var" açıkken) yan yana
    /// bir ekrana taşan pencereyi o ekranın içine fırlatıyor; bu yüzden pencere karakterin ekranında tutulur,
    /// karakter içinde kaydırılarak çizilir (iki monitörün arasındaki çerçeveden geçer gibi). Boşluğa taşmak serbest.
    func place(_ v: NSPoint) {
        guard let h = host else { return }
        let size = h.panelFrame.size
        var r = NSRect(origin: v, size: size)
        let s = currentScreen(for: r).frame
        for o in screens().map(\.frame) where o != s && o.intersects(r) {
            if o.minX >= s.maxX - 1 { r.origin.x = min(r.origin.x, s.maxX - size.width) }       // sağdaki ekran
            else if o.maxX <= s.minX + 1 { r.origin.x = max(r.origin.x, s.minX) }               // soldaki ekran
        }
        state.slide = v.x - r.origin.x
        if r.origin != h.panelFrame.origin { h.movePanel(to: r.origin) }
    }

    func currentScreen(for f: NSRect) -> Screen {
        let foot = NSPoint(x: f.midX, y: f.minY + kFootPad + 2)
        let all = screens()
        if let s = all.first(where: { $0.frame.contains(foot) }) { return s }
        if let s = all.first(where: { f.midX >= $0.frame.minX && f.midX < $0.frame.maxX }) { return s }
        // bütün ekranların dışında (ziyarete giderken kenardan çıktı): en yakın ekran. Dock'lu ekrana düşünce pencere, zemin ve efekt katmanı oraya sıçrıyordu
        let d = { (s: Screen) in hypot(max(s.frame.minX - foot.x, 0, foot.x - s.frame.maxX), max(s.frame.minY - foot.y, 0, foot.y - s.frame.maxY)) }
        return all.min { d($0) < d($1) } ?? dockScreen()
    }

    // MARK: Yeri (petX)

    /// Açılışta: Dock'lu ekranın zeminine, kaydedilen yerine (yoksa ekranın ortasının biraz sağına)
    func placeAtStart() {
        let screen = dockScreen()
        let savedX = defaults.object(forKey: "petX") as? Double
        let x = savedX.map { CGFloat($0) } ?? (screen.frame.midX + 180)
        place(NSPoint(x: x, y: ground(of: screen)))
    }

    func saveX() {
        save(x: host?.homeX ?? petFrame.minX)                                   // ziyaretteyse evdeki yeri
    }

    func save(x: CGFloat) {
        defaults.set(Double(x), forKey: "petX")
    }

    // MARK: Sürükle-bırak

    func beginDrag() {
        guard let h = host, !h.visiting else { return }                          // ziyaretten dönerken tutulamaz
        let m = mouseLocation()
        grab = CGPoint(x: m.x - petFrame.minX, y: m.y - petFrame.minY)
        dragStart = m
        dragMoved = false
        lastDragX = m.x
        lastDragT = clock()
        dragVX = 0
        dragArmed = true
    }

    func drag() {
        guard dragArmed, let h = host else { return }
        let m = mouseLocation()
        if !dragMoved {
            if hypot(m.x - dragStart.x, m.y - dragStart.y) < 3 { return }
            dragMoved = true
            state.dragging = true
            state.walking = false
            vy = 0
            vx = 0
            thrown = false
            punchSpin = 0
            dragSamples = []
            h.bodyCue(.grabbed, now: clock())
            state.spin = 0
            pendingJumpAt = nil
            brainV -= 300
            // ragdoll: tutulan nokta fareye yapışır; pencere onu üstten %40'a alır ki sarkan gövde sığsın (görüntü kaymaz).
            // Altta 126, üstte 84 pt kalır (1x): baş aşağı sarkan gövde sığar, yalnız sert sallamadaki taklada üst kenar kesebilir.
            let fr = petFrame
            let gp = pt(grab.x, fr.height - grab.y), at = pt(fr.width / 2, fr.height * 0.4)
            state.grab = gp
            state.grabAt = at
            state.hang = 0; state.hangLimb = 0; limbV = 0
            hangW = abs(gp.x - fr.width / 2) < 3 ? (Bool.random() ? 0.6 : -0.6) : 0   // tam ortadan tutulduysa dengede kalmasın
            hangM = m; hangMV = .zero; hangA = .zero
            grab = CGPoint(x: at.x, y: fr.height - at.y)
        }
        let now = clock()
        let dt = max(now - lastDragT, 1.0 / 240.0)
        dragVX = dragVX * 0.5 + (m.x - lastDragX) / CGFloat(dt) * 0.5
        lastDragX = m.x
        // sertçe sağa sola sallanırsa her yön değişiminde biraz sinirlenir
        if abs(dragVX) > 700 {
            let sgn: CGFloat = dragVX > 0 ? 1 : -1
            h.bodyCue(.shaken(sgn), now: now)
        }
        lastDragT = now
        dragSamples.append((now, m))
        if dragSamples.count > 10 { dragSamples.removeFirst(dragSamples.count - 10) }
        place(NSPoint(x: m.x - grab.x, y: m.y - grab.y))
        state.origin = h.panelFrame.origin                                     // tam ekran katmanındaki gövde fareyi aynı karede izlesin
    }

    func endDrag() {
        guard dragArmed else { return }
        dragArmed = false
        if !dragMoved {
            host?.bodyCue(.click(dragStart), now: clock())
            return
        }
        state.dragging = false
        vy = 0
        vx = 0
        // fırlatma hızı: bırakmadan önceki son ~0,1 sn'lik fare hareketi (durup bıraktıysan sıfır)
        let now = clock()
        let recent = dragSamples.filter { now - $0.t < 0.1 }
        if let a = recent.first, let b = recent.last, b.t - a.t > 0.01, now - b.t < 0.06 {
            let k = 1 / CGFloat(b.t - a.t)
            vx = (b.p.x - a.p.x) * k
            vy = (b.p.y - a.p.y) * k
            let sp = hypot(vx, vy), cap: CGFloat = 3600
            if sp > cap { vx *= cap / sp; vy *= cap / sp }
            if sp < 120 { vx = 0; vy = 0 }
        }
        dragSamples = []
        thrown = vx != 0 || vy != 0
        wallHits = 0
        if let gp = state.grab {
            // asılıyken çizim tutulan nokta etrafında dönüyordu; artık takla noktası etrafında dönecek.
            // Aynı görüntü için pencere kaydırılır, açı taklaya geçer; havada döner, yere inince doğrulur.
            let fr = petFrame
            let c = pt(fr.width / 2, fr.height - kFootPad - 50 * gSize)
            let th = state.hang * .pi / 180, gx = gp.x - c.x, gy = gp.y - c.y
            let dx = state.grabAt.x - c.x - (gx * cos(th) - gy * sin(th))
            let dy = state.grabAt.y - c.y - (gx * sin(th) + gy * cos(th))            // y aşağı
            place(NSPoint(x: fr.minX + dx, y: fr.minY - dy))
            state.spin = state.hang
            state.grab = nil
            state.bodyInFx = false
            state.hang = 0; state.hangLimb = 0
        }
        var f = petFrame
        let l = xLimits(currentScreen(for: f), f)
        f.origin.x = max(l.lo, min(l.hi, f.origin.x))
        place(f.origin)
        if !thrown { saveX() }
        nextSwitch = clock() + 3
        walkingNow = false
    }

    /// Ragdoll: tutulan nokta etrafında sarkaç. Ağırlık merkezi yerçekimiyle aşağı sallanır, farenin ivmesi
    /// onu ters yöne savurur, sürtünme söndürür; kollar biraz geriden gelir.
    private func swingRagdoll(_ gp: CGPoint, mouse m: CGPoint, dt: CGFloat, size: CGSize) {
        let v = CGVector(dx: (m.x - hangM.x) / dt, dy: (m.y - hangM.y) / dt)
        var a = CGVector(dx: (v.dx - hangMV.dx) / dt, dy: (v.dy - hangMV.dy) / dt)
        let am = hypot(a.dx, a.dy), cap: CGFloat = 30000                  // fare olayları seyrek: sıçramaları kırp
        if am > cap { a.dx *= cap / am; a.dy *= cap / am }
        hangA = CGVector(dx: hangA.dx * 0.5 + a.dx * 0.5, dy: hangA.dy * 0.5 + a.dy * 0.5)
        hangM = m; hangMV = v
        let com = pt(size.width / 2, size.height - kFootPad - svgHeight(470))     // ağırlık merkezi (y aşağı)
        let d = CGVector(dx: com.x - gp.x, dy: com.y - gp.y)
        let L = max(24 * max(0.5, gSize), hypot(d.dx, d.dy))
        let th = state.hang * .pi / 180
        let rx = d.dx * cos(th) - d.dy * sin(th), ry = d.dx * sin(th) + d.dy * cos(th)
        let ex = -hangA.dx, ey = 1800 * max(0.35, gSize) + hangA.dy      // y aşağı: yerçekimi − farenin ivmesi (fare y yukarı)
        hangW += (rx * ey - ry * ex) / (L * L) * dt
        hangW = max(-12, min(12, hangW * exp(-2.4 * dt)))                   // sertçe sallanınca takla atar ama okunur kalır
        state.hang += hangW * dt * 180 / .pi
        limbV += ((state.hang - state.hangLimb) * 170 - limbV * 11) * dt
        state.hangLimb += limbV * dt
    }

    // MARK: Çarpma, zıplama, gezinme

    /// Ekran kenarına/tavana çarptı
    func bonk(side: CGFloat, speed: CGFloat, at p: CGPoint) {
        guard speed > 80, let h = host else { return }
        let now = clock()
        let k = min(speed / 1200, 1.6)
        if side != 0 {
            sqV -= 3.2 * k                                     // yandan ezilir (uzar)
            state.tilt = -side * 28 * k
            brainTiltV += -side * 160 * k
        } else {
            sqV += 3 * k                                       // tepeden ezilir
            headV += 260 * k
            brainV += 400 * k
        }
        wallHits += 1
        if speed > 500 { h.addAnger(0.1, reason: .thrown) }
        h.bodyCue(.bonk(at: p, k: k), now: now)
        if speed > 500 && now - lastBonk > 0.6 {
            lastBonk = now
            h.flash = (["Ay! 💥", "Bam! 💫", "Off! 😵", "Çat! 💥"].randomElement()!, 0xFFB547, now + 1.4)
        }
    }

    func jump() {
        guard !state.dragging, !state.airborne, pendingJumpAt == nil else { return }
        let now = clock()
        sqV = 2.8
        pendingJumpAt = now + 0.09
        host?.bodyCue(.crouch, now: now)
    }

    func toggleWalk() {
        walkMode.toggle()
        nextSwitch = 0
        walkingNow = false
        if !walkMode { saveX() }
    }

    private func updateWalk(now: CFTimeInterval, dt: CGFloat, f: inout NSRect, screen: Screen) {
        guard walkMode, let h = host, !h.walkBlocked else { state.walking = false; walkingNow = false; return }
        if now >= nextSwitch {
            walkingNow.toggle()
            nextSwitch = now + (walkingNow ? .random(in: 2...5) : .random(in: 2...6))
            if walkingNow { state.facing = Bool.random() ? 1 : -1 }
            if !walkingNow { saveX() }
        }
        state.walking = walkingNow
        guard walkingNow else { return }

        f.origin.x += 32 * max(0.4, gSize) * state.facing * dt
        let prev = state.walkPhase
        state.walkPhase += dt * 8
        // her adımda küçük toz
        if Int(prev / .pi) != Int(state.walkPhase / .pi) {
            let side: CGFloat = Int(state.walkPhase / .pi) % 2 == 0 ? 1 : -1
            h.bodyCue(.step(at: pt(f.midX + side * 10 * gSize, f.minY + kFootPad + 1)), now: now)
        }
        let l = xLimits(screen, f)
        if f.origin.x < l.lo { f.origin.x = l.lo; state.facing = 1 }
        if f.origin.x > l.hi { f.origin.x = l.hi; state.facing = -1 }
    }

    // MARK: Her kare

    /// Karenin başındaki çerçeve: pencere başka yerden taşınmadıysa küsurat korunur
    func frame() -> NSRect {
        var f = petFrame
        if !state.dragging, let e = exactOrigin, abs(e.x - f.minX) < 1, abs(e.y - f.minY) < 1 { f.origin = e }
        return f
    }

    /// Sürüklenirken sarkar; değilse zıplar, fırlatılmışsa kayar ve kenarlardan seker, düşer ve iner, gezinir. Sonra yaylar
    func update(now: CFTimeInterval, dt: CGFloat, f: inout NSRect, screen: Screen) {
        guard let h = host else { return }
        let ground = self.ground(of: screen)

        if state.dragging {
            dragVX *= pow(0.02, dt)
            state.tilt += (0 - state.tilt) * min(1, dt * 12)       // eğilme yerine tutulan noktadan sallanır
            if let gp = state.grab {
                swingRagdoll(gp, mouse: mouseLocation(), dt: dt, size: f.size)
                h.bodyCue(.hanging, now: now)
            }
            state.airborne = true
            brainTiltV += (-dragVX * 0.02 - state.brainTilt) * 40 * dt
        } else {
            if vx == 0 && !h.visiting { let l = xLimits(screen, f); f.origin.x = max(l.lo, min(l.hi, f.origin.x)) }

            if let j = pendingJumpAt, now >= j {
                pendingJumpAt = nil
                vy = 430 * max(0.35, gSize)
                sqV = -3.5
                headV += 260
                brainV += 160
                h.bodyCue(.takeoff, now: now)
            }

            // fırlatılmışsa yatay hareket + ekran kenarlarından sekme
            if vx != 0 {
                let air = f.origin.y > ground + 0.5
                f.origin.x += vx * dt
                vx *= pow(air ? 0.8 : 0.015, dt)                          // havada az, yerde çok sürtünme
                if abs(vx) < 8 && !air { vx = 0 }
                let half = 54 * gSize
                let sf = screen.frame
                if f.midX - half < sf.minX && vx < 0 && !edgeOpen(screen, -1, f) {
                    f.origin.x += sf.minX - (f.midX - half)
                    bonk(side: -1, speed: -vx, at: pt(sf.minX + 2, f.minY + kFootPad + h.midHeight))
                    vx = -vx * 0.55
                } else if f.midX + half > sf.maxX && vx > 0 && !edgeOpen(screen, 1, f) {
                    f.origin.x -= (f.midX + half) - sf.maxX
                    bonk(side: 1, speed: vx, at: pt(sf.maxX - 2, f.minY + kFootPad + h.midHeight))
                    vx = -vx * 0.55
                }
                if !air && abs(vx) > 60 && Int(now * 30) % 3 == 0 {            // yerde kayarken toz
                    h.bodyCue(.skid(at: pt(f.midX - (vx > 0 ? 1 : -1) * 20 * gSize, f.minY + kFootPad + 2), vx: vx), now: now)
                }
            }
            // tavan: menü çubuğunun altı
            let headTop = f.minY + kFootPad + h.headHeight
            if vy > 0 && headTop > screen.visible.maxY {
                f.origin.y -= headTop - screen.visible.maxY
                bonk(side: 0, speed: vy, at: pt(f.midX, screen.visible.maxY - 2))
                vy = -vy * 0.45
            }
            // havadayken takla
            if thrown && f.origin.y > ground + 0.5 {
                state.spin += (punchSpin != 0 ? punchSpin : vx * 0.45) * dt   // duvardan sekince yön değişmesin
            }

            if f.origin.y > ground + 0.5 || vy > 0 {
                vy -= 1800 * max(0.35, gSize) * dt
                f.origin.y += vy * dt
                state.airborne = true
                if f.origin.y <= ground && vy <= 0 {                      // zemin altından başlayan zıplama hemen inmesin
                    f.origin.y = ground
                    let impact = -vy
                    if thrown && impact > 900 || wallHits >= 2 || punchSpin != 0 {
                        punchSpin = 0
                        h.dizzyUntil = now + 2.6; h.flash = ("Başım döndü 😵‍💫", 0xFFE36B, now + 2.4)
                        h.addAnger(0.28, reason: .thrown)
                    } else if thrown && impact > 500 {
                        h.addAnger(0.1, reason: .thrown)
                    }
                    sqV += min(impact / (250 * max(0.35, gSize)), 4.5)
                    headV += min(impact * 0.35, 420)
                    brainV -= min(impact * 0.75, 650)
                    brainTiltV += CGFloat.random(in: -60...60)
                    vy = 0
                    state.airborne = false
                    h.bodyCue(.landed(impact: impact, feet: pt(f.midX, f.minY + kFootPad + 2)), now: now)
                }
            } else if walkingNow && ground - f.origin.y > 2 {
                // yürürken daha yüksek zeminli (Dock'lu) monitöre geçti: zıplayarak çıkar
                let rise: CGFloat = ground - f.origin.y + 14 * max(0.4, gSize)
                vy = sqrt(2 * 1800 * max(0.35, gSize) * rise)
            } else {
                f.origin.y = ground
                state.airborne = false
                if vx == 0 { updateWalk(now: now, dt: dt, f: &f, screen: screen) }
            }
            // yere inince takla en yakın tam tura oturur, kayma bitince konum kaydedilir
            if let ts = twirlStart {                                     // tokat: yerinde bir tur
                let p = CGFloat((now - ts) / 0.55)
                state.spin = twirlDir * 360 * smooth01(min(1, p))
                if p >= 1 { twirlStart = nil; state.spin = 0 }
            } else if !state.airborne {
                let target = (state.spin / 360).rounded() * 360
                state.spin += (target - state.spin) * min(1, dt * 10)
                if abs(state.spin - target) < 0.5 { state.spin = 0 }
                if thrown && vx == 0 { thrown = false; saveX(); nextSwitch = now + 3; walkingNow = false }
            }

            state.tilt += (h.leanTilt - state.tilt) * min(1, dt * 8)
        }

        // yaylar
        sqV += (-320 * state.squash - 14 * sqV) * dt
        state.squash += sqV * dt
        headV += (-260 * state.headDY - 13 * headV) * dt
        state.headDY = max(-30, min(30, state.headDY + headV * dt))
        brainV += (-180 * state.brainDY - 9 * brainV) * dt
        state.brainDY = max(-70, min(8, state.brainDY + brainV * dt))
        brainTiltV += (-150 * state.brainTilt - 8 * brainTiltV) * dt
        state.brainTilt = max(-25, min(25, state.brainTilt + brainTiltV * dt))
    }

    /// Karenin sonu: pencere bu karenin yerine taşınır, küsurat saklanır
    func commit(_ f: NSRect) {
        place(f.origin)
        exactOrigin = f.origin
        if let h = host { state.origin = h.panelFrame.origin }
    }
}
