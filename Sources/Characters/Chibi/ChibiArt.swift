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

// MARK: - Cute Chibi

enum ChibiInk {
    static let silver: UInt32 = 0xE5E4EE, shadow: UInt32 = 0xA4A5C0, edge: UInt32 = 0x797995
    static let navy: UInt32 = 0x536B99, hem: UInt32 = 0x2F426C, pleat: UInt32 = 0x26335B
    static let cream: UInt32 = 0xFFF0DB, peach: UInt32 = 0xF7CDB3, blush: UInt32 = 0xF59499
    static let glow: UInt32 = 0x7550ED, lash: UInt32 = 0x362646
}

let chibiTapBeats = [0.94, 1.23, 1.52]

func chibiTapLift(_ at: Double, top: CGFloat) -> CGFloat {
    let jump = smooth01(seg(at, 0.36, 0.86)) * (1 - smooth01(seg(at, 1.57, 2.04)))
    return jump * (560 - top) * kScale * gSize
}

func chibiTapWrist(_ at: Double, crown: CGPoint, x: CGFloat, floor: CGFloat) -> CGPoint {
    let nearest = chibiTapBeats.map { abs(at - $0) }.min() ?? 0
    let windup = smooth01(min(1, nearest / 0.145)) * 118
    return pt(455 + (crown.x - x) / (kScale * gSize),
              792 - (crown.y - floor - kFootPad) / (kScale * gSize) - windup)
}

enum ChibiShapes {
    // Ense ve şakaklardaki iki uzun tutam kafayla hareket eder. Öndeki gümüş perçem ayrı yaylanır.
    static let bob = svgPath("M455 94 C290 90 223 196 228 358 C229 477 187 550 243 602 Q270 625 309 615 Q277 589 282 550 Q312 612 356 609 Q338 585 344 555 L566 555 Q572 585 554 609 Q598 612 628 550 Q633 589 601 615 Q640 625 667 602 C723 550 681 477 682 358 C687 196 620 90 455 94 Z")
    static let face = svgPath("M455 200 C327 200 271 281 276 399 C278 512 323 553 455 555 C587 553 632 512 634 399 C639 281 583 200 455 200 Z")
    static let lock = svgPath("M280 226 C234 279 230 363 242 468 Q250 578 355 599 Q294 554 292 461 Q282 387 313 293 Z")
    static let fringe = svgPath("M242 346 C221 212 315 94 455 94 C599 91 691 209 668 357 Q654 324 624 285 Q633 342 608 378 Q598 311 544 245 Q560 324 508 384 Q524 317 504 290 Q501 355 475 382 Q465 396 481 420 Q396 382 382 297 Q375 340 394 376 Q342 348 352 250 Q310 300 300 372 Q279 345 286 302 Q256 329 246 384 Z")
    static let parting = svgPath("M407 114 Q368 131 347 178 M476 114 Q521 118 548 153")
    static let shine = svgPath("M263 234 Q270 212 288 192 Q409 244 584 194 Q617 184 638 174 Q649 186 656 204 Q486 284 288 231 L278 243 Z")
    static let dress = svgPath("M374 538 Q455 521 536 538 C561 561 569 628 593 691 Q608 720 576 731 Q543 744 518 735 Q457 750 392 735 Q361 744 334 731 Q302 720 317 691 C342 635 349 561 374 538 Z")
    static let panel = svgPath("M440 605 L470 605 Q490 685 517 735 Q455 751 393 735 Z")
    static let collar = svgPath("M370 547 Q455 577 540 547 Q528 589 455 617 Q382 589 370 547 Z")
    static let trim = svgPath("M382 552 Q393 584 455 604 Q517 584 528 552")
    static let ribbon = svgPath("M455 617 C440 619 420 642 421 657 C422 674 446 668 448 647 L455 617 C467 626 486 644 484 657 C481 674 462 666 462 646 Z M455 619 Q449 668 456 696")
    static let shoe = svgPath("M-61 0 Q-67 -7 -60 -29 Q-54 -44 -28 -45 L29 -45 Q58 -43 62 -24 Q67 -6 59 0 Z")
}

func drawChibi(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let panic = s.dragging || s.airborne, sl = s.sleep
    let breath = sin(t * 2.4) * 0.016 * (1 - sl) + sin(t * 1.15) * 0.022 * sl
    var tilt = s.tilt + s.spin
    if s.dragging { tilt += sin(t * 5) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 4 }
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + 0.9 * s.squash - breath, y: 1 - s.squash + breath)
    g.rotate(tilt, around: pt(0, -50))
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)

    // Kurdele (3,2 sn): %20–62 iki el düğümü toplar, kurdele sallanarak yerine oturur.
    // Selam (3,6 sn): %15–74 eller önünde birleşir, kafa eğilir ve kalkar.
    // Yıldız (4 sn): %20–70 sağ manşet rozeti ovalar, son üçte birde rozet ışıldar.
    let p = s.actP
    let motion = smooth01(seg(p, 0.06, 0.28)) * (1 - smooth01(seg(p, 0.72, 0.98)))
    let ribbon = s.act == .ribbonTidy ? motion : 0
    let bow = s.act == .shyBow ? motion : 0
    let polish = s.act == .starPolish ? motion : 0
    var head = airaHead(g, t: t, s: s)
    head.translateBy(x: 0, y: bow * 30)
    head.rotate(bow * 11, around: pt(455, 554))
    func paint(_ ctx: GraphicsContext, _ path: Path, _ hi: UInt32, _ lo: UInt32, edge: UInt32? = nil) {
        ctx.fill(path, with: grad(path, [(0, hi), (1, lo)], from: pt(0.25, 0), to: pt(0.65, 1)))
        if let edge { ctx.stroke(path, with: .color(hex(edge)), style: StrokeStyle(lineWidth: 8, lineJoin: .round)) }
    }
    for (blur, alpha) in [(55.0, 0.53), (14.0, 0.30)] where !s.noGlow {
        var aura = head
        aura.addFilter(.blur(radius: blur))
        aura.opacity = alpha
        aura.fill(ChibiShapes.bob, with: .color(hex(mixHex(ChibiInk.glow, 0xFC483E, s.anger))))
    }
    if !s.airborne {
        g.fill(ellipse(455, 786, 168, 20), with: .radialGradient(Gradient(colors: [hex(ChibiInk.pleat, 0.3), hex(ChibiInk.pleat, 0)]),
                                                                 center: pt(455, 786), startRadius: 0, endRadius: 168))
    }
    paint(head, ChibiShapes.bob, ChibiInk.silver, ChibiInk.edge, edge: ChibiInk.edge)
    for side in [-1.0, 1.0] as [CGFloat] {
        var lift: CGFloat = 0
        if s.walking { lift = max(0, side * sin(s.walkPhase)) * 30 }
        if s.stomping && side > 0 { lift = max(0, sin(t * 18)) * 30 }
        if s.rage > 0 { lift = max(0, side * sin(t * 21)) * 30 }
        if panic { lift = 8 + 7 * sin(t * 10 + side * 2) }
        var foot = g
        foot.translateBy(x: 455 + side * 67, y: 792 - lift)
        let sock = Path(roundedRect: CGRect(x: -38, y: -84, width: 76, height: 61), cornerRadius: 18)
        paint(foot, sock, 0xFFFAEE, 0xDADAEA, edge: ChibiInk.edge)
        paint(foot, ChibiShapes.shoe, 0xCBD4E5, 0x899CB9, edge: 0x607694)
        foot.fill(ellipse(-19, -16, 21, 9), with: .color(.white.opacity(0.72)))
    }
    paint(g, ChibiShapes.dress, ChibiInk.navy, ChibiInk.hem)
    paint(g, ChibiShapes.panel, ChibiInk.hem, ChibiInk.pleat)
    paint(g, ChibiShapes.collar, ChibiInk.hem, ChibiInk.pleat)
    g.stroke(ChibiShapes.trim, with: .color(hex(0xF3F0E7)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
    var knot = g
    knot.rotate(ribbon * sin(p * 26) * 12, around: pt(455, 617))
    knot.stroke(ChibiShapes.ribbon, with: .color(hex(0xFFF3DB)), style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
    let badge = sparkle(pt(525, 622), 21 + polish * 9, rot: .pi / 5)
    paint(g, badge, 0xFFFDEF, 0xF0E0C3)

    var hands: [(GraphicsContext, PetGesture)] = []
    for side in [-1.0, 1.0] as [CGFloat] {
        let sh = pt(455 + side * 99, 581)
        let hg = hugArm(s, side: side, panic: panic), hp = hugPose(s, side: side)
        let ge = !panic && s.gestureSide == side && s.gesture != nil ? gestureEnv(s.gestureP) : 0
        let wave = !panic && s.waving && side > 0
        let fist = !panic && (s.rage > 0.05 || (s.stomping && side > 0))
        var deg = sin(t * 2.4) * 3 * (1 - sl) - sl * 7
        if panic { deg = s.grab == nil ? 72 + sin(t * 14 + side) * 21 : s.hangLimb * side + sin(t * 14 + side) * 8 }
        else if fist { deg = 128 + sin(t * 24 + side) * 12 }
        else if wave { deg = 122 + sin(t * 9) * 10 }
        else if s.posing { deg = 104 }
        else if s.stretching { deg = 84 + sin(t * 2.2) * 25 }
        else if s.yawn > 0 { deg += 66 * s.yawn }
        else if s.typing > 0 { deg += (20 + sin(t * 17 + side * 1.57) * 19) * s.typing }
        else if s.walking { deg += side * sin(s.walkPhase) * 14 }
        deg += (105 + 6 * gesturePump(s.gestureP) - deg) * ge
        deg += (hp.deg - deg) * hg
        let reach = (wave || fist || s.posing || s.stretching ? 1.5 : 1 + ge * 0.48) * (1 - hg) + hp.reach * hg
        let rad = deg * .pi / 180
        var wrist = pt(sh.x + side * (47 * cos(rad) + 142 * sin(rad)) * reach,
                       sh.y + (142 * cos(rad) - 47 * sin(rad)) * reach)
        let tuck = max(ribbon, bow, side > 0 ? polish : 0)
        wrist.x += (455 + side * (polish > 0 ? 67 : 25) - wrist.x) * tuck
        wrist.y += (polish > 0 ? 624 + sin(p * 53) * 14 - wrist.y : 640 + bow * 48 - wrist.y) * tuck
        if ge > 0, s.gesture == .open, let y = s.highFivePalmY {
            wrist.x += (455 + side * 306 - wrist.x) * ge
            wrist.y += (y - wrist.y) * ge
        }
        let tapping = side == s.gestureSide ? s.chibiTapTarget : nil
        if let tapping { wrist = tapping }
        var sleeve = g
        sleeve.translateBy(x: sh.x, y: sh.y)
        sleeve.rotate(by: .radians(atan2(wrist.y - sh.y, wrist.x - sh.x) - .pi / 2))
        let len = hypot(wrist.x - sh.x, wrist.y - sh.y)
        let coat = Path(roundedRect: CGRect(x: -33, y: -22, width: 66, height: len + 15), cornerRadius: 29)
        paint(sleeve, coat, ChibiInk.navy, ChibiInk.hem)
        let cuff = Path(roundedRect: CGRect(x: -32, y: len - 24, width: 64, height: 22), cornerRadius: 10)
        paint(sleeve, cuff, 0xFCF7EA, 0xD0D4E3, edge: 0x838DA9)
        let kind: PetGesture = tapping != nil ? .open : (ge > 0.3 ? s.gesture ?? .open : (fist ? .fist : .open))
        let active = ge > 0.3 || hg > 0.3 || wave || fist || tapping != nil || s.posing || s.stretching || s.yawn > 0.5
        var hand = g
        hand.translateBy(x: wrist.x, y: wrist.y)
        hand.rotate(by: .degrees(tapping != nil ? 80 * side : (active ? (wave ? sin(t * 9) * 14 : 0) : 175 * side)))
        let scale: CGFloat = active ? (hg > 0.3 ? 0.70 : 0.84) : 0.38
        hand.scaleBy(x: side * scale, y: scale)
        // Asılıyken kol kafanın arkasına girer; el de orada kalsın, yüzün üstünde yüzmesin.
        if panic && s.grab != nil { drawHand(hand, kind: kind, pal: .chibi) } else { hands.append((hand, kind)) }
    }

    paint(head, ChibiShapes.face, ChibiInk.cream, ChibiInk.peach, edge: 0xCD9C91)
    if s.anger > 0 {
        head.fill(ChibiShapes.face, with: .linearGradient(Gradient(colors: [hex(0xFF3938, angerTintAlpha(220, anger: s.anger, rage: s.rage)),
            hex(0xFF3938, angerTintAlpha(542, anger: s.anger, rage: s.rage))]), startPoint: pt(455, 220), endPoint: pt(455, 542)))
    }
    for side in [-1.0, 1.0] as [CGFloat] {
        let c = pt(455 + side * 116, 477)
        head.fill(ellipse(c.x, c.y, 39, 16), with: .radialGradient(Gradient(colors: [hex(ChibiInk.blush, 0.85), hex(ChibiInk.blush, 0)]), center: c, startRadius: 3, endRadius: 39))
    }
    var eyes = head
    eyes.translateBy(x: 0, y: -11)
    drawAnimeEyes(eyes, t: t, s: s, panic: panic, lash: ChibiInk.lash, lidColor: ChibiInk.peach, iris: (0x252753, 0x5751A4, 0xC8ABE5))
    head.fill(ellipse(455, 472, 5, 6), with: .color(hex(0xBF8F7F)))
    let opening = smooth01(seg(s.mouth, 1.02, 1.3))
    // Üst kenar düz, çene oradan açılır. 0,4'te 17, 1'de 22, 1,3'te 61 birim yükseklik.
    let w = 26 - opening * 5, h = 14 + 8 * min(1, s.mouth) + opening * 39
    var mouth = Path()
    mouth.move(to: pt(455 - w, 499))
    mouth.addLine(to: pt(455 + w, 499))
    mouth.addCurve(to: pt(455, 499 + h), control1: pt(455 + w, 504 + h), control2: pt(466, 497 + h))
    mouth.addCurve(to: pt(455 - w, 499), control1: pt(443, 497 + h), control2: pt(455 - w, 504 + h))
    mouth.closeSubpath()
    var lips = head
    lips.fill(mouth, with: .color(hex(0x83455E)))
    if opening > 0.25 {
        lips.clip(to: mouth)
        lips.fill(ellipse(455, 502 + h, 16, h * 0.25), with: .color(hex(0xEC99A3)))
    }
    for side in [-1.0, 1.0] as [CGFloat] {
        var temple = head
        temple.scale(-side, 1, around: pt(455, 400))
        paint(temple, ChibiShapes.lock, ChibiInk.silver, ChibiInk.shadow, edge: ChibiInk.edge)
        if s.anger > 0.1 {
            head.stroke(line(455 + side * 53, 382 + s.anger * 20, 455 + side * 122, 378 - s.anger * 8), with: .color(hex(ChibiInk.lash)), style: StrokeStyle(lineWidth: 13, lineCap: .round))
        }
        if s.chibiTapTarget != nil {
            let y = 463 + 37 * (0.5 + 0.5 * sin(t * 15 + side))
            paint(head, ellipse(455 + side * 117, y, 13, 24), 0xC9FBFF, 0x57BFE8, edge: 0x499CBF)
        }
    }
    var fringe = head
    fringe.translateBy(x: 0, y: s.brainDY)
    fringe.rotate(s.brainTilt, around: pt(455, 228))
    if s.brainHover { fringe.scale(1.04, 1.04, around: pt(455, 228)) }
    paint(fringe, ChibiShapes.fringe, 0xEFEDF3, 0xBCBDD1, edge: s.brainHover ? 0x9575F8 : ChibiInk.edge)
    fringe.stroke(ChibiShapes.parting, with: .color(hex(0xA9A9BF, 0.74)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    fringe.fill(ChibiShapes.shine, with: .color(.white.opacity(0.57)))
    fringe.fill(ellipse(331, 162, 31, 10, rot: -31), with: .color(.white.opacity(0.67)))
    if s.anger > 0.2 { drawAngerVein(fringe, at: pt(590, 245), t: t, anger: s.anger) }
    for (hand, kind) in hands { drawHand(hand, kind: kind, pal: .chibi) }
}

// MARK: - Cute Chibi: el paleti ve çapa noktaları

extension HandPal {
    static let chibi = HandPal(skin: (0xFFE9D2, 0xE9B198), light: (0xFFF2DD, 0xFFDBC3), outline: 0xC68277, nail: 0xF7C0BF, tip: 0xFFE1DC)
}

extension CharFX {
    static let chibi = CharFX(motes: [0xCBC8FA, 0x8664ED, 0xFA84AD], accent: 0x8967EE, drool: [0x9ADDF7, 0xAAC8EE],
        dust: 0x9FA4C4, sigh: 0xCEDCF9, mouthY: 503, brain: pt(455, 205), brainX: 320...590, brainYs: 148...255, zY: 140,
        eyes: [pt(365, 421), pt(545, 421)], mouth: pt(455, 503), steamX: (230, 680), steamY: 308...356, top: 94, hand: .chibi,
        hugRest: pt(591, 606), hugPivot: pt(554, 581), hugHand: pt(601, 723))
}
