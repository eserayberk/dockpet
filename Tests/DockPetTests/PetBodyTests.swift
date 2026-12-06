import XCTest
@testable import DockPet

/// Gövde: sahte pencere (AppKit gibi tam sayıya aşağı yuvarlar), sahte saat, sahte fare, sahte ekranlar, geçici ayar deposu.
/// Kare döngüsü `PetController.tick` gibi: frame → currentScreen → update → commit. Boyut 1x (pencere 240×230).
final class PetBodyTests: XCTestCase {
    /// Dock'lu ekran: zemini 70 − kFootPad = 46, menü çubuğunun altı 1055
    private static let dock: PetBody.Screen = (CGRect(x: 0, y: 0, width: 1920, height: 1080), CGRect(x: 0, y: 70, width: 1920, height: 985))
    /// Sağındaki Dock'suz ekran: zemini 0 − kFootPad = −24
    private static let right: PetBody.Screen = (CGRect(x: 1920, y: 0, width: 2560, height: 1440), CGRect(x: 1920, y: 0, width: 2560, height: 1415))
    private static let dockFloor: CGFloat = 46

    private final class Host: PetBodyHost {
        var panelFrame = NSRect(origin: .zero, size: winSize())
        func movePanel(to o: NSPoint) { panelFrame.origin = NSPoint(x: o.x.rounded(.down), y: o.y.rounded(.down)) }
        var headHeight: CGFloat = 100, midHeight: CGFloat = 60
        var visiting = false
        var homeX: CGFloat?
        var leanTilt: CGFloat = 0
        var walkBlocked = false
        var dizzyUntil: CFTimeInterval = 0
        var flash: (text: String, color: UInt32, until: CFTimeInterval)?
        var anger: [CGFloat] = []
        func addAnger(_ amount: CGFloat, reason: AngerReason) { anger.append(amount) }
        var cues: [BodyCue] = []
        func bodyCue(_ c: BodyCue, now: CFTimeInterval) { cues.append(c) }
        var bonks: Int { cues.filter { if case .bonk = $0 { return true } else { return false } }.count }
        var landings: [CGFloat] { cues.compactMap { if case .landed(let i, _) = $0 { return i } else { return nil } } }
    }

    private var suite: String!, defaults: UserDefaults!, host: Host!, body: PetBody!
    private var t: CFTimeInterval = 1000, mouse = NSPoint.zero, screens: [PetBody.Screen] = []
    private var state: PetState { body.state }
    private var f: NSRect { body.petFrame }

    override func setUp() {
        suite = "dockpet.test.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        XCTAssertEqual(gSize, 1, "ölçüler 1x için")
        makeBody()
    }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    private func makeBody(_ list: [PetBody.Screen] = [dock]) {
        t = 1000
        screens = list
        host = Host()
        body = PetBody(state: PetState(), defaults: defaults, clock: { [unowned self] in t })
        body.host = host
        body.screens = { [unowned self] in screens }
        body.mainScreen = { nil }
        body.mouseLocation = { [unowned self] in mouse }
    }

    /// Bir kare (60 Hz)
    private func step(_ dt: CGFloat = 1.0 / 60) {
        t += CFTimeInterval(dt)
        var fr = body.frame()
        let screen = body.currentScreen(for: fr)
        body.update(now: t, dt: dt, f: &fr, screen: screen)
        body.commit(fr)
    }
    private func run(_ seconds: Double) { for _ in 0..<Int((seconds * 60).rounded()) { step() } }
    /// Koşul sağlanana kadar oynatır; geçen süre
    @discardableResult private func elapsed(until cond: () -> Bool, limit: Double = 10) -> Double {
        let t0 = t
        while !cond() && t - t0 < limit { step() }
        return t - t0
    }
    private var savedX: Double? { defaults.object(forKey: "petX") as? Double }

    // MARK: Düşme ve inme

    func testFallsOntoTheDockFloorWithGravity1800() {
        body.place(NSPoint(x: 800, y: Self.dockFloor + 300))
        step()
        XCTAssertTrue(state.airborne)
        let fall = elapsed(until: { !state.airborne }) + 1.0 / 60
        XCTAssertEqual(fall, (2 * 300 / 1800.0).squareRoot(), accuracy: 0.015, "300 pt'den ~0,58 sn'de düşer (bir kareden az pay)")
        XCTAssertEqual(f.minY, Self.dockFloor, "ayaklar Dock'un üstünde (görünür alanın altı − kFootPad)")
        XCTAssertEqual(body.vy, 0)
        XCTAssertEqual(host.landings.count, 1)
        XCTAssertEqual(host.landings[0], (2 * 1800 * 300.0).squareRoot(), accuracy: 40)
        XCTAssertEqual(host.anger, [], "fırlatılmadan düşmek sinirlendirmez")
        XCTAssertEqual(host.dizzyUntil, 0)
    }

    func testFloorOfADocklessScreenIsItsBottomEdge() {
        makeBody([Self.dock, Self.right])
        body.place(NSPoint(x: 2500, y: 400))
        elapsed(until: { host.landings.count == 1 })
        XCTAssertEqual(f.minY, Self.right.visible.minY - kFootPad)
    }

    func testThrownLandingHardMakesDizzyMediumAnnoysSoftIsFine() {
        func drop(_ h: CGFloat) {
            host.anger = []; host.flash = nil; host.dizzyUntil = 0
            body.place(NSPoint(x: 800, y: Self.dockFloor + h))
            body.thrown = true
            elapsed(until: { host.landings.count > 0 && !state.airborne })
            host.cues = []
        }
        drop(300)                                                          // ~1040 pt/sn
        XCTAssertEqual(host.anger, [0.28])
        XCTAssertEqual(host.dizzyUntil, t + 2.6, accuracy: 0.001)
        XCTAssertEqual(host.flash?.text, "Başım döndü 😵‍💫")
        drop(100)                                                          // ~600 pt/sn
        XCTAssertEqual(host.anger, [0.1])
        XCTAssertEqual(host.dizzyUntil, 0)
        drop(30)                                                           // ~330 pt/sn
        XCTAssertEqual(host.anger, [])
    }

    func testTwoWallHitsOrAPunchMakeDizzyOnAnyLanding() {
        body.place(NSPoint(x: 800, y: Self.dockFloor + 10))
        body.wallHits = 2
        elapsed(until: { host.landings.count == 1 })
        XCTAssertEqual(host.anger, [0.28])
        body.place(NSPoint(x: 800, y: Self.dockFloor + 10))
        body.wallHits = 0
        body.punchSpin = 345
        elapsed(until: { host.landings.count == 2 })
        XCTAssertEqual(host.anger, [0.28, 0.28])
        XCTAssertEqual(body.punchSpin, 0, "inince takla biter")
    }

    func testThrownPetSlidesToAStopThenSavesItsPlace() {
        body.place(NSPoint(x: 800, y: Self.dockFloor))
        step()
        body.thrown = true
        body.vx = 300
        let slid = elapsed(until: { !body.thrown })
        XCTAssertLessThan(slid, 1.2)
        XCTAssertEqual(f.minX - 800, 72, accuracy: 2, "yerde sürtünme: 300 pt/sn ile ~72 pt kayar")
        XCTAssertEqual(body.vx, 0)
        XCTAssertTrue(host.cues.contains { if case .skid = $0 { return true } else { return false } }, "kayarken toz")
        XCTAssertEqual(savedX ?? 0, Double(f.minX), accuracy: 1, "durunca yeri kaydedilir (o karenin başındaki yeri)")
        XCTAssertEqual(body.nextSwitch, t + 3, accuracy: 0.001, "3 sn sonra yürümeye karar verir")
    }

    // MARK: Zıplama

    func testJumpCrouchesThenTakesOffAfter90msAndLands() {
        body.place(NSPoint(x: 800, y: Self.dockFloor))
        step()
        body.jump()
        XCTAssertEqual(host.cues, [.crouch])
        XCTAssertEqual(body.sqV, 2.8)
        body.jump()
        XCTAssertEqual(host.cues, [.crouch], "zıplama beklerken yenisi olmaz")
        XCTAssertEqual(elapsed(until: { host.cues.contains(.takeoff) }), 0.1, accuracy: 0.02)
        XCTAssertTrue(state.airborne)
        XCTAssertEqual(body.vy, 430 - 1800.0 / 60, accuracy: 0.01, "430 pt/sn ile kalkar (bu karenin yerçekimi düşülmüş)")
        body.jump()
        XCTAssertEqual(host.cues.filter { $0 == .crouch }.count, 1, "havadayken zıplamaz")
        XCTAssertEqual(elapsed(until: { !state.airborne }), 2 * 430 / 1800.0, accuracy: 0.04)
        XCTAssertEqual(f.minY, Self.dockFloor)
    }

    // MARK: Sürükleme ve fırlatma

    /// Karakterin üstüne basar; sonra her kare (dx, dy) kadar sürükler
    private func grab(at p: NSPoint) {
        mouse = p
        body.beginDrag()
    }
    private func move(_ dx: CGFloat, _ dy: CGFloat, frames: Int) {
        for _ in 0..<frames {
            t += 1.0 / 60
            mouse.x += dx; mouse.y += dy
            body.drag()
        }
    }

    func testFlingVelocityComesFromTheLastTenthOfASecond() {
        body.place(NSPoint(x: 800, y: Self.dockFloor))
        grab(at: NSPoint(x: f.midX, y: f.minY + 150))
        move(4, 0, frames: 20)                                            // yavaş başlar…
        move(10, 5, frames: 10)                                           // …son 0,1 sn'de 600, 300 pt/sn
        body.endDrag()
        XCTAssertFalse(state.dragging)
        XCTAssertTrue(body.thrown)
        XCTAssertEqual(body.vx, 600, accuracy: 0.5)
        XCTAssertEqual(body.vy, 300, accuracy: 0.5)
        XCTAssertNil(savedX, "uçarken yer kaydedilmez")
    }

    func testFlingSpeedIsCappedAt3600() {
        body.place(NSPoint(x: 800, y: Self.dockFloor))
        grab(at: NSPoint(x: f.midX, y: f.minY + 150))
        move(-150, 200, frames: 8)                                        // 9000, 12000 pt/sn
        body.endDrag()
        XCTAssertEqual(hypot(body.vx, body.vy), 3600, accuracy: 0.5)
        XCTAssertEqual(body.vy / body.vx, -4.0 / 3, accuracy: 0.001, "yön korunur")
    }

    func testSlowOrPausedReleaseDropsInsteadOfFlying() {
        body.place(NSPoint(x: 800, y: Self.dockFloor))
        grab(at: NSPoint(x: f.midX, y: f.minY + 150))
        move(3, 0, frames: 1)                                             // tutuldu
        move(1, 0, frames: 10)                                            // 60 pt/sn < 120
        body.endDrag()
        XCTAssertFalse(body.thrown)
        XCTAssertEqual(body.vx, 0)
        XCTAssertEqual(savedX, Double(f.minX), "fırlatılmadıysa yeri hemen kaydedilir")

        grab(at: NSPoint(x: f.midX, y: f.minY + 150))
        move(30, 0, frames: 10)
        t += 0.1                                                          // durup bekledi
        body.endDrag()
        XCTAssertFalse(body.thrown)
    }

    func testClickWithoutMovingIsAClick() {
        body.place(NSPoint(x: 800, y: Self.dockFloor))
        let p = NSPoint(x: f.midX, y: f.minY + 150)
        grab(at: p)
        move(2, 0, frames: 1)                                             // 3 pt'den az: sürükleme sayılmaz
        body.endDrag()
        XCTAssertEqual(host.cues, [.click(p)])
        XCTAssertFalse(state.dragging)
        XCTAssertEqual(f.minX, 800)
        body.endDrag()
        XCTAssertEqual(host.cues, [.click(p)], "bırakma bir kez sayılır")
    }

    func testCannotBeGrabbedWhileVisiting() {
        body.place(NSPoint(x: 800, y: Self.dockFloor))
        host.visiting = true
        grab(at: NSPoint(x: f.midX, y: f.minY + 150))
        move(20, 0, frames: 3)
        body.endDrag()
        XCTAssertEqual(host.cues, [])
        XCTAssertFalse(state.dragging)
    }

    func testHardShakingTellsTheHostEachWay() {
        body.place(NSPoint(x: 800, y: Self.dockFloor))
        grab(at: NSPoint(x: f.midX, y: f.minY + 150))
        move(30, 0, frames: 1)                                            // 1800 pt/sn → yumuşatılmış 900
        move(-30, 0, frames: 2)
        XCTAssertEqual(host.cues, [.grabbed, .shaken(1), .shaken(-1)])
    }

    // MARK: Asılı (ragdoll)

    func testHangingSettlesWithTheCentreOfMassBelowTheGrabPoint() {
        body.place(NSPoint(x: 800, y: Self.dockFloor))
        grab(at: NSPoint(x: f.minX + 150, y: f.minY + 180))               // kafasından, ortanın 30 pt sağından
        move(0, 5, frames: 1)
        XCTAssertTrue(state.dragging)
        XCTAssertEqual(body.hangW, 0, "kenardan tutulunca kendiliğinden döner, itilmez")
        let gp = state.grab!, size = f.size
        let com = CGPoint(x: size.width / 2, y: size.height - kFootPad - svgHeight(470))
        let expected = atan2(com.x - gp.x, com.y - gp.y) * 180 / .pi       // y aşağı: ağırlık merkezi tutulan noktanın altına gelir
        XCTAssertEqual(expected, -15.8, accuracy: 0.5)
        run(6)
        XCTAssertEqual(state.hang, expected, accuracy: 0.5)
        XCTAssertEqual(body.hangW, 0, accuracy: 0.01, "sürtünme salınımı söndürür")
        XCTAssertEqual(state.hangLimb, state.hang, accuracy: 0.5, "kollar gövdeye yetişir")
        XCTAssertTrue(state.airborne)
        XCTAssertTrue(host.cues.contains(.hanging))
    }

    func testGrabbedDeadCentreItIsNudgedOffBalance() {
        body.place(NSPoint(x: 800, y: Self.dockFloor))
        grab(at: NSPoint(x: f.midX, y: f.minY + 180))
        move(0, 5, frames: 1)
        XCTAssertEqual(abs(body.hangW), 0.6)
    }

    func testReleasedFromHangingItTumblesLandsAndStandsUp() {
        body.place(NSPoint(x: 800, y: Self.dockFloor))
        grab(at: NSPoint(x: f.minX + 150, y: f.minY + 180))
        move(0, 200, frames: 2)                                           // yukarı kaldırır
        run(3)
        let hang = state.hang
        body.endDrag()
        XCTAssertEqual(state.spin, hang, "asılı açısı taklaya geçer")
        XCTAssertNil(state.grab)
        XCTAssertFalse(state.bodyInFx)
        XCTAssertEqual(state.hang, 0)
        elapsed(until: { !state.airborne && state.spin == 0 })
        XCTAssertEqual(f.minY, Self.dockFloor)
        XCTAssertEqual(state.spin, 0, "yere inince doğrulur")
    }

    // MARK: Ekran kenarı, tavan

    func testBonkSquashesAndOnlyHardHitsAnnoyAndSpeak() {
        body.bonk(side: 1, speed: 80, at: .zero)
        XCTAssertEqual(host.cues, [], "80 pt/sn'ye kadar çarpma sayılmaz")
        body.bonk(side: 1, speed: 300, at: .zero)
        XCTAssertEqual(host.bonks, 1)
        XCTAssertEqual(host.anger, [])
        XCTAssertNil(host.flash)
        body.bonk(side: 1, speed: 1200, at: .zero)
        XCTAssertEqual(body.wallHits, 2)
        XCTAssertEqual(host.anger, [0.1])
        XCTAssertNotNil(host.flash)
        XCTAssertEqual(state.tilt, -28, accuracy: 0.001, "çarptığı yandan geriye eğilir")
        host.flash = nil
        t += 0.5
        body.bonk(side: -1, speed: 1200, at: .zero)
        XCTAssertNil(host.flash, "0,6 sn'de bir konuşur")
        t += 0.2
        body.bonk(side: 0, speed: 1200, at: .zero)
        XCTAssertNotNil(host.flash)
        XCTAssertEqual(host.anger, [0.1, 0.1, 0.1])
    }

    func testBouncesOffTheEdgeOfALoneScreen() {
        body.place(NSPoint(x: 1500, y: Self.dockFloor))
        step()
        body.thrown = true
        body.vx = 2000
        elapsed(until: { body.vx < 0 })
        XCTAssertEqual(host.bonks, 1)
        XCTAssertEqual(body.wallHits, 1)
        XCTAssertLessThanOrEqual(f.midX + 54, Self.dock.frame.maxX + 1, "gövde ekranın içinde kalır")
        XCTAssertGreaterThan(-body.vx, 400, "%55 hızla geri seker")
    }

    func testPassesIntoTheNeighbourScreenAndFallsToItsFloor() {
        makeBody([Self.dock, Self.right])
        body.place(NSPoint(x: 1500, y: Self.dockFloor))
        step()
        body.thrown = true
        body.vx = 2000
        elapsed(until: { !body.thrown })
        XCTAssertEqual(host.bonks, 0, "bitişik ekranın kenarı duvar değil")
        XCTAssertGreaterThan(f.midX, Self.right.frame.minX)
        XCTAssertEqual(body.currentScreen(for: f).frame, Self.right.frame)
        XCTAssertEqual(f.minY, Self.right.visible.minY - kFootPad, "alçak zemine düşer")
    }

    func testXLimitsOpenOnlyTowardsANeighbourAtFootHeight() {
        let fr = NSRect(x: 800, y: Self.dockFloor, width: 240, height: 230)
        var l = body.xLimits(Self.dock, fr)
        XCTAssertEqual(l.lo, -60)
        XCTAssertEqual(l.hi, 1920 - 240 + 60, "pencerenin 60 pt'si ekran dışına taşabilir")
        screens = [Self.dock, Self.right]
        l = body.xLimits(Self.dock, fr)
        XCTAssertEqual(l.lo, -60)
        XCTAssertEqual(l.hi, .greatestFiniteMagnitude)
        screens = [Self.dock, (CGRect(x: 1920, y: 500, width: 2560, height: 1440), CGRect(x: 1920, y: 500, width: 2560, height: 1415))]
        XCTAssertFalse(body.edgeOpen(Self.dock, 1, fr), "yandaki ekran ayak hizasında değilse kenar duvardır")
    }

    func testHeadBumpsTheMenuBar() {
        body.place(NSPoint(x: 800, y: Self.dock.visible.maxY - kFootPad - host.headHeight - 1))
        body.vy = 800
        step(); step()
        XCTAssertEqual(host.bonks, 1)
        XCTAssertLessThan(body.vy, 0, "aşağı seker")
        XCTAssertLessThanOrEqual(f.minY + kFootPad + host.headHeight, Self.dock.visible.maxY)
        XCTAssertEqual(host.anger, [0.1])
    }

    // MARK: Ekranlara yerleşme

    func testWindowStaysOnItsScreenWhileThePetCrossesTheBorder() {
        makeBody([Self.dock, Self.right])
        body.place(NSPoint(x: 1750, y: Self.dockFloor))                    // ortası sol ekranda, penceresi sağa taşıyor
        XCTAssertEqual(host.panelFrame.minX, 1920 - 240)
        XCTAssertEqual(state.slide, 70)
        XCTAssertEqual(f.minX, 1750, "karakter istenen yerde çizilir")
        body.place(NSPoint(x: 1850, y: Self.dockFloor))                    // ortası sağ ekranda
        XCTAssertEqual(host.panelFrame.minX, 1920)
        XCTAssertEqual(state.slide, -70)
        XCTAssertEqual(f.minX, 1850)
        body.place(NSPoint(x: -100, y: Self.dockFloor))                    // boşluğa taşmak serbest
        XCTAssertEqual(host.panelFrame.minX, -100)
        XCTAssertEqual(state.slide, 0)
    }

    func testScreenOfAPetOutsideAllScreensIsTheNearest() {
        makeBody([Self.dock, Self.right])
        XCTAssertEqual(body.currentScreen(for: NSRect(x: 5000, y: 300, width: 240, height: 230)).frame, Self.right.frame)
        XCTAssertEqual(body.currentScreen(for: NSRect(x: -900, y: 300, width: 240, height: 230)).frame, Self.dock.frame)
    }

    func testHomeIsTheScreenWithTheDock() {
        makeBody([Self.right, Self.dock])
        XCTAssertEqual(body.dockScreen().frame, Self.dock.frame)
        screens = [Self.right]
        body.mainScreen = { Self.dock }
        XCTAssertEqual(body.dockScreen().frame, Self.dock.frame, "Dock gizliyse ana ekran")
        body.mainScreen = { nil }
        XCTAssertEqual(body.dockScreen().frame, Self.right.frame)
    }

    // MARK: Yeri (petX)

    func testStartsAtTheSavedPlaceOnTheDockFloor() {
        makeBody([Self.right, Self.dock])
        body.placeAtStart()
        XCTAssertEqual(f.minX, Self.dock.frame.midX + 180, "kayıt yoksa Dock'lu ekranın ortasının sağı")
        XCTAssertEqual(f.minY, Self.dockFloor)
        defaults.set(300.0, forKey: "petX")
        body.placeAtStart()
        XCTAssertEqual(f.minX, 300)
        XCTAssertEqual(f.minY, Self.dockFloor)
    }

    func testSavesItsHomePlaceWhileVisiting() {
        body.place(NSPoint(x: 640, y: Self.dockFloor))
        body.saveX()
        XCTAssertEqual(savedX, 640)
        host.homeX = 555
        body.saveX()
        XCTAssertEqual(savedX, 555)
    }

    // MARK: Gezinme

    private func startWalking(facing: CGFloat) {
        if !body.walkMode { body.toggleWalk() }
        body.walkingNow = true
        body.nextSwitch = t + 100
        state.facing = facing
    }

    func testWalksAt32PointsASecondEvenWithWholePointWindowPositions() {
        body.place(NSPoint(x: 800, y: Self.dockFloor))
        step()
        startWalking(facing: 1)
        run(1)
        XCTAssertTrue(state.walking)
        XCTAssertEqual(f.minX - 800, 32, accuracy: 1, "kare başına ~0,5 pt'lik adımlar kaybolmaz")
        XCTAssertTrue(host.cues.contains { if case .step = $0 { return true } else { return false } }, "adım tozu")
    }

    func testTurnsAroundAtTheScreenEdge() {
        body.place(NSPoint(x: 1735, y: Self.dockFloor))
        step()
        startWalking(facing: 1)
        var farthest: CGFloat = 0
        for _ in 0..<60 { step(); farthest = max(farthest, f.minX) }
        XCTAssertEqual(farthest, 1740, "pencerenin en fazla 60 pt'si taşar")
        XCTAssertEqual(state.facing, -1)
        XCTAssertLessThan(f.minX, 1740 - 20, "geri döner")
    }

    func testStopsWalkingWhenBusy() {
        body.place(NSPoint(x: 800, y: Self.dockFloor))
        step()
        startWalking(facing: 1)
        host.walkBlocked = true
        step()
        XCTAssertFalse(state.walking)
        XCTAssertFalse(body.walkingNow)
        XCTAssertEqual(f.minX, 800)
    }

    func testWalkModeIsRememberedAndTurningItOffSavesThePlace() {
        body.place(NSPoint(x: 700, y: Self.dockFloor))
        XCTAssertFalse(body.walkMode, "varsayılan kapalı")
        body.toggleWalk()
        XCTAssertTrue(defaults.bool(forKey: "walkMode"))
        XCTAssertNil(savedX)
        XCTAssertTrue(PetBody(state: PetState(), defaults: defaults).walkMode, "açılışta hatırlanır")
        body.toggleWalk()
        XCTAssertFalse(defaults.bool(forKey: "walkMode"))
        XCTAssertEqual(savedX, 700)
    }

    func testHopsUpOntoAHigherFloorWhenWalkingOntoTheDockScreen() {
        let left: PetBody.Screen = (CGRect(x: -2560, y: 0, width: 2560, height: 1440), CGRect(x: -2560, y: 0, width: 2560, height: 1415))
        makeBody([left, Self.dock])
        body.place(NSPoint(x: -130, y: -kFootPad))                         // Dock'suz ekranın zemininde, sınırın 10 pt solunda
        step()
        startWalking(facing: 1)
        var hopped = false
        for _ in 0..<180 { step(); hopped = hopped || state.airborne }
        XCTAssertTrue(hopped, "zıplayarak çıkar")
        XCTAssertEqual(host.bonks, 0)
        XCTAssertEqual(body.currentScreen(for: f).frame, Self.dock.frame)
        XCTAssertEqual(f.minY, Self.dockFloor)
    }

    // MARK: Yaylar, takla

    func testSpringsAreClampedAndSettle() {
        body.place(NSPoint(x: 800, y: Self.dockFloor))
        body.brainV = -9000; body.headV = 9000; body.brainTiltV = 9000; body.sqV = 6
        step()
        XCTAssertEqual(state.brainDY, -70, "beyin en fazla 70 fırlar")
        XCTAssertEqual(state.headDY, 30)
        XCTAssertEqual(state.brainTilt, 25)
        run(4)
        for v in [state.squash, state.headDY, state.brainDY, state.brainTilt] { XCTAssertEqual(v, 0, accuracy: 0.05) }
    }

    func testSlapTwirlIsOneTurnIn055s() {
        body.place(NSPoint(x: 800, y: Self.dockFloor))
        step()
        body.twirlStart = t
        body.twirlDir = -1
        run(0.3)
        XCTAssertLessThan(state.spin, -90)
        XCTAssertGreaterThan(state.spin, -360)
        run(0.3)
        XCTAssertNil(body.twirlStart)
        XCTAssertEqual(state.spin, 0)
    }
}
