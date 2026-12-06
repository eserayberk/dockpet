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
    // MARK: Ziyaret: gelen taraf

    /// Gelen ziyaret mesajı: kabul edilirse misafir zombi yola çıkar
    func receiveVisit(_ m: VisitMsg, host: NWEndpoint.Host? = nil) -> VisitMsg {
        let now = CACurrentMediaTime()
        guard m.v == 1, m.t == "visit",
              var act = m.move.flatMap(VisitAction.init(rawValue:))
                ?? m.act.flatMap({ VisitAction(rawValue: $0) ?? (VisitAction.legacy.contains($0) ? .fist : nil) }) else {
            return VisitMsg(t: "no", reason: "Anlaşılmayan istek")
        }
        let visitor = CharKind(rawValue: m.char ?? "") ?? .fallback
        // özel hareketi yalnız sahibi yapar: başka karakterle gelirse eski sürümlere giden yedeği oynanır
        if let owner = act.owner, owner != visitor { act = act.fallback }
        let from = VisitNames.clean(m.from ?? "", max: 24)
        guard !from.isEmpty else { return VisitMsg(t: "no", reason: "Adsız ziyaret") }
        guard visitorsOn else { return VisitMsg(t: "no", reason: "Ziyaretçi kabul etmiyor 🚪") }
        guard !blockedVisitors.contains(from) else { return VisitMsg(t: "no", reason: "Seni engellemiş 🚫") }
        guard guest == nil else { return VisitMsg(t: "no", reason: "Şu an başka bir misafiri var, birazdan dene") }
        if act == .bomb && bombUntil != nil { return VisitMsg(t: "no", reason: "Elinde zaten bomba var 💣") }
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
                  let port = m.fport.flatMap(NWEndpoint.Port.init(rawValue:)), let host else {
                return VisitMsg(t: "no", reason: "Dosyayı kabul edemedim (en fazla 100 MB)")
            }
            gift = .file(VisitFile(name: VisitFile.clean(name), size: size, peek: m.peek.map { String($0.prefix(250)) },
                                   src: .hostPort(host: host, port: port), token: id))
        }
        if let d = m.snd {
            guard let a = VisitAudio.validate(d, name: m.sname ?? "ses") else { return VisitMsg(t: "no", reason: "Sesi kabul edemedim (çalınamıyor ya da 5 MB'tan büyük)") }
            gift = .audio(a)
        }
        if let s = m.yt {
            guard let id = VisitGift.youtubeID(s) else { return VisitMsg(t: "no", reason: "YouTube bağlantısı kabul edilmedi") }
            gift = .youtube(id)
        }
        let shakeOnly = act.rude && !rudeOn                             // ev sahibinin kuralı: nah/orta parmak yerine yumruk sallanır
        if shakeOnly { act = .fist }
        lastVisitFrom[from] = now
        var recent = visitModel.recent.filter { $0 != from }
        recent.insert(from, at: 0)
        visitModel.recent = Array(recent.prefix(5))
        UserDefaults.standard.set(visitModel.recent, forKey: "visitRecent")

        let homeMidX = outgoing.map { $0.homeX + petFrame.width / 2 } ?? petFrame.midX
        let scr = outgoing?.screen ?? currentScreen(for: petFrame).frame
        let ground = PetController.ground(of: NSScreen.screens.first { $0.frame == scr } ?? PetController.dockScreen())
        let g = Guest(act: act, from: from, text: VisitNames.clean(m.text ?? "", max: 60), hostX: homeMidX,
                      ground: ground, screen: scr, delay: m.delay ?? 0, char: visitor, shakeOnly: shakeOnly, gift: gift)
        guest = g
        if let u = gifURL {
            // KLIPY GIF'i doğrudan KLIPY'den yüklenir; misafir hareketine başlamadan gelirse o bırakır, sonra gelirse hemen gösterilir
            Klipy.load(u) { [weak self, weak g] d in
                guard let self, let d, var im = VisitImage.validate(d, name: from, max: kKlipyGIFMax) else { return }
                im.remote = u
                if let g, self.guest === g, !g.fired.contains(1) { g.gift = .image(im); return }
                let f = self.petFrame
                self.showGift(.image(im), from: from, at: pt(f.midX, f.minY + kFootPad + svgHeight(charFX().top) + 8),
                              screen: self.currentScreen(for: f).frame)
            }
        }
        return VisitMsg(t: "ack", dur: g.total + 0.3)
    }

    func wideGlyph(_ s: String, at p: CGPoint, color: UInt32, size: CGFloat, v: CGVector, life: CGFloat = 1.6) {
        var q = Particle(kind: .zzz, p: p, v: v, life: life, size: size, color: color)
        q.glyph = s
        q.drag = 0.4
        q.wide = true
        add(q)
    }

    /// Misafir zombinin bir karesi: yürüyerek gelir, hareketi yapar, koşarak gider
    func updateGuest(now: CFTimeInterval, dt: CGFloat) {
        guard let gu = guest else { if state.guest != nil { state.guest = nil }; return }
        var t = now - gu.startAt
        guard t >= 0 else { return }                                   // gönderenin zombisi daha ekranından çıkmadı
        // ev sahibi başka ziyarete gitmiş: misafir yanına varınca dönmesini bekler, hareket (ve hediye) dönünce başlar
        let waiting = t >= gu.enterT && !gu.fired.contains(1) && outgoing != nil
        if waiting { gu.startAt = now - gu.enterT; t = gu.enterT }
        let gs = gu.s
        let w = winSize().width
        let k = max(0.6, gSize)
        if t >= gu.total {
            guest = nil
            state.guest = nil
            infoFlash(gu.act.cute ? "Güle güle \(gu.from) 👋" : "Hıh, gitti… 😤", 0xB49CFF, now + 2.2)
            return
        }
        showFxLayer()

        // yaylar ve zıplama (ev sahibininkiyle aynı)
        gu.sqV += (-320 * gs.squash - 14 * gu.sqV) * dt
        gs.squash += gu.sqV * dt
        gu.headV += (-260 * gs.headDY - 13 * gu.headV) * dt
        gs.headDY = max(-30, min(30, gs.headDY + gu.headV * dt))
        gu.brainV += (-180 * gs.brainDY - 9 * gu.brainV) * dt
        gs.brainDY = max(-70, min(8, gs.brainDY + gu.brainV * dt))
        if gu.lift > 0 || gu.vy > 0 {
            gu.vy -= 1800 * max(0.35, gSize) * dt
            gu.lift += gu.vy * dt
            if gu.lift <= 0 { gu.lift = 0; gu.vy = 0; gu.sqV += 2.5 }
        }
        gs.airborne = gu.lift > 0

        let hostHead = outgoing == nil ? world(455, 330) : pt(gu.targetX - gu.dir * w * 0.62, gu.ground + kFootPad + svgHeight(330))

        if waiting {
            gs.walking = false
            gs.look = CGPoint(x: gu.face * CGFloat(0.5 + 0.4 * sin(now * 1.3)), y: 0.15)   // etrafa bakınır
            if Int(now * 2) != Int((now - Double(dt)) * 2) { gu.sqV += 0.6 }             // ayağını vurur
        } else if t < gu.enterT {
            // kenardan yürüyerek gelir
            let u = CGFloat(t / gu.enterT)
            gu.x = gu.edgeX + (gu.targetX - gu.edgeX) * u
            gs.walking = true
            gs.walkPhase += dt * (gu.act == .boo ? 6 : 11)
            gs.look = CGPoint(x: gu.face * 0.9, y: 0.1)
            if gu.once(0) {
                if sleeping { wake(startle: false) }
                if gu.act == .boo {                                        // sinsice gelir: ev sahibi fark etmez, öbür tarafa bakar
                    if outgoing == nil { beginReaction(look: CGPoint(x: -gu.dir * 0.9, y: 0.2), mouth: 1, for: gu.enterT + 0.2) }
                } else {
                    infoFlash("\(gu.from) ziyarete geliyor 👀", 0xB49CFF, now + 2.6)
                    if outgoing == nil { beginReaction(look: CGPoint(x: gu.dir * 0.9, y: 0.1), mouth: 1.1, for: gu.enterT + 0.5) }
                }
            }
        } else if t < gu.enterT + gu.actT {
            gs.walking = false
            if gu.once(1) {
                gu.exitFromX = gu.x
                if let gift = gu.gift {
                    showGift(gift, from: gu.from, at: pt(gu.x, gu.ground + kFootPad + svgHeight(charFX(gu.s.charOverride ?? .fallback).top) + 8),
                             screen: gu.screen)
                }
            }
            runGuestAct(gu, at: t - gu.enterT, dt: dt, now: now, hostHead: hostHead)
            gu.exitFromX = gu.x
        } else {
            // koşarak geri gider
            if gu.once(2) {
                gs.gesture = nil; gs.waving = false; gs.music = 0; gs.rage = 0; gs.hug = 0; gs.hugPartner = nil; gs.tilt = 0
                gs.act = nil; gs.highFivePalmY = nil; gs.chibiTapTarget = nil; gs.embrace = 0; gs.tantrumTime = nil; gs.stretching = false; gs.squint = 0; gu.prop = nil
                state.hug = 0; state.hugPartner = nil
            }
            gs.anger = max(0, gs.anger - dt)
            let u = CGFloat((t - gu.enterT - gu.actT) / gu.exitT)
            gu.x = gu.exitFromX + (gu.edgeX - gu.exitFromX) * u
            gs.walking = true
            gs.walkPhase += dt * 16
            gs.look = CGPoint(x: gu.dir * 0.9, y: 0.1)
        }

        // ağız
        var mt: CGFloat = 1
        if gs.anger > 0.25 { mt = 0.55 }
        if gs.gesture != nil { mt = 1.12 + 0.1 * gesturePump(gs.gestureP) }
        if gs.rage > 0.05 { mt = 1 + 0.3 * gs.rage }
        if gs.music > 0.5 || gs.waving { mt = 1.15 }
        if let mo = gu.mouthT { mt = mo; gu.mouthT = nil }
        gs.mouth += (mt - gs.mouth) * min(1, dt * 10)

        gs.origin = pt(gu.x - w / 2, gu.ground + gu.lift)
        let showText = waiting || (t >= gu.enterT - 0.4 && t < gu.enterT + gu.actT + 0.4)
        let words = gs.chibiTapTarget == nil ? gu.text : "ばか、ばか、ばか！"
        state.guest = GuestDraw(s: gs, name: gu.from, text: waiting ? "Evde yok… bekliyorum ⏳" : words, showText: showText, prop: gu.prop,
                                spectators: gs.tantrumTime == nil ? [] : gu.spectators)
        _ = k
    }

    /// Yumruk: misafir yan yana durduğu yerden kolunu kurar, atılıp yumruğu ev sahibinin yüzüne indirir ve yerine döner.
    /// Ev sahibi ters yöne takla atarak uçar, inince başı döner.
    func guestPunch(_ gu: Guest, at: Double, dt: CGFloat, hostHead: CGPoint) {
        let gs = gu.s, hit = 0.75
        gs.anger = 0.75
        gs.gestureSide = gu.face
        gs.gesture = at < 2.0 ? .fist : nil
        // kol kalkar (0→0.18), atılışta itişin tepesine (0.257) varır, bekler, iner (0.86→1)
        gs.gestureP = at < 0.55 ? CGFloat(at / 0.55) * 0.18
            : at < hit ? 0.18 + CGFloat((at - 0.55) / (hit - 0.55)) * 0.077
            : at < 1.3 ? 0.257 : min(1, 0.86 + CGFloat((at - 1.3) / 0.7) * 0.14)
        guestLunge(gu, reach: (gs.charOverride ?? .fallback).def.punchReach, e: lungeEnv(at, from: 0.5, hit: hit, hold: 1.0, back: 1.5), dt: dt)
        guard gu.once(10, at >= hit) else { return }
        gu.sqV -= 1.2
        let p = pt(hostHead.x + gu.dir * 34 * gSize, hostHead.y)
        wideGlyph("💥", at: p, color: 0xFFB547, size: 26 * max(0.6, gSize), v: CGVector(dx: -gu.dir * 30, dy: 40), life: 0.8)
        guard outgoing == nil, !state.dragging else { return }
        bonk(side: gu.dir, speed: 1300, at: p)
        endAct()
        let k = max(0.35, gSize)
        vx = -gu.dir * 560 * k                                   // misafirin ters yönüne
        vy = 950 * k
        thrown = true; punchSpin = vx < 0 ? -345 : 345; wallHits = 0
        var f = petFrame
        f.origin.y += 2
        placePanel(f.origin)
    }

    /// Atılma eğrisi: `from`'a kadar yerinde, `hit`'te temas, `hold`'a kadar bekler, `back`'te yerine dönmüş olur
    func lungeEnv(_ at: Double, from: Double, hit: Double, hold: Double, back: Double) -> CGFloat {
        at < from ? 0 : at < hit ? smooth01(CGFloat((at - from) / (hit - from)))
            : at < hold ? 1 : 1 - smooth01(CGFloat(min(1, (at - hold) / (back - hold))))
    }

    /// Misafiri yan yana durduğu yerden ev sahibine doğru `e` kadar götürür (1: merkezler arası `reach` pt × boyut)
    func guestLunge(_ gu: Guest, reach: CGFloat, e: CGFloat, dt: CGFloat) {
        let gs = gu.s
        let hostX = gu.targetX - gu.dir * winSize().width * 0.62       // ev sahibinin durduğu yer (uçunca peşinden gitmesin)
        let nx = gu.targetX - gu.dir * max(0, abs(gu.targetX - hostX) - reach * gSize) * e
        gs.walking = abs(nx - gu.x) > 0.3
        if gs.walking { gs.walkPhase += dt * 18 }
        gu.x = nx
    }

    /// El hareketi zarfı: `up`'ta kalkmış, `down`'dan sonra iner (itiş yok: avuç sabit durur)
    func steadyHand(_ at: Double, up: Double, down: Double) -> CGFloat {
        at < up ? CGFloat(at / up) * 0.16 : at < down ? 0.16 : min(1, 0.86 + CGFloat((at - down) / 0.5) * 0.14)
    }

    /// Ev sahibinin yüzünün ortası (ekran); ev sahibi ziyaretteyse misafirin baktığı yer
    func hostFace(_ fallback: CGPoint) -> CGPoint {
        guard outgoing == nil else { return fallback }
        let cf = charFX()
        return world((cf.eyes[0].x + cf.eyes[1].x) / 2, (cf.eyes[0].y * 2 + cf.mouth.y) / 3)
    }

    /// Ev sahibi yerinden zıplar (korku, sevinç)
    func hostHop(_ v: CGFloat) {
        guard outgoing == nil, !state.dragging, !state.airborne else { return }
        vy = v * max(0.35, gSize)
        var f = petFrame
        f.origin.y += 2
        placePanel(f.origin)
    }

    /// Çak bir beşlik: ikisi de açık avucu kaldırır, misafir atılır, avuçlar ortada şaklar
    func guestHighFive(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, hit = 0.8
        let visitor = gs.charOverride ?? .fallback
        // Uyarlanan kol karşı avucun yüksekliğine uzanır; iki uyarlanan karşılaşınca küçük sıralı olanın avucu hedeftir.
        let vr = visitor.def.highFiveRank, hr = gChar.def.highFiveRank
        let visitorAdapts = vr > 0, hostAdapts = hr > 0
        let palmY = (hr < vr ? gChar : visitor).def.highFivePalm.y
        if visitorAdapts { gs.highFivePalmY = palmY }
        if hostAdapts { state.highFivePalmY = at < 1.9 ? palmY : nil }
        gs.gestureSide = gu.face
        gs.gesture = at < 1.9 ? .open : nil
        gs.gestureP = steadyHand(at, up: 0.4, down: 1.4)
        guestLunge(gu, reach: highFiveReach(gs.charOverride ?? .fallback, gChar), e: lungeEnv(at, from: 0.35, hit: hit, hold: 1.2, back: 1.7), dt: dt)
        if gu.once(11, at > 0.15) && outgoing == nil { startGesture(.open, side: gu.dir) }     // ev sahibi de avucunu kaldırır
        guard gu.once(12, at >= hit) else { return }
        let mid = pt((petWorld(gs, 455, 300).x + hostHead.x) / 2, hostHead.y + 20 * gSize)
        wideGlyph("Şak!", at: mid, color: 0xFFB547, size: 18 * max(0.6, gSize), v: CGVector(dx: 0, dy: 60), life: 0.9)
        burst(.spark, at: mid, count: 14, speed: 60...200, life: 0.4...0.8, size: 3...6, colors: [0xFFE36B, 0xFF9EE0, 0x8FFFF0, 0xFFFFFF])
        gu.sqV += 1.4
        if gu.lift == 0 { gu.vy = 420 * max(0.35, gSize) }
        guard outgoing == nil else { return }
        hostHop(420)
        soothe(0.3)
        flash = ("Çaaak! ✋", 0xFFE36B, now + 2)
    }

    /// Sarıl: misafir yanına sokulur, yakın kolunu ev sahibinin omzuna atar, ev sahibi de; birlikte sallanırlar
    func guestHug(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s
        let e = lungeEnv(at, from: 0.1, hit: 0.6, hold: 2.5, back: 3.0)
        guestLunge(gu, reach: kHugReach, e: e, dt: dt)
        let h = smooth01(CGFloat((at - 0.4) / 0.4)) * (1 - smooth01(CGFloat((at - 2.3) / 0.4)))
        let sway = CGFloat(sin(at * 4.2)) * 5 * h
        gs.hug = h; gs.hugSide = gu.face; gs.hugPartner = gChar
        gs.tilt = gu.face * 6 * h + sway                                     // hugPose bu ±6 yaslanmayı varsayar
        gs.mouth = 1.12
        if outgoing == nil && !state.dragging {
            state.hug = h; state.hugSide = gu.dir; state.hugPartner = gs.charOverride ?? .fallback
            if h > 0.05 { state.tilt = gu.dir * 6 * h + sway }
        }
        if h > 0.5 && now > gu.nextGlyph {
            gu.nextGlyph = now + 0.3
            let hostX = gu.targetX - gu.dir * winSize().width * 0.62
            wideGlyph("♥", at: pt((gu.x + hostX) / 2, gu.ground + kFootPad + svgHeight(250)), color: [0xFF7CC0, 0xFF9EE0, 0xFF5A8A].randomElement()!,
                      size: .random(in: 12...17), v: CGVector(dx: .random(in: -25...25), dy: .random(in: 45...70)), life: 1.3)
        }
        if gu.once(24, at > 0.9) && outgoing == nil {
            soothe(0.6)
            flash = (["Sarılmaya bayılırım 🤗", "Ne tatlısın 🥰", "Gel buraya 🤗"].randomElement()!, 0xFF9EE0, now + 2.4)
        }
    }

    /// Hediye: misafir kutuyu ikisinin arasına bırakır, ev sahibi eğilip bakar, kapak fırlar, sürpriz çıkar
    func guestGift(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s, g = max(0.6, gSize), openAt = 1.6
        let hostX = gu.targetX - gu.dir * winSize().width * 0.62
        let floorY = gu.ground + kFootPad, boxX = (gu.x + hostX) / 2
        let x0 = gu.x - gu.dir * 40 * gSize, y0 = floorY + 70 * gSize
        let u = CGFloat(min(1, at / 0.5))
        var pr = VisitProp(kind: .gift, p: pt(x0 + (boxX - x0) * u, y0 + (floorY - y0) * u * u + 40 * g * 4 * u * (1 - u)))
        pr.open = smooth01(CGFloat((at - openAt) / 0.4))
        pr.alpha = 1 - smooth01(CGFloat((at - 2.7) / 0.6))
        gu.prop = pr
        gs.look = at < openAt ? CGPoint(x: gu.face * 0.5, y: 0.8) : CGPoint(x: gu.face * 0.9, y: 0.1)
        if gu.once(13, at > 0.5) && outgoing == nil {
            beginReaction(look: CGPoint(x: gu.dir * 0.4, y: 0.8), mouth: 1.15, for: openAt - 0.5)      // kutuya bakar
        }
        guard gu.once(14, at >= openAt) else { return }
        let top = pt(boxX, floorY + 26 * g)
        burst(.spark, at: top, count: 18, speed: 80...240, life: 0.6...1.1, size: 3...6,
              colors: [0xFF7CC0, 0xFFD84A, 0x8FFFF0, 0xB8F04A, 0xC9B3FF], up: true, gravity: 260)
        wideGlyph(["🍪", "🎈", "⭐", "🧁", "🍬", "🌸"].randomElement()!, at: top, color: 0xFFFFFF, size: 20 * g,
                  v: CGVector(dx: 0, dy: 70), life: 1.6)
        guard outgoing == nil else { return }
        hostHop(520)
        soothe(0.5)
        flash = (["Teşekkürler! 🥰", "Bana mı?! 🥹", "Ne güzel! 🎁"].randomElement()!, 0xFF9EE0, now + 2.4)
        for i in 0..<3 {
            wideGlyph("♥", at: world(455 + CGFloat(i - 1) * 120, 200), color: 0xFF7CC0, size: 14,
                      v: CGVector(dx: CGFloat(i - 1) * 30, dy: 60), life: 1.3)
        }
    }

    /// Böö!: misafir sinsice gelir (ev sahibi öbür tarafa bakar), kollarını kaldırıp bağırır; ev sahibi panikle zıplar
    func guestBoo(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s, k = max(0.6, gSize)
        gs.rage = at < 1.0 ? 0.8 * smooth01(CGFloat(at / 0.12)) : max(0, gs.rage - dt * 3)   // kollar havada
        guestLunge(gu, reach: 96, e: lungeEnv(at, from: 0, hit: 0.15, hold: 0.9, back: 1.3), dt: dt)
        if gu.once(15) {
            gu.sqV -= 2
            if gu.lift == 0 { gu.vy = 500 * max(0.35, gSize) }
            wideGlyph((gs.charOverride ?? .fallback).def.speech?("BÖÖ!") ?? "BÖÖ!", at: petWorld(gs, 455 + gu.face * 150, 100), color: 0x7A3CFF, size: 22 * k,
                      v: CGVector(dx: gu.face * 30, dy: 60), life: 1.2)
            if outgoing == nil && !state.dragging {
                endAct()
                hostHop(1050)                                            // panikle zıplar (havada gözler büyür)
                for side in [-1.0, 1.0] as [CGFloat] {
                    var q = Particle(kind: .sweat, p: world(455 + side * 230, 260), v: CGVector(dx: side * 60, dy: 60),
                                     life: 0.9, size: 2.6, color: 0x8FD3FF)
                    q.gravity = 420
                    add(q)
                }
                flash = ("AAAA! 😱", 0xB49CFF, now + 1.8)
            }
        }
        if at > 1.0 && at < 2.4 && now > gu.nextGlyph {                   // misafir kıkırdar
            gu.nextGlyph = now + 0.35
            gu.sqV += 0.6
            wideGlyph(["ha", "hi", "ha!"].randomElement()!, at: petWorld(gs, 455, 160), color: 0xFFE36B, size: 13 * k,
                      v: CGVector(dx: .random(in: -20...20), dy: 45), life: 1)
        }
        if gu.once(16, at > 1.7) && outgoing == nil {
            addAnger(0.15, reason: .poke)
            flash = (["Korkuttun beni! 😤", "Kalbim yerinden çıktı! 😵"].randomElement()!, 0xFF8A4A, now + 2.2)
        }
    }

    /// Pasta at: misafir pastayı kavisli fırlatır, ev sahibinin yüzüne yapışır; krema yavaşça akıp söner
    func guestPie(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s, k = max(0.6, gSize), throwAt = 0.6, fly = 0.55
        gs.gestureSide = gu.face
        gs.gesture = at < throwAt + 0.4 ? .open : nil
        gs.gestureP = steadyHand(at, up: 0.35, down: throwAt)
        let hand = petWorld(gs, 455 + gu.face * 230, 380), face = hostFace(hostHead)
        if at < throwAt {
            gu.prop = VisitProp(kind: .pie, p: hand)
        } else if at < throwAt + fly {
            let u = CGFloat((at - throwAt) / fly)
            gu.prop = VisitProp(kind: .pie, p: pt(hand.x + (face.x - hand.x) * u, hand.y + (face.y - hand.y) * u + 60 * k * 4 * u * (1 - u)),
                                rot: -gu.dir * 360 * u)
        } else {
            gu.prop = nil
        }
        if gu.once(17, at >= throwAt + fly) {
            burst(.drool, at: face, count: 8, speed: 40...140, life: 0.6...1.0, size: 3...6, colors: [0xFFF6E8, 0xFFFBF3], gravity: 320)
            if outgoing == nil && !state.dragging {
                state.pie = 1
                sqV += 1.5; headV -= 150
                flash = ("Pff! 🥧", 0xFFE6C0, now + 2)
            }
        }
        if at > throwAt + fly + 0.2 && at < 2.8 && now > gu.nextGlyph {        // misafir güler
            gu.nextGlyph = now + 0.35
            gu.sqV += 0.6
            wideGlyph(["ha", "hah", "ha!"].randomElement()!, at: petWorld(gs, 455, 160), color: 0xFFE36B, size: 13 * k,
                      v: CGVector(dx: .random(in: -20...20), dy: 45), life: 1)
        }
        if gu.once(18, at > 2.0) && outgoing == nil {                            // silkelenir
            headV += 160; sqV += 1
            addAnger(0.1, reason: .poke)
            flash = (["Hıh! 😤", "Kremalı kaldım! 😑"].randomElement()!, 0xFF8A4A, now + 2)
        }
    }
}
