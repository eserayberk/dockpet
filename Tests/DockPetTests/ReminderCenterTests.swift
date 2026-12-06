import XCTest
@testable import DockPet

/// Hatırlatıcı zamanlaması: sahte saat ve boşta süresi, geçici ayar deposu (kullanıcının ayarlarına dokunmaz)
final class ReminderCenterTests: XCTestCase {
    private final class Host: ReminderHost {
        var reminderBlocked = false
        var started: [ReminderKind] = [], ended: [(ReminderKind, Bool)] = []
        func reminderDidStart(_ k: ReminderKind) { started.append(k) }
        func reminderDidEnd(_ k: ReminderKind, done: Bool, waterToday: Int) { ended.append((k, done)) }
        func reminderTick(_ k: ReminderKind, now: CFTimeInterval) {}
    }
    private var suite: String!, defaults: UserDefaults!, host: Host!, center: ReminderCenter!
    private var t: CFTimeInterval = 1000, idle = 0.0

    override func setUp() {
        suite = "dockpet.test.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        center = ReminderCenter(store: ReminderStore(defaults: defaults))
        host = Host()
        center.host = host
        center.clock = { [unowned self] in t }
        center.idleSeconds = { [unowned self] in idle }
        for k in ReminderKind.allCases { center.store.setOn(k, false) }
    }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    /// saniyede bir güncelle
    private func run(_ seconds: Int) { for _ in 0..<seconds { t += 1; center.update(now: t) } }
    private func only(_ k: ReminderKind, minutes: Int) { center.store.setOn(k, true); center.store.minutes[k] = minutes }

    func testStartsWhenDueWhileUserIsPresent() {
        only(.water, minutes: 1)
        run(60)
        XCTAssertNil(center.active, "60. saniyede sayaç daha 59")
        run(2)
        XCTAssertEqual(center.active, .water)
        XCTAssertEqual(host.started, [.water])
        XCTAssertEqual(center.store.elapsed[.water], 0)
    }

    func testDoesNotCountWhileUserIsAway() {
        only(.water, minutes: 1)
        idle = 120
        run(200)
        XCTAssertNil(center.active)
        XCTAssertEqual(center.store.elapsed[.water], 0)
    }

    func testWaitsWhileBlocked() {
        only(.water, minutes: 1)
        host.reminderBlocked = true
        run(100)
        XCTAssertNil(center.active, "panel açıkken başlamaz")
        host.reminderBlocked = false
        run(1)
        XCTAssertEqual(center.active, .water)
    }

    func testIgnoredReminderDropsAndComesBackInTenMinutes() {
        only(.water, minutes: 20)
        center.start(.water)
        run(181)
        XCTAssertNil(center.active)
        XCTAssertEqual(host.ended.last?.0, .water); XCTAssertEqual(host.ended.last?.1, false)
        XCTAssertEqual(center.store.elapsed[.water] ?? 0, 600, accuracy: 1, "20 dk'nın 10 dk'sı kalmış sayılır")
    }

    func testEyeBreakEndsByItselfAfterTwentySeconds() {
        only(.eyes, minutes: 20)
        center.start(.eyes)
        run(19)
        XCTAssertEqual(center.active, .eyes)
        run(1)
        XCTAssertNil(center.active)
        XCTAssertEqual(host.ended.last?.1, true)
    }

    func testDrinkingWaterCountsTheGlass() {
        only(.water, minutes: 60)
        let before = center.store.waterToday
        center.start(.water)
        center.end(done: true)
        XCTAssertEqual(center.store.waterToday, before + 1)
        XCTAssertEqual(defaults.integer(forKey: "rem.water.count." + ReminderStore.today), before + 1, "geçici depoya yazılır")
    }

    func testStandResetsAfterFiveMinutesAway() {
        only(.stand, minutes: 45)
        run(100)
        XCTAssertGreaterThan(center.store.elapsed[.stand] ?? 0, 90)
        idle = 300
        run(1)
        XCTAssertEqual(center.store.elapsed[.stand], 0, "5 dk uzaktaysan zaten kalktın")
    }

    func testTurningOffTheActiveReminderSnoozesIt() {
        only(.stand, minutes: 45)
        center.start(.stand)
        center.toggle(.stand)
        XCTAssertNil(center.active)
        XCTAssertEqual(center.store.on[.stand], false)
        XCTAssertEqual(host.ended.last?.1, false)
    }
}
