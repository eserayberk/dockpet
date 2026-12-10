import AVFoundation
import Network
import SwiftUI

/// Ziyaretin ağı: `VisitNet` (testlerde sahte)
protocol VisitLink: AnyObject {
    var onPeers: ([VisitPeer]) -> Void { get set }
    var onVisit: (VisitMsg, NWEndpoint.Host?) -> VisitMsg { get set }
    /// Dosya isteklerinin geleceği port (dinleyici hazır değilse nil)
    var port: UInt16? { get }
    func start(name: String)
    func addManual(_ ip: String)
    func removeManual(_ ip: String)
    /// Dosyayı karşıya teklif eder; karşıya gidecek anahtarı döner
    func offer(_ url: URL, size: Int64) -> String
    /// `timeout` içinde cevap gelmezse nil
    func send(_ m: VisitMsg, to ep: NWEndpoint, timeout: Double, reply: @escaping (VisitMsg?) -> Void)
    func fetch(_ f: VisitFile, to dest: URL, progress: @escaping (Double) -> Void, done: @escaping (String?) -> Void)
}
extension VisitNet: VisitLink {}

/// Ziyaretin görünür anları (görseli `VisitHost.visitCue` çizer)
enum VisitCue: Equatable {
    case leave                                  // yola çıkmadan: öfke nöbeti, el hareketi ve tuhaflık biter
    case unreachable                            // karşıdan "tamam" gelmedi: irkilir
    case bombPassed                             // bomba karşıya geçti: elden çıkar
    case setOff                                 // yola çıkıyor (ya da kopyası gidiyor): ziyaret kartı kapanır, el hareketi biter, hoplar
    case walk(facing: CGFloat, dt: CGFloat)     // ekrandan çıkarken ya da dönerken her kare
    case gone                                   // ekrandan çıktı: pencere gizlenir
    case back(NSPoint)                          // döndü: pencere ekranın kenarında (bu konumda) belirir
    case home(NSPoint)                          // evine (bu konuma) vardı
    case lateGift(VisitGift, from: String)      // KLIPY GIF'i misafir hareketine başladıktan sonra geldi: ev sahibinin başının üstünde
    case guestLeft                              // misafir gitti
}

/// Ziyaretin karakterden istedikleri: yeri, durumu ve görsel etkiler. `PetController` sağlar
protocol VisitHost: AnyObject {
    var petFrame: NSRect { get }
    var dragging: Bool { get }
    /// Elde bomba var
    var hasBomb: Bool { get }
    /// Ayıp hareketler açık; kapalıysa gelen nah/orta parmak yumruk sallamaya döner
    var rudeOn: Bool { get }
    /// Karakterin bulunduğu ekranın çerçevesi; openL/openR: o kenarın yanında başka bir ekran var
    func visitScreen(for f: NSRect) -> (frame: CGRect, openL: Bool, openR: Bool)
    /// Ekranın zemini: misafirin penceresinin alt kenarı
    func visitGround(_ screen: CGRect) -> CGFloat
    /// Bilgi balonu (karakterin diline çevrilmez)
    func infoFlash(_ text: String, _ color: UInt32, _ until: CFTimeInterval)
    func visitCue(_ c: VisitCue, now: CFTimeInterval)
    /// Misafirin bir karesi: `t` yola çıkışından beri geçen süre; `waiting`: ev sahibi evde değil, yanında bekliyor
    func guestTick(_ gu: Guest, t: Double, waiting: Bool, dt: CGFloat, now: CFTimeInterval)
}

/// Ziyaret oturumu. Giden: seçili Mac'e ne gönderileceği, karşıdan "tamam" beklenmesi, ekrandan çıkış, yolda kalma ve dönüş.
/// Gelen: kabul ya da ret (yalnız v1 "visit"; adsız, ziyaretçiler kapalı, engelli ad, misafir zaten var, elde bomba varken bomba,
/// bomba dışında aynı addan 8 sn'de bir), son gelenler (en yenisi başta, en fazla 5), engellenenler ve misafirin zaman çizelgesi
/// (ev sahibi evde değilse yanında bekler, süresi dolunca gider). Misafirin hareketleri ve görüntüsü ev sahibinde.
final class VisitSession {
    weak var host: VisitHost?
    let net: VisitLink
    let model = VisitModel()
    private let defaults: UserDefaults
    private let clock: () -> CFTimeInterval
    /// KLIPY GIF'ini indirir (gelen ziyaret)
    var loadGIF: (URL, @escaping (Data?) -> Void) -> Void = { Klipy.load($0, done: $1) }
    /// Gönderilen KLIPY GIF'inin paylaşıldığını bildirir (slug, arama)
    var shareGIF: (String, String) -> Void = { Klipy.share($0, q: $1) }

    struct Outgoing {
        var phase: Int                 // 0 ekrandan çıkıyor, 1 yolda (gizli), 2 dönüyor
        let dir: CGFloat               // çıktığı kenar
        let homeX: CGFloat             // döneceği yer (pencere sol kenarı)
        let speed: CGFloat
        let awayUntil: CFTimeInterval
        let to: String
        let screen: CGRect
        let leaveBy: CFTimeInterval    // bu ana kadar ekrandan çıkamadıysa (bir şey kenarda tuttuysa) yine de gizlenip yola çıkar
        let start: CFTimeInterval      // bu ana kadar yerinde bekler (ziyaret kartı kapanıyor)
    }
    /// Kendi karakteri başka bir Mac'te (ya da yolda); nil: evde
    private(set) var outgoing: Outgoing?
    private(set) var guest: Guest?
    private(set) var lastVisitFrom: [String: CFTimeInterval] = [:]   // 8 sn kuralı; eskiler eklerken budanır
    var visitorsOn: Bool {
        didSet { defaults.set(!visitorsOn, forKey: "visitorsOff") }
    }
    private(set) var blocked: Set<String> {
        didSet { defaults.set(Array(blocked), forKey: "visitBlocked"); model.blocked = blocked }
    }
    var voiceOn: Bool {                        // ziyaretteki sözler sesli (varsayılan kapalı: kapalıyken yalnız yazı)
        didSet { defaults.set(voiceOn, forKey: "voiceOn") }
    }
    /// Misafirin bıraktığı hediyenin kartı: penceresi, çalan sesi, fareyle taşınması (ev sahibi kurar ve kaldırır)
    var giftPanel: NSPanel?
    var giftPlayer: AVAudioPlayer?
    var giftDrag: (mouse: NSPoint, origin: NSPoint)?
    /// Misafirlerin bıraktığı yapışkan notlar (✕ ile kapanana kadar ekranda; en eskisi `kMaxNotes`'ta kalkar)
    var notePanels: [NSPanel] = []

    init(net: VisitLink = VisitNet(), defaults: UserDefaults = .standard, clock: @escaping () -> CFTimeInterval = CACurrentMediaTime) {
        self.net = net
        self.defaults = defaults
        self.clock = clock
        visitorsOn = !defaults.bool(forKey: "visitorsOff")
        blocked = Set(defaults.stringArray(forKey: "visitBlocked") ?? [])
        voiceOn = defaults.bool(forKey: "voiceOn")
        model.blocked = blocked
        model.recent = defaults.stringArray(forKey: "visitRecent") ?? []
    }

    // MARK: Giden

    /// Seçili Mac'e ziyaret: önce karşıdan "tamam" gelir, sonra karakter en yakın kenardan koşarak çıkar.
    /// `act` karşıda bu hareketi bilmeyen eski sürümler için yedeği, `move` yalnız yeni hareketlerde kendisi gider.
    func send(_ act: VisitAction) {
        guard let h = host, outgoing == nil, !model.sending else { return }
        if h.hasBomb && act != .bomb { model.status = ("Önce bombadan kurtul: Bombayı birine at 💣", true); return }
        guard let pid = model.selected, let peer = model.peers.first(where: { $0.id == pid }) else {
            model.status = ("Önce kime gideceğini seç", true); return
        }
        if let why = peer.buildProblem { model.status = (why, true); return }
        h.visitCue(.leave, now: clock())
        let f = h.petFrame
        let (scr, openL, openR) = h.visitScreen(for: f)
        let near: CGFloat = (f.midX - scr.minX) < (scr.maxX - f.midX) ? -1 : 1
        let dir: CGFloat = openL == openR ? near : (openL ? 1 : -1)          // yanında başka ekran olan kenardan değil, dış kenardan çıkar
        let dist = dir < 0 ? f.maxX - scr.minX + 4 : scr.maxX - f.minX + 4
        let speed = max(360 * max(0.6, gSize), dist / 2.2)
        let exitT = Double(dist / speed)
        let windUp = 0.22                                                   // kart küçülerek kapanırken (closeVisit) koşarsa koşu takılıyor: kapanınca çıkar
        let text = VisitNames.clean(model.text, max: 60)
        let image = model.image, file = model.file, yt = model.youtube
        let msg = VisitMsg(t: "visit", from: VisitNames.me, id: UUID().uuidString, act: act.fallback.rawValue,
                           text: text.isEmpty ? nil : text, delay: peer.isSelf ? 0 : windUp + exitT, char: gChar.rawValue,
                           move: act.fallback == act ? nil : act.rawValue,
                           gif: image?.remote?.absoluteString, img: image?.remote == nil ? image?.data : nil,
                           fname: file?.name, fsize: file?.size, fid: file.flatMap { f in f.url.map { net.offer($0, size: f.size) } },
                           fport: net.port, peek: file?.peek, yt: yt,
                           snd: model.audio?.data, sname: model.audio?.name)
        let carrying = model.hasAttachment
        Analytics.track("visit", ["act": act.rawValue, "self": peer.isSelf, "text": msg.text != nil, "gif": msg.gif != nil,
                                  "image": msg.img != nil, "file": msg.fname != nil, "youtube": msg.yt != nil, "sound": msg.snd != nil])
        let who = peer.isSelf ? "Bu Mac" : peer.name
        model.sending = true
        model.status = (carrying ? "\(who) hediye götürülüyor… 🎁" : "\(who) bağlanıyor…", false)
        net.send(msg, to: peer.endpoint, timeout: msg.img != nil || msg.snd != nil ? 20 : 2.5) { [weak self] r in
            guard let self else { return }
            self.model.sending = false
            let now = self.clock()
            guard let r, r.t == "ack", let dur = r.dur, dur > 0, dur < 60 else {
                let why = r?.reason.map { VisitNames.clean($0, max: 120) }      // karşının nedeni (güvenilmez: kısaltılır)
                    ?? (carrying ? "Ulaşamadım 😕 (aynı Wi-Fi? karşıdaki DockPet bunu alabilecek kadar güncel mi?)" : "Ulaşamadım 😕 (ağ izni ya da aynı Wi-Fi?)")
                self.model.status = (why, true)
                self.host?.infoFlash(why, 0xFFB547, now + 2.6)
                self.host?.visitCue(.unreachable, now: now)
                return
            }
            let passed = act == .bomb && self.host?.hasBomb == true             // bomba karşıya geçti: elden çıktı
            if passed {
                self.host?.visitCue(.bombPassed, now: now)
                self.host?.infoFlash("Kurtuldum! 😅 Bomba \(who) tarafında", 0x9BE04A, now + 2.4)
            }
            guard let h = self.host, self.outgoing == nil, !h.dragging else { return }
            self.model.status = ("Yola çıktı: \(who) 🏃", false)
            if let slug = image?.slug { self.shareGIF(slug, image?.query ?? "") }
            self.model.clearAttachment(); self.model.text = ""             // gönderilen mesaj alanda kalmasın
            h.visitCue(.setOff, now: now)
            if peer.isSelf {                                    // test: evdeki kalır, kopyası misafir gelir; ikili hareketler görünsün
                h.infoFlash("Kopyam geliyor 👀", 0xB49CFF, now + 2)
            } else {
                self.outgoing = Outgoing(phase: 0, dir: dir, homeX: h.petFrame.minX, speed: speed,
                                         awayUntil: now + windUp + exitT + dur, to: who, screen: scr, leaveBy: now + windUp + exitT + 1, start: now + windUp)
                h.infoFlash("\(who) yolundayım! 🏃", 0xB49CFF, now + 2)
            }
            if passed { h.infoFlash("Kurtuldum! 😅 Bomba \(who) tarafında", 0x9BE04A, now + 2.4) }
        }
    }

    /// Her kare: kendi karakterinin gidişi ve dönüşü (`f`: karakterin penceresi), sonra misafirin zaman çizelgesi
    func update(now: CFTimeInterval, dt: CGFloat, f: inout NSRect) {
        updateOutgoing(now: now, dt: dt, f: &f)
        updateGuest(now: now, dt: dt)
    }

    private func updateOutgoing(now: CFTimeInterval, dt: CGFloat, f: inout NSRect) {
        guard var o = outgoing else { return }
        let w = f.width
        switch o.phase {
        case 0:
            guard now >= o.start else { break }
            host?.visitCue(.walk(facing: o.dir, dt: dt), now: now)
            f.origin.x += o.dir * o.speed * dt
            if (o.dir < 0 && f.maxX < o.screen.minX - 2) || (o.dir > 0 && f.minX > o.screen.maxX + 2) || now >= o.leaveBy {
                o.phase = 1
                host?.visitCue(.gone, now: now)                 // başka ekranda yarım görünmesin
            }
        case 1:
            if now >= o.awayUntil {
                o.phase = 2
                f.origin.x = o.dir < 0 ? o.screen.minX - w - 2 : o.screen.maxX + 2
                host?.visitCue(.back(f.origin), now: now)
            }
        default:
            host?.visitCue(.walk(facing: -o.dir, dt: dt), now: now)
            f.origin.x -= o.dir * o.speed * dt
            if (o.dir < 0 && f.minX >= o.homeX) || (o.dir > 0 && f.minX <= o.homeX) {
                f.origin.x = o.homeX
                outgoing = nil
                host?.visitCue(.home(f.origin), now: now)
                return
            }
        }
        outgoing = o
    }

    // MARK: Gelen

    /// Gelen ziyaret mesajı: kabul edilirse misafir yola çıkar ("ack" + kalacağı süre), edilmezse "no" + nedeni.
    /// `addr`: bağlantının geldiği adres (götürülen dosya oradan istenir)
    func receive(_ m: VisitMsg, host addr: NWEndpoint.Host? = nil) -> VisitMsg {
        guard let h = host else { return VisitMsg(t: "no", reason: "Kapalı") }
        let now = clock()
        guard m.v == 1, m.t == "visit", let (resolved, visitor) = resolveVisit(m) else {
            return VisitMsg(t: "no", reason: "Anlaşılmayan istek")
        }
        var act = resolved
        let from = VisitNames.clean(m.from ?? "", max: 24)
        guard !from.isEmpty else { return VisitMsg(t: "no", reason: "Adsız ziyaret") }
        guard visitorsOn else { return VisitMsg(t: "no", reason: "Ziyaretçi kabul etmiyor 🚪") }
        if let why = visitBuildProblem(from: m.ver, to: kVisitBuild) { return VisitMsg(t: "no", reason: why) }
        guard !blocked.contains(from) else { return VisitMsg(t: "no", reason: "Seni engellemiş 🚫") }
        guard guest == nil else { return VisitMsg(t: "no", reason: "Şu an başka bir misafiri var, birazdan dene") }
        if act == .bomb && h.hasBomb { return VisitMsg(t: "no", reason: "Elinde zaten bomba var 💣") }
        if act != .bomb, let last = lastVisitFrom[from], now - last < 8 { return VisitMsg(t: "no", reason: "Biraz bekle, daha yeni geldin 😅") }
        var image: VisitImage?
        var gifURL: URL?
        if let s = m.gif {
            guard let u = URL(string: s), Klipy.isMedia(u) else { return VisitMsg(t: "no", reason: "GIF adresi kabul edilmedi") }
            gifURL = u
        }
        if let d = m.img {
            image = VisitImage.validate(d, name: from)
            guard image != nil else { return VisitMsg(t: "no", reason: "Resmi kabul edemedim (PNG/JPEG/GIF, en fazla 3 MB)") }
        }
        var gift = image.map(VisitGift.image)
        if let name = m.fname {
            guard let size = m.fsize, size > 0, size <= kVisitFileMax, let id = m.fid, (1...64).contains(id.count),
                  let port = m.fport.flatMap(NWEndpoint.Port.init(rawValue:)), let addr else {
                return VisitMsg(t: "no", reason: "Dosyayı kabul edemedim (en fazla 100 MB)")
            }
            gift = .file(VisitFile(name: VisitFile.clean(name), size: size, peek: m.peek.map { VisitNames.cap($0, 250) },
                                   src: .hostPort(host: addr, port: port), token: id))
        }
        if let d = m.snd {
            guard let a = VisitAudio.validate(d, name: m.sname ?? "ses") else { return VisitMsg(t: "no", reason: "Sesi kabul edemedim (çalınamıyor ya da 1 MB'tan büyük)") }
            gift = .audio(a)
        }
        if let s = m.yt {
            guard let id = VisitGift.youtubeID(s) else { return VisitMsg(t: "no", reason: "YouTube bağlantısı kabul edilmedi") }
            gift = .youtube(id)
        }
        let shakeOnly = act.rude && !h.rudeOn                      // ev sahibinin kuralı: nah/orta parmak yerine yumruk sallanır
        if shakeOnly { act = .fist }
        lastVisitFrom = lastVisitFrom.filter { now - $0.value < 8 }
        lastVisitFrom[from] = now
        var recent = model.recent.filter { $0 != from }
        recent.insert(from, at: 0)
        model.recent = Array(recent.prefix(5))
        defaults.set(model.recent, forKey: "visitRecent")

        let f = h.petFrame
        let homeMidX = outgoing.map { $0.homeX + f.width / 2 } ?? f.midX
        let scr = outgoing?.screen ?? h.visitScreen(for: f).frame
        let g = Guest(act: act, from: from, text: VisitNames.clean(m.text ?? "", max: 60), hostX: homeMidX,
                      ground: h.visitGround(scr), screen: scr, delay: m.delay ?? 0, char: visitor, shakeOnly: shakeOnly, gift: gift, now: now)
        guest = g
        Analytics.track("visit_in", ["act": act.rawValue, "from_char": visitor.rawValue, "text": !g.text.isEmpty,
                                     "gif": gifURL != nil, "gift": gift?.kind ?? "none"])
        if let u = gifURL {
            // KLIPY GIF'i doğrudan KLIPY'den yüklenir; misafir hareketine başlamadan gelirse o bırakır, sonra gelirse hemen gösterilir
            loadGIF(u) { [weak self, weak g] d in
                guard let self, let d, var im = VisitImage.validate(d, name: from, max: kKlipyGIFMax) else { return }
                im.remote = u
                if let g, self.guest === g, !g.fired.contains(1) { g.gift = .image(im); return }
                self.host?.visitCue(.lateGift(.image(im), from: from), now: self.clock())
            }
        }
        return VisitMsg(t: "ack", dur: g.total + 0.3)
    }

    /// Misafirin zaman çizelgesi: gönderenin karakteri ekranından çıkınca yola çıkar; ev sahibi başka ziyarete gitmişse
    /// yanına varınca dönmesini bekler (hareket ve hediye dönünce başlar); süresi dolunca gider
    private func updateGuest(now: CFTimeInterval, dt: CGFloat) {
        guard let gu = guest else { return }
        var t = now - gu.startAt
        guard t >= 0 else { return }                                   // gönderenin karakteri daha ekranından çıkmadı
        let waiting = t >= gu.enterT && !gu.fired.contains(1) && outgoing != nil
        if waiting { gu.startAt = now - gu.enterT; t = gu.enterT }
        if t >= gu.total {
            guest = nil
            host?.visitCue(.guestLeft, now: now)
            host?.infoFlash(gu.act.cute ? "Güle güle \(gu.from) 👋" : "Hıh, gitti… 😤", 0xB49CFF, now + 2.2)
            return
        }
        host?.guestTick(gu, t: t, waiting: waiting, dt: dt, now: now)
    }

    // MARK: Panel

    /// Ağdaki DockPet'ler değişti: seçili Mac artık yoksa seçim kalkar; başka tek bir Mac varsa o seçilir
    func peersChanged(_ peers: [VisitPeer]) {
        model.peers = peers
        if let sel = model.selected, !peers.contains(where: { $0.id == sel }) { model.selected = nil }
        let others = peers.filter { !$0.isSelf }
        if model.selected == nil && others.count == 1 { model.selected = others[0].id }
    }

    /// Paneldeki IP kutusu: adres listeye eklenir ve seçilir
    func addIP() {
        let ip = model.ip.trimmingCharacters(in: .whitespaces)
        guard !ip.isEmpty else { model.showIP = false; return }
        net.addManual(ip)
        model.selected = "ip:" + ip
        model.ip = ""
        model.showIP = false
    }

    /// Adı engeller ya da engelini kaldırır
    func toggleBlock(_ name: String) {
        if blocked.contains(name) { blocked.remove(name) } else { blocked.insert(name) }
    }
}
