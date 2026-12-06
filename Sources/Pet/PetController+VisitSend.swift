import AppKit
import AVFoundation
import Carbon
import Network
import SystemConfiguration
import CoreAudio
import IOKit.ps
import IOKit.pwr_mgt
import NaturalLanguage
import PDFKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers
import Vision
import WebKit
#if canImport(FoundationModels)
import FoundationModels
#endif

extension PetController {
    // MARK: Ziyaret: gönderen taraf

    func openVisit() {
        guard !visitIsOpen else { return }
        closeSettings(); closeClipboard(); closeDrop(); closeChat(); closeMenu()
        visitIsOpen = true
        walkingNow = false
        state.walking = false
        visitModel.status = nil
        visitModel.shown = false
        let p = KeyPanel(contentRect: NSRect(origin: .zero, size: visitWindowSize()),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.isMovable = false
        let host = VisitHostView(rootView: VisitView(m: visitModel))
        host.model = visitModel
        host.onImage = { [weak self] d, n in self?.attachImage(d, name: n) }
        host.onFile = { [weak self] u in self?.attachFile(u) }
        p.contentView = host
        p.onCancel = { [weak self] in
            guard let self else { return }
            if self.visitModel.showGIFs { self.visitModel.showGIFs = false } else { self.closeVisit() }   // Esc: önce seçiciden geri
        }
        visitPanel = p
        positionVisit()
        p.orderFrontRegardless()
        p.makeKey()
        DispatchQueue.main.async { [weak self] in self?.visitModel.shown = true }
        brainV -= 200
        sqV += 0.8
        // ⌘V: panoda resim (dosya, veri ya da resim bağlantısı) varsa eklenir; yoksa yazı metin kutusuna normal yapıştırılır
        visitKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, self.visitIsOpen, e.window === self.visitPanel,
                  e.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, e.charactersIgnoringModifiers == "v",
                  self.pasteVisitImage(strict: true) else { return e }
            return nil
        }
        visitMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.closeVisit()
        }
    }

    func closeVisit() {
        guard visitIsOpen else { return }
        visitIsOpen = false
        visitModel.shown = false
        visitModel.showIP = false
        visitModel.showGIFs = false
        visitModel.peerQuery = ""
        visitModel.showRecent = false
        visitModel.showBlocked = false
        if let m = visitMonitor { NSEvent.removeMonitor(m); visitMonitor = nil }
        if let m = visitKeyMonitor { NSEvent.removeMonitor(m); visitKeyMonitor = nil }
        visitModel.dropTarget = false
        nextSwitch = CACurrentMediaTime() + 2
        let p = visitPanel
        visitPanel = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { p?.orderOut(nil) }
    }

    func positionVisit() {
        guard let p = visitPanel else { return }
        let f = petFrame
        let screen = currentScreen(for: f)
        let charTop = f.minY + kFootPad + svgHeight(charFX().top) + 6
        let size = fitPopup(p, cap: visitWindowSize().height, screen: screen, charTop: charTop)
        let minX = screen.visibleFrame.minX + 4 - kCardPad
        let maxX = screen.visibleFrame.maxX - size.width - 4 + kCardPad
        let x = max(minX, min(maxX, f.midX - size.width / 2))
        let maxY = screen.visibleFrame.maxY - size.height + kCardPad
        let y = min(maxY, charTop - kCardPad)
        let tail = max(-kVisitCardWidth / 2 + 26, min(kVisitCardWidth / 2 - 26, f.midX - (x + size.width / 2)))
        if abs(visitModel.tailX - tail) > 0.5 { visitModel.tailX = tail }
        let o = NSPoint(x: round(x), y: round(y))
        if p.frame.origin != o { p.setFrameOrigin(o) }
    }

    /// Sürüklenen/yapıştırılan/seçilen resmi ziyarete ekler (gönderilebilir boyuta getirir)
    func attachImage(_ data: Data, name: String, direct: Bool = false) {
        guard visitIsOpen || direct else { return }
        do {
            let im = try VisitImage.prepare(data, name: name)
            visitModel.clearAttachment()
            visitModel.image = im
            visitModel.status = nil
            brainV -= 140
        } catch {
            visitModel.status = ((error as? ChefError)?.msg ?? "Resim eklenemedi", true)
        }
    }

    /// Resim olmayan dosya (en fazla 100 MB). Okunmaz: karşı taraf ⬇︎'ye basınca diskten akıtılır.
    /// Metin dosyalarında ilk 250 karakter önizleme olarak gider.
    func attachFile(_ u: URL, direct: Bool = false) {
        guard visitIsOpen || direct else { return }
        var isDir: ObjCBool = false
        let size = FileChef.fileSize(u)
        guard FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), !isDir.boolValue,
              FileManager.default.isReadableFile(atPath: u.path), size > 0, size <= kVisitFileMax else {
            visitModel.status = ("Dosya okunamadı ya da çok büyük (en fazla 100 MB)", true); return
        }
        if UTType(filenameExtension: u.pathExtension)?.conforms(to: .audio) == true, size <= Int64(kVisitAudioMax),
           let d = try? Data(contentsOf: u), let a = VisitAudio.validate(d, name: u.lastPathComponent) {
            visitModel.clearAttachment()                               // küçük ses: ziyaretle gider, karşıda kendiliğinden çalar
            visitModel.audio = a
            visitModel.status = nil
            brainV -= 140
            return
        }
        var peek: String?
        if UTType(filenameExtension: u.pathExtension)?.conforms(to: .plainText) == true,
           let fh = try? FileHandle(forReadingFrom: u), let d = try? fh.read(upToCount: 2048) {
            try? fh.close()
            let t = String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            peek = t.isEmpty ? nil : String(t.prefix(250))
        }
        visitModel.clearAttachment()
        visitModel.file = VisitFile(name: VisitFile.clean(u.lastPathComponent), size: size, peek: peek, url: u)
        visitModel.status = nil
        brainV -= 140
    }

    /// Bırakılan dosya → "Gönder" → seçilen Mac'e hemen hediye olarak gider (ziyaret paneli açılmaz). Birden çok dosyada ilki gider.
    func sendDropped(to peer: VisitPeer) {
        guard let u = dropModel.files.first, outgoing == nil, !visitModel.sending else { return }
        closeDrop()
        visitModel.clearAttachment()
        if dropModel.kind == .youtube {
            visitModel.youtube = VisitGift.youtubeID(SummaryCache.key(u))
        } else if dropModel.kind == .image, let d = try? Data(contentsOf: u) {
            attachImage(d, name: u.lastPathComponent, direct: true)
        } else {
            attachFile(u, direct: true)
        }
        guard visitModel.hasAttachment else {
            infoFlash(visitModel.status?.text ?? "Bunu gönderemem 😕", 0xFFB547, CACurrentMediaTime() + 2.6); return
        }
        visitModel.selected = peer.id
        visitModel.text = ""
        sendVisit(.gift)
    }

    /// Panodaki YouTube bağlantısının video kimliği
    func youtubeID(_ pb: NSPasteboard) -> String? {
        pb.string(forType: .string).flatMap(YouTube.url(in:)).flatMap { VisitGift.youtubeID(SummaryCache.key($0)) }
    }

    /// Panodan resim ekler. GIF bağlantısı önce indirilir (tarayıcı panoya yalnız ilk kareyi koyar, animasyon kaybolur).
    /// `strict` (⌘V): yalnızca resim olduğu belli şeyler; aksi halde false döner, yazı normal yapıştırılır
    func pasteVisitImage(strict: Bool) -> Bool {
        let pb = NSPasteboard.general
        if let id = youtubeID(pb), visitIsOpen {
            visitModel.clearAttachment()
            visitModel.youtube = id
            visitModel.status = nil
            brainV -= 140
            return true
        }
        if let u = VisitHostView.otherFile(pb) { attachFile(u); return true }
        let web = VisitImage.webURL(pb, imageOnly: strict)
        if let (d, n) = VisitImage.read(pb, webGIF: web?.pathExtension.lowercased() == "gif" ? web : nil) {
            attachImage(d, name: n); return true
        }
        guard let web else {
            if !strict { visitModel.status = ("Panoda resim ya da GIF yok 🤔", true) }
            return false
        }
        visitModel.status = ("İndiriliyor… ⬇︎", false)
        var req = URLRequest(url: web, timeoutInterval: 15)
        req.setValue("DockPet", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { [weak self] d, resp, _ in
            let ok = (resp as? HTTPURLResponse).map { (200..<300).contains($0.statusCode) } ?? false
            let name = web.lastPathComponent.isEmpty ? "Web resmi" : web.lastPathComponent.removingPercentEncoding ?? web.lastPathComponent
            DispatchQueue.main.async {
                guard let self else { return }
                if ok, let d, d.count <= 64 * 1024 * 1024 {
                    self.attachImage(d, name: name)
                } else if let (d, n) = VisitImage.read(pb) {                  // indirilemedi: panodaki ilk kare yeter
                    self.attachImage(d, name: n)
                } else {
                    self.visitModel.status = ("Resmi indiremedim 😕", true)
                }
            }
        }.resume()
        return true
    }

    /// KLIPY'den seçilen GIF: önizleme için belleğe yüklenir, karşıya adresi gider
    func pickGIF(_ g: Klipy.Gif) {
        let m = visitModel
        guard m.gifs.picking == nil else { return }
        m.gifs.picking = g.slug
        Klipy.load(g.full) { [weak self] d in
            m.gifs.picking = nil
            guard let self, self.visitIsOpen else { return }
            guard let d, var im = VisitImage.validate(d, name: g.title, max: kKlipyGIFMax) else {
                m.status = ("GIF yüklenemedi 😕", true); m.showGIFs = false; return
            }
            im.remote = g.full
            im.slug = g.slug
            im.query = m.gifs.query.trimmingCharacters(in: .whitespaces)
            m.clearAttachment()
            m.image = im
            m.status = nil
            m.showGIFs = false
            self.brainV -= 140
        }
    }

    func pickVisitImage() {
        let op = NSOpenPanel()
        op.allowsMultipleSelection = false
        op.message = "Götürülecek resmi, GIF'i ya da dosyayı seç"
        op.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)   // ziyaret panelinin üstünde
        NSApp.activate(ignoringOtherApps: true)
        op.begin { [weak self] r in
            guard r == .OK, let u = op.url, let self else { return }
            defer { self.visitPanel?.makeKey() }
            if UTType(filenameExtension: u.pathExtension)?.conforms(to: .image) != true { self.attachFile(u); return }
            guard FileChef.fileSize(u) <= 64 * 1024 * 1024, let d = try? Data(contentsOf: u) else {
                self.visitModel.status = ("Dosya okunamadı ya da çok büyük", true); return
            }
            self.attachImage(d, name: u.lastPathComponent)
        }
    }

    func closeGift() {
        giftPlayer?.stop()
        giftPlayer = nil
        giftPanel?.orderOut(nil)
        giftPanel?.contentView = nil          // video oynuyorsa sussun
        giftPanel = nil
    }

    /// Misafirin bıraktığı hediye: polaroid gibi başının üstünde durur.
    /// Resim: tıklayınca açılır. Dosya: asla açılmaz, yalnızca İndirilenler'e kaydedilir. Video: kartta oynar.
    func showGift(_ gift: VisitGift, from: String, at p: CGPoint, screen: CGRect) {
        closeGift()
        var onOpen: () -> Void = {}
        var onSave: (() -> Void)?
        let dl = GiftDownload()
        switch gift {
        case .image(let im):
            var open = im.remote                                       // KLIPY GIF'i: kopyası tutulmaz, adresi açılır
            if open == nil {
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("DockPet-Gelen", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let tmp = dir.appendingPathComponent(UUID().uuidString + "." + im.ext)
                try? im.data.write(to: tmp)
                open = tmp
            }
            onOpen = { if let open { NSWorkspace.shared.open(open) } }
            if im.remote == nil { onSave = { [weak self] in self?.saveGift(im.data, name: "DockPet \(from).\(im.ext)") } }
        case .file(let f):
            onSave = { [weak self] in self?.downloadGift(f, dl: dl) }
            onOpen = onSave!
        case .audio(let a):
            let play = { [weak self] in
                guard let self else { return }
                if self.giftPlayer?.isPlaying == true { self.giftPlayer?.stop(); return }      // tıklayınca durdur / yeniden çal
                self.giftPlayer = try? AVAudioPlayer(data: a.data)
                self.giftPlayer?.play()
            }
            onOpen = play
            onSave = { [weak self] in self?.saveGift(a.data, name: a.name) }
            DispatchQueue.main.async(execute: play)                    // bir kez kendiliğinden çalar
        case .youtube(let id):
            onSave = { NSWorkspace.shared.open(URL(string: "https://www.youtube.com/watch?v=\(id)")!) }   // ⬇︎ yerine: YouTube'da aç
        }
        let view = GiftView(gift: gift, from: from, dl: dl, onOpen: onOpen, onSave: onSave,
                            onClose: { [weak self] in self?.closeGift() },
                            onDrag: { [weak self] active in self?.dragGift(active) })
        let host = NSHostingView(rootView: view)
        let size = host.fittingSize
        let gp = KeyPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                          backing: .buffered, defer: false)
        gp.isOpaque = false
        gp.backgroundColor = .clear
        gp.hasShadow = false
        gp.level = .statusBar
        gp.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        gp.hidesOnDeactivate = false
        gp.contentView = host
        gp.onCancel = { [weak self] in self?.closeGift() }
        let x = max(screen.minX + 4, min(screen.maxX - size.width - 4, p.x - size.width / 2))
        let y = max(screen.minY + 4, min(screen.maxY - size.height - 4, p.y))
        gp.setFrameOrigin(NSPoint(x: round(x), y: round(y)))
        gp.orderFrontRegardless()
        giftPanel = gp
        let what = { if case .file = gift { return "bir dosya" } else if case .youtube = gift { return "bir video" } else if case .audio = gift { return "bir ses" } else { return "bir resim" } }()
        infoFlash("\(from) \(what) getirdi 🎁", 0xB49CFF, CACurrentMediaTime() + 2.6)
    }

    /// Polaroidi fareyle taşır (ekran koordinatında: pencere kaydıkça görünüm koordinatı titremesin)
    func dragGift(_ active: Bool) {
        guard let gp = giftPanel, active else { giftDrag = nil; return }
        let m = NSEvent.mouseLocation
        if giftDrag == nil { giftDrag = (m, gp.frame.origin) }
        if let d = giftDrag { gp.setFrameOrigin(NSPoint(x: d.origin.x + m.x - d.mouse.x, y: d.origin.y + m.y - d.mouse.y)) }
    }

    /// İndirilenler'de boş bir ad (ağdan gelir: temizlenir, aynı ad varsa " 2" eklenir)
    func downloadsURL(_ name: String) -> URL? {
        let fm = FileManager.default
        guard let dl = fm.urls(for: .downloadsDirectory, in: .userDomainMask).first else { return nil }
        let clean = VisitFile.clean(name), ext = (clean as NSString).pathExtension, base = (clean as NSString).deletingPathExtension
        var u = dl.appendingPathComponent(clean)
        var i = 2
        while fm.fileExists(atPath: u.path) { u = dl.appendingPathComponent(base + " \(i)" + (ext.isEmpty ? "" : "." + ext)); i += 1 }
        return u
    }

    /// Gatekeeper indirilmiş dosya gibi denetlesin
    func quarantine(_ url: URL) {
        var u = url
        var rv = URLResourceValues()
        rv.quarantineProperties = [kLSQuarantineTypeKey as String: kLSQuarantineTypeOtherDownload as String,
                                   kLSQuarantineAgentNameKey as String: "DockPet"]
        try? u.setResourceValues(rv)
    }

    /// Gelen dosya ⬇︎: ancak şimdi gönderenden istenir, parça parça diske yazılır
    func downloadGift(_ f: VisitFile, dl: GiftDownload) {
        guard dl.progress == nil, !dl.saved, let u = downloadsURL(f.name) else { return }
        dl.progress = 0
        dl.error = nil
        visitNet.fetch(f, to: u, progress: { dl.progress = $0 }) { [weak self] err in
            dl.progress = nil
            guard let self else { return }
            if let err {
                dl.error = err
                self.infoFlash(err, 0xFFB547, CACurrentMediaTime() + 2.6)
                return
            }
            dl.saved = true
            self.quarantine(u)
            NSWorkspace.shared.activateFileViewerSelecting([u])
            self.infoFlash("İndirilenler'e kaydettim 💾", 0x9BE04A, CACurrentMediaTime() + 2.2)
        }
    }

    /// İndirilenler'e kaydeder; karantina işareti konur
    func saveGift(_ data: Data, name: String) {
        guard let u = downloadsURL(name) else { return }
        do {
            try data.write(to: u, options: .withoutOverwriting)
            quarantine(u)
            NSWorkspace.shared.activateFileViewerSelecting([u])
            infoFlash("İndirilenler'e kaydettim 💾", 0x9BE04A, CACurrentMediaTime() + 2.2)
        } catch {
            infoFlash("Kaydedemedim 😕", 0xFFB547, CACurrentMediaTime() + 2.2)
        }
    }

    /// Seçili Mac'e ziyaret: önce karşıdan "tamam" gelir, sonra zombi en yakın kenardan koşarak çıkar
    func sendVisit(_ act: VisitAction) {
        let now = CACurrentMediaTime()
        guard outgoing == nil, !visitModel.sending else { return }
        if bombUntil != nil && act != .bomb { visitModel.status = ("Önce bombadan kurtul: Bombayı birine at 💣", true); return }
        guard let pid = visitModel.selected, let peer = visitModel.peers.first(where: { $0.id == pid }) else {
            visitModel.status = ("Önce kime gideceğini seç", true); return
        }
        if rageStart != nil { finishRage(now) }
        endGesture()
        endAct()
        let f = petFrame
        let scr = currentScreen(for: f).frame
        let near: CGFloat = (f.midX - scr.minX) < (scr.maxX - f.midX) ? -1 : 1
        let here = currentScreen(for: f), openL = edgeOpen(here, -1, f), openR = edgeOpen(here, 1, f)
        let dir: CGFloat = openL == openR ? near : (openL ? 1 : -1)          // yanında başka ekran olan kenardan değil, dış kenardan çıkar
        let dist = dir < 0 ? f.maxX - scr.minX + 4 : scr.maxX - f.minX + 4
        let speed = max(360 * max(0.6, gSize), dist / 2.2)
        let exitT = Double(dist / speed)
        let windUp = 0.22                                                   // kart küçülerek kapanırken (closeVisit) koşarsa koşu takılıyor: kapanınca çıkar
        let text = VisitNames.clean(visitModel.text, max: 60)
        let image = visitModel.image, file = visitModel.file, yt = visitModel.youtube
        let msg = VisitMsg(t: "visit", from: VisitNames.me, id: UUID().uuidString, act: act.fallback.rawValue,
                           text: text.isEmpty ? nil : text, delay: peer.isSelf ? 0 : windUp + exitT, char: gChar.rawValue,
                           move: act.fallback == act ? nil : act.rawValue,
                           gif: image?.remote?.absoluteString, img: image?.remote == nil ? image?.data : nil,
                           fname: file?.name, fsize: file?.size, fid: file.flatMap { f in f.url.map { visitNet.offer($0, size: f.size) } },
                           fport: visitNet.port, peek: file?.peek, yt: yt,
                           snd: visitModel.audio?.data, sname: visitModel.audio?.name)
        let carrying = visitModel.hasAttachment
        let who = peer.isSelf ? "Bu Mac" : peer.name
        visitModel.sending = true
        visitModel.status = (carrying ? "\(who) hediye götürülüyor… 🎁" : "\(who) bağlanıyor…", false)
        visitNet.send(msg, to: peer.endpoint, timeout: msg.img != nil || msg.snd != nil ? 20 : 2.5) { [weak self] r in
            guard let self else { return }
            self.visitModel.sending = false
            let now = CACurrentMediaTime()
            guard let r, r.t == "ack", let dur = r.dur, dur > 0, dur < 60 else {
                let why = r?.reason ?? (carrying ? "Ulaşamadım 😕 (aynı Wi-Fi? karşıdaki DockPet bunu alabilecek kadar güncel mi?)"
                                                 : "Ulaşamadım 😕 (ağ izni ya da aynı Wi-Fi?)")
                self.visitModel.status = (why, true)
                self.infoFlash(why, 0xFFB547, now + 2.6)
                self.brainV -= 120
                return
            }
            let passed = act == .bomb && self.bombUntil != nil         // bomba karşıya geçti: elden çıktı
            if passed {
                self.bombUntil = nil; self.state.bomb = nil; self.endGesture()
                self.infoFlash("Kurtuldum! 😅 Bomba \(who) tarafında", 0x9BE04A, now + 2.4)
            }
            guard self.outgoing == nil, !self.state.dragging else { return }
            self.visitModel.status = ("Yola çıktı: \(who) 🏃", false)
            if let slug = image?.slug { Klipy.share(slug, q: image?.query ?? "") }
            self.visitModel.clearAttachment(); self.visitModel.text = ""   // gönderilen mesaj alanda kalmasın
            self.closeVisit()
            self.endGesture()
            if peer.isSelf {                                    // test: evdeki kalır, kopyası misafir gelir; ikili hareketler görünsün
                self.infoFlash("Kopyam geliyor 👀", 0xB49CFF, now + 2)
            } else {
                self.outgoing = Outgoing(phase: 0, dir: dir, homeX: self.petFrame.minX, speed: speed,
                                         awayUntil: now + windUp + exitT + dur, to: who, screen: scr, leaveBy: now + windUp + exitT + 1, start: now + windUp)
                self.infoFlash("\(who) yolundayım! 🏃", 0xB49CFF, now + 2)
            }
            self.sqV -= 1.5; self.brainV -= 250
            if passed { self.infoFlash("Kurtuldum! 😅 Bomba \(who) tarafında", 0x9BE04A, now + 2.4) }
        }
    }

    /// Kendi zombimin gidişi ve dönüşü
    func updateOutgoing(now: CFTimeInterval, dt: CGFloat, f: inout NSRect) {
        guard var o = outgoing else { return }
        let w = f.width
        switch o.phase {
        case 0:
            guard now >= o.start else { break }
            state.walking = true; state.facing = o.dir; state.walkPhase += dt * 15
            f.origin.x += o.dir * o.speed * dt
            if (o.dir < 0 && f.maxX < o.screen.minX - 2) || (o.dir > 0 && f.minX > o.screen.maxX + 2) || now >= o.leaveBy {
                o.phase = 1
                state.walking = false
                panel.orderOut(nil)                     // başka ekranda yarım görünmesin
            }
        case 1:
            if now >= o.awayUntil {
                o.phase = 2
                f.origin.x = o.dir < 0 ? o.screen.minX - w - 2 : o.screen.maxX + 2
                placePanel(f.origin)
                panel.orderFrontRegardless()
                flash = (["Döndüm! 😈", "Görev tamam 😎", "Hehe, gördü mü? 😏"].randomElement()!, 0x9BE04A, now + 2.4)
            }
        default:
            state.walking = true; state.facing = -o.dir; state.walkPhase += dt * 15
            f.origin.x -= o.dir * o.speed * dt
            if (o.dir < 0 && f.minX >= o.homeX) || (o.dir > 0 && f.minX <= o.homeX) {
                f.origin.x = o.homeX
                outgoing = nil
                state.walking = false
                sqV += 1.5; headV += 120
                lastOrigin = f.origin
                UserDefaults.standard.set(Double(o.homeX), forKey: "petX")
                return
            }
        }
        outgoing = o
    }
}
