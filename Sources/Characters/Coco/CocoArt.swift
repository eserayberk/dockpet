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

/// Coco yalnız "Coco" diyebilir: konuşmayı aynı uzunlukta Coco'lara çevirir, emojiyi ve son noktalamayı korur.
/// Ünlemli cümle heyecandır: "COCOO!". Aynı metin hep aynı sonucu verir (ipucu her karede yeniden yazılır).
func cocoSpeak(_ text: String) -> String {
    func isEmoji(_ c: Character) -> Bool { c.unicodeScalars.contains { $0.value >= 0x2190 && $0.properties.isEmoji } }
    let emoji = String(text.filter(isEmoji))
    let plain = String(text.filter { !isEmoji($0) && $0 != "\u{FE0F}" && $0 != "\u{200D}" }).trimmingCharacters(in: .whitespaces)
    let words = plain.split { !$0.isLetter && !$0.isNumber }.count
    var tail = String(plain.reversed().prefix { "!?.…".contains($0) }.reversed())
    let excited = tail.contains("!") || plain.contains("!")
    if excited && !tail.contains("!") { tail += "!" }
    var out: String
    if words == 0 {
        out = ""
    } else if excited {
        out = words >= 4 ? "COCO, COCOO" : "COCOO"
    } else {
        let n = min(words, 4)
        out = (["Coco"] + Array(repeating: "coco", count: n - 1)).joined(separator: " ")
        if n >= 3 { out = out.replacingOccurrences(of: "Coco coco", with: "Coco, Coco") }
        if tail.isEmpty { tail = "." }
    }
    return [out + tail, emoji].filter { !$0.isEmpty }.joined(separator: " ")
}

// MARK: - Coco

// Coco: palmiye kafalı, kocaman şaşkın gözlü, uzun palmiye-gövde boyunlu, mavi tüylü, telaşlı tropik kuş. Tıklanan obje yeşil yaprak tacıdır.
// Quirks: cocoCoconutBonk (4 s; %0-30 yukarı bakar, ceviz titrer, %22-30 ceviz taçtan fırlayıp düşer, %30 bonk,
// %30-70 şaşı gözler, %70-84 silkelenir, ceviz yere düşer, %84-100 yuvarlanır), cocoRuffle (3 s; %0-15 çömelir, %15-75 hızlı
// silkinme, yapraklar açılır ve uçuşur, %75-100 yapraklar sarkıp yerine oturur), cocoFlamingo (6 s; %0-18 sol bacak
// kalkıp katlanır, %20-80 kollar yana açık dengede, %76-90 az kalsın düşer, panik gözü, gaga 1,3; %90-100 ayak iner).
// Oranlar (SVG): taç 73-380 (göbek 455/300), gözler y 280, boyun 300-428 (görünen gövde 335-404), gaga 400-515, gövde 445-617, bacaklar 600-792.
enum CocoArt {
    // Palette (§4)
    static let blue: UInt32 = 0x19B8E6, blueLow: UInt32 = 0x0E8FC0, blueDeep: UInt32 = 0x0A6E9A
    static let bellyTop: UInt32 = 0xFFFFFF, bellyLow: UInt32 = 0xD2E2EC, bellyRim: UInt32 = 0x6E9CB4
    static let bark: UInt32 = 0xE2C49A, barkLow: UInt32 = 0xC9A574, ring: UInt32 = 0x9A7448, barkDeep: UInt32 = 0x6B4A26
    static let beak: UInt32 = 0xEE4136, beakLow: UInt32 = 0xC82A22, beakLine: UInt32 = 0x8E1A14
    static let legTop: UInt32 = 0xFFB23F, legLow: UInt32 = 0xE8901E, legLine: UInt32 = 0xB8650E
    static let frond: UInt32 = 0x12B05A, frondLow: UInt32 = 0x0A8A44, frondLine: UInt32 = 0x066232, brow: UInt32 = 0x044A25
    static let eyeRim: UInt32 = 0x8FA6B5, pupil: UInt32 = 0x1E2A33
    static let glow: UInt32 = 0x1FD3C6
    static let nut: UInt32 = 0x8B5A2B, nutLow: UInt32 = 0x5A3416, nutLine: UInt32 = 0x3E2410
    // Shapes (SVG units, feet centre 455/792). Paired parts are drawn on the right and mirrored around x = 455.
    static let body = svgPath("M455 445 Q570 450 580 545 Q584 615 455 617 Q326 615 330 545 Q340 450 455 445 Z")
    static let belly = ellipse(455, 565, 70, 44)
    // right leg (x 481-513, 32 wide) + three-toed foot pointing outwards; both feet: flat base x 298-612 = 314
    static let leg = svgPath("M481 600 L513 600 L515 758 Q562 756 610 774 Q624 784 612 792 L472 792 Q464 782 476 772 L481 760 Z")
    static let legs: Path = {
        var p = Path()
        p.addPath(CocoArt.leg)
        p.addPath(CocoArt.leg, transform: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 910, ty: 0))
        return p
    }()
    // palm-trunk neck: 40 wide at the top (y 300), 64 at the bottom (y 428, behind the beak)
    static let neck = svgPath("M435 300 L475 300 Q480 362 487 428 L423 428 Q430 362 435 300 Z")
    // upper beak: wavy top edge (4 soft waves), flat lower edge y 455 = top of the mouth opening; 51 thick at the centre
    static let beakTop = svgPath("M285 455 Q280 418 312 408 Q342 396 372 408 Q414 392 455 404 Q496 392 538 408 Q568 396 598 408 Q630 418 625 455 Z")
    static let mouthY: CGFloat = 455
    static let eyeY: CGFloat = 280, eyeDX: CGFloat = 52
    // Wing arm in arm space: origin at the shoulder, hanging down, feather tips around (0, armLength)
    static let armLength: CGFloat = 170
    static let arm = svgPath("M-36 -24 Q8 -46 38 -8 Q50 60 42 118 L48 152 L30 140 L26 176 L10 158 L0 182 L-12 158 L-26 168 L-28 132 Q-42 60 -36 -24 Z")
    /// Serrated palm frond: midrib is a quadratic curve b → tip (control c); 6 leaflet points and 5 notches per side
    static func frond(_ b: CGPoint, _ c: CGPoint, _ tip: CGPoint, _ w: CGFloat) -> Path {
        func q(_ u: CGFloat) -> CGPoint {
            let a: CGFloat = (1 - u) * (1 - u), m: CGFloat = 2 * (1 - u) * u, z: CGFloat = u * u
            let x: CGFloat = a * b.x + m * c.x + z * tip.x
            let y: CGFloat = a * b.y + m * c.y + z * tip.y
            return pt(x, y)
        }
        func nrm(_ u: CGFloat) -> CGPoint {
            let dx: CGFloat = 2 * (1 - u) * (c.x - b.x) + 2 * u * (tip.x - c.x)
            let dy: CGFloat = 2 * (1 - u) * (c.y - b.y) + 2 * u * (tip.y - c.y)
            let len: CGFloat = max(1, sqrt(dx * dx + dy * dy))
            return pt(-dy / len, dx / len)
        }
        let n = 12
        var sideA: [CGPoint] = [], sideB: [CGPoint] = []
        for i in 1..<n {
            let u = CGFloat(i) / CGFloat(n)
            let point = i % 2 == 1                               // odd: leaflet point (leaning to the tip), even: notch
            let uu: CGFloat = point ? min(1, u + 0.03) : u
            let prof: CGFloat = w * pow(sin(.pi * uu), 0.8) * (point ? 1 : 0.55)
            let o = q(uu), nv = nrm(uu)
            sideA.append(pt(o.x + nv.x * prof, o.y + nv.y * prof))
            sideB.append(pt(o.x - nv.x * prof, o.y - nv.y * prof))
        }
        var p = Path(); p.move(to: b)
        for v in sideA { p.addLine(to: v) }
        p.addLine(to: tip)
        for v in sideB.reversed() { p.addLine(to: v) }
        p.closeSubpath()
        return p
    }
    typealias FrondSpec = (b: CGPoint, c: CGPoint, tip: CGPoint, w: CGFloat)
    // Right half; 8 per side × 2 = 16 fronds from the hub (455, 300). Crown x 165-745 (580), y 73-380 (measured top 73).
    // The two lowest fronds start higher and swing out wide, so they droop to ~372 only outside x 385…525 (trunk stays free).
    static let backFronds: [FrondSpec] = [
        (pt(462, 296), pt(478, 170), pt(532, 92), 34),
        (pt(466, 298), pt(570, 130), pt(684, 118), 42),
        (pt(468, 302), pt(680, 160), pt(745, 262), 42),
        (pt(468, 304), pt(700, 240), pt(728, 372), 38)
    ]
    static let frontFronds: [FrondSpec] = [
        (pt(458, 298), pt(452, 170), pt(480, 84), 30),
        (pt(464, 300), pt(520, 150), pt(612, 102), 38),
        (pt(468, 304), pt(640, 150), pt(732, 196), 40),
        (pt(468, 306), pt(650, 250), pt(680, 372), 34)
    ]
    static let backPaths: [Path] = CocoArt.backFronds.map { CocoArt.frond($0.b, $0.c, $0.tip, $0.w) }
    static let frontPaths: [Path] = CocoArt.frontFronds.map { CocoArt.frond($0.b, $0.c, $0.tip, $0.w) }
    static let crown: Path = {
        var p = Path()
        let mirror = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 910, ty: 0)
        for l in CocoArt.backPaths + CocoArt.frontPaths {
            p.addPath(l); p.addPath(l, transform: mirror)
        }
        return p
    }()
    /// Clip for the crown (even-odd): everything except the trunk window x 385…525 below the eyes (y > 335)
    static let trunkWindow: Path = {
        var p = Path(CGRect(x: -400, y: -600, width: 1800, height: 1600))
        p.addRect(CGRect(x: 385, y: 335, width: 140, height: 240))
        return p
    }()
}

func drawCoco(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    typealias A = CocoArt
    let sleep = s.sleep, panic = s.airborne || s.dragging
    let breath = CGFloat(sin(t * (2.4 - Double(sleep)))) * (0.011 + sleep * 0.008)
    let step: CGFloat = s.walking ? sin(s.walkPhase) : 0
    let p = s.actP
    let bonkOn = s.act == .cocoCoconutBonk
    let ruffleOn = s.act == .cocoRuffle
    let flamOn = s.act == .cocoFlamingo
    // coconutBonk envelopes
    let lookUp: CGFloat = bonkOn ? smooth01(seg(p, 0, 0.08)) * (1 - seg(p, 0.28, 0.32)) : 0
    let hit: CGFloat = bonkOn ? max(0, 1 - abs(p - 0.31) / 0.06) : 0
    let cross: CGFloat = bonkOn ? seg(p, 0.30, 0.34) * (1 - seg(p, 0.66, 0.72)) : 0
    let shakeOff: CGFloat = bonkOn ? sin(.pi * seg(p, 0.70, 0.84)) : 0
    // ruffle envelopes
    let crouch: CGFloat = ruffleOn ? sin(.pi * seg(p, 0, 0.2)) : 0
    let shimmy: CGFloat = ruffleOn ? seg(p, 0.12, 0.2) * (1 - seg(p, 0.7, 0.78)) : 0
    let droop: CGFloat = ruffleOn ? sin(.pi * seg(p, 0.75, 1)) : 0
    // flamingo envelopes
    let lift: CGFloat = flamOn ? smooth01(seg(p, 0, 0.18)) * (1 - smooth01(seg(p, 0.9, 0.98))) : 0
    let balance: CGFloat = flamOn ? smooth01(seg(p, 0.15, 0.25)) * (1 - smooth01(seg(p, 0.88, 0.97))) : 0
    let almost: CGFloat = flamOn ? sin(.pi * seg(p, 0.76, 0.9)) : 0
    let worried: CGFloat = flamOn ? seg(p, 0.2, 0.3) * (1 - seg(p, 0.9, 0.97)) : 0
    let scared = panic || almost > 0.35

    // 1. Skeleton transform (§6)
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    let dip: CGFloat = crouch * 0.06 + hit * 0.05                       // ruffle crouch / coconut bonk, on top of s.squash
    g.scaleBy(x: 1 + s.squash * 0.9 - breath + dip * 0.9, y: 1 - s.squash + breath - dip)
    let shimmyTilt: CGFloat = shimmy * 8 * CGFloat(sin(t * 37.7))      // ~6 Hz bird shake
    let balanceTilt: CGFloat = balance * 3 * CGFloat(sin(t * 3.1)) + almost * 12
    g.rotate(s.tilt + s.spin + step * 4 + shimmyTilt + balanceTilt, around: pt(0, -50))
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)
    func fill(_ c: GraphicsContext, _ shape: Path, _ top: UInt32, _ bottom: UInt32) {
        c.fill(shape, with: grad(shape, [(0, top), (1, bottom)]))
    }
    func coconut(_ c: GraphicsContext, _ at: CGPoint, _ rot: CGFloat) {
        var n = c
        n.rotate(rot, around: at)
        let ball = ellipse(at.x, at.y, 42, 40)
        fill(n, ball, A.nut, A.nutLow)
        n.stroke(ball, with: .color(hex(A.nutLine)), lineWidth: 8)
        for d in [(-14.0, -8.0), (14.0, -8.0), (0.0, 12.0)] as [(CGFloat, CGFloat)] {
            n.fill(ellipse(at.x + d.0, at.y + d.1, 8, 9), with: .color(hex(A.nutLine)))
        }
        n.fill(ellipse(at.x - 18, at.y - 22, 10, 6, rot: -30), with: .color(.white.opacity(0.55)))
    }

    // 2. Glow (§4.4)
    if !s.noGlow {
        for (radius, alpha) in [(55.0, 0.46), (14.0, 0.28)] {
            var glow = g
            glow.addFilter(.blur(radius: radius)); glow.opacity = alpha
            for part in [A.body, A.legs, A.neck, A.crown, A.beakTop] { glow.fill(part, with: .color(hex(A.glow))) }
        }
    }
    // 3. Soft ground shadow (§4.7)
    if !s.airborne {
        g.fill(ellipse(455, 792, 166, 18), with: .radialGradient(Gradient(colors: [hex(A.blueDeep, 0.30), hex(A.blueDeep, 0)]),
                                                                  center: pt(455, 792), startRadius: 0, endRadius: 166))
    }
    // 4. Legs: each lifts on its own (walk, tapping/stomping right foot, rage both, panic kicks, flamingo tucks the left)
    for side in [-1, 1] as [CGFloat] {
        var leg = g
        let kick: CGFloat = panic ? CGFloat(sin(t * 10 + Double(side))) * 14 : 0
        let stamp: CGFloat = side > 0 && (s.tapping || s.stomping) ? max(0, sin(CGFloat(t) * 12)) * 20 : 0
        let stomp: CGFloat = s.rage * max(0, side * CGFloat(sin(t * 21))) * 22
        let tuck: CGFloat = side < 0 ? lift : 0
        leg.translateBy(x: 0, y: kick - max(0, step * side) * 24 - stamp - stomp - tuck * 60)
        leg.scale(side, 1, around: pt(455, 0))
        leg.rotate(-35 * tuck, around: pt(497, 605))                    // flamingo: the leg folds up and out from the hip
        fill(leg, A.leg, A.legTop, A.legLow)
        for toe in [line(528, 775, 566, 789), line(548, 768, 598, 782)] {
            leg.stroke(toe, with: .color(hex(A.legLine)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
    }
    // 5. Blue egg body, white belly with darker rim, dark-blue spots
    fill(g, A.body, A.blue, A.blueLow)
    fill(g, A.belly, A.bellyTop, A.bellyLow)
    g.stroke(A.belly, with: .color(hex(A.bellyRim)), lineWidth: 8)
    for side in [-1, 1] as [CGFloat] {
        g.fill(ellipse(455 + side * 95, 560, 14, 10, rot: side * 20), with: .color(hex(A.blueDeep)))
        g.fill(ellipse(455 + side * 72, 598, 11, 7, rot: side * 10), with: .color(hex(A.blueDeep)))
    }
    g.fill(ellipse(372, 540, 18, 11, rot: -30), with: .color(.white.opacity(0.6)))

    // 6. Wing arms. Angle from hanging down: 0 hangs, 90 horizontal, 180 up.
    var hands: [(GraphicsContext, PetGesture)] = []
    for side in [-1, 1] as [CGFloat] {
        let shoulder = pt(455 + side * 118, 478)
        var angle: CGFloat = 4 + step * side * 14 + CGFloat(sin(t * 2.3)) * 3
        var reach: CGFloat = 1
        let wave = s.waving && side > 0
        if panic { angle = s.grab == nil ? 66 + CGFloat(sin(t * 12 + Double(side))) * 20 : side * s.hangLimb }
        else if s.rage > 0.05 { angle = 158 + CGFloat(sin(t * 10 + Double(side))) * 9; reach = 1.15 }   // fists up (646, 297), trembling
        else if s.stomping && side > 0 { angle = 100 + CGFloat(sin(t * 15)) * 10 }
        else if wave { angle = 160; reach = 1.4 }                                           // palm (654, 254): eye height, beside the face
        else if s.posing { angle = 96 + CGFloat(sin(t * 3)) * 3; reach = 1.15 }
        else if s.stretching { angle = 100 + CGFloat(sin(t * 2.2)) * 14 }
        else {
            angle += s.yawn * 62
            angle += s.typing * (26 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
            angle -= sleep * 4
            angle += shimmy * (18 + 14 * CGFloat(sin(t * 37.7 + Double(side))))              // ruffle: wings flap
            let wobble: CGFloat = 90 + CGFloat(sin(t * 5 + Double(side))) * 14 + almost * 30
            angle += (wobble - angle) * balance                                               // flamingo: arms out sideways
        }
        let ge: CGFloat = !panic && s.gesture != nil && side == s.gestureSide ? gestureEnv(s.gestureP) : 0
        let hg = hugArm(s, side: side, panic: panic)
        let hp = hugPose(s, side: side)
        // all hand gestures (open, point, fist, nah, finger): 100° ×1,5 (L 255) → palm (824, 434), beak height, reaching out
        // sideways almost horizontally so high-five, poke and punch meet the partner
        angle += (100 - angle) * ge
        angle += (hp.deg - angle) * hg
        reach *= (1 + 0.5 * ge) * (1 + (hp.reach - 1) * hg)
        var arm = g
        arm.translateBy(x: shoulder.x, y: shoulder.y); arm.scaleBy(x: side, y: 1)
        arm.rotate(by: .degrees(Double(-angle)))
        var limb = arm
        limb.scaleBy(x: 1, y: reach)
        fill(limb, A.arm, A.blue, A.blueLow)
        for f in [line(-10, 100, -6, 148), line(14, 100, 20, 140)] {
            limb.stroke(f, with: .color(hex(A.blueDeep, 0.7)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
        limb.fill(ellipse(-6, 30, 9, 22, rot: -10), with: .color(.white.opacity(0.5)))
        let kind: PetGesture? = ge > 0.28 ? s.gesture : (wave || hg > 0.3 ? .open : (s.rage > 0.05 || (s.stomping && side > 0) ? .fist : nil))
        if let kind {
            var hand = arm
            hand.translateBy(x: 0, y: A.armLength * reach)
            hand.rotate(by: .degrees(Double(angle + (wave ? CGFloat(sin(t * 9)) * 14 : 0))))
            hand.scaleBy(x: 0.85, y: 0.85)
            hands.append((hand, kind))
        }
        // no gesture: the jagged feather tips are the hand
    }

    // 7. Head group: neck, frond crown, eyes, brows, beak (bounces with headDY, pivots at the beak)
    var head = g
    head.translateBy(x: 0, y: s.headDY + sleep * 17 + s.bored * 8 + hit * 20)
    let lag: CGFloat = s.grab == nil ? 0 : max(-24, min(24, (s.hangLimb - s.hang) * 0.5))
    var headRot: CGFloat = step * 3 + sleep * 7 + s.music * CGFloat(sin(t * 8)) * 6 + lag + CGFloat(sin(t)) * 1.4
    headRot += cross * CGFloat(sin(t * 7)) * 4 + shakeOff * CGFloat(sin(t * 24)) * 7
    head.rotate(headRot, around: pt(455, 470))
    let heat = angerTintAlpha(420, anger: s.anger, rage: s.rage)

    // Neck: palm trunk, bark streaks and three rings (visible between eyes 334 and beak 400)
    fill(head, A.neck, A.bark, A.barkLow)
    for (x, y0, y1) in [(446.0, 336.0, 398.0), (465.0, 338.0, 400.0)] as [(CGFloat, CGFloat, CGFloat)] {
        head.stroke(line(x, y0, x + 2, y1), with: .color(hex(A.ring, 0.45)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    }
    for y in [350, 372, 394] as [CGFloat] {
        let hw: CGFloat = 20 + (y - 300) * 0.192
        var r = Path(); r.move(to: pt(455 - hw, y - 4)); r.addQuadCurve(to: pt(455 + hw, y - 4), control: pt(455, y + 8))
        head.stroke(r, with: .color(hex(A.ring)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
    }
    head.fill(ellipse(443, 365, 5, 18), with: .color(.white.opacity(0.55)))
    head.fill(A.neck, with: .color(hex(0xFF423E, Double(heat))))

    // Clickable object: the frond crown, pivot at the hub (455, 300).
    // The crown is clipped (head space, even-odd) so no frond or strand ever covers the trunk window x 385…525 below y 335,
    // even when the fronds droop (sleep, ruffle) or the crown bounces down.
    var crownBase = head
    crownBase.clip(to: A.trunkWindow, style: FillStyle(eoFill: true))
    var brain = crownBase
    brain.translateBy(x: 0, y: s.brainDY + hit * 14)
    brain.rotate(s.brainTilt, around: pt(455, 300))
    if s.brainHover {
        brain.scale(1.05, 1.05, around: pt(455, 300))
        var halo = brain; halo.scale(1.08, 1.08, around: pt(455, 230)); halo.addFilter(.blur(radius: 12))
        halo.fill(A.crown, with: .color(hex(0xFFE36B, 0.9)))
    }
    for layer in 0..<2 {
        let specs = layer == 0 ? A.backFronds : A.frontFronds
        let paths = layer == 0 ? A.backPaths : A.frontPaths
        let top: UInt32 = layer == 0 ? A.frondLow : A.frond
        let low: UInt32 = layer == 0 ? A.frondLine : A.frondLow
        let ribColor: UInt32 = layer == 0 ? A.brow : A.frondLine
        for side in [-1, 1] as [CGFloat] {
            var half = brain
            half.scale(side, 1, around: pt(455, 0))
            for i in 0..<specs.count {
                let f = specs[i]
                let fi = Double(i + layer * 4) + (side > 0 ? 0.5 : 0)
                var flap: CGFloat = -shimmy * (16 + 10 * CGFloat(sin(t * 37.7 + fi))) + droop * 12 + sleep * 7
                flap += (scared ? -9 : 0) + CGFloat(sin(t * 1.7 + fi)) * 1.5
                var leaf = half
                leaf.rotate(flap, around: f.b)
                fill(leaf, paths[i], top, low)
                var rib = Path(); rib.move(to: f.b); rib.addQuadCurve(to: f.tip, control: f.c)
                leaf.stroke(rib, with: .color(hex(ribColor)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            }
            if layer == 1 {
                // a few short loose strands under the crown, all outside the trunk window (x ≥ 545 / mirrored ≤ 365)
                for (a, b) in [(pt(585, 330), pt(600, 366)), (pt(625, 318), pt(650, 350)), (pt(545, 342), pt(552, 376))] {
                    half.stroke(line(a.x, a.y, b.x, b.y), with: .color(hex(A.frondLine)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                }
                if side < 0 { half.fill(ellipse(545, 168, 22, 8, rot: -35), with: .color(.white.opacity(0.55))) }
            }
        }
    }
    if shimmy > 0.05 {                                                  // ruffle: a few leaves fly off
        for i in 0..<4 {
            let ph = CGFloat((t * 1.4 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1))
            let dir: CGFloat = i % 2 == 0 ? 1 : -1
            let lx: CGFloat = 455 + dir * (220 + 240 * ph)
            let ly: CGFloat = 200 - 110 * ph + 260 * ph * ph
            head.fill(ellipse(lx, ly, 26, 10, rot: dir * (30 + 300 * ph)), with: .color(hex(A.frond, Double(shimmy * (1 - ph)))))
        }
    }
    if bonkOn && p < 0.7 {                                              // coconut: nestled in the crown, pops up, lands back
        let jig: CGFloat = CGFloat(sin(t * 20)) * 4 * seg(p, 0.05, 0.22)
        let pop: CGFloat = 170 * sin(.pi * seg(p, 0.22, 0.30))
        coconut(brain, pt(455 + jig, 150 - pop), cross * CGFloat(sin(t * 7)) * 8)
    }

    // Eyes (§6): two touching white eyeballs in front of the lower crown
    let blink = min(1, abs(CGFloat(t.truncatingRemainder(dividingBy: 4.6)) - 0.08) / 0.08)
    let ey = A.eyeY
    for side in [-1, 1] as [CGFloat] {
        let x = 455 + side * A.eyeDX
        let ball = ellipse(x, ey, 52, 54)
        if s.eyesRest || sleep > 0.5 || s.posing {
            fill(head, ball, A.bark, A.barkLow)                         // closed: bark-coloured lid
            head.stroke(ball, with: .color(hex(A.ring)), lineWidth: 8)
            var lid = Path(); lid.move(to: pt(x - 32, ey)); lid.addQuadCurve(to: pt(x + 32, ey), control: pt(x, s.posing ? ey - 30 : ey + 26))
            head.stroke(lid, with: .color(hex(A.barkDeep)), style: StrokeStyle(lineWidth: 11, lineCap: .round))
        } else {
            var eye = head
            if scared { eye.scale(1.15, 1.15, around: pt(x, ey)) }
            fill(eye, ball, 0xFFFFFF, 0xE6EEF3)
            eye.fill(ball, with: .color(hex(0xFF423E, Double(heat * 0.35))))
            let px: CGFloat = x + s.look.x * 12 * (1 - cross) - side * 15 * cross
            let py: CGFloat = ey + 4 + s.look.y * 12 - lookUp * 18
            let pr: CGFloat = scared ? 0.82 : 1
            eye.fill(ellipse(px, py, 21 * pr, 23 * pr), with: .color(hex(A.pupil)))
            eye.fill(ellipse(px - 7, py - 8, 6, 7), with: .color(.white))
            let open: CGFloat = scared ? 1 : max(0.06, blink * (1 - max(s.squint, s.yawn) * 0.87 - s.bored * 0.5))
            let cover: CGFloat = 1 - open
            if cover > 0.02 {
                var lidCtx = eye
                lidCtx.clip(to: ball)
                let edge: CGFloat = ey - 54 + 108 * cover
                fill(lidCtx, Path(CGRect(x: x - 60, y: ey - 58, width: 120, height: edge - (ey - 58))), A.bark, A.barkLow)
                lidCtx.stroke(line(x - 60, edge, x + 60, edge), with: .color(hex(A.ring)), lineWidth: 9)
            }
            eye.stroke(ball, with: .color(hex(A.eyeRim)), lineWidth: 8)
        }
        // Brow + lash-like frond strands just above the eye (y ~214): drop and frown with anger, jump in panic, worried tilt
        var brow = head
        brow.translateBy(x: 0, y: s.anger * 16 - (scared ? 14 : 0))
        brow.rotate(-side * s.anger * 16 + side * worried * 14, around: pt(x, 212))
        var b = Path(); b.move(to: pt(x - 36, 218)); b.addQuadCurve(to: pt(x + 36, 218), control: pt(x, 203))
        brow.stroke(b, with: .color(hex(A.brow)), style: StrokeStyle(lineWidth: 13, lineCap: .round))
        for k in [-1, 0, 1] as [CGFloat] {
            brow.stroke(line(x + k * 22, 210, x + k * 30 + side * 8, 186), with: .color(hex(A.brow)),
                        style: StrokeStyle(lineWidth: 9, lineCap: .round))
        }
    }

    // Beak = mouth (§6): flat opening edge y 455, lower beak hinges down. 0.4 → gap 14, 1 → 24, 1.3 → 86 (scream)
    let extra: CGFloat = max(1.3 * almost, 1.3 * s.yawn, scared ? 1.15 : 0, 1.25 * s.rage, 1.15 * shakeOff)
    let m: CGFloat = max(s.mouth, extra)
    let gap: CGFloat = 14 + 10 * seg(m, 0.4, 1) + 62 * seg(m, 1, 1.3)
    let y0: CGFloat = A.mouthY
    let jaw: CGFloat = y0 + gap
    var cav = Path(); cav.move(to: pt(300, y0 - 4)); cav.addLine(to: pt(610, y0 - 4))
    cav.addQuadCurve(to: pt(455, jaw + 36), control: pt(610, jaw + 36))
    cav.addQuadCurve(to: pt(300, y0 - 4), control: pt(300, jaw + 36))
    cav.closeSubpath()
    fill(head, cav, 0x6A1510, 0x3E0B08)
    if gap > 22 {
        let tr: CGFloat = min(28, (gap - 14) * 0.3 + 6)
        head.fill(ellipse(455, jaw - tr * 0.4, 70, tr), with: .color(hex(0xFF7A8A)))
    }
    var lower = Path(); lower.move(to: pt(310, jaw)); lower.addLine(to: pt(600, jaw))
    lower.addQuadCurve(to: pt(455, jaw + 36), control: pt(592, jaw + 32))
    lower.addQuadCurve(to: pt(310, jaw), control: pt(318, jaw + 32))
    lower.closeSubpath()
    fill(head, lower, 0xE23A30, 0xB02219)
    head.stroke(lower, with: .color(hex(A.beakLine)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    fill(head, A.beakTop, A.beak, A.beakLow)
    var zig = Path(); zig.move(to: pt(290, 452))
    var zx: CGFloat = 290
    var down = true
    while zx < 620 { zx = min(620, zx + 22); zig.addLine(to: pt(zx, down ? 460 : 448)); down.toggle() }
    head.stroke(zig, with: .color(hex(A.beakLine)), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
    for dx in [-30, 30] as [CGFloat] { head.fill(ellipse(455 + dx, 426, 11, 7), with: .color(hex(A.beakLine))) }
    head.fill(ellipse(340, 425, 24, 8, rot: -12), with: .color(.white.opacity(0.55)))
    drawAngerVein(head, at: pt(590, 245), t: t, anger: s.anger)

    // Coconut falling and rolling away (quirk 1, 70-100 %); right edge at the end 900 + 42 = 942
    if bonkOn && p >= 0.7 {
        let u = seg(p, 0.70, 0.84), v = seg(p, 0.84, 1)
        let cx: CGFloat = v > 0 ? 630 + 270 * v : 455 + 175 * u
        let cy: CGFloat = v > 0 ? 752 : 150 + 602 * u * u
        coconut(g, pt(cx, cy), 400 * u + 500 * v)
    }

    // 8. Fingered hands last (§5, §8)
    for (hand, kind) in hands { drawHand(hand, kind: kind, pal: .coco) }
}

// MARK: - Coco: el paleti ve çapa noktaları

extension HandPal {
    static let coco = HandPal(skin: (0x3FCBF2, 0x139CCB), light: (0x8BE3FA, 0x3FCBF2), outline: 0x0A6E9A, nail: 0xFFB23F, tip: 0xD8F6FF)
}

extension CharFX {
    static let coco = CharFX(motes: [0x19B8E6, 0x12B05A, 0xFFB23F, 0xEE4136], accent: 0x1FD3C6, drool: [0xBDEBFA, 0x7FD3EF],
        dust: 0xC9A574, sigh: 0xD8F3FB, mouthY: 470, brain: pt(455, 160), brainX: 200...710,
        brainYs: 90...225, zY: 200, eyes: [pt(403, 280), pt(507, 280)], mouth: pt(455, 470), steamX: (340, 570), steamY: 250...300, top: 73, hand: .coco,
        hugRest: pt(640, 575), hugPivot: pt(573, 478), hugHand: pt(573, 648), faceW: 220, faceH: 130)
}
