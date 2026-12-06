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

/// Düşen kulağın kaydırması (SVG birimi) ve dönüşü
func earDropPose(_ p: CGFloat) -> (dx: CGFloat, dy: CGFloat, rot: CGFloat) {
    let ground: CGFloat = 330, gx: CGFloat = -80, gr: CGFloat = -100
    if p < 0.2 {
        let u = p / 0.2
        return (gx * u, ground * u * u, gr * u)
    } else if p < 0.5 {
        let b = p < 0.28 ? sin((p - 0.2) / 0.08 * .pi) * 26 : 0          // yerde bir kez seker
        return (gx, ground - b, gr)
    } else if p < 0.78 {
        let e = smooth01(seg(p, 0.5, 0.78))
        return (gx * (1 - e) - 50 * sin(e * .pi), ground * (1 - e) - 90 * sin(e * .pi), gr * (1 - e) + 30 * sin(e * .pi))
    }
    let w = seg(p, 0.78, 1)
    return (0, 0, 20 * sin(w * 28) * (1 - w))                               // yerine oturunca titrer
}

/// Hapşırınca fırlayan beynin kaydırması ve dönüşü
func sneezeBrain(_ p: CGFloat) -> (dy: CGFloat, spin: CGFloat) {
    guard p > 0.5 && p < 0.92 else { return (0, 0) }
    let u = seg(p, 0.5, 0.92)
    return (-420 * 4 * u * (1 - u), 360 * smooth01(u))
}

/// Kovalanan sineğin konumu (SVG)
func chaseFlyPos(_ p: CGFloat, _ t: Double) -> CGPoint {
    let j = CGFloat(sin(t * 23)) * 6
    if p < 0.34 {
        let a = p / 0.34 * 2 * .pi * 1.6
        return pt(455 + cos(a) * 300 + j, 300 + sin(a * 1.4) * 90)
    } else if p < 0.42 {
        let e = smooth01(seg(p, 0.34, 0.42))
        return pt(455 + 300 * (1 - e) + 285 * e + j, 300 + 30 * e)                         // sağda bekler
    } else if p < 0.5 {
        let e = smooth01(seg(p, 0.42, 0.5))
        return pt(740 - 120 * e + j, 330 - 200 * e)                                       // savuşur
    } else if p < 0.62 {
        let e = smooth01(seg(p, 0.5, 0.62))
        return pt(620 - 440 * e + j, 130 + 200 * e + CGFloat(sin(Double(e) * 9)) * 30)
    } else if p < 0.7 {
        return pt(180 + j, 330 + CGFloat(sin(t * 9)) * 6)                                // solda bekler
    }
    let e = seg(p, 0.7, 1)
    return pt(180 - 120 * e + CGFloat(sin(Double(e) * 14)) * 40, 330 - 700 * e)           // kaçar
}

// MARK: - Zombi şekilleri (zombie.svg'den)

enum Z {
    static let head = svgPath("M198 250 L712 250 Q727 250 728 266 C737 410 700 608 455 608 C210 608 171 410 180 266 Q181 250 198 250 Z")
    static let face = svgPath("M170 240 L740 240 C742 380 690 566 455 566 C220 566 168 380 170 240 Z")
    static let brain = svgPath("M222 250 C200 250 197 226 204 208 C213 180 242 162 290 166 C285 125 320 97 365 98 C405 98 440 120 450 152 C470 130 505 124 540 130 C575 136 598 155 602 176 C640 164 685 180 695 212 C701 233 696 250 678 250 Z")
    static let brainShade = svgPath("M190 252 L190 226 C230 198 276 208 304 228 C344 196 420 194 456 224 C500 198 562 200 602 224 C640 204 684 210 706 228 L706 252 Z")
    static let brainFolds = [svgPath("M290 166 C296 192 318 208 348 208"),
                             svgPath("M450 152 C448 176 462 194 488 200"),
                             svgPath("M602 176 C596 194 578 206 556 208")]
    static let mouth = svgPath("M282 425 L628 430 Q641 431 640 445 C634 528 560 582 455 582 C348 582 274 525 268 440 Q267 425 282 425 Z")
    static let tongue = svgPath("M350 600 C350 540 392 506 430 510 C442 511 450 518 456 526 C462 518 472 511 486 510 C528 508 562 540 562 600 Z")
    static let toothL = svgPath("M303 410 L395 410 L395 452 Q395 464 383 464 L315 464 Q303 464 303 452 Z")
    static let toothR = svgPath("M500 412 L592 412 L592 454 Q592 466 580 466 L512 466 Q500 466 500 454 Z")
    static let nose = svgPath("M448 350 L490 392 L408 392 Z")
    static let earL = svgPath("M204 336 L190 336 C150 316 96 330 88 392 C82 446 128 478 190 462 L204 462 Z")
    static let earLShade = svgPath("M190 350 C160 340 120 352 112 392 C108 430 140 452 190 446 Z")
    static let earR = svgPath("M708 334 L718 334 C760 312 808 330 812 388 C814 440 772 468 718 452 L708 452 Z")
    static let earRHi = svgPath("M740 340 C772 328 800 346 802 388 C803 414 792 432 776 442 C784 410 778 366 740 340 Z")
    static let torso = svgPath("M322 570 L590 570 L592 700 L322 704 Z")
    static let armL = svgPath("M318 588 C276 588 236 636 232 678 C229 708 250 722 276 716 C304 710 326 690 330 650 Z")
    static let armLHi = svgPath("M300 606 C272 622 252 654 250 682 C262 660 282 640 306 628 Z")
    static let armR = svgPath("M592 584 C636 584 678 634 682 676 C685 706 664 720 638 714 C610 708 588 688 584 648 Z")
    static let armRHi = svgPath("M618 600 C648 618 668 650 670 680 C676 652 660 614 618 600 Z")
    static let shorts = svgPath("M318 700 Q455 664 592 682 L597 760 Q598 792 568 792 L524 792 Q500 792 500 774 Q500 757 482 757 L438 757 Q420 757 420 774 Q420 792 396 792 L350 792 Q321 792 320 762 Z")
    static let waist = svgPath("M318 700 Q455 664 592 682")
    static let eyeL = Path(roundedRect: CGRect(x: 296, y: 262, width: 60, height: 144), cornerRadius: 30)
    static let eyeR = Path(roundedRect: CGRect(x: 550, y: 262, width: 60, height: 144), cornerRadius: 30)
}

// MARK: - Zombi çizimi

func drawZombie(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let ft = CGFloat(t)

    // Nefes + yaylı basılma (tüm karakter)
    let sl = s.sleep
    let breathe = CGFloat(sin(t * 2.4)) * 0.018 * (1 - sl) + CGFloat(sin(t * 1.15)) * 0.034 * sl
    let sx = 1 + s.squash * 0.9 - breathe * 0.5
    let sy = 1 - s.squash + breathe * 0.5

    var tilt = s.tilt + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 4 }          // paytak yürüyüş

    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: sx, y: sy)
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 2.5) }
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)              // artık SVG koordinatındayız

    let panic = s.dragging || s.airborne

    // çevresine yumuşak ışıltı: gövdede yeşil, beyinde pembe (nefesle nabız atar)
    // iki katman: geniş yumuşak hale + kenara yakın parlak ışık
    for (blur, alpha, spread) in [(55.0, 0.6, 16.0), (14.0, 0.32, 6.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: blur))
        gl.opacity = alpha + 0.08 * sin(t * 2)
        let green = GraphicsContext.Shading.color(hex(mixHex(0xB8FF5A, 0xFF4A2A, s.anger * 0.9 + s.rage * 0.1)))
        let st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        for part in [Z.torso, Z.shorts, Z.armL, Z.armR] { gl.fill(part, with: green); gl.stroke(part, with: green, style: st) }
        var hgl = gl
        hgl.translateBy(x: 0, y: s.headDY + s.bored * 7 + s.sleep * 16)
        for part in [Z.head, Z.earR] { hgl.fill(part, with: green); hgl.stroke(part, with: green, style: st) }
        do {
            var eg = hgl
            if s.act == .earDrop {
                let ep = earDropPose(s.actP)
                eg.translateBy(x: ep.dx, y: ep.dy)
                eg.rotate(ep.rot, around: pt(150, 400))
            }
            eg.fill(Z.earL, with: green); eg.stroke(Z.earL, with: green, style: st)
        }
        hgl.translateBy(x: 0, y: s.brainDY)
        if s.act == .sneeze {
            let sb = sneezeBrain(s.actP)
            hgl.translateBy(x: 0, y: sb.dy)
            hgl.rotate(sb.spin, around: pt(450, 190))
        }
        let pink = GraphicsContext.Shading.color(hex(mixHex(0xFF7CC0, 0xFF2A3A, s.anger)))
        hgl.fill(Z.brain, with: pink)
        hgl.stroke(Z.brain, with: pink, style: st)
    }

    // ---------------- GÖVDE
    do {
        let tg = g
        tg.fill(Z.torso, with: grad(Z.torso, [(0, 0x5FA82A), (1, 0x74BB2E)]))
        tg.fill(ellipse(455, 604, 128, 26), with: .color(hex(0x3F8A20, 0.45)))
    }

    // Kollar: omuzdan döner
    var hands: [(GraphicsContext, PetGesture)] = []          // eller kafanın üstüne, en son çizilir
    let gPump = gesturePump(s.gestureP)
    for side in [-1.0, 1.0] as [CGFloat] {
        var ag = g
        let shoulder = side < 0 ? pt(322, 600) : pt(588, 598)
        var deg = CGFloat(sin(t * 2.4 + 0.6)) * 3
        if panic && s.grab != nil {
            deg = s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9    // tutulmuş: kollar yere doğru sarkar, hafif çırpınır
        } else if panic {
            deg = 58 + CGFloat(sin(t * 14 + Double(side))) * 22     // yanlara açılıp çırpınır
        } else if s.rage > 0.05 {
            deg = 74 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 16           // patlama: iki yumruk havada
        } else if s.stomping {
            deg = side > 0 ? 70 + CGFloat(sin(t * 15)) * 18                     // sağ yumruğunu sallar
                           : -12 + CGFloat(sin(t * 40)) * 2                     // sol kol kaskatı
        } else if s.anger > 0.25 {
            deg = -12 + CGFloat(sin(t * 34 + Double(side))) * 1.6 * s.anger     // gıcık: kollar gergin, yanlara yapışık
        } else if s.posing {
            deg = 96 + CGFloat(sin(t * 3)) * 3                                  // poz: kollar V
        } else if s.stretching {
            deg = 62 + CGFloat(sin(t * 2.2)) * 20                      // yavaşça gerinir
        } else if s.yawn > 0.01 {
            deg = deg * (1 - s.yawn) + s.yawn * (66 + CGFloat(sin(t * 3)) * 4)   // esnerken kollar havaya
        } else if s.waving && side > 0 {
            deg = 72 + CGFloat(sin(t * 9)) * 22                       // sağ el kafanın yanından sallanır
        } else if s.typing > 0.05 {
            deg = s.typing * (8 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))   // klavyeye vurur gibi
        } else if s.walking {
            deg = sin(s.walkPhase) * 14 * side
        }
        if sl > 0.01 && !panic { deg = deg * (1 - sl) + sl * (-6 + CGFloat(sin(t * 1.15 + Double(side))) * 2) }   // gevşek sarkar
        var reachK: CGFloat = 1
        if !panic, let a = s.act {
            let p = s.actP
            if a == .earDrop && side < 0 {
                // sol el yere uzanır, kulağı alır, kafaya takar
                let down = smooth01(seg(p, 0.42, 0.5)), up = smooth01(seg(p, 0.5, 0.78)), back = smooth01(seg(p, 0.8, 0.95))
                deg = (28 * down + 80 * up) * (1 - back)
                reachK = 1 + 0.35 * max(down, up) * (1 - back)
            } else if a == .flyCatch {
                // sinek tam yanındayken şaplak: sağ 0.42, sol 0.70
                let ts: CGFloat = side > 0 ? 0.42 : 0.70
                let wind = smooth01(seg(p, ts - 0.06, ts)), hit = smooth01(seg(p, ts, ts + 0.03)), ret = smooth01(seg(p, ts + 0.08, ts + 0.16))
                deg = (-18 * wind * (1 - hit) + 86 * hit) * (1 - ret)
                reachK = 1 + 0.45 * hit * (1 - ret)
            } else if a == .sneeze && p > 0.5 && p < 0.62 {
                deg = 30 * sin(seg(p, 0.5, 0.62) * .pi)                    // hapşırıkla sarsılır
            }
        }
        // el hareketi: imleç tarafındaki kol öne/yana uzanır, ileri geri iter
        let ge: CGFloat = (!panic && s.gesture != nil && side == s.gestureSide) ? gestureEnv(s.gestureP) : 0
        if ge > 0 { deg = deg * (1 - ge) + ge * (55 + 7 * gPump) }
        let hg = hugArm(s, side: side, panic: panic)                       // sarılma: el yandakinin omzunda
        let hp = hugPose(s, side: side)
        if hg > 0 { deg = deg * (1 - hg) + hg * hp.deg }
        ag.rotate(deg * -side, around: shoulder)
        if hg > 0 { ag.scale(1 + 0.35 * hg, 1 + 0.35 * hg, around: shoulder) }
        let fistUp = !panic && ge < 0.01 && (s.rage > 0.05 || (s.stomping && side > 0))
        if s.waving && side > 0 && !panic && ge < 0.01 { ag.scale(1.45, 1.45, around: shoulder) }   // uzanıp el salla
        else if fistUp { ag.scale(1.4, 1.4, around: shoulder) }                 // yumruk kafanın yanından görünsün
        else if ge > 0 { ag.scale(1 + 0.75 * ge, 1 + 0.75 * ge, around: shoulder) }   // kolunu uzatır
        if reachK != 1 { ag.scale(reachK, reachK, around: shoulder) }
        let handCtx = ag
        var anchor = side < 0 ? pt(258, 700) : pt(652, 696)
        if hg > 0 { anchor = stretchArm(&ag, from: shoulder, to: anchor, by: 1 + (hp.reach / 1.35 - 1) * hg) }   // kol omza yetişene dek uzar
        let arm = side < 0 ? Z.armL : Z.armR
        ag.fill(arm, with: grad(arm, [(0, 0x7CC230), (1, 0x63AD2A)]))
        ag.fill(side < 0 ? Z.armLHi : Z.armRHi, with: .color(hex(0x9AD63F, 0.6)))
        // parmaklı el: hareket çekerken ya da yumruk sallarken
        let waveHand = s.waving && side > 0 && !panic && ge < 0.01 && !fistUp      // el sallarken açık avuç kafanın önünde
        if let kind = ge > 0.3 ? s.gesture : hg > 0.3 ? .open : (fistUp ? .fist : (waveHand ? .open : nil)) {
            var hgc = handCtx
            hgc.translateBy(x: anchor.x, y: anchor.y)
            let wag: CGFloat = waveHand ? CGFloat(sin(t * 9)) * 14 : 0                // bilekten sallanır
            hgc.rotate(by: .degrees(Double(deg * side + side * 8 + wag)))       // kolun dönüşünü geri al: el dik dursun
            let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
            let hk: CGFloat = ge > 0 ? 1.15 : (waveHand ? 0.8 : 0.9)
            hgc.scaleBy(x: side * hk * pop, y: hk * pop)
            hands.append((hgc, kind))
        }
    }

    // Göbek parıltısı (nabız gibi)
    do {
        var bg = g
        let pulse = 1 + CGFloat(sin(t * 3)) * 0.06
        bg.translateBy(x: 462, y: 672)
        bg.scaleBy(x: pulse, y: 62.0 / 120.0 * pulse)
        bg.fill(Path(ellipseIn: CGRect(x: -120, y: -120, width: 240, height: 240)), with: .radialGradient(
            Gradient(stops: [.init(color: hex(0xE6E21C, 0.95), location: 0),
                             .init(color: hex(0xCFD61F, 0.45), location: 0.6),
                             .init(color: hex(0xB9D22A, 0), location: 1)]),
            center: .zero, startRadius: 0, endRadius: 120))
    }

    // Şort: iki bacak ayrı kalkar
    var lf: CGFloat = 0, rf: CGFloat = 0
    if panic {
        lf = 6 + CGFloat(sin(t * 9)) * 8
        rf = 6 + CGFloat(cos(t * 9)) * 8
    } else if s.walking {
        lf = -max(0, sin(s.walkPhase)) * 22
        rf = -max(0, -sin(s.walkPhase)) * 22
    } else if s.rage > 0.05 {
        lf = -max(0, sin(ft * 21)) * 16                                // patlama: tepinir
        rf = -max(0, -sin(ft * 21)) * 16
    } else if s.stomping {
        rf = -max(0, sin(ft * .pi * 2 / 0.36)) * 24                    // sinirli: ayağını yere vurur
    } else if s.tapping {
        rf = -max(0, sin(ft * 11)) * 14                                // sıkılmış: ayakla tempo
    }
    // bacaklar aynı yükseklikteyse tek parça çiz (ortada dikiş izi kalmasın)
    let halves: [(CGFloat, CGFloat)] = abs(lf - rf) < 0.01 ? [(0, lf)] : [(-1, lf), (1, rf)]
    for (side, off) in halves {
        var sg = g
        if side != 0 {
            sg.clip(to: Path(CGRect(x: side < 0 ? 200 : 460, y: 600, width: 260, height: 260)))
        }
        sg.translateBy(x: 0, y: off)
        sg.fill(Z.shorts, with: grad(Z.shorts, [(0, 0xC98A1C), (1, 0xA9661C)]))
        var inner = sg
        inner.clip(to: Z.shorts)
        inner.fill(ellipse(462, 690, 105, 42), with: .color(hex(0xE0B21E, 0.45)))
        inner.fill(Path(CGRect(x: 300, y: 770, width: 320, height: 30)), with: .color(hex(0x8F5418, 0.35)))
        sg.stroke(Z.waist, with: .color(hex(0x9C5F17)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        for l in [line(418, 662, 422, 700), line(480, 656, 482, 692), line(560, 660, 562, 696)] {
            sg.stroke(l, with: .color(hex(0x9C5F17)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        }
    }

    // ---------------- KAFA GRUBU (kulaklar + beyin + kafa)
    drawZombieHead(g, t: t, s: s, panic: panic)
    for (hgc, kind) in hands { drawHand(hgc, kind: kind, pal: .zombie) }
    if s.act == .flyCatch { drawFly(g, at: chaseFlyPos(s.actP, t), t: t, scale: 2.3) }
    _ = ft
}

/// Kafa grubu: kulaklar, beyin, kafa, yüz, gözler, ağız (SVG koordinatında; fırlatılınca tam ekran katmanında da çizilir)
func drawZombieHead(_ g: GraphicsContext, t: Double, s: PetState, panic: Bool) {
    let sl = s.sleep
    var hg = g
    let droop = s.bored * 7 + sl * (16 + CGFloat(sin(t * 1.15)) * 4) - s.yawn * 10
    hg.translateBy(x: 0, y: s.headDY + droop)
    var headTilt = CGFloat(sin(t * 0.9)) * 1.6 * (1 - sl)
    if s.walking { headTilt += sin(s.walkPhase + 0.8) * 3 }
    headTilt += s.bored * 3 + sl * (7 + CGFloat(sin(t * 0.35)) * 2)   // yana yatar, uykuda başı düşer
    headTilt += s.music * CGFloat(sin(t * .pi * 4)) * 6                 // müzikle sağa sola
    if s.gesture != nil { headTilt += s.gestureSide * 6 * gestureEnv(s.gestureP) }   // el hareketi çekerken yana eğilir
    if s.grab != nil { headTilt += max(-25, min(25, (s.hangLimb - s.hang) * 0.5)) }      // sallanırken kafa boyundan geride kalır
    if s.act == .sneeze {
        let p = s.actP
        headTilt += -9 * smooth01(seg(p, 0, 0.48)) * (1 - seg(p, 0.48, 0.52)) + 10 * sin(seg(p, 0.5, 0.66) * .pi)
    }
    hg.rotate(headTilt, around: pt(455, 600))

    // Kulaklar: yaylanmayla kanat çırpar
    let flap = s.headDY * 0.35 + CGFloat(sin(t * 1.3)) * 1.5 + (panic ? CGFloat(sin(t * 18)) * 6 : 0)
    do {
        var eg = hg
        if s.act == .earDrop {
            let ep = earDropPose(s.actP)
            eg.translateBy(x: ep.dx, y: ep.dy)
            eg.rotate(ep.rot, around: pt(150, 400))
        }
        eg.rotate(flap, around: pt(200, 400))
        eg.fill(Z.earL, with: grad(Z.earL, [(0, 0x84C236), (1, 0x5AA529)], from: pt(0, 0), to: pt(1, 1)))
        eg.fill(Z.earLShade, with: .color(hex(0x6FB42E, 0.55)))
        for l in [line(112, 384, 154, 418), line(150, 378, 118, 424)] {
            eg.stroke(l, with: .color(hex(0x4A8F22)), style: StrokeStyle(lineWidth: 17, lineCap: .round))
        }
    }
    do {
        var eg = hg
        eg.rotate(-flap, around: pt(712, 395))
        eg.fill(Z.earR, with: grad(Z.earR, [(0, 0x8AC838), (1, 0x5AA529)], from: pt(1, 0), to: pt(0, 1)))
        eg.fill(Z.earRHi, with: .color(hex(0xA2D444, 0.5)))
    }

    // Beyin: zıplar, yalpalar, jöle gibi titrer (fırlayıp uçarken tam ekran katmanında çizilir)
    do {
        var bg = hg
        bg.translateBy(x: 0, y: s.brainDY)
        if s.act == .sneeze {
            let sb = sneezeBrain(s.actP)
            bg.translateBy(x: 0, y: sb.dy)
            bg.rotate(sb.spin, around: pt(450, 190))
        }
        bg.rotate(s.brainTilt, around: pt(450, 250))
        let jig = 1 + CGFloat(sin(t * 4.1)) * 0.012 + min(0, s.brainDY) * -0.002
        bg.scale(jig, 2 - jig, around: pt(450, 250))
        if s.brainHover {
            bg.scale(1.035, 1.035, around: pt(450, 250))
            let pulse = 0.55 + 0.25 * sin(t * 6)
            bg.stroke(Z.brain, with: .color(hex(0xFFB3D1, pulse)), style: StrokeStyle(lineWidth: 22, lineJoin: .round))
            bg.stroke(Z.brain, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 7, lineJoin: .round))
        }
        paintBrain(bg)
    }

    // Kafa
    hg.fill(Z.head, with: grad(Z.head, [(0, 0x7FBD34), (1, 0x4F9C26)]))
    do {
        var cg = hg
        cg.clip(to: Z.head)
        cg.fill(Z.face, with: grad(Z.face, [(0, 0x9CCC3C), (0.55, 0x8CC437), (1, 0x76B62F)]))
        cg.fill(Path(CGRect(x: 170, y: 250, width: 570, height: 9)), with: .color(hex(0x5C9F27, 0.55)))
        if s.anger > 0.01 {
            // öfke kırmızısı çeneden yukarı dolar
            let a = s.anger, top = 610 - 400 * min(1, a * 1.1)
            cg.fill(Path(CGRect(x: 160, y: top - 60, width: 600, height: 680 - top)), with: .linearGradient(
                Gradient(stops: [.init(color: hex(0xFF3B2F, 0), location: 0),
                                 .init(color: hex(0xF02E27, Double(angerTintAlpha(top - 60 + 0.22 * (680 - top), anger: a, rage: s.rage))), location: 0.22),
                                 .init(color: hex(0xF02E27, Double(angerTintAlpha(620, anger: a, rage: s.rage))), location: 1)]),
                startPoint: pt(0, top - 60), endPoint: pt(0, 620)))      // yeşil çamur kahvesine dönmesin diye yüksek opaklık
        }
    }
    drawAngerVein(hg, at: pt(655, 292), t: t, anger: s.anger)
    hg.fill(ellipse(237, 368, 22, 37), with: .color(hex(0xC9DC2C, 0.9)))
    hg.fill(ellipse(657, 368, 20, 34), with: .color(hex(0xC9DC2C, 0.9)))

    drawEyes(hg, t: t, s: s, panic: panic, lidColor: 0x86BF36)
    // Burun
    hg.fill(Z.nose, with: .color(hex(0x4D8F22)))
    hg.stroke(Z.nose, with: .color(hex(0x4D8F22)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
    if sl > 0.6 && !panic {
        // uykuda burundan şişip inen balon
        let k = (sl - 0.6) / 0.4
        let br = (12 + 30 * CGFloat(0.5 + 0.5 * sin(t * 1.15))) * k
        let c = pt(500 + br * 0.75, 392 + br * 0.35)
        let rect = CGRect(x: c.x - br, y: c.y - br, width: br * 2, height: br * 2)
        hg.fill(Path(ellipseIn: rect), with: .color(hex(0xBFEAFF, 0.35)))
        hg.stroke(Path(ellipseIn: rect), with: .color(hex(0xE6F7FF, 0.85)), lineWidth: 4)
        hg.fill(ellipse(c.x - br * 0.35, c.y - br * 0.4, br * 0.22, br * 0.15, rot: -30), with: .color(.white.opacity(0.85)))
    }

    drawMouth(hg, s: s)
}

/// Beynin boyası (SVG koordinatı): pembe jöle, gölge, kıvrımlar, parlaklar
func paintBrain(_ bg: GraphicsContext) {
    bg.fill(Z.brain, with: grad(Z.brain, [(0, 0xF76AA3), (0.6, 0xE83F7C), (1, 0xCF2460)]))
    var cg = bg
    cg.clip(to: Z.brain)
    cg.fill(Z.brainShade, with: .color(hex(0xC31F5A, 0.55)))
    for f in Z.brainFolds {
        cg.stroke(f, with: .color(hex(0xD93470, 0.6)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
    }
    for (e, a) in [(ellipse(345, 130, 27, 12, rot: -27), 0.6), (ellipse(397, 124, 6, 6), 0.55),
                   (ellipse(243, 197, 16, 9, rot: -32), 0.55), (ellipse(535, 151, 24, 10, rot: -6), 0.5),
                   (ellipse(646, 188, 18, 8, rot: 10), 0.5)] as [(Path, Double)] {
        bg.fill(e, with: .color(.white.opacity(a)))
    }
}

// MARK: - Zombi: el paleti ve çapa noktaları

extension HandPal {
    static let zombie = HandPal(skin: (0x93D03C, 0x5FA82A), light: (0xB4E05A, 0x8ACB38), outline: 0x3F7F1C, nail: 0xD2EE7A, tip: 0xE4F59A)
}

extension CharFX {
    static let zombie = CharFX(motes: [0xB8F04A, 0xE6F55A, 0x7FE36B, 0x9BE04A], accent: 0xF76AA3, drool: [0x9BE04A, 0xB8F04A, 0xE83F7C],
        dust: 0xB5C98A, sigh: 0xD7F0B0, mouthY: 560, brain: pt(450, 150), brainX: 240...660, brainYs: 120...200, zY: 230,
        eyes: [pt(331, 334), pt(575, 334)], mouth: pt(455, 500), steamX: (95, 805), steamY: 360...400, top: 98, hand: .zombie,
        hugRest: pt(668, 648), hugPivot: pt(588, 598), hugHand: pt(652, 696))
}

/// Kafanın etrafında dönen sinekler (z < 0 iken karakterin arkasında)
func drawFlies(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState, front: Bool) {
    let headY = size.height - kFootPad - svgHeight(330)
    let cx = size.width / 2
    let flies: [(w: Double, ph: Double, rx: CGFloat, ry: CGFloat, dy: CGFloat)] = [
        (1.9, 0.0, 74, 16, -26), (2.6, 2.1, 66, 22, 4), (1.5, 4.2, 82, 12, -44)]
    let speed = s.dragging ? 2.2 : 1.0
    for f in flies {
        let a = t * f.w * speed + f.ph
        let z = sin(a)
        if (z >= 0) != front { continue }
        let x = cx + (CGFloat(cos(a)) * f.rx + CGFloat(sin(t * 7.3 + f.ph)) * 3) * gSize
        let y = headY + (f.dy + CGFloat(z) * f.ry * 0.5 + CGFloat(sin(t * 5.1 + f.ph * 2)) * 6) * gSize
        let sc = (1 + CGFloat(z) * 0.18) * max(0.45, pow(gSize, 0.75))
        let flick = 0.45 + 0.4 * abs(sin(t * 70 + f.ph))
        let dir: CGFloat = -sin(a) >= 0 ? 1 : -1      // hareket yönü
        // kanatlar
        g.fill(ellipse(x - 1.6 * dir * sc, y - 2.6 * sc, 2.4 * sc, 1.5 * sc, rot: -30 * dir),
               with: .color(.white.opacity(flick)))
        g.fill(ellipse(x + 0.4 * dir * sc, y - 2.8 * sc, 2.2 * sc, 1.4 * sc, rot: 20 * dir),
               with: .color(.white.opacity(flick * 0.8)))
        // gövde
        g.fill(ellipse(x, y, 2.4 * sc, 1.8 * sc), with: .color(hex(0x2B2A33)))
        g.fill(ellipse(x + 1.8 * dir * sc, y - 0.3 * sc, 1.2 * sc, 1.2 * sc), with: .color(hex(0x8E1F2F)))
    }
}
