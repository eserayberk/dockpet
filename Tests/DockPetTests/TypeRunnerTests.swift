import XCTest
@testable import DockPet

/// Hızlı yazma: elle ilerleyen saat, sabit paragraf seçimi, geçici ayarlar, cue'ları kaydeden sahte ev sahibi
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
        runner.random = { _ in 0 }                                     // ilk paragraf: "Damlaya damlaya göl olur. …"
        runner.start(now: t)
    }

    override func tearDown() { UserDefaults().removePersistentDomain(forName: "TypeRunnerTests") }

    private func run(_ seconds: Double) {
        for _ in 0..<Int((seconds * 60).rounded()) { t += 1.0 / 60; runner.update(now: t, dt: 1.0 / 60) }
    }

    /// Metinde sıradaki `n` harfi yazar
    private func typeNext(_ n: Int) { runner.type(String(runner.text[runner.pos..<(runner.pos + n)]), now: t) }

    func testTextIsARealSentenceAndEveryCharacterCounts() {
        XCTAssertEqual(host.cues, [.started])
        XCTAssertTrue(String(runner.text).hasPrefix("Damlaya damlaya göl olur."))
        runner.type("damlaya", now: t)
        XCTAssertEqual(runner.pos, 7, "büyük/küçük harf fark etmez")
        XCTAssertEqual(runner.done, 0)
        runner.type(" ", now: t)
        XCTAssertEqual(runner.done, 1, "boşluk kelimeyi bitirir")
        XCTAssertEqual(host.cues.last, .word(done: 1))
        runner.type("damlaya göl olur.", now: t)
        XCTAssertEqual(runner.pos, 25, "noktalama da yazılır")
    }

    func testWrongLetterIsRejectedAndFlagged() {
        runner.type("x", now: t + 1)
        XCTAssertEqual(runner.pos, 0, "yanlış harf imleci ilerletmez")
        XCTAssertEqual(runner.wrongAt, t + 1)
        XCTAssertEqual(host.cues.last, .wrong)
        runner.type("Dam", now: t + 2)
        XCTAssertEqual(runner.pos, 3)
    }

    func testTurkishCapitalsAndApostrophes() {
        XCTAssertTrue(TypeRunner.same("I", "ı"))
        XCTAssertTrue(TypeRunner.same("İ", "i"))
        XCTAssertFalse(TypeRunner.same("I", "i"), "Türkçede I'nın küçüğü ı")
        XCTAssertTrue(TypeRunner.same("’", "'"))
    }

    func testPacerCatchesAnIdleTypistAndTheBestTimeIsKept() {
        run(30)
        XCTAssertTrue(runner.over, "hiç yazılmazsa takipçi yetişir")
        guard case .over(let time, let words, let best, let record) = host.cues.last else { return XCTFail("oyun bitti") }
        XCTAssertEqual(time, runner.elapsed)
        XCTAssertEqual(time, TypeRunner.headStart / 1.4, accuracy: 0.6, "başta ~7 sn yetişme payı")
        XCTAssertEqual(words, 0)
        XCTAssertTrue(record)
        XCTAssertEqual(best, time)
        XCTAssertEqual(TypeRunner(defaults: defaults).best, time, "en iyi süre ayarda saklanır")
        let e = runner.elapsed
        run(2)
        XCTAssertEqual(runner.elapsed, e, "bitince süre durur")
        typeNext(3)
        XCTAssertEqual(runner.pos, 0, "bitince yazı sayılmaz")
        runner.start(now: t)
        XCTAssertFalse(runner.over)
        XCTAssertEqual(runner.elapsed, 0)
        XCTAssertEqual(runner.pacer, -TypeRunner.headStart)
    }

    func testTypingAheadOfThePacerKeepsYouAliveWhileItSpeedsUp() {
        let slow = runner.cps
        for _ in 0..<(60 * 60) {                                       // 60 sn, takipçinin hep 6 harf önünde
            run(1.0 / 60)
            if Double(runner.pos) - runner.pacer < 6 { typeNext(1) }
        }
        XCTAssertFalse(runner.over)
        XCTAssertGreaterThan(runner.cps, slow * 2, "takipçi sürekli hızlanır")
        XCTAssertGreaterThan(runner.wpm, 20)
        XCTAssertGreaterThan(runner.text.count - runner.pos, 60, "metin bitmeden yeni paragraf eklenir")
        XCTAssertGreaterThan(runner.done, 20)
    }

    func testDangerRisesAsThePacerGetsClose() {
        typeNext(20)
        XCTAssertEqual(runner.danger, 0, "takipçi uzakta")
        run(15)                                                        // takipçi ~14,4'te, imleç 20'de
        XCTAssertGreaterThan(runner.danger, 0.5, "yaklaşınca tehlike artar")
    }

    func testWrapKeepsWordsWholeAndCoversTheText() {
        let text = Array(TypeRunner.passages[5])
        let lines = typingWrap(text, cols: 30)
        XCTAssertEqual(lines.first?.lowerBound, 0)
        XCTAssertEqual(lines.last?.upperBound, text.count)
        for (a, b) in zip(lines, lines.dropFirst()) { XCTAssertEqual(a.upperBound, b.lowerBound, "satırlar bitişik") }
        for l in lines {
            XCTAssertLessThanOrEqual(l.count, 31)
            XCTAssertTrue(l.upperBound == text.count || text[l.upperBound - 1] == " ", "satır kelime sonunda biter")
        }
    }

    func testStopFreezesTheGame() {
        runner.stop()
        run(20)
        XCTAssertFalse(runner.over, "kart kapandı: oyun sayılmaz")
        XCTAssertFalse(runner.busy)
    }
}
