import XCTest
@testable import DockPet

/// Bomba oyunu: sahte saat, görsel etkileri sayan sahte ev sahibi
final class BombGameTests: XCTestCase {
    private final class Host: BombHost {
        var caught: [CFTimeInterval] = [], exploded: [(side: CGFloat, now: CFTimeInterval)] = []
        var ticks = 0, hops = 0, counts: [Int] = [], held: (lift: CGFloat, fuse: CGFloat, side: CGFloat)?
        func bombCaught(now: CFTimeInterval) { caught.append(now) }
        func bombTick(_ held: (lift: CGFloat, fuse: CGFloat, side: CGFloat), u: CGFloat, hop: Bool, count: Int?, now: CFTimeInterval) {
            ticks += 1
            if hop { hops += 1 }
            if let c = count { counts.append(c) }
            self.held = held
        }
        func bombExploded(side: CGFloat, now: CFTimeInterval) { exploded.append((side, now)) }
    }
    private var host: Host!, game: BombGame!
    private var t: CFTimeInterval = 1000
    private let dt = 1.0 / 60

    override func setUp() {
        host = Host()
        game = BombGame()
        game.host = host
        game.clock = { [unowned self] in t }
    }

    /// 60 fps ile oynat
    private func run(_ seconds: Double) {
        for _ in 0..<Int((seconds * 60).rounded()) { t += dt; game.update(now: t, dt: CGFloat(dt)) }
    }

    func testCatchingStartsTheFuseInThatHand() {
        XCTAssertFalse(game.holding)
        game.catchBomb(side: -1)
        XCTAssertTrue(game.holding)
        XCTAssertEqual(game.until, 1000 + kBombTime)
        XCTAssertEqual(game.side, -1)
        XCTAssertEqual(host.caught, [1000])
        run(0.1)
        XCTAssertEqual(host.held?.side, -1, "bomba yakalandığı elde sekiyor")
        XCTAssertEqual(host.held?.fuse ?? 0, 0.99, accuracy: 0.001)
    }

    func testExplodesExactlyAfterBombTime() {
        game.catchBomb(side: 1)
        game.update(now: 1000 + kBombTime - 0.01, dt: CGFloat(dt))
        XCTAssertTrue(host.exploded.isEmpty, "süre dolmadan patlamaz")
        XCTAssertTrue(game.holding)
        game.update(now: 1000 + kBombTime, dt: CGFloat(dt))
        XCTAssertEqual(host.exploded.count, 1)
        XCTAssertEqual(host.exploded.first?.side, 1)
        XCTAssertEqual(host.exploded.first?.now, 1000 + kBombTime)
    }

    func testExplosionFiresOnceAndLeavesNoBomb() {
        game.catchBomb(side: 1)
        run(kBombTime + 2)
        XCTAssertEqual(host.exploded.count, 1)
        XCTAssertFalse(game.holding, "patlayınca elde bomba kalmaz: uyuyabilir, yürüyebilir, ziyarete gidebilir")
        XCTAssertNil(game.until)
        let ticks = host.ticks
        run(5)
        XCTAssertEqual(host.ticks, ticks, "patlamadan sonra avuçta sekmez")
        XCTAssertEqual(host.exploded.count, 1)
    }

    func testPassingItOnBeforeTheFuseEndsDefusesIt() {
        game.catchBomb(side: 1)
        run(kBombTime / 2)
        game.pass()
        XCTAssertFalse(game.holding)
        let ticks = host.ticks
        run(kBombTime)
        XCTAssertTrue(host.exploded.isEmpty, "başkasına atılan bomba bu elde patlamaz")
        XCTAssertEqual(host.ticks, ticks)
    }

    func testCountsDownTheLastThreeSecondsOnce() {
        game.catchBomb(side: 1)
        run(kBombTime - 3.5)
        XCTAssertEqual(host.counts, [])
        run(4)
        XCTAssertEqual(host.counts, [3, 2, 1])
    }

    func testBouncesFasterAsTheFuseBurns() {
        game.catchBomb(side: 1)
        run(3)
        let early = host.hops
        run(kBombTime - 6)
        let before = host.hops
        run(3 - 0.05)
        XCTAssertLessThan(early, host.hops - before, "son saniyelerde daha sık seker")
        XCTAssertLessThan(host.held?.fuse ?? 1, 0.01, "fitil bitmek üzere")
        XCTAssertGreaterThanOrEqual(host.held?.lift ?? -1, 0)
    }
}
