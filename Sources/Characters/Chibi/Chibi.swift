import AVFoundation
import SwiftUI

// Cute Chibi: kimlik, ölçüler ve davranış. Çizimi ChibiArt.swift'te.
extension CharacterDef {
    static let chibi = CharacterDef(
        title: "Cute Chibi", askLabel: "Cute Chibi'ye sor", genitive: "Cute Chibi'nin", dative: "Cute Chibi'ye",
        jokeWord: "yıldız",
        persona: "Sen Cute Chibi’sin: macOS Dock’unun üstünde yaşayan, gümüş küt saçlı, mor gözlü, lacivert denizci elbiseli bir masaüstü asistanısın. Utangaçsın, sevinince coşarsın ve yıldızlara bayılırsın.",
        burst: [0x8664ED, 0xFF709D, 0xCEDCF9],
        fx: .chibi, draw: drawChibi,
        brainHit: .custom(chibiBrainHit),
        punchReach: 67, highFivePalm: pt(306, 495), highFiveRank: 2,
        quirks: [Quirk(act: .ribbonTidy, title: "Kurdele düzeltme", duration: 3.2, tick: PetController.tickRibbonTidy),
            Quirk(act: .shyBow, title: "Utangaç selam", duration: 3.6, tick: PetController.tickShyBow),
            Quirk(act: .starPolish, title: "Yıldız parlatma", duration: 4.0, tick: PetController.tickStarPolish)],
        moves: [VisitMove(action: .giantHeart, title: "Dev Kalp", icon: "heart.circle.fill", duration: 3.6, fallback: .heart, run: { c, gu, t in c.guestGiantHeart(gu, at: t.at, now: t.now, hostHead: t.hostHead) }),
            VisitMove(action: .bakaBaka, title: "Baka Baka", icon: "hand.raised.fill", duration: 2.7, fallback: .fist, run: { c, gu, t in c.guestBakaBaka(gu, at: t.at, dt: t.dt, now: t.now) })],
        marks: [.heartCheeks: paintHeartCheeksMark],
        props: [.giantHeart: paintGiantHeartProp])
}

/// Kakül: brainTilt kadar dönmüş
func chibiBrainHit(_ p: CGPoint, size: CGSize, s: PetState) -> Bool {
    let local = headSvgPoint(p, size: size, s: s).applying(CGAffineTransform(translationX: 455, y: 228)
        .rotated(by: -s.brainTilt * .pi / 180).translatedBy(x: -455, y: -228))
    return ChibiShapes.fringe.contains(local)
}

// MARK: Tuhaflıklar

extension PetAct {
    static let ribbonTidy = PetAct("ribbonTidy")
    static let shyBow = PetAct("shyBow")
    static let starPolish = PetAct("starPolish")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tickRibbonTidy(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0, 0.85 * sin(p * .pi))
        if p > 0.62 && p < 0.83 { actMouth = 1.15 }
        if once(0, p > 0.62) { headV -= 75 }
    }

    func tickShyBow(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        state.squint = sin(p * .pi) * 0.9
        actLook = pt(-0.45, sin(p * .pi))
        if once(0, p > 0.74) { brainV -= 150 }
    }

    func tickStarPolish(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {
        actLook = pt(0.7, 0.8)
        if once(0, p > 0.7) {
            burst(.spark, at: world(525, 622), count: 7, speed: 35...85, life: 0.3...0.6, size: 3...5, colors: [0xFFE58C, 0xCEC8FF])
        }
    }
}

// MARK: Ziyaret hareketleri

/// Baka Baka'nın sesi; global olduğu için ilk kullanımda kurulur ve konuşma bitmeden yok olmaz
private let chibiVoice = AVSpeechSynthesizer()

extension VisitAction {
    static let giantHeart = VisitAction("giantHeart")
    static let bakaBaka = VisitAction("bakaBaka")
}

extension PetController {
    func guestGiantHeart(_ gu: Guest, at: Double, now: CFTimeInterval, hostHead: CGPoint) {
        let gs = gu.s
        let face = hostFace(hostHead)
        gs.act = at < 0.9 ? .ribbonTidy : nil
        gs.actP = min(0.52, CGFloat(at))
        gs.gesture = (0.84..<1.7).contains(at) ? .open : nil
        gs.gestureP = seg(at, 0.84, 1.7)
        gs.gestureSide = gu.face
        gu.mouthT = at < 1.65 ? 1.23 : 1
        if at < 1.65 {
            let hand = petWorld(gs, 455, 615), u = seg(at, 0.9, 1.65)
            let r = 5 + 49 * smooth01(seg(at, 0.02, 0.9))
            let center = pt(hand.x + (face.x - hand.x) * u,
                            hand.y + (face.y - hand.y) * u + 92 * gSize * sin(.pi * u))
            gu.prop = VisitProp(kind: .giantHeart, p: center, radius: r)
        } else if gu.once(10) {
            gu.prop = nil
            addFx(ScreenFx(kind: .hearts, p: face, life: 1.95, size: 1, color: 0xFF518C))
            guard outgoing == nil, !state.dragging else { return }
            state.markKind = .heartCheeks; state.mark = 1
            hostHop(330); soothe(0.55)
            flash = ("Bu kalp benim mi? 💗", 0xFF79AB, now + 2)
        }
    }

    // Baka Baka (2,7 sn): %14 sıçrama, %35/46/56 açık avuçla üç vuruş, %75 iniş ve geri çekilme.

    func guestBakaBaka(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {
        let gs = gu.s, reach: CGFloat = 55
        guestLunge(gu, reach: reach, e: lungeEnv(at, from: 0.22, hit: 0.83, hold: 1.66, back: 2.26), dt: dt)
        let cf = charFX()
        let crown = pt(gu.hostStartX + gu.dir * 60 * kScale * gSize, gu.ground + kFootPad + svgHeight(cf.top + 35))
        let lift = chibiTapLift(at, top: cf.top)
        gu.lift = lift; gu.vy = 0
        gs.airborne = lift > 0
        if gs.airborne { gs.walking = false }
        gs.gestureSide = gu.face
        gs.gesture = (0.60..<1.76).contains(at) ? .open : nil
        gs.gestureP = 0.5
        gs.chibiTapTarget = gs.gesture == nil ? nil : chibiTapWrist(at, crown: crown, x: gu.x, floor: gu.ground + lift)
        gu.mouthT = gs.chibiTapTarget == nil ? 1 : 1.3
        if gu.once(10, at >= 0.63), voiceOn {                     // ses kapalıysa yalnız "ばか！" yazıları
            let shout = AVSpeechUtterance(string: "ばか、ばか、ばか！")
            shout.voice = AVSpeechSynthesisVoice(language: "ja-JP")
            shout.rate = 0.58; shout.pitchMultiplier = 1.28
            chibiVoice.speak(shout)
        }
        for (i, hit) in chibiTapBeats.enumerated() where gu.once(11 + i, at >= hit) {
            wideGlyph("ばか！", at: petWorld(gs, 455 + gu.face * 225, 244), color: 0x9970ED, size: 17,
                      v: CGVector(dx: gu.face * 36, dy: 54), life: 0.55)
            guard outgoing == nil, !state.dragging else { continue }
            headV += 125; brainV -= 100; sqV += 0.6
            if i == 2 { flash = ("Tamam, tamam! 💧", 0xACA0F3, now + 1.7) }
        }
    }
}

// MARK: Ziyaret izleri ve nesneleri

extension HostMark {
    static let heartCheeks = HostMark("heartCheeks")
}

extension VisitProp.Kind {
    static let giantHeart = VisitProp.Kind("giantHeart")
}

func paintHeartCheeksMark(_ g: GraphicsContext, _ t: Double, _ s: PetState, _ a: MarkAnchors) {
    let m = a.m, span = a.span, cf = a.cf
    for eye in cf.eyes {
        let side: CGFloat = eye.x < m.x ? -1 : 1
        g.fill(heartShape(pt(eye.x + side * span * 0.13, (eye.y + m.y) / 2), span * 0.12), with: .color(hex(0xF94C89)))
    }
}

func paintGiantHeartProp(_ g: GraphicsContext, _ pr: VisitProp) {
    let heart = heartShape(.zero, pr.radius)
    g.fill(heart, with: grad(heart, [(0, 0xFFA4CA), (1, 0xE63C83)]))
    g.fill(ellipse(-pr.radius * 0.45, -pr.radius * 0.53, pr.radius * 0.21, pr.radius * 0.09, rot: -26), with: .color(.white.opacity(0.8)))
}
