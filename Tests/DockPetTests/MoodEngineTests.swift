import XCTest
@testable import DockPet

/// Can sıkıntısı ve uyku: sahte saat, sahte sistem boşta süresi, görünümü ve etkileri kaydeden sahte ev sahibi,
/// geçici ayar deposu (kullanıcının ayarlarına dokunmaz)
final class MoodEngineTests: XCTestCase {
    private final class Host: MoodHost {
        var busy = false, mouseOnPet = false, sleepBlocked = false, walking = false, lowBattery = false
        func moodBusy(now: CFTimeInterval) -> Bool { busy }
        var sleepShown: CGFloat = 0, boredShown: CGFloat = 0, tappingShown = false, yawnShown: CGFloat = 0
        var flash: (text: String, color: UInt32, until: CFTimeInterval)?
        var greetUntil: CFTimeInterval = 0
        var angers: [(amount: CGFloat, reason: AngerReason)] = [], cues: [MoodCue] = []
        func addAnger(_ amount: CGFloat, reason: AngerReason) { angers.append((amount, reason)) }
        func moodCue(_ c: MoodCue, now: CFTimeInterval) { cues.append(c) }
    }
    private var suite: String!, defaults: UserDefaults!, host: Host!, mood: MoodEngine!
    private var t: CFTimeInterval = 1000, idle = 0.0

    override func setUp() {
        suite = "dockpet.test.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        host = Host()
        mood = MoodEngine(defaults: defaults, clock: { [unowned self] in t })
        mood.host = host
        mood.idleSeconds = { [unowned self] in idle }
        mood.random = { $0.lowerBound }          // en kısa süreler; can sıkıntısında hep esner
    }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    /// 10 kare/sn; `idleGrows`: kullanıcı klavyeye/fareye dokunmuyor, boşta süresi saatle artar
    private func step(idleGrows: Bool) {
        t += 0.1
        if idleGrows { idle += 0.1 }
        mood.update(now: t, dt: 0.1)
    }
    private func run(_ seconds: Double, idleGrows: Bool = false) {
        for _ in 0..<Int((seconds * 10).rounded()) { step(idleGrows: idleGrows) }
    }
    /// Koşul sağlanana kadar oynatır; geçen süre
    private func elapsed(until cond: () -> Bool, idleGrows: Bool = false, limit: Double = 1000) -> Double {
        let t0 = t
        while !cond() && t - t0 < limit { step(idleGrows: idleGrows) }
        return t - t0
    }
    private func sleepAway() {
        _ = elapsed(until: { mood.sleeping }, idleGrows: true)
        XCTAssertTrue(mood.sleeping); XCTAssertTrue(mood.sleptAway)
    }

    func testFallsAsleepAwayOnlyAfter150SecondsIdle() {
        let s = elapsed(until: { mood.sleeping }, idleGrows: true)
        XCTAssertGreaterThan(s, 150, "150 sn dolmadan uyumaz (yalnız sıkılır)")
        XCTAssertLessThan(s, 151.2, "boşta süresine saniyede bir bakılır")
        XCTAssertTrue(mood.sleptAway, "kullanıcı uzaklaştığı için uyudu")
        XCTAssertEqual(host.cues.filter { $0 == .sleep }.count, 1)
        run(400, idleGrows: true)
        XCTAssertTrue(mood.sleeping, "uzaktayken uyku süresi dolsa da uyumaya devam eder")
        XCTAssertGreaterThan(host.sleepShown, 0.99)
        XCTAssertTrue(host.cues.contains(.z), "uyurken Zzz")
    }

    func testWakesWithGreetingWhenUserIsBack() {
        sleepAway()
        idle = 1
        let w = elapsed(until: { !mood.sleeping })
        XCTAssertLessThanOrEqual(w, 1.15, "döndüğü saniye uyanır")
        XCTAssertEqual(host.cues.last, .wake(startle: false))
        XCTAssertEqual(host.flash?.text, "Hoş geldin! 👋")
        XCTAssertEqual(host.greetUntil, t + 2.6, accuracy: 0.001, "el sallar")
        XCTAssertTrue(host.angers.isEmpty)
        run(1.8)
        XCTAssertGreaterThan(host.yawnShown, 0.9, "uyanınca esner")
    }

    func testHotkeyWakeFallsAsleepAgainWhileUserIsStillAway() {
        sleepAway()
        mood.wake(startle: false)                 // kısayol: o kare uyanır
        XCTAssertFalse(mood.sleeping)
        run(0.1)
        XCTAssertTrue(mood.sleeping, "kullanıcı hâlâ boşta: bir sonraki karede yine uyur")
        XCTAssertTrue(mood.sleptAway)
    }

    func testPokingASleepingPetStartlesItAngry() {
        mood.fallAsleep(away: false)
        XCTAssertTrue(mood.sleeping)
        mood.wake(startle: true)
        XCTAssertFalse(mood.sleeping)
        XCTAssertEqual(host.cues.last, .wake(startle: true))
        XCTAssertEqual(host.angers.count, 1)
        XCTAssertEqual(host.angers.first?.amount, 0.45)
        XCTAssertEqual(host.angers.first?.reason, .woken)
        XCTAssertTrue(["Uyuyordum ama! 😠", "Ne var?! 😤", "Uykumu böldün! 💢"].contains(host.flash?.text ?? ""))
        XCTAssertEqual(host.greetUntil, 0, "irkilen el sallamaz")
        XCTAssertNil(mood.yawnStart, "irkilen esnemez")
    }

    func testBoredomTimeline() {
        XCTAssertEqual(elapsed(until: { mood.boredSince != nil }), 75, accuracy: 0.15, "75 sn ilgi görmeyince sıkılır")
        XCTAssertEqual(elapsed(until: { mood.yawnStart != nil }), 1.5, accuracy: 0.15, "1.5 sn sonra ilk hareket: esner")
        run(1)
        XCTAssertGreaterThan(host.boredShown, 0.9)
        XCTAssertGreaterThan(host.yawnShown, 0.5)
        XCTAssertEqual(elapsed(until: { mood.yawnStart == nil }), 1.4, accuracy: 0.15, "esneme 2.4 sn")
        XCTAssertEqual(elapsed(until: { mood.yawnStart != nil }), 3.6, accuracy: 0.15, "sonraki hareket 6 sn sonra")
        XCTAssertEqual(elapsed(until: { mood.sleeping }), 150 - 1.5 - 6, accuracy: 0.15, "sıkılmaya başladıktan 150 sn sonra kestirir")
        XCTAssertFalse(mood.sleptAway)
        XCTAssertNil(mood.yawnStart)
        XCTAssertEqual(elapsed(until: { !mood.sleeping }), 150, accuracy: 0.15, "150 sn kestirip kendiliğinden uyanır")
        XCTAssertEqual(host.flash?.text, "Hıh… uyanığım 🥱")
        XCTAssertNil(mood.boredSince, "uyanınca can sıkıntısı baştan sayılır")
        XCTAssertLessThan(host.boredShown, 0.01)
    }

    func testBoredActsSighAndTapToo() {
        mood.random = { $0.lowerBound + 0.4 * ($0.upperBound - $0.lowerBound) }   // 0.4: iç çeker
        _ = elapsed(until: { host.cues.contains(.sigh) })
        XCTAssertEqual(t - 1000, 76.5, accuracy: 0.25, "75 sn sonra sıkılır, 1.5 sn sonra iç çeker")
        mood.random = { $0.lowerBound + 0.6 * ($0.upperBound - $0.lowerBound) }   // 0.6: ayağını tıpırdatır
        XCTAssertEqual(elapsed(until: { host.tappingShown }), 8.4, accuracy: 0.15)
        host.walking = true
        run(0.1)
        XCTAssertFalse(host.tappingShown, "yürürken tıpırdatmaz")
    }

    func testAttentionKeepsItFromGettingBored() {
        host.busy = true
        run(400)
        XCTAssertNil(mood.boredSince, "sürüklenirken, panel açıkken … sıkılmaz")
        XCTAssertFalse(mood.sleeping, "uyumaz")
        host.busy = false
        host.mouseOnPet = true
        run(200)
        XCTAssertNil(mood.boredSince, "fare üstündeyse ilgi var")
        host.mouseOnPet = false
        mood.fallAsleep(away: false)
        host.busy = true
        run(0.1)
        XCTAssertFalse(mood.sleeping, "ilgi görünce uyanır")
    }

    func testNoSleepWithGuestOrBomb() {
        host.sleepBlocked = true
        run(400, idleGrows: true)
        XCTAssertFalse(mood.sleeping)
    }

    func testMoodOffDisablesSleepAndBoredom() {
        mood.on = false
        run(400, idleGrows: true)
        XCTAssertNil(mood.boredSince)
        XCTAssertFalse(mood.sleeping)
        mood.on = true
        mood.fallAsleep(away: false)
        mood.on = false
        XCTAssertFalse(mood.sleeping, "kapatınca uyanır")
    }

    func testSettingIsPersistedUnderMoodOff() {
        XCTAssertTrue(mood.on, "varsayılan açık")
        mood.on = false
        XCTAssertTrue(defaults.bool(forKey: "moodOff"), "geçici depoya yazılır")
        XCTAssertFalse(MoodEngine(defaults: defaults).on)
        mood.on = true
        XCTAssertFalse(defaults.bool(forKey: "moodOff"))
        XCTAssertTrue(MoodEngine(defaults: defaults).on)
    }

    /// Hata (2026-12-06): pet meşgulken (ör. Claude onay bekliyor) kullanıcı uzaktaysa her karede uyanıp yeniden uyuyor,
    /// sürekli "Hoş geldin!" diyordu. Meşgulken uzakta uykusuna geçmez; bir kez uyanır ve uyanık kalır.
    func testBusyPetDoesNotLoopBetweenSleepAndWelcome() {
        sleepAway()
        host.busy = true
        run(10, idleGrows: true)
        XCTAssertFalse(mood.sleeping, "meşgulken uyanır ve uyanık kalır")
        XCTAssertEqual(host.cues.filter { if case .wake = $0 { return true }; return false }.count, 1, "tek uyanış, döngü yok")
        XCTAssertEqual(host.cues.filter { $0 == .sleep }.count, 1, "yeniden uyumaz")
        host.busy = false
        run(2, idleGrows: true)
        XCTAssertTrue(mood.sleeping, "meşguliyet bitince kullanıcı hâlâ uzaktaysa yine uyur")
    }

}
