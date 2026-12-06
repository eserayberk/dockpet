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
    // MARK: Tuhaflıklar

    func startAct(_ a: PetAct) {
        guard state.act == nil, !sleeping else { return }
        if walkingNow { saveX() }
        walkingNow = false
        state.walking = false
        state.act = a
        state.actP = 0
        actStart = CACurrentMediaTime()
        actFired = []
    }

    func endAct() {
        actManual = false
        state.act = nil
        state.actP = 0
        state.squint = 0
        actLook = nil
        actMouth = nil
    }

    /// Her eşik bir kez tetiklenir
    func once(_ id: Int, _ cond: Bool) -> Bool {
        guard cond, !actFired.contains(id) else { return false }
        actFired.insert(id)
        return true
    }

    func actSweat(_ now: CFTimeInterval) {
        guard now > nextActSweat else { return }
        nextActSweat = now + .random(in: 0.12...0.25)
        let side: CGFloat = Bool.random() ? 1 : -1
        var q = Particle(kind: .sweat, p: world(455 + side * .random(in: 150...240), .random(in: 260...330)),
                         v: CGVector(dx: side * .random(in: 40...90), dy: .random(in: 40...90)), life: 0.9, size: 2.4, color: 0x8FD3FF)
        q.gravity = 460
        add(q)
    }

    /// Boşta ve meşgul değil: kendiliğinden bir numara (tuhaflık ya da pencere oyunu) başlayabilir
    var idleFree: Bool {
        !sleeping && !state.dragging && !state.airborne && !menuIsOpen && !settingsIsOpen && !clipIsOpen
            && !dropIsOpen && !chatIsOpen && activeReminder == nil && claudeWaiting.isEmpty && dropModel.busy == nil
            && !chatModel.busy && state.yawn < 0.01 && !state.dropHover && anger < 0.25 && rageStart == nil && outgoing == nil && guest == nil && bombUntil == nil
            && state.act == nil && winGame == nil
    }

    func updateAct(now: CFTimeInterval, dt: CGFloat) {
        guard let a = state.act else {
            // boşta, meşgul değilken ara ara bir tuhaflık
            let free = moodOn && idleFree
            if !free { nextAct = max(nextAct, now + 12) }
            if free && now > nextAct {
                nextAct = now + .random(in: 50...110)
                if let a = PetAct.forChar(gChar).randomElement() { startAct(a) }
            }
            return
        }
        // sürüklenince, panel açılınca ya da uyuyunca yarıda kalır (elle başlatılan panel açıkken de sürer)
        if state.dragging || sleeping || !PetAct.forChar(gChar).contains(a)
            || (!actManual && (menuIsOpen || settingsIsOpen || clipIsOpen || dropIsOpen || chatIsOpen)) {
            endAct(); return
        }
        let p = CGFloat((now - actStart) / a.duration)
        if p >= 1 { endAct(); return }
        state.actP = p
        actLook = nil
        actMouth = nil
        state.squint = 0
        func toSvg(_ q: CGPoint) -> CGPoint { CGPoint(x: max(-1, min(1, (q.x - 455) / 260)), y: max(-1, min(1, (q.y - 334) / 220))) }

        switch a {
        case .ribbonTidy:
            actLook = pt(0, 0.85 * sin(p * .pi))
            if p > 0.62 && p < 0.83 { actMouth = 1.15 }
            if once(0, p > 0.62) { headV -= 75 }
        case .shyBow:
            state.squint = sin(p * .pi) * 0.9
            actLook = pt(-0.45, sin(p * .pi))
            if once(0, p > 0.74) { brainV -= 150 }
        case .starPolish:
            actLook = pt(0.7, 0.8)
            if once(0, p > 0.7) {
                burst(.spark, at: world(525, 622), count: 7, speed: 35...85, life: 0.3...0.6, size: 3...5, colors: [0xFFE58C, 0xCEC8FF])
            }
        case .earDrop:
            if p < 0.5 { actLook = CGPoint(x: -0.9, y: 0.9) } else if p < 0.78 { actLook = CGPoint(x: -0.8, y: -0.5) }
            if p > 0.2 && p < 0.5 { actMouth = 1.15 }
            if p > 0.2 && p < 0.78 { actSweat(now) }
            if once(0, p > 0.2) {
                burst(.dust, at: world(70, 770), count: 6, speed: 30...90, life: 0.4...0.7, size: 4...7, colors: [charFX().dust], up: true)
                brainV -= 220; headV += 90
                flash = ("Kulağım! 😱", 0xFFB547, now + 2.2)
            }
            if once(1, p > 0.78) {
                sqV += 2; headV += 140
                burst(.spark, at: world(150, 400), count: 7, speed: 40...110, life: 0.4...0.7, size: 3...5, colors: [0xFFF3A0, 0xB8F04A])
                flash = ("Oh be… 😅", 0x9BE04A, now + 2)
            }
        case .sneeze:
            if p < 0.5 { state.squint = smooth01(p / 0.42) * 0.95; actMouth = 1 + 0.25 * smooth01(p / 0.48) }
            else if p < 0.62 { actMouth = 0.45 }
            if once(0, p > 0.5) {
                sqV += 3.2; headV += 220
                burst(.drool, at: world(455, charFX().mouthY), count: 12, speed: 80...200, life: 0.7...1.1, size: 2...3.4,
                      colors: charFX().drool, up: true, gravity: 420, spread: 30)
                burst(.dust, at: world(455, charFX().mouthY), count: 5, speed: 30...80, life: 0.4...0.7, size: 4...7, colors: [charFX().sigh])
                flash = ("Hapşuu! 🤧", 0x9BE04A, now + 2.2)
            }
            if p > 0.5 && p < 0.92 { actLook = CGPoint(x: 0, y: -1) }                     // beynine bakar
            if once(1, p > 0.92) {
                brainV += 380; headV += 120; sqV += 1.2
                burst(.spark, at: world(450, 170), count: 8, speed: 40...120, life: 0.4...0.7, size: 3...5, colors: [0xF76AA3, 0xFFFFFF], up: true)
            }
        case .flyCatch:
            actLook = toSvg(chaseFlyPos(p, CACurrentMediaTime()))
            if p > 0.36 && p < 0.75 { actMouth = 1.08 }
            for (i, ts) in [0.42, 0.70].enumerated() where once(i, p > CGFloat(ts)) {
                sqV += 1.4; headV += 70
                let f = chaseFlyPos(CGFloat(ts), CACurrentMediaTime())
                burst(.spark, at: world(f.x, f.y), count: 5, speed: 40...100, life: 0.3...0.5, size: 2.5...4, colors: [0xFFFFFF, 0xFFF3A0])
            }
            if once(2, p > 0.78) { flash = ("Kaçtı! 😤", 0xFFB547, now + 2.2); brainV -= 120 }
        case .split:
            if once(0, p > 0.08) {
                brainV -= 260; sqV += 1
                burst(.spark, at: world(455, 600), count: 8, speed: 40...120, life: 0.4...0.7, size: 3...5, colors: [0xFF9EE0, 0x3FE6D6], up: true)
            }
            if once(1, p > 0.32) { flash = ("Hop! İki tane oldum 😜", 0xFF6FAE, now + 2) }
            if once(2, p > 0.9) {
                sqV += 3.2; brainV -= 200
                burst(.bubble, at: world(455, 560), count: 8, speed: 40...120, life: 0.8...1.3, size: 2.5...4.5, colors: [0xFFD1EC, 0x8FFFF0])
            }
        case .bubbleSneeze:
            if p < 0.48 { state.squint = smooth01(p / 0.42) * 0.95; sqV -= 7 * dt; actMouth = 1 + 0.2 * smooth01(p / 0.48) }
            else if p < 0.6 { actMouth = 0.45 }
            if once(0, p > 0.5) {
                sqV += 4.2; brainV -= 420; brainTiltV += .random(in: -80...80)
                var big = Particle(kind: .bubble, p: world(455, 230), v: CGVector(dx: .random(in: -20...20), dy: 150),
                                   life: 2.6, size: 9, color: 0xFFD1EC)
                big.drag = 0.7
                add(big)
                burst(.bubble, at: world(455, 300), count: 10, speed: 60...170, life: 0.9...1.6, size: 2...4.2,
                      colors: [0xFFD1EC, 0x8FFFF0, 0xFFFFFF], up: true)
                flash = ("Hapşu! 🫧", 0xFF6FAE, now + 2.2)
            }
        case .butterfly:
            let (bp, sitting) = butterflyPos(p, CACurrentMediaTime(), top: pt(455, 792 - 600))
            actLook = sitting ? CGPoint(x: 0, y: -1) : toSvg(bp)
            if p > 0.3 && p < 0.8 { actMouth = 1.1 }
            if once(0, p > 0.45) {
                sqV += 0.9
                burst(.spark, at: world(455, 170), count: 5, speed: 20...60, life: 0.5...0.8, size: 2.5...4, colors: [0xFF9EE0, 0x8FFFF0], up: true)
                flash = ("Bir kelebek! 🦋", 0x3FE6D6, now + 2.4)
            }
            if once(1, p > 0.72) { brainV -= 120 }
        case .tailChase:
            if p < 0.8 { actLook = CGPoint(x: 1, y: 0.7); actMouth = 1.12 }
            if once(0, p > 0.06) { flash = ("Kuyruğum! 🦊", 0xFF8A2E, now + 1.8) }
            if p > 0.1 && p < 0.8 && now > nextActSweat {
                nextActSweat = now + 0.12
                burst(.dust, at: world(.random(in: 330...580), 784), count: 2, speed: 20...60, life: 0.4...0.7, size: 4...7, colors: [charFX().dust], up: true)
            }
            if once(1, p > 0.8) {
                dizzyUntil = now + 1.6; sqV += 1.6; brainV -= 160
                flash = ("Yakaladım… sanırım 😵‍💫", 0xFFB04A, now + 2.2)
            }
        case .pounce:
            if p < 0.3 { actLook = CGPoint(x: 0.2, y: 1); state.squint = 0.4 }
            if once(0, p > 0.05) { flash = ("Şşş… bir şey var 👀", 0xFFB04A, now + 1.6) }
            if once(1, p > 0.3) {
                actMouth = 1.2
                burst(.dust, at: world(455, 784), count: 6, speed: 40...110, life: 0.4...0.7, size: 4...7, colors: [charFX().dust], up: true)
            }
            if once(2, p > 0.49) {
                burst(.dust, at: world(455, 784), count: 14, speed: 80...240, life: 0.6...1.0, size: 5...9, colors: [0xFFFFFF, 0xDCE6F0, charFX().dust], up: true)
                flash = ("Hop! 🦊", 0xFF8A2E, now + 1.4)
            }
            if once(3, p > 0.82) {
                sqV += 2.4; brainV -= 220
                burst(.dust, at: world(455, 784), count: 12, speed: 80...220, life: 0.6...1.0, size: 5...9, colors: [0xFFFFFF, 0xDCE6F0], up: true)
                flash = (["Fare yokmuş 😅", "Burnum dondu 🥶", "Bir dahakine! 🙈"].randomElement()!, 0xFFB04A, now + 2.2)
            }
        case .twirl:
            if once(0, p > 0.08) { flash = ("Tralala~ 🎀", 0xFF9EE0, now + 2) }
            if p > 0.1 && p < 0.7 && now > nextActSweat {
                nextActSweat = now + 0.12
                burst(.spark, at: world(455 + .random(in: -220...220), .random(in: 300...700)), count: 1, speed: 20...60,
                      life: 0.5...0.8, size: 3...5, colors: charFX().motes)
            }
            if once(1, p > 0.72) { poseUntil = now + a.duration * 0.26; flash = ("Ta-da! ✨", 0xFFE680, now + 2); sqV += 1.2 }
        case .bubbleGum:
            if p > 0.08 && p < 0.62 { actLook = CGPoint(x: 0, y: 0.7); actMouth = 0.5 }      // balona bakar, dudaklar kapalı
            if once(0, p > 0.62) {
                burst(.spark, at: world(455, 560), count: 12, speed: 80...200, life: 0.3...0.6, size: 3...5, colors: [0xFF7CC0, 0xFFD1EA, 0xFFFFFF])
                glyph("POP!", at: world(455, 560), color: 0xE0458F, size: 15, v: CGVector(dx: 0, dy: 40), life: 1)
                headV -= 140; sqV += 1.2
            }
            if p > 0.62 && p < 0.9 { state.squint = 0.8 }
            if once(1, p > 0.7) { flash = ("Hihi 🙈", 0xFF9EE0, now + 2) }
        case .heartCatch:
            let hp = heartCatchPos(p, now)
            if p < 0.66 { actLook = toSvg(hp) }
            if once(0, p > 0.1) { flash = ("Aa, bir kalp! 💗", 0xFF9EE0, now + 2) }
            if once(1, p > 0.66) {
                burst(.spark, at: world(hp.x, hp.y), count: 14, speed: 60...180, life: 0.4...0.8, size: 3...6, colors: [0xFF7CC0, 0xFF9EE0, 0xFFFFFF])
                for i in 0..<3 {
                    glyph("♥", at: world(hp.x, hp.y), color: 0xFF7CC0, size: 12, v: CGVector(dx: CGFloat(i - 1) * 25, dy: 40), life: 1.4)
                }
                flash = ("Yakaladım! 💕", 0xFF9EE0, now + 2.2); sqV += 1.4
            }
        case .sirenTest:
            if once(0, p > 0.05) { flash = ("Vıu vıu! 🚨", 0xFF3348, now + 2) }
            if p < 0.85 && now > nextActSweat { nextActSweat = now + 0.25; headV += 50; sqV += 0.5 }
            if once(1, p > 0.85) { flash = ("Test tamam ✔️", 0x5CF0FF, now + 2) }
        case .scan:
            if p > 0.1 && p < 0.85 { actLook = CGPoint(x: sin(Double(seg(p, 0.1, 0.85)) * .pi * 4), y: 0) }
            if once(0, p > 0.1) { flash = ("Taranıyor… 🔍", 0x5CF0FF, now + 2.2) }
            if once(1, p > 0.88) { flash = ("Bölge temiz 👮", 0x5CF0FF, now + 2.2); sqV += 0.8 }
        case .salute:
            if p > 0.1 && p < 0.85 { actLook = CGPoint(x: 0, y: -0.1) }
            if once(0, p > 0.15) { flash = ("Görev başında! 🫡", 0x3FA9FF, now + 2.2); headV -= 60 }
        case .groom:
            if p > 0.08 && p < 0.88 { state.squint = 0.6; actLook = CGPoint(x: 0.5, y: 0.2) }
            if once(0, p > 0.1) { flash = ("Temizlik vakti 😽", 0xFFB066, now + 2) }
            if once(1, p > 0.55) { headV -= 40 }
        case .purr:
            if p > 0.08 && p < 0.92 { state.squint = 0.92 }
            if once(0, p > 0.1) { flash = ("Mrrr… 😌", 0xFFB066, now + 2.4) }
            if p > 0.15 && p < 0.88 && now > nextActSweat {
                nextActSweat = now + 0.4
                glyph(["r", "rr", "rrr"].randomElement()!, at: world(455 + .random(in: -60...60), 380), color: 0xFFB066,
                      size: .random(in: 11...14), v: CGVector(dx: .random(in: -10...10), dy: .random(in: 26...40)), life: 1.2)
            }
        case .caneSwing, .fosterKick:
            let side: CGFloat = state.facing < 0 ? -1 : 1
            actLook = pt(side, -0.22)
            if p > 0.34 && p < 0.65 { actMouth = 1.22 }
            if once(0, p > 0.46) { brainV -= 85 }
            if once(1, p > 0.82) { sqV += 0.7 }
        case .adjustSpecs:
            actLook = pt(0, 0.8 * sin(p * .pi))
            if once(0, p > 0.53) { headV -= 58 }
        case .hornPolish:
            actLook = pt(0.6, -0.8)
            if once(0, p > 0.51) { burst(.spark, at: world(655, 244), count: 5, speed: 22...52, life: 0.3...0.55, size: 3...5, colors: [0xD9D99D, 0xE9BBDB]) }
        case .snuffle:
            actLook = pt(0, 0.65)
            state.squint = 0.5 * sin(.pi * p)
            if once(0, p > 0.35) { headV -= 65 }
            if once(1, p > 0.69) { headV -= 85 }
        case .tailTuck:
            actLook = pt(0.85, 0.6)
            if once(0, p > 0.17) { sqV += 1.1; flash = ("Bir ses mi duydum?", 0xBF84C9, now + 1.5) }
            if once(1, p > 0.78) { brainV -= 110 }
        case .hatTip:
            if p > 0.3 && p < 0.75 { state.squint = 0.6; actMouth = 1.1 }
            if once(0, p > 0.35) { flash = ("Merhaba yabancı! 🤠", 0xFFD23F, now + 2.2) }
            if once(1, p > 0.72) { brainV += 120; sqV += 0.6 }
        case .quickDraw:
            if p < 0.36 { state.squint = 0.7; actLook = CGPoint(x: 0, y: 0.1) }
            if once(0, p > 0.05) { flash = ("Bu kasaba ikimize dar… 🌵", 0xE0A65E, now + 1.8) }
            if once(1, p > 0.4) {
                for side in [-1.0, 1.0] as [CGFloat] {
                    burst(.spark, at: world(455 + side * 330, 560), count: 8, speed: 60...160, life: 0.3...0.5, size: 3...5, colors: [0xFFD23F, 0xFFFFFF])
                    glyph("PIT!", at: world(455 + side * 330, 520), color: 0xFFD23F, size: 14, v: CGVector(dx: side * 30, dy: 40), life: 0.9)
                }
                headV -= 80; sqV += 0.8
            }
            if once(2, p > 0.82) { flash = ("Kasabanın en hızlısı! 🤠", 0xFFD23F, now + 2.2) }
        case .yeehaw:
            actMouth = 1.2
            if once(0, p > 0.2) { flash = ("Yiiihaa! 🌵", 0xFFD23F, now + 2.2) }
            for (i, at) in [0.37, 0.63, 0.9].enumerated() where once(1 + i, p > at) {   // her inişte toz
                burst(.dust, at: world(455, 784), count: 6, speed: 30...90, life: 0.4...0.7, size: 4...7, colors: [charFX().dust], up: true)
                brainV -= 140; sqV += 0.8
            }
        case .layEgg:
            if p > 0.1 && p < 0.55 { state.squint = 0.85; actMouth = 0.5 }
            if once(0, p > 0.12) { flash = ("Iııh… 😣", 0xFF7A2E, now + 1.8) }
            if once(1, p > 0.56) {
                sqV += 1.6; headV -= 120; brainV -= 220
                burst(.spark, at: world(455, 760), count: 8, speed: 40...120, life: 0.4...0.7, size: 3...5, colors: [0xFFF4E0, 0xFFD84A], up: true)
                flash = ("Gıt gıt gıdaak! 🥚", 0xFFD84A, now + 2.2)
            }
            if p > 0.58 && p < 0.9 { actLook = CGPoint(x: 0, y: 1); actMouth = 1.15 }
        case .flapPanic:
            if p < 0.88 { actMouth = 1.3 }
            if once(0, p > 0.05) { flash = ("GIDAAAK! 😱", 0xFF3A4E, now + 1.8); brainV -= 200 }
            if p > 0.08 && p < 0.85 && now > nextActSweat {
                nextActSweat = now + 0.14
                burst(.dust, at: world(455 + .random(in: -200...200), .random(in: 480...640)), count: 2, speed: 40...120,
                      life: 0.6...1.0, size: 4...7, colors: [0xF0975A, 0xFFD3A0, 0xFFFFFF], up: true)
            }
            if once(1, p > 0.88) { sqV += 1.2; flash = ("…neydi o? 🐔", 0xFF7A2E, now + 2) }
        case .pushUps:
            if once(5, p > 0.05) { flash = ("Şınav vakti! 💪", 0xFF7A2E, now + 1.8) }
            if p > 0.12 && p < 0.86 { actLook = CGPoint(x: 0, y: 0.3); state.squint = 0.5; actSweat(now) }
            for i in 0..<5 where once(i, p > 0.15 + (CGFloat(i) + 0.5) / 5 * 0.69) {
                glyph("\(i + 1)!", at: world(455, 180), color: 0xFFD84A, size: 15, v: CGVector(dx: 0, dy: 50), life: 1)
                sqV += 0.4
            }
            if once(6, p > 0.9) {
                poseUntil = now + 1.6; sqV += 1.2
                flash = (["Bir set daha! 💪", "Kas yapmak kolay değil 😤", "Protein vakti! 🥚"].randomElement()!, 0xFFD84A, now + 2.2)
            }
        case .eggGun, .flyKick: break                                              // yalnız ziyarette oynar
        case .cocoCoconutBonk:
            if p < 0.3 { actLook = CGPoint(x: 0, y: -1) }
            if once(0, p > 0.08) { flash = ("Coco?! 😰", 0x1FD3C6, now + 1.4) }
            if once(1, p > 0.31) {
                headV += 140; brainV -= 160; sqV += 1.0; actMouth = 1.3
                glyph("BONK!", at: world(455, 90), color: 0xC9A574, size: 15, v: CGVector(dx: 0, dy: 50), life: 0.9)
                flash = ("COCOO! 😵", 0xEE4136, now + 2)
            }
            if p > 0.31 && p < 0.4 { actMouth = 1.3 }
            if once(2, p > 0.72) { headV -= 60 }
        case .cocoRuffle:
            if once(0, p > 0.15) { brainV -= 140 }
            if p > 0.15 && p < 0.75 && now > nextActSweat {
                nextActSweat = now + 0.16
                burst(.dust, at: world(455 + .random(in: -260...260), .random(in: 120...260)), count: 1, speed: 60...140,
                      life: 0.6...1.0, size: 5...8, colors: [0x12B05A, 0x0A8A44], up: true)
            }
            if once(1, p > 0.78) { flash = ("Cocooo… 🌴", 0x12B05A, now + 2) }
        case .cocoFlamingo:
            if p > 0.2 && p < 0.76 { actLook = CGPoint(x: 0, y: 0.6) }
            if once(0, p > 0.22) { flash = ("Coco, Coco coco! 🦩", 0xFFB23F, now + 1.8) }
            if p > 0.76 && p < 0.9 { actMouth = 1.3 }
            if once(1, p > 0.77) { flash = ("COCO, COCOO!! 😱", 0xEE4136, now + 1.4); brainV -= 120 }
            if once(2, p > 0.92) { sqV += 0.8; flash = ("Coco… coco. 😮‍💨", 0x1FD3C6, now + 2) }
        case .groundPeck:
            actLook = CGPoint(x: 0, y: 1)
            for (i, at) in [0.27, 0.47, 0.67].enumerated() where once(i, p > CGFloat(at)) {
                burst(.dust, at: world(455, 784), count: 4, speed: 30...80, life: 0.3...0.6, size: 3...6, colors: [charFX().dust], up: true)
                sqV += 0.5
            }
            if once(3, p > 0.8) { flash = (["Mısır! 🌽", "Bir solucan! 🪱", "Hiçbir şey yokmuş 😑"].randomElement()!, 0xFFD84A, now + 2.2); headV -= 80 }
        case .catStretch:
            if p > 0.25 && p < 0.7 { actMouth = 1.3; state.squint = 0.95 }
            if once(0, p > 0.4) { flash = ("Mrrraaav 😺", 0xFFB066, now + 2) }
            if once(1, p > 0.86) { sqV += 1.6; headV += 80 }
        case .howl:
            if p > 0.1 && p < 0.85 { actLook = CGPoint(x: 0, y: -1) }
            if once(0, p > 0.2) { flash = ("Auuuuuu! 🌙", 0xFFE36B, now + 2.4); headV -= 60 }
            if p > 0.25 && p < 0.85 && now > nextActSweat {
                nextActSweat = now + 0.35
                glyph(["♪", "♫", "～"].randomElement()!, at: world(.random(in: 440...520), 330), color: [0xFFE36B, 0xFFB04A, 0xFFFFFF].randomElement()!,
                      size: .random(in: 12...16), v: CGVector(dx: .random(in: 6...20), dy: .random(in: 30...44)))
            }
        case .panterTongueLick:
            if p < 0.2 { actLook = CGPoint(x: 0, y: 0.2) }
            else if p < 0.7 { actLook = CGPoint(x: 0.9, y: 0.35) }
            else { actLook = CGPoint(x: 0.4, y: 0.15) }
            actMouth = p > 0.2 && p < 0.7 ? 1.1 : 0.8
            if once(0, p > 0.22) { flash = ("Şşşşş… 😏", 0xFF6FA5, now + 2.2); headV += 40 }
            if once(1, p > 0.66) { burst(.spark, at: world(590, 430), count: 6, speed: 40...110, life: 0.3...0.6, size: 3...5, colors: [0xFF8FBE, 0xFF6FA5, 0xFFFFFF]) }
            if once(2, p > 0.92) { sqV += 0.8 }
        case .panterHatPolish:
            if p < 0.18 { actLook = CGPoint(x: 0, y: -0.7) }
            else if p < 0.7 { actLook = CGPoint(x: 0, y: 0) }
            if once(0, p > 0.2) { flash = ("Parlatıyorum… ✨", 0xFF6FA5, now + 2.2) }
            for i in 0..<5 where once(3 + i, p > 0.22 + CGFloat(i) * 0.08) {
                burst(.spark, at: world(455 + .random(in: -190...190), 171 + .random(in: -90...90)), count: 4, speed: 30...90, life: 0.3...0.6, size: 2.5...4.5, colors: [0xFFE36B, 0xFFFFFF, 0xFF9EE0])
            }
            if once(8, p > 0.88) { sqV += 1; headV += 60 }
        case .panterSmugSwish:
            if p > 0.78 { actLook = CGPoint(x: -0.5, y: 0.25) }
            if once(0, p > 0.3) {
                nextActSweat = now
                glyph(["♪", "♫"].randomElement()!, at: world(.random(in: 380...530), 220), color: [0xFF6FA5, 0xFF9EE0, 0xFFFFFF].randomElement()!,
                      size: .random(in: 12...16), v: CGVector(dx: .random(in: -16...16), dy: .random(in: 20...44)))
            }
            if once(1, p > 0.8) { flash = ("Mükemmel… 🎩", 0xFF6FA5, now + 2.4) }
            if once(2, p > 0.95) { poseUntil = now + 1.8; sqV += 0.8 }
        }
    }

    /// Test / kısayol: DockPet --mood sleep|bored|wake
    @objc func moodEvent(_ n: Notification) {
        guard let k = (n.userInfo as? [String: String])?["kind"] else { return }
        let now = CACurrentMediaTime()
        if let a = PetAct(rawValue: k) { startAct(a); return }
        if k.hasPrefix("hotkey:"), let a = HotkeyAction(rawValue: String(k.dropFirst(7))) {   // test: DockPet --hotkey nah
            lastHotkeyAt = 0
            runHotkey(a)
            return
        }
        if k.hasPrefix("visit:") {                               // test: DockPet --visit nah "Merhaba" → bu Mac'e (gerçek ağ yoluyla)
            let parts = k.dropFirst(6).split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            guard let a = parts.first.flatMap({ VisitAction(rawValue: String($0)) }) else { return }
            visitModel.text = parts.count > 1 ? String(parts[1]) : ""
            visitModel.selected = "self"
            sendVisit(a)
            return
        }
        if k == "hotkeys" {                                      // tanı: kısayolların kayıt durumu → dockpet-debug.txt
            let text = HotkeyCenter.shared.status + "\n"
            try? text.write(toFile: NSTemporaryDirectory() + "dockpet-hotkeys.txt", atomically: true, encoding: .utf8)
            return
        }
        if k == "rage" {                                         // test: DockPet --mood rage → öfke nöbeti
            startRage()
            return
        }
        switch k {
        case "screenshot": reactScreenshot(); return
        case "trash": reactTrash(); return
        case "notification": reactNotification(); return
        case "charged": reactCharged(); return
        case "throw", "throwleft":                               // test: sertçe fırlat
            endAct()
            vx = k == "throw" ? 2600 : -2600
            vy = 1500
            thrown = true
            wallHits = 0
            var f = petFrame
            f.origin.y += 2
            placePanel(f.origin)
            return
        case "debug":                                            // tanı: DockPet --mood debug → Console'a durum yazar
            let wide = state.particles.filter(\.wide)
            let line = "katman=\(fxShown) fx=\(state.fx.count) genis=\(state.particles.filter(\.wide).count) patlama=\(rageStart != nil) öfke=\(anger) idle=\(fxIdleSince.map { now - $0 } ?? -1) giden=\(outgoing.map { "\($0.phase)" } ?? "-") misafir=\(guest.map { "\($0.act.rawValue)@\(Int($0.x))" } ?? "-") bomba=\(bombUntil.map { String(format: "%.1f", $0 - now) } ?? "-") is=\(state.markKind == .soot ? String(format: "%.2f", state.mark) : "-") panel=\(Int(petFrame.minX)) görünür=\(panel.isVisible) eşler=\(visitModel.peers.map(\.name)) durum=\(visitModel.status?.text ?? "-")\n"
            if let h = FileHandle(forWritingAtPath: NSTemporaryDirectory() + "dockpet-debug.txt") { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); h.closeFile() }
            else { try? line.write(toFile: NSTemporaryDirectory() + "dockpet-debug.txt", atomically: true, encoding: .utf8) }
            NSLog("DockPet debug: katman=\(fxShown) fx=\(state.fx.map { "\($0.kind)/\(Int($0.age * 10))/\(Int($0.life * 10))" }) genis=\(wide.count) \(Set(wide.map { "\($0.kind)" })) patlama=\(rageStart != nil) öfke=\(anger) idle=\(fxIdleSince.map { now - $0 } ?? -1)")
            return
        case "anger": addAnger(0.3, reason: .test); return           // test: DockPet --mood anger (3-4 kez → patlama)
        case "nah", "finger", "fist":                              // test: DockPet --mood nah|finger|fist
            anger = max(anger, 0.7); angerLevel = 2; lastAngerAt = now
            nextGesture = now + 4
            startGesture(PetGesture(rawValue: k)); return
        case "calm": soothe(1); angerLevel = 0; return
        case "lowbattery": lastBattery = (12, false); infoFlash("Şarjım bitiyor… 🪫 %12", 0xFFB547, CACurrentMediaTime() + 3); return
        default: break
        }
        switch k {
        case "sleep": fallAsleep(away: false)
        case "bored": lastPoke = now - 80; boredSince = nil
        case "yawn": yawnStart = now
        default: wake(startle: false)
        }
    }

    @objc func toggleWalk() {
        walkMode.toggle()
        nextSwitch = 0
        walkingNow = false
        if !walkMode { saveX() }
    }
}
