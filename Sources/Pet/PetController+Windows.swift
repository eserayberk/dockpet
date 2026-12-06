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

/// Pencereyle temas mesafesi (1× pt); Madam Foster’ın genişliği kulak hizasında ölçülür.
func windowBodyHalf(_ character: CharKind) -> CGFloat { character == .foster ? 42 : 54 }

// MARK: - Pencereler: yaslanma, saklanma, itme, sürüklenen pencereyle itilme

/// Başka bir uygulamanın penceresi (Cocoa koordinatı, y yukarı). `prev`: bir önceki okumadaki yeri, `dt`: aradaki süre
struct Win { let id: Int; let pid: pid_t; let r: CGRect; let prev: CGRect; let dt: CGFloat }

enum WinPlay { case lean, hide, push }

struct WinGame {
    let kind: WinPlay
    let id: Int
    let s: CGFloat             // pencerenin hangi kenarı (-1 sol, 1 sağ): yaslanırken/iterken karakter bu kenarın dışında, saklanırken içinde
    var edge: CGFloat          // kenarın son bilinen x'i
    var phase = 0              // 0 yerine yürüyor · 1 oynuyor (saklanma: 1 içeri giriyor, 2 saklı, 3 çıkıyor)
    var until: CFTimeInterval = 0
    var nextPeek: CFTimeInterval = 0
    var peekUntil: CFTimeInterval = 0
    var peeking = false
    var pushed: CGFloat = 0
    var reach: CGFloat = 0     // itişte avucun karakterin ortasından uzandığı en uzak yer (pt): avuç kenara değsin
    var ax: AXUIElement?       // gerçekten itilecek pencere (Erişilebilirlik izni)
    var axStart: CGPoint = .zero
    var axMax: CGFloat = 0
}

extension PetController {
    var bodyHalf: CGFloat { windowBodyHalf(gChar) * gSize }

    /// Tam ekran ya da ekranı neredeyse kaplayan pencere: oyunlara katılmaz (yalnız önündeki pencereleri örtmesi hesaba katılır)
    func isFull(_ w: Win) -> Bool {
        guard let v = NSScreen.screens.first(where: { $0.frame.intersects(w.r) })?.visibleFrame else { return false }
        return w.r.width >= v.width * 0.9 && w.r.height >= v.height * 0.9
    }

    /// Cocoa dikdörtgeninin CG/AX (sol üst köşe, y aşağı) konumu
    func cgOrigin(_ r: CGRect) -> CGPoint { CGPoint(x: r.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - r.maxY) }

    /// Pencereleri okur. İzin gerekmez: yalnız konum ve sahip okunur, pencere adı okunmaz.
    /// Fare basılıyken ya da pencere oyunu sürerken sık, yoksa seyrek.
    func pollWindows(_ now: CFTimeInterval, force: Bool = false) {
        let busy = NSEvent.pressedMouseButtons & 1 != 0 || winGame != nil
        guard force || now - lastWinPoll > (busy ? 0.05 : 0.3) else { return }
        let dt = CGFloat(max(0.01, now - lastWinPoll))
        lastWinPoll = now
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        var old: [Int: CGRect] = [:]
        for w in wins { old[w.id] = w.r }
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let me = getpid()
        wins = list.compactMap { d in
            guard (d[kCGWindowLayer as String] as? Int) == 0, (d[kCGWindowAlpha as String] as? Double ?? 1) > 0.1,
                  let pid = d[kCGWindowOwnerPID as String] as? pid_t, pid != me,
                  let id = d[kCGWindowNumber as String] as? Int,
                  let b = d[kCGWindowBounds as String] as? NSDictionary, let cg = CGRect(dictionaryRepresentation: b),
                  cg.width >= 120, cg.height >= 80 else { return nil }
            let r = CGRect(x: cg.minX, y: top - cg.maxY, width: cg.width, height: cg.height)
            return Win(id: id, pid: pid, r: r, prev: old[id] ?? r, dt: dt)
        }
    }

    func updateWindows(now: CFTimeInterval, dt: CGFloat, f: inout NSRect) {
        guard (winOn || winGame != nil) && !petHidden && outgoing == nil && guest == nil && bombUntil == nil else { endWinGame(); return }   // misafir ya da bomba gelince görünür kalsın
        let before = lastWinPoll
        pollWindows(now)
        if lastWinPoll != before && !state.dragging && !state.airborne { windowBumps(now, f: &f) }
        if winGame != nil {
            updateWinGame(now: now, dt: dt, f: &f)
        } else if !(winOn && walkMode && idleFree) {                     // kendiliğinden yalnız gezinirken
            nextWinGame = max(nextWinGame, now + 10)
        } else if now > nextWinGame {
            nextWinGame = now + 30                                          // uygun pencere yoksa yarım dakika sonra yine bakar
            startWinGame([.lean, .lean, .hide, .push].randomElement()!)
        }
    }

    /// Kullanıcının sürüklediği pencerenin kenarı karakterin içinden geçerse onu iter; hızlıysa devirir.
    /// Yukarıdan inen alt kenar kafaya çarparsa ezer.
    func windowBumps(_ now: CFTimeInterval, f: inout NSRect) {
        guard NSEvent.pressedMouseButtons & 1 != 0 else { return }
        let foot = f.minY + kFootPad, head = foot + svgHeight(charFX().top), h = bodyHalf
        let hidingIn = winGame?.kind == .hide ? winGame?.id : nil       // saklandığı pencere çekilince "Böö!" olur, itmez
        for w in wins where w.id != hidingIn && !isFull(w) && w.r.minY < foot + svgHeight(400) && w.r.maxY > foot + 10 {
            // sağ kenar sağa ya da sol kenar sola gidiyor (pencere gövdesi kenarın arkasında): karakteri önüne katar
            for (e, e0, d) in [(w.r.maxX, w.prev.maxX, CGFloat(1)), (w.r.minX, w.prev.minX, -1)] {
                let c = f.midX, v = (e - e0) / w.dt
                guard v * d > 40, (e - c) * d > -h, (e0 - c) * d < h * 0.5 else { continue }
                if sleeping { wake(startle: true) }
                endAct()
                endWinGame()
                let wanted = f.origin.x + e + d * h - c
                let l = xLimits(currentScreen(for: f), f)
                f.origin.x = max(l.lo, min(l.hi, wanted))
                if abs(f.origin.x - wanted) > 1 {                        // ekran kenarıyla pencere arasında sıkıştı
                    if now - lastWinBump > 0.4 {
                        lastWinBump = now
                        bonk(side: d, speed: max(600, abs(v)), at: pt(f.midX + d * h, foot + svgHeight(400)))
                    }
                    continue
                }
                state.facing = -d
                thrown = true                                             // durunca yeri kaydedilir
                if abs(v) > 900 {                                         // sert çarptı: havalanıp takla atar, inince başı döner
                    vx = max(-2400, min(2400, v * 0.9))
                    vy = 420 * max(0.35, gSize)
                    punchSpin = d * 540
                    sqV -= 2; headV -= 200; brainV -= 300
                    if now - lastWinBump > 0.6 { flash = (["Hey! 😵", "Dikkat! 💥", "Ayy! 😵‍💫"].randomElement()!, 0xFFB547, now + 1.6) }
                    lastWinBump = now
                    addAnger(0.12, reason: .thrown)
                } else {
                    vx = v
                    if now - lastWinBump > 1.5 {
                        flash = (["Hop hop! 😠", "İtme beni! 😤", "Yer mi kalmadı?! 😒"].randomElement()!, 0xFF8A4A, now + 1.6)
                        addAnger(0.05, reason: .shake)
                    }
                    lastWinBump = now
                }
            }
            let c = f.midX
            if w.r.minY < w.prev.minY - 2, w.prev.minY >= head - 4, w.r.minY < head, w.r.minX < c + h, w.r.maxX > c - h, now - lastWinBump > 0.6 {
                lastWinBump = now
                sqV += 3; headV += 220; brainV += 320
                flash = (["Ezildim! 🫠", "Kafam! 😵", "Ay tepem! 💢"].randomElement()!, 0xFFB547, now + 1.6)
                addAnger(0.08, reason: .shake)
            }
        }
    }

    /// En yakın uygun pencere kenarını seçip oyunu başlatır. Uygun pencere: Dock hizasına kadar inen, karakterden uzun,
    /// kullanılacak kenarı önündeki başka bir pencerenin altında kalmayan
    @discardableResult
    func startWinGame(_ k: WinPlay) -> Bool {
        let f = petFrame, screen = currentScreen(for: f), sf = screen.frame, l = xLimits(screen, f)
        let foot = f.minY + kFootPad, top = foot + svgHeight(charFX().top), mid = foot + svgHeight(400), h = bodyHalf
        var best: (w: Win, s: CGFloat, d: CGFloat)?
        for (i, w) in wins.enumerated() where !isFull(w) && w.r.minY <= foot + 6 && w.r.maxY >= top + 10 && w.r.width > h * 4 {
            for s: CGFloat in k == .hide ? [1] : [-1, 1] {               // saklanınca hep sağ kenardan bakar: el sallayan sağ el görünsün
                let edge = s > 0 ? w.r.maxX : w.r.minX
                let x = edge + s * h * (k == .hide ? 1.2 : 0.85)          // yürüyeceği yer: kenarın dışı
                // ekranda görünür olmalı: kenar karakterin boyu boyunca, durduğu yer ve (saklanırken) arkasına gireceği alan
                let ys = [foot + 4, mid, top]
                var spots = ys.map { CGPoint(x: edge - s * 4, y: $0) } + ys.map { CGPoint(x: x, y: $0) }
                if k == .hide { spots += ys.flatMap { y in [0.5, 1.4, 2.2].map { CGPoint(x: edge - s * h * $0, y: y) } } }
                let ox = x - f.width / 2
                guard ox >= l.lo, ox <= l.hi, edge > sf.minX + 2, edge < sf.maxX - 2,
                      !wins[..<i].contains(where: { o in spots.contains { o.r.contains($0) } }) else { continue }
                let d = abs(x - f.midX)
                if d < 900 && d < best?.d ?? .infinity { best = (w, s, d) }
            }
        }
        guard let b = best else { return false }
        endAct()
        walkingNow = false
        winGame = WinGame(kind: k, id: b.w.id, s: b.s, edge: b.s > 0 ? b.w.r.maxX : b.w.r.minX)
        return true
    }

    func endWinGame() {
        guard let g = winGame else { return }
        winGame = nil
        if panel.level != .statusBar {                                   // saklanırken pencerenin arkasındaydı
            panel.level = .statusBar
            if panel.isVisible && !petHidden { panel.orderFrontRegardless() }
        }
        if g.kind == .push && state.gesture == .open { endGesture() }
        state.pushing = false
        if g.peeking { greetUntil = 0 }
        leanTilt = 0
        actLook = nil
        actMouth = nil
        state.walking = false
        nextWinGame = CACurrentMediaTime() + .random(in: 120...200)      // biri bitince en az 2 dakika yenisi yok
        saveX()
    }

    /// Pencere oyununda bir yere yürür; varınca true
    func winWalk(to x: CGFloat, dt: CGFloat, f: inout NSRect) -> Bool {
        let d = x - f.midX
        if abs(d) < 2 { f.origin.x += d; state.walking = false; return true }
        state.facing = d > 0 ? 1 : -1
        f.origin.x += state.facing * min(abs(d), 70 * max(0.4, gSize) * dt)
        state.walking = true
        state.walkPhase += dt * 12
        actLook = nil
        return false
    }

    func updateWinGame(now: CFTimeInterval, dt: CGFloat, f: inout NSRect) {
        guard var g = winGame else { return }
        if state.dragging || sleeping || state.act != nil || rageStart != nil || menuIsOpen || state.airborne {
            let found = g.kind == .hide && g.phase >= 2
            endWinGame()
            if found { flash = ("Buldun beni! 😆", 0xB49CFF, now + 2) }
            return
        }
        let foot = f.minY + kFootPad, mid = foot + svgHeight(400), h = bodyHalf
        let w = wins.first { $0.id == g.id && $0.r.minY <= foot + 10 }      // hâlâ ekranda ve Dock hizasına iniyor
        let edge = w.map { g.s > 0 ? $0.r.maxX : $0.r.minX }
        defer { if winGame != nil { winGame = g } }

        switch g.kind {
        case .lean:
            if g.phase == 0 {
                guard let edge else { endWinGame(); return }
                g.edge = edge
                guard winWalk(to: edge + g.s * h * 0.85, dt: dt, f: &f) else { return }
                g.phase = 1
                g.until = now + .random(in: 8...14)
                leanTilt = -g.s * 9                                        // sırtını kenara verir
                actLook = CGPoint(x: g.s * 0.6, y: 0.15)
                actMouth = 0.85
                sqV += 0.6
            } else if edge.map({ abs($0 - g.edge) > 3 }) ?? true {        // pencere çekildi: sendeler
                endWinGame()
                state.tilt = -g.s * 26
                headV -= 160; brainTiltV += -g.s * 120; sqV -= 1
                flash = (["Hop! 😳", "Duvarım nereye gitti?! 😳", "Az kalsın düşüyordum! 😵"].randomElement()!, 0xFFB547, now + 1.8)
            } else if now > g.until {
                endWinGame()
                sqV += 0.5
            }

        case .hide:
            guard let w, let edge else {
                if g.phase == 0 { endWinGame() } else { winBoo(now) }       // pencere kapandı ya da küçüldü
                return
            }
            let hideX = edge - g.s * h * 1.4, outX = edge + g.s * h * 1.2
            switch g.phase {
            case 0:
                guard winWalk(to: outX, dt: dt, f: &f) else { return }
                panel.level = .normal                                          // gerçekten pencerenin arkasına geçer: örtmeyi sistem yapar
                panel.order(.below, relativeTo: g.id)
                g.phase = 1
            case 1:
                guard winWalk(to: hideX, dt: dt, f: &f) else { return }
                g.phase = 2
                g.edge = edge
                g.until = now + .random(in: 25...40)
                g.nextPeek = now + .random(in: 2.5...5)
            case 2:
                if abs(edge - g.edge) > 30 || (!g.peeking && !w.r.contains(CGPoint(x: f.midX, y: mid))) { winBoo(now); return }   // pencere çekildi
                if now > g.until && !g.peeking { g.phase = 3; return }
                if g.peeking {
                    if g.peekUntil == 0 {
                        guard winWalk(to: edge + g.s * h * 0.35, dt: dt, f: &f) else { return }
                        g.peekUntil = now + 1.8
                        greetUntil = g.peekUntil                              // kenardan el sallar
                        actLook = CGPoint(x: g.s * 0.8, y: 0)
                    } else if now > g.peekUntil {
                        actLook = nil
                        guard winWalk(to: hideX, dt: dt, f: &f) else { return }
                        g.peeking = false
                        g.peekUntil = 0
                        g.nextPeek = now + .random(in: 3...6)
                    }
                } else if now > g.nextPeek {
                    g.peeking = true
                }
            default:
                guard winWalk(to: outX, dt: dt, f: &f) else { return }
                endWinGame()
                flash = ("Ce-ee! 👀", 0xB49CFF, now + 2)
                jump()
            }

        case .push:
            if g.phase == 0 {
                guard let w, let edge else { endWinGame(); return }
                g.edge = edge
                guard winWalk(to: edge + g.s * h * 0.85, dt: dt, f: &f) else { return }
                g.phase = 1
                state.facing = -g.s
                actLook = CGPoint(x: -g.s, y: 0.1)
                leanTilt = -g.s * 6
                state.pushing = true
                startGesture(.open, side: -g.s)                               // açık avuçla itiş itiş
                let sf = currentScreen(for: f).frame
                if winPushReal && AXIsProcessTrusted() && w.r.size != sf.size, let ax = axWindow(w) {
                    // ekran kenarına dayalı pencere de itilir: en fazla %30'u ekran dışına taşar
                    let room = (g.s > 0 ? w.r.minX - sf.minX : sf.maxX - w.r.maxX) + w.r.width * 0.3
                    g.axMax = min(60, max(0, room))
                    if g.axMax >= 8 { g.ax = ax.e; g.axStart = ax.origin }          // AX'in kendi köşesinden kaydırılır
                }
            } else if gestureStart == nil || state.gesture != .open {
                endWinGame()
                flash = g.ax != nil ? (["Oh be, yer açıldı 😌", "İşte böyle! 💪"].randomElement()!, 0x9BE04A, now + 2)
                                    : (["Iıh… kıpırdamıyor 😣", "Çok ağır bu! 😩"].randomElement()!, 0xFFB547, now + 2)
            } else {
                // avuç kenara değsin: kolu kısa olan yaklaşır, uzun olan geri durur
                if state.gestureP > 0.2, let r = openPalmReach(dir: -g.s, center: panel.frame.width / 2 + state.slide) { g.reach = max(g.reach, r) }
                if g.reach > 0 { f.origin.x += (g.edge + g.s * (g.reach - 2) - f.midX) * min(1, dt * 6) }
                if let ax = g.ax, NSEvent.pressedMouseButtons & 1 == 0 {
                    let off = g.axMax * smooth01((state.gestureP - 0.18) / 0.62), delta = off - g.pushed
                    if delta >= 1 {
                        g.pushed = off
                        g.edge -= g.s * delta                                      // karakter kenarın peşinden gider
                        var p = CGPoint(x: g.axStart.x - g.s * off, y: g.axStart.y)
                        if let v = AXValueCreate(.cgPoint, &p) { AXUIElementSetAttributeValue(ax, kAXPositionAttribute as CFString, v) }
                    }
                } else if g.ax == nil {
                    actSweat(now)                                              // izin yok: zorlanır ama pencere kıpırdamaz
                }
            }
        }
    }

    /// Saklandığı pencere çekildi: "Böö!"
    func winBoo(_ now: CFTimeInterval) {
        endWinGame()
        flash = ("Böö! 👻", 0xB49CFF, now + 2)
        poseUntil = now + 1.4
        jump()
        burst(.spark, at: world(455, 300), count: 14, speed: 80...240, life: 0.5...0.9, size: 3...6,
              colors: [0xFFFFFF, 0xC9B3FF, 0xFFF3A0], up: true)
    }

    /// CG penceresinin Erişilebilirlik karşılığı: aynı uygulamada ortası aynı yerde olan pencere.
    /// Köşe karşılaştırılmaz: CG sınırları AX çerçevesinden birkaç pt içeride olabiliyor (görünmez kenar payı).
    func axWindow(_ w: Win) -> (e: AXUIElement, origin: CGPoint)? {
        let app = AXUIElementCreateApplication(w.pid)
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &v) == .success, let list = v as? [AXUIElement] else { return nil }
        let o = cgOrigin(w.r), mid = CGPoint(x: o.x + w.r.width / 2, y: o.y + w.r.height / 2)
        func value<T>(_ e: AXUIElement, _ attr: String, _ type: AXValueType, _ zero: T) -> T? {
            var r: CFTypeRef?
            guard AXUIElementCopyAttributeValue(e, attr as CFString, &r) == .success, let r, CFGetTypeID(r) == AXValueGetTypeID() else { return nil }
            var out = zero
            return AXValueGetValue(r as! AXValue, type, &out) ? out : nil
        }
        for e in list {
            guard let p = value(e, kAXPositionAttribute, .cgPoint, CGPoint.zero), let sz = value(e, kAXSizeAttribute, .cgSize, CGSize.zero),
                  abs(p.x + sz.width / 2 - mid.x) < 3, abs(p.y + sz.height / 2 - mid.y) < 3,
                  abs(sz.width - w.r.width) < 30, abs(sz.height - w.r.height) < 30 else { continue }
            return (e, p)
        }
        return nil
    }
}
