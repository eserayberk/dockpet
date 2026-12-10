import ImageIO
import Network
import XCTest
@testable import DockPet

/// Ziyaret oturumu: sahte saat, sahte ağ (bağlantı açmaz), görsel etkileri kaydeden sahte ev sahibi,
/// geçici ayar deposu (kullanıcının ayarlarına dokunmaz)
final class VisitSessionTests: XCTestCase {
    private final class Net: VisitLink {
        var onPeers: ([VisitPeer]) -> Void = { _ in }
        var onVisit: (VisitMsg, NWEndpoint.Host?) -> VisitMsg = { _, _ in VisitMsg(t: "no") }
        var port: UInt16? = 47474
        var sent: [(msg: VisitMsg, to: NWEndpoint, timeout: Double)] = []
        var reply: ((VisitMsg?) -> Void)?
        var manual: [String] = [], offered: [URL] = []
        func start(name: String) {}
        func addManual(_ ip: String) { manual.append(ip) }
        func removeManual(_ ip: String) { manual.removeAll { $0 == ip } }
        func offer(_ url: URL, size: Int64) -> String { offered.append(url); return "anahtar" }
        func send(_ m: VisitMsg, to ep: NWEndpoint, timeout: Double, reply: @escaping (VisitMsg?) -> Void) {
            sent.append((m, ep, timeout))
            self.reply = reply
        }
        func fetch(_ f: VisitFile, to dest: URL, progress: @escaping (Double) -> Void, done: @escaping (String?) -> Void) {
            XCTFail("dosya istenmemeli")
        }
    }

    /// Karakterin penceresi x 900…1140 (ortası 1020: sol kenar daha yakın), ayak 80; ekran 3000 pt, yanında başka ekran yok
    private final class Host: VisitHost {
        var petFrame = NSRect(x: 900, y: 56, width: 240, height: 230)
        var screen = CGRect(x: 0, y: 0, width: 3000, height: 1200)
        var dragging = false, hasBomb = false, rudeOn = true
        func visitScreen(for f: NSRect) -> (frame: CGRect, openL: Bool, openR: Bool) { (screen, false, false) }
        func visitGround(_ screen: CGRect) -> CGFloat { 56 }
        var flashes: [String] = [], cues: [VisitCue] = [], ticks: [(t: Double, waiting: Bool)] = []
        /// her karedeki yürüyüş dışındakiler
        var events: [VisitCue] { cues.filter { if case .walk = $0 { return false } else { return true } } }
        func infoFlash(_ text: String, _ color: UInt32, _ until: CFTimeInterval) { flashes.append(text) }
        func visitCue(_ c: VisitCue, now: CFTimeInterval) { cues.append(c) }
        func guestTick(_ gu: Guest, t: Double, waiting: Bool, dt: CGFloat, now: CFTimeInterval) { ticks.append((t, waiting)) }
    }

    private static let port = NWEndpoint.Port(rawValue: kVisitPort)!
    private let ali = VisitPeer(id: "a", name: "Ali'nin Mac'i", endpoint: .hostPort(host: "10.0.0.2", port: VisitSessionTests.port), isSelf: false, manual: false,
                                  build: kVisitBuild)
    private let ayse = VisitPeer(id: "b", name: "Ayşe'nin Mac'i", endpoint: .hostPort(host: "10.0.0.3", port: VisitSessionTests.port), isSelf: false, manual: false,
                                  build: kVisitBuild)
    private let me = VisitPeer(id: "self", name: "Bu Mac (test)", endpoint: .hostPort(host: "127.0.0.1", port: VisitSessionTests.port), isSelf: true, manual: false)

    private var suite: String!, defaults: UserDefaults!, host: Host!, net: Net!, visits: VisitSession!
    private var t: CFTimeInterval = 1000, f = NSRect.zero
    private let dt = 1.0 / 60

    override func setUp() {
        suite = "dockpet.test.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        reset()
    }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    /// Aynı ayar deposuyla yeni oturum (uygulama yeniden açıldı)
    private func reset() {
        host = Host()
        net = Net()
        visits = VisitSession(net: net, defaults: defaults, clock: { [unowned self] in t })
        visits.host = host
        visits.loadGIF = { _, _ in XCTFail("KLIPY'den indirilmemeli") }
        visits.shareGIF = { _, _ in XCTFail("KLIPY'ye bildirilmemeli") }
        f = host.petFrame
    }

    /// 60 fps; `f` karakterin penceresi
    private func run(_ seconds: Double) {
        for _ in 0..<Int((seconds * 60).rounded()) { t += dt; visits.update(now: t, dt: CGFloat(dt), f: &f) }
    }
    private func guestLeaves() {
        let limit = t + 60
        while visits.guest != nil && t < limit { run(dt) }
    }
    private func visit(_ act: String? = "wave", from: String? = "Ali", move: String? = nil, char: String? = nil, text: String? = nil) -> VisitMsg {
        VisitMsg(t: "visit", from: from, act: act, text: text, char: char, move: move)
    }
    private func receive(_ m: VisitMsg) -> VisitMsg { visits.receive(m) }
    private func ack(_ dur: Double = 5) { net.reply?(VisitMsg(t: "ack", dur: dur)) }

    /// 2×2 PNG
    private static func png() -> Data? {
        guard let ctx = CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let im = ctx.makeImage() else { return nil }
        let out = NSMutableData()
        guard let dst = CGImageDestinationCreateWithData(out, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dst, im, nil)
        return CGImageDestinationFinalize(dst) ? out as Data : nil
    }

    // MARK: Gelen ziyaret

    func testAcceptsAVisitAndSaysHowLongTheGuestStays() throws {
        let r = receive(visit(char: "fox", text: "Merhaba\ndünya"))
        XCTAssertEqual(r.t, "ack")
        let g = try XCTUnwrap(visits.guest)
        XCTAssertEqual(r.dur ?? 0, g.total + 0.3, accuracy: 1e-9)
        XCTAssertEqual(g.act, .wave)
        XCTAssertEqual(g.from, "Ali")
        XCTAssertEqual(g.text, "Merhaba dünya")
        XCTAssertEqual(g.s.charOverride, .fox)
        XCTAssertEqual(g.startAt, t, "gecikme yok: hemen yola çıkar")
        XCTAssertFalse(g.shakeOnly)
    }

    func testRefusesWhatItCannotUnderstand() {
        var future = visit()
        future.v = 2
        for m in [future, VisitMsg(t: "ack", from: "Ali", act: "wave"), visit("boyleBirSeyYok"), visit(nil)] {
            XCTAssertEqual(receive(m).reason, "Anlaşılmayan istek")
        }
        XCTAssertEqual(receive(visit(from: nil)).reason, "Adsız ziyaret")
        XCTAssertEqual(receive(visit(from: "  \n ")).reason, "Adsız ziyaret")
        XCTAssertNil(visits.guest)
        XCTAssertEqual(visits.model.recent, [], "reddedilen son gelenlere yazılmaz")
    }

    func testSpecialMoveFromAnotherCharacterPlaysItsFallback() {
        XCTAssertEqual(receive(visit("dance", move: "tantrum", char: "fox")).t, "ack")
        XCTAssertEqual(visits.guest?.act, .dance)
    }

    func testVisitorsOffRefusesAndSettingsAreRemembered() {
        XCTAssertTrue(visits.visitorsOn)
        XCTAssertFalse(visits.voiceOn, "sesli sözler varsayılan kapalı")
        visits.visitorsOn = false
        visits.voiceOn = true
        XCTAssertEqual(receive(visit()).reason, "Ziyaretçi kabul etmiyor 🚪")
        XCTAssertTrue(defaults.bool(forKey: "visitorsOff"))
        reset()
        XCTAssertFalse(visits.visitorsOn, "uygulama yeniden açılınca da kapalı")
        XCTAssertTrue(visits.voiceOn)
        visits.visitorsOn = true
        XCTAssertEqual(receive(visit()).t, "ack")
    }

    func testBlockedNameIsRefusedAndRemembered() {
        visits.toggleBlock("Ali")
        XCTAssertEqual(visits.model.blocked, ["Ali"])
        XCTAssertEqual(defaults.stringArray(forKey: "visitBlocked"), ["Ali"])
        XCTAssertEqual(receive(visit()).reason, "Seni engellemiş 🚫")
        XCTAssertEqual(receive(visit(from: "Ayşe")).t, "ack", "yalnız o ad")
        XCTAssertEqual(visits.model.recent, ["Ayşe"])
        guestLeaves()
        reset()
        XCTAssertEqual(visits.model.blocked, ["Ali"], "uygulama yeniden açılınca da engelli")
        XCTAssertEqual(receive(visit()).reason, "Seni engellemiş 🚫")
        visits.toggleBlock("Ali")
        XCTAssertEqual(visits.model.blocked, [])
        XCTAssertEqual(defaults.stringArray(forKey: "visitBlocked"), [])
        XCTAssertEqual(receive(visit()).t, "ack")
    }

    func testOneGuestAtATime() {
        XCTAssertEqual(receive(visit()).t, "ack")
        XCTAssertEqual(receive(visit(from: "Ayşe")).reason, "Şu an başka bir misafiri var, birazdan dene")
        XCTAssertEqual(visits.guest?.from, "Ali")
    }

    func testHoldingTheBombRefusesASecondBomb() {
        host.hasBomb = true
        XCTAssertEqual(receive(visit("bomb")).reason, "Elinde zaten bomba var 💣")
        XCTAssertEqual(receive(visit("wave")).t, "ack", "bomba dışında gelinebilir")
    }

    func testSameNameOnlyOnceEveryEightSecondsExceptTheBomb() {
        host.screen = CGRect(x: 0, y: 0, width: 700, height: 900)        // dar ekran: misafir 8 sn dolmadan gider
        host.petFrame.origin.x = 230
        let t0 = t
        XCTAssertEqual(receive(visit()).t, "ack")
        guestLeaves()
        XCTAssertLessThan(t - t0, 7)
        XCTAssertEqual(receive(visit("heart")).reason, "Biraz bekle, daha yeni geldin 😅")
        XCTAssertEqual(receive(visit("bomb")).t, "ack", "bomba oyunu beklemez")
        let t1 = t
        guestLeaves()
        t = t1 + 7.9
        XCTAssertEqual(receive(visit("heart")).reason, "Biraz bekle, daha yeni geldin 😅", "bomba da sayılır")
        t = t1 + 8
        XCTAssertEqual(receive(visit("heart")).t, "ack")
    }

    func testRudeOffTurnsNahAndFingerIntoAFistShake() {
        host.rudeOn = false
        for (i, act) in ["nah", "finger"].enumerated() {
            XCTAssertEqual(receive(visit(act, from: "Ali\(i)")).t, "ack")
            XCTAssertEqual(visits.guest?.act, .fist)
            XCTAssertEqual(visits.guest?.shakeOnly, true, "yumruk yalnız sallanır")
            guestLeaves()
        }
        XCTAssertEqual(receive(visit("fist", from: "Can")).t, "ack")
        XCTAssertEqual(visits.guest?.shakeOnly, false, "gerçek yumruk atılır")
        guestLeaves()
        host.rudeOn = true
        XCTAssertEqual(receive(visit("nah", from: "Deniz")).t, "ack")
        XCTAssertEqual(visits.guest?.act, .nah)
        XCTAssertEqual(visits.guest?.shakeOnly, false)
    }

    func testRecentVisitorsNewestFirstAtMostFiveAndRemembered() {
        for n in ["A", "B", "C", "D", "E", "F"] {
            XCTAssertEqual(receive(visit(from: n)).t, "ack")
            guestLeaves()
        }
        XCTAssertEqual(visits.model.recent, ["F", "E", "D", "C", "B"])
        XCTAssertEqual(receive(visit(from: "D")).t, "ack")
        XCTAssertEqual(visits.model.recent, ["D", "F", "E", "C", "B"], "yeniden gelen başa geçer, iki kez yazılmaz")
        XCTAssertEqual(defaults.stringArray(forKey: "visitRecent"), ["D", "F", "E", "C", "B"])
        reset()
        XCTAssertEqual(visits.model.recent, ["D", "F", "E", "C", "B"], "uygulama yeniden açılınca da")
    }

    func testFileGiftNeedsTheSendersAddressAndAFairSize() throws {
        var m = VisitMsg(t: "visit", from: "Ali", act: "gift", fname: "rapor.pdf", fsize: 48_000, fid: "anahtar", fport: 50_000)
        XCTAssertEqual(visits.receive(m).reason, "Dosyayı kabul edemedim (en fazla 100 MB)", "adres bilinmiyor")
        m.fsize = kVisitFileMax + 1
        XCTAssertEqual(visits.receive(m, host: "10.0.0.2").reason, "Dosyayı kabul edemedim (en fazla 100 MB)")
        m.fsize = 48_000
        XCTAssertEqual(visits.receive(m, host: "10.0.0.2").t, "ack")
        guard case .file(let file)? = visits.guest?.gift else { return XCTFail("misafir dosyayı getirir") }
        XCTAssertEqual(file.name, "rapor.pdf")
        XCTAssertEqual(file.token, "anahtar")
        XCTAssertEqual(file.src, NWEndpoint.hostPort(host: "10.0.0.2", port: 50_000), "⬇︎'ye basınca gönderenden istenir")
    }

    func testGIFOnlyFromKlipyAndALateOneShowsOverTheHost() throws {
        XCTAssertEqual(receive(VisitMsg(t: "visit", from: "Ali", act: "wave", gif: "https://example.com/a.gif")).reason,
                       "GIF adresi kabul edilmedi")
        var load: ((Data?) -> Void)?
        visits.loadGIF = { u, done in XCTAssertEqual(u.host, "static.klipy.com"); load = done }
        XCTAssertEqual(receive(VisitMsg(t: "visit", from: "Ali", act: "wave", gif: "https://static.klipy.com/a.gif")).t, "ack")
        let png = try XCTUnwrap(Self.png())
        load?(png)
        guard case .image(let im)? = visits.guest?.gift else { return XCTFail("hareketinden önce geldi: misafir bırakır") }
        XCTAssertEqual(im.remote?.absoluteString, "https://static.klipy.com/a.gif")
        XCTAssertTrue(host.events.isEmpty)
        visits.guest?.fired.insert(1)                                   // misafir hareketine başladı
        load?(png)
        XCTAssertEqual(host.events, [.lateGift(.image(im), from: "Ali")])
    }

    // MARK: Misafirin zaman çizelgesi

    func testGuestLeavesWithGoodbyeOnlyIfCute() throws {
        XCTAssertEqual(receive(visit("heart")).t, "ack")
        let total = try XCTUnwrap(visits.guest).total
        run(total - 0.1)
        XCTAssertNotNil(visits.guest)
        XCTAssertFalse(host.ticks.contains { $0.waiting })
        run(0.2)
        XCTAssertNil(visits.guest)
        XCTAssertEqual(host.events, [.guestLeft])
        XCTAssertEqual(host.flashes.last, "Güle güle Ali 👋")
        XCTAssertEqual(receive(visit("slap", from: "Ayşe")).t, "ack")
        guestLeaves()
        XCTAssertEqual(host.flashes.last, "Hıh, gitti… 😤")
    }

    func testGuestWaitsBesideAnAbsentHost() throws {
        visits.peersChanged([ali])
        visits.send(.wave)
        ack()
        XCTAssertEqual(receive(visit(from: "Ayşe")).t, "ack")
        let g = try XCTUnwrap(visits.guest)
        while visits.outgoing != nil { run(dt) }
        let home = t
        let waits = host.ticks.filter(\.waiting)
        XCTAssertFalse(waits.isEmpty, "ev sahibi daha dönmemişken vardı")
        XCTAssertTrue(waits.allSatisfy { abs($0.t - g.enterT) < 1e-9 }, "dönene kadar hareketine başlamaz")
        guestLeaves()
        XCTAssertEqual(t - home, g.actT + g.exitT, accuracy: 0.05, "dönünce hareketini yapıp gider")
    }

    /// Ziyaret yalnız aynı derlemeler arasında: eski ya da farklı sürümden gelen reddedilir, nedeni gönderende görünür
    func testOnlyTheSameBuildIsLetIn() {
        var old = visit(); old.ver = nil
        XCTAssertEqual(receive(old).reason, "DockPet'in eski bir sürümde. Ziyaret için güncelle (kendiliğinden 30 dakika içinde güncellenir)")
        var other = visit(); other.ver = "0.1"
        XCTAssertEqual(receive(other).t, "no")
        XCTAssertNil(visits.guest)
        XCTAssertEqual(receive(visit()).t, "ack", "aynı derleme; reddedilenler bekleme süresine sayılmaz")
    }

    // MARK: Giden ziyaret

    /// Bonjour'da farklı sürüm duyurana gidilmez: ağa bir şey gitmez, durum satırı nedenini söyler. IP ile eklenende karşı denetler
    func testDoesNotSetOffToADifferentBuild() {
        let eski = VisitPeer(id: "c", name: "Can", endpoint: .hostPort(host: "10.0.0.4", port: Self.port), isSelf: false, manual: false)
        visits.peersChanged([eski])
        visits.send(.wave)
        XCTAssertTrue(net.sent.isEmpty)
        XCTAssertEqual(visits.model.status?.text, "Karşıdaki DockPet eski bir sürümde. O güncellenince ziyaret edebilirsin")
        let ip = VisitPeer(id: "ip:10.0.0.5", name: "10.0.0.5", endpoint: .hostPort(host: "10.0.0.5", port: Self.port), isSelf: false, manual: true)
        visits.peersChanged([ip])
        visits.send(.wave)
        XCTAssertEqual(net.sent.count, 1)
        XCTAssertEqual(net.sent.first?.msg.ver, kVisitBuild, "karşı taraf sürümü buradan denetler")
    }

    func testNeedsAPeerAndOneVisitAtATime() {
        visits.send(.wave)
        XCTAssertTrue(net.sent.isEmpty)
        XCTAssertEqual(visits.model.status?.text, "Önce kime gideceğini seç")
        XCTAssertTrue(host.cues.isEmpty)
        visits.peersChanged([ali])
        visits.send(.wave)
        visits.send(.heart)
        XCTAssertEqual(net.sent.count, 1, "cevap gelmeden ikincisi gitmez")
        ack()
        visits.send(.heart)
        XCTAssertEqual(net.sent.count, 1, "yoldayken ikincisi gitmez")
    }

    func testWhatIsSent() throws {
        visits.peersChanged([ali])
        visits.model.text = "  Merhaba\ndünya  "
        visits.send(.wave)
        let s = try XCTUnwrap(net.sent.first)
        XCTAssertEqual(s.msg.v, 1)
        XCTAssertEqual(s.msg.t, "visit")
        XCTAssertEqual(s.msg.from, VisitNames.me)
        XCTAssertNotNil(s.msg.id)
        XCTAssertEqual(s.msg.text, "Merhaba dünya")
        XCTAssertEqual(s.msg.char, gChar.rawValue)
        XCTAssertEqual(s.msg.delay ?? 0, 0.22 + 1144 / 520, accuracy: 1e-6, "karşıdaki misafir, bu karakter ekrandan çıkınca yola çıkar")
        XCTAssertEqual(s.to, ali.endpoint)
        XCTAssertEqual(s.timeout, 2.5)
        XCTAssertNil(s.msg.img); XCTAssertNil(s.msg.gif); XCTAssertNil(s.msg.fname); XCTAssertNil(s.msg.fid); XCTAssertNil(s.msg.snd); XCTAssertNil(s.msg.yt)
        XCTAssertTrue(visits.model.sending)
        XCTAssertEqual(visits.model.status?.text, "Ali'nin Mac'i bağlanıyor…")
        XCTAssertEqual(host.cues, [.leave])
        net.reply?(nil)
        visits.model.text = "   "
        visits.send(.wave)
        XCTAssertNil(net.sent.last?.msg.text, "boş söz gitmez")
    }

    func testActIsTheFallbackForOldVersionsAndMoveOnlyForNewMoves() {
        visits.peersChanged([ali])
        let cases: [(VisitAction, String, String?)] = [(.wave, "wave", nil), (.fist, "fist", nil), (.highFive, "wave", "highFive"),
                                                       (.bomb, "pie", "bomb"), (.tantrum, "dance", "tantrum")]
        for (act, old, new) in cases {
            visits.send(act)
            XCTAssertEqual(net.sent.last?.msg.act, old, "\(act.rawValue)")
            XCTAssertEqual(net.sent.last?.msg.move, new, "\(act.rawValue)")
            XCTAssertEqual(net.sent.last?.msg.char, gChar.rawValue)
            net.reply?(nil)
        }
        XCTAssertEqual(net.sent.count, cases.count)
    }

    func testGiftsTravelWithTheVisit() throws {
        visits.peersChanged([ali])
        visits.model.image = VisitImage(data: Data([1, 2, 3]), ext: "png", name: "kedi", px: CGSize(width: 1, height: 1))
        visits.send(.gift)
        XCTAssertEqual(net.sent.last?.msg.img, Data([1, 2, 3]))
        XCTAssertEqual(net.sent.last?.timeout, 20, "resim satırda gider: yavaş ağa süre")
        XCTAssertEqual(visits.model.status?.text, "Ali'nin Mac'i hediye götürülüyor… 🎁")
        net.reply?(nil)
        XCTAssertEqual(visits.model.status?.text, "Ulaşamadım 😕 (aynı Wi-Fi? karşıdaki DockPet bunu alabilecek kadar güncel mi?)")
        XCTAssertTrue(visits.model.hasAttachment, "gidemeyince hediye alanda kalır")

        visits.model.image?.remote = URL(string: "https://static.klipy.com/a.gif")
        visits.send(.gift)
        XCTAssertNil(net.sent.last?.msg.img, "KLIPY GIF'inin kopyası gitmez")
        XCTAssertEqual(net.sent.last?.msg.gif, "https://static.klipy.com/a.gif")
        XCTAssertEqual(net.sent.last?.timeout, 2.5)
        net.reply?(nil)

        let u = URL(fileURLWithPath: "/tmp/rapor.pdf")
        visits.model.clearAttachment()
        visits.model.file = VisitFile(name: "rapor.pdf", size: 48_000, peek: "Özet", url: u)
        visits.send(.gift)
        let m = try XCTUnwrap(net.sent.last?.msg)
        XCTAssertEqual(m.fname, "rapor.pdf"); XCTAssertEqual(m.fsize, 48_000); XCTAssertEqual(m.peek, "Özet")
        XCTAssertEqual(m.fid, "anahtar"); XCTAssertEqual(m.fport, 47474)
        XCTAssertEqual(net.offered, [u], "dosya okunmaz, yalnız teklif edilir")
        XCTAssertEqual(net.sent.last?.timeout, 2.5, "dosya ayrı bağlantıyla akar")
        ack()
        XCTAssertFalse(visits.model.hasAttachment, "götürülen hediye alanda kalmaz")
    }

    func testUnreachableStaysHome() {
        visits.peersChanged([ali])
        visits.send(.wave)
        net.reply?(nil)
        XCTAssertFalse(visits.model.sending)
        XCTAssertNil(visits.outgoing)
        XCTAssertEqual(visits.model.status?.text, "Ulaşamadım 😕 (ağ izni ya da aynı Wi-Fi?)")
        XCTAssertEqual(visits.model.status?.bad, true)
        XCTAssertEqual(host.flashes, ["Ulaşamadım 😕 (ağ izni ya da aynı Wi-Fi?)"])
        XCTAssertEqual(host.cues, [.leave, .unreachable])
        visits.send(.wave)
        net.reply?(VisitMsg(t: "no", reason: "Seni engellemiş 🚫"))
        XCTAssertEqual(visits.model.status?.text, "Seni engellemiş 🚫", "karşının nedeni")
        for bad in [VisitMsg(t: "ack"), VisitMsg(t: "ack", dur: 0), VisitMsg(t: "ack", dur: 60)] {
            visits.send(.wave)
            net.reply?(bad)
            XCTAssertNil(visits.outgoing)
        }
        run(5)
        XCTAssertEqual(f, host.petFrame, "yerinden kıpırdamaz")
    }

    func testWalksOutStaysAwayAndComesBack() throws {
        visits.peersChanged([ali])
        visits.model.text = "Selam"
        visits.send(.wave)
        XCTAssertNil(visits.outgoing, "karşıdan tamam gelmeden yola çıkmaz")
        ack(5)
        let o = try XCTUnwrap(visits.outgoing)
        XCTAssertEqual(o.dir, -1, "yakın kenar: sol")
        XCTAssertEqual(o.homeX, 900)
        XCTAssertEqual(o.to, "Ali'nin Mac'i")
        XCTAssertEqual(host.events, [.leave, .setOff])
        XCTAssertEqual(host.flashes, ["Ali'nin Mac'i yolundayım! 🏃"])
        XCTAssertEqual(visits.model.status?.text, "Yola çıktı: Ali'nin Mac'i 🏃")
        XCTAssertEqual(visits.model.text, "", "gönderilen söz alanda kalmaz")
        run(0.2)
        XCTAssertEqual(f.minX, 900, "kart kapanırken yerinde bekler")
        run(2.3)                                                        // 520 pt/sn: 1142 pt'yi ~2.2 sn'de alır
        XCTAssertEqual(visits.outgoing?.phase, 1)
        XCTAssertLessThan(f.maxX, -2)
        XCTAssertEqual(host.events.last, .gone)
        run(4.8)
        XCTAssertEqual(visits.outgoing?.phase, 1, "karşıda kalır: yol + misafirliğin süresi")
        run(0.2)
        XCTAssertEqual(visits.outgoing?.phase, 2)
        XCTAssertEqual(host.events.last, .back(NSPoint(x: -242, y: 56)), "çıktığı kenardan döner")
        run(2.3)
        XCTAssertNil(visits.outgoing)
        XCTAssertEqual(f.origin, NSPoint(x: 900, y: 56))
        XCTAssertEqual(host.events, [.leave, .setOff, .gone, .back(NSPoint(x: -242, y: 56)), .home(NSPoint(x: 900, y: 56))])
        let facing = host.cues.compactMap { c -> CGFloat? in if case .walk(let d, _) = c { return d } else { return nil } }
        XCTAssertEqual(facing.first, -1)
        XCTAssertEqual(facing.last, 1, "dönerken eve bakar")
    }

    func testHidesAndLeavesAnywayIfHeldAtTheEdge() {
        visits.peersChanged([ali])
        visits.send(.wave)
        ack(5)
        let t0 = t
        while visits.outgoing?.phase == 0 && t < t0 + 10 { f = host.petFrame; run(dt) }    // bir şey pencereyi yerinde tutuyor
        XCTAssertEqual(t - t0, 0.22 + 2.2 + 1, accuracy: 0.02, "çıkamasa da 1 sn sonra gizlenip yola çıkar")
        XCTAssertEqual(host.events.last, .gone)
    }

    func testNoTripIfPickedUpWhileWaitingForTheAnswer() {
        visits.peersChanged([ali])
        visits.model.text = "Selam"
        visits.send(.wave)
        host.dragging = true
        ack()
        XCTAssertNil(visits.outgoing)
        XCTAssertEqual(visits.model.text, "Selam")
        XCTAssertEqual(host.events, [.leave])
    }

    func testVisitingThisMacSendsACopyAndStaysHome() throws {
        visits.peersChanged([me])
        XCTAssertNil(visits.model.selected, "kendisi kendiliğinden seçilmez")
        visits.model.selected = "self"
        visits.send(.wave)
        let m = try XCTUnwrap(net.sent.first?.msg)
        XCTAssertEqual(m.delay, 0, "kopyası hemen yola çıkar")
        XCTAssertEqual(visits.model.status?.text, "Bu Mac bağlanıyor…")
        net.reply?(visits.receive(m))                                   // gerçek ağda olduğu gibi kendi kapısına gelir
        XCTAssertNil(visits.outgoing)
        XCTAssertEqual(visits.guest?.from, VisitNames.clean(VisitNames.me, max: 24))
        XCTAssertEqual(host.flashes, ["Kopyam geliyor 👀"])
        XCTAssertEqual(host.events, [.leave, .setOff])
    }

    func testHoldingTheBombOnlyTheBombCanBeSentAndItIsPassedOn() {
        visits.peersChanged([ali])
        host.hasBomb = true
        visits.send(.wave)
        XCTAssertTrue(net.sent.isEmpty)
        XCTAssertEqual(visits.model.status?.text, "Önce bombadan kurtul: Bombayı birine at 💣")
        visits.send(.bomb)
        XCTAssertEqual(net.sent.count, 1)
        ack(4)
        XCTAssertEqual(host.events, [.leave, .bombPassed, .setOff])
        XCTAssertEqual(host.flashes, ["Kurtuldum! 😅 Bomba Ali'nin Mac'i tarafında", "Ali'nin Mac'i yolundayım! 🏃",
                                      "Kurtuldum! 😅 Bomba Ali'nin Mac'i tarafında"])
    }

    // MARK: Panel

    func testPeerListKeepsAValidSelectionAndAddsIPs() {
        visits.peersChanged([ali, ayse, me])
        XCTAssertNil(visits.model.selected, "birden çok Mac varken kendiliğinden seçilmez")
        visits.model.selected = "b"
        visits.peersChanged([ali, me])
        XCTAssertEqual(visits.model.selected, "a", "seçilen Mac gidince kalan tek Mac seçilir")
        visits.model.ip = "  "
        visits.model.showIP = true
        visits.addIP()
        XCTAssertEqual(net.manual, [])
        XCTAssertFalse(visits.model.showIP)
        visits.model.ip = " 10.0.0.9 "
        visits.addIP()
        XCTAssertEqual(net.manual, ["10.0.0.9"])
        XCTAssertEqual(visits.model.selected, "ip:10.0.0.9")
        XCTAssertEqual(visits.model.ip, "")
    }

    func testOldEntriesOfTheEightSecondRuleArePruned() {
        for i in 0..<5 {
            XCTAssertEqual(visits.receive(visit(from: "Konuk \(i)")).t, "ack", "#\(i)")
            guestLeaves()
            run(9)
        }
        XCTAssertEqual(visits.lastVisitFrom.count, 1, "8 sn'den eskiler atılır: yalnız son gelen kalır")
    }
}
