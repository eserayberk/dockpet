import ImageIO
import Network
import UniformTypeIdentifiers
import XCTest
@testable import DockPet

/// Karşıdan gelen her şey güvenilmez: satır çerçeveleme, mesaj çözme, boyut sınırları, dosya adları, hareket çözme.
/// Ağ yalnız dosya indirmede, loopback'te rastgele portla açılır; çalışan DockPet'e (47474) dokunmaz.
final class VisitHardeningTests: XCTestCase {
    private final class Net: VisitLink {
        var onPeers: ([VisitPeer]) -> Void = { _ in }
        var onVisit: (VisitMsg, NWEndpoint.Host?) -> VisitMsg = { _, _ in VisitMsg(t: "no") }
        var port: UInt16?
        var reply: ((VisitMsg?) -> Void)?
        func start(name: String) {}
        func addManual(_ ip: String) {}
        func removeManual(_ ip: String) {}
        func offer(_ url: URL, size: Int64) -> String { "" }
        func send(_ m: VisitMsg, to ep: NWEndpoint, timeout: Double, reply: @escaping (VisitMsg?) -> Void) { self.reply = reply }
        func fetch(_ f: VisitFile, to dest: URL, progress: @escaping (Double) -> Void, done: @escaping (String?) -> Void) {
            XCTFail("dosya istenmemeli")
        }
    }

    private final class Host: VisitHost {
        var petFrame = NSRect(x: 900, y: 56, width: 240, height: 230)
        var dragging = false, hasBomb = false, rudeOn = true
        var flashes: [String] = []
        func visitScreen(for f: NSRect) -> (frame: CGRect, openL: Bool, openR: Bool) { (CGRect(x: 0, y: 0, width: 3000, height: 1200), false, false) }
        func visitGround(_ screen: CGRect) -> CGFloat { 56 }
        func infoFlash(_ text: String, _ color: UInt32, _ until: CFTimeInterval) { flashes.append(text) }
        func visitCue(_ c: VisitCue, now: CFTimeInterval) {}
        func guestTick(_ gu: Guest, t: Double, waiting: Bool, dt: CGFloat, now: CFTimeInterval) {}
    }

    private var suite: String!, defaults: UserDefaults!, host: Host!, dir: URL!
    private let now: CFTimeInterval = 1000
    /// Tek harf: "A" ve üstüne binen 200 000 birleşen işaret (Swift'te count 1, ama megabaytlarca)
    private let zalgo = "A" + String(repeating: "\u{0301}", count: 200_000)

    override func setUpWithError() throws {
        suite = "dockpet.test.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        host = Host()
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("dockpet-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: dir)
    }

    /// Her mesaj yeni bir oturuma gelir (misafir yok, aynı addan bekleme süresi yok)
    private func receive(_ m: VisitMsg, from addr: NWEndpoint.Host? = "10.0.0.2") -> (reply: VisitMsg, guest: Guest?) {
        let s = VisitSession(net: Net(), defaults: defaults, clock: { [now] in now })
        s.host = host
        s.loadGIF = { _, _ in XCTFail("KLIPY'den indirilmemeli") }
        return (s.receive(m, host: addr), s.guest)
    }
    private func visit(_ act: String? = "wave", from: String? = "Ali") -> VisitMsg { VisitMsg(t: "visit", from: from, act: act) }
    /// `VisitNet.serve`deki gibi: çözülemeyen satıra cevap verilmez, bağlantı kapanır
    private func decode(_ s: String) -> VisitMsg? { decode(Data(s.utf8)) }
    private func decode(_ d: Data) -> VisitMsg? { try? JSONDecoder().decode(VisitMsg.self, from: d) }

    // MARK: Satır çerçeveleme (VisitNet.readLine)

    func testMessageSplitAcrossReadsAndManyMessagesInOneRead() {
        let r = VisitLineReader()
        XCTAssertEqual(r.feed(Data(#"{"v":1,"t":"vi"#.utf8), end: false), .more)
        XCTAssertEqual(r.feed(Data(#"sit"}"#.utf8), end: false), .more)
        XCTAssertEqual(r.feed(Data("\n".utf8), end: false), .line(Data(#"{"v":1,"t":"visit"}"#.utf8)), "satır sonu ayrı parçada")
        XCTAssertEqual(VisitLineReader().feed(Data("A\nB\nC\n".utf8), end: false), .line(Data("A".utf8)),
                       "bir okumada birden çok mesaj: bağlantı başına yalnız ilki")
        XCTAssertEqual(VisitLineReader().feed(Data("abc\n".utf8), end: true), .line(Data("abc".utf8)), "bağlantıyı kapatan son parçadaki satır alınır")
    }

    func testEmptyLineAndConnectionClosedMidLine() {
        XCTAssertEqual(VisitLineReader().feed(Data("\n{\"v\":1}\n".utf8), end: false), .line(Data()), "boş satır: arkasındaki mesaj okunmaz")
        XCTAssertNil(decode(Data()), "boş satıra cevap yok")
        let r = VisitLineReader()
        XCTAssertEqual(r.feed(Data(#"{"v":1"#.utf8), end: false), .more)
        XCTAssertEqual(r.feed(nil, end: true), .fail, "satır bitmeden bağlantı koptu")
        XCTAssertEqual(VisitLineReader().feed(Data("abc".utf8), end: true), .fail)
    }

    func testNonUTF8BytesDoNotBreakFramingAndAreNotDecoded() {
        var line = Data(#"{"v":1,"t":"visit","from":"Ali","act":"wave","text":""#.utf8)
        line += [0xFF, 0xFE, 0xC0, 0x80, 0xED, 0xA0, 0x80]                 // geçersiz UTF-8 (yasak bayt, aşırı uzun, vekil)
        line += Data(#""}"#.utf8)
        XCTAssertEqual(VisitLineReader().feed(line + [10], end: false), .line(line), "yalnız 0x0A satır sonudur")
        XCTAssertNil(decode(line))
        XCTAssertNil(decode(Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])))
    }

    /// Hiç satır sonu gelmezse sınırı aşınca vazgeçer: bellekte en fazla sınır + bir okuma (1 MB)
    func testNoNewlineEverGivesUpPastTheLimit() {
        let r = VisitLineReader(), chunk = Data(repeating: 0x41, count: 1 << 20)
        var reads = 1
        while r.feed(chunk, end: false) == .more { reads += 1; if reads > 100 { return XCTFail("sınırsız okuyor") } }
        XCTAssertEqual(reads, kVisitLineMax / chunk.count + 1)
        XCTAssertGreaterThan(r.buffered, kVisitLineMax)
        XCTAssertLessThanOrEqual(r.buffered, kVisitLineMax + chunk.count)
    }

    func testLineLongerThanTheLimitIsRefused() {
        let r = VisitLineReader(), chunk = Data(repeating: 0x41, count: 64 * 1024)
        var step = VisitLineReader.Step.more, sent = 0
        while step == .more { step = r.feed(chunk, end: false); sent += chunk.count }
        XCTAssertEqual(step, .fail)
        XCTAssertEqual(sent, (kVisitLineMax / chunk.count + 1) * chunk.count, "sınırı aşan ilk okumada vazgeçer")
        // Sınır okuma başına denetlenir: sınırı aşan okumada satır sonu da varsa satır alınır (en fazla bir okuma, 1 MB fazlası;
        // içindeki resim/ses/metin ayrıca sınırlanır)
        let r2 = VisitLineReader()
        XCTAssertEqual(r2.feed(Data(repeating: 0x41, count: kVisitLineMax - 10), end: false), .more)
        XCTAssertEqual(r2.feed(Data(repeating: 0x41, count: 100) + [10], end: false), .line(Data(repeating: 0x41, count: kVisitLineMax + 90)))
    }

    // MARK: Mesaj çözme

    func testMalformedJSONIsNotDecoded() {
        let deep = #"{"v":1,"t":"visit","from":"Ali","act":"wave","x":"# + String(repeating: "[", count: 100_000) + String(repeating: "]", count: 100_000) + "}"
        for s in ["", "{", "}", "null", "[]", "\"visit\"", "1", #"{"v":1,"t":"visit""#, "{'v':1,'t':'visit'}",
                  #"{"v":1 "t":"visit"}"#, deep] {
            XCTAssertNil(decode(s), String(s.prefix(40)))
        }
    }

    func testMissingRequiredFieldsAndWrongTypesAreNotDecoded() {
        XCTAssertNil(decode(#"{"t":"visit","from":"Ali","act":"wave"}"#), "v yok")
        XCTAssertNil(decode(#"{"v":1,"from":"Ali","act":"wave"}"#), "t yok")
        XCTAssertNil(decode(#"{"v":"1","t":"visit","from":"Ali","act":"wave"}"#))
        XCTAssertNil(decode(#"{"v":1.5,"t":"visit","from":"Ali","act":"wave"}"#))
        XCTAssertNil(decode(#"{"v":1,"t":1,"from":"Ali","act":"wave"}"#))
        XCTAssertNil(decode(#"{"v":1,"t":"visit","from":7,"act":"wave"}"#))
        XCTAssertNil(decode(#"{"v":1,"t":"visit","from":"Ali","act":["wave"]}"#))
        for field in [#""delay":"3""#, #""delay":1e999"#, #""delay":NaN"#, #""delay":Infinity"#, #""fsize":1.5"#, #""fsize":1e30"#,
                      #""fsize":99999999999999999999"#, #""fport":70000"#, #""fport":-1"#, #""img":"!!bu base64 değil!!""#, #""snd":42"#,
                      #""char":{}"#, #""text":true"#, #""move":null,"peek":[]"#] {
            XCTAssertNil(decode(#"{"v":1,"t":"visit","from":"Ali","act":"wave","# + field + "}"), field)
        }
        XCTAssertNotNil(decode(#"{"v":1,"t":"visit","from":"Ali","act":"wave","delay":null,"move":null}"#), "null: alan yok sayılır")
    }

    /// İleriye uyumluluk: yeni sürümün eklediği alanlar eski sürümde çözülmeyi bozmaz
    func testUnknownExtraFieldsStillDecode() throws {
        var m = try XCTUnwrap(decode(#"{"v":1,"t":"visit","from":"Ali","act":"wave","yeni":{"a":[1,2,{"b":null}]},"z":"ç","n":-3.5e10,"char":"fox"}"#))
        XCTAssertEqual(m.char, "fox")
        m.ver = kVisitBuild                                            // aynı derlemeden geldi
        XCTAssertEqual(receive(m).reply.t, "ack")
    }

    func testOnlyVersionOneVisitsAreAccepted() {
        for v in [0, 2, -1, Int.max, Int.min] {
            var m = visit()
            m.v = v
            XCTAssertEqual(receive(m).reply.reason, "Anlaşılmayan istek", "v=\(v)")
        }
        for t in ["", "VISIT", "visit ", "ack", "no", "get", "file", "ziyaret"] {
            XCTAssertEqual(receive(VisitMsg(t: t, from: "Ali", act: "wave")).reply.reason, "Anlaşılmayan istek", t)
        }
    }

    /// Eski sürümler: kaldırılan fantastik hareketler yumruk olur; karakter söylenmezse zombi
    func testOldVersionMessages() throws {
        for name in VisitAction.legacy {
            let r = resolveVisit(VisitMsg(t: "visit", act: name))
            XCTAssertEqual(r?.act, .fist, name)
            XCTAssertEqual(r?.visitor, .fallback)
            XCTAssertEqual(resolveVisit(VisitMsg(t: "visit", act: "wave", move: name))?.act, .wave, "kaldırılan ad move'da bilinmez: act'teki oynar")
        }
        let old = try XCTUnwrap(decode(#"{"v":1,"t":"visit","from":"Ali","id":"x","act":"volcano","text":"selam","delay":1.5}"#))
        XCTAssertEqual(resolveVisit(old)?.act, .fist)
        XCTAssertEqual(resolveVisit(old)?.visitor, .zombie)
        let (r, g) = receive(old)
        XCTAssertEqual(r.reason, "DockPet'in eski bir sürümde. Ziyaret için güncelle (kendiliğinden 30 dakika içinde güncellenir)",
                       "çözülür ama sürümünü bildirmediği için gelemez; nedeni eski sürümde de görünür")
        XCTAssertNil(g)
    }

    // MARK: resolveVisit

    func testSpecialMoveOnlyByItsOwnerOtherwiseItsSharedFallback() {
        let special = kVisitMoves.compactMap { m in m.owner.map { (m.move.action, $0) } }
        XCTAssertFalse(special.isEmpty)
        for (a, owner) in special {
            XCTAssertNil(a.fallback.owner, "\(a.rawValue): yedeği ortak hareket olmalı")
            XCTAssertEqual(resolveVisit(VisitMsg(t: "visit", act: a.fallback.rawValue, char: owner.rawValue, move: a.rawValue))?.act, a)
            for other in CharKind.allCases where other != owner {
                XCTAssertEqual(resolveVisit(VisitMsg(t: "visit", act: "wave", char: other.rawValue, move: a.rawValue))?.act, a.fallback,
                               "\(a.rawValue) \(other.rawValue) ile")
                XCTAssertEqual(resolveVisit(VisitMsg(t: "visit", act: a.rawValue, char: other.rawValue))?.act, a.fallback, "act'te gelse de")
            }
            for char in [nil, "", "dragon", owner.rawValue.uppercased(), owner.rawValue + " "] {     // bilinmeyen karakter: zombi
                let r = resolveVisit(VisitMsg(t: "visit", act: "wave", char: char, move: a.rawValue))
                XCTAssertEqual(r?.visitor, .fallback)
                XCTAssertEqual(r?.act, owner == .fallback ? a : a.fallback)
            }
        }
    }

    func testUnknownMoves() {
        XCTAssertEqual(resolveVisit(VisitMsg(t: "visit", act: "dance", move: "yepyeniHareket"))?.act, .dance, "bilinmeyen yeni hareket: act'teki yedek")
        XCTAssertEqual(resolveVisit(VisitMsg(t: "visit", act: "çöp", move: "highFive"))?.act, .highFive)
        XCTAssertNil(resolveVisit(VisitMsg(t: "visit", act: "yok", move: "yok")))
        XCTAssertNil(resolveVisit(VisitMsg(t: "visit")))
        for junk in ["", " wave", "Wave", "WAVE", "wave\n", "wave\0", String(repeating: "w", count: 100_000)] {
            XCTAssertNil(resolveVisit(VisitMsg(t: "visit", act: junk)), junk.debugDescription.prefix(20).description)
        }
        XCTAssertEqual(receive(visit("yok")).reply.reason, "Anlaşılmayan istek")
        XCTAssertEqual(receive(visit(nil)).reply.reason, "Anlaşılmayan istek")
    }

    // MARK: Sınırlar: resim, ses, dosya

    func testImageLimits() throws {
        let ok = try XCTUnwrap(Self.image(w: 4096, h: 1))
        XCTAssertNotNil(VisitImage.validate(ok, name: "x"))
        XCTAssertNil(VisitImage.validate(try XCTUnwrap(Self.image(w: 4097, h: 1)), name: "x"), "4096 px'ten geniş")
        XCTAssertNil(VisitImage.validate(try XCTUnwrap(Self.image(w: 1, h: 4097)), name: "x"), "4096 px'ten uzun")
        XCTAssertNotNil(VisitImage.validate(try XCTUnwrap(Self.image(w: 1, h: 1, type: .gif, frames: 600)), name: "x"))
        XCTAssertNil(VisitImage.validate(try XCTUnwrap(Self.image(w: 1, h: 1, type: .gif, frames: 601)), name: "x"), "600 kareden çok")
        XCTAssertNil(VisitImage.validate(try XCTUnwrap(Self.image(w: 2, h: 2, type: .tiff)), name: "x"), "yalnız PNG/JPEG/GIF")
        XCTAssertNil(VisitImage.validate(try XCTUnwrap(Self.image(w: 2, h: 2, type: .bmp)), name: "x"))
        let big = ok + Data(count: kVisitImageMax)                          // açılabilen PNG, sonunda çöp: 3 MB'ı aşar
        XCTAssertNil(VisitImage.validate(big, name: "x"))
        var m = visit("gift")
        m.img = big
        XCTAssertEqual(receive(m).reply.reason, "Resmi kabul edemedim (PNG/JPEG/GIF, en fazla 3 MB)")
        m.img = ok
        guard case .image(let im)? = receive(m).guest?.gift else { return XCTFail("geçerli resim kabul edilir") }
        XCTAssertEqual(im.ext, "png")
        XCTAssertEqual(im.px, CGSize(width: 4096, height: 1))
    }

    func testBytesThatAreNotReallyAnImageAreRefused() throws {
        let png = try XCTUnwrap(Self.image(w: 2, h: 2))
        let fakes: [Data] = [Data(), Data("merhaba".utf8), Data((0..<4096).map { UInt8(truncatingIfNeeded: $0 &* 7) }),
                             png.prefix(8) + Data(repeating: 0xAB, count: 200),           // PNG imzası, gerisi çöp
                             Data("GIF89a".utf8) + Data(repeating: 0, count: 50),
                             Data([0xFF, 0xD8, 0xFF]) + Data(repeating: 0x11, count: 100),
                             Data("<svg xmlns='http://www.w3.org/2000/svg' width='9' height='9'/>".utf8), Data("%PDF-1.4\n".utf8)]
        for (i, d) in fakes.enumerated() {
            XCTAssertNil(VisitImage.validate(d, name: "x"), "#\(i)")
            var m = visit("gift")
            m.img = d
            XCTAssertEqual(receive(m).reply.reason, "Resmi kabul edemedim (PNG/JPEG/GIF, en fazla 3 MB)", "#\(i)")
        }
    }

    func testAudioLimits() throws {
        let wav = Self.wav(bytes: 800)                                      // 0,1 sn
        let a = try XCTUnwrap(VisitAudio.validate(wav, name: "../../.zshrc"))
        XCTAssertEqual(a.name, "-..-.zshrc", "ad dosya adı gibi temizlenir")
        XCTAssertGreaterThan(a.duration, 0)
        XCTAssertNil(VisitAudio.validate(Self.wav(bytes: kVisitAudioMax), name: "x"), "çalınabilen ama 1 MB'tan büyük")
        for d in [Data(), Data("ses değil".utf8), Data(count: kVisitAudioMax + 1), Data(wav.prefix(44))] {
            XCTAssertNil(VisitAudio.validate(d, name: "x"))
        }
        var m = visit("gift")
        m.snd = Data("ses değil".utf8)
        XCTAssertEqual(receive(m).reply.reason, "Sesi kabul edemedim (çalınamıyor ya da 1 MB'tan büyük)")
    }

    /// Gönderen 1 MB'ı aşan sesi mono AAC'ye sıkıştırır; gürültü kodlayıcıyı hedef bit hızına dayatır (en kötü durum)
    func testAudioOverOneMBIsCompressedToFit() async throws {
        let small = dir.appendingPathComponent("kisa.wav")
        try Self.wav(bytes: 8000).write(to: small)                          // 1 sn, 8 KB: olduğu gibi gider
        let s = try await VisitAudio.prepare(small)
        XCTAssertEqual(s.data, try Data(contentsOf: small))
        XCTAssertEqual(s.name, "kisa.wav")
        for seconds in [20.0, 180, 300] {
            let u = try Self.noiseWAV(seconds: seconds, in: dir)
            XCTAssertGreaterThan(FileChef.fileSize(u), Int64(kVisitAudioMax))
            let a = try await VisitAudio.prepare(u)
            XCTAssertLessThanOrEqual(a.data.count, kVisitAudioMax, "\(Int(seconds)) sn")
            XCTAssertEqual(a.duration, seconds, accuracy: 1, "\(Int(seconds)) sn")
            XCTAssertEqual(a.name, "gurultu-\(Int(seconds)).m4a")
            XCTAssertNotNil(VisitAudio.validate(a.data, name: a.name), "alan taraf da kabul eder")
        }
        do {
            _ = try await VisitAudio.prepare(try Self.noiseWAV(seconds: 360, in: dir))
            XCTFail("6 dk 24 kbps'te de 1 MB'a sığmaz: dosya olarak gider")
        } catch {}
    }

    func testBigAnimatedGIFIsRefusedButStillsAreNot() throws {
        XCTAssertNotNil(VisitImage.validate(try XCTUnwrap(Self.image(w: 1000, h: 1000, type: .gif, frames: 2)), name: "x"))
        let big = try XCTUnwrap(Self.image(w: 1001, h: 1000, type: .gif, frames: 2))
        XCTAssertNil(VisitImage.validate(big, name: "x"), "hareketli: her kare tam boy çözülür")
        XCTAssertThrowsError(try VisitImage.prepare(big, name: "x"))
        XCTAssertNotNil(VisitImage.validate(try XCTUnwrap(Self.image(w: 4096, h: 1000, type: .gif)), name: "x"), "tek kare bir kez çözülür")
    }

    func testDirectionOverridesAreStripped() {
        XCTAssertEqual(VisitFile.clean("resim\u{202E}gnp.exe"), "resimgnp.exe", "ekranda \"resimexe.png\" görünmesin")
        XCTAssertEqual(VisitNames.clean("A\u{2066}l\u{2069}i\u{200F}\u{202B}", max: 24), "Ali")
        XCTAssertEqual(VisitNames.clean("שלום עליכם", max: 24), "שלום עליכם", "sağdan sola yazı olduğu gibi kalır")
    }

    func testIncomingConnectionsAreCapped() {
        var g = VisitGate(max: kVisitServeMax)
        XCTAssertEqual((0..<20).filter { _ in g.enter() }.count, kVisitServeMax)
        g.leave()
        XCTAssertTrue(g.enter(), "biri kapanınca yer açılır")
        XCTAssertFalse(g.enter())
        for _ in 0..<20 { g.leave() }
        XCTAssertEqual(g.open, 0)
    }

    func testSlashesAreNotEscapedAndOldEscapedLinesStillFit() throws {
        var m = visit("gift")
        var x: UInt32 = 12345
        m.img = Data((0..<kVisitImageMax).map { _ in x = x &* 1_664_525 &+ 1_013_904_223; return UInt8(truncatingIfNeeded: x >> 24) })
        let new = try VisitNet.encoder.encode(m), old = try JSONEncoder().encode(m)
        XCTAssertNil(new.range(of: Data("\\/".utf8)), "\"/\" kaçırılmaz")
        XCTAssertLessThan(new.count, old.count)
        XCTAssertLessThan(old.count + 1, kVisitLineMax, "eski sürümün kaçışlı en büyük resim satırı da sığar")
        XCTAssertEqual(try JSONDecoder().decode(VisitMsg.self, from: new).img, m.img, "her sürüm okur")
    }

    func testFileDeclaredSizeAndOtherFieldsAreChecked() {
        func file(from addr: NWEndpoint.Host? = "10.0.0.2", _ edit: (inout VisitMsg) -> Void = { _ in }) -> VisitMsg {
            var m = VisitMsg(t: "visit", from: "Ali", act: "gift", fname: "rapor.pdf", fsize: 48_000, fid: "anahtar", fport: 50_000)
            edit(&m)
            return receive(m, from: addr).reply
        }
        let refused = "Dosyayı kabul edemedim (en fazla 100 MB)"
        XCTAssertEqual(file().t, "ack")
        XCTAssertEqual(file { $0.fsize = kVisitFileMax }.t, "ack")
        for size: Int64? in [nil, 0, -1, Int64.min, kVisitFileMax + 1, Int64.max] {
            XCTAssertEqual(file { $0.fsize = size }.reason, refused, "fsize \(String(describing: size))")
        }
        for fid: String? in [nil, "", String(repeating: "k", count: 65)] {
            XCTAssertEqual(file { $0.fid = fid }.reason, refused)
        }
        XCTAssertEqual(file { $0.fport = nil }.reason, refused)
        XCTAssertEqual(file(from: nil).reason, refused, "gönderenin adresi bilinmiyor")
    }

    // MARK: Sınırlar: süreler

    func testDelayIsClampedWhateverTheSenderSays() throws {
        let cases: [(Double?, Double)] = [(nil, 0), (2.5, 2.5), (-5, 0), (-.infinity, 0), (1e300, 4), (.infinity, 4), (.nan, 4), (-.nan, 4)]
        for (delay, want) in cases {
            var m = visit()
            m.delay = delay
            let g = try XCTUnwrap(receive(m).guest, "\(String(describing: delay))")
            XCTAssertEqual(g.startAt - now, want, "\(String(describing: delay))")
        }
    }

    /// Söz ne kadar uzun olursa olsun misafirin süresi karşının kabul ettiği aralıkta (0 < dur < 60)
    func testAckDurationIsAlwaysOneTheSenderAccepts() {
        for (move, owner) in kVisitMoves {
            let m = VisitMsg(t: "visit", from: "Ali", act: move.fallback.rawValue, text: String(repeating: "ç", count: 100_000),
                             char: owner?.rawValue, move: move.action.rawValue)
            let dur = receive(m).reply.dur ?? -1
            XCTAssertTrue(dur > 0 && dur < 60, "\(move.action.rawValue): \(dur)")
        }
    }

    /// Ziyarete gidilen Mac'in cevabı da güvenilmez: saçma süreyle yola çıkılmaz, nedeni kısaltılarak gösterilir
    func testAbsurdReplyKeepsThePetHomeAndItsReasonIsCut() throws {
        let net = Net()
        let s = VisitSession(net: net, defaults: defaults, clock: { [now] in now })
        s.host = host
        s.peersChanged([VisitPeer(id: "a", name: "Ali", endpoint: .hostPort(host: "10.0.0.2", port: 47474), isSelf: false, manual: false, build: kVisitBuild)])
        for dur in [Double.nan, .infinity, -.infinity, -1, 0, 60, 1e300] {
            s.send(.wave)
            net.reply?(VisitMsg(t: "ack", dur: dur))
            XCTAssertNil(s.outgoing, "\(dur)")
            XCTAssertFalse(s.model.sending)
        }
        for reason in [String(repeating: "r", count: 1_000_000), zalgo] {
            s.send(.wave)
            net.reply?(VisitMsg(t: "no", reason: reason))
            let shown = try XCTUnwrap(s.model.status?.text)
            XCTAssertLessThanOrEqual(shown.count, 120)
            XCTAssertLessThanOrEqual(shown.unicodeScalars.count, 8 * 120)
            XCTAssertEqual(host.flashes.last, shown)
        }
    }

    // MARK: Sınırlar: uzun metin ve adlar

    func testAbsurdlyLongTextAndNamesAreCut() throws {
        let long = String(repeating: "a", count: 1_000_000)
        let m = VisitMsg(t: "visit", from: long, act: "gift", text: long, fname: long + ".pdf", fsize: 1, fid: "k", fport: 1, peek: long)
        let g = try XCTUnwrap(receive(m).guest)
        XCTAssertEqual(g.from.count, 24)
        XCTAssertEqual(g.text.count, 60)
        guard case .file(let f)? = g.gift else { return XCTFail("dosya getirir") }
        XCTAssertEqual(f.name.count, 120)
        XCTAssertTrue(f.name.hasSuffix(".pdf"), "uzantı kalır")
        XCTAssertEqual(f.peek?.count, 250)
        XCTAssertEqual(defaults.stringArray(forKey: "visitRecent"), [g.from])
    }

    /// Harf sayısı sınırı tek harfe binen binlerce işareti durdurmaz: ad her karede çizilir ve son gelenlerde saklanır
    func testCombiningMarksCannotInflateNamesOrText() throws {
        XCTAssertEqual(zalgo.count, 1)
        let m = VisitMsg(t: "visit", from: zalgo, act: "gift", text: zalgo, fname: zalgo, fsize: 1, fid: "k", fport: 1, peek: zalgo)
        let g = try XCTUnwrap(receive(m).guest)
        XCTAssertLessThanOrEqual(g.from.unicodeScalars.count, 8 * 24)
        XCTAssertLessThanOrEqual(g.text.unicodeScalars.count, 8 * 60)
        guard case .file(let f)? = g.gift else { return XCTFail("dosya getirir") }
        XCTAssertLessThanOrEqual(f.name.utf8.count, 255)
        XCTAssertLessThanOrEqual(f.peek?.unicodeScalars.count ?? 0, 8 * 250)
        XCTAssertLessThanOrEqual(defaults.stringArray(forKey: "visitRecent")?.first?.unicodeScalars.count ?? 0, 8 * 24)
        XCTAssertLessThanOrEqual(VisitFile.clean(zalgo + ".m4a").utf8.count, 255, "ses adı")
    }

    // MARK: Dosya adları

    func testFileNamesNeverLeaveTheFolderOrHide() throws {
        let names = ["../../../../etc/passwd", "/etc/passwd", "/", "..", ".", "...", "", " ", "  .  ", ".hidden", ".DS_Store",
                     "..\\..\\Windows\\x.exe", "C:\\x", "a:b", "x\0y", "a\nb\r", "\t.x", "~/x", "~", "./../x", "x/", "x/..",
                     "%2e%2e%2fx", "..\u{2215}x", String(repeating: "../", count: 1000) + "x",
                     String(repeating: "a", count: 10) + "." + String(repeating: "b", count: 119),     // 120'de kesilince nokta başa gelir
                     String(repeating: "a", count: 10) + " ." + String(repeating: "b", count: 118),
                     String(repeating: "文", count: 200) + ".pdf",                                       // 120 harf ama 255 bayttan uzun
                     zalgo]
        for name in names {
            let u = VisitFile.freeURL(name, in: dir), leaf = u.lastPathComponent, what = name.debugDescription.prefix(30)
            XCTAssertEqual(u.deletingLastPathComponent().standardizedFileURL.path, dir.standardizedFileURL.path, "\(what)")
            XCTAssertFalse(leaf.isEmpty, "\(what)")
            XCTAssertFalse(leaf.contains("/"), "\(what)")
            XCTAssertLessThanOrEqual(leaf.utf8.count, 255, "APFS'te ad en fazla 255 bayt: \(what)")
            XCTAssertFalse(leaf.hasPrefix(".") || leaf.hasPrefix(" "), "gizli/boşlukla başlayan: \(leaf.prefix(20)) ← \(what)")
            XCTAssertTrue(FileManager.default.createFile(atPath: u.path, contents: Data([1])), "\(what)")
        }
        let made = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertEqual(made.count, names.count, "hepsi bu klasörde, ayrı dosyalar")
        XCTAssertTrue(made.contains("dosya") && made.contains("dosya 2"), "adı kalmayan: dosya, dosya 2…")
    }

    func testSameNameGetsANumber() {
        XCTAssertEqual(VisitFile.freeURL("rapor.pdf", in: dir).lastPathComponent, "rapor.pdf")
        FileManager.default.createFile(atPath: dir.appendingPathComponent("rapor.pdf").path, contents: nil)
        FileManager.default.createFile(atPath: dir.appendingPathComponent("rapor 2.pdf").path, contents: nil)
        XCTAssertEqual(VisitFile.freeURL("../rapor.pdf/", in: dir).lastPathComponent, "-rapor.pdf-")
        XCTAssertEqual(VisitFile.freeURL("rapor.pdf", in: dir).lastPathComponent, "rapor 3.pdf")
    }

    /// Gelen dosyanın adı ziyaret mesajından indirmeye kadar klasörün içinde kalır
    func testFileGiftNameFromTheWireStaysInTheFolder() throws {
        let m = VisitMsg(t: "visit", from: "Ali", act: "gift", fname: "../../Library/LaunchAgents/.evil.plist", fsize: 1, fid: "k", fport: 1)
        guard case .file(let f)? = receive(m).guest?.gift else { return XCTFail("dosya getirir") }
        XCTAssertEqual(f.name, "-..-Library-LaunchAgents-.evil.plist")
        XCTAssertEqual(VisitFile.freeURL(f.name, in: dir).deletingLastPathComponent().standardizedFileURL.path, dir.standardizedFileURL.path)
    }

    // MARK: Dosya indirme (VisitNet.fetch, loopback)

    func testDownloadWritesOnlyTheDeclaredBytesIntoTheChosenFile() throws {
        let size = 100_000
        let server = try Server(reply: Self.header(VisitMsg(t: "file", fsize: Int64(size))) + Data(repeating: 0x5A, count: size + 50_000))
        let dest = VisitFile.freeURL("../../kacak.bin", in: dir)
        XCTAssertNil(fetch(VisitFile(name: "x", size: Int64(size), src: try server.endpoint(self), token: "anahtar"), to: dest))
        XCTAssertEqual(try Data(contentsOf: dest), Data(repeating: 0x5A, count: size), "fazlası yazılmaz")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), [dest.lastPathComponent])
        XCTAssertEqual(server.requests.map(\.t), ["get"])
        XCTAssertEqual(server.requests.first?.fid, "anahtar")
    }

    func testDownloadRefusesABadAnswerAndLeavesNothing() throws {
        let size: Int64 = 1000
        let cases: [(Data, String)] = [
            (Self.header(VisitMsg(t: "file", fsize: size + 1)) + Data(count: Int(size) + 1), "Gönderen dosyayı vermedi"),   // başka boyut
            (Self.header(VisitMsg(t: "no", reason: "Dosyanın süresi doldu ⏳")), "Dosyanın süresi doldu ⏳"),
            (Data("çöp\n".utf8) + Data(count: Int(size)), "Gönderen dosyayı vermedi"),
            (Data(repeating: 0x41, count: 20_000), "Anlaşılmayan cevap"),                                               // başlık bitmiyor
            (Self.header(VisitMsg(t: "file", fsize: size)) + Data(count: Int(size) / 2), "Bağlantı koptu 😕"),           // eksik gelip kapandı
        ]
        for (i, (reply, want)) in cases.enumerated() {
            let server = try Server(reply: reply)
            let dest = dir.appendingPathComponent("indirilen-\(i).bin")
            XCTAssertEqual(fetch(VisitFile(name: "x", size: size, src: try server.endpoint(self), token: "anahtar"), to: dest), want, "#\(i)")
            XCTAssertFalse(FileManager.default.fileExists(atPath: dest.path), "#\(i): yarım dosya kalmaz")
            XCTAssertEqual(server.requests.map(\.fid), ["anahtar"], "#\(i)")
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), [])
    }

    func testDownloadRefusalReasonIsCut() throws {
        let server = try Server(reply: Self.header(VisitMsg(t: "no", reason: String(repeating: "a", count: 8_000))))
        let err = fetch(VisitFile(name: "x", size: 10, src: try server.endpoint(self), token: "anahtar"), to: dir.appendingPathComponent("y"))
        XCTAssertEqual(err?.count, 120, "gönderenin ret metni durum satırına kesilerek yazılır")
    }

    private func fetch(_ f: VisitFile, to dest: URL) -> String? {
        let net = VisitNet(), done = expectation(description: "indirme")
        var err: String?
        net.fetch(f, to: dest, progress: { _ in }) { err = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        return err
    }

    /// Loopback'te rastgele portta sahte gönderen: "get" satırını okur, `reply`yi gönderip bağlantıyı kapatır
    private final class Server {
        private let listener: NWListener
        private var conns: [NWConnection] = []
        private(set) var requests: [VisitMsg] = []
        init(reply: Data) throws {
            let p = NWParameters.tcp
            p.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
            listener = try NWListener(using: p)
            listener.newConnectionHandler = { [unowned self] c in
                self.conns.append(c)
                c.start(queue: .main)
                c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { d, _, _, _ in
                    if let d, let i = d.firstIndex(of: 10), let m = try? JSONDecoder().decode(VisitMsg.self, from: d[d.startIndex..<i]) {
                        self.requests.append(m)
                    }
                    c.send(content: reply, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in })
                }
            }
        }
        deinit { listener.cancel(); conns.forEach { $0.cancel() } }
        func endpoint(_ test: XCTestCase) throws -> NWEndpoint {
            let ready = test.expectation(description: "dinleyici")
            listener.stateUpdateHandler = { if case .ready = $0 { ready.fulfill() } }
            listener.start(queue: .main)
            test.wait(for: [ready], timeout: 5)
            return .hostPort(host: .ipv4(.loopback), port: try XCTUnwrap(listener.port))
        }
    }

    // MARK: Yardımcılar

    private static func header(_ m: VisitMsg) -> Data { (try! JSONEncoder().encode(m)) + [10] }

    /// Boş (saydam) resim; GIF'te `frames` kare
    private static func image(w: Int, h: Int, type: UTType = .png, frames: Int = 1) -> Data? {
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let im = ctx.makeImage() else { return nil }
        let out = NSMutableData()
        guard let dst = CGImageDestinationCreateWithData(out, type.identifier as CFString, frames, nil) else { return nil }
        for _ in 0..<frames { CGImageDestinationAddImage(dst, im, nil) }
        return CGImageDestinationFinalize(dst) ? out as Data : nil
    }

    /// 44,1 kHz, 16 bit, stereo gürültü WAV dosyası (`seconds` sn): sıkıştırmanın en kötü durumu
    private static func noiseWAV(seconds: Double, in dir: URL) throws -> URL {
        let n = Int(seconds * 44_100) * 2, u = dir.appendingPathComponent("gurultu-\(Int(seconds)).wav")
        var d = Data(capacity: 44 + n * 2)
        func put(_ s: String) { d.append(contentsOf: Array(s.utf8)) }
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        put("RIFF"); put(UInt32(36 + n * 2)); put("WAVEfmt "); put(UInt32(16)); put(UInt16(1)); put(UInt16(2))
        put(UInt32(44_100)); put(UInt32(44_100 * 4)); put(UInt16(4)); put(UInt16(16)); put("data"); put(UInt32(n * 2))
        var x: UInt32 = 1
        var samples = [Int16](repeating: 0, count: n)
        for i in 0..<n { x = x &* 1_664_525 &+ 1_013_904_223; samples[i] = Int16(truncatingIfNeeded: Int32(bitPattern: x) >> 18) }
        samples.withUnsafeBytes { d.append(contentsOf: $0) }
        try d.write(to: u)
        return u
    }

    /// 8 kHz, 8 bit, tek kanal PCM WAV; `bytes` örnek
    private static func wav(bytes n: Int) -> Data {
        var d = Data()
        func put(_ s: String) { d.append(contentsOf: Array(s.utf8)) }
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        put("RIFF"); put(UInt32(36 + n)); put("WAVEfmt "); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(UInt32(8000)); put(UInt32(8000)); put(UInt16(1)); put(UInt16(8)); put("data"); put(UInt32(n))
        d.append(Data(repeating: 128, count: n))
        return d
    }
}
