import XCTest
@testable import DockPet

/// Kare hızı kademesi: hareket tam hız, ritmik döngü 60, sakin 30, uyku 20 Hz; yavaşlamadan önce bekleme
final class FramePacerTests: XCTestCase {
    private func pace(_ setup: (PetState) -> Void, moving: Bool = false, chewing: Bool = false) -> PetPace {
        let s = PetState()
        setup(s)
        return petPace(s, moving: moving, chewing: chewing)
    }

    private func particle(_ kind: Particle.Kind, speed: CGFloat) -> Particle {
        Particle(kind: kind, p: .zero, v: CGVector(dx: 0, dy: speed), life: 1, size: 3, color: 0)
    }

    func testIdleIsCalmAndSleepIsLowest() {
        XCTAssertEqual(pace { _ in }, .calm)
        XCTAssertEqual(pace { $0.bored = 1; $0.look = CGPoint(x: 0.5, y: 0.3) }, .calm, "can sıkıntısı ve bakış sakin")
        XCTAssertEqual(pace { $0.sleep = 1 }, .sleep)
        XCTAssertEqual(pace { $0.sleep = 0.3 }, .calm, "uykuya dalarken henüz sakin")
        XCTAssertEqual(PetPace.sleep.range.maximum, 20)
        XCTAssertEqual(PetPace.calm.range.preferred, 30)
        XCTAssertGreaterThanOrEqual(PetPace.sleep.range.minimum, 20, "tick dt'yi 1/20 sn'de kırpar: daha yavaşı hareketi ağırlaştırır")
    }

    func testAnyMotionIsFullRate() {
        let moving: [(String, (PetState) -> Void)] = [
            ("sürükleniyor", { $0.dragging = true }), ("tutuluyor", { $0.grab = .zero }), ("havada", { $0.airborne = true }),
            ("yürüyor", { $0.walking = true }), ("takla", { $0.spin = 40 }), ("tuhaflık", { $0.act = PetAct("deneme") }),
            ("el hareketi", { $0.gesture = .finger }), ("öfke nöbeti", { $0.rage = 0.1 }), ("sinirli titreme", { $0.anger = 0.6 }),
            ("tepiniyor", { $0.stomping = true }), ("başı dönüyor", { $0.dizzy = 0.5 }), ("flaş", { $0.camFlash = 0.5 }),
            ("ekran efekti", { $0.fx = [ScreenFx(kind: .hearts, p: .zero, life: 1, size: 1, color: 0)] }),
            ("bomba", { $0.bomb = (lift: 4, fuse: 0.5, side: 1) }), ("sinekler", { $0.swarm = 0.4 }), ("kuyruk", { $0.tickle = 0.2 }),
            ("pencere itiyor", { $0.pushing = true }), ("menü", { $0.menuT = 0.01 }), ("dosya üstünde", { $0.dropHover = true }),
            ("gövde efekt katmanında", { $0.bodyInFx = true }),
            ("uyurken sürüklendi", { $0.sleep = 1; $0.dragging = true }),
        ]
        for (name, setup) in moving { XCTAssertEqual(pace(setup), .full, name) }
        XCTAssertEqual(pace({ _ in }, moving: true), .full, "pencere kıpırdadı / giden ziyaret / pencere oyunu")
    }

    func testRhythmicLoopsAndFastParticlesAre60() {
        let lively: [(String, (PetState) -> Void)] = [
            ("yazarken tempo", { $0.typing = 0.5 }), ("müzik", { $0.music = 0.5 }), ("ayak tıpırdatma", { $0.tapping = true }),
            ("el sallama", { $0.waving = true }), ("gerinme", { $0.stretching = true }), ("poz", { $0.posing = true }),
            ("esneme", { $0.yawn = 0.4 }), ("gıcık", { $0.anger = 0.3 }), ("uyurken yazı", { $0.sleep = 1; $0.typing = 1 }),
            ("toz", { $0.particles = [self.particle(.dust, speed: 120)] }),
            ("ezilme yayı", { $0.squash = 0.05 }), ("kafa yayı", { $0.headDY = 4 }), ("beyin yayı", { $0.brainDY = -20 }),
            ("beyin eğimi", { $0.brainTilt = 3 }), ("eğim", { $0.tilt = 2 }), ("müzikte vuruş", { $0.music = 1; $0.headDY = 3 }),
        ]
        for (name, setup) in lively { XCTAssertEqual(pace(setup), .lively, name) }
        XCTAssertEqual(pace({ _ in }, chewing: true), .lively, "çiğneme")
    }

    func testSlowAmbientParticlesStayCalm() {
        XCTAssertEqual(pace { $0.particles = [self.particle(.mote, speed: 32), self.particle(.bubble, speed: 42), self.particle(.spark, speed: 6)] }, .calm)
        XCTAssertEqual(pace { $0.sleep = 1; $0.particles = [self.particle(.zzz, speed: 38)] }, .sleep, "uykuda yükselen Z")
    }

    func testDecayedValuesCountAsAtRest() {
        XCTAssertEqual(pace { $0.squash = 0.001; $0.headDY = 0.2; $0.brainDY = -0.4; $0.brainTilt = 0.2; $0.tilt = 0.2; $0.dizzy = 0.005; $0.typing = 0.005; $0.music = 0.005 }, .calm)
    }

    func testFasterIsImmediateSlowerWaitsForHold() {
        let p = FramePacer(), s = PetState()
        XCTAssertEqual(p.pace, .full, "açılışta ekranın hızı")
        XCTAssertEqual(p.update(s, moving: false, chewing: false, now: 10), .calm, "açılış: bekleyecek hızlı istek yok")
        s.dragging = true
        XCTAssertEqual(p.update(s, moving: false, chewing: false, now: 11), .full, "hareket başlayınca hemen tam hız")
        s.dragging = false
        XCTAssertEqual(p.update(s, moving: false, chewing: false, now: 11.3), .full, "bırakıldıktan hemen sonra tam hız sürer")
        XCTAssertEqual(p.update(s, moving: false, chewing: false, now: 11 + p.hold), .calm)
        s.dragging = true
        XCTAssertEqual(p.update(s, moving: false, chewing: false, now: 12), .full)
    }

    func testStepsDownThroughHeldLivelyRate() {
        let p = FramePacer(), s = PetState()
        s.dragging = true
        _ = p.update(s, moving: false, chewing: false, now: 0)
        s.dragging = false
        s.waving = true
        XCTAssertEqual(p.update(s, moving: false, chewing: false, now: 0.2), .full)
        XCTAssertEqual(p.update(s, moving: false, chewing: false, now: 0.6), .lively)
        s.waving = false
        XCTAssertEqual(p.update(s, moving: false, chewing: false, now: 0.7), .lively, "60'a inince o da bekler")
        XCTAssertEqual(p.update(s, moving: false, chewing: false, now: 0.6 + p.hold), .calm)
    }

    func testWindowMoveIsMotion() {
        let p = FramePacer(), s = PetState()
        _ = p.update(s, moving: false, chewing: false, now: 0)
        _ = p.update(s, moving: false, chewing: false, now: 1)
        XCTAssertEqual(p.pace, .calm)
        s.origin = CGPoint(x: 1, y: 0)
        XCTAssertEqual(p.update(s, moving: false, chewing: false, now: 1.01), .full, "pencere kaydı (fırlatılınca yerde kayma, yürüme)")
    }
}
