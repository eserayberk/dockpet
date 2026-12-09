import SwiftUI

// MARK: - Perry

// Perry: an original design. He is a violet river-ranger platypus with a yellow rain hat, a pink bill and a flat paddle tail.
// Quirks:
// - perryAgent (4 s): 25–35 % spin-hop and the hat pops; 35–85 % ranger focus: brows down, squint, fists up, slight crouch; 85–100 % relaxes.
// - perryChatter (3 s): 5 % the bill opens; 15–80 % the lower bill flutters with sound arcs; 86–97 % a pleased blink.
// - perryWatch (5 s): 0–20 % the left forearm comes across the chest and the watch screen lights; 20–70 % he looks down and the screen blinks;
//   70–92 % the right hand salutes at the hat brim; 90–100 % the arms come down.
enum PerryArt {
    // Palette (§4): saturated mid-tone teal, orange bill and feet, brown fedora. Detail lines are darker tones, never black or grey.
    static let main: UInt32 = 0x27B5A6, top: UInt32 = 0x3FCFBE, bottom: UInt32 = 0x1C8F83
    static let deep: UInt32 = 0x146B62
    static let bill: UInt32 = 0xFFB347, billLow: UInt32 = 0xF08A12, billLine: UInt32 = 0xB35A00
    static let tail: UInt32 = 0xD9853A, tailLow: UInt32 = 0xA9611F, tailLine: UInt32 = 0x7A4210
    static let hat: UInt32 = 0xA06A35, hatLow: UInt32 = 0x7A4E22, hatLine: UInt32 = 0x4E3015
    static let band: UInt32 = 0x4E3015, bandLow: UInt32 = 0x3A230F
    static let sclera: UInt32 = 0xFFF8EC, pupil: UInt32 = 0x1B3F4A
    static let glow: UInt32 = 0x10D6C2
    static let mouthIn: UInt32 = 0x7A2E0A, tongue: UInt32 = 0xFF7F6B
    static let strap: UInt32 = 0x3A230F, screen: UInt32 = 0x6CF2FF, screenDim: UInt32 = 0x2C8FB0
    // Shapes in SVG units. The feet centre is at (455, 792). Paired parts are defined on the right and mirrored around x = 455.
    // Head and body are one bean shape. The face sits in its upper half.
    static let body = svgPath("M455 215 C560 215 625 290 628 400 C632 500 650 600 640 680 C630 735 560 752 455 752 C350 752 280 735 270 680 C260 600 278 500 282 400 C285 290 350 215 455 215 Z")
    static let tailShape = ellipse(455, 738, 238, 42)                        // flat paddle tail behind the legs, out on both sides
    static let leg = svgPath("M462 690 L565 690 Q582 722 572 760 L462 760 Z")
    static let foot = svgPath("M457 792 L457 768 Q462 744 515 744 Q585 742 618 774 Q626 792 612 792 Z")   // flat base 298-612
    // Duck bill seen from the front: one wide, flat upper bill; the smaller lower bill (jaw) drops under it
    static let upperBill = svgPath("M314 404 Q314 360 380 356 L530 356 Q596 360 596 404 Q596 446 552 452 L358 452 Q314 446 314 404 Z")
    static let lowerBill = svgPath("M366 448 L544 448 Q548 474 516 480 L394 480 Q362 474 366 448 Z")
    static let crown = svgPath("M368 230 Q366 160 378 132 Q390 114 425 122 Q455 134 485 122 Q520 114 532 132 Q544 160 542 230 Z")   // fedora: pinched top
    static let brim = ellipse(455, 228, 168, 24)
    // The arm hangs in its own space: origin at the shoulder, tip at (0, armLength).
    static let armLength: CGFloat = 170
    static let arm = Path(roundedRect: CGRect(x: -28, y: -25, width: 56, height: 200), cornerRadius: 28)
}

func drawPerry(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    typealias A = PerryArt
    let sleep = s.sleep, panic = s.airborne || s.dragging
    let breath = CGFloat(sin(t * 2.4) * (1 - Double(sleep)) + sin(t * 1.4) * Double(sleep)) * (0.011 + sleep * 0.008)   // §12: two fixed frequencies mixed
    let step: CGFloat = s.walking ? sin(s.walkPhase) : 0
    let p = s.actP
    // perryAgent: spin-hop (25–35 %), then focus (35–85 %)
    let agent = s.act == .perryAgent
    let turn: CGFloat = agent ? seg(p, 0.25, 0.35) : 0
    let hop: CGFloat = sin(.pi * turn) * 22                                   // pt
    let turnCos: CGFloat = cos(2 * .pi * turn)
    let spinX: CGFloat = turnCos < 0 ? min(-0.08, turnCos) : max(0.08, turnCos)
    let pop: CGFloat = agent ? sin(.pi * seg(p, 0.25, 0.42)) : 0
    let fo: CGFloat = agent ? smooth01(seg(p, 0.35, 0.42)) * (1 - smooth01(seg(p, 0.85, 0.95))) : 0
    // perryChatter
    let chat: CGFloat = s.act == .perryChatter ? sin(.pi * seg(p, 0.05, 0.9)) : 0
    let flutter: CGFloat = chat * (0.5 + 0.5 * CGFloat(sin(t * 38)))
    // perryWatch
    let watching = s.act == .perryWatch
    let wUp: CGFloat = watching ? smooth01(seg(p, 0, 0.2)) * (1 - smooth01(seg(p, 0.9, 1))) : 0
    let wLook: CGFloat = watching ? smooth01(seg(p, 0.15, 0.25)) * (1 - smooth01(seg(p, 0.68, 0.75))) : 0
    let sal: CGFloat = watching ? sin(.pi * seg(p, 0.7, 0.92)) : 0
    let screenBlink: CGFloat = watching && p > 0.2 && p < 0.7 && sin(t * 10) < 0 ? 0.35 : 1   // sabit frekans

    skeleton(&g, size: size, t: t, s: s, squash: (1 + s.squash * 0.9 - breath, 1 - s.squash + breath),
             stretch: (1 + fo * 0.05, 1 - fo * 0.05),                          // perryAgent: slight crouch
             tilt: s.tilt + s.spin + step * 4, lift: abs(step) * 2.5) { c in
        c.translateBy(x: 0, y: -hop)                                         // perryAgent: spin-hop (pt)
        c.scaleBy(x: spinX, y: 1)
    }
    func fill(_ c: GraphicsContext, _ shape: Path, _ top: UInt32, _ bottom: UInt32) {
        c.fill(shape, with: grad(shape, [(0, top), (1, bottom)]))
    }

    // Glow (§4.4)
    if !s.noGlow {
        for (radius, alpha) in [(55.0, 0.46), (14.0, 0.28)] {
            var glow = g
            glow.addFilter(.blur(radius: radius)); glow.opacity = alpha
            glow.fill(A.body, with: .color(hex(A.glow)))
            glow.fill(A.tailShape, with: .color(hex(A.glow)))
        }
    }
    // Soft ground shadow (§4.7)
    if !s.airborne {
        g.fill(ellipse(455, 792, 165, 18), with: .radialGradient(Gradient(colors: [hex(A.deep, 0.30), hex(A.deep, 0)]),
                                                                  center: pt(455, 792), startRadius: 0, endRadius: 165))
    }
    // Tail: behind the legs. It swings with walking and music.
    var tail = g
    let tailSwing: CGFloat = step * 5 + s.music * CGFloat(sin(t * 8)) * 5 + CGFloat(sin(t * 1.7)) * 1.5
    tail.rotate(tailSwing, around: pt(455, 735))
    fill(tail, A.tailShape, A.tail, A.tailLow)
    var hatch = tail
    hatch.clip(to: A.tailShape)
    for dx in [-160, -110, -60, 60, 110, 160] as [CGFloat] {
        hatch.stroke(line(455 + dx - 14, 705, 455 + dx + 14, 775), with: .color(hex(A.tailLine, 0.55)), lineWidth: 8)
    }
    // Legs and webbed feet: each half lifts on its own
    for side in [-1, 1] as [CGFloat] {
        var leg = g
        let kick: CGFloat = panic ? CGFloat(sin(t * 10 + Double(side))) * 14 : 0
        let stamp: CGFloat = side > 0 && (s.tapping || s.stomping) ? max(0, sin(CGFloat(t) * 12)) * 20 : 0
        let stomp: CGFloat = s.rage * max(0, side * CGFloat(sin(t * 21))) * 22
        leg.translateBy(x: 0, y: kick - max(0, step * side) * 24 - stamp - stomp)
        leg.scale(side, 1, around: pt(455, 0))
        fill(leg, A.leg, A.top, A.bottom)
        fill(leg, A.foot, A.bill, A.billLow)
        for (x1, x2) in [(528.0, 534.0), (572.0, 584.0)] as [(CGFloat, CGFloat)] {
            leg.stroke(line(x1, 766, x2, 788), with: .color(hex(A.billLine)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
    }
    // Body (head and torso in one), belly and highlight
    fill(g, A.body, A.top, A.bottom)
    g.fill(ellipse(325, 430, 16, 34, rot: 15), with: .color(.white.opacity(0.55)))
    let heat = angerTintAlpha(380, anger: s.anger, rage: s.rage)
    var tint = g
    tint.clip(to: A.body)
    tint.fill(Path(CGRect(x: 250, y: 200, width: 410, height: 360)),                 // face reddens, fading out below the bill
              with: .linearGradient(Gradient(colors: [hex(0xFF423E, Double(heat)), hex(0xFF423E, Double(heat)), hex(0xFF423E, 0)]),
                                    startPoint: pt(455, 200), endPoint: pt(455, 560)))

    // Arms: the angle is measured from hanging down (0) to straight up (180)
    var hands: [(GraphicsContext, PetGesture)] = []
    for side in [-1, 1] as [CGFloat] {
        let shoulder = pt(455 + side * 160, 490)
        var angle: CGFloat = 4 + step * side * 14 + CGFloat(sin(t * 2.3)) * 3
        var reach: CGFloat = 1
        let wave = s.waving && side > 0
        let salute = side > 0 && sal > 0.01
        let watchArm = side < 0 && wUp > 0.01
        if panic { angle = s.grab == nil ? 66 + CGFloat(sin(t * 12 + Double(side))) * 20 : side * s.hangLimb }
        else if s.rage > 0.05 { angle = 150 + CGFloat(sin(t * 10 + Double(side))) * 9 }        // both fists up, shaking
        else if s.stomping && side > 0 { angle = 100 + CGFloat(sin(t * 15)) * 10 }
        else if wave { angle = 160 }                                                          // palm beside the face, y ≈ 330
        else if s.posing { angle = 96 + CGFloat(sin(t * 3)) * 3 }
        else if s.stretching { angle = 100 + CGFloat(sin(t * 2.2)) * 14 }
        else {
            angle += s.yawn * 62
            angle += s.typing * (26 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
            angle += fo * 118                                                                 // perryAgent: fists up like a fighter
            reach *= 1 - 0.25 * fo
            angle += watchArm ? (-74 - angle) * wUp : 0                                       // perryWatch: forearm across the chest (tip ≈ 458, 537)
            if salute { angle += (178 - angle) * sal; reach *= 1 + 0.45 * sal }               // perryWatch: palm at the right brim (≈ 618, 243)
            angle -= sleep * 4
        }
        let ge: CGFloat = !panic && s.gesture != nil && side == s.gestureSide ? gestureEnv(s.gestureP) : 0
        let hg = hugArm(s, side: side, panic: panic)
        let hp = hugPose(s, side: side)
        angle += (125 - angle) * ge                    // with ×1.4 the tip lands at y ≈ 354 (eye height), x ≈ 810
        angle += (hp.deg - angle) * hg
        reach *= (1 + 0.4 * ge) * (1 + (hp.reach - 1) * hg)
        var arm = g
        arm.translateBy(x: shoulder.x, y: shoulder.y); arm.scaleBy(x: side, y: 1)
        arm.rotate(by: .degrees(Double(-angle)))
        var limb = arm
        limb.scaleBy(x: 1, y: reach)
        fill(limb, A.arm, A.top, A.bottom)
        if watchArm {                                                                         // perryWatch: wrist watch on the forearm
            var w = arm
            w.opacity = Double(min(1, wUp * 1.5))
            let wy: CGFloat = 122 * reach
            let strapR = Path(roundedRect: CGRect(x: -32, y: wy - 15, width: 64, height: 30), cornerRadius: 9)
            fill(w, strapR, A.band, A.strap)
            let face = ellipse(0, wy, 20, 16)
            w.fill(face, with: .color(hex(mixHex(A.screenDim, A.screen, screenBlink * wUp))))
            w.stroke(face, with: .color(hex(A.deep)), lineWidth: 8)
        }
        let focusFist = fo > 0.3
        let kind: PetGesture? = ge > 0.28 ? s.gesture
            : (wave || hg > 0.3 || (salute && sal > 0.3) ? .open
               : (s.rage > 0.05 || (s.stomping && side > 0) || focusFist ? .fist : nil))
        if let kind {
            var hand = arm
            hand.translateBy(x: 0, y: A.armLength * reach)
            hand.rotate(by: .degrees(Double(angle + (wave ? CGFloat(sin(t * 9)) * 14 : 0))))
            hand.scaleBy(x: 0.85, y: 0.85)
            hands.append((hand, kind))
        } else {
            fill(limb, ellipse(0, A.armLength, 32, 30), A.top, A.deep)
        }
    }

    // Head group: face features on the upper body
    var head = g
    head.translateBy(x: 0, y: s.headDY + sleep * 17 + s.bored * 8 + wLook * 6)
    let lag: CGFloat = s.grab == nil ? 0 : max(-24, min(24, (s.hangLimb - s.hang) * 0.5))
    let nod: CGFloat = step * 3 + sleep * 5 + s.music * CGFloat(sin(t * 8)) * 6 + lag + CGFloat(sin(t)) * 1.0
    head.rotate(nod + chat * CGFloat(sin(t * 41)) * 1.5, around: pt(455, 520))

    // Eyes on the teal face: blank, half-lidded "pet mode"; agent mode (fo) focuses them
    let blink = min(1, abs(CGFloat(t.truncatingRemainder(dividingBy: 4.3)) - 0.08) / 0.08)
    let chirpBlink: CGFloat = s.act == .perryChatter ? smooth01(seg(p, 0.86, 0.9)) * (1 - smooth01(seg(p, 0.93, 0.97))) : 0
    let lk = pt(s.look.x * (1 - fo), min(1, s.look.y * (1 - fo) + wLook * 1.1))
    for side in [-1, 1] as [CGFloat] {
        let x = 455 + side * 70, y: CGFloat = 310                                  // big eyes high on the head
        if s.eyesRest || sleep > 0.5 {
            var lid = Path(); lid.move(to: pt(x - 30, y)); lid.addQuadCurve(to: pt(x + 30, y), control: pt(x, y + 24))
            head.stroke(lid, with: .color(hex(A.deep)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        } else {
            var eye = head
            let lids: CGFloat = 1 - max(s.squint, s.yawn, fo * 0.5) * 0.87 - s.bored * 0.5 - chirpBlink * 0.85 - 0.22 * (1 - fo)
            let open: CGFloat = panic ? 1 : max(0.09, blink * lids)
            let big: CGFloat = panic ? 1.3 : 1
            eye.scale(1, open, around: pt(x, y))
            let white = ellipse(x, y, 45 * big, 47 * big)
            eye.fill(white, with: .color(hex(A.sclera)))
            eye.stroke(white, with: .color(hex(A.deep)), lineWidth: 8)
            let pupil = pt(x + lk.x * 12 + side * 7 * (1 - fo), y + 3 + lk.y * 12)   // pet mode: pupils drift apart
            eye.fill(ellipse(pupil.x, pupil.y, 20, 21), with: .color(hex(A.pupil)))
            eye.fill(ellipse(pupil.x - 6, pupil.y - 8, 6, 7), with: .color(.white))
        }
        var brow = head
        brow.opacity = Double(min(1, max(fo, s.anger * 1.6, s.rage, panic ? 1 : 0)))   // brows only when he means business
        brow.translateBy(x: 0, y: s.anger * 14 + fo * 10 - (panic ? 12 : 0))
        brow.rotate(-side * (s.anger * 16 + fo * 12), around: pt(x, y - 58))
        brow.stroke(line(x - 32, y - 58, x + 32, y - 58), with: .color(hex(A.deep)), style: StrokeStyle(lineWidth: 13, lineCap: .round))
    }

    // Bill = mouth. The upper bill's bottom edge stays flat and the lower bill drops (§6).
    let base: CGFloat = 10 + 16 * seg(s.mouth, 0.4, 1) + 50 * seg(s.mouth, 1, 1.3)
    let panicOpen: CGFloat = panic ? 30 : 0
    let angerOpen: CGFloat = smooth01(seg(s.anger, 0.3, 0.9)) * 25
    let extra: CGFloat = max(panicOpen, s.yawn * 55, s.rage * 45, flutter * 30, angerOpen)
    let gap: CGFloat = max(base * (1 - fo * 0.4), extra > 0.01 ? 16 + extra : 0)   // focus: bill held firm
    head.fill(Path(roundedRect: CGRect(x: 365, y: 428, width: 180, height: gap + 24), cornerRadius: 20), with: .color(hex(A.mouthIn)))
    if gap > 40 { head.fill(ellipse(455, 445 + gap * 0.78, 48, gap * 0.2), with: .color(hex(A.tongue))) }
    var lower = head
    lower.translateBy(x: 0, y: gap)
    fill(lower, A.lowerBill, A.billLow, 0xD06A00)                              // the jaw is a shade darker
    lower.stroke(A.lowerBill, with: .color(hex(A.billLine)), lineWidth: 8)
    fill(head, A.upperBill, A.bill, A.billLow)
    head.stroke(A.upperBill, with: .color(hex(A.billLine)), lineWidth: 8)
    head.fill(ellipse(388, 390, 18, 9, rot: -10), with: .color(.white.opacity(0.55)))
    for dx in [-24, 24] as [CGFloat] { head.fill(ellipse(455 + dx, 392, 10, 7), with: .color(hex(A.billLine))) }
    if chat > 0.05 {
        for side in [-1, 1] as [CGFloat] {
            for i in 0..<3 {
                let x: CGFloat = 455 + side * (152 + CGFloat(i) * 28)
                var arc = Path(); arc.move(to: pt(x, 392)); arc.addQuadCurve(to: pt(x, 452), control: pt(x + side * 24, 422))
                head.stroke(arc, with: .color(hex(A.billLine, Double(chat))), style: StrokeStyle(lineWidth: 9, lineCap: .round))
            }
        }
    }
    drawAngerVein(head, at: pt(565, 282), t: t, anger: s.anger)

    // Clickable object: the brown agent fedora
    var hat = head
    hat.translateBy(x: 0, y: s.brainDY - pop * 45)                            // perryAgent: hat pops on the spin
    hat.rotate(s.brainTilt + pop * 6 - sal * 4, around: pt(455, 230))
    var hatAll = A.crown
    hatAll.addPath(A.brim)
    if s.brainHover {
        hat.scale(1.05, 1.05, around: pt(455, 190))
        var halo = hat; halo.scale(1.12, 1.12, around: pt(455, 190)); halo.addFilter(.blur(radius: 12))
        halo.fill(hatAll, with: .color(hex(0xFFF27A, 0.9)))
    }
    fill(hat, A.crown, A.hat, A.hatLow)
    var bandC = hat
    bandC.clip(to: A.crown)
    fill(bandC, Path(CGRect(x: 350, y: 190, width: 210, height: 24)), A.band, A.bandLow)
    hat.stroke(A.crown, with: .color(hex(A.hatLine)), lineWidth: 8)
    hat.fill(ellipse(410, 152, 14, 24, rot: -20), with: .color(.white.opacity(0.6)))
    fill(hat, A.brim, A.hat, A.hatLow)
    hat.stroke(A.brim, with: .color(hex(A.hatLine)), lineWidth: 8)

    // Fingered hands last
    for (hand, kind) in hands { drawHand(hand, kind: kind, pal: .perry) }
}

// MARK: - Perry: el paleti ve çapa noktaları

extension HandPal {
    static let perry = HandPal(skin: (0x3FCFBE, 0x1C8F83), light: (0x7FE0D2, 0x5CCDBE), outline: 0x146B62, nail: 0xFFB347, tip: 0xF08A12)
}

extension CharFX {
    static let perry = CharFX(motes: [0x3FCFBE, 0xFFB347, 0xA06A35, 0x6CF2FF], accent: 0x10D6C2, drool: [0x9FD4FF, 0x3FA9F5],
                  dust: 0x7FB5AD, sigh: 0xD2F5EF, mouthY: 455, brain: pt(455, 180), brainX: 290...620,
                  brainYs: 110...256, zY: 230, eyes: [pt(385, 310), pt(525, 310)], mouth: pt(455, 455), steamX: (280, 630),
                  steamY: 262...320, top: 116, hand: .perry,
                  hugRest: pt(600, 470), hugPivot: pt(615, 490), hugHand: pt(615, 660))
}
