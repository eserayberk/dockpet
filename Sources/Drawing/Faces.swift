import SwiftUI

/// Ortak göz ve ağzın şekilleri (`drawEyes`, `drawMouth`: zombi ve Mochi)
private enum FaceShape {
    static let eyeL = Path(roundedRect: CGRect(x: 296, y: 262, width: 60, height: 144), cornerRadius: 30)
    static let eyeR = Path(roundedRect: CGRect(x: 550, y: 262, width: 60, height: 144), cornerRadius: 30)
    static let mouth = svgPath("M282 425 L628 430 Q641 431 640 445 C634 528 560 582 455 582 C348 582 274 525 268 440 Q267 425 282 425 Z")
    static let tongue = svgPath("M350 600 C350 540 392 506 430 510 C442 511 450 518 456 526 C462 518 472 511 486 510 C528 508 562 540 562 600 Z")
    static let toothL = svgPath("M303 410 L395 410 L395 452 Q395 464 383 464 L315 464 Q303 464 303 452 Z")
    static let toothR = svgPath("M500 412 L592 412 L592 454 Q592 466 580 466 L512 466 Q500 466 500 454 Z")
}

/// Gözler: kırpar, fareye bakar, panikte titrer; sıkılınca kapak iner, uykuda kapanır (zombi ve jöle ortak)
/// `look`: bakış (verilmezse `s.look`; Mochi bölünürken iki kopyaya ayrı bakış verir)
func drawEyes(_ hg: GraphicsContext, t: Double, s: PetState, look: CGPoint? = nil, panic: Bool, lidColor: UInt32, face: UInt32 = 0x9CCC3C,
              browColor: UInt32 = 0x2E5A12, lidEdge: UInt32 = 0x4D8F22) {
    let sl = s.sleep, look = look ?? s.look
    let cycle = 4.6
    let ph = t.truncatingRemainder(dividingBy: cycle)
    var blink: CGFloat = 1
    if s.eyesRest && !panic {
        blink = 0.08                                                  // gözler kapalı, dinleniyor
    } else if !panic {
        if ph < 0.16 { blink = max(0.08, abs(CGFloat(ph / 0.08) - 1)) }
        if Int(t / cycle) % 3 == 0 && ph > 0.3 && ph < 0.46 { blink = max(0.08, abs(CGFloat((ph - 0.3) / 0.08) - 1)) }
        blink = min(blink, max(0.08, 1 - s.yawn * 0.95))              // esnerken gözler sıkılır
        blink = min(blink, max(0.08, 1 - s.squint * 0.92))            // hapşırık öncesi
    }
    let asleep = !panic && sl > 0.5
    let lid = panic ? 0 : min(0.62, s.bored * 0.48 + sl * 0.62)       // göz kapağı ne kadar inik
    let shake: CGFloat = panic ? CGFloat(sin(t * 47)) * 4 : 0
    let ex = look.x * 9 + shake
    let ey = look.y * 10
    let wide: CGFloat = panic ? 1.08 : 1
    for (eye, hx) in [(FaceShape.eyeL, 331.0), (FaceShape.eyeR, 575.0)] as [(Path, CGFloat)] {
        let r = eye.boundingRect
        if asleep {
            // uyku: kapalı göz kavisi (︶)
            var c = Path()
            c.move(to: pt(r.minX + 6, r.midY - 4))
            c.addQuadCurve(to: pt(r.maxX - 6, r.midY - 4), control: pt(r.midX, r.midY + 34))
            hg.stroke(c, with: .color(hex(0x3B1773)), style: StrokeStyle(lineWidth: 15, lineCap: .round))
            continue
        }
        var eg = hg
        let cx = r.midX
        eg.translateBy(x: ex, y: ey)
        eg.scale(wide, blink * wide, around: pt(cx, 334))
        eg.fill(eye, with: grad(eye, [(0, 0x5A2AA6), (1, 0x3B1773)]))
        let ang = smooth01(s.anger / 0.6)
        if blink > 0.4 {
            eg.fill(ellipse(hx + look.x * 6, 288 + max(0, look.y) * 14 + lid * 40 + ang * 34, 10, 15),
                    with: .color(hex(mixHex(0xDCCBFF, 0xFF4A3A, smooth01((s.anger - 0.5) / 0.3)))))
        }
        if ang > 0.01 && blink > 0.3 {
            // çatık kaş: iç köşe aşağı iner, göz kapağı çapraz kesilir
            let inner: CGFloat = hx < 455 ? r.maxX : r.minX, outer: CGFloat = hx < 455 ? r.minX : r.maxX
            let dir: CGFloat = inner > outer ? 1 : -1
            let yo = r.minY + r.height * 0.04 * ang - 6, yi = r.minY + r.height * 0.44 * ang
            let m = (yi - yo) / (inner - outer)
            var lg = eg
            lg.clip(to: eye)
            var cut = Path()
            cut.move(to: pt(outer - dir * 30, r.minY - 40))
            cut.addLine(to: pt(inner + dir * 30, r.minY - 40))
            cut.addLine(to: pt(inner + dir * 30, yi + m * dir * 30))
            cut.addLine(to: pt(outer - dir * 30, yo - m * dir * 30))
            cut.closeSubpath()
            let skin = mixHex(lidColor, face, 0.55)                           // gözün üstündeki yüz rengi
            lg.fill(cut, with: .color(hex(mixHex(skin, 0xF02E27, angerTintAlpha(r.minY + 30, anger: s.anger, rage: s.rage)))))
            var brow = Path()
            brow.move(to: pt(outer - dir * 12, yo - 6 - 4 * ang))
            brow.addQuadCurve(to: pt(inner + dir * 14, yi + 2), control: pt((outer + inner) / 2, (yo + yi) / 2 - 10 * ang))
            eg.stroke(brow, with: .color(hex(browColor, Double(min(1, ang * 1.6)))), style: StrokeStyle(lineWidth: 18, lineCap: .round))
        }
        if lid > 0.02 && blink > 0.3 {
            // yarı inik göz kapağı (sıkılmış / uykulu)
            let ly = r.minY - 10 + (r.height + 10) * lid
            var lg = eg
            lg.clip(to: eye)
            lg.fill(Path(CGRect(x: r.minX - 20, y: r.minY - 30, width: r.width + 40, height: ly - r.minY + 30)),
                    with: .color(hex(lidColor)))
            var edge = Path()
            edge.move(to: pt(r.minX - 4, ly + 4))
            edge.addQuadCurve(to: pt(r.maxX + 4, ly + 4), control: pt(r.midX, ly - 6))
            lg.stroke(edge, with: .color(hex(lidEdge)), style: StrokeStyle(lineWidth: 11, lineCap: .round))
        }
    }

}

/// Ağız: çene açılıp kapanır (dişler üstte sabit, dil çeneyle iner)
func drawMouth(_ hg: GraphicsContext, s: PetState) {
    do {
        let m = s.mouth
        let top: CGFloat = 428
        let jaw = CGAffineTransform(translationX: 0, y: top).scaledBy(x: 1, y: m).translatedBy(x: 0, y: -top)
        let mouth = FaceShape.mouth.applying(jaw)
        hg.fill(mouth, with: grad(mouth, [(0, 0x4F0A34), (1, 0x6D0F45)]))
        var mg = hg
        mg.clip(to: mouth)
        var tg = mg
        tg.translateBy(x: 0, y: (582 - top) * (m - 1))
        tg.fill(FaceShape.tongue, with: .color(hex(0xA3155C)))
        mg.fill(FaceShape.toothL, with: grad(FaceShape.toothL, [(0, 0xF6EFB4), (1, 0xE3D88C)]))
        mg.fill(FaceShape.toothR, with: grad(FaceShape.toothR, [(0, 0xF6EFB4), (1, 0xE3D88C)]))
    }
}

/// 💢 öfke damarı: alnın köşesinde zonklar (sinirliyken)
func drawAngerVein(_ g: GraphicsContext, at c: CGPoint, t: Double, anger: CGFloat) {
    guard anger > 0.45 else { return }
    let k = smooth01((anger - 0.45) / 0.2) * (1 + 0.14 * CGFloat(sin(t * 11)))
    var vg = g
    vg.scale(k, k, around: c)
    var v = Path()
    for (dx, dy) in [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)] as [(CGFloat, CGFloat)] {
        v.move(to: pt(c.x + dx * 7, c.y + dy * 30))
        v.addQuadCurve(to: pt(c.x + dx * 30, c.y + dy * 7), control: pt(c.x + dx * 9, c.y + dy * 9))
    }
    vg.stroke(v, with: .color(hex(0x7A0F14, 0.5)), style: StrokeStyle(lineWidth: 15, lineCap: .round))
    vg.stroke(v, with: .color(hex(0xFF2A2A)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
}

/// İri anime gözleri (Aira ve Chibi, renkleri kendileri verir): bakar, kırpar (kırparken kapalı kavis), sıkılınca kapak iner, pozda ^^ güler
func drawAnimeEyes(_ g: GraphicsContext, t: Double, s: PetState, panic: Bool, lash: UInt32, lidColor: UInt32,
                   iris: (UInt32, UInt32, UInt32)) {
    let cycle = 4.6
    let ph = t.truncatingRemainder(dividingBy: cycle)
    var blink: CGFloat = 1
    if s.eyesRest && !panic {
        blink = 0
    } else if !panic {
        if ph < 0.16 { blink = abs(CGFloat(ph / 0.08) - 1) }
        if Int(t / cycle) % 3 == 0 && ph > 0.3 && ph < 0.46 { blink = abs(CGFloat((ph - 0.3) / 0.08) - 1) }
        blink = min(blink, 1 - s.yawn * 0.95, 1 - s.squint * 0.92)
    }
    let happy = s.posing && !panic
    let closed = !panic && (s.sleep > 0.5 || blink < 0.2 || happy)
    let lid = panic ? 0 : min(0.6, s.bored * 0.45 + s.sleep * 0.6)
    let shake: CGFloat = panic ? CGFloat(sin(t * 47)) * 4 : 0
    let lx = s.look.x * 10 + shake, ly = s.look.y * 9
    let lashStyle = StrokeStyle(lineWidth: 14, lineCap: .round)
    for cx in [365.0, 545.0] as [CGFloat] {
        let side: CGFloat = cx < 455 ? -1 : 1, cy: CGFloat = 432
        if closed {
            var c = Path()
            if happy {
                c.move(to: pt(cx - 44, cy + 12))                              // ^ gülen göz
                c.addQuadCurve(to: pt(cx + 44, cy + 12), control: pt(cx, cy - 46))
            } else {
                c.move(to: pt(cx - 46, cy))                                   // ︶ kapalı göz
                c.addQuadCurve(to: pt(cx + 46, cy), control: pt(cx, cy + 40))
                g.stroke(line(cx + side * 44, cy + 2, cx + side * 60, cy - 10), with: .color(hex(lash)),
                         style: StrokeStyle(lineWidth: 9, lineCap: .round))
            }
            g.stroke(c, with: .color(hex(lash)), style: StrokeStyle(lineWidth: 13, lineCap: .round))
            continue
        }
        var eg = g
        let wide: CGFloat = panic ? 1.08 : 1
        eg.translateBy(x: lx * 0.4, y: ly * 0.4)
        eg.scale(wide, max(0.08, blink) * wide, around: pt(cx, cy))
        let white = ellipse(cx, cy, 50, 64)
        eg.fill(white, with: .color(.white))
        var ig = eg
        ig.clip(to: white)
        let ix = cx + lx, iy = cy + 6 + ly
        let irisPath = ellipse(ix, iy, 42, 56)
        ig.fill(irisPath, with: grad(irisPath, [(0, iris.0), (0.55, iris.1), (1, iris.2)]))
        let pk: CGFloat = panic ? 0.55 : 1                                    // panikte göz bebeği küçülür
        ig.fill(ellipse(ix, iy + 4, 19 * pk, 26 * pk), with: .color(hex(0x2A1252, 0.9)))
        ig.fill(ellipse(ix - 15, iy - 22, 14, 18, rot: -15), with: .color(.white.opacity(0.95)))
        ig.fill(ellipse(ix + 16, iy + 22, 7, 7), with: .color(.white.opacity(0.85)))
        let eyeTop = cy - 64, lidY = eyeTop - 8 + 136 * lid
        if lid > 0.02 {
            ig.fill(Path(CGRect(x: cx - 60, y: eyeTop - 20, width: 120, height: lidY - eyeTop + 20)), with: .color(hex(lidColor)))
        }
        // üst kirpik gözün üst kenarını sarar, kapakla iner; dış köşede kalkık kirpik
        var lidPath = Path()
        if lid > 0.02 {
            lidPath.move(to: pt(cx - 52, lidY + 8))
            lidPath.addQuadCurve(to: pt(cx + 52, lidY + 8), control: pt(cx, lidY - 8))
        } else {
            lidPath.move(to: pt(cx - 50, cy - 20))
            lidPath.addQuadCurve(to: pt(cx + 50, cy - 20), control: pt(cx, eyeTop - 32))
        }
        eg.stroke(lidPath, with: .color(hex(lash)), style: lashStyle)
        let fy = lid > 0.02 ? lidY + 6 : cy - 22
        eg.stroke(line(cx + side * 48, fy, cx + side * 66, fy - 16), with: .color(hex(lash)),
                  style: StrokeStyle(lineWidth: 10, lineCap: .round))
    }
}
