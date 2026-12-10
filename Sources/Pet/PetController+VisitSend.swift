import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

extension PetController: VisitHost {
    // MARK: VisitHost (gidiş, kabul, son gelenler ve engellenenler VisitSession'da; burada görsel etkileri)

    // Karakterlerin özel ziyaret hareketleri, ipuçları ve kısayollar bunları okur (durum VisitSession'da)
    var outgoing: VisitSession.Outgoing? { visits.outgoing }
    var guest: Guest? { visits.guest }
    var voiceOn: Bool { visits.voiceOn }
    var visitModel: VisitModel { visits.model }
    func sendVisit(_ act: VisitAction) { visits.send(act) }

    var rudeOn: Bool { temper.rudeOn }

    func visitScreen(for f: NSRect) -> (frame: CGRect, openL: Bool, openR: Bool) {
        let s = body.currentScreen(for: f)
        return (s.frame, body.edgeOpen(s, -1, f), body.edgeOpen(s, 1, f))
    }

    func visitGround(_ screen: CGRect) -> CGFloat {
        body.ground(of: body.screens().first { $0.frame == screen } ?? body.dockScreen())
    }

    func visitCue(_ c: VisitCue, now: CFTimeInterval) {
        switch c {
        case .leave:
            if temper.rageStart != nil { temper.finishRage(now) }
            temper.endGesture()
            endAct()
        case .unreachable:
            Analytics.track("visit_fail")
            brainV -= 120
        case .bombPassed:
            bombGame.pass(); state.bomb = nil; temper.endGesture()
        case .setOff:
            closeVisit()
            temper.endGesture()
            sqV -= 1.5; brainV -= 250
        case .walk(let facing, let dt):
            state.walking = true; state.facing = facing; state.walkPhase += dt * 15
        case .gone:
            state.walking = false
            panel.orderOut(nil)                     // başka ekranda yarım görünmesin
        case .back(let p):
            placePanel(p)
            panel.orderFrontRegardless()
            flash = (["Döndüm! 😈", "Görev tamam 😎", "Hehe, gördü mü? 😏"].randomElement()!, 0x9BE04A, now + 2.4)
        case .home(let p):
            state.walking = false
            sqV += 1.5; headV += 120
            lastOrigin = p
            body.save(x: p.x)
        case .lateGift(let gift, let from):
            let f = petFrame
            showGift(gift, from: from, at: pt(f.midX, f.minY + kFootPad + svgHeight(charFX().top) + 8), screen: body.currentScreen(for: f).frame)
        case .guestLeft:
            state.guest = nil
        }
    }
}

extension PetController {
    // MARK: Ziyaret: gönderen taraf

    func openVisit() {
        let esc = { [weak self] in
            guard let self else { return }
            if self.visitModel.showGIFs { self.visitModel.showGIFs = false } else { self.closeVisit() }   // Esc: önce seçiciden geri
        }
        guard popups.open(.visit, card: visitModel, onCancel: esc, {
            closeMenu()
            visitModel.status = nil
            brainV -= 200
            sqV += 0.8
            let host = VisitHostView(rootView: VisitView(m: visitModel))
            host.model = visitModel
            host.onImage = { [weak self] d, n in self?.attachImage(d, name: n) }
            host.onFile = { [weak self] u in self?.attachFile(u) }
            return host
        }) else { return }
        // ⌘V: panoda resim (dosya, veri ya da resim bağlantısı) varsa eklenir; yoksa yazı metin kutusuna normal yapıştırılır
        popups.watch(NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, self.visitIsOpen, e.window === self.popups.window(.visit),
                  e.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, e.charactersIgnoringModifiers == "v",
                  self.pasteVisitImage(strict: true) else { return e }
            return nil
        })
    }

    func closeVisit() { popups.close(.visit) }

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
    /// `ready`: ek hazır olunca ya da eklenemeyince (ses sıkıştırması arka planda biter)
    func attachFile(_ u: URL, direct: Bool = false, ready: (() -> Void)? = nil) {
        guard visitIsOpen || direct else { return }
        var isDir: ObjCBool = false
        let size = FileChef.fileSize(u)
        guard FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), !isDir.boolValue,
              FileManager.default.isReadableFile(atPath: u.path), size > 0, size <= kVisitFileMax else {
            visitModel.status = ("Dosya okunamadı ya da çok büyük (en fazla 100 MB)", true); ready?(); return
        }
        let job = UUID()
        visitModel.attachJob = job                                     // sıkıştırma sürerken başka ek seçilirse sonucu atılır
        if UTType(filenameExtension: u.pathExtension)?.conforms(to: .audio) == true {
            // ses ziyaretle gider, karşıda kendiliğinden çalar: 1 MB'a sığmıyorsa AAC'ye sıkıştırılır; çok uzunsa dosya olarak gider
            visitModel.status = ("Ses sıkıştırılıyor…", false)
            if direct { infoFlash("Ses sıkıştırılıyor… 🎵", 0x8FD3FF, CACurrentMediaTime() + 2) }
            Task { @MainActor [weak self] in
                let a = try? await VisitAudio.prepare(u)
                guard let self, self.visitModel.attachJob == job else { return }
                if let a {
                    self.visitModel.clearAttachment()
                    self.visitModel.audio = a
                    self.visitModel.status = nil
                    self.brainV -= 140
                } else {
                    self.attachPlainFile(u, size: size)
                }
                ready?()
            }
            return
        }
        attachPlainFile(u, size: size)
        ready?()
    }

    /// Dosya ziyaretle değil, karşı taraf isteyince ayrı bağlantıyla akıtılır
    private func attachPlainFile(_ u: URL, size: Int64) {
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
        let send = { [weak self] in
            guard let self else { return }
            guard self.visitModel.hasAttachment, self.outgoing == nil, !self.visitModel.sending else {
                self.infoFlash(self.visitModel.status?.text ?? "Bunu gönderemem 😕", 0xFFB547, CACurrentMediaTime() + 2.6); return
            }
            self.visitModel.selected = peer.id
            self.visitModel.text = ""
            self.sendVisit(.gift)
        }
        if dropModel.kind == .youtube {
            visitModel.youtube = VisitGift.youtubeID(SummaryCache.key(u))
            send()
        } else if dropModel.kind == .image, let d = try? Data(contentsOf: u) {
            attachImage(d, name: u.lastPathComponent, direct: true)
            send()
        } else {
            attachFile(u, direct: true, ready: send)                  // ses arka planda sıkıştırılır, hazır olunca gider
        }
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
            defer { self.popups.window(.visit)?.makeKey() }
            if UTType(filenameExtension: u.pathExtension)?.conforms(to: .image) != true { self.attachFile(u); return }
            guard FileChef.fileSize(u) <= 64 * 1024 * 1024, let d = try? Data(contentsOf: u) else {
                self.visitModel.status = ("Dosya okunamadı ya da çok büyük", true); return
            }
            self.attachImage(d, name: u.lastPathComponent)
        }
    }

    func closeGift() {
        visits.giftPlayer?.stop()
        visits.giftPlayer = nil
        visits.giftPanel?.orderOut(nil)
        visits.giftPanel?.contentView = nil          // video oynuyorsa sussun
        visits.giftPanel = nil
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
                if self.visits.giftPlayer?.isPlaying == true { self.visits.giftPlayer?.stop(); return }      // tıklayınca durdur / yeniden çal
                self.visits.giftPlayer = try? AVAudioPlayer(data: a.data)
                self.visits.giftPlayer?.play()
            }
            onOpen = play
            onSave = { [weak self] in self?.saveGift(a.data, name: a.name) }
            DispatchQueue.main.async(execute: play)                    // bir kez kendiliğinden çalar
        case .youtube(let id):
            onSave = { NSWorkspace.shared.open(URL(string: "https://www.youtube.com/watch?v=\(id)")!) }   // ⬇︎ yerine: YouTube'da aç
        }
        let open = onOpen, save = onSave
        let view = GiftView(gift: gift, from: from, dl: dl,
                            onOpen: { Analytics.track("gift", ["action": "open", "kind": gift.kind]); open() },
                            onSave: save.map { s in { Analytics.track("gift", ["action": "save", "kind": gift.kind]); s() } },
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
        visits.giftPanel = gp
        let what = { if case .file = gift { return "bir dosya" } else if case .youtube = gift { return "bir video" } else if case .audio = gift { return "bir ses" } else { return "bir resim" } }()
        infoFlash("\(from) \(what) getirdi 🎁", 0xB49CFF, CACurrentMediaTime() + 2.6)
    }

    /// Misafirin mesajı: yapışkan not olarak bırakılır, ✕ ile kapanana kadar kalır. Hediye de geldiyse polaroidin köşesine yapışır
    func showNote(_ text: String, from: String, at p: CGPoint, screen: CGRect) {
        if visits.notePanels.count >= kMaxNotes { closeNote(visits.notePanels[0]) }       // ağdan sınırsız not gelip ekranı doldurmasın
        let np = KeyPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: NoteView(text: text, from: from,
                                                    onClose: { [weak self, weak np] in if let np { self?.closeNote(np) } },
                                                    onDrag: { [weak self, weak np] active in self?.dragGift(active, np) }))
        let size = host.fittingSize
        np.isOpaque = false
        np.backgroundColor = .clear
        np.hasShadow = false
        np.level = .statusBar
        np.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        np.hidesOnDeactivate = false
        np.contentView = host
        np.setContentSize(size)
        np.onCancel = { [weak self, weak np] in if let np { self?.closeNote(np) } }
        let k = CGFloat(visits.notePanels.count % 5) * 16                                 // üst üste binmesin: biraz kaydır
        var o = NSPoint(x: p.x - size.width / 2 + k, y: p.y - k)
        if let g = visits.giftPanel?.frame { o = NSPoint(x: g.maxX - 48 + k, y: g.minY + 6 - k) }
        o.x = max(screen.minX + 4, min(screen.maxX - size.width - 4, o.x))
        o.y = max(screen.minY + 4, min(screen.maxY - size.height - 4, o.y))
        np.setFrameOrigin(NSPoint(x: round(o.x), y: round(o.y)))
        np.orderFrontRegardless()
        visits.notePanels.append(np)
    }

    func closeNote(_ np: NSPanel) {
        np.orderOut(nil)
        np.contentView = nil
        visits.notePanels.removeAll { $0 === np }
    }

    /// Polaroidi ya da notu fareyle taşır (ekran koordinatında: pencere kaydıkça görünüm koordinatı titremesin)
    func dragGift(_ active: Bool, _ panel: NSPanel? = nil) {
        guard let gp = panel ?? visits.giftPanel, active else { visits.giftDrag = nil; return }
        let m = NSEvent.mouseLocation
        if visits.giftDrag == nil { visits.giftDrag = (m, gp.frame.origin) }
        if let d = visits.giftDrag { gp.setFrameOrigin(NSPoint(x: d.origin.x + m.x - d.mouse.x, y: d.origin.y + m.y - d.mouse.y)) }
    }

    /// İndirilenler'de boş bir ad (ağdan gelir: temizlenir, aynı ad varsa " 2" eklenir)
    func downloadsURL(_ name: String) -> URL? {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first.map { VisitFile.freeURL(name, in: $0) }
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
        visits.net.fetch(f, to: u, progress: { dl.progress = $0 }) { [weak self] err in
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
}
