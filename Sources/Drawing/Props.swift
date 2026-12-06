import SwiftUI

func drawFly(_ g: GraphicsContext, at c: CGPoint, t: Double, scale k: CGFloat = 1) {
    let flick = 0.5 + 0.4 * abs(sin(t * 70))
    g.fill(ellipse(c.x - 8 * k, c.y - 16 * k, 15 * k, 9 * k, rot: -30), with: .color(.white.opacity(flick)))
    g.fill(ellipse(c.x + 6 * k, c.y - 17 * k, 14 * k, 8 * k, rot: 20), with: .color(.white.opacity(flick * 0.8)))
    g.fill(ellipse(c.x, c.y, 15 * k, 11 * k), with: .color(hex(0x2B2A33)))
    g.fill(ellipse(c.x + 11 * k, c.y - 2 * k, 7 * k, 7 * k), with: .color(hex(0x8E1F2F)))
}

/// Bomba oyunu: siyah bomba, fitil `fuse` kadar kalmış, ucunda kıvılcım; son saniyelerde kızarıp yanıp söner.
/// Nokta biriminde, merkez (0,0), y aşağı.
func drawBomb(_ g: GraphicsContext, fuse: CGFloat, t: Double) {
    var fz = Path()
    fz.move(to: pt(2, -13))
    fz.addQuadCurve(to: pt(13, -24), control: pt(2, -24))
    let f = fz.trimmedPath(from: 0, to: max(0.04, fuse))
    g.stroke(f, with: .color(hex(0xC9A57A)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
    let body = ellipse(0, 0, 11, 11)
    g.fill(body, with: .radialGradient(Gradient(colors: [hex(0x5A5868), hex(0x15141C)]), center: pt(-4, -4), startRadius: 1, endRadius: 15))
    if fuse < 0.35 {                                                         // son saniyeler: kızarır
        // gittikçe hızlanır (14 → 34 rad/sn): faz, frekansın geçen süre e üstündeki integrali. sin(t * (14 + …)) her karede sıçrardı
        let e = Double(1 - fuse) * kBombTime
        let a = (0.5 + 0.5 * sin(14 * e + 10 * e * e / kBombTime)) * Double(1 - fuse / 0.35) * 0.75
        g.fill(body, with: .color(hex(0xFF3A1E, a)))
    }
    g.fill(Path(roundedRect: CGRect(x: -4, y: -14.5, width: 8, height: 5), cornerRadius: 1.5), with: .color(hex(0x8A8898)))
    g.fill(ellipse(-4.5, -4.5, 3.4, 2.2, rot: -35), with: .color(.white.opacity(0.55)))
    guard let tip = f.currentPoint else { return }
    let fl = 3.2 + 1.2 * CGFloat(sin(t * 31))
    for (r, c) in [(fl * 1.6, 0xFF8A3D), (fl, 0xFFE36B), (fl * 0.45, 0xFFFFFF)] as [(CGFloat, UInt32)] {
        g.fill(ellipse(tip.x, tip.y, r, r), with: .color(hex(c, c == 0xFF8A3D ? 0.6 : 1)))
    }
    for i in 0..<4 {                                                          // kıvılcım çizgileri
        let a = t * 9 + Double(i) * .pi / 2
        g.stroke(line(tip.x, tip.y, tip.x + CGFloat(cos(a)) * fl * 2.2, tip.y + CGFloat(sin(a)) * fl * 2.2),
                 with: .color(hex(0xFFE36B)), lineWidth: 1)
    }
}

/// Açık avuçların (`HandRecorder.openPalms`) parmak uçları, çizim ortasından (`center`, pt) `dir` yönünde en fazla ne kadar uzanıyor
func openPalmReach(_ palms: [CGAffineTransform], dir: CGFloat, center: CGFloat) -> CGFloat? {
    palms.flatMap { t in [pt(-45, -50), pt(45, -50)].map { ($0.applying(t).x - center) * dir } }.max()
}

/// Avuçta seken bomba (pet penceresinde): o geçişte çizilen açık avucun (`palms`) üstünden `lift` pt kalkar
func drawHeldBomb(_ g: GraphicsContext, t: Double, s: PetState, palms: [CGAffineTransform]) {
    guard let b = s.bomb, s.grab == nil,
          let palm = palms.map({ pt(0, -50).applying($0) }).max(by: { $0.x * b.side < $1.x * b.side }) else { return }
    let k = max(0.6, gSize)
    var g = g
    g.transform = .identity
    g.translateBy(x: palm.x, y: palm.y - (12 + b.lift) * k)
    g.scaleBy(x: k * 1.15, y: k * 1.15)
    drawBomb(g, fuse: b.fuse, t: t)
}

/// Ziyarette misafirin getirdiği nesne (tam ekran katmanında; p ekran koordinatı: kutunun tabanı / pastanın merkezi)
struct VisitProp {
    /// Nesnenin kimliği; çizimi sahibinin dosyasında (`CharacterDef.props`)
    struct Kind: Hashable {
        let rawValue: String
        init(_ rawValue: String) { self.rawValue = rawValue }
        static let gift = Kind("gift")
        static let pie = Kind("pie")
        static let bomb = Kind("bomb")
    }
    var kind: Kind
    var p: CGPoint
    var rot: CGFloat = 0
    var radius: CGFloat = 0        // Dev Kalp’in o karedeki yarıçapı (1× pt)
    var tether: CGPoint?
    var open: CGFloat = 0          // hediye: kapağın açılması 0 … 1
    var alpha: CGFloat = 1
}

func drawVisitProp(_ g: GraphicsContext, _ pr: VisitProp, size: CGSize, o: CGPoint) {
    var g = g
    g.opacity = Double(pr.alpha)
    g.translateBy(x: pr.p.x - o.x, y: size.height - (pr.p.y - o.y))
    if let hand = pr.tether {
        let dx = hand.x - pr.p.x, dy = pr.p.y - hand.y
        var rope = Path()
        rope.move(to: .zero)
        rope.addQuadCurve(to: pt(dx, dy), control: pt(dx * 0.5, dy * 0.5 + min(18 * gSize, abs(dx) * 0.2)))
        g.stroke(rope, with: .color(hex(0xBD844A)), lineWidth: 2 * gSize)
    }
    g.scaleBy(x: max(0.6, gSize), y: max(0.6, gSize))
    g.rotate(by: .degrees(Double(pr.rot)))
    kVisitPropPainters[pr.kind]?(g, pr)
}

typealias VisitPropPainter = (GraphicsContext, VisitProp) -> Void

/// Bütün nesnelerin çizimi; ilk kullanımda karakter tablolarından kurulur
let kVisitPropPainters: [VisitProp.Kind: VisitPropPainter] = CharKind.allCases.reduce(into: [.gift: paintGiftProp, .pie: paintPieProp, .bomb: paintBombProp]) { all, k in
    all.merge(k.def.props) { a, _ in a }
}

func paintGiftProp(_ g: GraphicsContext, _ pr: VisitProp) {
    let yellow = GraphicsContext.Shading.color(hex(0xFFD84A))
    let box = Path(roundedRect: CGRect(x: -15, y: -24, width: 30, height: 24), cornerRadius: 3)
    g.fill(box, with: .linearGradient(Gradient(colors: [hex(0xFF7CC0), hex(0xD9408A)]), startPoint: pt(0, -24), endPoint: pt(0, 0)))
    g.fill(Path(CGRect(x: -3, y: -24, width: 6, height: 24)), with: yellow)
    var lg = g
    lg.translateBy(x: pr.open * 20, y: -pr.open * 46)                     // kapak fırlar
    lg.rotate(by: .degrees(Double(pr.open * 75)))
    lg.fill(Path(roundedRect: CGRect(x: -17, y: -30, width: 34, height: 8), cornerRadius: 3), with: .color(hex(0xFF9ED2)))
    lg.fill(Path(CGRect(x: -3, y: -30, width: 6, height: 8)), with: yellow)
    lg.fill(ellipse(-6, -33, 6, 4, rot: -20), with: yellow)
    lg.fill(ellipse(6, -33, 6, 4, rot: 20), with: yellow)
    lg.fill(ellipse(0, -32, 2.6, 2.6), with: .color(hex(0xE0A814)))
}

func paintPieProp(_ g: GraphicsContext, _ pr: VisitProp) {
    g.fill(ellipse(0, 3, 15, 5.5), with: .color(hex(0xD99A4A)))           // hamur
    g.fill(ellipse(0, -1, 13.5, 7), with: .color(hex(0xFFF6E8)))          // krema
    for i in 0..<5 { g.fill(ellipse(-10 + CGFloat(i) * 5, -5, 3.4, 3), with: .color(hex(0xFFFBF3))) }
    g.fill(ellipse(0, -9, 3.6, 3.6), with: .color(hex(0xE8304A)))         // kiraz
}

/// bomba oyunu (fitili tam)
func paintBombProp(_ g: GraphicsContext, _ pr: VisitProp) {
    drawBomb(g, fuse: 1, t: gRenderingPreviews ? 1 : CACurrentMediaTime())     // --render: saat sabit, önizleme her çalıştırmada aynı
}
