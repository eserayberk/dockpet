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

// MARK: - Panter

// Panter: smug, dapper pink panther in a dark-rose top hat; long red tongue, ivory muzzle.
// Quirks: panterTongueLick (3.5 s; 0–20 tongue out, 20–45 sweep outside the cheek up to the brim, 45–60 tip polishes the brim end with a sparkle,
// 60–85 back the same way, 85–100 in; with s.aimSide != 0 it stretches straight sideways for the visit lick),
// panterHatPolish (5 s; 0–10 hands rise, 2–14 the hat is tossed into them turning 180°, 18–68 polishing, 72–86 tossed back turning −180°,
// 86–92 landing squash, hands at rest by 90),
// panterSmugSwish (6 s; 0–10 head tips, 12–78 little dance on a 1 Hz beat, 78–100 smug pose: hand on chest, fist on hip).
enum PanterArt {
    static let fur: UInt32 = 0xFF8FBE, furShade: UInt32 = 0xE0699C, deep: UInt32 = 0xB44A78
    static let ivory: UInt32 = 0xFFF6EC, ivoryShade: UInt32 = 0xF0DCC8
    static let hatBody: UInt32 = 0x8E2E5C, hatShade: UInt32 = 0x6C1E46
    static let band: UInt32 = 0xFFF3E6, bandShade: UInt32 = 0xE8D2B8
    static let tongue: UInt32 = 0xE8384F, tongueLight: UInt32 = 0xF4546A, tongueShade: UInt32 = 0xC22638
    static let pupil: UInt32 = 0x4A2545, noseTop: UInt32 = 0x8E3560, noseBot: UInt32 = 0x6E2246, blush: UInt32 = 0xE0699C
    static let glow: UInt32 = 0xFF6FA5
    // Shapes in SVG units: feet centre (455, 792), y grows downwards; total height 792 − 88.5 ≈ 703 (hat crown top).
    static let head = ellipse(455, 385, 140, 130)
    static let ear = ellipse(577, 290, 33, 29)
    static let earIn = ellipse(577, 293, 15, 12)
    static let muzzle = ellipse(455, 447, 105, 72)
    static let nose = svgPath("M455 449 Q432 449 432 430 Q432 414 455 414 Q478 414 478 430 Q478 449 455 449 Z")
    static let body = svgPath("M292 560 Q300 478 455 468 Q610 478 618 560 L614 700 Q455 732 296 700 Z")
    static let chest = ellipse(455, 566, 78, 58)
    static let leg = svgPath("M468 676 Q538 658 576 686 Q596 716 586 754 L586 792 L464 792 Q460 748 468 676 Z")
    static let paw = ellipse(524, 748, 30, 20)
    // Hooked tail rising behind the right hip, ivory tip.
    static let tail = svgPath("M586 652 Q640 640 690 600 Q730 560 722 500 Q716 462 690 452 Q668 448 662 470 Q680 480 684 504 Q688 548 656 578 Q622 610 574 622 Z")
    static let tailTip = ellipse(676, 462, 22, 20)
    // Top hat: clickable object (brain). Crown 358…552 top (arched to ~88.5), brim 285…625, band ivory.
    static let hatCrown = svgPath("M358 95 Q455 82 552 95 L560 228 L350 228 Z")
    static let hatBrim = Path(roundedRect: CGRect(x: 285, y: 228, width: 340, height: 26), cornerRadius: 13)
    static let hatBand = Path(CGRect(x: 351, y: 200, width: 208, height: 28))
    static let armLength: CGFloat = 150
    static let arm = Path(roundedRect: CGRect(x: -27, y: -18, width: 54, height: 168), cornerRadius: 27)
}

func drawPanter(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    typealias A = PanterArt
    let sleep = s.sleep, panic = s.airborne || s.dragging
    let breathWave = CGFloat(sin(t * (2.4 - Double(sleep))))          // chest and arms share this sine
    let breath: CGFloat = breathWave * (0.02 + sleep * 0.006)
    let step = s.walking ? sin(s.walkPhase) : 0
    let bounce: CGFloat = abs(step) * 10
    let headBob: CGFloat = s.walking ? abs(sin(s.walkPhase - 0.7)) * 4 : 0     // lags behind the body bounce
    let p = s.actP

    // Tongue lick envelopes
    let licking = s.act == .panterTongueLick
    let idleLick = licking && s.aimSide == 0
    let lickU: CGFloat = licking ? smooth01(seg(p, 0.15, 0.45)) * (1 - smooth01(seg(p, 0.7, 1))) : 0
    let lickTilt: CGFloat = idleLick ? lickU * 10 : 0                 // the aimed lick keeps head and body level so the tip lands where aimed
    let lickLean: CGFloat = idleLick ? lickU * 4 : 0
    let shrug: CGFloat = idleLick ? smooth01(seg(p, 0.16, 0.26)) * (1 - smooth01(seg(p, 0.66, 0.76))) : 0

    // Hat polish: hatU 0 = on the head, 1 = in the hands; one parabola for the toss down and the toss back
    let polishing = s.act == .panterHatPolish
    var hatU: CGFloat = 0
    var hatHold: CGFloat = 0
    var hatRock: CGFloat = 0
    var rub: CGFloat = 0
    var tossFlick: CGFloat = 0
    var landing: CGFloat = 0
    if polishing {
        hatU = p < 0.72 ? seg(p, 0.02, 0.14) : 1 - seg(p, 0.72, 0.86)
        hatHold = smooth01(seg(p, 0, 0.1)) * (1 - smooth01(seg(p, 0.78, 0.9)))
        hatRock = 10 * sin(seg(p, 0.18, 0.68) * 4 * CGFloat.pi)
        rub = smooth01(seg(p, 0.15, 0.2)) * (1 - smooth01(seg(p, 0.66, 0.71)))
        tossFlick = sin(CGFloat.pi * seg(p, 0.69, 0.78))
        landing = sin(CGFloat.pi * seg(p, 0.86, 0.92))
    }
    let hatY: CGFloat = 171 - 472 * hatU + 913 * hatU * hatU          // 171 on the head, apex 110, 612 in the hands

    // Smug swish: dance on a 1 Hz beat, then the end pose
    let swishing = s.act == .panterSmugSwish
    let dance: CGFloat = swishing ? smooth01(seg(p, 0.09, 0.14)) * (1 - smooth01(seg(p, 0.76, 0.82))) : 0
    let swishPose: CGFloat = swishing ? smooth01(seg(p, 0.78, 0.86)) * (1 - smooth01(seg(p, 0.96, 1))) : 0
    let headTip: CGFloat = swishing ? 8 * smooth01(seg(p, 0, 0.1)) * (1 - smooth01(seg(p, 0.12, 0.18))) : 0
    let beat = CGFloat(sin(t * 6.3))
    let hipX: CGFloat = 18 * beat * dance
    let headShift: CGFloat = -8 * beat * dance

    // Skeleton transform (§6)
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + s.squash * 0.9 - breath, y: 1 - s.squash + breath)
    g.rotate(s.tilt + s.spin + step * 4 + lickLean, around: pt(0, -50))
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)                       // SVG units from here on
    func fill(_ c: GraphicsContext, _ shape: Path, _ top: UInt32, _ bottom: UInt32) {
        c.fill(shape, with: grad(shape, [(0, top), (1, bottom)]))
    }
    // Upper body bounces while walking (the planted foot stays on the ground); hips and head shift separately in the dance
    var upper = g
    upper.translateBy(x: 0, y: -bounce)
    var torso = upper
    torso.translateBy(x: hipX, y: 0)
    var headBase = upper
    headBase.translateBy(x: headShift, y: 0)

    // Glow (§4.4): saturated two-layer aura; the hat's glow fades out while it is off the head
    if !s.noGlow {
        let hatGlow = Double(1 - min(1, hatU * 8))
        for (radius, alpha) in [(55.0, 0.46), (14.0, 0.28)] {
            var glow = torso
            glow.addFilter(.blur(radius: radius)); glow.opacity = alpha
            glow.fill(A.body, with: .color(hex(A.glow)))
            var headGlow = headBase
            headGlow.addFilter(.blur(radius: radius)); headGlow.opacity = alpha
            headGlow.fill(A.head, with: .color(hex(A.glow)))
            if hatGlow > 0.01 {
                var top = headBase
                top.addFilter(.blur(radius: radius)); top.opacity = alpha * hatGlow
                top.fill(A.hatCrown, with: .color(hex(A.glow)))
                top.fill(A.hatBrim, with: .color(hex(A.glow)))
            }
        }
    }
    // Soft ground shadow (§4.7)
    if !s.airborne {
        g.fill(ellipse(455, 792, 165, 18), with: .radialGradient(Gradient(colors: [hex(A.deep, 0.30), hex(A.deep, 0)]),
                                                                  center: pt(455, 792), startRadius: 0, endRadius: 165))
    }
    // Tail: behind the body and arms; sways at rest, with the walk, music and the dance beat
    var tail = torso
    var tailSway: CGFloat = CGFloat(sin(t * 1.6)) * 10 * (1 - dance)
    tailSway += step * 10
    tailSway += s.music * CGFloat(sin(t * 8)) * 14
    tailSway += beat * 26 * dance
    tail.rotate(tailSway, around: pt(590, 640))
    fill(tail, A.tail, A.fur, A.furShade)
    tail.fill(A.tailTip, with: .color(hex(A.ivory)))
    tail.stroke(A.tailTip, with: .color(hex(A.furShade)), lineWidth: 8)                               // light tip rimmed dark (§4.5)
    // Legs: each half lifts on its own; the lifted foot turns 6° outwards; hips and beat-side leg move in the dance
    for side in [-1, 1] as [CGFloat] {
        var leg = g
        let kick: CGFloat = panic ? CGFloat(sin(t * 10 + Double(side))) * 14 : 0
        let stamp: CGFloat = side > 0 && (s.tapping || s.stomping) ? max(0, sin(CGFloat(t) * 12)) * 20 : 0
        let stomp: CGFloat = s.rage * max(0, side * CGFloat(sin(t * 21))) * 22
        let walkLift: CGFloat = max(0, step * side)
        let danceLift: CGFloat = max(0, beat * side) * 20 * dance
        var legY: CGFloat = kick - walkLift * 32
        legY -= stamp + stomp + danceLift
        leg.translateBy(x: hipX, y: legY)
        leg.scale(side, 1, around: pt(455, 0))
        leg.rotate(-6 * walkLift, around: pt(525, 690))
        fill(leg, A.leg, A.furShade, A.deep)
        leg.stroke(A.leg, with: .color(hex(A.furShade)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
        fill(leg, A.paw, A.ivory, A.ivoryShade)
    }
    // Body with a small white highlight at the top left (§4.3); ivory chest rimmed in deep rose (§4.5)
    fill(torso, A.body, A.fur, A.furShade)
    fill(torso, A.chest, A.ivory, A.ivoryShade)
    torso.stroke(A.chest, with: .color(hex(A.furShade)), lineWidth: 8)
    torso.fill(ellipse(360, 495, 26, 15, rot: -30), with: .color(.white.opacity(0.55)))
    // Arms rotate at the shoulder: angle 0 hangs, 90 horizontal, 180 up. Hands are drawn last.
    var hands: [(GraphicsContext, PetGesture)] = []
    for side in [-1, 1] as [CGFloat] {
        let shoulder = pt(455 + side * 150, 540)
        // rest 13° (gap under the armpit) breathing ±3°; walking 2°…34°, never into the body
        var angle: CGFloat = s.walking ? 18 + step * side * 16 : 13 + breathWave * 3
        var reach: CGFloat = 1
        var handTurn: CGFloat = 0
        let wave = s.waving && side > 0
        let pose = swishPose
        if panic {
            angle = s.grab == nil ? 62 + CGFloat(sin(t * 12 + Double(side))) * 20 : side * s.hangLimb   // flail / hang toward the ground
        } else if s.rage > 0.05 {
            angle = 150 + CGFloat(sin(t * 10 + Double(side))) * 9                                    // both fists up, trembling
        } else if s.stomping && side > 0 {
            angle = 98 + CGFloat(sin(t * 15)) * 10                                                   // right fist shakes
        } else if wave {
            angle = 150                                                                              // open palm at face height (540 + 150·cos 150° ≈ 410)
        } else if s.posing {
            angle = 96 + CGFloat(sin(t * 3)) * 3
        } else if s.stretching {
            angle = 100 + CGFloat(sin(t * 2.2)) * 14
        } else {
            angle += s.yawn * 53                                                                     // about 66° while yawning
            angle += s.typing * (26 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
            angle -= sleep * 4
            if side < 0 { angle += (30 - angle) * shrug }                                            // lick: the far shoulder shrugs
            if hatHold > 0 {
                // hatPolish: hands rise to the hold pose (285 / 625, 682)
                angle += (8 - angle) * hatHold
                reach += (0.96 - reach) * hatHold
                angle += 12 * tossFlick * hatHold
                if side > 0 {                                                                        // right hand moves in and rubs the crown in circles
                    angle += rub * (-8 + 6 * CGFloat(sin(t * 12)))
                    reach += rub * 0.06 * CGFloat(cos(t * 12))
                }
            }
            if dance > 0 {
                let snap: CGFloat = 60 + 20 * CGFloat(sin(t * 6.3 + Double(side) * Double.pi / 2))
                angle += (snap - angle) * dance
            }
            if pose > 0 {
                // end pose: right palm on the chest (≈ 510, 560), left fist on the hip (≈ 300, 650)
                let poseAngle: CGFloat = side > 0 ? -78 : 3
                let poseReach: CGFloat = side > 0 ? 0.65 : 0.73
                angle += (poseAngle - angle) * pose
                reach += (poseReach - reach) * pose
                if side > 0 { handTurn = -75 * pose }                                                // fingers lie across the chest
            }
        }
        let ge: CGFloat = !panic && s.gesture != nil && side == s.gestureSide ? gestureEnv(s.gestureP) : 0
        let hg = hugArm(s, side: side, panic: panic)
        let hp = hugPose(s, side: side)
        let gestureAngle: CGFloat = s.pushing ? 95 : 143                                             // push: sideways at chest height
        let gestureStretch: CGFloat = s.pushing ? 0.5 : 0.4
        angle += (gestureAngle - angle) * ge                                                         // gesture: tip at face height (540 + 150·cos 143° ≈ 420)
        angle += (hp.deg - angle) * hg
        reach *= (1 + gestureStretch * ge) * (1 + (hp.reach - 1) * hg)
        var arm = torso
        arm.translateBy(x: shoulder.x, y: shoulder.y); arm.scaleBy(x: side, y: 1)
        arm.rotate(by: .degrees(Double(-angle)))
        let armShape = A.arm.applying(CGAffineTransform(scaleX: 1, y: reach))                        // stretched path, outline stays 8 wide
        fill(arm, armShape, A.fur, A.furShade)
        arm.stroke(armShape, with: .color(hex(A.furShade)), lineWidth: 8)
        let swishHands = dance + pose > 0.45
        let swishKind: PetGesture = side < 0 && pose > dance ? .fist : .open
        var kind: PetGesture? = nil
        if ge > 0.28 { kind = s.gesture }
        else if wave || hg > 0.3 || hatHold > 0.4 { kind = .open }
        else if s.rage > 0.05 || (s.stomping && side > 0) { kind = .fist }
        else if swishHands && !panic { kind = swishKind }
        if let kind {
            var hand = arm
            hand.translateBy(x: 0, y: A.armLength * reach)
            let wrist: CGFloat = wave ? CGFloat(sin(t * 9)) * 14 : 0
            hand.rotate(by: .degrees(Double(angle + wrist + handTurn)))
            hand.scaleBy(x: 0.9, y: 0.9)
            hands.append((hand, kind))
        } else {
            var limb = arm
            limb.scaleBy(x: 1, y: reach)
            fill(limb, ellipse(0, A.armLength, 30, 27), A.furShade, A.deep)                          // plain paw
        }
    }
    // Head group: bounces with headDY, droops asleep/bored, nods to music and the dance beat, lags while walking and hanging
    var head = headBase
    head.translateBy(x: 0, y: s.headDY + sleep * 17 + s.bored * 8 - headBob)
    let lag: CGFloat = s.grab == nil ? 0 : max(-24, min(24, (s.hangLimb - s.hang) * 0.5))
    var headRot: CGFloat = -step * 4 + sleep * 7                       // walking: against the body rock
    headRot += s.music * CGFloat(sin(t * 8)) * 6
    headRot += headTip + beat * 6 * dance
    headRot += lickTilt + lag
    headRot += CGFloat(sin(t * 0.9)) * 2
    head.rotate(headRot, around: pt(455, 520))
    let twitchClock = CGFloat(t.truncatingRemainder(dividingBy: 5))
    let twitch: CGFloat = twitchClock < 0.25 ? sin(CGFloat.pi * twitchClock / 0.25) * 12 : 0
    for side in [-1, 1] as [CGFloat] {
        var ear = head
        ear.scale(side, 1, around: pt(455, 0))
        if side > 0 { ear.rotate(twitch, around: pt(560, 308)) }
        fill(ear, A.ear, A.fur, A.furShade)
        ear.fill(A.earIn, with: .color(hex(A.deep, 0.55)))
    }
    fill(head, A.head, A.fur, A.furShade)
    fill(head, A.muzzle, A.ivory, A.ivoryShade)
    // Anger blush: red gradient on the head, a lighter coral on the muzzle so it stays a separate shape
    let heat = angerTintAlpha(440, anger: s.anger, rage: s.rage)
    var flush = head
    flush.opacity = Double(heat)
    if heat > 0 { fill(flush, A.head, 0xFF6A5E, 0xE0304A) }
    head.fill(A.muzzle, with: .color(hex(0xFFB0A0, Double(heat))))
    head.stroke(A.muzzle, with: .color(hex(mixHex(A.furShade, 0xB82042, heat))), lineWidth: 8)       // light muzzle rimmed dark (§4.5)
    for side in [-1, 1] as [CGFloat] {
        var bl = head
        bl.scale(side, 1, around: pt(455, 0))
        bl.fill(ellipse(548, 470, 26, 15, rot: -8), with: .color(hex(A.blush, 0.5 + s.anger * 0.3)))
    }
    fill(head, A.nose, A.noseTop, A.noseBot)
    for side in [-1, 1] as [CGFloat] {
        var wk = head
        wk.scale(side, 1, around: pt(455, 0))
        wk.stroke(line(352, 436, 300, 424), with: .color(hex(A.furShade)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        wk.stroke(line(350, 450, 294, 450), with: .color(hex(A.furShade)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        wk.stroke(line(352, 464, 300, 476), with: .color(hex(A.furShade)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    }
    // Eyes: look ±11, blink every 4.6 s, lids for bored/yawn/squint, the quirk's smug half-closure; closed arcs asleep/resting
    let blink = min(1, abs(CGFloat(t.truncatingRemainder(dividingBy: 4.6)) - 0.08) / 0.08)
    for side in [-1, 1] as [CGFloat] {
        let x = 455 + side * 70, y: CGFloat = 350
        let smug: CGFloat = side < 0 ? swishPose * 0.5 : 0                                          // pose end: the left eye half-closes
        if s.eyesRest || sleep > 0.5 {
            var lid = Path(); lid.move(to: pt(x - 30, y + 4)); lid.addQuadCurve(to: pt(x + 30, y + 4), control: pt(x, y + 26))
            head.stroke(lid, with: .color(hex(A.deep)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        } else {
            var eye = head
            let lidDrop: CGFloat = max(s.squint, s.yawn) * 0.87 + s.bored * 0.5 + lickU * 0.45 + smug
            let open: CGFloat = panic ? 1.1 : max(0.09, blink * (1 - lidDrop))
            eye.scale(1, open, around: pt(x, y))
            fill(eye, ellipse(x, y, 36, 40), A.ivory, 0xF0E0D0)
            let pupil = pt(x + s.look.x * 11, y + 2 + s.look.y * 11)
            eye.fill(ellipse(pupil.x, pupil.y, 20, 22), with: .color(hex(A.pupil)))
            eye.fill(ellipse(pupil.x - 6, pupil.y - 7, 5.5, 6), with: .color(.white))
        }
        var brow = head
        let browLift: CGFloat = side > 0 ? swishPose * 10 : 0                                       // pose end: the right brow goes up
        brow.translateBy(x: 0, y: s.anger * 13 - (panic ? 11 : 0) - browLift)
        brow.rotate(-side * s.anger * 13, around: pt(x, y - 56))
        var b = Path()
        b.move(to: pt(x - 32, y - 52 + smug * 10))
        b.addQuadCurve(to: pt(x + 32, y - 62 + smug * 6), control: pt(x, y - 66))
        brow.stroke(b, with: .color(hex(A.deep)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
    }
    // Mouth: flat top edge (the jaw opens from it), 14 deep at 0.4, 30 at rest, 84 at 1.3; a smirk lifts the right corner
    let depth: CGFloat = s.mouth <= 1 ? 14 + 16 * seg(s.mouth, 0.4, 1) : 30 + 54 * seg(s.mouth, 1, 1.3)
    let half: CGFloat = 40 + 22 * seg(s.mouth, 1, 1.3)
    let smirk: CGFloat = s.mouth <= 1.05 && s.anger < 0.3 ? 8 : 0
    var mouth = Path()
    mouth.move(to: pt(455 - half, 490)); mouth.addLine(to: pt(455 + half, 490 - smirk))
    mouth.addQuadCurve(to: pt(455, 490 + depth), control: pt(455 + half, 490 + depth * 0.96))
    mouth.addQuadCurve(to: pt(455 - half, 490), control: pt(455 - half, 490 + depth * 0.96))
    mouth.closeSubpath()
    fill(head, mouth, 0x8A2A48, 0x5A1730)
    if s.mouth > 0.9 { head.fill(ellipse(455, 490 + depth * 0.5, half * 0.42, depth * 0.18), with: .color(hex(0xFF7F9C))) }
    drawAngerVein(head, at: pt(556, 312), t: t, anger: s.anger)
    // Top hat: the clickable object. Worn on the head (part of the head group); bounces with brainDY/brainTilt,
    // glows on hover; during hatPolish it is tossed into the hands, polished upside down and tossed back.
    var hat = head
    hat.translateBy(x: 0, y: s.brainDY + (hatY - 171) + beat * 6 * dance)
    let hatC = pt(455, 171)
    hat.scale(1, 1 - 0.1 * landing, around: pt(455, 241))                                            // landing squash around the brim
    hat.rotate(s.brainTilt + 180 * hatU + hatRock, around: hatC)
    if s.brainHover {
        hat.scale(1.05, 1.05, around: hatC)
        var halo = hat
        halo.addFilter(.blur(radius: 12))
        halo.fill(A.hatCrown, with: .color(hex(0xFFE36B, 0.8)))
        halo.fill(A.hatBrim, with: .color(hex(0xFFE36B, 0.8)))
    }
    fill(hat, A.hatCrown, A.hatBody, A.hatShade)
    fill(hat, A.hatBrim, A.hatBody, A.hatShade)
    var band = hat
    band.clip(to: A.hatCrown)
    fill(band, A.hatBand, A.band, A.bandShade)
    // Dark edge around crown and brim: closes the band's light ends and keeps the hat one object on light backgrounds (§4.5)
    hat.stroke(A.hatCrown, with: .color(hex(A.hatShade)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    hat.stroke(A.hatBrim, with: .color(hex(A.hatShade)), lineWidth: 8)
    if polishing && p > 0.15 && p < 0.7 {
        for i in 0..<4 {
            let sp = 0.45 + 0.55 * abs(sin(t * 7 + Double(i) * 1.7))
            hat.fill(ellipse(455 + CGFloat(cos(Double(i) * 1.9)) * 190, 171 + CGFloat(sin(Double(i) * 1.9)) * 90, 9, 9),
                       with: .color(.white.opacity(Double(sp))))
        }
    }
    // The long red tongue: only during the lick. Drawn after the hat so its tip can pass in front of the brim end.
    if licking {
        let root = pt(455, 500)
        var tip = root
        var ctrl = root
        var shown = true
        if s.aimSide != 0 {
            // visit lick: straight out sideways at mouth height, sagging 20 units in the middle
            let u: CGFloat = seg(p, 0.15, 0.55) * (1 - seg(p, 0.75, 1))
            tip = pt(455 + s.aimSide * (120 + 260 * u), 480 - 40 * u)
            ctrl = pt((root.x + tip.x) / 2, (root.y + tip.y) / 2 + 40)
        } else {
            // idle lick: out below the muzzle, up around the outside of the right cheek to the brim end, hold, and back
            let e: CGFloat = p < 0.5 ? seg(p, 0, 0.2) : 1 - seg(p, 0.85, 1)
            let q: CGFloat = p < 0.6 ? seg(p, 0.2, 0.45) : 1 - seg(p, 0.6, 0.85)
            if q <= 0 {
                tip = pt(455 + 105 * e, 520 + 40 * e)
            } else {
                let route: [CGPoint] = [pt(560, 560), pt(640, 520), pt(668, 400), pt(625, 241)]
                let f: CGFloat = q * 3
                let i = min(2, Int(f))
                let k: CGFloat = f - CGFloat(i)
                let x: CGFloat = route[i].x + (route[i + 1].x - route[i].x) * k
                let y: CGFloat = route[i].y + (route[i + 1].y - route[i].y) * k
                tip = pt(x, y)
            }
            ctrl = pt(tip.x + 90 * e, 540)
            shown = e > 0.02
        }
        if shown {
            func onCurve(_ u: CGFloat) -> CGPoint {
                let a: CGFloat = (1 - u) * (1 - u)
                let b: CGFloat = 2 * (1 - u) * u
                let c: CGFloat = u * u
                let x: CGFloat = a * root.x + b * ctrl.x + c * tip.x
                let y: CGFloat = a * root.y + b * ctrl.y + c * tip.y
                return pt(x, y)
            }
            var points: [CGPoint] = []
            for i in 0...60 { points.append(onCurve(CGFloat(i) / 60)) }
            // Filled variable-width shape (36 wide at the mouth, 48 near the round tip) as a union of discs,
            // so tight bends never fold over; the larger discs underneath form the 8-unit outline.
            var rim = Path()
            var meat = Path()
            for i in 0...60 {
                let c = points[i]
                let w: CGFloat = 18 + 6 * smooth01(CGFloat(i) / 48)
                rim.addPath(ellipse(c.x, c.y, w + 4, w + 4))
                meat.addPath(ellipse(c.x, c.y, w - 4, w - 4))
            }
            head.fill(rim, with: .color(hex(A.tongueShade)))
            fill(head, meat, A.tongueLight, A.tongue)
            // centre groove, stopping 20 units before the tip
            var total: CGFloat = 0
            for i in 1...60 { total += hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y) }
            var groove = Path()
            groove.move(to: root)
            var run: CGFloat = 0
            for i in 1...60 {
                run += hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y)
                if run > total - 20 { break }
                groove.addLine(to: points[i])
            }
            head.stroke(groove, with: .color(hex(A.tongueShade)), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
        }
        if s.aimSide == 0 && p >= 0.45 && p < 0.6 {
            // twinkling 4-point sparkle where the tip polishes the brim end
            let r: CGFloat = 14 * (0.7 + 0.3 * CGFloat(abs(sin(t * 14))))
            let k: CGFloat = r * 0.18
            let cx: CGFloat = 625, cy: CGFloat = 241
            var star = Path()
            star.move(to: pt(cx, cy - r))
            star.addQuadCurve(to: pt(cx + r, cy), control: pt(cx + k, cy - k))
            star.addQuadCurve(to: pt(cx, cy + r), control: pt(cx + k, cy + k))
            star.addQuadCurve(to: pt(cx - r, cy), control: pt(cx - k, cy + k))
            star.addQuadCurve(to: pt(cx, cy - r), control: pt(cx - k, cy - k))
            star.closeSubpath()
            head.fill(star, with: .color(.white))
        }
    }
    // Fingered hands last, on top of head and face (§5, §8)
    for (hand, kind) in hands { drawHand(hand, kind: kind, pal: .panter) }
}

// MARK: - Panter: el paleti ve çapa noktaları

extension HandPal {
    static let panter = HandPal(skin: (0xFFA6C8, 0xF07BA8), light: (0xFFC8DE, 0xFFA6C8), outline: 0xC94F7E, nail: 0xFFF6EC, tip: 0xFFF0F6)
}

extension CharFX {
    static let panter = CharFX(motes: [0xFF9BC4, 0xFF5FA0, 0xFFC9A8, 0xFFF0E8], accent: 0xFF6FA5, drool: [0xFF8FBE, 0xE8384F, 0xFFA6C8],
        dust: 0xE8A8C0, sigh: 0xFFD6E6, mouthY: 490, brain: pt(455, 171), brainX: 285...625, brainYs: 88...254, zY: 300,
        eyes: [pt(385, 350), pt(525, 350)], mouth: pt(455, 490), steamX: (315, 595), steamY: 330...390, top: 88, hand: .panter,
        hugRest: pt(628, 600), hugPivot: pt(605, 540), hugHand: pt(605, 690))
}
