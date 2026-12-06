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

// MARK: - Eduardo
// Boynuzlarını parlatır (3,4 sn; ortada avuç boynuza değer), burnunu çeker
// (2,8 sn; iki küçük koklama), sonra ürküp kuyruğunu toplayabilir (3,2 sn).
enum EduardoArt {
    static let fur: UInt32 = 0x825584, shadow: UInt32 = 0x593758, plum: UInt32 = 0x362238
    static let rose: UInt32 = 0xEAB5D7, blush: UInt32 = 0xCC90BB
    static let ivory: UInt32 = 0xF5F5CC, hornShade: UInt32 = 0xCCCA96
    static let body = svgPath("M230 517 Q220 389 333 331 Q454 272 574 327 Q709 380 686 535 L626 706 Q452 750 284 699 Z")
    static let hood = svgPath("M209 445 Q234 333 379 304 Q455 287 536 306 Q670 329 706 447 L650 489 Q648 586 564 600 L350 608 Q266 593 254 507 Z")
    static let mask = ellipse(455, 465, 175, 133)
    // Şekiller orta eksenin sağında tanımlıdır, sol parçalar aynı eklemden aynalanır.
    static let horn = svgPath("M510 331 Q579 293 640 227 Q604 170 494 88 Q637 141 745 225 Q720 291 632 367 Z")
    static let ridge = svgPath("M634 217 Q683 240 737 236 Q714 250 648 241 Z")
    static let arm = svgPath("M-44 -6 Q-12 -67 39 -25 Q101 22 111 123 Q114 176 83 213 L69 207 L56 233 L38 209 L23 226 Q-4 177 -7 120 Q-19 54 -44 -6 Z")
    static let hoof = svgPath("M23 196 Q56 199 85 184 L79 211 L63 239 L52 220 L38 242 Z")
    static let leg = svgPath("M462 700 Q532 681 589 706 Q635 735 601 775 L617 792 L481 792 Q480 762 455 759 Z")
    static let tail = svgPath("M565 660 Q621 697 649 742 L704 755 L692 733 L751 779 L683 776 L694 763 L637 754 Q609 715 563 685 Z")
    // Üst sıra tek parçadır: uzun dış köpekdişleri ve ortada daha uzun olan üç kesici.
    static let teeth = svgPath("M293 455 C337 484 400 512 461 512 C522 512 579 489 619 457 C646 512 625 577 570 650 L556 514 L539 556 L510 514 L470 568 L428 514 L388 554 L356 503 L340 650 C298 592 262 526 293 455 Z")
    static let chin = svgPath("M300 466 Q455 514 615 468 L575 583 Q526 629 463 629 Q392 629 335 583 Z")
    static let mouth = svgPath("M348 512 L557 512 Q568 607 460 621 Q352 611 348 512 Z")
    static let tuft = svgPath("M38 54 Q59 82 47 112 Q49 89 38 77 Z")
    static let brow = svgPath("M253 397 Q326 312 455 322 Q589 309 657 399 Q561 359 458 358 Q348 352 253 397 Z")
    static let skull = svgPath("M409 669 C411 613 499 611 502 669 Q505 690 478 698 L473 721 L462 708 L456 724 L448 708 L440 722 L433 698 Q406 692 409 669 Z")
}

func drawEduardo(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    typealias E = EduardoArt
    let sleep = s.sleep, panic = s.airborne || s.dragging
    let breath = CGFloat(sin(t * (2.4 - Double(sleep)))) * (0.011 + sleep * 0.008)
    let step = s.walking ? sin(s.walkPhase) : 0
    let p = s.actP
    let polish = s.act == .hornPolish ? sin(.pi * seg(p, 0.07, 0.94)) : 0
    let sniff = s.act == .snuffle ? pow(sin(.pi * 2 * seg(p, 0.18, 0.82)), 2) : 0
    let tuck = s.act == .tailTuck ? sin(.pi * seg(p, 0.14, 0.94)) : 0
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + s.squash * 0.9 - breath, y: 1 - s.squash + breath)
    g.rotate(s.tilt + s.spin + step * 4, around: pt(0, -50))
    g.translateBy(x: 0, y: -abs(step) * 2.5)
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -455, y: -792)
    func fill(_ c: GraphicsContext, _ shape: Path, _ top: UInt32, _ bottom: UInt32) {
        c.fill(shape, with: grad(shape, [(0, top), (1, bottom)]))
    }
    if !s.airborne {
        g.fill(ellipse(455, 792, 168, 17), with: .radialGradient(Gradient(colors: [hex(E.plum, 0.30), hex(E.plum, 0)]), center: pt(455, 792), startRadius: 0, endRadius: 168))
    }
    var head = g
    head.translateBy(x: 0, y: s.headDY + sleep * 17 + s.bored * 8 + tuck * 13 - sniff * 10)
    let lag = s.grab == nil ? 0 : max(-24, min(24, (s.hangLimb - s.hang) * 0.5))
    head.rotate(step * 3 + sleep * 7 + s.music * CGFloat(sin(t * 8)) * 6 + lag + CGFloat(sin(t)) * 1.4, around: pt(455, 567))
    var horns = head
    horns.translateBy(x: 0, y: s.brainDY)
    horns.rotate(s.brainTilt + polish * 5, around: pt(455, 340))
    if s.brainHover { horns.scale(1.045, 1.045, around: pt(455, 340)) }
    if !s.noGlow {
        for (radius, alpha) in [(55.0, 0.46), (14.0, 0.28)] {
            var glow = g
            glow.addFilter(.blur(radius: radius)); glow.opacity = alpha
            glow.fill(E.body, with: .color(hex(0xC45CEF)))
        }
    }
    var tail = g
    tail.rotate(-tuck * 63 + CGFloat(sin(t * 3)) * 5, around: pt(568, 668))
    fill(tail, E.tail, E.fur, E.plum)
    for side in [-1, 1] as [CGFloat] {
        var leg = g
        let kick = panic ? CGFloat(sin(t * 10 + Double(side))) * 14 : 0
        let stamp = side > 0 && (s.tapping || s.stomping) ? max(0, sin(CGFloat(t) * 12)) * 20 : 0
        let stomp = s.rage * max(0, side * CGFloat(sin(t * 21))) * 22
        leg.translateBy(x: 455, y: kick - max(0, step * side) * 24 - stamp - stomp)
        leg.scaleBy(x: side, y: 1); leg.translateBy(x: -455, y: 0)
        fill(leg, E.leg, 0xB5AAB8, 0x8F8396)
        var horn = horns
        horn.scale(side, 1, around: pt(455, 0))
        if s.brainHover {
            var gl = horn; gl.addFilter(.blur(radius: 14)); gl.fill(E.horn, with: .color(hex(0xE6C344, 0.75)))
        }
        fill(horn, E.horn, E.ivory, E.hornShade)
        var bands = horn
        bands.clip(to: E.horn)
        bands.fill(E.ridge, with: .color(hex(0xABAE82, 0.66)))
        bands.translateBy(x: -45, y: 65)
        bands.fill(E.ridge, with: .color(hex(0xABAE82, 0.55)))
        horn.stroke(E.horn, with: .color(hex(0xA3A06C)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))   // açık boynuz açık zeminde kaybolmasın; yuvarlak birleşim: sivri uçta taşmasın
    }
    fill(g, E.body, E.fur, E.shadow)
    var belt = g
    belt.clip(to: E.body)
    fill(belt, Path(CGRect(x: 235, y: 650, width: 440, height: 70)), E.plum, 0x2B2034)
    for dx in [-111,-71,71,111] { fill(belt, ellipse(455 + CGFloat(dx), 677, 11, 11), 0xC8BCCC, 0x958799) }
    fill(g, E.skull, 0xFFFBF1, 0xDDD5D6)
    for x in [437,475] as [CGFloat] { g.fill(ellipse(x, 669, 11, 15, rot: x < 455 ? -24 : 24), with: .color(hex(E.plum))) }
    fill(head, E.hood, E.fur, E.shadow)
    fill(head, E.mask, E.rose, E.blush)
    let heat = angerTintAlpha(550, anger: s.anger, rage: s.rage)
    head.fill(E.mask, with: .color(hex(0xFF423E, Double(heat))))
    fill(head, E.chin, E.rose, E.blush)
    head.fill(E.chin, with: .color(hex(0xFF423E, Double(heat))))
    // Ortak ağız sinyalinde 1 dinlenme pozudur. Dişler sabit, yalnız ağız boşluğu açılır.
    let expression = seg(s.mouth, 1.01, 1.30)
    let startled = panic ? CGFloat(0.8) : tuck * 0.65
    let opening = max(expression, startled, s.yawn, s.rage, 0.75 * smooth01(seg(s.anger, 0.24, 0.85)))
    if opening > 0.01 {
        var inside = head
        inside.scale(1, opening, around: pt(455, 512))
        fill(inside, E.mouth, 0x3A1A36, 0x5C2950)
    }
    fill(head, E.teeth, 0xF0F7CE, 0xE7EDBD)
    let blink = min(1, abs(CGFloat(t.truncatingRemainder(dividingBy: 4.6)) - 0.08) / 0.08)
    for side in [-1, 1] as [CGFloat] {
        let x = 455 + side * 103
        if s.eyesRest || sleep > 0.55 || s.posing {
            var lid = Path(); lid.move(to: pt(x - 30, 402)); lid.addQuadCurve(to: pt(x + 30, 402), control: pt(x, s.posing ? 378 : 426))
            head.stroke(lid, with: .color(hex(E.plum)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        } else {
            var eye = head
            eye.scale(1, panic ? 1.1 : max(0.09, blink * (1 - max(s.squint, s.yawn) * 0.87 - s.bored * 0.5)), around: pt(x, 398))
            fill(eye, ellipse(x, 398, 40, 42), E.ivory, 0xE4E5B9)
            let pupil = pt(x + s.look.x * 10, 402 + s.look.y * 11)
            eye.fill(ellipse(pupil.x, pupil.y, 20, 22), with: .color(hex(E.plum)))
            eye.fill(ellipse(pupil.x - 7, pupil.y - 8, 6, 7), with: .color(.white))
        }
    }
    var brow = head
    brow.translateBy(x: 0, y: s.anger * 13 - (panic ? 11 : 0))
    fill(brow, E.brow, E.shadow, E.plum)
    var nose = head
    nose.scale(1 + sniff * 0.15, 1 + sniff * 0.22, around: pt(455, 447))
    fill(nose, ellipse(455, 447, 72, 32), 0xE9AFD2, 0xD08FB6)
    for dx in [-36,36] as [CGFloat] { nose.fill(ellipse(455 + dx, 450, 15, 12, rot: dx < 0 ? 20 : -20), with: .color(hex(E.plum))) }
    drawAngerVein(head, at: pt(574, 351), t: t, anger: s.anger)
    for side in [-1, 1] as [CGFloat] {
        let shoulder = pt(455 + side * 195, 480)
        var angle = 3 + step * side * 14 + CGFloat(sin(t * 2.3)) * 2
        let salute = s.waving && side > 0
        var reach: CGFloat = 1                                          // kolun boyu (el ayrı çizilir, ezilmez)
        if panic { angle = s.grab == nil ? 66 + CGFloat(sin(t * 12)) * 20 : side * s.hangLimb }
        // kollar uzun, omuzlar geniş: kalkık kol kısalır ki silüet dar kalsın
        else if s.rage > 0.05 { angle = 140 + CGFloat(sin(t * 10 + Double(side))) * 9; reach = 0.68 }   // iki yumruk havada titrer
        else if s.stomping && side > 0 { angle = 92 + CGFloat(sin(t * 15)) * 10; reach = 0.6 }        // uçta yumruk: daha kısa
        else if salute { angle = 168; reach = 0.55 }                     // kısa ve içe kıvrık: avuç kafanın önünde, yüz hizasında
        else if s.posing { angle = 96 + CGFloat(sin(t * 3)) * 3; reach = 0.68 }      // sabit V pozu
        else if s.stretching { angle = 100 + CGFloat(sin(t * 2.2)) * 14; reach = 0.68 }  // yavaşça kalkıp iner
        else {
            angle += s.yawn * 83 + (side > 0 ? polish * 142 : 0)
            reach *= 1 - 0.32 * s.yawn
            angle += s.typing * (26 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))      // klavyeye vurur gibi, sırayla
        }
        let ge = s.gesture != nil && side == s.gestureSide ? gestureEnv(s.gestureP) : 0
        let hug = hugArm(s, side: side, panic: panic)
        angle += (87 - angle) * ge
        // omuz göz hizasında: kHugDeg (100°) ve ×1,35 eli yandakinin gözüne götürür. Sıkıca sarılmada yandaki
        // hugPose'a verilmez (daha yakında durur); orada 30° ve ×1,1 ile el, yandakinin önüne iner.
        let hp = hugPose(s, side: side, fallback: (30, 1.1))
        angle += (hp.deg - angle) * hug
        reach *= 1 + (hp.reach - 1) * hug
        let wrap = side == s.hugSide ? 0 : s.embrace
        angle += (-68 - angle) * wrap
        reach *= 1 + 0.38 * max(ge, wrap)
        var arm = g
        arm.translateBy(x: shoulder.x, y: shoulder.y); arm.scaleBy(x: side, y: 1)
        arm.rotate(by: .degrees(Double(-angle)))
        var limb = arm
        limb.scaleBy(x: 1, y: reach)
        fill(limb, E.arm, E.fur, E.shadow)
        limb.fill(E.tuft, with: .color(hex(E.shadow, 0.66)))
        let hand = ge > 0.28 ? s.gesture : (salute || hug > 0.3 || wrap > 0.3 ? .open : (s.rage > 0.05 || (s.stomping && side > 0) ? .fist : nil))
        if let hand {
            arm.translateBy(x: 54, y: 209 * reach)
            arm.rotate(by: .degrees(Double(angle + (salute ? CGFloat(sin(t * 9)) * 14 : 0))))     // el sallarken bilekten
            arm.scaleBy(x: 0.85, y: 0.85)
            drawHand(arm, kind: hand, pal: .eduardo)
        } else { fill(limb, E.hoof, E.plum, 0x291C2C) }
    }
}

// MARK: - Eduardo: el paleti ve çapa noktaları

extension HandPal {
    static let eduardo = HandPal(skin: (0x865A88, 0x5A385F), light: (0xAA7CA7, 0x805682), outline: 0x533252, nail: 0x392740, tip: 0xEBBBD8, showsOutline: false)
}

extension CharFX {
    static let eduardo = CharFX(motes: [0xC45CEF, 0xE7ADCF, 0xDADA96], accent: 0xC45CEF, drool: [0xDEA3C9, 0xAA78AC],
        dust: 0xA28AA2, sigh: 0xE9C2DA, mouthY: 532, brain: pt(455, 230), brainX: 235...675, brainYs: 142...305, zY: 125,
        eyes: [pt(352, 398), pt(558, 398)], mouth: pt(455, 532), steamX: (265, 645), steamY: 360...412, top: 88, hand: .eduardo,
        hugRest: pt(700, 560), hugPivot: pt(650, 480), hugHand: pt(704, 689))
}
