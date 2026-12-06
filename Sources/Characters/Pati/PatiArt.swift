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

// MARK: - Pati (kedi yavrusu)

/// Pati paleti: krem tüy, turuncu tekir lekeler, pembe kulak içi ve tasma, altın zil, lila yün yumağı
enum CK {
    static let fur: UInt32 = 0xFFC08A, furShade: UInt32 = 0xF09A5C, ginger: UInt32 = 0xF07E34, gingerDeep: UInt32 = 0xD8641E, edge: UInt32 = 0xC9763E
    static let pink: UInt32 = 0xFFAFC4, nose: UInt32 = 0xFF7FA0, line: UInt32 = 0x6B3E2E, blush: UInt32 = 0xFF8FB0
    static let eyeTop: UInt32 = 0x2C1E4A, eyeLow: UInt32 = 0x6A5BD8, collar: UInt32 = 0xFF6FA8, bell: UInt32 = 0xFFD54A
    static let yarn: UInt32 = 0xC9A8FF, yarnDeep: UInt32 = 0x9A72F0, glow: UInt32 = 0xFF7A2A
}

/// Pati şekilleri (SVG koordinatı: ayak ortası 455,792)
enum CS {
    static let head = ellipse(455, 420, 215, 178)
    static let earL = svgPath("M262 372 Q262 236 300 168 Q368 196 420 262 Z")
    static let earR = svgPath("M648 372 Q648 236 610 168 Q542 196 490 262 Z")
    static let earInL = svgPath("M292 318 Q296 238 314 200 Q356 222 386 262 Z")
    static let earInR = svgPath("M618 318 Q614 238 596 200 Q554 222 524 262 Z")
    static let body = ellipse(455, 690, 135, 108)
    static let belly = ellipse(455, 706, 78, 70)
    static let yarn = ellipse(455, 196, 64, 64)
}

/// Kafadaki yün yumağı (beyin yerine: pano açar). Merkez 455,196; ucundan sarkan iplik sallanır.
func paintPatiYarn(_ g: GraphicsContext, t: Double) {
    g.fill(CS.yarn, with: grad(CS.yarn, [(0, 0xE4D2FF), (0.5, CK.yarn), (1, CK.yarnDeep)], from: pt(0.2, 0), to: pt(0.8, 1)))
    var yg = g
    yg.clip(to: CS.yarn)
    for (i, a) in [-50.0, -20.0, 15.0, 50.0].enumerated() {                 // sarım çizgileri
        var c = Path()
        c.move(to: pt(395, 156 + CGFloat(i) * 26))
        c.addQuadCurve(to: pt(515, 166 + CGFloat(i) * 24), control: pt(455, 124 + CGFloat(i) * 26 + CGFloat(a) * 0.3))
        yg.stroke(c, with: .color(hex(CK.yarnDeep, 0.6)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    }
    let sw = CGFloat(sin(t * 2.2)) * 12
    var tail = Path()
    tail.move(to: pt(508, 232))
    tail.addCurve(to: pt(556 + sw, 272), control1: pt(538, 240), control2: pt(528 + sw, 270))
    g.stroke(tail, with: .color(hex(CK.yarnDeep)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    g.fill(ellipse(430, 172, 16, 10, rot: -30), with: .color(.white.opacity(0.7)))
}

/// Kafanın dönüşü: yaylanır, uykuda sarkar, merakla yana yatar
func patiHead(_ g: GraphicsContext, t: Double, s: PetState) -> GraphicsContext {
    var hg = g
    let sl = s.sleep
    hg.translateBy(x: 0, y: s.headDY + s.bored * 7 + sl * (16 + CGFloat(sin(t * 1.15)) * 4) - s.yawn * 10)
    var tilt = CGFloat(sin(t * 0.8)) * 3 * (1 - sl)                        // kediler kafa yatırır
    if s.walking { tilt += sin(s.walkPhase + 0.8) * 3 }
    tilt += s.bored * 4 + sl * (8 + CGFloat(sin(t * 0.35)) * 2) + s.music * CGFloat(sin(t * .pi * 4)) * 7
    if s.grab != nil { tilt += max(-25, min(25, (s.hangLimb - s.hang) * 0.5)) }
    hg.rotate(tilt, around: pt(455, 590))
    return hg
}

func drawPati(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    let ft = CGFloat(t)
    let sl = s.sleep
    let breathe = CGFloat(sin(t * 2.4)) * 0.02 * (1 - sl) + CGFloat(sin(t * 1.15)) * 0.036 * sl
    var tilt = s.tilt + s.spin
    if s.dragging { tilt += CGFloat(sin(t * 5)) * 3 }
    if s.walking { tilt += sin(s.walkPhase) * 4 }
    if s.act == .purr && !s.dragging { tilt += CGFloat(sin(t * 60)) * 1.2 }  // mırlarken titrer
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + s.squash * 0.9 - breathe * 0.5, y: 1 - s.squash + breathe * 0.5)
    if s.act == .catStretch && !s.dragging {                                  // gerinirken alçalıp uzar
        let k = sin(seg(s.actP, 0.1, 0.85) * .pi)
        g.scaleBy(x: 1 + 0.07 * k, y: 1 - 0.12 * k)
    }
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(tilt)))
    g.translateBy(x: 0, y: 50)
    if s.walking { g.translateBy(x: 0, y: -abs(sin(s.walkPhase)) * 2.5) }
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)              // artık SVG koordinatındayız

    let panic = s.dragging || s.airborne
    let head = patiHead(g, t: t, s: s)

    if !s.airborne {
        g.fill(ellipse(455, 790, 170, 18), with: .radialGradient(Gradient(colors: [hex(0xB0703F, 0.28), hex(0xB0703F, 0)]),
                                                                center: pt(455, 790), startRadius: 0, endRadius: 170))
    }
    for (blur, alpha, spread) in [(55.0, 0.5, 16.0), (14.0, 0.28, 6.0)] as [(CGFloat, Double, CGFloat)] where !s.noGlow {
        var gl = g
        gl.addFilter(.blur(radius: blur))
        gl.opacity = alpha + 0.08 * sin(t * 2)
        let c = GraphicsContext.Shading.color(hex(mixHex(CK.glow, 0xFF2A1F, s.anger * 0.8 + s.rage * 0.2)))
        let st = StrokeStyle(lineWidth: spread, lineJoin: .round)
        gl.fill(CS.body, with: c); gl.stroke(CS.body, with: c, style: st)
        let hgl = patiHead(gl, t: t, s: s)
        for p in [CS.head, CS.earL, CS.earR] { hgl.fill(p, with: c); hgl.stroke(p, with: c, style: st) }
    }

    // ---------------- KUYRUK: gövdenin arkasında, ucu turuncu; sallanır, sinirlenince kabarır ve hızlanır
    do {
        let speed = 1.6 + 5 * Double(s.anger), amp = 28 + 20 * s.anger
        let sw = CGFloat(sin(t * speed)) * amp * 0.7 + (panic ? CGFloat(sin(t * 16)) * 20 : 0)
        var tail = Path()
        tail.move(to: pt(540, 740))
        tail.addCurve(to: pt(690 + sw, 620), control1: pt(660, 770), control2: pt(720 + sw * 0.4, 700))
        let w: CGFloat = 46 + 14 * s.anger
        g.stroke(tail, with: .color(hex(CK.furShade)), style: StrokeStyle(lineWidth: w + 8, lineCap: .round))
        g.stroke(tail, with: .color(hex(CK.fur)), style: StrokeStyle(lineWidth: w, lineCap: .round))
        var tip = g
        tip.clip(to: ellipse(690 + sw, 620, 60, 50))
        tip.stroke(tail, with: .color(hex(CK.ginger)), style: StrokeStyle(lineWidth: w, lineCap: .round))
    }

    // ---------------- AYAKLAR: tombul patiler, ayrı kalkar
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
    for (side, off) in [(-1.0, lf), (1.0, rf)] as [(CGFloat, CGFloat)] {
        var lg = g
        lg.translateBy(x: 0, y: off)
        let cx = 455 + side * 74                                              // taban ≥ 250 birim
        let paw = ellipse(cx, 768, 52, 26)
        lg.fill(paw, with: grad(paw, [(0, CK.fur), (1, CK.furShade)]))
        lg.stroke(paw, with: .color(hex(CK.edge)), lineWidth: 8)
        for dx in [-17.0, 0.0, 17.0] as [CGFloat] {
            lg.stroke(line(cx + dx, 752, cx + dx, 764), with: .color(hex(CK.edge)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
    }

    // ---------------- GÖVDE: krem tüy, açık karın, sırtta tekir çizgileri
    g.fill(CS.body, with: grad(CS.body, [(0, CK.fur), (1, CK.furShade)]))
    do {
        var bg = g
        bg.clip(to: CS.body)
        for (x, r) in [(350.0, 20.0), (560.0, -20.0)] as [(CGFloat, CGFloat)] {
            for dy in [0.0, 34.0] as [CGFloat] {
                bg.fill(ellipse(x, 640 + dy, 34, 10, rot: r), with: .color(hex(CK.ginger, 0.8)))
            }
        }
    }
    g.fill(CS.belly, with: .color(.white.opacity(0.75)))
    g.stroke(CS.body, with: .color(hex(CK.edge)), lineWidth: 8)                      // açık tüy koyu kenarla zeminden ayrılır

    // ---------------- KOLLAR: kısa, tombul; ucunda pembe yastıklı pati
    var hands: [(GraphicsContext, PetGesture)] = []
    var raised: [() -> Void] = []                       // kafa hizasına kalkan kollar kafanın önünde çizilir
    let gPump = gesturePump(s.gestureP)
    for side in [-1.0, 1.0] as [CGFloat] {
        var ag = g
        let sh = pt(455 + side * 92, 630)
        var deg = CGFloat(sin(t * 2.4 + 0.6)) * 3
        if panic && s.grab != nil {
            deg = s.hangLimb * side + CGFloat(sin(t * 14 + Double(side))) * 9
        } else if panic {
            deg = 58 + CGFloat(sin(t * 14 + Double(side))) * 22
        } else if s.rage > 0.05 {
            deg = 112 + CGFloat(sin(t * 17 + Double(side) * 1.3)) * 16
        } else if s.stomping {
            deg = side > 0 ? 104 + CGFloat(sin(t * 15)) * 18 : -12 + CGFloat(sin(t * 40)) * 2
        } else if s.anger > 0.25 {
            deg = -12 + CGFloat(sin(t * 34 + Double(side))) * 1.6 * s.anger
        } else if s.act == .groom && side > 0 && s.actP > 0.08 && s.actP < 0.88 && !panic {
            deg = s.actP < 0.55 ? 128 + CGFloat(sin(t * 10)) * 4 : 152 + CGFloat(sin(t * 7)) * 14     // patiyi yalar, sonra kulağını siler
        } else if s.act == .purr && s.actP > 0.1 && s.actP < 0.9 && !panic {
            deg = 12 + max(0, CGFloat(sin(t * 6 + (side > 0 ? .pi : 0)))) * 22                  // patileriyle yoğurur
        } else if s.act == .catStretch && s.actP > 0.1 && s.actP < 0.85 && !panic {
            deg = 96 + CGFloat(sin(Double(seg(s.actP, 0.1, 0.85)) * .pi)) * 14                   // ön patiler ileri uzanır
        } else if s.posing {
            deg = 96 + CGFloat(sin(t * 3)) * 3                                  // V pozu
        } else if s.stretching {
            deg = 62 + CGFloat(sin(t * 2.2)) * 20
        } else if s.yawn > 0.01 {
            deg = deg * (1 - s.yawn) + s.yawn * (66 + CGFloat(sin(t * 3)) * 4)
        } else if s.waving && side > 0 {
            deg = 115 + CGFloat(sin(t * 9)) * 20                              // kısa kol: açık avuç yüz hizasında
        } else if s.typing > 0.05 {
            deg = s.typing * (8 + 26 * max(0, CGFloat(sin(t * 17 + (side > 0 ? .pi : 0)))))
        } else if s.walking {
            deg = sin(s.walkPhase) * 14 * side
        }
        if sl > 0.01 && !panic { deg = deg * (1 - sl) + sl * (-6 + CGFloat(sin(t * 1.15 + Double(side))) * 2) }
        let ge: CGFloat = (!panic && s.gesture != nil && side == s.gestureSide) ? gestureEnv(s.gestureP) : 0
        if ge > 0 { deg = deg * (1 - ge) + ge * (92 + 7 * gPump) }
        let hg = hugArm(s, side: side, panic: panic)                       // sarılma: el yandakinin omzunda
        let hp = hugPose(s, side: side)
        if hg > 0 { deg = deg * (1 - hg) + hg * hp.deg }
        ag.rotate(deg * -side, around: sh)
        if hg > 0 { ag.scale(1 + 0.35 * hg, 1 + 0.35 * hg, around: sh) }
        let fistUp = !panic && ge < 0.01 && (s.rage > 0.05 || (s.stomping && side > 0))
        let waveHand = s.waving && side > 0 && !panic && ge < 0.01 && !fistUp      // el sallarken açık avuç kafanın önünde
        if waveHand { ag.scale(1.5, 1.5, around: sh) }
        else if ge > 0 { ag.scale(1 + 0.4 * ge, 1 + 0.4 * ge, around: sh) }
        let L = 1 + (hp.reach / 1.35 - 1) * hg                             // sarılmada kol omza yetişene dek uzar (kalınlaşmaz)
        let hand = pt(sh.x + side * 24 * L, sh.y + 92 * L)
        let fingers = ge > 0.3 ? s.gesture : hg > 0.3 ? .open : (fistUp ? .fist : (waveHand ? .open : nil))
        var arm = Path()
        arm.move(to: sh)
        arm.addLine(to: hand)
        let paintArm = { [ag] in
            ag.stroke(arm, with: .color(hex(CK.furShade)), style: StrokeStyle(lineWidth: 52, lineCap: .round))
            ag.stroke(arm, with: .color(hex(CK.fur)), style: StrokeStyle(lineWidth: 44, lineCap: .round))
            guard fingers == nil else { return }
            ag.fill(ellipse(hand.x, hand.y + 6, 12, 10), with: .color(hex(CK.pink)))      // pati yastığı
            for dx in [-14.0, 0.0, 14.0] as [CGFloat] {
                ag.fill(ellipse(hand.x + dx, hand.y - 8, 5.5, 5), with: .color(hex(CK.pink)))
            }
        }
        if deg > 75 && !panic { raised.append(paintArm) } else { paintArm() }
        if let kind = fingers {
            var hgc = ag
            hgc.translateBy(x: hand.x, y: hand.y)
            hgc.rotate(by: .degrees(Double(deg * side + (waveHand ? CGFloat(sin(t * 9)) * 14 : 0))))   // bilekten sallanır
            let pop = ge > 0 ? easeOutBack(seg(ge, 0.3, 0.75)) * (1 + 0.16 * gPump) : 1
            let hk: CGFloat = (ge > 0 ? 0.75 : (waveHand ? 0.78 : 0.6)) * pop
            hgc.scaleBy(x: side * hk, y: hk)
            hands.append((hgc, kind))
        }
    }

    // tasma + zil (kafanın altında, gövdenin üstünde)
    g.fill(Path(roundedRect: CGRect(x: 370, y: 574, width: 170, height: 26), cornerRadius: 13), with: .color(hex(CK.collar)))
    let bell = ellipse(455, 612, 18, 18)
    g.fill(bell, with: grad(bell, [(0, 0xFFF0A0), (1, CK.bell)]))
    g.stroke(line(441, 614, 469, 614), with: .color(hex(0xC99A1A)), lineWidth: 8)
    g.fill(ellipse(455, 622, 4, 4), with: .color(hex(0x8A6410)))

    // ---------------- KAFA: kulaklar (seğirir), yüz, tekir çizgileri, gözler, burun, ω ağız, bıyıklar
    for (side, ear, inner) in [(-1.0, CS.earL, CS.earInL), (1.0, CS.earR, CS.earInR)] as [(CGFloat, Path, Path)] {
        var eg = head
        let twitch = (sin(t * 0.7 + Double(side) * 2) > 0.97 ? CGFloat(sin(t * 40)) * 6 : 0) * (1 - sl)
        let flat = s.anger * 22 + sl * 10                                          // sinirde/uykuda kulak yatar
        eg.rotate(side * (flat + twitch), around: pt(455 + side * 120, 300))
        eg.fill(ear, with: grad(ear, [(0, CK.ginger), (1, CK.fur)]))
        eg.fill(inner, with: .color(hex(CK.pink)))
    }
    head.fill(CS.head, with: grad(CS.head, [(0, CK.fur), (0.82, CK.fur), (1, CK.furShade)]))
    head.stroke(CS.head, with: .color(hex(CK.edge)), lineWidth: 8)
    for (x, y, r) in [(420.0, 258.0, 8.0), (455.0, 252.0, 0.0), (490.0, 258.0, -8.0)] as [(CGFloat, CGFloat, CGFloat)] {
        head.fill(ellipse(x, y + 20, 10, 26, rot: r), with: .color(hex(CK.ginger, 0.9)))     // alındaki tekir çizgileri
    }
    for side in [-1.0, 1.0] as [CGFloat] {                                           // yanaklardaki çizgiler
        for dy in [0.0, 26.0] as [CGFloat] {
            head.fill(ellipse(455 + side * 196, 420 + dy, 22, 8, rot: side * -10), with: .color(hex(CK.ginger, 0.85)))
        }
    }
    if s.anger > 0.01 {
        var ag = head
        ag.clip(to: CS.head)
        let a = s.anger, top = 598 - 360 * min(1, a * 1.1)
        let full = Double(angerTintAlpha(.greatestFiniteMagnitude, anger: a, rage: s.rage))     // ortak kızarma: çamur değil kırmızı
        ag.fill(Path(CGRect(x: 230, y: top - 60, width: 450, height: 660 - top)), with: .linearGradient(
            Gradient(stops: [.init(color: hex(0xFF3B2F, 0), location: 0),
                             .init(color: hex(0xF02E27, full * 0.72), location: 0.22),
                             .init(color: hex(0xF02E27, full), location: 1)]),
            startPoint: pt(0, top - 60), endPoint: pt(0, 598)))
    }
    for x in [330.0, 580.0] as [CGFloat] {
        head.fill(ellipse(x, 492, 40, 22), with: .radialGradient(Gradient(colors: [hex(CK.blush, 0.6), hex(CK.blush, 0)]),
                                                               center: pt(x, 492), startRadius: 0, endRadius: 40))
    }
    drawPatiEyes(head, t: t, s: s, panic: panic)
    head.fill(svgPath("M440 478 Q455 472 470 478 Q466 492 455 496 Q444 492 440 478 Z"), with: .color(hex(CK.nose)))
    drawPatiMouth(head, s: s)
    for side in [-1.0, 1.0] as [CGFloat] {                                           // bıyıklar
        for (dy, ang) in [(-10.0, -8.0), (6.0, 0.0), (22.0, 9.0)] as [(CGFloat, CGFloat)] {
            let x0 = 455 + side * 118, y0 = 500 + dy
            let x1 = x0 + side * 110, y1 = y0 + ang + CGFloat(sin(t * 1.7)) * 2
            head.stroke(line(x0, y0, x1, y1), with: .color(hex(CK.line, 0.55)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
    }
    drawAngerVein(head, at: pt(600, 300), t: t, anger: s.anger)
    if sl > 0.6 && !panic {                                                          // uykuda burun balonu
        let k = (sl - 0.6) / 0.4
        let br = (10 + 26 * CGFloat(0.5 + 0.5 * sin(t * 1.15))) * k
        let c = pt(478 + br * 0.7, 486 + br * 0.3)
        let rect = CGRect(x: c.x - br, y: c.y - br, width: br * 2, height: br * 2)
        head.fill(Path(ellipseIn: rect), with: .color(hex(0xBFEAFF, 0.35)))
        head.stroke(Path(ellipseIn: rect), with: .color(hex(0xE6F7FF, 0.85)), lineWidth: 8)
    }

    raised.forEach { $0() }

    // yün yumağı: beyin gibi yaylanır, üstüne gelince parlar, tıklanınca pano açılır; öfkede fırlar
    do {
        var cg = head
        cg.translateBy(x: 0, y: s.brainDY)
        cg.rotate(s.brainTilt, around: pt(455, 250))
        if s.brainHover {
            cg.scale(1.06, 1.06, around: pt(455, 206))
            cg.stroke(CS.yarn, with: .color(hex(0xF0E4FF, 0.55 + 0.25 * sin(t * 6))), style: StrokeStyle(lineWidth: 20))
        }
        paintPatiYarn(cg, t: t)
    }
    for (hgc, kind) in hands { drawHand(hgc, kind: kind, pal: .pati) }
}

/// Kocaman parlak kedi gözleri: bakar, kırpar; uykuda ︶, pozda ^^, panikte bebek küçülür, sinirde iç köşe çatılır
func drawPatiEyes(_ g: GraphicsContext, t: Double, s: PetState, panic: Bool) {
    let cycle = 4.4
    let ph = t.truncatingRemainder(dividingBy: cycle)
    var blink: CGFloat = 1
    if s.eyesRest && !panic { blink = 0 }
    else if !panic {
        if ph < 0.16 { blink = abs(CGFloat(ph / 0.08) - 1) }
        blink = min(blink, 1 - s.yawn * 0.95, 1 - s.squint * 0.92)
    }
    let happy = s.posing && !panic
    let closed = !panic && (s.sleep > 0.5 || blink < 0.2 || happy)
    let lid = panic ? 0 : min(0.6, s.bored * 0.45 + s.sleep * 0.6)
    let lx = s.look.x * 10, ly = s.look.y * 9
    let ang = smooth01(s.anger / 0.6)
    let ink = GraphicsContext.Shading.color(hex(CK.line))
    for cx in [370.0, 540.0] as [CGFloat] {
        let side: CGFloat = cx < 455 ? -1 : 1, cy: CGFloat = 430
        if closed {
            var c = Path()
            if happy {
                c.move(to: pt(cx - 38, cy + 12)); c.addQuadCurve(to: pt(cx + 38, cy + 12), control: pt(cx, cy - 38))
            } else {
                c.move(to: pt(cx - 38, cy)); c.addQuadCurve(to: pt(cx + 38, cy), control: pt(cx, cy + 32))
            }
            g.stroke(c, with: ink, style: StrokeStyle(lineWidth: 11, lineCap: .round))
            continue
        }
        var eg = g
        eg.translateBy(x: lx * 0.4, y: ly * 0.4)
        eg.scale(1, max(0.08, blink), around: pt(cx, cy))
        var eye = ellipse(cx, cy, 42, 50)
        if ang > 0.01 {
            var cut = Path()
            cut.move(to: pt(cx - side * 60, cy - 70))
            cut.addLine(to: pt(cx + side * 60, cy - 70))
            cut.addLine(to: pt(cx + side * 60, cy - 46 + 6 * ang))
            cut.addLine(to: pt(cx - side * 60, cy - 46 + 60 * ang))
            cut.closeSubpath()
            eye = eye.subtracting(cut)
        }
        eg.fill(eye, with: grad(eye, [(0, CK.eyeTop), (0.6, CK.eyeTop), (1, CK.eyeLow)]))
        var ig = eg
        ig.clip(to: eye)
        let pk: CGFloat = panic ? 0.5 : 1
        ig.fill(ellipse(cx + lx, cy + ly, 18 * pk, 30 * pk), with: .color(hex(0x120A22)))
        ig.fill(ellipse(cx + lx - 14, cy + ly - 20, 15, 17), with: .color(.white))
        ig.fill(ellipse(cx + lx + 16, cy + ly + 18, 7, 7), with: .color(.white.opacity(0.85)))
        if lid > 0.02 {
            let top = cy - 50
            ig.fill(Path(CGRect(x: cx - 50, y: top - 10, width: 100, height: 10 + 100 * lid)), with: .color(hex(CK.fur)))
            ig.stroke(line(cx - 46, top + 100 * lid, cx + 46, top + 100 * lid), with: ink, style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
        eg.stroke(eye, with: ink, lineWidth: 5)
    }
}

/// ω ağız: kapalıyken kedi ağzı, açıldıkça altında pembe dilli küçük ağız
func drawPatiMouth(_ g: GraphicsContext, s: PetState) {
    let m = s.mouth, cy: CGFloat = 508
    let h = max(0, (m - 0.5) * 32 + max(0, m - 1) * 70)                   // 1,3'te çığlık gibi büyür
    let ink = GraphicsContext.Shading.color(hex(CK.line))
    if h >= 4 {
        let w = min(40, max(16, 20 + 10 * (m - 1) + max(0, m - 1) * 50))
        var p = Path()
        p.move(to: pt(455 - w, cy))
        p.addQuadCurve(to: pt(455 + w, cy), control: pt(455, cy - 4))
        p.addQuadCurve(to: pt(455 - w, cy), control: pt(455, cy + h * 2))
        p.closeSubpath()
        g.fill(p, with: .color(hex(0x8E2F4F)))
        var tg = g
        tg.clip(to: p)
        tg.fill(ellipse(455, cy + h * 0.95, w * 0.6, h * 0.5), with: .color(hex(CK.nose)))
    }
    var w = Path()
    w.move(to: pt(455, 496)); w.addLine(to: pt(455, cy - 4))
    w.move(to: pt(423, cy - 6))
    w.addQuadCurve(to: pt(455, cy - 4), control: pt(437, cy + 12))
    w.addQuadCurve(to: pt(487, cy - 6), control: pt(473, cy + 12))
    g.stroke(w, with: ink, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
    if s.act == .groom && s.actP > 0.1 && s.actP < 0.55 {                       // dil: patiyi yalar
        let lick = max(0, CGFloat(sin(Double(s.actP) * 60)))
        g.fill(ellipse(463, cy + 12 + lick * 10, 12, 9 + lick * 6), with: .color(hex(CK.nose)))
    }
}

// MARK: - Pati: el paleti ve çapa noktaları

extension HandPal {
    static let pati = HandPal(skin: (0xFFF4E4, 0xF6D9BC), light: (0xFFFAF2, 0xFFF4E4), outline: 0xD9A27A, nail: 0xFFAFC4, tip: 0xFFC8D6)
}

extension CharFX {
    static let pati = CharFX(motes: [0xFFB066, 0xFFAFC4, 0xC9A8FF, 0xFFF4E4], accent: 0xFF6FA8, drool: [0xFFAFC4, 0xC9A8FF, 0xFFB066],
        dust: 0xF6D9BC, sigh: 0xFFE6D2, mouthY: 508, brain: pt(455, 206), brainX: 330...580, brainYs: 150...250, zY: 220,
        eyes: [pt(370, 430), pt(540, 430)], mouth: pt(455, 510), steamX: (240, 670), steamY: 330...380, top: 150, hand: .pati,
        hugRest: pt(595, 645), hugPivot: pt(547, 630), hugHand: pt(571, 722))
}
