import XCTest
@testable import DockPet

/// Öfke: sahte saat ve fare, görünümü ve etkileri kaydeden sahte ev sahibi, gerçek can sıkıntısı (MoodEngine, ev sahibisiz),
/// geçici ayar deposu (kullanıcının ayarlarına dokunmaz)
final class AngerEngineTests: XCTestCase {
    private final class Host: AngerHost {
        var dragging = false, airborne = false, menuIsOpen = false, acting = false, visiting = false
        var strokeArea = NSRect(x: 0, y: 0, width: 200, height: 200)
        var angerShown: CGFloat = 0, rageShown: CGFloat = 0, stompingShown = false
        var flash: (text: String, color: UInt32, until: CFTimeInterval)?
        var cues: [AngerCue] = []
        func angerCue(_ c: AngerCue, now: CFTimeInterval) { cues.append(c) }
        func count(_ c: AngerCue) -> Int { cues.filter { $0 == c }.count }
        var gestures: [PetGesture] { cues.compactMap { if case .gesture(let g, _) = $0 { return g } else { return nil } } }
    }
    private static let rageLines = ["GRRR! 😡", "Yeter artık! 🤬", "Çıldıracağım! 💢"]
    private static let fistLines = ["Gel gel! 👊", "Döverim ha! 👊", "Yaklaş da gör! 👊"]
    private var suite: String!, defaults: UserDefaults!, host: Host!, mood: MoodEngine!, temper: AngerEngine!
    private var t: CFTimeInterval = 1000, mouse = NSPoint(x: 5000, y: 5000)
    private let dt = 1.0 / 60

    override func setUp() {
        suite = "dockpet.test.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        host = Host()
        mood = MoodEngine(defaults: defaults, clock: { [unowned self] in t })
        temper = AngerEngine(mood: mood, defaults: defaults, clock: { [unowned self] in t })
        temper.host = host
        temper.mouseLocation = { [unowned self] in mouse }
        step()                                    // ilk kare: fare sahte konuma geçer
    }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    /// 60 kare/sn
    private func step() { t += dt; temper.update(now: t, dt: CGFloat(dt), f: NSRect(x: 0, y: 0, width: 200, height: 220)) }
    private func run(_ seconds: Double) { for _ in 0..<Int((seconds * 60).rounded()) { step() } }

    func testRapidPokesEscalateToRage() {
        let after: [(anger: CGFloat, level: Int)] = [(0.05, 0), (0.15, 0), (0.30, 1), (0.50, 1), (0.75, 2)]
        for (i, want) in after.enumerated() {
            temper.pokeAnger()
            XCTAssertEqual(temper.anger, want.anger, accuracy: 0.001, "\(i + 1). tık")
            XCTAssertEqual(temper.level, want.level, "\(i + 1). tık")
            run(0.3)
        }
        XCTAssertEqual(host.count(.levelUp), 2, "gıcık ve sinirli kademelerinde irkilir")
        XCTAssertNil(temper.rageStart)
        temper.pokeAnger()                        // 6. tık: +0.30 → tavan
        XCTAssertEqual(temper.rageStart, t)
        XCTAssertEqual(host.cues.last, .rage)
        XCTAssertTrue(Self.rageLines.contains(host.flash?.text ?? ""))
    }

    func testSlowPokesDoNotEscalate() {
        for _ in 0..<10 {
            temper.pokeAnger()
            XCTAssertLessThanOrEqual(temper.anger, 0.05 + 0.001, "2.5 sn arayla her tık yalnız 0.05")
            run(3)
        }
        XCTAssertEqual(temper.level, 0)
        XCTAssertEqual(host.count(.levelUp), 0)
    }

    func testRageLastsTantrumThenCoolsAndHasCooldown() {
        temper.add(1, reason: .poke)
        XCTAssertNotNil(temper.rageStart)
        XCTAssertEqual(temper.level, 2)
        run(kTantrum - 0.1)
        XCTAssertNotNil(temper.rageStart, "kTantrum sn sürer")
        XCTAssertGreaterThan(host.angerShown, 0.9, "kıpkırmızı")
        XCTAssertTrue(host.cues.contains(.steam(count: 2, power: 1.6)), "buhar")
        XCTAssertTrue(host.cues.contains { if case .tantrumStomp = $0 { return true } else { return false } }, "tepinir")
        temper.add(0.5, reason: .poke)
        XCTAssertEqual(host.count(.rage), 1, "nöbet sürerken öfke eklenmez")
        run(0.2)
        XCTAssertNil(temper.rageStart)
        XCTAssertEqual(host.cues.filter { $0 == .rageEnd }.count, 1)
        XCTAssertEqual(temper.anger, 0.6, accuracy: 0.001, "sinirli kademeye iner")
        XCTAssertEqual(host.rageShown, 0, accuracy: 0.01, "kırmızılık söner")
        temper.add(0.5, reason: .poke)
        XCTAssertNil(temper.rageStart, "6 sn içinde yeniden patlamaz")
        XCTAssertEqual(temper.anger, 0.97, accuracy: 0.001)
        run(6)
        temper.add(0.5, reason: .poke)
        XCTAssertNotNil(temper.rageStart, "6 sn sonra patlayabilir")
        XCTAssertEqual(host.count(.rage), 2)
    }

    func testHotkeyRageIgnoresCooldown() {
        temper.add(1, reason: .poke)
        run(kTantrum + 0.1)
        temper.add(0.5, reason: .hotkey)
        XCTAssertNotNil(temper.rageStart)
    }

    func testNoRageWhileVisitingOrDragged() {
        host.visiting = true
        temper.add(1, reason: .poke)
        XCTAssertNil(temper.rageStart, "ziyaretteyken patlamaz")
        host.visiting = false
        temper.startRage()
        XCTAssertNotNil(temper.rageStart)
        host.dragging = true
        step()
        XCTAssertNil(temper.rageStart, "sürüklenince nöbet yarıda kesilir")
    }

    func testAngerCoolsDownOverTime() {
        temper.add(0.5, reason: .poke)
        run(1.9)
        XCTAssertEqual(temper.anger, 0.5, accuracy: 0.001, "2 sn soğumaz")
        run(4.1)
        XCTAssertEqual(temper.anger, 0.5 - 0.055 * 4, accuracy: 0.01, "sonra saniyede 0.055")
        XCTAssertEqual(temper.level, 1)
        run(5)
        XCTAssertEqual(temper.level, 0, "0.08'in altında sakin")
        run(5)
        XCTAssertEqual(temper.anger, 0)
        XCTAssertEqual(host.angerShown, 0, "görünen öfke de söner")
    }

    func testPettingSoothesAndCalms() {
        temper.add(0.5, reason: .poke)
        run(0.5)
        let attention = mood.lastPoke
        mouse = NSPoint(x: 20, y: 100)
        for i in 0..<180 {                        // 3 sn, okşama alanında 300 pt/sn
            mouse.x = 20 + CGFloat(i % 30) * 5
            step()
        }
        XCTAssertEqual(temper.anger, 0, "okşanınca yatışır")
        XCTAssertEqual(temper.level, 0)
        XCTAssertTrue(host.cues.contains(.heart))
        XCTAssertEqual(host.count(.calmed(petted: true)), 1, "bir kez rahatlar")
        XCTAssertTrue(["Hmm… tamam, geçti 😌", "Peki, affettim 🥰", "Oh be… sakinim 😌"].contains(host.flash?.text ?? ""))
        XCTAssertGreaterThan(mood.lastPoke, attention, "okşamak ilgi sayılır")
    }

    func testFastMouseIsNotPetting() {
        temper.add(0.5, reason: .poke)
        for i in 0..<120 { mouse = NSPoint(x: i % 2 == 0 ? 10 : 190, y: 100); step() }   // 10 000 pt/sn
        XCTAssertFalse(host.cues.contains(.heart))
        XCTAssertGreaterThan(temper.anger, 0.4)
    }

    func testSootheAndCalm() {
        temper.add(0.6, reason: .poke)
        XCTAssertEqual(temper.level, 2)
        temper.soothe(0.4)
        XCTAssertEqual(temper.anger, 0.2, accuracy: 0.001)
        XCTAssertEqual(temper.level, 1)
        temper.soothe(0.15)
        XCTAssertEqual(temper.level, 0)

        temper.add(1, reason: .poke)              // nöbet
        temper.calm()
        XCTAssertNil(temper.rageStart, "kısayol nöbeti de bitirir")
        XCTAssertEqual(temper.anger, 0)
        XCTAssertEqual(temper.level, 0)
        XCTAssertNil(temper.gestureStart)
        XCTAssertTrue(["Tamam, sakinim 😌", "Peki peki… 😌"].contains(host.flash?.text ?? ""))
        XCTAssertEqual(host.cues.last, .calmed(petted: false))
    }

    func testRudeOffTurnsNahAndFingerIntoAFist() {
        temper.rudeOn = false
        temper.startGesture(.nah)
        XCTAssertTrue(Self.fistLines.contains(host.flash?.text ?? ""))
        temper.startGesture(.finger)
        temper.startGesture()
        temper.provoke(.nah)                       // kısayol
        XCTAssertEqual(host.gestures, [.fist, .fist, .fist, .fist])
        XCTAssertEqual(temper.level, 2)
        XCTAssertGreaterThanOrEqual(temper.anger, 0.7)
        temper.startGesture(.open, side: 1)
        XCTAssertEqual(host.gestures.last, .open, "açık avuç (pencere itme, beşlik) etkilenmez")
        XCTAssertEqual(host.cues.last, .gesture(.open, side: 1))

        temper.rudeOn = true
        host.cues = []
        temper.startGesture(.finger)
        temper.startGesture()
        temper.startGesture()
        XCTAssertEqual(host.gestures, [.finger, .nah, .finger], "ayıp hareketler açıkken sırayla nah ve orta parmak")
    }

    func testGestureLastsAboutTwoSecondsAndStopsWhenDragged() {
        temper.startGesture(.fist)
        run(1.8)
        XCTAssertNotNil(temper.gestureStart)
        XCTAssertTrue(host.cues.contains { if case .gestureStep(_, true) = $0 { return true } else { return false } }, "itişler")
        run(0.15)
        XCTAssertNil(temper.gestureStart, "~1.9 sn")
        XCTAssertEqual(host.count(.gestureEnd), 1)
        temper.startGesture(.fist)
        host.dragging = true
        step()
        XCTAssertNil(temper.gestureStart, "sürüklenince yarıda kalır")
    }

    func testAngryPetGesturesByItselfButNotWhileAsleep() {
        temper.provoke(.fist)                      // sinirli; 4 sn sonra kendiliğinden yeni bir el hareketi
        run(4.2)
        XCTAssertEqual(host.gestures.count, 2, "sinirliyken kendiliğinden el hareketi")
        host.cues = []
        mood.fallAsleep(away: false)
        temper.provoke(.fist)
        step()
        XCTAssertNil(temper.gestureStart, "uyuyunca yarıda kalır")
        run(4.2)
        XCTAssertEqual(host.gestures.count, 1, "uyurken kendiliğinden el hareketi yok")
    }

    func testShakingWhileDraggedAngersOnEachDirectionChange() {
        temper.shake(nil)
        temper.shake(1)
        XCTAssertEqual(temper.anger, 0)
        temper.shake(-1)
        XCTAssertEqual(temper.anger, 0.07, accuracy: 0.001)
        temper.shake(-1)
        XCTAssertEqual(temper.anger, 0.07, accuracy: 0.001)
        temper.shake(1)
        XCTAssertEqual(temper.anger, 0.14, accuracy: 0.001)
        temper.shake(nil)
        temper.shake(-1)
        XCTAssertEqual(temper.anger, 0.14, accuracy: 0.001, "yeni sürüklemede ilk yön sayılmaz")
    }

    func testAngerIsAttentionAndWakesASleepingPet() {
        mood.fallAsleep(away: false)
        temper.add(0.1, reason: .shake)
        XCTAssertFalse(mood.sleeping)
        mood.boredSince = t - 61
        temper.add(0, reason: .ignored)
        XCTAssertNotNil(mood.boredSince, "ilgisizlikten gelen öfke ilgi sayılmaz")
    }

    func testIgnoredPetGetsGrumpy() {
        mood.boredSince = t - 61                   // 1 dk'dan uzun sıkılıyor
        run(24)
        XCTAssertLessThan(temper.anger, 0.25)
        run(2)
        XCTAssertEqual(temper.level, 1, "gıcık kademesine çıkar")
        XCTAssertTrue(["Kimse ilgilenmiyor… 😒", "Hıh, unutuldum 😤"].contains(host.flash?.text ?? ""))
        run(60)
        XCTAssertLessThanOrEqual(temper.anger, 0.3, "gıcık kademesini geçmez")
    }

    func testRudeSettingIsPersistedUnderRudeOff() {
        XCTAssertTrue(temper.rudeOn, "varsayılan açık")
        temper.rudeOn = false
        XCTAssertTrue(defaults.bool(forKey: "rudeOff"), "geçici depoya yazılır")
        XCTAssertFalse(AngerEngine(mood: mood, defaults: defaults).rudeOn)
        temper.rudeOn = true
        XCTAssertFalse(defaults.bool(forKey: "rudeOff"))
        XCTAssertTrue(AngerEngine(mood: mood, defaults: defaults).rudeOn)
    }
}
