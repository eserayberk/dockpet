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
    private var host: Host!, game: BasketGame!, defaults: UserDefaults!
    private var t: CFTimeInterval = 1000
    private var mouse = CGPoint(x: 1500, y: 900)
    private var pet = NSRect(x: 280, y: 56, width: 240, height: 230)       // ayaklar Dock'un üstünde (80 − kFootPad)

    override func setUp() {
        gSize = 1
        host = Host()
        defaults = UserDefaults(suiteName: "BasketGameTests")
        game = BasketGame(clock: { [unowned self] in t }, defaults: defaults)
        game.host = host
        game.mouseLocation = { [unowned self] in mouse }
        game.start(near: pet)
    }

    override func tearDown() { UserDefaults().removePersistentDomain(forName: "BasketGameTests") }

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

    // MARK: Top sektirme

    /// Top sektirmeyi açar; top düşmeye başlayana kadar bekler
    private func startJuggle() {
        game.start(.juggle, near: pet)
        while game.ballV.dy >= 0 { run(1.0 / 60) }
    }

    func testStartingAnotherGameClosesTheOpenOne() {
        game.start(.juggle, near: pet)
        XCTAssertEqual(game.game, .juggle)
        XCTAssertTrue(host.cues.contains { if case .stopped = $0 { return true }; return false }, "basketbol kapandı")
        XCTAssertFalse(game.hitsHoop(game.hoop), "top sektirmede pota yok")
        let n = host.cues.count
        game.start(.juggle, near: pet)
        XCTAssertEqual(host.cues.count, n, "açık oyunu yeniden seçmek bir şey yapmaz")
    }

    func testKickSendsTheFallingBallUpAndCountsTheStreak() {
        startJuggle()
        XCTAssertTrue(game.press(at: game.ball))
        XCTAssertGreaterThan(game.ballV.dy, 900)
        XCTAssertEqual(game.streak, 1)
        XCTAssertTrue(host.cues.contains(.kick(at: game.ball, count: 1)))
    }

    func testRisingBallCannotBeKicked() {
        startJuggle()
        game.press(at: game.ball)
        run(0.05)
        XCTAssertTrue(game.press(at: game.ball), "tıklama topa denk geldi")
        XCTAssertEqual(game.streak, 1, "yükselen topa vurulmaz: zamanlama beceri")
    }

    func testHitOnTheLeftSendsTheBallRight() {
        startJuggle()
        game.press(at: CGPoint(x: game.ball.x - BasketGame.ballR * 0.8, y: game.ball.y))
        XCTAssertGreaterThan(game.ballV.dx, 250)
        run(1.2)
        game.press(at: CGPoint(x: game.ball.x + BasketGame.ballR * 0.8, y: game.ball.y))
        XCTAssertLessThan(game.ballV.dx, -200)
    }

    func testBallHittingTheFloorEndsTheStreakAndKeepsTheRecord() {
        startJuggle()
        game.press(at: game.ball)
        run(0.6)
        while game.ballV.dy >= 0 { run(1.0 / 60) }
        game.press(at: game.ball)
        XCTAssertEqual(game.streak, 2)
        run(3)
        XCTAssertEqual(game.streak, 0)
        XCTAssertEqual(game.best, 2)
        XCTAssertTrue(host.cues.contains(.miss(count: 2, best: 2, record: true)))
        XCTAssertEqual(BasketGame(defaults: defaults).best, 2, "rekor ayarda saklanır")
        game.press(at: game.ball)                                          // yerdeki topa vurulur, yeni seri başlar
        run(3)
        XCTAssertTrue(host.cues.contains(.miss(count: 1, best: 2, record: false)))
        XCTAssertEqual(game.best, 2)
    }

    func testLongerStreakMakesTheBallFallFaster() {
        startJuggle()
        game.press(at: game.ball)
        run(0.2)
        let slow = game.ballV.dy
        for _ in 0..<29 { while game.ballV.dy >= 0 { run(1.0 / 60) }; game.press(at: game.ball) }
        XCTAssertEqual(game.streak, 30)
        run(0.2)
        XCTAssertLessThan(game.ballV.dy, slow - 50, "30 vuruşta top daha hızlı yavaşlar ve düşer")
    }

    func testJuggleCloseButtonOnlyWhileTheBallRests() {
        startJuggle()
        mouse = game.ball
        run(0.3)
        XCTAssertEqual(game.closeShown, 0, "top havadayken düğme yok")
        run(3)
        mouse = game.closePoint
        run(0.3)
        XCTAssertEqual(game.closeShown, 1)
        XCTAssertTrue(game.press(at: game.closePoint))
        XCTAssertFalse(game.on)
    }

    // MARK: Balon patlatma

    private func startBalloons() {
        var i = 0                                                           // sırayla dönen değerler: balonlar ayrı yerlerde doğar
        game.random = { r in i += 1; return r.lowerBound + (r.upperBound - r.lowerBound) * [0.15, 0.85, 0.5, 0.3, 0.7][i % 5] }
        game.start(.balloons, near: pet)
        run(2)
    }

    func testBalloonsRiseFromTheDockAndLeaveFromTheTopWithoutCost() {
        startBalloons()
        XCTAssertFalse(game.balloons.isEmpty, "balonlar doğdu")
        XCTAssertTrue(game.balloons.allSatisfy { $0.vy > 0 })
        XCTAssertFalse(game.hitsBall(game.ball), "balon patlatmada top yok")
        run(16)
        XCTAssertEqual(game.score, 0, "kaçan balon puan götürmez, getirmez")
        XCTAssertTrue(game.balloons.allSatisfy { $0.y - $0.r * 1.2 < 975 }, "tepeden çıkan kaybolur")
        XCTAssertTrue(game.busy, "tur sürerken tam hız")
    }

    func testClickPopsTheBalloonUnderTheCursor() {
        startBalloons()
        let b = game.balloons[0]
        XCTAssertNotNil(game.balloonIndex(at: b.p))
        XCTAssertTrue(game.press(at: CGPoint(x: b.p.x + b.r * 0.5, y: b.p.y + b.r * 0.5)))
        XCTAssertEqual(game.score, b.points)
        XCTAssertEqual(host.cues.last, .pop(at: b.p, points: b.points, color: b.color))
        XCTAssertFalse(game.balloons.contains(b), "patlayan balon gitti")
    }

    func testClickBesideABalloonDoesNothing() {
        startBalloons()
        let b = game.balloons[0]
        XCTAssertFalse(game.press(at: CGPoint(x: b.p.x + b.r * 1.6, y: b.p.y)), "tıklama alttaki uygulamaya geçer")
        XCTAssertEqual(game.score, 0)
    }

    func testBalloonsGetFasterAsTheRoundGoesOn() {
        startBalloons()
        game.random = { ($0.lowerBound + $0.upperBound) / 2 }
        run(1.5)
        let early = game.balloons.last!.vy
        run(BasketGame.balloonRound - 6)
        let late = game.balloons.last!.vy
        XCTAssertGreaterThan(late, early * 1.4, "turun sonunda balonlar ~1,6× hızlı")
    }

    func testRoundEndsAfterSixtySecondsKeepsTheRecordAndRestartsFromTheBoard() {
        startBalloons()
        game.press(at: game.balloons[0].p)
        let score = game.score
        XCTAssertGreaterThan(score, 0)
        run(BasketGame.balloonRound)
        XCTAssertTrue(game.roundOver)
        XCTAssertEqual(game.balloonHUD?.over, true)
        XCTAssertTrue(host.cues.contains(.roundOver(score: score, best: score, record: true)))
        XCTAssertEqual(BasketGame(defaults: defaults).balloonBest, score, "rekor ayarda saklanır")
        let n = game.balloons.count
        run(3)
        XCTAssertLessThanOrEqual(game.balloons.count, n, "süre bitince yeni balon doğmaz")
        if let b = game.balloons.first { XCTAssertNil(game.balloonIndex(at: b.p), "süre bitince balon patlamaz") }
        let board = game.balloonHUD!.at
        XCTAssertTrue(game.press(at: board), "göstergeye tıklayınca yeni tur")
        XCTAssertFalse(game.roundOver)
        XCTAssertEqual(game.score, 0)
        XCTAssertEqual(game.timeLeft, BasketGame.balloonRound)
    }

    func testBalloonCloseButtonBesideTheBoard() {
        startBalloons()
        let close = game.closePoint
        XCTAssertEqual(close.y, game.balloonHUD!.at.y)
        mouse = close
        run(0.3)
        XCTAssertEqual(game.balloonHUD?.closeHover, true)
        XCTAssertTrue(game.press(at: close))
        XCTAssertFalse(game.on)
        XCTAssertTrue(game.balloons.isEmpty)
    }
}
