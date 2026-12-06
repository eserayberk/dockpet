import XCTest
@testable import DockPet

/// Pencere oyunları: sahte karakter, sahte saat, sahte pencere listesi ve ekran, geçici ayar deposu
/// (gerçek pencerelere ve kullanıcının ayarlarına dokunmaz)
final class WindowGamesTests: XCTestCase {
    private static let screen = CGRect(x: 0, y: 0, width: 3000, height: 1200)
    private static let visible = CGRect(x: 0, y: 80, width: 3000, height: 1095)   // altta Dock

    /// Ayak 80, gövde ortası 160, kafa tepesi 230; karakterin ortası x 1000
    private final class Host: WindowGamesHost {
        var petFrame = NSRect(x: 900, y: 56, width: 200, height: 220)
        var bodyHalf: CGFloat = 54
        var headHeight: CGFloat = 150
        var midHeight: CGFloat = 80
        func winScreen(for f: NSRect) -> (frame: CGRect, lo: CGFloat, hi: CGFloat) {
            (WindowGamesTests.screen, WindowGamesTests.screen.minX - 60, WindowGamesTests.screen.maxX - f.width + 60)
        }
        var petHidden = false, visiting = false, hasGuest = false, hasBomb = false
        var walkMode = true, idleFree = true, winInterrupted = false
        var openGestureP: CGFloat?
        func palmReach(dir: CGFloat) -> CGFloat? { nil }
        var flash: (text: String, color: UInt32, until: CFTimeInterval)?
        var walkTargets: [CGFloat] = [], started = 0, ended: [WinPlay] = [], cues: [WinCue] = []
        /// hemen varır
        func winWalk(to x: CGFloat, dt: CGFloat, f: inout NSRect) -> Bool { walkTargets.append(x); f.origin.x = x - f.width / 2; return true }
        func windowBumps(_ now: CFTimeInterval, f: inout NSRect) {}
        func winGameWillStart() { started += 1 }
        func winGameDidEnd(_ g: WinGame) { ended.append(g.kind) }
        func winCue(_ c: WinCue, now: CFTimeInterval) { cues.append(c) }
    }
    private var suite: String!, defaults: UserDefaults!, host: Host!, games: WindowGames!
    private var t: CFTimeInterval = 1000, list: [[String: Any]] = []

    override func setUp() {
        suite = "dockpet.test.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        reset()
    }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    private func reset() {
        defaults.removePersistentDomain(forName: suite)
        t = 1000
        list = []
        host = Host()
        games = WindowGames(defaults: defaults, clock: { [unowned self] in t })
        games.host = host
        games.windowList = { [unowned self] in list }
        games.screens = { [(Self.screen, Self.visible)] }
        games.mouseDown = { false }
        games.axFind = { _ in nil }
        games.axMove = { _, _ in XCTFail("pencere kaydırılmamalı") }
    }

    /// CGWindowListCopyWindowInfo sözlüğü; `r` Cocoa koordinatında (y yukarı)
    private func cg(_ id: Int, _ r: CGRect, layer: Int = 0, pid: pid_t = 4242) -> [String: Any] {
        let c = CGRect(x: r.minX, y: Self.screen.maxY - r.maxY, width: r.width, height: r.height)
        return [kCGWindowLayer as String: layer, kCGWindowOwnerPID as String: pid, kCGWindowNumber as String: id,
                kCGWindowBounds as String: c.dictionaryRepresentation]
    }
    /// Dock hizasına inen, karakterden uzun pencere
    private func tall(_ x: CGFloat, _ w: CGFloat = 500) -> CGRect { CGRect(x: x, y: 60, width: w, height: 700) }

    @discardableResult private func start(_ k: WinPlay) -> Bool { games.poll(t, force: true); return games.start(k) }
    /// Frame tick gibi: karakterin çerçevesini verir, oyunun yürüttüğü yeri geri yazar
    private func step(_ dt: CGFloat = 0.1) {
        t += CFTimeInterval(dt)
        var f = host.petFrame
        games.update(now: t, dt: dt, f: &f)
        host.petFrame = f
    }
    private func run(_ seconds: Double) { let end = t + seconds; while t < end - 1e-6 { step() } }
    /// Oyun bitene kadar; geçen süre
    private func playUntilEnd(limit: Double = 120) -> Double {
        let t0 = t
        while games.game != nil && t - t0 < limit { step() }
        return t - t0
    }

    // MARK: Pencere seçimi

    func testReadsOnlyLayerZeroWindowsOfOtherAppsAtLeast120x80() {
        list = [cg(1, tall(1100), layer: 3), cg(2, tall(1100), pid: getpid()),
                cg(3, CGRect(x: 1100, y: 60, width: 119, height: 700)), cg(4, CGRect(x: 1100, y: 60, width: 500, height: 79)),
                cg(5, tall(1100))]
        games.poll(t, force: true)
        XCTAssertEqual(games.wins.map(\.id), [5])
        XCTAssertEqual(games.wins.first?.r, tall(1100), "Cocoa koordinatına çevrilir")
    }

    func testTooNarrowWindowIsNotPlayed() {
        list = [cg(1, tall(1100, 216))]
        XCTAssertFalse(start(.lean), "gövdenin 4 katından (216) geniş olmalı")
        list = [cg(1, tall(1100, 220))]
        XCTAssertTrue(start(.lean))
    }

    func testFullScreenWindowIsNotPlayed() {
        list = [cg(1, CGRect(x: 300, y: 60, width: 2700, height: 1000))]
        XCTAssertFalse(start(.lean), "görünür alanın %90'ı: tam ekran sayılır")
        list = [cg(1, CGRect(x: 300, y: 60, width: 2600, height: 1000))]
        XCTAssertTrue(start(.lean))
    }

    func testWindowMustReachTheFeetAndRiseAboveTheHead() {
        list = [cg(1, CGRect(x: 1100, y: 87, width: 500, height: 600))]
        XCTAssertFalse(start(.lean), "alt kenar ayağın 6 pt'den fazla üstünde")
        list = [cg(1, CGRect(x: 1100, y: 86, width: 500, height: 600))]
        XCTAssertTrue(start(.lean))
        list = [cg(1, CGRect(x: 1100, y: 60, width: 500, height: 179))]
        XCTAssertFalse(start(.lean), "üst kenar kafanın 10 pt üstüne çıkmıyor")
        list = [cg(1, CGRect(x: 1100, y: 60, width: 500, height: 180))]
        XCTAssertTrue(start(.lean))
    }

    func testEdgeCoveredByAWindowInFrontIsSkipped() {
        list = [cg(1, tall(1100))]
        XCTAssertTrue(start(.lean))
        XCTAssertEqual(games.game?.s, -1, "yakın olan sol kenar")
        // öndeki dar pencere (kendisi oyuna katılmaz) sol kenarı örtüyor: sağ kenara gider
        list = [cg(2, CGRect(x: 1000, y: 60, width: 150, height: 700)), cg(1, tall(1100))]
        XCTAssertTrue(start(.lean))
        XCTAssertEqual(games.game?.id, 1)
        XCTAssertEqual(games.game?.s, 1)
    }

    func testNearestOfTwoWindows() {
        list = [cg(1, tall(1300)), cg(2, tall(300))]          // 1: sol kenarın dışı 254 pt, 2: sağ kenarın dışı 154 pt uzakta
        XCTAssertTrue(start(.lean))
        XCTAssertEqual(games.game?.id, 2)
        XCTAssertEqual(games.game?.s, 1)
        XCTAssertEqual(games.game?.edge, 800)
    }

    func testWindowFurtherThan900ptIsNotPlayed() {
        list = [cg(1, tall(2000))]                             // sol kenarın dışı 954 pt uzakta
        XCTAssertFalse(start(.lean))
        list = [cg(1, tall(1800))]                             // 754 pt
        XCTAssertTrue(start(.lean))
    }

    func testSideForLeanHideAndPush() {
        list = [cg(1, tall(1100))]                             // karakterin sağında
        start(.lean)
        XCTAssertEqual(games.game?.s, -1); XCTAssertEqual(games.game?.edge, 1100)
        start(.push)
        XCTAssertEqual(games.game?.s, -1); XCTAssertEqual(games.game?.edge, 1100)
        start(.hide)
        XCTAssertEqual(games.game?.s, 1, "saklanma hep sağ kenardan"); XCTAssertEqual(games.game?.edge, 1600)
        list = [cg(1, tall(400))]                              // karakterin solunda
        start(.lean)
        XCTAssertEqual(games.game?.s, 1); XCTAssertEqual(games.game?.edge, 900)
        XCTAssertEqual(host.started, 4)
    }

    // MARK: Oyunun akışı ve zamanlaması

    func testLeanLastsEightToFourteenSecondsThenTwoMinutesRest() {
        list = [cg(1, tall(1100))]
        XCTAssertTrue(start(.lean))
        step()
        XCTAssertEqual(host.walkTargets.last ?? 0, 1100 - 54 * 0.85, accuracy: 0.001, "kenarın dışına yürür")
        XCTAssertEqual(games.game?.phase, 1)
        XCTAssertEqual(games.leanTilt, 9, "sırtını sol kenara verir")
        XCTAssertEqual(host.cues, [.lean(side: -1)])
        let d = playUntilEnd()
        XCTAssertGreaterThan(d, 8); XCTAssertLessThanOrEqual(d, 14.15)
        XCTAssertEqual(host.cues.last, WinCue.relax)
        XCTAssertEqual(host.ended, [.lean])
        XCTAssertEqual(games.leanTilt, 0)
        XCTAssertGreaterThanOrEqual(games.nextGame - t, 120); XCTAssertLessThanOrEqual(games.nextGame - t, 200)
    }

    func testPulledWallMakesHimStumble() {
        list = [cg(1, tall(1100))]
        start(.lean)
        step()
        list = [cg(1, tall(1150))]
        step()
        XCTAssertNil(games.game)
        XCTAssertEqual(host.cues.last, WinCue.stumble(side: -1))
        XCTAssertTrue(["Hop! 😳", "Duvarım nereye gitti?! 😳", "Az kalsın düşüyordum! 😵"].contains(host.flash?.text ?? ""))
    }

    func testHideGoesBehindPeeksAndComesOutAfter25To40Seconds() {
        list = [cg(1, tall(1100))]
        XCTAssertTrue(start(.hide))
        step()
        XCTAssertEqual(host.cues, [.goBehind(window: 1)], "kenarın dışında pencerenin arkasına geçer")
        step()
        XCTAssertEqual(games.game?.phase, 2)
        XCTAssertEqual(host.petFrame.midX, 1600 - 54 * 1.4, accuracy: 0.001, "pencerenin arkasında")
        let d = playUntilEnd()
        XCTAssertGreaterThan(d, 25); XCTAssertLessThan(d, 42.5, "en geç 40 sn (+ süren bakış)")
        XCTAssertTrue(host.cues.contains { if case .peek(side: 1, _) = $0 { return true }; return false }, "sağ kenardan bakar")
        XCTAssertTrue(host.cues.contains(.unpeek))
        XCTAssertEqual(host.cues.last, WinCue.cheer)
        XCTAssertEqual(host.flash?.text, "Ce-ee! 👀")
    }

    func testPulledWindowWhileHidingSaysBoo() {
        list = [cg(1, tall(1100))]
        start(.hide); step(); step()
        list = [cg(1, tall(1300))]
        step()
        XCTAssertNil(games.game)
        XCTAssertEqual(host.cues.last, WinCue.boo)
        XCTAssertEqual(host.flash?.text, "Böö! 👻")
    }

    func testGrabbedWhileHidingIsFound() {
        list = [cg(1, tall(1100))]
        start(.hide); step(); step()
        host.winInterrupted = true
        step()
        XCTAssertNil(games.game)
        XCTAssertEqual(host.flash?.text, "Buldun beni! 😆")
    }

    func testPushWithoutRealPushStrainsAndTheWindowStays() {
        var moved = 0
        games.axFind = { _ in (AXUIElementCreateApplication(4242), .zero) }   // izin olsa bile
        games.axMove = { _, _ in moved += 1 }
        list = [cg(1, tall(1100))]
        XCTAssertTrue(start(.push))
        step()
        XCTAssertEqual(host.cues, [.push(side: -1)])
        XCTAssertEqual(games.leanTilt, 6)
        host.openGestureP = 0.8
        step()
        XCTAssertEqual(host.cues.last, WinCue.strain)
        host.openGestureP = nil                                 // itiş bitti
        step()
        XCTAssertNil(games.game)
        XCTAssertEqual(moved, 0)
        XCTAssertTrue(["Iıh… kıpırdamıyor 😣", "Çok ağır bu! 😩"].contains(host.flash?.text ?? ""))
    }

    func testRealPushMovesTheWindowAwayFromThePet() {
        var moves: [CGPoint] = []
        games.pushReal = true
        games.axFind = { _ in (AXUIElementCreateApplication(4242), CGPoint(x: 1100, y: 440)) }
        games.axMove = { moves.append($1) }
        list = [cg(1, tall(1100))]
        start(.push)
        step()
        host.openGestureP = 0.9                                 // itişin sonu: en fazla 60 pt
        step()
        XCTAssertEqual(moves.last, CGPoint(x: 1160, y: 440), "sol kenardan itti: pencere 60 pt sağa kayar")
        XCTAssertFalse(host.cues.contains(.strain))
        host.openGestureP = nil
        step()
        XCTAssertTrue(["Oh be, yer açıldı 😌", "İşte böyle! 💪"].contains(host.flash?.text ?? ""))
    }

    func testStartsByItselfOnlyWhileWanderingAndFree() {
        games.on = true
        list = [cg(1, tall(1100))]
        // oyun rastgele: itme sahte karakterde avuç açılmadığı için hemen biter, bu yüzden başlama sayılır
        host.walkMode = false
        run(100)
        XCTAssertEqual(host.started, 0, "yerinde dururken kendiliğinden başlamaz")
        host.walkMode = true
        host.idleFree = false
        run(100)
        XCTAssertEqual(host.started, 0, "meşgulken (panel açık, uyuyor…) başlamaz")
        host.idleFree = true
        run(9.8)
        XCTAssertEqual(host.started, 0, "boşa çıkınca 10 sn bekler")
        run(0.5)
        XCTAssertEqual(host.started, 1)
    }

    func testWithoutASuitableWindowLooksAgainInThirtySeconds() {
        games.on = true
        run(81)                                                 // ilk bakış 40–80 sn içinde: pencere yok
        XCTAssertEqual(host.started, 0)
        list = [cg(1, tall(1100))]
        let wait = games.nextGame - t
        XCTAssertGreaterThan(wait, 0); XCTAssertLessThanOrEqual(wait, 30.001)
        run(wait - 0.2)
        XCTAssertEqual(host.started, 0, "yeni pencereye hemen bakmaz")
        run(0.4)
        XCTAssertEqual(host.started, 1)
    }

    // MARK: Meşgulken yok

    func testNeverStartsWhileBusyAndStopsWhenBusy() {
        let reasons: [(String, ReferenceWritableKeyPath<Host, Bool>)] =
            [("misafir", \.hasGuest), ("bomba", \.hasBomb), ("ziyarette", \.visiting), ("gizli", \.petHidden)]
        for (name, busy) in reasons {
            reset()
            games.on = true
            list = [cg(1, tall(1100))]
            host[keyPath: busy] = true
            run(100)
            XCTAssertNil(games.game, "\(name): kendiliğinden başlamaz")
            XCTAssertEqual(host.started, 0, name)

            reset()
            list = [cg(1, tall(1100))]
            start(.lean)                                        // kısayolla başladı
            step()
            host[keyPath: busy] = true
            step()
            XCTAssertNil(games.game, "\(name): süren oyun biter")
            XCTAssertEqual(host.ended, [.lean], name)
        }
    }

    func testSettingOff() {
        list = [cg(1, tall(1100))]
        run(100)
        XCTAssertNil(games.game, "ayar kapalı (varsayılan): kendiliğinden başlamaz")
        start(.lean)
        run(2)
        XCTAssertEqual(games.game?.phase, 1, "kısayolla başlayan oyun ayar kapalıyken de oynar")
        games.on = true
        XCTAssertTrue(defaults.bool(forKey: "windowsOn"), "geçici depoya yazılır")
        games.on = false
        XCTAssertNil(games.game, "kapatınca süren oyun biter")
        XCTAssertEqual(host.ended, [.lean])
    }
}
