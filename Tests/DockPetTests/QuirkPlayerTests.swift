import XCTest
@testable import DockPet

/// Boşta tuhaflıklar: sahte saat ve zamanlama, gerçek karakter tabloları (Erpiliç'in yalnız ziyarette oynayanları dahil),
/// meşguliyeti ve görsel etkileri kaydeden sahte ev sahibi, gerçek can sıkıntısı (MoodEngine, ev sahibisiz)
final class QuirkPlayerTests: XCTestCase {
    private final class Host: QuirkHost {
        var character: CharKind = .bidik
        var dragging = false, panelOpen = false, idleFree = true
        var cues: [QuirkCue] = []
        var onStep: ((PetAct, CGFloat) -> Void)?
        func quirkCue(_ c: QuirkCue, now: CFTimeInterval) {
            cues.append(c)
            if case .step(let a, let p, _) = c { onStep?(a, p) }
        }
        var started: [PetAct] { cues.compactMap { if case .start(let a) = $0 { return a } else { return nil } } }
        var steps: [CGFloat] { cues.compactMap { if case .step(_, let p, _) = $0 { return p } else { return nil } } }
    }
    private var suite: String!, defaults: UserDefaults!, host: Host!, mood: MoodEngine!, quirks: QuirkPlayer!
    private var t: CFTimeInterval = 1000, ranges: [ClosedRange<Double>] = []
    private var pick: (ClosedRange<Double>) -> Double = { $0.lowerBound }
    private let erpilicVisitOnly: [PetAct] = [.eggGun, .flyKick]

    override func setUp() {
        suite = "dockpet.test.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        host = Host()
        mood = MoodEngine(defaults: defaults, clock: { [unowned self] in t })
        quirks = QuirkPlayer(mood: mood, clock: { [unowned self] in t }, random: { [unowned self] r in ranges.append(r); return pick(r) })
        quirks.host = host
    }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    /// 10 kare/sn
    private func step() { t += 0.1; quirks.update(now: t, dt: 0.1) }
    private func run(_ seconds: Double) { for _ in 0..<Int((seconds * 10).rounded()) { step() } }
    /// Koşul sağlanana kadar oynatır; geçen süre
    private func elapsed(until cond: () -> Bool, limit: Double = 1000) -> Double {
        let t0 = t
        while !cond() && t - t0 < limit { step() }
        return t - t0
    }

    func testAutoStartsAfter35To70sThenEvery50To110s() {
        XCTAssertEqual(ranges, [35...70], "ilki 35–70 sn")
        XCTAssertEqual(elapsed(until: { quirks.act != nil }), 35, accuracy: 0.11)
        XCTAssertEqual(ranges.last, 50...110, "sonraki 50–110 sn")
        XCTAssertFalse(quirks.manual)
        pick = { $0.upperBound }
        var t0 = t
        _ = elapsed(until: { quirks.act == nil })
        _ = elapsed(until: { quirks.act != nil })
        XCTAssertEqual(t - t0, 50, accuracy: 0.11, "en erken: başlangıçtan 50 sn sonra")
        t0 = t
        _ = elapsed(until: { quirks.act == nil })
        _ = elapsed(until: { quirks.act != nil })
        XCTAssertEqual(t - t0, 110, accuracy: 0.11, "en geç 110 sn")
        XCTAssertEqual(host.started.count, 3)
    }

    func testNoAutoStartWhenBusyOrMoodOffThenWaits12s() {
        host.idleFree = false
        run(300)
        XCTAssertNil(quirks.act, "meşgulken başlamaz")
        host.idleFree = true
        XCTAssertEqual(elapsed(until: { quirks.act != nil }), 12, accuracy: 0.11, "boşalınca 12 sn bekler")
        quirks.end()
        mood.on = false
        run(300)
        XCTAssertEqual(host.started.count, 1, "can sıkıntısı kapalıyken başlamaz")
        mood.on = true
        XCTAssertEqual(elapsed(until: { quirks.act != nil }), 12, accuracy: 0.11)
    }

    func testAutoPlaysOnlyTheCurrentCharactersIdleQuirks() {
        for k in CharKind.allCases {
            host.character = k
            host.cues = []
            for _ in 0..<(k == .bidik ? 200 : 20) {
                _ = elapsed(until: { quirks.act != nil })
                quirks.end()
            }
            let own = Set(PetAct.forChar(k))
            XCTAssertTrue(Set(host.started).isSubset(of: own), "\(k): yalnız kendi boşta tuhaflıkları")
            XCTAssertTrue(host.started.allSatisfy { $0.owner == k }, "\(k)")
            if k == .bidik {
                XCTAssertEqual(Set(host.started), own, "Erpiliç'in dört tuhaflığı da çıkar")
                XCTAssertFalse(host.started.contains { erpilicVisitOnly.contains($0) }, "yumurta tabancası / uçan tekme yalnız ziyarette")
            }
        }
    }

    func testVisitOnlyAndOtherCharactersQuirksAreCutAtOnce() {
        for a in erpilicVisitOnly + [PetAct.forChar(.zombie)[0]] {
            quirks.start(a)                         // test kancası: DockPet --mood eggGun
            XCTAssertEqual(quirks.act, a)
            step()
            XCTAssertNil(quirks.act, "\(a.rawValue): Erpiliç'in boşta tuhaflığı değil")
            XCTAssertEqual(host.cues.last, .end)
        }
        let own = PetAct.forChar(.bidik)[0]
        quirks.start(own)
        host.character = .fox
        step()
        XCTAssertNil(quirks.act, "karakter değişince yarıda kalır")
    }

    func testCutShortByDragSleepAndPanelUnlessManual() {
        let a = PetAct.layEgg
        quirks.start(a); step()
        host.dragging = true; step()
        XCTAssertNil(quirks.act, "sürüklenince")
        host.dragging = false

        quirks.start(a); step()
        mood.fallAsleep(away: false); step()
        XCTAssertNil(quirks.act, "uyuyunca")
        quirks.start(a)
        XCTAssertNil(quirks.act, "uyurken başlamaz")
        quirks.startManual(a)
        XCTAssertNil(quirks.act, "kısayolla da (kısayol önce uyandırır)")
        let n = host.started.count
        run(300)
        XCTAssertEqual(host.started.count, n, "uyurken kendiliğinden de başlamaz")
        mood.wake(startle: false)

        quirks.start(a); step()
        host.panelOpen = true; step()
        XCTAssertNil(quirks.act, "kendiliğinden başlayan panel açılınca yarıda kalır")

        XCTAssertTrue(quirks.startManual(a))
        XCTAssertTrue(quirks.manual)
        let t0 = t
        _ = elapsed(until: { quirks.act == nil })
        XCTAssertEqual(t - t0, a.duration, accuracy: 0.11, "elle başlatılan panel açıkken sonuna kadar sürer")
        XCTAssertFalse(quirks.manual, "bitince elle bayrağı iner")
        quirks.start(a); step()
        XCTAssertNil(quirks.act, "sonraki kendiliğinden olan yine panelle kesilir")
    }

    func testProgressRunsToOneThenEnds() {
        let a = PetAct.pushUps
        quirks.start(a)
        XCTAssertEqual(host.cues, [.start(a)])
        var lookAtEntry: [CGPoint?] = []
        host.onStep = { [unowned self] _, _ in
            lookAtEntry.append(quirks.look)
            quirks.look = CGPoint(x: 0, y: 1); quirks.mouth = 1.2      // tick'in bu karedeki bakışı ve ağzı
        }
        let t0 = t
        _ = elapsed(until: { quirks.act == nil })
        let ps = host.steps
        XCTAssertEqual(t - t0, a.duration, accuracy: 0.11, "süresi kadar")
        XCTAssertEqual(Double(ps.count), a.duration * 10 - 1, accuracy: 1, "her kare bir adım")
        XCTAssertEqual(ps.first ?? 0, CGFloat(0.1 / a.duration), accuracy: 0.001)
        XCTAssertEqual(zip(ps, ps.dropFirst()).filter { $0 >= $1 }.count, 0, "p artar")
        XCTAssertLessThan(ps.last ?? 1, 1)
        XCTAssertEqual(host.cues.last, .end, "p >= 1 olunca biter")
        XCTAssertTrue(lookAtEntry.allSatisfy { $0 == nil }, "bakış her karede silinir")
        XCTAssertNil(quirks.look); XCTAssertNil(quirks.mouth)
    }

    func testOnceFiresEachThresholdOncePerRunAndResetsOnNewRun() {
        var fired: [Int] = []
        host.onStep = { [unowned self] _, p in
            if quirks.once(0, p > 0.5) { fired.append(0) }
            if quirks.once(1, true) { fired.append(1) }
            if quirks.once(2, false) { fired.append(2) }
        }
        quirks.start(.groundPeck)
        _ = elapsed(until: { quirks.act == nil })
        XCTAssertEqual(fired, [1, 0], "her eşik bir kez, sırası gelince")
        XCTAssertFalse(quirks.once(1, true), "biten çalışmanın eşikleri yeni başlangıca kadar dolu")
        quirks.start(.groundPeck)
        _ = elapsed(until: { quirks.act == nil })
        XCTAssertEqual(fired, [1, 0, 1, 0], "yeni başlangıçta sıfırlanır")
        quirks.start(.groundPeck); run(1)
        XCTAssertTrue(quirks.startManual(.groundPeck), "elle yeniden başlatınca da")
        run(3)
        XCTAssertEqual(fired, [1, 0, 1, 0, 1, 1, 0])
    }

    func testManualStartRestartsAndPushesTheNextAutoOne() {
        run(30)                                     // kendiliğinden olan 35 sn'de
        quirks.start(.layEgg); run(1)
        let t0 = t
        XCTAssertTrue(quirks.startManual(.flapPanic))
        XCTAssertEqual(quirks.act, .flapPanic, "süreni keser, bunu başlatır")
        XCTAssertEqual(Array(host.cues.suffix(2)), [.end, .start(.flapPanic)])
        XCTAssertEqual(ranges.last, 50...110)
        XCTAssertEqual(quirks.next, t0 + 50)
        _ = elapsed(until: { quirks.act == nil })
        XCTAssertFalse(quirks.manual)
        _ = elapsed(until: { quirks.act != nil })
        XCTAssertEqual(t - t0, 50, accuracy: 0.11, "bir sonraki kendiliğinden olan elle başlatmadan 50 sn sonra (35. sn'de değil)")
    }

    func testManualStartRejectsOtherCharactersAndVisitOnlyQuirks() {
        quirks.start(.layEgg)
        let next = quirks.next
        for a in erpilicVisitOnly + [PetAct.forChar(.fox)[0]] {
            XCTAssertFalse(quirks.startManual(a), a.rawValue)
            XCTAssertEqual(quirks.act, .layEgg, "süren tuhaflık bozulmaz")
        }
        XCTAssertEqual(quirks.next, next, "sonraki kendiliğinden olan ertelenmez")
        host.character = .fox
        XCTAssertTrue(quirks.startManual(PetAct.forChar(.fox)[0]))
    }
}
