import SwiftUI

// MARK: - Haydo (huysuz kovboy)

enum HaydoArt {
    // Palet
    static let skin: UInt32 = 0xFFE0AE, skinShade: UInt32 = 0xE6AC78
    static let stache: UInt32 = 0xDC442A, stacheDeep: UInt32 = 0xB73321, stacheLight: UInt32 = 0xF65A36
    static let shirt: UInt32 = 0x964734, shirtDeep: UInt32 = 0x683226
    static let steel: UInt32 = 0x639F90, steelDeep: UInt32 = 0x326C64
    static let line: UInt32 = 0x73392D, glow: UInt32 = 0xFF783C, hatGlow: UInt32 = 0xFFCA5A

    // Şekiller
    static let barrel = svgPath("M 14 -28 L 216 -24 Q 222 -33 229 -29 Q 239 -27 236 -12 L 78 -3 L 66 4 L 14 2 Z")
    static let hat = svgPath("M 222 526 C 226 493 255 464 265 408 C 277 338 265 218 352 148 C 393 117 439 103 488 107 C 599 103 637 198 653 357 C 657 416 659 445 684 480 C 725 526 711 553 676 579 Q 639 612 591 610 L 310 617 Q 207 582 222 526 Z")
    static let face = svgPath("M 356 493 Q 385 425 422 408 Q 453 452 490 408 Q 538 416 558 482 Q 577 528 531 563 Q 459 610 385 563 Q 339 544 356 493 Z")
    static let body = svgPath("M 377 540 Q 455 499 533 540 C 564 602 538 648 523 668 Q 457 714 385 670 Q 342 623 377 540 Z")
    static let stacheL = svgPath("M 455 489 C 416 456 364 462 331 507 Q 313 522 311 565 L 323 551 Q 308 582 306 617 L 315 602 Q 308 648 284 679 L 298 672 Q 275 732 240 755 Q 271 757 298 722 L 292 742 Q 321 718 346 676 L 342 703 Q 370 650 383 608 Q 393 565 428 555 Q 443 546 455 530 Z")
    static let browL = svgPath("M 455 478 Q 430 480 412 451 Q 397 425 397 410 Q 389 443 395 458 Q 385 435 391 385 Q 395 348 372 326 Q 389 328 399 340 L 391 324 Q 422 336 432 381 Q 441 431 455 451 Z")
    static let bootL = svgPath("M 387 662 Q 362 687 346 712 Q 333 745 360 759 L 356 771 Q 337 771 339 784 Q 348 800 374 788 L 397 782 L 405 790 L 408 769 Q 428 747 441 724 Z")
    static let scarf = svgPath("M 453 567 Q 408 563 397 615 Q 426 608 451 581 Q 469 608 511 612 Q 507 575 459 567 Z")
    static let mirror = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 910, ty: 0)
    static let stacheR = stacheL.applying(mirror)
    static let browR = browL.applying(mirror)
    static let bootR = bootL.applying(mirror)
}

func paintHaydoHat(_ g: GraphicsContext) {
    g.fill(HaydoArt.hat, with: grad(HaydoArt.hat, [(0, 0xEFEADC), (0.72, 0xD8D2BE), (1, 0xA89C7E)]))
    g.stroke(HaydoArt.hat, with: .color(hex(0x8A7A58)), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
}

func haydoHead(_ g: GraphicsContext, t: Double, s: PetState) -> GraphicsContext {
    var hg = g
    let sl = s.sleep
    hg.translateBy(x: 0, y: s.headDY + s.bored * 7 + sl * (16 + CGFloat(sin(t * 1.15)) * 4) - s.yawn * 10)
    var tilt = CGFloat(sin(t * 0.8)) * 1.6 * (1 - sl)
    if s.walking { tilt += sin(s.walkPhase + 0.8) * 3 }
    tilt += s.bored * 4 + sl * (7 + CGFloat(sin(t * 0.35)) * 2) + s.music * CGFloat(sin(t * .pi * 4)) * 6
    if s.grab != nil { tilt += max(-25, min(25, (s.hangLimb - s.hang) * 0.5)) }
    hg.rotate(tilt, around: pt(455, 590))
    return hg
}

func drawHaydo(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let breathe = CGFloat(sin(t * 2.4)) * 0.02 * (1 - sl) + CGFloat(sin(t * 1.15)) * 0.036 * sl
    var tilt = s.tilt + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 4 }
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + s.squash * 0.9 - breathe * 0.5, y: 1 - s.squash + breathe * 0.5)
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 2.5) }
    let yee = s.act == .yeehaw ? seg(s.actP, 0.1, 0.9) : 0                     // yerinde üç zıplama
    // Dört vuruşun kol, çizme, şapka ve zemin efektleri aynı saati izler.
    let beat = min(4, max(0, ((s.tantrumTime ?? 0) - 0.62) / 0.71))
    let phase = beat - floor(beat)
    let downSide: CGFloat = Int(beat) % 2 == 0 ? 1 : -1
    let hop = sin(.pi * phase)
    let weight = s.tantrumTime.map { smooth01(seg($0, 0, 0.62)) * (1 - smooth01(seg($0, 3.46, 4.25))) } ?? 0
    if weight > 0 {
        if phase < 0.45 && beat > 0 && beat < 4 {
            let fade = weight * (1 - phase / 0.45)
            var dust = g
            dust.opacity = Double(fade)
            for i in -1...1 {
                let x = downSide * 28 + CGFloat(i) * (4 + phase * 24)
                dust.fill(ellipse(x, -2 - phase * 16, 3 + phase * 4, 2 + phase * 3), with: .color(hex(0xA99786)))
            }
            dust.fill(sparkle(pt(downSide * 28, -3), 9 * fade, rot: 0.3), with: .color(hex(0xFFBC32)))
        }
        g.translateBy(x: downSide * hop * 4, y: -hop * 24)
        g.scaleBy(x: 1 + 0.11 * weight * (1 - hop), y: 1 - 0.14 * weight * (1 - hop))
    }
    if yee > 0 && yee < 1 { g.translateBy(x: 0, y: -abs(sin(yee * 3 * .pi)) * 14) }
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)              // artık SVG koordinatındayız

    let panic = s.dragging || s.airborne
    let head = haydoHead(g, t: t, s: s)
    // şapka selamı: şapka kalkıp eğilir
    let tip = s.act == .hatTip ? sin(.pi * smooth01(seg(s.actP, 0.3, 0.7))) : 0

    if !s.airborne {
        g.fill(ellipse(455, 790, 170, 18), with: .radialGradient(Gradient(colors: [hex(0x7A4420, 0.3), hex(0x7A4420, 0)]),
                                                                center: pt(455, 790), startRadius: 0, endRadius: 170))
    }
    for (blur, alpha, spread) in [(55.0, 0.5, 16.0), (14.0, 0.28, 6.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: blur))
        gl.opacity = alpha + 0.08 * sin(t * 2)
        let red = s.anger * 0.8 + s.rage * 0.2
        let c = GraphicsContext.Shading.color(hex(mixHex(HaydoArt.glow, 0xFF2A1F, red)))
        let st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        gl.fill(HaydoArt.body, with: c); gl.stroke(HaydoArt.body, with: c, style: st)
        let hgl = haydoHead(gl, t: t, s: s)
        hgl.fill(HaydoArt.face, with: c); hgl.stroke(HaydoArt.face, with: c, style: st)
        var hh = hgl
        hh.translateBy(x: 0, y: s.brainDY - 40 * tip - 24 * hop)
        let hc = GraphicsContext.Shading.color(hex(mixHex(HaydoArt.hatGlow, 0xFF2A1F, red)))
        hh.fill(HaydoArt.hat, with: hc); hh.stroke(HaydoArt.hat, with: hc, style: st)
    }

    // şapka: beyin gibi yaylanır, üstüne gelince parlar, tıklanınca pano açılır; öfkede fırlar
    do {
        var cg = head
        cg.translateBy(x: 0, y: s.brainDY - 40 * tip - 24 * hop)
        cg.rotate(s.brainTilt - 12 * tip, around: pt(455, 300))
        if s.brainHover {
            cg.scale(1.04, 1.04, around: pt(455, 230))
        }
        paintHaydoHat(cg)
    }

    // ---------------- BACAKLAR: kısa kot bacaklar, kahve çizmeler; ayrı kalkar
    var lf: CGFloat = 0, rf: CGFloat = 0
    if panic {
        lf = 6 + CGFloat(sin(t * 9)) * 8; rf = 6 + CGFloat(cos(t * 9)) * 8
    } else if s.walking {
        lf = -max(0, sin(s.walkPhase)) * 20; rf = -max(0, -sin(s.walkPhase)) * 20
    } else if s.rage > 0.05 {
        lf = -max(0, sin(ft * 21)) * 16; rf = -max(0, -sin(ft * 21)) * 16
    } else if s.stomping {
        rf = -max(0, sin(ft * .pi * 2 / 0.36)) * 22
    } else if s.tapping {
        rf = -max(0, sin(ft * 11)) * 14
    }
    lf -= weight * (18 + downSide * hop * 18)
    rf -= weight * (18 - downSide * hop * 18)
    for (side, boot, lift) in [(-1.0, HaydoArt.bootL, lf), (1.0, HaydoArt.bootR, rf)] {
        var leg = g
        leg.translateBy(x: side * 6, y: lift)
        leg.fill(boot, with: grad(boot, [(0, 0x8D6950), (0.76, 0x694C38), (1, 0x493429)]))
    }
    let jeans = ellipse(455, 687, 78, 51)
    g.fill(jeans, with: grad(jeans, [(0, 0x466BA6), (1, 0x254575)]))
    g.fill(HaydoArt.body, with: grad(HaydoArt.body, [(0, HaydoArt.shirt), (1, HaydoArt.shirtDeep)]))
    let belt = svgPath("M 377 645 Q 453 701 533 645 L 527 676 Q 455 728 383 678 Z")
    g.fill(belt, with: grad(belt, [(0, 0x754D37), (1, 0x4C3228)]))
    let buckle = Path(roundedRect: CGRect(x: 419, y: 674, width: 72, height: 34), cornerRadius: 9)
    g.fill(buckle, with: grad(buckle, [(0, 0xFFE567), (1, 0xE4A826)]))
    g.fill(ellipse(455, 690, 25, 9), with: .color(hex(0x74472D)))

    var hands: [(GraphicsContext, PetGesture)] = []
    var raised: [() -> Void] = []
    let gPump = gesturePump(s.gestureP)
    for side in [-1.0, 1.0] as [CGFloat] {
        var ag = g
        let sh = pt(455 + side * 83, 565)
        var deg = CGFloat(sin(t * 2.4 + 0.6)) * 3 + 82                          // tabancalar hafif yana açık
        if panic && s.grab != nil {
            deg = s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9
        } else if panic {
            deg = 58 + CGFloat(sin(t * 14 + Double(side))) * 22
        } else if s.rage > 0.05 {
            deg = 128 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 16
        } else if s.stomping {
            deg = side > 0 ? 118 + CGFloat(sin(t * 15)) * 18 : -8 + CGFloat(sin(t * 40)) * 2
        } else if s.anger > 0.25 {
            deg = 95 + CGFloat(sin(t * 34 + Double(side))) * 3 * s.anger              // tabancaları doğrultur
        } else if s.posing {
            deg = 140 + CGFloat(sin(t * 3)) * 4
        } else if s.stretching {
            deg = 117 + CGFloat(sin(t * 2.2)) * 20
        } else if s.yawn > 0.01 {
            deg = deg * (1 - s.yawn) + s.yawn * (108 + CGFloat(sin(t * 3)) * 4)
        } else if s.waving && side > 0 {
            deg = 120 + CGFloat(sin(t * 9)) * 20
        } else if s.typing > 0.05 {
            deg = s.typing * (8 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
        } else if s.walking {
            deg = 82 + sin(s.walkPhase) * 14 * side
        }
        var actFire = false
        if !panic, let a = s.act {
            let p = s.actP
            switch a {
            case .hatTip where side > 0:                                          // sağ el şapka kenarına
                deg = deg + (150 - deg) * sin(.pi * smooth01(seg(p, 0.1, 0.8)))
            case .quickDraw:                                                        // eller belde titrer, sonra tabancalar fırlar
                let draw = smooth01(seg(p, 0.36, 0.42)) * (1 - smooth01(seg(p, 0.85, 0.97)))
                deg = (p < 0.4 ? -10 + CGFloat(sin(t * 30 + Double(side))) * 3 : deg) * (1 - draw) + draw * 95
                actFire = draw > 0.9 && sin(t * 20 + Double(side) * 1.7) > 0.4
            case .yeehaw:
                deg = deg + (140 + CGFloat(sin(t * 9 + Double(side))) * 12 - deg) * sin(.pi * seg(p, 0.05, 0.95))
            default: break
            }
        }
        if weight > 0 {
            // İnişte kollar karşılıklı yer değiştirir.
            let swing = downSide * (2 * smooth01(seg(phase, 0, 0.16)) - 1)
            deg += (44 - side * swing * (74 + hop * 9) - deg) * weight
            actFire = beat > 0 && side == downSide && phase > 0.16 && phase < 0.34 && beat < 4
        }
        if sl > 0.01 && !panic { deg = deg * (1 - sl) + sl * (-6 + CGFloat(sin(t * 1.15 + Double(side))) * 2) }
        let ge: CGFloat = (!panic && s.gesture != nil && side == s.gestureSide) ? gestureEnv(s.gestureP) : 0
        if ge > 0 { deg = deg * (1 - ge) + ge * (92 + 7 * gPump) }
        let hg = hugArm(s, side: side, panic: panic)                       // sarılma: el yandakinin omzunda
        let hp = hugPose(s, side: side)
        if hg > 0 { deg = deg * (1 - hg) + hg * hp.deg }
        ag.rotate(deg * -side, around: sh)
        if hg > 0 { ag.scale(1 + 0.35 * hg, 1 + 0.35 * hg, around: sh) }
        if ge > 0 { ag.scale(1 + 0.4 * ge, 1 + 0.4 * ge, around: sh) }
        if s.waving && side > 0 && !panic { ag.scale(1.45, 1.45, around: sh) }
        let L = 1 + (hp.reach / 1.35 - 1) * hg                             // sarılmada kol omza yetişene dek uzar (kalınlaşmaz)
        let hand = pt(sh.x + side * 20 * L, sh.y + 96 * L)
        let fingers = ge > 0.3 ? s.gesture : (hg > 0.3 ? .open : nil)
        let waveHand = !panic && s.waving && side > 0 && ge < 0.01                // el sallarken tabancasız açık avuç
        var arm = Path()
        arm.move(to: sh)
        arm.addLine(to: hand)
        let fire = actFire || (s.rage > 0.05 && sin(t * 23 + Double(side) * 2) > 0.3)
        let paintArm = { [ag] in
            ag.stroke(arm, with: .color(hex(HaydoArt.shirt)), style: StrokeStyle(lineWidth: 50, lineCap: .round))
            guard fingers == nil && !waveHand else { return }
            var wrist = ag
            wrist.translateBy(x: hand.x, y: hand.y)
            wrist.scaleBy(x: side, y: 1)
            wrist.rotate(by: .degrees(35))
            let barrel = HaydoArt.barrel
            wrist.fill(barrel, with: grad(barrel, [(0, HaydoArt.steel), (1, HaydoArt.steelDeep)]))
            wrist.fill(ellipse(227, -17, 6, 8), with: .color(hex(HaydoArt.steelDeep)))
            let cylinder = Path(roundedRect: CGRect(x: -8, y: -34, width: 91, height: 46), cornerRadius: 11)
            wrist.fill(cylinder, with: grad(cylinder, [(0, 0x81B6A3), (1, HaydoArt.steelDeep)]))
            wrist.fill(ellipse(51, -13, 17, 6), with: .color(hex(HaydoArt.steelDeep)))
            let grip = Path(roundedRect: CGRect(x: -20, y: -10, width: 38, height: 68), cornerRadius: 14)
            wrist.fill(grip, with: grad(grip, [(0, HaydoArt.steel), (1, HaydoArt.steelDeep)]))
            if fire {
                wrist.fill(sparkle(pt(245, -15), 25, rot: CGFloat(t * 40)), with: .color(hex(0xFFD23F)))
            }
            for (x, y) in [(0, 6), (-3, 28)] {
                let finger = ellipse(CGFloat(x), CGFloat(y), 25, 13)
                wrist.fill(finger, with: grad(finger, [(0, HaydoArt.skin), (1, HaydoArt.skinShade)]))
            }
        }
        if (waveHand || fingers != nil || deg > 100) && !panic { raised.append(paintArm) } else { paintArm() }
        if let kind = fingers ?? (waveHand ? .open : nil) {
            var hgc = ag
            hgc.translateBy(x: hand.x, y: hand.y)
            hgc.rotate(by: .degrees(Double(deg * side)))
            let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
            let hk: CGFloat = (ge > 0 ? 0.75 : 0.6) * pop
            hgc.scaleBy(x: side * hk, y: hk)
            hands.append((hgc, kind))
        }
    }

    g.fill(HaydoArt.scarf, with: grad(HaydoArt.scarf, [(0, 0xFFE868), (1, 0xEBB52A)]))
    g.fill(ellipse(455, 574, 16, 15), with: .color(hex(0xFFDB48)))

    // ---------------- KAFA: kulaklar, yüz, kızarma, gözler, burun, ağız, bıyık, kaşlar
    for side in [-1.0, 1.0] as [CGFloat] {
        let ear = ellipse(455 + side * 91, 472, 21, 30)
        head.fill(ear, with: grad(ear, [(0, HaydoArt.skin), (1, HaydoArt.skinShade)]))
        head.fill(ellipse(455 + side * 92, 473, 12, 18), with: .color(hex(HaydoArt.skinShade, 0.35)))
    }
    head.fill(HaydoArt.face, with: grad(HaydoArt.face, [(0, HaydoArt.skin), (0.8, HaydoArt.skin), (1, HaydoArt.skinShade)]))
    if s.anger > 0.01 {
        var ag = head
        ag.clip(to: HaydoArt.face)
        let a = s.anger, top = 598 - 320 * min(1, a * 1.1)
        let full = Double(angerTintAlpha(.greatestFiniteMagnitude, anger: a, rage: s.rage))     // ortak kızarma: çamur değil kırmızı
        ag.fill(Path(CGRect(x: 300, y: top - 60, width: 310, height: 660 - top)), with: .linearGradient(
            Gradient(stops: [.init(color: hex(0xFF3B2F, 0), location: 0),
                             .init(color: hex(0xF02E27, full * 0.75), location: 0.22),
                             .init(color: hex(0xF02E27, full), location: 1)]),
            startPoint: pt(0, top - 60), endPoint: pt(0, 598)))
    }
    drawHaydoEyes(head, t: t, s: s, panic: panic)
    drawHaydoMouth(head, s: s)
    // bıyık: iki kanat, uçları nefesle salınır; ağız açılınca hafif kalkar
    for (side, p) in [(-1.0, HaydoArt.stacheL), (1.0, HaydoArt.stacheR)] as [(CGFloat, Path)] {
        var mg = head
        let sway = CGFloat(sin(t * 2.4 + Double(side))) * 2.5 + (panic ? CGFloat(sin(t * 15)) * 8 : 0)
        mg.rotate(side * (sway - max(0, s.mouth - 1) * 10), around: pt(455, 507))
        mg.fill(p, with: grad(p, [(0, HaydoArt.stacheLight), (0.5, HaydoArt.stache), (1, HaydoArt.stacheDeep)]))
    }
    let nose = ellipse(455, 513, 67, 37)
    head.fill(nose, with: grad(nose, [(0, HaydoArt.skin), (1, HaydoArt.skinShade)]))
    head.fill(ellipse(432, 501, 12, 6), with: .color(.white.opacity(0.5)))
    // kaşlar: gür, içe çatık; öfkede iyice iner
    let browDrop = 6 * s.anger + (panic ? -14 : 0) - s.yawn * 10
    for (side, p) in [(-1.0, HaydoArt.browL), (1.0, HaydoArt.browR)] as [(CGFloat, Path)] {
        var bg = head
        bg.translateBy(x: side * 5, y: browDrop - 12)
        bg.rotate(side * (s.anger * 8 - (panic ? 14 : 0)), around: pt(455 + side * 38, 448))
        bg.fill(p, with: grad(p, [(0, HaydoArt.stacheLight), (1, HaydoArt.stacheDeep)]))
    }
    drawAngerVein(head, at: pt(538, 458), t: t, anger: s.anger)
    if sl > 0.6 && !panic {                                                          // uykuda burun balonu
        let k = (sl - 0.6) / 0.4
        let br = (10 + 26 * CGFloat(0.5 + 0.5 * sin(t * 1.15))) * k
        let c = pt(506 + br * 0.7, 515 + br * 0.3)
        let rect = CGRect(x: c.x - br, y: c.y - br, width: br * 2, height: br * 2)
        head.fill(Path(ellipseIn: rect), with: .color(hex(0xBFEAFF, 0.35)))
        head.stroke(Path(ellipseIn: rect), with: .color(hex(0xE6F7FF, 0.85)), lineWidth: 8)
    }

    raised.forEach { $0() }
    for (hgc, kind) in hands { drawHand(hgc, kind: kind, pal: .haydo) }
}

/// Huysuz, kısık gözler: kaşın altında beyaz göz, koyu bebek; uykuda ︶, pozda ^^, panikte faltaşı
func drawHaydoEyes(_ g: GraphicsContext, t: Double, s: PetState, panic: Bool) {
    let ph = t.truncatingRemainder(dividingBy: 4.6)
    var blink: CGFloat = 1
    if s.eyesRest && !panic { blink = 0 }
    else if !panic {
        if ph < 0.16 { blink = abs(CGFloat(ph / 0.08) - 1) }
        blink = min(blink, 1 - s.yawn * 0.95, 1 - s.squint * 0.92)
    }
    let happy = s.posing && !panic
    let closed = !panic && (s.sleep > 0.5 || blink < 0.2 || happy)
    let lid = panic ? 0 : min(0.6, 0.18 + s.bored * 0.35 + s.sleep * 0.6)      // huysuz: kapak hep biraz iniktir
    let lx = s.look.x * 9, ly = s.look.y * 8
    let ink = GraphicsContext.Shading.color(hex(HaydoArt.line))
    for cx in [422.0, 488.0] as [CGFloat] {
        let cy: CGFloat = 449
        if closed {
            var c = Path()
            if happy {
                c.move(to: pt(cx - 30, cy + 10)); c.addQuadCurve(to: pt(cx + 30, cy + 10), control: pt(cx, cy - 30))
            } else {
                c.move(to: pt(cx - 30, cy)); c.addQuadCurve(to: pt(cx + 30, cy), control: pt(cx, cy + 24))
            }
            g.stroke(c, with: ink, style: StrokeStyle(lineWidth: 10, lineCap: .round))
            continue
        }
        var eg = g
        eg.scale(1, max(0.08, blink), around: pt(cx, cy))
        let pk: CGFloat = panic ? 1.12 : 1
        let eye = ellipse(cx, cy, 34 * pk, 42 * pk)
        eg.fill(eye, with: .color(.white))
        var ig = eg
        ig.clip(to: eye)
        ig.fill(ellipse(cx + lx, cy + ly + 6, panic ? 11 : 15, panic ? 13 : 19), with: .color(hex(0x1E1410)))
        ig.fill(ellipse(cx + lx - 5, cy + ly - 2, 5, 6), with: .color(.white))
        if lid > 0.02 {
            let top = cy - 42
            ig.fill(Path(CGRect(x: cx - 40, y: top - 10, width: 80, height: 10 + 84 * lid)), with: .color(hex(HaydoArt.skinShade)))
            ig.stroke(line(cx - 36, top + 84 * lid, cx + 36, top + 84 * lid), with: ink, style: StrokeStyle(lineWidth: 6, lineCap: .round))
        }
    }
}

/// Bıyığın altında görünen ağız: açıldıkça koyu ağız ve pembe dil
func drawHaydoMouth(_ g: GraphicsContext, s: PetState) {
    let h = 14 + 90 * max(0, s.mouth - 0.4)
    let w = 34 + 18 * max(0, s.mouth - 1)
    let y: CGFloat = 539
    var mouth = Path()
    mouth.move(to: pt(455 - w, y))
    mouth.addLine(to: pt(455 + w, y))
    mouth.addQuadCurve(to: pt(455 - w, y), control: pt(455, y + h))
    mouth.closeSubpath()
    g.fill(mouth, with: .color(hex(0x63252A)))
    var inside = g
    inside.clip(to: mouth)
    inside.fill(ellipse(455, y + h * 0.5, w * 0.63, h * 0.19), with: .color(hex(0xEF8972)))
    inside.fill(ellipse(443, y, 9, 7), with: .color(hex(0xFFF1CA)))
}

// MARK: - Haydo: el paleti ve çapa noktaları

extension HandPal {
    static let haydo = HandPal(skin: (0xFFD3A8, 0xF2A877), light: (0xFFE4C8, 0xFFD3A8), outline: 0xB86A3E, nail: 0xFFF0E0, tip: 0xFFFFFF, showsOutline: false)
}

extension CharFX {
    static let haydo = CharFX(motes: [0xFFD23F, 0xE0A65E, 0xD8352A, 0x35B8B0], accent: 0xFFD23F, drool: [0xD8803F, 0xFFD3A8, 0xE0566A],
        dust: 0xD9B58A, sigh: 0xFFE9D0, mouthY: 548, brain: pt(455, 220), brainX: 240...670, brainYs: 120...300, zY: 220,
        eyes: [pt(422, 449), pt(488, 449)], mouth: pt(455, 548), steamX: (342, 568), steamY: 413...452, top: 107, hand: .haydo,
        hugRest: pt(600, 615), hugPivot: pt(538, 565), hugHand: pt(558, 661), faceW: 196)
}
