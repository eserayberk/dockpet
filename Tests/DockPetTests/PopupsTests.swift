import XCTest
@testable import DockPet

/// Kartlı paneller: sahte karakter ve ekran, sahte pencere ve olay izleyicileri, geçici ayar deposu
/// (ekranda pencere açmaz, kullanıcının ayarlarına dokunmaz)
final class PopupsTests: XCTestCase {
    /// Ayak 80, kafa tepesi 230 (karakterin tepesi 236); karakterin ortası x 1000; altta Dock, üstte menü çubuğu
    private final class Host: PopupHost {
        var petFrame = NSRect(x: 900, y: 56, width: 200, height: 220)
        var headHeight: CGFloat = 150
        var visible = CGRect(x: 0, y: 80, width: 3000, height: 1095)
        var opened: [PopupKind] = [], closed: [PopupKind] = []
        func popupScreen(for f: NSRect) -> CGRect { visible }
        func popupWillOpen(_ k: PopupKind) { opened.append(k) }
        func popupDidClose(_ k: PopupKind) { closed.append(k) }
    }
    private final class Win: PopupWindow {
        var frame: NSRect
        let cancel: () -> Void
        var front = false, key = false, out = false, resized = 0
        init(_ size: CGSize, cancel: @escaping () -> Void) { frame = NSRect(origin: .zero, size: size); self.cancel = cancel }
        func setContentSize(_ size: NSSize) { frame.size = size; resized += 1 }
        func setFrameOrigin(_ point: NSPoint) { frame.origin = point }
        func orderFrontRegardless() { front = true }
        func makeKey() { key = true }
        func orderOut(_ sender: Any?) { out = true }
    }
    private final class Card: PopupCard { var shown = false; var tailX: CGFloat = 0 }

    private var suite: String!, defaults: UserDefaults!, host: Host!, popups: Popups!
    private var windows: [Win] = [], clicks: [Int: () -> Void] = [:], unwatched: [Int] = [], nextToken = 0
    private var cards: [PopupKind: Card] = [:]

    override func setUp() {
        suite = "dockpet.test.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        host = Host()
        popups = Popups(defaults: defaults)
        popups.host = host
        popups.makeWindow = { [unowned self] size, _, cancel in
            let w = Win(size, cancel: cancel)
            windows.append(w)
            return w
        }
        popups.watchClicks = { [unowned self] f in
            nextToken += 1
            clicks[nextToken] = f
            return nextToken
        }
        popups.unwatch = { [unowned self] in
            unwatched.append($0 as! Int)
            clicks[$0 as! Int] = nil
        }
        popups.repeating = { _, _ in XCTFail("zamanlayıcı kurulmamalı"); return Timer(timeInterval: 1, repeats: false) { _ in } }
        cards = Dictionary(uniqueKeysWithValues: PopupKind.allCases.map { ($0, Card()) })
    }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    @discardableResult private func open(_ k: PopupKind, onCancel: (() -> Void)? = nil) -> Bool {
        popups.open(k, card: cards[k]!, onCancel: onCancel) { NSView() }
    }
    /// Ana kuyruktaki işler (kartın açılış animasyonu, pencerenin geç kalkması) çalışsın
    private func spin(_ s: Double = 0.3) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    private var charTop: CGFloat { host.petFrame.minY + kFootPad + host.headHeight + 6 }

    // MARK: Yerleşim

    func testSitsCenteredAboveThePet() {
        let p = Popups.place(CGSize(width: 352, height: 526), pet: host.petFrame, charTop: charTop, visible: host.visible)
        XCTAssertEqual(p.frame, NSRect(x: 824, y: 220, width: 352, height: 526))
        XCTAssertEqual(p.frame.midX, host.petFrame.midX, "karakterin tam üstünde")
        XCTAssertEqual(p.frame.minY + kCardPad, charTop, "kartın altı (ok) başın hemen üstünde")
        XCTAssertEqual(p.tail, 0)
    }

    func testStaysInsideTheVisibleFrameOnBothSides() {
        let size = CGSize(width: 352, height: 526), card = size.width - kCardPad * 2
        let screen = CGRect(x: 3000, y: 0, width: 1920, height: 1055)         // sağdaki ikinci ekran, Dock yok
        var pet = host.petFrame
        pet.origin.x = 3000 - 90                                               // karakterin ortası ekranın sol kenarından 10 pt içeride
        var p = Popups.place(size, pet: pet, charTop: charTop, visible: screen)
        XCTAssertEqual(p.frame.minX + kCardPad, screen.minX + 4, "kart sol kenardan 4 pt içeride")
        XCTAssertEqual(p.tail, -(card / 2 - 26), "ok karakteri gösterir ama kartın köşesinden taşmaz")
        pet.origin.x = 4920 - 110                                              // ortası sağ kenardan 10 pt içeride
        p = Popups.place(size, pet: pet, charTop: charTop, visible: screen)
        XCTAssertEqual(p.frame.maxX - kCardPad, screen.maxX - 4, "kart sağ kenardan 4 pt içeride")
        XCTAssertEqual(p.tail, card / 2 - 26)
        pet.origin.x = 3800                                                    // ortada: kaydırma yok
        p = Popups.place(size, pet: pet, charTop: charTop, visible: screen)
        XCTAssertEqual(p.frame.midX, pet.midX)
        XCTAssertEqual(p.tail, 0)
    }

    func testShrinksUnderTheTopOfTheScreen() {
        let size = CGSize(width: 324, height: 960), top = host.visible.maxY
        // başın üstünde 960 pt yok: pencere boşluk kadar, kartın tepesi menü çubuğunun altında
        var p = Popups.place(size, pet: host.petFrame, charTop: 900, visible: host.visible)
        XCTAssertEqual(p.frame.height, top - 900 + kCardPad * 2)
        XCTAssertEqual(p.frame.maxY - kCardPad, top)
        XCTAssertEqual(p.frame.minY + kCardPad, 900)
        // boşluk 280'den azsa pencere 280 kalır, ekranın tepesine dayanır (içerik kayar)
        p = Popups.place(size, pet: host.petFrame, charTop: 1100, visible: host.visible)
        XCTAssertEqual(p.frame.height, 280)
        XCTAssertEqual(p.frame.maxY - kCardPad, top, "ekranın tepesinden taşmaz")
        // yer varsa en fazla kendi boyu
        p = Popups.place(size, pet: host.petFrame, charTop: 100, visible: host.visible)
        XCTAssertEqual(p.frame.height, 960)
    }

    func testFollowsThePet() {
        open(.chat)
        let w = windows[0], chat = cards[.chat]!
        XCTAssertEqual(w.frame, NSRect(x: 1000 - 181, y: charTop - kCardPad, width: 362, height: 520), "açılırken yerinde")
        XCTAssertEqual(w.resized, 0)
        host.petFrame.origin.x += 300
        popups.follow()
        XCTAssertEqual(w.frame.midX, host.petFrame.midX, "karakter yürüyünce panel de gider")
        XCTAssertEqual(chat.tailX, 0)
        host.petFrame.origin.x = -40                                           // ekranın soluna dayandı: panel durur, ok karakteri gösterir
        popups.follow()
        XCTAssertEqual(w.frame.minX + kCardPad, 4)
        XCTAssertLessThan(chat.tailX, 0)
        host.petFrame.origin.y = 900                                           // ekranın tepesine yaklaştı: pencere kısalır
        popups.follow()
        XCTAssertEqual(w.resized, 1)
        XCTAssertEqual(w.frame.maxY - kCardPad, host.visible.maxY)
        popups.close(.chat)
        host.petFrame.origin.x = 2000
        let before = w.frame
        popups.follow()
        XCTAssertEqual(w.frame, before, "kapalı panel taşınmaz")
    }

    // MARK: Aynı anda tek panel

    func testOpeningOnePanelClosesTheOther() {
        XCTAssertTrue(open(.settings))
        spin()
        XCTAssertEqual(cards[.settings]!.shown, true)
        XCTAssertTrue(open(.chat))
        XCTAssertEqual(popups.current, .chat)
        XCTAssertEqual(host.closed, [.settings], "ayarlar kendi kapanışıyla kapanır")
        XCTAssertEqual(cards[.settings]!.shown, false)
        XCTAssertEqual(unwatched, [1], "ayarların dışarı tıklama izleyicisi kalkar")
        XCTAssertNil(popups.window(.settings))
        XCTAssertTrue(popups.window(.chat) === windows[1])
        XCTAssertTrue(windows[1].front && windows[1].key)
        spin()
        XCTAssertTrue(windows[0].out, "kapanış animasyonundan sonra pencere kalkar")
        XCTAssertFalse(windows[1].out)
        XCTAssertEqual(cards[.chat]!.shown, true)
        // hepsini sırayla aç: her seferinde yalnız sonuncusu açık
        for k in PopupKind.allCases { open(k) }
        XCTAssertEqual(popups.current, PopupKind.allCases.last)
        XCTAssertEqual(host.closed, [.settings, .chat] + PopupKind.allCases.dropLast(), "açık olan (sohbet), sonra sırayla sonuncudan öncekiler")
        XCTAssertEqual(clicks.count, 1, "tek izleyici: açık olanınki")
    }

    func testOpeningTheOpenPanelAgainDoesNothing() {
        var prepared = 0
        let card = cards[.clipboard]!
        XCTAssertTrue(popups.open(.clipboard, card: card) { prepared += 1; return NSView() })
        XCTAssertFalse(popups.open(.clipboard, card: card) { prepared += 1; return NSView() })
        XCTAssertEqual(prepared, 1)
        XCTAssertEqual(windows.count, 1)
        XCTAssertEqual(host.opened, [.clipboard])
        XCTAssertEqual(host.closed, [])
    }

    // MARK: Kapanma

    func testPetClickClosesWhicheverPanelIsOpen() {
        XCTAssertFalse(popups.dismiss(), "panel yoksa tıklama karaktere gider (menü, sürükleme)")
        XCTAssertEqual(host.closed, [])
        for k in PopupKind.allCases {
            open(k)
            XCTAssertTrue(popups.dismiss(), "\(k): tıklama yalnız paneli kapatır")
            XCTAssertNil(popups.current)
            XCTAssertEqual(host.closed.last, k)
            XCTAssertFalse(popups.dismiss())
        }
        XCTAssertEqual(host.closed, PopupKind.allCases)
    }

    func testOutsideClickAndEscClose() {
        open(.drop)
        clicks.values.first!()                                                 // başka bir uygulamaya tıklandı
        XCTAssertNil(popups.current)
        XCTAssertEqual(host.closed, [.drop])
        open(.settings)
        windows.last!.cancel()                                                 // Esc
        XCTAssertNil(popups.current)
        XCTAssertEqual(host.closed, [.drop, .settings])
        var escaped = 0
        open(.visit, onCancel: { escaped += 1 })                               // ziyaret: Esc önce GIF seçicisinden geri
        windows.last!.cancel()
        XCTAssertEqual(escaped, 1)
        XCTAssertEqual(popups.current, .visit)
    }

    func testClosingRemovesExtraMonitors() {
        open(.visit)
        popups.watch(99)                                                       // ziyaretin ⌘V izleyicisi
        popups.watch(nil)
        popups.close(.visit)
        XCTAssertEqual(Set(unwatched), [1, 99])
        XCTAssertFalse(popups.close(.visit), "ikinci kapanış bir şey yapmaz")
        XCTAssertEqual(host.closed, [.visit])
    }

    // MARK: Panellere özgü durum

    func testSettingsTabIsRemembered() {
        let standard = UserDefaults.standard.string(forKey: "settingsTab")
        let m = SettingsModel()
        popups.rememberTab(of: m)
        XCTAssertEqual(m.tab, .general, "ilk açılış")
        m.tab = .reminders
        XCTAssertEqual(defaults.string(forKey: "settingsTab"), "reminders")
        let again = SettingsModel(), later = Popups(defaults: defaults)       // uygulama yeniden açıldı
        later.rememberTab(of: again)
        XCTAssertEqual(again.tab, .reminders)
        defaults.set("yok-boyle-sekme", forKey: "settingsTab")
        let broken = SettingsModel()
        Popups(defaults: defaults).rememberTab(of: broken)
        XCTAssertEqual(broken.tab, .general)
        XCTAssertEqual(UserDefaults.standard.string(forKey: "settingsTab"), standard, "gerçek ayarlara yazılmaz")
    }

    func testDropResultStaysUnseenUntilTheDropPanelOpens() {
        popups.dropDone()
        XCTAssertTrue(popups.dropUnseen, "panel kapalıyken bitti: karakter \"hazır\" der")
        open(.settings)
        XCTAssertTrue(popups.dropUnseen, "başka panel saymaz")
        open(.drop)
        XCTAssertFalse(popups.dropUnseen)
        popups.dropDone()
        XCTAssertFalse(popups.dropUnseen, "açık panelde görüldü")
        popups.close(.drop)
        XCTAssertFalse(popups.dropUnseen)
    }

    func testClipboardIsPolledEveryHalfSecond() {
        var interval: TimeInterval?, fire: (() -> Void)?, polls = 0
        popups.repeating = { i, f in interval = i; fire = f; return Timer(timeInterval: 1, repeats: false) { _ in } }
        popups.pollClipboard { polls += 1 }
        XCTAssertEqual(interval, 0.5)
        fire?(); fire?()
        XCTAssertEqual(polls, 2)
    }
}
