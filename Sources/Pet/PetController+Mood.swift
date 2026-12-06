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
    // MARK: Karakter

    func setCharacter(_ k: CharKind) {
        guard k != gChar else { return }
        gChar = k
        UserDefaults.standard.set(k.rawValue, forKey: "character")
        state.particles.removeAll()
        poke()
        jump()
        brainV -= 300
        burst(.spark, at: world(455, 420), count: 14, speed: 60...170, life: 0.5...0.9, size: 3...5.5,
              colors: k.burst)
        HotkeyCenter.shared.registerAll()                               // numaraların kısayolları karaktere göre
        noteHotkeyFailures()
        syncSettings()
    }

    // MARK: Can sıkıntısı ve uyku

    func poke() {
        lastPoke = CACurrentMediaTime()
        if sleeping { wake(startle: false) }
    }

    func fallAsleep(away: Bool) {
        guard !sleeping, guest == nil, bombUntil == nil else { return }   // misafir karşısındayken ya da elde bombayla uyumaz
        let now = CACurrentMediaTime()
        if walkingNow { saveX() }
        sleeping = true
        sleptAway = away
        sleepUntil = now + .random(in: 150...330)
        yawnStart = nil
        tapUntil = 0
        walkingNow = false
        state.walking = false
        boredLook = CGPoint(x: 0, y: 0.4)
        nextZ = now + 1.4
    }

    func wake(startle: Bool) {
        guard sleeping else { return }
        sleeping = false
        let now = CACurrentMediaTime()
        lastPoke = now
        boredSince = nil
        nextChomp = now + 6
        if startle {
            // dürtülünce irkilir: gözler açılır, zıplar, beyin fırlar
            state.sleep = 0
            brainV -= 520
            brainTiltV += .random(in: -90...90)
            headV -= 200
            jump()
            burst(.spark, at: world(455, 200), count: 8, speed: 50...130, life: 0.4...0.7, size: 3...5,
                  colors: [0xFFF3A0, 0xFFFFFF], up: true)
            addAnger(0.45, reason: .woken)                 // uykudan dürtülen zombi huysuz uyanır
            flash = (["Uyuyordum ama! 😠", "Ne var?! 😤", "Uykumu böldün! 💢"].randomElement()!, 0xFF6B4A, now + 2.6)
        } else {
            yawnStart = now + 0.6
            if sleptAway {
                greetUntil = now + 2.6
                flash = ("Hoş geldin! 👋", 0x9BE04A, now + 3)
            } else {
                flash = ("Hıh… uyanığım 🥱", 0xB49CFF, now + 2.6)
            }
        }
    }

    /// Sıkılınca ara ara yaptığı şeyler
    func boredAct(_ now: CFTimeInterval) {
        moodNext = now + .random(in: 6...12)
        let r = Double.random(in: 0...1)
        if r < 0.3 {
            yawnStart = now
        } else if r < 0.55 {
            // iç çeker: kafa düşer, ağızdan küçük bir puf
            headV += 140
            sqV += 1.2
            burst(.dust, at: world(455, charFX().mouthY - 60), count: 3, speed: 15...40, life: 0.6...0.9, size: 3...5, colors: [charFX().sigh], up: false, spread: 6)
            if now - lastSighText > 45 && Bool.random() {
                lastSighText = now
                flash = (["Sıkıldım… 😮‍💨", "Of… 🥱", "Kimse benimle oynamıyor 🧠"].randomElement()!, 0xB49CFF, now + 2.8)
            }
        } else if r < 0.78 {
            tapUntil = now + .random(in: 2.5...4)
        } else {
            boredLook = CGPoint(x: (boredLook.x > 0 ? -1 : 1) * .random(in: 0.6...0.95), y: .random(in: -0.2...0.5))
        }
    }

    func updateMood(now: CFTimeInterval, dt: CGFloat) {
        if now - lastIdleCheck >= 1 {
            lastIdleCheck = now
            sysIdle = ReminderStore.idleSeconds
        }
        let busy = state.dragging || state.airborne || state.dropHover || menuIsOpen || settingsIsOpen || clipIsOpen
            || dropIsOpen || chatIsOpen || visitIsOpen || outgoing != nil || activeReminder != nil || !claudeWaiting.isEmpty || claudeDone != nil
            || dropModel.busy != nil || chatModel.busy || (pendingYouTube.map { now < $0.until } ?? false)
        if !moodOn || busy {
            poke()
        } else if !sleeping && petFrame.contains(NSEvent.mouseLocation) {
            lastPoke = now                                   // fare üstündeyse ilgi var demektir
        }

        if sleeping {
            if sleptAway ? sysIdle < 2 : now > sleepUntil { wake(startle: false) }
        } else if moodOn {
            if sysIdle > 150 {
                fallAsleep(away: true)                       // kullanıcı uzaklaştı: kestirme vakti
            } else if now - lastPoke > 75 {
                if boredSince == nil {
                    boredSince = now
                    sleepAt = now + .random(in: 150...300)
                    moodNext = now + 1.5
                }
                if now > sleepAt { fallAsleep(away: false) } else if now > moodNext { boredAct(now) }
            } else if boredSince != nil {
                boredSince = nil
                tapUntil = 0
            }
        }

        // görünümü yumuşakça güncelle
        let sTarget: CGFloat = sleeping ? 1 : 0
        state.sleep += (sTarget - state.sleep) * min(1, dt * (sleeping ? 0.9 : 4))
        let lowBat = reactOn && (lastBattery.map { !$0.ac && $0.level <= 20 } ?? false)
        let bTarget: CGFloat = ((boredSince != nil || lowBat) && !sleeping) ? 1 : 0
        state.bored += (bTarget - state.bored) * min(1, dt * 2)
        state.tapping = now < tapUntil && !sleeping && !state.walking
        if let y = yawnStart {
            let k = (now - y) / 2.4
            if k >= 1 { yawnStart = nil; state.yawn = 0 } else { state.yawn = k < 0 ? 0 : CGFloat(pow(sin(k * .pi), 0.8)) }
        } else {
            state.yawn = 0
        }
        if state.yawn > 0.5 && !sleeping { boredLook.y = -0.3 }

        // uyurken kafadan yükselen Zzz
        if sleeping && state.sleep > 0.5 && now > nextZ {
            nextZ = now + .random(in: 1.1...1.7)
            var q = Particle(kind: .zzz, p: world(.random(in: 600...660), charFX().zY),
                             v: CGVector(dx: .random(in: 10...20), dy: .random(in: 24...34)),
                             life: 2.8, size: .random(in: 11...15), color: [0xDCCBFF, 0xFFFFFF, 0xC9B6FF].randomElement()!)
            q.drag = 0.1
            add(q)
        }
    }
}
