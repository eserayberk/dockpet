import XCTest
@testable import DockPet

/// Bilgisayara tepkiler: sahte saat, sahte sistem okumaları (tuş sayacı, ses, video, pil, bildirim), meşguliyeti ve görsel
/// etkileri kaydeden sahte ev sahibi, gerçek can sıkıntısı (MoodEngine, ev sahibisiz: uyku ve esneme), geçici ayar deposu
final class ReactionsTests: XCTestCase {
    private final class Host: ReactionHost {
        var dragging = false, acting = false, menuIsOpen = false, settingsIsOpen = false, dropIsOpen = false, chatIsOpen = false
        var danceUntil: CFTimeInterval = 0
        var typingShown: CGFloat = 0, musicShown: CGFloat = 0
        var cues: [(c: ReactionCue, at: CFTimeInterval)] = []
        func reactionCue(_ c: ReactionCue, now: CFTimeInterval) { cues.append((c, now)) }
        func count(_ c: ReactionCue) -> Int { cues.filter { $0.c == c }.count }
        var beats: [(note: Bool, at: CFTimeInterval)] { cues.compactMap { if case .beat(let n) = $0.c { return (n, $0.at) } else { return nil } } }
        var lows: [Int] { cues.compactMap { if case .lowBattery(let l) = $0.c { return l } else { return nil } } }
    }
    private static let busyFlags: [ReferenceWritableKeyPath<Host, Bool>] = [\.dragging, \.acting, \.menuIsOpen, \.settingsIsOpen, \.dropIsOpen, \.chatIsOpen]
    private var suite: String!, defaults: UserDefaults!, host: Host!, mood: MoodEngine!, reactions: Reactions!
    private var t: CFTimeInterval = 10_000, ranges: [ClosedRange<Double>] = []
    private var keys: Double = 0, keysPerSec: Double = 0
    private var audio = false, video = false, notif = false, battery: (level: Int, ac: Bool)?, reads = 0
    private let dt = 0.125                      // ikinin kuvveti: saat kaymadan ilerler

    override func setUp() {
        suite = "dockpet.test.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        host = Host()
        mood = MoodEngine(defaults: defaults, clock: { [unowned self] in t })
        reactions = Reactions(mood: mood, defaults: defaults, clock: { [unowned self] in t })
        reactions.host = host
        reactions.keyCount = { [unowned self] in reads += 1; return UInt32(keys) }
        reactions.audioPlaying = { [unowned self] in reads += 1; return audio }
        reactions.videoPlaying = { [unowned self] in reads += 1; return video }
        reactions.battery = { [unowned self] in reads += 1; return battery }
        reactions.notificationShowing = { [unowned self] in reads += 1; return notif }
        reactions.random = { [unowned self] r in ranges.append(r); return r.lowerBound }
    }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    /// 8 kare/sn
    private func step() { t += dt; keys += keysPerSec * dt; reactions.update(now: t, dt: CGFloat(dt)) }
    private func run(_ seconds: Double) { for _ in 0..<Int((seconds / dt).rounded()) { step() } }
    private func elapsed(until cond: () -> Bool, limit: Double = 4000) -> Double {
        let t0 = t
        while !cond() && t - t0 < limit { step() }
        return t - t0
    }

    func testFastTypingKeepsTempoOnlyWhenCalm() {
        keysPerSec = 2; run(10)
        XCTAssertEqual(host.typingShown, 0, "saniyede 2 tuş yazmak sayılmaz")
        keysPerSec = 6; run(3)
        XCTAssertEqual(host.typingShown, 1, accuracy: 0.01, "saniyede 6 tuş: tempo tutar")
        for flag in Self.busyFlags {
            host![keyPath: flag] = true; run(2)
            XCTAssertEqual(host.typingShown, 0, accuracy: 0.01, "\(flag): meşgulken tempo tutmaz")
            host![keyPath: flag] = false; run(2)
            XCTAssertEqual(host.typingShown, 1, accuracy: 0.01, "\(flag)")
        }
        mood.fallAsleep(away: false); run(2)
        XCTAssertEqual(host.typingShown, 0, accuracy: 0.01, "uyurken")
        mood.wake(startle: false); run(2)
        keysPerSec = 0; run(3)
        XCTAssertEqual(host.typingShown, 0, accuracy: 0.01, "yazmayı bırakınca")
    }

    func testWorkNagAfter25MinutesOfTypingThenAtMostEvery30() {
        keysPerSec = 6
        _ = elapsed(until: { host.typingShown > 0 })
        XCTAssertEqual(elapsed(until: { host.count(.workNag) == 1 }), 25 * 60, accuracy: 1.01, "25 dk yazınca mola önerir")
        XCTAssertEqual(elapsed(until: { host.count(.workNag) == 2 }), 30 * 60, accuracy: 1.01, "yazmaya devam: 30 dk'da bir")
    }

    func testBreakOverAMinuteResetsTheWorkTimer() {
        keysPerSec = 6; run(20 * 60)
        keysPerSec = 0; run(70)
        keysPerSec = 6; run(20 * 60)
        XCTAssertEqual(host.count(.workNag), 0, "1 dk'dan uzun ara sayacı sıfırlar: 20 + 20 dk")
        run(6 * 60)
        XCTAssertEqual(host.count(.workNag), 1, "aradan sonra 25 dk")
    }

    func testShortBreakKeepsTheWorkTimer() {
        keysPerSec = 6; run(20 * 60)
        keysPerSec = 0; run(50)
        keysPerSec = 6; run(6 * 60)
        XCTAssertEqual(host.count(.workNag), 1, "50 sn'lik ara sayacı sıfırlamaz")
    }

    func testWorkNagWaitsUntilCalm() {
        keysPerSec = 6
        host.menuIsOpen = true; run(27 * 60)
        mood.fallAsleep(away: false); host.menuIsOpen = false; run(60)
        XCTAssertEqual(host.count(.workNag), 0, "menü açıkken ve uyurken önermez")
        mood.wake(startle: false); run(1)
        XCTAssertEqual(host.count(.workNag), 1, "sakinleşince hemen")
    }

    func testMusicNodsOnTheBeatWithANoteEveryOtherBeat() {
        audio = true; run(5)
        let b = host.beats
        XCTAssertEqual(b.count, 10, "yarım saniyede bir vuruş")
        XCTAssertEqual(b.map(\.note), [false, true, false, true, false, true, false, true, false, true], "her iki vuruşta bir nota")
        XCTAssertTrue(zip(b, b.dropFirst()).allSatisfy { $1.at - $0.at == 0.5 })
        XCTAssertEqual(host.musicShown, 1, accuracy: 0.01)
        host.menuIsOpen = true; host.acting = true; run(2)
        XCTAssertEqual(host.beats.count, 14, "panel açıkken ya da tuhaflıkta da sallanır")
        host.menuIsOpen = false; host.acting = false
        video = true; run(1)
        let n = host.beats.count
        run(5)
        XCTAssertEqual(host.beats.count, n, "video oynarken (görüntülü görüşme) sallanmaz")
        XCTAssertEqual(host.musicShown, 0, accuracy: 0.01)
    }

    func testNoMusicWhileAsleepOrDraggedButDuetDanceWithout() {
        audio = true
        mood.fallAsleep(away: false); run(3)
        XCTAssertEqual(host.beats.count, 0, "uyurken")
        XCTAssertEqual(host.musicShown, 0)
        mood.wake(startle: false)
        host.dragging = true; run(3)
        XCTAssertEqual(host.beats.count, 0, "sürüklenirken")
        host.dragging = false; run(1)
        XCTAssertGreaterThan(host.beats.count, 0)
        audio = false; run(1)
        let n = host.beats.count
        run(3)
        XCTAssertEqual(host.beats.count, n, "ses durunca")
        host.danceUntil = t + 3; run(5)
        XCTAssertEqual(host.beats.count, n + 6, "misafirle düet: müzik yokken de 3 sn ritim")
    }

    func testBatteryIsReadEvery10Seconds() {
        var batteryReads = 0
        reactions.battery = { batteryReads += 1; return (80, false) }
        step()
        XCTAssertEqual(batteryReads, 1, "ilk karede")
        run(9.75)
        XCTAssertEqual(batteryReads, 1)
        run(0.25)
        XCTAssertEqual(batteryReads, 2, "10 sn sonra")
    }

    func testPluggingInReactsOnce() {
        battery = (50, false); step()
        battery = (50, true); run(10)
        XCTAssertEqual(host.count(.charged), 1, "prize takınca")
        run(60)
        XCTAssertEqual(host.count(.charged), 1, "takılı dururken bir daha değil")
        battery = (50, false); run(10)
        battery = (51, true); run(10)
        XCTAssertEqual(host.count(.charged), 2)
        battery = nil; run(60)
        XCTAssertEqual(host.count(.charged), 2, "pil okunamazsa (masaüstü Mac) son okunan kalır")
    }

    func testLowBatteryWarnsWhenCrossing20And10EvenWhenBusy() {
        host.dragging = true                    // sakin değil: bitkin esneme yok, uyarı yine gelir
        battery = (25, false); step()
        XCTAssertFalse(reactions.lowBattery)
        battery = (20, false); run(10)
        XCTAssertEqual(host.lows, [20])
        XCTAssertEqual(mood.yawnStart, t, "uyarıyla esner")
        XCTAssertTrue(reactions.lowBattery)
        battery = (15, false); run(10)
        battery = (10, false); run(10)
        battery = (5, false); run(10)
        XCTAssertEqual(host.lows, [20, 10], "her eşikte bir kez")
        battery = (30, true); run(10)
        XCTAssertFalse(reactions.lowBattery)
        battery = (19, true); run(10)
        XCTAssertEqual(host.lows, [20, 10], "prizdeyken uyarmaz")
        XCTAssertFalse(reactions.lowBattery, "prizde")
        battery = (25, false); run(10)
        battery = (9, false); run(10)
        XCTAssertEqual(host.lows, [20, 10, 9, 9], "tek okumada iki eşik birden")
    }

    func testTiredYawnsEvery25To40SecondsWhileLowAndCalm() {
        battery = (15, false); step()
        XCTAssertEqual(mood.yawnStart, t, "pil azken hemen esner")
        XCTAssertEqual(host.lows, [], "ilk okumada uyarı yok")
        XCTAssertEqual(ranges, [25...40])
        mood.yawnStart = nil
        XCTAssertEqual(elapsed(until: { mood.yawnStart != nil }), 25, accuracy: 0.13, "25–40 sn sonra yine")
        for flag in Self.busyFlags {
            mood.yawnStart = nil
            host![keyPath: flag] = true; run(60)
            XCTAssertNil(mood.yawnStart, "\(flag): meşgulken esnemez")
            host![keyPath: flag] = false; step()
            XCTAssertNotNil(mood.yawnStart, "\(flag)")
        }
        battery = (15, true); run(10)
        mood.yawnStart = nil; run(60)
        XCTAssertNil(mood.yawnStart, "prizdeyken esnemez")
    }

    func testNotificationReactsWhenABubbleAppearsEvenAsleep() {
        notif = true; step()
        XCTAssertEqual(host.count(.notification), 1, "baloncuk çıkınca")
        run(5)
        XCTAssertEqual(host.count(.notification), 1, "ekranda kaldıkça bir daha değil")
        notif = false; run(0.5)
        notif = true; run(0.5)
        XCTAssertEqual(host.count(.notification), 2, "yenisi")
        notif = false; run(1)
        mood.fallAsleep(away: false); host.dragging = true
        notif = true; run(0.5)
        XCTAssertEqual(host.count(.notification), 3, "uyurken ve sürüklenirken de (tepki uyandırır)")
    }

    func testTrashReactsWhenItemsAreAddedAtMostEvery4Seconds() {
        reactions.trashChanged(5)
        XCTAssertEqual(host.count(.trash), 1, "önceki sayı bilinmiyorsa")
        t += 5; reactions.trashChanged(6)
        XCTAssertEqual(host.count(.trash), 2, "çöpe atınca")
        t += 5; reactions.trashChanged(6); reactions.trashChanged(2)
        XCTAssertEqual(host.count(.trash), 2, "değişmeyince ya da boşaltınca değil")
        t += 5; reactions.trashChanged(3)
        XCTAssertEqual(host.count(.trash), 3)
        t += 5; reactions.trashChanged(-1)
        XCTAssertEqual(host.count(.trash), 4, "okunamazsa da")
        t += 3.9; reactions.trashChanged(9)
        XCTAssertEqual(host.count(.trash), 4, "4 sn dolmadan değil")
        t += 0.2; reactions.trashChanged(10)
        XCTAssertEqual(host.count(.trash), 5)
    }

    func testScreenshotCountsOnlyAfterTheFirstScanAndOnlyFresh() {
        reactions.screenshotsAdded([Date()])
        XCTAssertEqual(host.count(.screenshot), 0, "ilk tarama bitmeden bulunanlar eski görüntüler")
        reactions.screenshotReady = true
        reactions.screenshotsAdded([])
        reactions.screenshotsAdded([Date(timeIntervalSinceNow: -60), nil])
        XCTAssertEqual(host.count(.screenshot), 0, "30 sn'den eski ya da tarihsiz")
        reactions.screenshotsAdded([Date(timeIntervalSinceNow: -60), Date(timeIntervalSinceNow: -5)])
        XCTAssertEqual(host.count(.screenshot), 1, "biri yeniyse")
        reactions.screenshotsAdded([Date()])
        XCTAssertEqual(host.count(.screenshot), 2, "bekleme süresi yok")
    }

    func testOffSwitchSilencesEverythingAndIsSaved() {
        XCTAssertTrue(reactions.on, "varsayılan açık")
        host.typingShown = 0.7; host.musicShown = 0.5
        reactions.on = false
        XCTAssertTrue(defaults.bool(forKey: "reactOff"))
        XCTAssertEqual(host.typingShown, 0, "tempo ve müzik hemen söner")
        XCTAssertEqual(host.musicShown, 0)
        XCTAssertFalse(Reactions(mood: mood, defaults: defaults).on, "açılışta ayardan okunur")

        keysPerSec = 10; audio = true; notif = true; battery = (5, false); reads = 0
        run(30 * 60)
        battery = (5, true); run(10)
        reactions.screenshotReady = true
        reactions.screenshot(); reactions.trash(); reactions.notification(); reactions.charged()
        reactions.screenshotsAdded([Date()]); reactions.trashChanged(9)
        XCTAssertTrue(host.cues.isEmpty, "kapalıyken hiçbir tepki yok")
        XCTAssertEqual(reads, 0, "sistemi hiç okumaz")
        XCTAssertNil(mood.yawnStart)
        XCTAssertEqual(host.typingShown, 0)
        reactions.lastBattery = (5, false)
        XCTAssertFalse(reactions.lowBattery, "kapalıyken pil azken de somurtmaz")

        reactions.on = true
        XCTAssertFalse(defaults.bool(forKey: "reactOff"))
        XCTAssertTrue(reactions.lowBattery)
        reactions.screenshot()
        XCTAssertEqual(host.count(.screenshot), 1)
    }
}
