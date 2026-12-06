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
    // MARK: Bilgisayara tepkiler

    /// Bir olaya tepki: süren tuhaflığı keser, uyuyorsa uyandırır
    func beginReaction(look: CGPoint?, mouth: CGFloat?, for dur: Double) {
        endAct()
        poke()
        let now = CACurrentMediaTime()
        reactLook = look
        reactMouth = mouth
        reactUntil = now + dur
    }

    func glyph(_ g: String, at p: CGPoint, color: UInt32, size: CGFloat = 13, v: CGVector = CGVector(dx: 8, dy: 30), life: CGFloat = 2.2) {
        var q = Particle(kind: .zzz, p: p, v: v, life: life, size: size, color: color)
        q.glyph = g
        q.drag = 0.2
        add(q)
    }

    func reactScreenshot() {
        guard reactOn else { return }
        beginReaction(look: CGPoint(x: 0, y: -0.2), mouth: 1.2, for: 1.8)
        poseUntil = CACurrentMediaTime() + 1.8
        state.camFlash = 1
        sqV -= 2.5
        burst(.spark, at: world(455, 300), count: 10, speed: 60...160, life: 0.4...0.8, size: 3...5, colors: [0xFFFFFF, 0xFFF3A0])
        infoFlash("📸 Çekildi!", 0xFFFFFF, CACurrentMediaTime() + 2.2)
    }

    func reactTrash() {
        guard reactOn else { return }
        let now = CACurrentMediaTime()
        guard now - lastTrashReact > 4 else { return }
        lastTrashReact = now
        beginReaction(look: CGPoint(x: -0.6, y: 0.8), mouth: 0.55, for: 2.8)
        greetUntil = now + 2.6                                  // el sallayıp vedalaşır
        flash = ("Güle güle 👋🥲", 0x8FD3FF, now + 2.6)
        for i in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4 + Double(i) * 0.5) { [weak self] in
                guard let self else { return }
                var q = Particle(kind: .sweat, p: self.world(i % 2 == 0 ? 400 : 510, charFX().mouthY - 150),
                                 v: CGVector(dx: 0, dy: -10), life: 0.9, size: 2.4, color: 0x8FD3FF)   // gözyaşı
                q.gravity = 300
                self.add(q)
            }
        }
    }

    func reactNotification() {
        guard reactOn else { return }
        beginReaction(look: CGPoint(x: 0.9, y: -1), mouth: 1.1, for: 2.2)
        brainV -= 380
        headV -= 160
        sqV -= 1.6
        glyph("!", at: world(455, 40), color: 0xFFD23F, size: 22, v: CGVector(dx: 0, dy: 26), life: 1.6)
    }

    func reactCharged() {
        guard reactOn else { return }
        beginReaction(look: CGPoint(x: 0, y: -0.6), mouth: 1.2, for: 1.8)
        jump()
        burst(.spark, at: world(455, 400), count: 14, speed: 60...180, life: 0.5...0.9, size: 3...5.5, colors: [0xFFE36B, 0xFFFFFF, 0xB8F04A])
        infoFlash("⚡ Şarj oluyorum!", 0xFFE36B, CACurrentMediaTime() + 2.4)
    }

    func startScreenshotWatch() {
        let q = NSMetadataQuery()
        q.predicate = NSPredicate(format: "kMDItemIsScreenCapture == 1")
        q.searchScopes = [NSMetadataQueryUserHomeScope]
        NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: q, queue: .main) { [weak self] _ in
            self?.screenshotReady = true                      // eski ekran görüntüleri sayılmaz
        }
        NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidUpdate, object: q, queue: .main) { [weak self] n in
            guard let self, self.screenshotReady,
                  let added = n.userInfo?[NSMetadataQueryUpdateAddedItemsKey] as? [NSMetadataItem], !added.isEmpty else { return }
            let fresh = added.contains { (($0.value(forAttribute: NSMetadataItemFSCreationDateKey) as? Date) ?? .distantPast).timeIntervalSinceNow > -30 }
            if fresh { self.reactScreenshot() }
        }
        q.start()
        screenshotQuery = q
    }

    func startTrashWatch() {
        let path = NSHomeDirectory() + "/.Trash"
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { NSLog("DockPet: çöp kutusu izlenemiyor"); return }
        trashCount = (try? FileManager.default.contentsOfDirectory(atPath: path).count) ?? -1
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        src.setEventHandler { [weak self] in
            guard let self else { return }
            let n = (try? FileManager.default.contentsOfDirectory(atPath: path).count) ?? -1
            defer { self.trashCount = n }
            if n >= 0 && self.trashCount >= 0 && n <= self.trashCount { return }     // boşaltıldı / değişmedi
            self.reactTrash()
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        trashSource = src
    }

    func updateReactions(now: CFTimeInterval, dt: CGFloat) {
        state.camFlash = max(0, state.camFlash - dt * 2.2)
        guard reactOn else { return }
        let calm = !state.dragging && !sleeping && state.act == nil && !menuIsOpen && !settingsIsOpen && !dropIsOpen && !chatIsOpen

        // saniyede bir: yazma hızı, ses
        if now - lastSysTick >= 1 {
            let dtS = lastSysTick == 0 ? 1 : now - lastSysTick
            lastSysTick = now
            let k = SysWatch.keyCount
            let d = Double(k &- lastKeys) / dtS
            lastKeys = k
            keyRate = keyRate * 0.5 + d * 0.5
            if keyRate > 3 {
                lastTypingAt = now
                if typingSince == nil { typingSince = now }
            } else if let ts = typingSince, now - lastTypingAt > 60 {
                _ = ts; typingSince = nil                                        // bir dakika ara verdin
            }
            // uzun süre yazınca: "çok çalıştın"
            if let ts = typingSince, now - ts > 25 * 60, now - lastWorkNag > 30 * 60, calm {
                lastWorkNag = now
                beginReaction(look: CGPoint(x: 0, y: 0.3), mouth: 0.8, for: 3)
                for _ in 0..<10 { actSweat(now - 1) ; nextActSweat = 0 }
                flash = ("Çok çalıştın! Biraz mola? 💦", 0x8FD3FF, now + 4)
            }
            musicOn = SysWatch.audioPlaying && !SysWatch.videoPlaying          // video/görüntülü görüşmede sallanmaz
        }
        let typingNow = keyRate > 3 && calm
        state.typing += ((typingNow ? 1 : 0) - state.typing) * min(1, dt * 6)

        // müzik: ritimle kafa sallar, notalar uçar
        let musicNow = (musicOn || now < danceUntil) && !sleeping && !state.dragging
        state.music += ((musicNow ? 1 : 0) - state.music) * min(1, dt * 3)
        if musicNow && now >= nextBeat {
            nextBeat = now + 0.5
            beatN += 1
            if gChar.def.beatSquash { sqV += 0.7 } else { headV += 90 }
            if beatN % 2 == 0 {
                glyph(Bool.random() ? "♪" : "♫", at: world(.random(in: 260...650), 120), color: [0xFF9EE0, 0xFFE36B, 0x8FFFF0, 0xB8F04A].randomElement()!,
                      size: .random(in: 12...16), v: CGVector(dx: .random(in: -14...14), dy: .random(in: 26...38)))
            }
        }

        // pil: 10 sn'de bir
        if now - lastBatteryCheck >= 10 || lastBatteryCheck == 0 {
            lastBatteryCheck = now
            if let b = SysWatch.battery {
                if let prev = lastBattery {
                    if !prev.ac && b.ac { reactCharged() }
                    for th in [20, 10] where prev.level > th && b.level <= th && !b.ac {
                        infoFlash("Şarjım bitiyor… 🪫 %\(b.level)", 0xFFB547, now + 3.5)
                        yawnStart = now
                    }
                }
                lastBattery = b
            }
        }
        if let b = lastBattery, !b.ac, b.level <= 20, calm, now > nextTiredYawn {
            nextTiredYawn = now + .random(in: 25...40)                              // bitkin: sık sık esner
            yawnStart = now
        }

        // bildirim baloncuğu: yarım saniyede bir bakılır
        if now - lastNotifCheck >= 0.5 {
            lastNotifCheck = now
            let showing = SysWatch.notificationShowing
            if showing && !notifShowing { reactNotification() }
            notifShowing = showing
        }
    }
}
