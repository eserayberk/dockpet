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

// MARK: - Eller ve el hareketleri

enum PetGesture: String { case nah, finger, fist, open, point }      // open: açık avuç · point: işaret parmağı (dürtme)

/// El hareketinin zarfı: 0-0.15 kalkar, 0.85-1 iner
func gestureEnv(_ p: CGFloat) -> CGFloat { smooth01(p / 0.15) * (1 - smooth01(seg(p, 0.85, 1))) }
/// Tutuş sırasında ileri geri "al bunu" itişleri
func gesturePump(_ p: CGFloat) -> CGFloat { p > 0.18 && p < 0.85 ? abs(sin((p - 0.18) * .pi * 6.5)) : 0 }

/// Elin renkleri: ten (üst → alt), açık ten (parmak ucu), kontur, tırnak
struct HandPal {
    let skin: (UInt32, UInt32), light: (UInt32, UInt32), outline: UInt32, nail: UInt32, tip: UInt32
    var showsOutline = true
    static let zombie = HandPal(skin: (0x93D03C, 0x5FA82A), light: (0xB4E05A, 0x8ACB38), outline: 0x3F7F1C, nail: 0xD2EE7A, tip: 0xE4F59A)
    static let blob = HandPal(skin: (0xFF9EE0, 0xFF3FB0), light: (0xFFC8EE, 0xFF9EE0), outline: 0xC4006E, nail: 0xFFE6F6, tip: 0xFFFFFF)
    static let fox = HandPal(skin: (0xFFA54A, 0xF07A22), light: (0xFFC27A, 0xFFA54A), outline: 0xB8480F, nail: 0xFFF1E0, tip: 0xFFFFFF)
    static let chibi = HandPal(skin: (0xFFE9D2, 0xE9B198), light: (0xFFF2DD, 0xFFDBC3), outline: 0xC68277, nail: 0xF7C0BF, tip: 0xFFE1DC)
    static let aira = HandPal(skin: (0xFFF2EA, 0xFFCDBB), light: (0xFFF8F3, 0xFFE2D6), outline: 0xD98C80, nail: 0xFF9CC6, tip: 0xFFB8D6)
    static let pati = HandPal(skin: (0xFFF4E4, 0xF6D9BC), light: (0xFFFAF2, 0xFFF4E4), outline: 0xD9A27A, nail: 0xFFAFC4, tip: 0xFFC8D6)
    static let foster = HandPal(skin: (0xFFF1E9, 0xE9BEB9), light: (0xFFF7EF, 0xF4D8CB), outline: 0xB77779, nail: 0xE8ACAF, tip: 0xFFF3E6)
    static let eduardo = HandPal(skin: (0x865A88, 0x5A385F), light: (0xAA7CA7, 0x805682), outline: 0x533252, nail: 0x392740, tip: 0xEBBBD8, showsOutline: false)
    static let haydo = HandPal(skin: (0xFFD3A8, 0xF2A877), light: (0xFFE4C8, 0xFFD3A8), outline: 0xB86A3E, nail: 0xFFF0E0, tip: 0xFFFFFF, showsOutline: false)
    static let bidik = HandPal(skin: (0xF0975A, 0xC9642F), light: (0xFFB27A, 0xF0975A), outline: 0x9A4A1F, nail: 0xFFE14D, tip: 0xFFF1D6)
    static let komiser = HandPal(skin: (0xC9D3E4, 0x8E9BB4), light: (0xE3E9F4, 0xC9D3E4), outline: 0x4A5872, nail: 0x5CF0FF, tip: 0xFFFFFF)
    static let coco = HandPal(skin: (0x3FCBF2, 0x139CCB), light: (0x8BE3FA, 0x3FCBF2), outline: 0x0A6E9A, nail: 0xFFB23F, tip: 0xD8F6FF)
    static let panter = HandPal(skin: (0xFFA6C8, 0xF07BA8), light: (0xFFC8DE, 0xFFA6C8), outline: 0xC94F7E, nail: 0xFFF6EC, tip: 0xFFF0F6)
}

/// Parmaklı el (SVG birimi, orijin avuç ortası, parmaklar yukarı). Sağ el çizilir; sol el için x aynalanır.
func drawHand(_ g: GraphicsContext, kind: PetGesture, pal: HandPal = .zombie) {
    if gHandsOnly { gHandMarks.append((g.transform, kind, pal)); return }   // renderScene: misafirin eli kaydedilir, ev sahibinin üstüne sonra çizilir
    if kind == .open { gOpenHands.append(g.transform) }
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
