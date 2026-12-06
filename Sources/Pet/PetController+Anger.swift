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
    // MARK: Öfke

    enum AngerReason { case poke, shake, thrown, woken, ignored, test, hotkey }

    /// Öfkeyi artırır; kademe atlayınca söylenir, 1'e ulaşınca patlar
    func addAnger(_ amount: CGFloat, reason: AngerReason) {
        guard rageStart == nil else { return }
        let now = CACurrentMediaTime()
        if reason != .ignored { poke() }                  // ilgi gördü: sıkıntı/uyku biter
        anger = min(1, anger + amount)
        lastAngerAt = now
        calmedByPet = false
        if anger >= 1 && (now > rageCooldown || reason == .hotkey) { startRage(); return }
        anger = min(anger, 0.97)
        let lv = anger >= 0.55 ? 2 : (anger >= 0.25 ? 1 : 0)
        if lv > angerLevel {
            endAct()
            brainV -= 260; headV -= 120; sqV += 1.2
            if lv == 2 {
                nextGesture = now + 0.9
                flash = (["Yeter ama! 😠", "Sinirlendim! 💢", "Bak kızarım ha! 😡", "Dokunma bana! 😤"].randomElement()!, 0xFF5A3C, now + 2.4)
            } else if reason != .woken {
                flash = (["Hıh! 😒", "Dürtme beni 😤", "Ne oluyor? 😑", "Hop hop! 😒"].randomElement()!, 0xFF8A4A, now + 2)
            }
        }
        angerLevel = max(angerLevel, lv)
    }

    /// Tek tık hafif gıcıklık; kısa sürede art arda tıklamak katlanarak sinirlendirir
    func pokeAnger() {
        let now = CACurrentMediaTime()
        pokeTimes = pokeTimes.filter { now - $0 < 2.5 } + [now]
        let n = CGFloat(pokeTimes.count)
        addAnger(0.05 + 0.05 * (n - 1), reason: .poke)     // 1. tık 0.05, 5. tık 0.25 …
    }

    /// Yatıştırır (okşama, yemek)
    func soothe(_ amount: CGFloat) {
        guard anger > 0 else { return }
        anger = max(0, anger - amount)
        if anger < 0.25 { angerLevel = anger < 0.08 ? 0 : 1 }
    }

    /// Öfke tavana vurdu: öfke nöbeti (yumruklar havada, tepinir, buhar, titreme), sonra sinirli kademeye iner
    func startRage() {
        guard !state.dragging, outgoing == nil else { return }          // ziyaretteyken patlamaz
        let now = CACurrentMediaTime()
        if rageStart != nil { finishRage(now) }
        endAct()
        endGesture()
        rageStart = now
        anger = 1
        angerLevel = 2
        pokeTimes = []
        sqV -= 2; headV -= 200; brainV -= 400
        burst(.spark, at: world(455, 330), count: 14, speed: 120...300, life: 0.5...0.9, size: 3.5...6,
              colors: [0xFF3B2F, 0xFF8A3D, 0xFFE36B, 0xFFFFFF])
        steam(count: 8, power: 2)
        flash = (["GRRR! 😡", "Yeter artık! 🤬", "Çıldıracağım! 💢"].randomElement()!, 0xFF3B2F, now + 2.4)
        addFx(ScreenFx(kind: .vignette, p: .zero, life: CGFloat(kTantrum), size: 1, color: 0xFF2A1F))
    }

    func finishRage(_ now: CFTimeInterval) {
        rageStart = nil
        rageCooldown = now + 6
        anger = 0.6
        lastAngerAt = now
        state.rage = 0
        saveX()
    }

    /// Kulaklardan (Aira'da puflardan, Mochi'de yanlardan) buhar pufları
    func steam(count: Int, power: CGFloat) {
        let cf = charFX()
        for i in 0..<count {
            let side: CGFloat = i % 2 == 0 ? -1 : 1
            var q = Particle(kind: .dust, p: world(side < 0 ? cf.steamX.0 : cf.steamX.1, .random(in: cf.steamY)),
                             v: CGVector(dx: side * .random(in: 40...90) * power, dy: .random(in: 30...70) * power),
                             life: .random(in: 0.7...1.1), size: .random(in: 5...8), color: [0xFFFFFF, 0xF1F1F1, 0xFFE0D6].randomElement()!)
            q.drag = 2.2
            q.gravity = -40                                 // buhar yükselir
            q.front = true
            add(q)
        }
    }

    /// İmlecin olduğu tarafa el hareketi çeker (ayıp hareketler kapalıysa yumruk sallar)
    func startGesture(_ forced: PetGesture? = nil, side: CGFloat? = nil) {
        let now = CACurrentMediaTime()
        var kind: PetGesture = .fist
        if let f = forced { kind = f } else if rudeOn {
            kind = [PetGesture.nah, .finger].filter { $0 != lastGesture }.randomElement() ?? .nah
        }
        if (kind == .nah || kind == .finger) && !rudeOn { kind = .fist }
        lastGesture = kind
        gestureStart = now
        state.gesture = kind
        state.gestureP = 0
        state.gestureSide = side ?? (NSEvent.mouseLocation.x >= petFrame.midX ? 1 : -1)
        headV -= 90; brainV -= 160
        switch kind {
        case .nah: flash = (["Nah! 😝", "Al sana nah! 😜", "Nah yersin! 😝", "Bak bak, nah! 😛"].randomElement()!, 0xFF5A3C, now + 2)
        case .finger: flash = (["Al bunu! 🖕", "Hıh! 🖕😤", "Sana da! 🖕"].randomElement()!, 0xFF5A3C, now + 2)
        case .fist: flash = (["Gel gel! 👊", "Döverim ha! 👊", "Yaklaş da gör! 👊"].randomElement()!, 0xFF5A3C, now + 2)
        case .open, .point: break
        }
    }

    func endGesture() {
        gestureStart = nil
        state.highFivePalmY = nil
        state.gesture = nil
        state.gestureP = 0
    }

    func updateAnger(now: CFTimeInterval, dt: CGFloat, f: inout NSRect) {
        // el hareketi: ~1.9 sn sürer; sürüklenince ya da uyuyunca yarıda kalır
        if let gs = gestureStart {
            let p = CGFloat((now - gs) / 1.9)
            if p >= 1 || state.dragging || sleeping || menuIsOpen {
                endGesture()
            } else {
                state.gestureP = p
                if p > 0.18 && p < 0.85 && Int((p - 0.18) * 6.5) != Int((p - 0.18 - dt / 1.9) * 6.5) {
                    // her itişte ufak sarsıntı ve kıvılcım
                    headV += 50; sqV += 0.4
                    burst(.spark, at: world(state.gestureSide > 0 ? 770 : 140, 470), count: 2, speed: 30...90, life: 0.3...0.5,
                          size: 2.5...4, colors: [0xFF8A3D, 0xFFE36B])
                }
            }
        } else if anger > 0.55 && rageStart == nil && now > nextGesture && state.act == nil
                    && !state.dragging && !state.airborne && !sleeping && !menuIsOpen {
            nextGesture = now + .random(in: 3.2...5.5)
            startGesture()
        }

        // öfke nöbeti: kTantrum sn sürer, sonra sinirli kademeye iner
        if let r = rageStart {
            let p = CGFloat((now - r) / kTantrum)
            if p >= 1 || state.dragging {
                finishRage(now)                              // bitti ya da sürüklenip yarıda kesildi
            } else {
                state.rage = smooth01(p / 0.12) * (1 - smooth01(seg(p, 0.8, 1)))
                if now > nextSteam { nextSteam = now + 0.14; steam(count: 2, power: 1.6) }
                if now > nextStomp {
                    nextStomp = now + 0.3
                    sqV += 1.1; headV += 90; brainV -= 120
                    burst(.dust, at: pt(f.midX, f.minY + kFootPad + 2), count: 4, speed: 40...110, life: 0.35...0.6,
                          size: 4...7, colors: [charFX().dust], up: true)
                }
            }
        } else {
            state.rage = max(0, state.rage - dt * 3)
        }

        // ilgisiz kalınca huysuzlaşır (gıcık kademesini geçmez)
        if boredSince.map({ now - $0 > 60 }) ?? false, !sleeping, anger < 0.3 {
            anger = min(0.3, anger + 0.01 * dt)
            lastAngerAt = now
            if anger >= 0.25 && !ignoredGrump {
                ignoredGrump = true
                addAnger(0, reason: .ignored)
                flash = (["Kimse ilgilenmiyor… 😒", "Hıh, unutuldum 😤"].randomElement()!, 0xFF8A4A, now + 2.8)
            }
        } else if boredSince == nil {
            ignoredGrump = false
        }

        // okşama: fare zombinin üstünde yavaşça gezinir
        let m = NSEvent.mouseLocation
        let speed = hypot(m.x - lastMouse.x, m.y - lastMouse.y) / max(dt, 1.0 / 240)
        lastMouse = m
        let hovering = petFrame.insetBy(dx: 50 * max(1, gSize), dy: 20).contains(m) && !state.dragging && !menuIsOpen
        if hovering && speed > 25 && speed < 900 { petTime = min(1.5, petTime + dt) } else { petTime = max(0, petTime - dt * 0.8) }
        let petting = petTime > 0.35 && anger > 0.02 && rageStart == nil
        if petting {
            lastPoke = now
            soothe(0.3 * dt)
            if now > nextHeart {
                nextHeart = now + .random(in: 0.25...0.45)
                glyph("♥", at: world(.random(in: 300...610), .random(in: 150...260)), color: [0xFF7CC0, 0xFF9EE0, 0xFFB3D1].randomElement()!,
                      size: .random(in: 11...15), v: CGVector(dx: .random(in: -12...12), dy: .random(in: 28...40)), life: 1.4)
            }
            if !calmedByPet && anger < 0.06 {
                calmedByPet = true
                anger = 0
                angerLevel = 0
                flash = (["Hmm… tamam, geçti 😌", "Peki, affettim 🥰", "Oh be… sakinim 😌"].randomElement()!, 0x9BE04A, now + 2.6)
                sqV += 1.2; headV += 80
            }
        } else if rageStart == nil && now - lastAngerAt > 2 {
            anger = max(0, anger - 0.055 * dt)                  // kendi kendine yavaşça soğur (1 → 0 ≈ 18 sn)
        }
        if anger < 0.2 { angerLevel = anger < 0.08 ? 0 : min(angerLevel, 1) }
        if anger < 0.5 { angerLevel = min(angerLevel, 1) }

        // görünüm
        let target = rageStart != nil ? 1 : anger
        state.anger += (target - state.anger) * min(1, dt * 5)
        if state.anger < 0.003 { state.anger = 0 }
        let busy = state.dragging || state.airborne || sleeping
        state.stomping = !busy && rageStart == nil && state.anger > 0.55

        guard !busy || rageStart != nil else { return }
        // gıcık+: kulaklardan buhar
        if state.anger > 0.25 && now > nextSteam && rageStart == nil {
            nextSteam = now + Double(1.1 - 0.75 * state.anger) * .random(in: 0.8...1.2)
            steam(count: state.anger > 0.55 ? 2 : 1, power: 0.8 + state.anger)
        }
        // sinirli: ayak vurdukça toz, beyin fokurdar
        if state.stomping && now > nextStomp {
            nextStomp = now + 0.36
            sqV += 0.9; headV += 70; brainV -= 90
            let f = petFrame
            burst(.dust, at: pt(f.midX + 14 * gSize, f.minY + kFootPad + 2), count: 3, speed: 30...80, life: 0.35...0.6,
                  size: 4...6, colors: [charFX().dust], up: true)
        }
        if state.anger > 0.5 && now > nextBoil {
            nextBoil = now + .random(in: 0.12...0.3)
            var q = Particle(kind: .bubble, p: world(.random(in: 240...660), .random(in: 120...200)),
                             v: CGVector(dx: .random(in: -10...10), dy: .random(in: 30...60)), life: .random(in: 0.5...0.9),
                             size: .random(in: 2.2...3.8), color: [0xFF3B6B, 0xFF7CC0, 0xFF9A3D].randomElement()!)
            q.p.y += state.brainDY * -kScale * gSize
            q.front = true
            add(q)
        }
    }
}
