import XCTest
@testable import DockPet

/// Hızlı yazma: elle ilerleyen saat, sabit kelime seçimi, geçici ayarlar, cue'ları kaydeden sahte ev sahibi
final class TypeRunnerTests: XCTestCase {
    private final class Host: TypeRunnerHost {
        var cues: [TypeRunnerCue] = []
        func runnerCue(_ c: TypeRunnerCue, now: CFTimeInterval) { cues.append(c) }
    }
    private var host: Host!, runner: TypeRunner!, defaults: UserDefaults!
    private var t: CFTimeInterval = 1000

    override func setUp() {
        host = Host()
        defaults = UserDefaults(suiteName: "TypeRunnerTests")
        runner = TypeRunner(defaults: defaults)
        runner.host = host
        runner.random = { _ in 0 }                                     // havuzun ilk kelimesi
        runner.start(now: t)
    }

    override func tearDown() { UserDefaults().removePersistentDomain(forName: "TypeRunnerTests") }

    private func run(_ seconds: Double) {
        for _ in 0..<Int((seconds * 60).rounded()) { t += 1.0 / 60; runner.update(now: t, dt: 1.0 / 60) }
    }

    private var front: String { runner.queue.first!.text }

    /// Öndeki kelime yolun `x`'ine gelene kadar oynat (kuyruk boşsa yeni kelime doğana kadar)
    private func wait(until x: CGFloat) {
        while runner.queue.first.map({ $0.x > x }) ?? true { run(1.0 / 60) }
    }

    func testTypingTheFrontWordCompletesItAndMovesOn() {
        XCTAssertEqual(host.cues, [.started])
        let w = front
        runner.type(String(w.dropLast()), now: t)
        XCTAssertEqual(runner.typed, w.count - 1)
        runner.type(String(w.last!), now: t)
        XCTAssertEqual(runner.done, 1)
        XCTAssertEqual(runner.typed, 0)
        XCTAssertEqual(host.cues.last, .word(done: 1))
    }

    func testWrongLetterIsRejectedAndFlagged() {
        let w = front
        runner.type("x", now: t + 1)
        XCTAssertEqual(runner.typed, 0, "yanlış harf kelimeyi ilerletmez")
        XCTAssertEqual(runner.wrongAt, t + 1)
        XCTAssertEqual(host.cues.last, .wrong)
        runner.type(w, now: t + 2)
        XCTAssertEqual(runner.done, 1, "sonra doğru yazılınca kelime tamamlanır")
    }

    func testTurkishCapitalsCount() {
        let pool = TypeRunner.words.filter { $0.count <= 5 }                // başta en çok 5 harf
        runner.random = { _ in pool.firstIndex(of: "ırmak")! }
        runner.start(now: t)
        runner.type("IRMAK", now: t)
        XCTAssertEqual(runner.done, 1, "Türkçe büyük I küçük ı sayılır")
    }

    func testWordReachingTheRunnerEndsTheGameAndKeepsTheBestTime() {
        run(30)
        XCTAssertTrue(runner.over, "hiç yazılmazsa ilk kelime yetişir")
        guard case .over(let time, let words, let best, let record) = host.cues.last else { return XCTFail("oyun bitti") }
        XCTAssertEqual(time, runner.elapsed)
        XCTAssertLessThan(time, 7, "ilk kelime ~6,5 sn'de yetişir")
        XCTAssertEqual(words, 0)
        XCTAssertTrue(record)
        XCTAssertEqual(best, time)
        XCTAssertEqual(TypeRunner(defaults: defaults).best, time, "en iyi süre ayarda saklanır")
        let e = runner.elapsed
        run(2)
        XCTAssertEqual(runner.elapsed, e, "bitince süre durur")
        runner.type(front, now: t)
        XCTAssertEqual(runner.done, 0, "bitince yazı sayılmaz")
        runner.start(now: t)
        XCTAssertFalse(runner.over)
        XCTAssertEqual(runner.elapsed, 0)
    }

    func testTypingInTimeKeepsTheRunnerAliveAndTheTempoRises() {
        let slow = runner.speed
        for _ in 0..<40 {                                              // her kelimeyi yarısına gelince yaz
            wait(until: 0.5)
            runner.type(front, now: t)
        }
        XCTAssertFalse(runner.over)
        XCTAssertEqual(runner.done, 40)
        XCTAssertGreaterThan(runner.speed, slow * 1.3, "tempo sürekli artar")
    }

    func testWordsGetLongerOverTime() {
        runner.random = { $0 - 1 }                                     // havuzun en sonu: izin verilen en uzun kelimelerden
        runner.start(now: t)
        XCTAssertLessThanOrEqual(front.count, 5, "başta en çok 5 harf")
        var longest = 0
        for _ in 0..<200 {
            wait(until: 0.6)
            longest = max(longest, front.count)
            runner.type(front, now: t)
        }
        XCTAssertFalse(runner.over)
        XCTAssertGreaterThan(longest, 7, "zamanla uzun kelimeler gelir")
    }

    func testStopFreezesTheGame() {
        runner.stop()
        run(20)
        XCTAssertFalse(runner.over, "kart kapandı: oyun sayılmaz")
        XCTAssertFalse(runner.busy)
    }
}
