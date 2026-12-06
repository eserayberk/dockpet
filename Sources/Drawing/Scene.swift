import SwiftUI

/// Öfkenin gövde dönüşümü (tüm karakterler, gSize ölçeğinden sonra): sinirliyken titreme, öfke nöbetinde şişme
func moveTransform<T: Transformable>(_ g: inout T, t: Double, s: PetState) {
    let quake = CGFloat(sin(t * 53)) * max(0, s.anger - 0.5) * 2.2 + CGFloat(sin(t * 71)) * s.rage * 2.6
    g.translateBy(x: quake, y: 0)
    g.scaleBy(x: 1 + 0.12 * s.rage, y: 1 + 0.015 * s.rage)   // nöbette yana şişer; boyu neredeyse uzamaz ki uzun karakterin tepesi yükselmesin
}

/// İskelet (art bible §6): pencerenin alt ortasından gövdenin SVG koordinatına. Sıra sabittir; yüz izleri, ziyaretler ve
/// asılı duruş buna dayanır: ayak payı → kullanıcı boyutu (gSize) → öfke titremesi (moveTransform) → ezilme ve nefes
/// (`squash`) → tuhaflığın ek ezilmesi (`stretch`) → (0, −50) pt etrafında eğim (`tilt`, derece) → yukarı kalkış
/// (`lift`, pt: yürüme sekmesi) → karaktere özel dönüş ya da zıplama (`pose`, pt biriminde) → kScale → ayak ortası
/// (kSvgFootX, kSvgFootY). Tıklama testi aynı zinciri `CGAffineTransform.identity` ile kurabilir.
func skeleton<T: Transformable>(_ g: inout T, size: CGSize, t: Double, s: PetState, squash: (x: CGFloat, y: CGFloat),
                                stretch: (x: CGFloat, y: CGFloat)? = nil, tilt: CGFloat, lift: CGFloat = 0,
                                pose: (inout T) -> Void = { _ in }) {
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: squash.x, y: squash.y)
    if let stretch { g.scaleBy(x: stretch.x, y: stretch.y) }
    g.rotate(tilt, around: pt(0, -50))
    if lift != 0 { g.translateBy(x: 0, y: -lift) }
    pose(&g)
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY)
}

struct PetView: View {
    let state: PetState
    var hands = HandRecorder()
    /// Controller her karenin sonunda saati yazar: pencere tick'in hızında (FramePacer kademesi) yeniden çizilir
    @ObservedObject var clock: FramePacer
    var body: some View {
        let t = clock.t
        Canvas { g, size in
            renderScene(&g, size: size, t: t, s: state, hands: hands)
        }
    }
}

/// Gövde ve ek katmanı (arka: katmanın arkası + gövde, ön: katmanın önü; zombinin sinekleri); tutulmuşsa tutulan noktadan sarkar.
/// Pet penceresinde, sürüklenirken de tam ekran katmanında çizilir.
func drawPetBody(_ g: GraphicsContext, size: CGSize, t: Double, s: PetState, front: Bool) {
    var hung = g
    if let gp = s.grab {
        hung.translateBy(x: s.grabAt.x, y: s.grabAt.y)
        hung.rotate(by: .degrees(Double(s.hang)))
        hung.translateBy(x: -gp.x, y: -gp.y)
    }
    var fl = hung
    let layer = (s.charOverride ?? gChar).def.drawLayer
    if front { layer?(&fl, size, t, s, true); return }
    layer?(&fl, size, t, s, false)
    var body = hung
    if s.frozen > 0.01 {                                             // ziyaret: "Dur!" ile buz mavisine döner
        body.addFilter(.colorMatrix(tintMatrix(0xBFE4FF, 0.9 * s.frozen)))
    } else if s.tint > 0.01 {                                        // ziyaret: yeşile çalar / pembeleşir
        body.addFilter(.colorMatrix(tintMatrix(s.tintColor, 0.75 * smooth01(s.tint * 3))))   // ~2,3 sn tam, sonra hızla söner
    }
    drawCharacter(&body, size: size, t: t, s: s)
    drawFaceMarks(hung, size: size, t: t, s: s)
}

/// Karakteri bir renge boyar: parlaklığı (gölge, parlama) korur, rengi `c`'ye çeker; k = 0 değişmez, 1 tamamen o renk
func tintMatrix(_ c: UInt32, _ k: CGFloat) -> ColorMatrix {
    let tr = Float((c >> 16) & 0xFF) / 255, tg = Float((c >> 8) & 0xFF) / 255, tb = Float(c & 0xFF) / 255
    let k = Float(min(1, max(0, k))), b: Float = 1.3, lift: Float = 0.14    // koyulaşmasın, pastel kalsın
    var m = ColorMatrix()
    m.r1 = (1 - k) + k * tr * 0.299 * b; m.r2 = k * tr * 0.587 * b; m.r3 = k * tr * 0.114 * b; m.r5 = k * tr * lift
    m.g1 = k * tg * 0.299 * b; m.g2 = (1 - k) + k * tg * 0.587 * b; m.g3 = k * tg * 0.114 * b; m.g5 = k * tg * lift
    m.b1 = k * tb * 0.299 * b; m.b2 = k * tb * 0.587 * b; m.b3 = (1 - k) + k * tb * 0.114 * b; m.b5 = k * tb * lift
    return m
}


/// Sarılırken kolun omuz pozuna karışma oranı (yalnız yandakine bakan kol)
func hugArm(_ s: PetState, side: CGFloat, panic: Bool) -> CGFloat { !panic && side == s.hugSide ? s.hug : 0 }
/// Sarılan kolun yandaki bilinmezken açısı (aşağıdan ölçülür; 90 yatay) ve uzaması `hugPose`'un varsayılanı
let kHugDeg: CGFloat = 100

/// Sarılan kolun pozu: açı (hugHand'den dışa/yukarı dönüş, derece) ve uzama (hugHand'e göre). El ortası yandakinin
/// omzuna (`charFX(hugPartner).hugRest`) iner. Yandaki `kHugReach` uzakta durur; `guestHug` ikisini ±6·hug birbirine yaslar
/// (sallantı ikisinde aynı), bu yüzden yandakinin eğimi `tilt - 12·side·hug`. Yandaki yoksa `fallback`.
func hugPose(_ s: PetState, side: CGFloat, fallback: (deg: CGFloat, reach: CGFloat) = (kHugDeg, 1.35)) -> (deg: CGFloat, reach: CGFloat) {
    guard s.hug > 0, let partner = s.hugPartner else { return fallback }
    let me = charFX(s.charOverride ?? gChar), rest = charFX(partner).hugRest
    func mirror(_ p: CGPoint, _ k: CGFloat) -> CGPoint { pt(kSvgFootX + k * (p.x - kSvgFootX), p.y) }
    func turn(_ v: CGPoint, _ deg: CGFloat) -> CGPoint { v.applying(CGAffineTransform(rotationAngle: deg * .pi / 180)) }
    let tiltAt = pt(kSvgFootX, kSvgFootY - 50 / kScale)                 // gövde eğimi bu noktadan döner (iskelet: 0, -50 pt)
    let r = mirror(rest, -side)                                          // yandakinin bize bakan omzu, kendi çiziminde
    var v = turn(pt(r.x - tiltAt.x, r.y - tiltAt.y), s.tilt - 12 * side * s.hug)
    v = turn(pt(v.x + side * kHugReach / kScale, v.y), -s.tilt)          // bizim eğik çizim koordinatımızda
    let pivot = mirror(me.hugPivot, side), hand = mirror(me.hugHand, side)
    let tx = tiltAt.x + v.x - pivot.x, ty = tiltAt.y + v.y - pivot.y, hx = hand.x - pivot.x, hy = hand.y - pivot.y
    var deg = -side * (atan2(ty, tx) - atan2(hy, hx)) * 180 / .pi
    deg -= 360 * ((deg + 90) / 360).rounded(.down)                       // -90…270: yukarı ve içe (geniş yandakinin omzu bizim omzumuzun üstünde) > 180
    return (min(max(deg, -30), 250), min(max(hypot(tx, ty) / hypot(hx, hy), 0.3), 3.6))
}

/// Kolu omuzdan (a) ele (b) doğru boyuna `k` kat uzatır, kalınlaştırmaz; elin yeni yerini döndürür.
/// Parmaklı el bu bağlamda değil, uzatılmamış bağlamda bu noktaya çizilir (yoksa el de çekilir).
func stretchArm(_ g: inout GraphicsContext, from a: CGPoint, to b: CGPoint, by k: CGFloat) -> CGPoint {
    let r = Angle.radians(Double(atan2(b.y - a.y, b.x - a.x)))
    g.translateBy(x: a.x, y: a.y); g.rotate(by: r); g.scaleBy(x: k, y: 1); g.rotate(by: -r); g.translateBy(x: -a.x, y: -a.y)
    return pt(a.x + (b.x - a.x) * k, a.y + (b.y - a.y) * k)
}

/// Pet penceresinden gövdenin SVG koordinatına (gövdeyle birlikte ezilir, eğilir)
func bodySpace(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState, headDY: CGFloat = 0) {
    g.translateBy(x: size.width / 2, y: size.height - kFootPad)
    g.scaleBy(x: gSize, y: gSize)
    moveTransform(&g, t: t, s: s)
    g.scaleBy(x: 1 + s.squash * 0.9, y: 1 - s.squash)
    g.translateBy(x: 0, y: -50)
    g.rotate(by: .degrees(Double(s.tilt + s.spin)))
    g.translateBy(x: 0, y: 50)
    g.scaleBy(x: kScale, y: kScale)
    g.translateBy(x: -kSvgFootX, y: -kSvgFootY + headDY)
}

/// `hands`: bu geçişte çizilen parmaklı eller (geçişin başında boşalır)
func renderScene(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState, hands: HandRecorder = HandRecorder()) {
    var g = g                                                 // parçacıklar dışında her şey (pencere sıkışınca) kayar
    let world = g
    g.translateBy(x: s.slide, y: 0)
    var back = world
    drawParticles(&back, size: size, s: s, front: false)      // parçacıklar dünyada kalır
    hands.record {
        if !s.bodyInFx { drawPetBody(g, size: size, t: t, s: s, front: false) }
        var fr = world
        drawParticles(&fr, size: size, s: s, front: true)
        if !s.bodyInFx { drawPetBody(g, size: size, t: t, s: s, front: true); drawHeldBomb(world, t: t, s: s, palms: hands.openPalms) }
        // misafirin ev sahibine değen parçası onun önünde (Madam Foster'ın bastonu), gövdesi arkada kalır
        if let guest = s.guest?.s, !s.bodyInFx, let over = (guest.charOverride ?? .fallback).def.drawOverHost {
            var contact = world
            over(&contact, size, t, guest, s)
        }
        // misafir alttaki efekt katmanında: sarılan, dokunan ya da vuran eli ev sahibinin arkasında kalmasın diye burada yalnız elleri yeniden çizilir
        if let gd = s.guest, !s.bodyInFx, gd.s.hug > 0.3 || gd.s.embrace > 0.3 || gd.s.gesture != nil {
            var hg = world
            hg.translateBy(x: gd.s.origin.x - s.origin.x, y: s.origin.y - gd.s.origin.y)
            hg.clip(to: Path())                                    // gövde (ışıltı dahil) hiç görünmez
            let guestHands = HandRecorder(draws: false)
            guestHands.record { drawCharacter(&hg, size: size, t: t, s: gd.s) }
            for h in guestHands.hands { var c = world; c.transform = h.transform; drawHand(c, kind: h.kind, pal: h.pal) }
        }
    }
    if s.dizzy > 0.01 {
        // başının üstünde dönen yıldızlar
        let c = pt(size.width / 2, size.height - kFootPad - svgHeight(charFX(s.charOverride ?? gChar).top + 12) * max(0.5, 1 - 0.1 * s.dizzy))
        let rx = 34 * gSize, ry = 9 * gSize
        for i in 0..<3 {
            let a = t * 5 + Double(i) * 2.094
            let p = pt(c.x + CGFloat(cos(a)) * rx, c.y + CGFloat(sin(a)) * ry)
            let r = (4.5 + 1.5 * CGFloat(sin(a))) * max(0.6, gSize)
            g.fill(sparkle(p, r * 1.6, rot: CGFloat(a)), with: .color(hex(0xFFE36B, Double(s.dizzy))))
            g.fill(sparkle(p, r * 0.7, rot: CGFloat(a)), with: .color(.white.opacity(Double(s.dizzy))))
        }
    }
    if s.camFlash > 0.01 {
        let c = pt(size.width / 2, size.height - kFootPad - svgHeight(450))
        let r = max(size.width, size.height)
        g.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [.white.opacity(Double(s.camFlash) * 0.95), .white.opacity(Double(s.camFlash) * 0.25), .white.opacity(0)]),
            center: c, startRadius: 0, endRadius: r * 0.7))
    }
    var hg = g
    drawHint(&hg, size: size, s: s)
    var mg = g
    drawMenu(&mg, size: size, t: t, s: s)
}

/// Zombinin tepesindeki küçük ipucu etiketi
func drawHint(_ g: inout GraphicsContext, size: CGSize, s: PetState) {
    guard let txt = s.hint, s.menuT < 0.01 else { return }
    let text = g.resolve(Text(txt).font(.system(size: 10.5, weight: .semibold, design: .rounded)).foregroundColor(.white))
    let ts = text.measure(in: CGSize(width: 240, height: 40))
    let lp = pt(size.width / 2, size.height - kFootPad - svgHeight(charFX(s.charOverride ?? gChar).top) - 16)   // karakterin tepesinde
    let pill = Path(roundedRect: CGRect(x: lp.x - ts.width / 2 - 9, y: lp.y - ts.height / 2 - 3,
                                        width: ts.width + 18, height: ts.height + 6),
                    cornerRadius: (ts.height + 6) / 2)
    var lg = g
    lg.addFilter(.shadow(color: .black.opacity(0.4), radius: 4, x: 0, y: 2))
    lg.fill(pill, with: .color(hex(0x1E1A2E, 0.95)))
    g.stroke(pill, with: .color(hex(s.hintColor, 0.8)), lineWidth: 1)
    g.draw(text, at: lp, anchor: .center)
}
