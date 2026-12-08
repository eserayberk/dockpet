import XCTest
@testable import DockPet

/// Basketbol: sahte saat ve fare, sahte ekran (Dock 80 pt), görsel etkileri kaydeden sahte ev sahibi
final class BasketGameTests: XCTestCase {
    private final class Host: BasketHost {
        var falling = false, freed = false, holds = 0, cues: [BasketCue] = []
        func basketScreen(for p: CGPoint) -> (frame: CGRect, visible: CGRect) {
            (CGRect(x: 0, y: 0, width: 1600, height: 1000), CGRect(x: 0, y: 80, width: 1600, height: 895))
        }
        var petFalling: Bool { falling }
        var petFreed: Bool { freed }
        func basketHoldsPet() { holds += 1 }
        func basketCue(_ c: BasketCue, now: CFTimeInterval) { cues.append(c) }
    }
    private var host: Host!, game: BasketGame!
    private var t: CFTimeInterval = 1000
    private var mouse = CGPoint(x: 1500, y: 900)
    private var pet = NSRect(x: 280, y: 56, width: 240, height: 230)       // ayaklar Dock'un üstünde (80 − kFootPad)

    override func setUp() {
        gSize = 1
        host = Host()
        game = BasketGame(clock: { [unowned self] in t })
        game.host = host
        game.mouseLocation = { [unowned self] in mouse }
        game.start(near: pet)
    }

    private func run(_ seconds: Double) {
        for _ in 0..<Int((seconds * 60).rounded()) { t += 1.0 / 60; game.update(now: t, dt: 1.0 / 60, f: &pet) }
    }

    /// Topu tutup `p`'ye taşır ve hareketsiz bırakır: dümdüz düşer
    private func drop(at p: CGPoint) {
        XCTAssertTrue(game.press(at: game.ball))
        game.drag(to: p)
        t += 0.2
        game.release(at: p)
    }

    private var scores: Int { host.cues.filter { if case .score = $0 { return true }; return false }.count }

    func testStartsHoopAndBallOnTheWideSide() {
        XCTAssertTrue(game.on)
        XCTAssertEqual(host.cues.first, .started)
        XCTAssertGreaterThan(game.hoop.x, pet.midX, "karakter ekranın solunda: pota sağda")
        XCTAssertEqual(game.score, 0)
    }

    func testBallDroppedThroughTheRimScoresAndKeepsFalling() {
        run(2)
        drop(at: CGPoint(x: game.hoop.x, y: game.hoop.y + 200))
        run(2)
        XCTAssertEqual(game.score, 1)
        XCTAssertEqual(scores, 1)
        XCTAssertLessThan(game.ball.y, game.hoop.y - BasketGame.netDepth, "top fileden geçip aşağı düştü")
    }

    func testBallHittingTheRimEdgeBouncesOffWithoutScoring() {
        run(2)
        drop(at: CGPoint(x: game.hoop.x + BasketGame.rimR + 6, y: game.hoop.y + 200))
        run(2)
        XCTAssertEqual(game.score, 0)
        XCTAssertTrue(host.cues.contains { if case .rim = $0 { return true }; return false })
    }

    func testBallBouncesLowAndSettlesQuickly() {
        run(2)
        let floor = 80 + BasketGame.ballR, h: CGFloat = 300
        drop(at: CGPoint(x: game.hoop.x - 400, y: floor + h))
        var bounced = false, apex: CGFloat = 0
        for _ in 0..<120 {
            let vy = game.ballV.dy
            run(1.0 / 60)
            if vy < 0 && game.ballV.dy >= 0 { bounced = true }
            if bounced { apex = max(apex, game.ball.y - floor) }
        }
        XCTAssertTrue(bounced)
        XCTAssertLessThan(apex, h * 0.25, "ağır top: ilk sekişte düştüğü yüksekliğin dörtte birini geçmez")
        XCTAssertEqual(game.ballV, .zero, "2 sn'de durur")
    }

    func testBallKeepsFlyingWhileTheHoopIsDragged() {
        run(2)
        drop(at: CGPoint(x: game.hoop.x - 400, y: game.hoop.y + 200))
        run(0.1)
        let y = game.ball.y
        let grip = CGPoint(x: game.hoop.x, y: game.hoop.y + 40)
        XCTAssertTrue(game.press(at: grip))
        game.drag(to: CGPoint(x: grip.x + 100, y: grip.y))
        run(0.2)
        XCTAssertLessThan(game.ball.y, y - 20, "pota tutulurken top düşmeye devam eder")
        game.release(at: CGPoint(x: grip.x + 100, y: grip.y))
    }

    func testCounterWrapsFrom99To00() {
        for _ in 0..<100 {
            run(1.5)
            drop(at: CGPoint(x: game.hoop.x, y: game.hoop.y + 120))
        }
        run(1.5)
        XCTAssertEqual(scores, 100)
        XCTAssertEqual(game.score, 0, "99'dan sonra 00")
    }

    func testThrownPetFallingThroughTheHoopGetsStuckUntilGrabbed() {
        let hoop = game.hoop
        pet.origin = NSPoint(x: hoop.x - pet.width / 2, y: hoop.y + 40)
        host.falling = true
        for _ in 0..<40 {
            pet.origin.y -= 8
            t += 1.0 / 60
            game.update(now: t, dt: 1.0 / 60, f: &pet)
        }
        XCTAssertTrue(game.petStuck)
        XCTAssertTrue(host.cues.contains(.petStuck(at: hoop)))
        let chest = pet.minY + kFootPad + svgHeight(BasketGame.chestY)
        XCTAssertEqual(chest, hoop.y - 4, accuracy: 0.01, "göğsü çemberde, gövdesi filede")
        XCTAssertEqual(pet.midX, hoop.x, accuracy: 0.01)
        let holds = host.holds
        run(1)
        XCTAssertEqual(pet.minY + kFootPad + svgHeight(BasketGame.chestY), hoop.y - 4, accuracy: 0.01, "düşmez")
        XCTAssertGreaterThan(host.holds, holds)
        host.freed = true                                                  // kullanıcı tutup çekti
        run(0.1)
        XCTAssertFalse(game.petStuck)
    }

    func testPetFallingBesideTheHoopIsNotCaught() {
        pet.origin = NSPoint(x: game.hoop.x + 80 - pet.width / 2, y: game.hoop.y + 40)
        host.falling = true
        for _ in 0..<40 { pet.origin.y -= 8; t += 1.0 / 60; game.update(now: t, dt: 1.0 / 60, f: &pet) }
        XCTAssertFalse(game.petStuck)
    }

    func testDraggingTheHoopCarriesTheStuckPet() {
        testThrownPetFallingThroughTheHoopGetsStuckUntilGrabbed()
        host.freed = false
        let hoop = game.hoop
        pet.origin = NSPoint(x: hoop.x - pet.width / 2, y: hoop.y + 40)
        for _ in 0..<40 { pet.origin.y -= 8; t += 1.0 / 60; game.update(now: t, dt: 1.0 / 60, f: &pet) }
        XCTAssertTrue(game.petStuck)
        let grip = CGPoint(x: hoop.x, y: hoop.y + 40)                   // panodan tutar
        XCTAssertTrue(game.press(at: grip))
        game.drag(to: CGPoint(x: grip.x - 200, y: grip.y + 50))
        game.release(at: CGPoint(x: grip.x - 200, y: grip.y + 50))
        run(0.1)
        XCTAssertEqual(game.hoop.x, hoop.x - 200, accuracy: 0.01)
        XCTAssertEqual(pet.midX, game.hoop.x, accuracy: 0.01, "karakter filede potayla gider")
    }

    func testCloseButtonAppearsNearTheHoopAndEndsTheGame() {
        let closeP = CGPoint(x: game.hoop.x + BasketGame.close.x, y: game.hoop.y + BasketGame.close.y)
        run(0.5)
        XCTAssertEqual(game.closeShown, 0, "fare uzakta: düğme yok")
        XCTAssertFalse(game.hitsClose(closeP))
        mouse = closeP
        run(0.3)
        XCTAssertEqual(game.closeShown, 1)
        XCTAssertTrue(game.press(at: closeP))
        XCTAssertFalse(game.on)
        XCTAssertFalse(game.hitsBall(game.ball))
        XCTAssertTrue(host.cues.contains { if case .stopped = $0 { return true }; return false })
    }

    func testClosingDropsTheStuckPet() {
        testThrownPetFallingThroughTheHoopGetsStuckUntilGrabbed()
        host.freed = false
        let hoop = game.hoop
        pet.origin = NSPoint(x: hoop.x - pet.width / 2, y: hoop.y + 40)
        for _ in 0..<40 { pet.origin.y -= 8; t += 1.0 / 60; game.update(now: t, dt: 1.0 / 60, f: &pet) }
        XCTAssertTrue(game.petStuck)
        game.stop()
        XCTAssertFalse(game.petStuck)
        let y = pet.minY
        run(0.2)
        XCTAssertEqual(pet.minY, y, "oyun kapalı: karakterin yerine dokunmaz (fizik düşürür)")
    }

    func testIdleGameDoesNotAskForFullFrameRate() {
        run(4)
        XCTAssertFalse(game.busy, "top yerde durdu, fare uzakta")
        XCTAssertTrue(game.press(at: game.ball))
        XCTAssertTrue(game.busy)
    }
}
