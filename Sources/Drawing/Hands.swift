import SwiftUI

// MARK: - Eller ve el hareketleri

enum PetGesture: String, CaseIterable { case nah, finger, fist, open, point }      // open: açık avuç · point: işaret parmağı (dürtme)

/// El hareketinin zarfı: 0-0.15 kalkar, 0.85-1 iner
func gestureEnv(_ p: CGFloat) -> CGFloat { smooth01(p / 0.15) * (1 - smooth01(seg(p, 0.85, 1))) }
/// Tutuş sırasında ileri geri "al bunu" itişleri
func gesturePump(_ p: CGFloat) -> CGFloat { p > 0.18 && p < 0.85 ? abs(sin((p - 0.18) * .pi * 6.5)) : 0 }

/// Elin renkleri: ten (üst → alt), açık ten (parmak ucu), kontur, tırnak
struct HandPal {
    let skin: (UInt32, UInt32), light: (UInt32, UInt32), outline: UInt32, nail: UInt32, tip: UInt32
    var showsOutline = true
}

/// Bir çizim geçişinde `drawHand`'in çizdiği parmaklı eller. renderScene geçiş boyunca kurar (`record`), geçiş bitince
/// kendiliğinden kalkar: karakterlerin çizim fonksiyonları global bir şeye yazmaz. Pet penceresinin kaydını controller
/// tutar (pencere itme oyunu avucun yerini son çizilen geçişten okur).
final class HandRecorder {
    struct Hand { let transform: CGAffineTransform, kind: PetGesture, pal: HandPal }
    /// `record` süresince kurulu kayıt; dışında nil (drawHand o zaman yalnız çizer)
    private(set) static var current: HandRecorder?
    /// false: eller çizilmez, yalnız kaydedilir (misafirin elleri sonra ev sahibinin önüne çizilir)
    let draws: Bool
    fileprivate(set) var hands: [Hand] = []
    init(draws: Bool = true) { self.draws = draws }
    /// O geçişte çizilen açık avuçlar: bomba oyununda bomba avucun üstünde seker, pencere itmede avuç kenara değer
    var openPalms: [CGAffineTransform] { hands.filter { $0.kind == .open }.map(\.transform) }
    /// Kaydı boşaltır ve `body` süresince kurar (iç içe kurulursa içteki geçerli, sonra dıştaki geri gelir)
    func record(_ body: () -> Void) {
        hands = []
        let outer = HandRecorder.current
        HandRecorder.current = self
        defer { HandRecorder.current = outer }
        body()
    }
}

/// Parmaklı el (SVG birimi, orijin avuç ortası, parmaklar yukarı). Sağ el çizilir; sol el için x aynalanır.
func drawHand(_ g: GraphicsContext, kind: PetGesture, pal: HandPal) {
    if let log = HandRecorder.current {
        log.hands.append(.init(transform: g.transform, kind: kind, pal: pal))
        if !log.draws { return }
    }
    let skin = Gradient(colors: [hex(pal.skin.0), hex(pal.skin.1)])
    let lightG = Gradient(colors: [hex(pal.light.0), hex(pal.light.1)])
    let outline = GraphicsContext.Shading.color(hex(pal.outline))
    func part(_ p: Path, light: Bool = false) {
        if light {
            g.fill(p, with: .linearGradient(lightG, startPoint: pt(0, -60), endPoint: pt(0, -20)))
        } else {
            g.fill(p, with: .linearGradient(skin, startPoint: pt(0, -115), endPoint: pt(0, 40)))
        }
        if pal.showsOutline { g.stroke(p, with: outline, style: StrokeStyle(lineWidth: 6, lineJoin: .round)) }
    }
    func crease(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) {
        g.stroke(line(x1, y1, x2, y2), with: .color(hex(pal.outline, 0.7)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
    }
    let palm = Path(roundedRect: CGRect(x: -42, y: -32, width: 84, height: 68), cornerRadius: 28)
    // kıvrık parmakların önden görünen boğumları
    func curled(_ xs: [CGFloat]) {
        for x in xs { part(Path(roundedRect: CGRect(x: x, y: -40, width: 19, height: 36), cornerRadius: 9.5)) }
    }
    switch kind {
    case .finger:
        // orta parmak dimdik; yanındakiler kıvrık
        let f = Path(roundedRect: CGRect(x: -12, y: -118, width: 24, height: 96), cornerRadius: 12)
        part(f)
        g.fill(Path(roundedRect: CGRect(x: -7, y: -112, width: 14, height: 17), cornerRadius: 6), with: .color(hex(pal.nail, 0.95)))
        crease(-6, -70, 6, -70)
        part(palm)
        curled([-38, 15])
        part(Path(roundedRect: CGRect(x: 30, y: -30, width: 14, height: 26), cornerRadius: 7))      // serçe
        part(Path(roundedRect: CGRect(x: -38, y: 2, width: 56, height: 22), cornerRadius: 11))       // başparmak önde
    case .nah:
        // yumruk; başparmak ucu işaret ve orta parmağın arasından çıkar
        part(palm)
        curled([-38, -19, 0, 19])
        // başparmak ucu iki boğumun arasından fırlar
        var tg = g
        tg.rotate(-8, around: pt(-19, -30))
        let tip = Path(roundedRect: CGRect(x: -32, y: -60, width: 26, height: 40), cornerRadius: 13)
        tg.fill(tip, with: .linearGradient(lightG, startPoint: pt(0, -60), endPoint: pt(0, -20)))
        if pal.showsOutline { tg.stroke(tip, with: outline, style: StrokeStyle(lineWidth: 6, lineJoin: .round)) }
        tg.fill(Path(roundedRect: CGRect(x: -26, y: -55, width: 14, height: 13), cornerRadius: 6), with: .color(hex(pal.tip, 0.95)))
        crease(-34, 14, 10, 14)
    case .fist:
        part(palm)
        curled([-38, -19, 0, 19])
        part(Path(roundedRect: CGRect(x: -38, y: 4, width: 58, height: 22), cornerRadius: 11))
    case .point:
        // işaret parmağı dimdik, diğerleri kıvrık
        var fg = g                                                  // parmak dışa (karşıdakine) doğru eğik
        fg.rotate(52, around: pt(-28, -26))
        let f = Path(roundedRect: CGRect(x: -40, y: -112, width: 23, height: 92), cornerRadius: 11.5)
        fg.fill(f, with: .linearGradient(skin, startPoint: pt(0, -115), endPoint: pt(0, 40)))
        fg.stroke(f, with: outline, style: StrokeStyle(lineWidth: 6, lineJoin: .round))
        fg.fill(Path(roundedRect: CGRect(x: -35, y: -106, width: 13, height: 16), cornerRadius: 6), with: .color(hex(pal.nail, 0.95)))
        fg.stroke(line(-34, -66, -23, -66), with: .color(hex(pal.outline, 0.7)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        part(palm)
        curled([-17, 2, 21])
        part(Path(roundedRect: CGRect(x: -38, y: 4, width: 58, height: 22), cornerRadius: 11))
    case .open:
        // açık avuç: dört parmak yelpaze gibi yukarı, başparmak yana (el sallarken uzaktan okunur)
        for (i, (x, len)) in [(-36.0, 66.0), (-15.0, 80.0), (6.0, 82.0), (27.0, 68.0)].enumerated() as EnumeratedSequence<[(CGFloat, CGFloat)]> {
            let f = Path(roundedRect: CGRect(x: x, y: -22 - len, width: 19, height: len + 14), cornerRadius: 9.5)
            let fan = CGAffineTransform(translationX: x + 9.5, y: -22).rotated(by: (CGFloat(i) - 1.5) * 7 * .pi / 180)
                .translatedBy(x: -(x + 9.5), y: 22)
            part(f.applying(fan))
            let tipNail = Path(roundedRect: CGRect(x: x + 3, y: -18 - len, width: 13, height: 14), cornerRadius: 6).applying(fan)
            g.fill(tipNail, with: .color(hex(pal.nail, 0.9)))
        }
        part(palm)
        let thumb = Path(roundedRect: CGRect(x: -70, y: -16, width: 42, height: 22), cornerRadius: 11)
            .applying(CGAffineTransform(translationX: -34, y: 0).rotated(by: -32 * .pi / 180).translatedBy(x: 34, y: 0))
        part(thumb)
    }
}
