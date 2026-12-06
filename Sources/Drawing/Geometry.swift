import SwiftUI

/// Kalp şekli (merkez c, yarıçap r)
func heartShape(_ c: CGPoint, _ r: CGFloat) -> Path {
    var p = Path()
    p.addEllipse(in: CGRect(x: c.x - r, y: c.y - r * 0.9, width: r * 1.1, height: r * 1.1))
    p.addEllipse(in: CGRect(x: c.x - r * 0.1, y: c.y - r * 0.9, width: r * 1.1, height: r * 1.1))
    p.move(to: pt(c.x - r * 0.95, c.y - r * 0.15)); p.addLine(to: pt(c.x + r * 0.95, c.y - r * 0.15)); p.addLine(to: pt(c.x, c.y + r))
    p.closeSubpath()
    return p
}

func smooth01(_ x: CGFloat) -> CGFloat { let u = min(1, max(0, x)); return u * u * (3 - 2 * u) }
func seg(_ p: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat { min(1, max(0, (p - a) / (b - a))) }

// MARK: - Yardımcılar

func hex(_ v: UInt32, _ a: Double = 1) -> Color {
    Color(.sRGB,
          red: Double((v >> 16) & 0xFF) / 255,
          green: Double((v >> 8) & 0xFF) / 255,
          blue: Double(v & 0xFF) / 255,
          opacity: a)
}

func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

/// Öfke kızarmasının yüzde belli bir yükseklikteki (SVG y) örtme oranı: yüzü boyayan gradyanın aynısı
func angerTintAlpha(_ y: CGFloat, anger a: CGFloat, rage r: CGFloat) -> CGFloat {
    guard a > 0.01 else { return 0 }
    let top = 610 - 400 * min(1, a * 1.1)
    let y0 = top - 60, y1 = y0 + 0.22 * (620 - y0), y2: CGFloat = 620
    let a1 = min(0.9, 0.75 * a + 0.12 * r), a2 = min(0.95, 1.05 * a + 0.12 * r)
    if y <= y0 { return 0 }
    if y <= y1 { return a1 * (y - y0) / (y1 - y0) }
    return a1 + (a2 - a1) * min(1, (y - y1) / (y2 - y1))
}

/// İki rengi karıştırır (t = 0 → a, 1 → b)
func mixHex(_ a: UInt32, _ b: UInt32, _ t: CGFloat) -> UInt32 {
    let k = min(1, max(0, t))
    func ch(_ v: UInt32, _ sh: UInt32) -> CGFloat { CGFloat((v >> sh) & 0xFF) }
    func mix(_ sh: UInt32) -> UInt32 { UInt32((ch(a, sh) * (1 - k) + ch(b, sh) * k).rounded()) << sh }
    return mix(16) | mix(8) | mix(0)
}

/// Basit SVG path ayrıştırıcı (M L Q C Z, mutlak)
func svgPath(_ d: String) -> Path {
    var tokens: [String] = []
    var cur = ""
    for ch in d {
        if ch.isLetter {
            if !cur.isEmpty { tokens.append(cur); cur = "" }
            tokens.append(String(ch))
        } else if ch == " " || ch == "," || ch == "\n" {
            if !cur.isEmpty { tokens.append(cur); cur = "" }
        } else if ch == "-" && !cur.isEmpty {
            tokens.append(cur); cur = "-"
        } else {
            cur.append(ch)
        }
    }
    if !cur.isEmpty { tokens.append(cur) }

    var p = Path()
    var i = 0
    var cmd = "M"
    func n() -> CGFloat { defer { i += 1 }; return CGFloat(Double(tokens[i]) ?? 0) }
    while i < tokens.count {
        if let c = tokens[i].first, c.isLetter {
            cmd = tokens[i]; i += 1
            if cmd == "Z" || cmd == "z" { p.closeSubpath(); continue }
        }
        switch cmd {
        case "M": p.move(to: pt(n(), n())); cmd = "L"
        case "L": p.addLine(to: pt(n(), n()))
        case "Q": let c = pt(n(), n()); p.addQuadCurve(to: pt(n(), n()), control: c)
        case "C": let c1 = pt(n(), n()); let c2 = pt(n(), n()); p.addCurve(to: pt(n(), n()), control1: c1, control2: c2)
        default: i += 1
        }
    }
    return p
}

func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat, rot: CGFloat = 0) -> Path {
    let e = Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
    if rot == 0 { return e }
    let t = CGAffineTransform(translationX: cx, y: cy).rotated(by: rot * .pi / 180).translatedBy(x: -cx, y: -cy)
    return e.applying(t)
}

func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) -> Path {
    var p = Path(); p.move(to: pt(x1, y1)); p.addLine(to: pt(x2, y2)); return p
}

/// objectBoundingBox birimli doğrusal gradyan (SVG x1,y1 → x2,y2)
func grad(_ path: Path, _ stops: [(Double, UInt32)], from a: CGPoint = pt(0, 0), to b: CGPoint = pt(0, 1)) -> GraphicsContext.Shading {
    let r = path.boundingRect
    return .linearGradient(
        Gradient(stops: stops.map { .init(color: hex($0.1), location: $0.0) }),
        startPoint: pt(r.minX + a.x * r.width, r.minY + a.y * r.height),
        endPoint: pt(r.minX + b.x * r.width, r.minY + b.y * r.height))
}

/// Dönüşüm zinciri hem çizim bağlamına hem düz matrise uygulanabilsin: tıklama testi, çizimin kullandığı fonksiyonu
/// `CGAffineTransform.identity` ile çağırıp aynı dönüşümü bulur (çizim sırasında hiçbir şey kaydedilmez)
protocol Transformable {
    mutating func translateBy(x: CGFloat, y: CGFloat)
    mutating func scaleBy(x: CGFloat, y: CGFloat)
    mutating func rotate(by angle: Angle)
}

extension GraphicsContext: Transformable {}

extension CGAffineTransform: Transformable {
    mutating func translateBy(x: CGFloat, y: CGFloat) { self = translatedBy(x: x, y: y) }
    mutating func scaleBy(x: CGFloat, y: CGFloat) { self = scaledBy(x: x, y: y) }
    mutating func rotate(by angle: Angle) { self = rotated(by: angle.radians) }
}

extension Transformable {
    /// (x, y) etrafında döndür
    mutating func rotate(_ deg: CGFloat, around c: CGPoint) {
        translateBy(x: c.x, y: c.y)
        rotate(by: .degrees(Double(deg)))
        translateBy(x: -c.x, y: -c.y)
    }
    mutating func scale(_ sx: CGFloat, _ sy: CGFloat, around c: CGPoint) {
        translateBy(x: c.x, y: c.y)
        scaleBy(x: sx, y: sy)
        translateBy(x: -c.x, y: -c.y)
    }
}

/// Kapalı, yumuşak eğri (Catmull-Rom → kübik Bezier)
func smoothClosed(_ p: [CGPoint]) -> Path {
    var path = Path()
    let n = p.count
    guard n > 2 else { return path }
    path.move(to: p[0])
    for i in 0..<n {
        let p0 = p[(i - 1 + n) % n], p1 = p[i], p2 = p[(i + 1) % n], p3 = p[(i + 2) % n]
        let c1 = pt(p1.x + (p2.x - p0.x) / 6, p1.y + (p2.y - p0.y) / 6)
        let c2 = pt(p2.x - (p3.x - p1.x) / 6, p2.y - (p3.y - p1.y) / 6)
        path.addCurve(to: p2, control1: c1, control2: c2)
    }
    path.closeSubpath()
    return path
}
