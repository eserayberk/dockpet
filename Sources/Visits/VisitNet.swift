import AVFoundation
import Network
import SwiftUI
import SystemConfiguration
import UniformTypeIdentifiers

/// Ağda giden tek satırlık JSON mesajı. Yalnızca sabit alanlar; tanınmayan eylem yok sayılır.
struct VisitMsg: Codable {
    var v = 1
    var t: String                 // visit | ack | no
    var from: String? = nil
    var id: String? = nil
    var act: String? = nil
    var text: String? = nil
    var delay: Double? = nil      // gönderenin zombisi ekranından çıkana kadar bekle
    var dur: Double? = nil        // ack: misafir ne kadar kalacak
    var reason: String? = nil     // no: neden
    var char: String? = nil       // visit: gelen karakter (CharKind); yoksa zombi
    var move: String? = nil       // visit: eski sürümlerin bilmediği yeni hareket; onlar act'teki yedeği oynar
    var gif: String? = nil        // visit: KLIPY GIF adresi (alıcı doğrudan KLIPY'den yükler; yalnız static*.klipy.com)
    var img: Data? = nil          // visit: götürülen resim/GIF (JSON'da base64); karşı taraf VisitImage.validate ile doğrular
    var fname: String? = nil      // visit: götürülen dosyanın adı. Dosyanın kendisi gelmez: alan ⬇︎'ye basınca "get" ile ister
    var fsize: Int64? = nil       // visit: dosya boyutu (en fazla 100 MB) · file: akıtılacak bayt sayısı
    var fid: String? = nil        // visit/get: tek dosyalık rastgele anahtar
    var fport: UInt16? = nil      // visit: gönderenin dinlediği port (adres bağlantının geldiği yerden alınır)
    var peek: String? = nil       // visit: metin dosyasının ilk 250 karakteri
    var yt: String? = nil         // visit: YouTube video kimliği (11 karakter); alan gömülü oynatıcıda açar
    var snd: Data? = nil          // visit: ses (en fazla 1 MB, JSON'da base64; büyüğü gönderirken AAC'ye sıkıştırılır); alanda bir kez kendiliğinden çalar
    var sname: String? = nil      // visit: sesin dosya adı
    var ver: String? = kVisitBuild // gönderenin derlemesi; bu derlemenin kurduğu her mesajda var, eski sürümlerden gelende nil. visit: farklıysa ret
}

/// Ziyaretle giden ses. Alırken yeniden doğrulanır: AVAudioPlayer açabilmeli.
struct VisitAudio: Equatable {
    let data: Data
    let name: String
    let duration: TimeInterval
    static func validate(_ data: Data, name: String) -> VisitAudio? {
        guard !data.isEmpty, data.count <= kVisitAudioMax, let p = try? AVAudioPlayer(data: data), p.duration > 0 else { return nil }
        return VisitAudio(data: data, name: VisitFile.clean(name), duration: p.duration)
    }
    var durationText: String { String(format: "%d:%02d", Int(duration) / 60, Int(duration) % 60) }

    /// Gönderilecek hale getirir: 1 MB'a sığan çalınabilir ses olduğu gibi gider; büyüğü mono AAC'ye (m4a) sıkıştırılır.
    /// Bit hızı süreye göre 64 → 24 kbps (~2 dk'ya kadar 64, ~5 dk'da 24). Daha uzun ses atılır: çağıran dosya olarak gönderir.
    static func prepare(_ url: URL) async throws -> VisitAudio {
        let name = VisitFile.clean(url.lastPathComponent)
        if FileChef.fileSize(url) <= Int64(kVisitAudioMax), let d = try? Data(contentsOf: url), let a = validate(d, name: name) { return a }
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw ChefError(msg: "Ses açılamadı") }
        let seconds = try await asset.load(.duration).seconds
        guard seconds.isFinite, seconds > 0 else { throw ChefError(msg: "Ses açılamadı") }
        var rate = min(64_000, Int(Double(kVisitAudioMax) * 8 * 0.9 / seconds))       // %10 kap payı
        let base = (name as NSString).deletingPathExtension
        while rate >= kVisitAudioMinRate {
            if let a = validate(try await encodeAAC(asset, track: track, bitrate: rate), name: base + ".m4a") { return a }
            rate = rate * 3 / 4                                                         // kodlayıcı hedefi aştıysa bir kez daha
        }
        throw ChefError(msg: "Ses 1 MB'a sığmayacak kadar uzun")
    }

    private static func encodeAAC(_ asset: AVAsset, track: AVAssetTrack, bitrate: Int) async throws -> Data {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("dockpet-ses-\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: out) }
        let reader = try AVAssetReader(asset: asset)
        let writer = try AVAssetWriter(outputURL: out, fileType: .m4a)
        // AAC-LC her bit hızı/örnekleme ikilisini kabul etmez (uygunsuz ayar AVAssetWriterInput'ta çöker): uyan ilki
        let rates: [Double] = bitrate >= 48_000 ? [44_100, 32_000] : bitrate >= 32_000 ? [32_000, 22_050] : [22_050, 16_000]
        let settings = rates.map { [AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 1, AVSampleRateKey: $0,
                                    AVEncoderBitRateKey: bitrate] as [String: Any] }
        guard let pick = settings.first(where: { writer.canApply(outputSettings: $0, forMediaType: .audio) }) else {
            throw ChefError(msg: "Ses sıkıştırılamadı")
        }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVNumberOfChannelsKey: 1, AVSampleRateKey: pick[AVSampleRateKey]!,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
        ])
        reader.add(output)
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: pick)
        input.expectsMediaDataInRealTime = false
        writer.add(input)
        guard reader.startReading() else { throw reader.error ?? ChefError(msg: "Ses okunamadı") }
        guard writer.startWriting() else { throw writer.error ?? ChefError(msg: "Ses yazılamadı") }
        writer.startSession(atSourceTime: .zero)
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            input.requestMediaDataWhenReady(on: DispatchQueue(label: "dockpet.ses")) {
                while input.isReadyForMoreMediaData {
                    if let sb = output.copyNextSampleBuffer(), input.append(sb) { continue }
                    input.markAsFinished()                                              // bitti ya da hata: blok bir daha çağrılmaz
                    if reader.status == .failed || writer.status == .failed {
                        writer.cancelWriting()
                        c.resume(throwing: reader.error ?? writer.error ?? ChefError(msg: "Ses sıkıştırılamadı"))
                        return
                    }
                    writer.finishWriting {
                        if writer.status == .completed { c.resume() } else { c.resume(throwing: writer.error ?? ChefError(msg: "Ses yazılamadı")) }
                    }
                    return
                }
            }
        }
        return try Data(contentsOf: out)
    }
}

/// Ziyaretle giden dosya (resim değil). Ağdan gelen ad temizlenir, içerik hiç çalıştırılmaz/açılmaz.
struct VisitFile: Equatable {
    let name: String
    let size: Int64
    var peek: String? = nil
    var url: URL? = nil               // gönderen: diskteki dosya (karşı istemeden okunmaz)
    var src: NWEndpoint? = nil        // alan: dosyanın isteneceği adres
    var token: String? = nil          // alan: istekte gönderilecek anahtar
    static func clean(_ name: String) -> String {
        let junk = CharacterSet(charactersIn: ". ").union(.whitespaces)
        let n = String(VisitNames.stripBidi(name).map { "/:\\\0\n\r".contains($0) ? "-" : $0 }).trimmingCharacters(in: junk)
        var bytes = 0
        let tail = n.suffix(120).reversed().prefix { bytes += $0.utf8.count; return bytes <= 255 }   // APFS: ad en fazla 255 bayt; sondan, uzantı kalsın
        let cut = String(tail.reversed()).trimmingCharacters(in: junk)                              // kesilen yer noktayla başlamasın (gizli dosya)
        return cut.isEmpty ? "dosya" : cut
    }
    /// `dir`de boş bir ad (ağdan gelir: temizlenir, aynı ad varsa " 2" eklenir)
    static func freeURL(_ name: String, in dir: URL) -> URL {
        let fm = FileManager.default
        let clean = clean(name), ext = (clean as NSString).pathExtension, base = (clean as NSString).deletingPathExtension
        var u = dir.appendingPathComponent(clean)
        var i = 2
        while fm.fileExists(atPath: u.path) { u = dir.appendingPathComponent(base + " \(i)" + (ext.isEmpty ? "" : "." + ext)); i += 1 }
        return u
    }
}

/// Karşıya bırakılan hediye: resim/GIF, dosya ya da YouTube videosu
enum VisitGift: Equatable {
    case image(VisitImage), file(VisitFile), youtube(String), audio(VisitAudio)
    /// İstatistikteki adı
    var kind: String {
        switch self {
        case .image: return "image"
        case .file: return "file"
        case .youtube: return "youtube"
        case .audio: return "audio"
        }
    }
    /// Yalnızca YouTube'un 11 karakterlik video kimliği (ağdan gelen değer bununla denetlenir)
    static func youtubeID(_ s: String) -> String? { s.range(of: #"^[A-Za-z0-9_-]{11}$"#, options: .regularExpression) != nil ? s : nil }
}

/// Ziyaretle giden resim/GIF. Gönderirken hazırlanır, alırken yeniden doğrulanır (ağdan gelen veri güvenilmez).
let kVisitImageMax = 3 * 1024 * 1024
let kVisitFileMax: Int64 = 100 * 1024 * 1024                 // dosyalar satırda gitmez, ayrı bağlantıyla akıtılır
let kVisitAudioMax = 1024 * 1024
let kVisitAudioMinRate = 24_000                              // sıkıştırmada en düşük bit hızı: 1 MB'a ~5 dk ses
let kVisitGIFMaxPixels = 1_000_000                           // hareketli resimde kare başına: her kare tam boy çözülür
/// base64 resim/ses + JSON alanları. Eski sürümler "/"yi "\\/" diye kaçırır: base64'te "/" ~1/64, %2 pay
let kVisitLineMax = max(kVisitImageMax, kVisitAudioMax) / 3 * 4 * 51 / 50 + 16_384
/// Aynı anda açık gelen bağlantı: her biri 20 sn'ye kadar bir satır (~4 MB) tutabilir; ağdaki biri yüzlercesini açıp belleği dolduramasın
let kVisitServeMax = 8

struct VisitImage: Equatable {
    let data: Data
    let ext: String               // gif | png | jpeg
    let name: String
    let px: CGSize
    var remote: URL? = nil        // KLIPY GIF'i: karşıya dosya değil bu adres gider (KLIPY şartı: kopyası dağıtılmaz)
    var slug: String? = nil       // KLIPY paylaşım bildirimi için
    var query = ""
    var isGIF: Bool { ext == "gif" }

    /// Yalnızca PNG/JPEG/GIF, en fazla 3 MB, 4096 px ve 600 kare; hareketliyse kare başına 1 milyon piksel; ilk kare açılabilmeli
    static func validate(_ data: Data, name: String, max: Int = kVisitImageMax) -> VisitImage? {
        guard !data.isEmpty, data.count <= max,
              let src = CGImageSourceCreateWithData(data as CFData, nil), let type = CGImageSourceGetType(src) as String?,
              let ext = [UTType.gif.identifier: "gif", UTType.png.identifier: "png", UTType.jpeg.identifier: "jpeg"][type] else { return nil }
        let n = CGImageSourceGetCount(src)
        guard n >= 1, n <= 600, let pr = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = pr[kCGImagePropertyPixelWidth] as? Int, let h = pr[kCGImagePropertyPixelHeight] as? Int,
              w > 0, h > 0, w <= 4096, h <= 4096, n == 1 || w * h <= kVisitGIFMaxPixels,
              CGImageSourceCreateImageAtIndex(src, 0, nil) != nil else { return nil }
        return VisitImage(data: data, ext: ext, name: name, px: CGSize(width: w, height: h))
    }

    /// Gönderilecek hale getirir: GIF olduğu gibi gider (animasyon kalsın), diğerleri en fazla 1280 px'e küçültülür
    static func prepare(_ data: Data, name: String) throws -> VisitImage {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(src) > 0 else {
            throw ChefError(msg: "Bu bir resim değil 🤔")
        }
        if CGImageSourceGetType(src) as String? == UTType.gif.identifier {
            if let v = validate(data, name: name) { return v }
            throw ChefError(msg: data.count > kVisitImageMax ? "GIF çok büyük (en fazla 3 MB)" : "GIF açılamadı ya da çok büyük (en fazla 1000×1000 px)")
        }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1280,
                                     kCGImageSourceCreateThumbnailWithTransform: true]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { throw ChefError(msg: "Resim açılamadı") }
        func encode(_ t: UTType) -> Data? {
            let out = NSMutableData()
            guard let dst = CGImageDestinationCreateWithData(out, t.identifier as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(dst, cg, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
            return CGImageDestinationFinalize(dst) ? out as Data : nil
        }
        let alpha = ![CGImageAlphaInfo.none, .noneSkipFirst, .noneSkipLast].contains(cg.alphaInfo)
        for t in (alpha ? [UTType.png, .jpeg] : [.jpeg]) {               // saydamsa önce PNG; sığmazsa JPEG
            if let d = encode(t), let v = validate(d, name: name) { return v }
        }
        throw ChefError(msg: "Resim çok büyük")
    }

    /// Panodaki (ya da sürüklenen) resim: önce resim dosyası, sonra GIF/PNG/JPEG/TIFF verisi.
    /// `webGIF`: panoda .gif bağlantısı varsa veriyi almaz (tarayıcılar yalnız ilk kareyi koyar; bağlantı indirilecek)
    static func read(_ pb: NSPasteboard, webGIF: URL? = nil) -> (data: Data, name: String)? {
        let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if let u = urls.first(where: { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image) == true }) {
            guard FileChef.fileSize(u) <= 64 * 1024 * 1024, let d = try? Data(contentsOf: u) else { return nil }
            return (d, u.lastPathComponent)
        }
        if webGIF != nil && pb.data(forType: NSPasteboard.PasteboardType(UTType.gif.identifier)) == nil { return nil }
        for t in [NSPasteboard.PasteboardType(UTType.gif.identifier), .png, NSPasteboard.PasteboardType(UTType.jpeg.identifier), .tiff] {
            if let d = pb.data(forType: t) { return (d, "Yapıştırılan resim") }
        }
        return nil
    }

    /// Panodaki web resmi bağlantısı: kopyalanan URL, düz yazı olarak URL ya da kopyalanan HTML'deki <img src>.
    /// `imageOnly`: yalnız uzantısı resim olan bağlantılar (⌘V sıradan bir bağlantıyı metin kutusuna bıraksın)
    static func webURL(_ pb: NSPasteboard, imageOnly: Bool) -> URL? {
        var cands = (pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] ?? []).filter { !$0.isFileURL }
        if let str = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !str.contains(" "),
           let u = URL(string: str) { cands.append(u) }
        if let html = pb.string(forType: .html),
           let r = html.range(of: #"<img[^>]+src=["']([^"']+)["']"#, options: .regularExpression),
           let q = html[r].range(of: #"https?://[^"']+"#, options: .regularExpression) {
            cands.append(contentsOf: URL(string: String(html[r][q]).replacingOccurrences(of: "&amp;", with: "&")).map { [$0] } ?? [])
        }
        let web = cands.filter { ["http", "https"].contains($0.scheme?.lowercased() ?? "") }
        func isImage(_ u: URL) -> Bool { ["gif", "png", "jpg", "jpeg", "webp", "heic"].contains(u.pathExtension.lowercased()) }
        if let gif = web.first(where: { $0.pathExtension.lowercased() == "gif" }) { return gif }
        return imageOnly ? web.first(where: isImage) : (web.first(where: isImage) ?? web.first)
    }
}

struct VisitPeer: Identifiable, Equatable {
    let id: String
    let name: String
    let endpoint: NWEndpoint
    let isSelf: Bool
    let manual: Bool
    var build: String? = nil      // Bonjour'da duyurduğu derleme (kVisitBuild); eski sürümler duyurmaz
    /// Gitmeden bilinen engel: yalnız Bonjour'da bulunanlarda (IP ile eklenenin derlemesini karşı taraf denetler)
    var buildProblem: String? { isSelf || manual ? nil : visitBuildProblem(from: kVisitBuild, to: build) }
}

enum VisitNames {
    /// Bu Mac'in ağda görünen adı (Sistem Ayarları → Genel → Paylaşma'daki ad)
    static var computer: String { (SCDynamicStoreCopyComputerName(nil, nil) as String?) ?? "Mac" }
    /// Misafir zombinin başında yazan ad: kullanıcının ilk adı
    static var me: String {
        let full = NSFullUserName().trimmingCharacters(in: .whitespaces)
        let first = full.split(separator: " ").first.map(String.init) ?? NSUserName()
        return String(first.prefix(24))
    }
    static func clean(_ s: String, max n: Int) -> String {
        cap(stripBidi(s).replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ").trimmingCharacters(in: .whitespaces), n)
    }
    /// Yazı yönünü zorlayan görünmez karakterler (U+202E …): "resim\u{202E}gnp.exe" ekranda "resimexe.png" görünür.
    /// Sağdan sola dillerin olağan yazısı bunlara ihtiyaç duymaz
    static func stripBidi(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.filter { !(0x202A...0x202E).contains($0.value) && !(0x2066...0x2069).contains($0.value)
            && ![0x200E, 0x200F, 0x061C].contains($0.value) }))
    }
    /// En fazla `n` harf ve 8n kod noktası: tek harfe binlerce birleşen işaret binebilir (ağdan gelen "24 harflik" ad megabaytlarca olurdu)
    static func cap(_ s: String, _ n: Int) -> String {
        String(String.UnicodeScalarView(String(s.prefix(n)).unicodeScalars.prefix(8 * n)))
    }
}

/// Bağlantıdan gelen tek satır (bağlantı başına bir mesaj: satır sonundan sonrası atılır).
/// Tampon sınıfta tutulur: her parçada tüm veri kopyalanmasın (50 MB'ta kare zamanlı olurdu)
final class VisitLineReader {
    enum Step: Equatable { case line(Data), more, fail }
    private var buf = Data()
    var buffered: Int { buf.count }
    /// Gelen parça; `end`: bağlantı bitti ya da hata. Satır sonu gelmeden `kVisitLineMax`'ı aşarsa ya da bağlantı biterse vazgeçilir
    func feed(_ d: Data?, end: Bool) -> Step {
        if let d {
            let start = buf.count
            buf.append(d)
            if let i = buf[(buf.startIndex + start)...].firstIndex(of: 10) { return .line(Data(buf[buf.startIndex..<i])) }   // yalnız yeni parçada ara
        }
        return end || buf.count > kVisitLineMax ? .fail : .more
    }
}

/// Aynı anda açık gelen bağlantı sayacı (`kVisitServeMax`)
struct VisitGate {
    let max: Int
    private(set) var open = 0
    mutating func enter() -> Bool {
        guard open < max else { return false }
        open += 1
        return true
    }
    mutating func leave() { open = Swift.max(0, open - 1) }
}

/// Bonjour ile duyurur, ağdaki DockPet'leri bulur, ziyaret mesajı alır/gönderir
final class VisitNet {
    /// "/" kaçırılmaz: base64'te sık geçer, satırı büyütür (JSON aynı; her sürüm iki biçimi de okur)
    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = .withoutEscapingSlashes
        return e
    }()
    private var gate = VisitGate(max: kVisitServeMax)
    var onPeers: ([VisitPeer]) -> Void = { _ in }
    var onVisit: (VisitMsg, NWEndpoint.Host?) -> VisitMsg = { _, _ in VisitMsg(t: "no", reason: "Kapalı") }
    /// Karşıya teklif edilen dosyalar: anahtar → dosya. Yalnız bu anahtarla, 30 dk içinde istenebilir.
    private var offers: [String: (url: URL, size: Int64, until: Date)] = [:]
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var found: Set<NWBrowser.Result> = []
    private(set) var myName: String?
    private(set) var port: UInt16?
    private(set) var manual: [String] = UserDefaults.standard.stringArray(forKey: "visitManual") ?? []

    func start(name: String) {
        startListener(name: name, fixed: true)
        let b = NWBrowser(for: .bonjourWithTXTRecord(type: kVisitService, domain: nil), using: NWParameters())
        b.browseResultsChangedHandler = { [weak self] results, _ in self?.found = results; self?.publish() }
        b.start(queue: .main)
        browser = b
    }

    /// Sabit portu dener (IP ile eklenebilsin diye); doluysa rastgele port
    private func startListener(name: String, fixed: Bool) {
        let l: NWListener?
        if fixed, let p = NWEndpoint.Port(rawValue: kVisitPort) { l = try? NWListener(using: .tcp, on: p) } else { l = try? NWListener(using: .tcp) }
        guard let l else { if fixed { startListener(name: name, fixed: false) }; return }
        l.service = NWListener.Service(name: name, type: kVisitService, domain: nil, txtRecord: NWTXTRecord(["v": kVisitBuild]))
        l.serviceRegistrationUpdateHandler = { [weak self] change in
            if case .add(let ep) = change, case .service(let n, _, _, _) = ep { self?.myName = n; self?.publish() }
        }
        l.newConnectionHandler = { [weak self] c in self?.serve(c) }
        l.stateUpdateHandler = { [weak self, weak l] st in
            switch st {
            case .ready:
                self?.port = l?.port?.rawValue
                self?.publish()
            case .failed(let e):
                NSLog("DockPet ziyaret dinleyicisi: \(e)")
                l?.cancel()
                if fixed { self?.startListener(name: name, fixed: false) }
            default: break
            }
        }
        l.start(queue: .main)
        listener = l
    }

    private func publish() {
        var out: [VisitPeer] = []
        for r in found {
            guard case .service(let n, _, _, _) = r.endpoint, n != myName else { continue }
            var build: String?
            if case .bonjour(let txt) = r.metadata { build = txt["v"] }
            out.append(VisitPeer(id: "bonjour:" + n, name: n, endpoint: r.endpoint, isSelf: false, manual: false, build: build))
        }
        out.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        for ip in manual {
            if let p = NWEndpoint.Port(rawValue: kVisitPort) {
                out.append(VisitPeer(id: "ip:" + ip, name: ip, endpoint: .hostPort(host: NWEndpoint.Host(ip), port: p), isSelf: false, manual: true))
            }
        }
        if let port, let p = NWEndpoint.Port(rawValue: port) {
            out.append(VisitPeer(id: "self", name: "Bu Mac (test)", endpoint: .hostPort(host: "127.0.0.1", port: p), isSelf: true, manual: false))
        }
        onPeers(out)
    }

    func addManual(_ ip: String) {
        let s = ip.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty, !manual.contains(s) else { return }
        manual.append(s)
        UserDefaults.standard.set(manual, forKey: "visitManual")
        publish()
    }

    func removeManual(_ ip: String) {
        manual.removeAll { $0 == ip }
        UserDefaults.standard.set(manual, forKey: "visitManual")
        publish()
    }

    // gelen bağlantı: tek satır oku, cevapla, kapat
    private func serve(_ c: NWConnection) {
        guard gate.enter() else { c.cancel(); return }
        final class Flag { var streaming = false, left = false }
        let flag = Flag()
        c.stateUpdateHandler = { [weak self] st in
            switch st {
            case .cancelled, .failed: if !flag.left { flag.left = true; self?.gate.leave() }
            default: break
            }
        }
        c.start(queue: .main)
        readLine(c) { [weak self] data in
            guard let self, let data, let msg = try? JSONDecoder().decode(VisitMsg.self, from: data) else { c.cancel(); return }
            if msg.t == "get" { flag.streaming = true; self.stream(c, id: msg.fid ?? ""); return }
            var host: NWEndpoint.Host?
            if case .hostPort(let h, _)? = c.currentPath?.remoteEndpoint { host = h }
            self.write(c, self.onVisit(msg, host)) { c.cancel() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { if !flag.streaming { c.cancel() } }   // resimli ziyaret yavaş ağda birkaç sn sürebilir
    }

    /// Dosyayı teklif eder; karşıya gidecek anahtarı döner
    func offer(_ url: URL, size: Int64) -> String {
        offers = offers.filter { $0.value.until > Date() }
        let id = UUID().uuidString
        offers[id] = (url, size, Date().addingTimeInterval(30 * 60))
        return id
    }

    /// "get": önce başlık satırı (file + boyut ya da no), sonra dosyanın ham baytları 1 MB'lık parçalarla (belleğe alınmaz)
    private func stream(_ c: NWConnection, id: String) {
        guard let o = offers[id], o.until > Date() else { write(c, VisitMsg(t: "no", reason: "Dosyanın süresi doldu ⏳")) { c.cancel() }; return }
        guard FileChef.fileSize(o.url) == o.size, let fh = try? FileHandle(forReadingFrom: o.url) else {
            write(c, VisitMsg(t: "no", reason: "Dosya gönderenin Mac'inde değişmiş ya da silinmiş")) { c.cancel() }; return
        }
        var left = o.size
        func next() {
            let chunk = (try? fh.read(upToCount: Int(min(left, 1 << 20)))) ?? nil
            guard left > 0, let chunk, !chunk.isEmpty else { try? fh.close(); c.cancel(); return }
            left -= Int64(chunk.count)
            c.send(content: chunk, completion: .contentProcessed { e in if e == nil { next() } else { try? fh.close(); c.cancel() } })
        }
        write(c, VisitMsg(t: "file", fsize: o.size)) { next() }
    }

    /// Teklif edilen dosyayı ister ve parça parça `dest`e yazar (önce geçici dosyaya; bitince taşınır).
    /// 20 sn hiç veri gelmezse vazgeçer. `done(nil)` başarı, aksi halde hata metni.
    func fetch(_ f: VisitFile, to dest: URL, progress: @escaping (Double) -> Void, done: @escaping (String?) -> Void) {
        guard let src = f.src, let token = f.token else { done("Dosya adresi yok"); return }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("dockpet-\(UUID().uuidString).part")
        guard FileManager.default.createFile(atPath: tmp.path, contents: nil), let fh = try? FileHandle(forWritingTo: tmp) else {
            done("Dosya yazılamadı"); return
        }
        let c = NWConnection(to: src, using: .tcp)
        var header: Data? = Data(), got: Int64 = 0, finished = false, last = Date()
        func finish(_ err: String?) {
            guard !finished else { return }
            finished = true
            try? fh.close()
            c.cancel()
            if err == nil {
                do { try FileManager.default.moveItem(at: tmp, to: dest) } catch { try? FileManager.default.removeItem(at: tmp); done("Dosya kaydedilemedi"); return }
            } else {
                try? FileManager.default.removeItem(at: tmp)
            }
            done(err)
        }
        func watchdog() {
            guard !finished else { return }
            if Date().timeIntervalSince(last) > 20 { finish("Bağlantı koptu 😕"); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: watchdog)
        }
        func step() {
            c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { d, _, complete, err in
                guard !finished else { return }
                if var d, !d.isEmpty {
                    last = Date()
                    if header != nil {
                        header!.append(d)
                        guard let i = header!.firstIndex(of: 10) else {
                            if header!.count > 16_384 { finish("Anlaşılmayan cevap") } else { step() }
                            return
                        }
                        let m = try? JSONDecoder().decode(VisitMsg.self, from: header![header!.startIndex..<i])
                        guard let m, m.t == "file", m.fsize == f.size else {
                            finish(m?.reason.map { VisitNames.clean($0, max: 120) } ?? "Gönderen dosyayı vermedi"); return
                        }
                        d = Data(header![(i + 1)...])
                        header = nil
                    }
                    let take = d.prefix(Int(min(Int64(d.count), f.size - got)))      // fazlası yazılmaz
                    do { try fh.write(contentsOf: take) } catch { finish("Diske yazılamadı (yer var mı?)"); return }
                    got += Int64(take.count)
                    progress(Double(got) / Double(max(1, f.size)))
                    if got == f.size { finish(nil); return }
                }
                if err != nil || complete { finish("Bağlantı koptu 😕"); return }
                step()
            }
        }
        c.stateUpdateHandler = { st in
            if case .failed = st { finish("Gönderene ulaşamadım (DockPet'i açık mı?)") }
            if case .waiting = st { finish("Gönderene ulaşamadım (DockPet'i açık mı?)") }
        }
        c.start(queue: .main)
        write(c, VisitMsg(t: "get", fid: token)) { step() }
        watchdog()
    }

    private func readLine(_ c: NWConnection, buf: VisitLineReader = VisitLineReader(), done: @escaping (Data?) -> Void) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] d, _, complete, err in
            switch buf.feed(d, end: err != nil || complete) {
            case .line(let line): done(line)
            case .fail: done(nil)
            case .more: self?.readLine(c, buf: buf, done: done)
            }
        }
    }

    private func write(_ c: NWConnection, _ m: VisitMsg, then: @escaping () -> Void) {
        var d = (try? Self.encoder.encode(m)) ?? Data()
        d.append(10)
        c.send(content: d, completion: .contentProcessed { _ in then() })
    }

    /// Ziyaret gönderir; `timeout` içinde cevap gelmezse nil
    func send(_ m: VisitMsg, to ep: NWEndpoint, timeout: Double = 2.5, reply: @escaping (VisitMsg?) -> Void) {
        final class Once { var done = false }
        let once = Once()
        let c = NWConnection(to: ep, using: .tcp)
        let finish: (VisitMsg?) -> Void = { r in
            guard !once.done else { return }
            once.done = true
            c.cancel()
            reply(r)
        }
        c.stateUpdateHandler = { st in
            if case .failed = st { finish(nil) }
            if case .waiting = st { finish(nil) }        // ulaşılamıyor (ör. ağ izni yok, adres yanlış)
        }
        c.start(queue: .main)
        write(c, m) { [weak self] in
            self?.readLine(c) { d in finish(d.flatMap { try? JSONDecoder().decode(VisitMsg.self, from: $0) }) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { finish(nil) }
    }
}
