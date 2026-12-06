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

// MARK: - Radyal menü (şimdilik tek buton: Ayarlar)

enum MenuAction { case chat, visit, settings }

struct RadialItem {
    let icon: String
    let label: String
    let action: MenuAction
}

var kMenuItems: [RadialItem] {
    [.init(icon: "bubble.left.fill", label: gChar.askLabel, action: .chat),
     .init(icon: "figure.walk.departure", label: "Ziyarete git", action: .visit),
     .init(icon: "gearshape.fill", label: "Ayarlar", action: .settings)]
}
let kMenuButton: CGFloat = 21

/// Butonun kafanın tepesinin biraz üstünde durması için yarıçap
func menuRadius() -> CGFloat { svgHeight(charFX().top) - svgHeight(450) + 36 }

func easeOutBack(_ x: CGFloat) -> CGFloat {
    let c1: CGFloat = 1.70158, c3 = c1 + 1
    let u = x - 1
    return 1 + c3 * u * u * u + c1 * u * u
}

/// Menünün merkezi: zombinin kafası (pencere/canvas koordinatı, y aşağı)
func menuCenter(_ size: CGSize) -> CGPoint {
    pt(size.width / 2, size.height - kFootPad - svgHeight(450))
}

/// Butonlar kafanın üstünde soldan sağa bir yay boyunca dizilir (tek buton tam tepede)
func menuAngle(_ i: Int) -> CGFloat {
    let n = kMenuItems.count
    if n <= 1 { return .pi / 2 }
    let span = min(144, 50 * CGFloat(n - 1))                   // az butonda birbirine yakın dursunlar
    return (90 + span / 2 - CGFloat(i) * (span / CGFloat(n - 1))) * .pi / 180
}

/// Her buton biraz gecikmeyle (sırayla) açılır
func menuItemProgress(_ i: Int, _ t: CGFloat) -> CGFloat {
    min(max(t * 1.45 - CGFloat(i) * 0.09, 0), 1)
}

func menuItemPos(_ i: Int, size: CGSize, t: CGFloat) -> CGPoint {
    let c = menuCenter(size)
    let e = easeOutBack(menuItemProgress(i, t))
    let a = menuAngle(i)
    return pt(c.x + cos(a) * menuRadius() * e, c.y - sin(a) * menuRadius() * e)
}

func menuHit(_ p: CGPoint, size: CGSize) -> Int? {
    for i in kMenuItems.indices {
        let q = menuItemPos(i, size: size, t: 1)
        if hypot(p.x - q.x, p.y - q.y) < kMenuButton + 5 { return i }
    }
    return nil
}

func drawMenu(_ g: inout GraphicsContext, size: CGSize, t: Double, s: PetState) {
    guard s.menuT > 0.001 else { return }
    let c = menuCenter(size)
    let T = Double(min(s.menuT * 1.3, 1))
    let accent: UInt32 = 0x9BE04A

    // kılavuz yay (birden çok buton varsa)
    if kMenuItems.count > 2 {
        var arc = Path()
        arc.addArc(center: c, radius: menuRadius() * easeOutBack(min(s.menuT * 1.2, 1)),          // ilk ve son butonun arası
                   startAngle: .radians(-Double(menuAngle(0))), endAngle: .radians(-Double(menuAngle(kMenuItems.count - 1))), clockwise: false)
        g.stroke(arc, with: .color(hex(accent, 0.10 * T)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        g.stroke(arc, with: .color(.white.opacity(0.32 * T)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [2, 5]))
    }

    for (i, item) in kMenuItems.enumerated() {
        let p = menuItemProgress(i, s.menuT)
        if p <= 0 { continue }
        var pos = menuItemPos(i, size: size, t: s.menuT)
        if p >= 1 { pos.y += CGFloat(sin(t * 2.6 + Double(i) * 0.9)) * 1.2 }     // hafif süzülme
        let hover = s.menuHover == i
        let pop = min(p * 1.6, 1)
        let r = kMenuButton * (0.35 + 0.65 * pop) * (hover ? 1.15 : 1)

        // butondan kafaya ince bağ
        var tether = Path()                                                 // kafanın kenarından butonun kenarına (beynin üstünden geçmez)
        let headR = svgHeight(charFX().top) - svgHeight(450), dd = max(1, hypot(pos.x - c.x, pos.y - c.y))
        let ux = (pos.x - c.x) / dd, uy = (pos.y - c.y) / dd
        tether.move(to: pt(c.x + ux * headR, c.y + uy * headR))
        tether.addLine(to: pt(pos.x - ux * r, pos.y - uy * r))
        g.stroke(tether, with: .color(.white.opacity(0.28 * T)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [2, 4]))

        var bg = g
        bg.opacity = Double(min(p * 2.5, 1))
        let rect = CGRect(x: pos.x - r, y: pos.y - r, width: r * 2, height: r * 2)
        let circle = Path(ellipseIn: rect)

        if hover {
            bg.fill(Path(ellipseIn: rect.insetBy(dx: -11, dy: -11)), with: .radialGradient(
                Gradient(colors: [hex(accent, 0.55), hex(accent, 0)]), center: pos, startRadius: r * 0.7, endRadius: r + 11))
        }
        var sh = bg
        sh.addFilter(.shadow(color: .black.opacity(0.45), radius: 5, x: 0, y: 2))
        sh.fill(circle, with: .color(hex(0x1E1A2E)))

        let (top, bottom): (UInt32, UInt32) = hover ? (0x4C4470, 0x2B2545) : (0x3A3456, 0x1E1A2E)
        bg.fill(circle, with: .linearGradient(Gradient(colors: [hex(top), hex(bottom)]),
                                               startPoint: pt(pos.x, rect.minY), endPoint: pt(pos.x, rect.maxY)))
        bg.fill(Path(ellipseIn: CGRect(x: pos.x - r * 0.62, y: rect.minY + r * 0.12, width: r * 1.24, height: r * 0.7)),
                with: .linearGradient(Gradient(colors: [.white.opacity(0.18), .white.opacity(0)]),
                                      startPoint: pt(pos.x, rect.minY), endPoint: pt(pos.x, rect.minY + r * 0.8)))
        bg.stroke(circle, with: .color(hover ? hex(accent) : .white.opacity(0.2)), lineWidth: hover ? 2 : 1)

        // ikon (dişli yavaşça döner, üstüne gelince hızlanır)
        var ig = bg
        if item.action == .settings {
            ig.rotate(CGFloat(t * (hover ? 140 : 30)).truncatingRemainder(dividingBy: 360), around: pos)
        }
        var img = ig.resolve(Image(systemName: item.icon).resizable())
        img.shading = .color(hover ? hex(0xB8F04A) : .white.opacity(0.92))
        let isz = img.size
        let k = (r * 1.0) / max(isz.width, isz.height, 1)
        ig.draw(img, in: CGRect(x: pos.x - isz.width * k / 2, y: pos.y - isz.height * k / 2,
                                width: isz.width * k, height: isz.height * k))
    }

    // üzerine gelinen butonun adı
    if s.menuHover >= 0 && s.menuT > 0.7 {
        let it = kMenuItems[s.menuHover]
        let text = g.resolve(Text(it.label).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundColor(.white))
        let ts = text.measure(in: CGSize(width: 220, height: 40))
        let hp = menuItemPos(s.menuHover, size: size, t: 1)               // üzerine gelinen butonun üstünde
        let lp = pt(min(max(hp.x, ts.width / 2 + 14), size.width - ts.width / 2 - 14),
                    max(ts.height / 2 + 6, hp.y - kMenuButton - 18))
        let pill = Path(roundedRect: CGRect(x: lp.x - ts.width / 2 - 10, y: lp.y - ts.height / 2 - 4,
                                            width: ts.width + 20, height: ts.height + 8),
                        cornerRadius: (ts.height + 8) / 2)
        var lg = g
        lg.addFilter(.shadow(color: .black.opacity(0.4), radius: 4, x: 0, y: 2))
        lg.fill(pill, with: .color(hex(0x1E1A2E, 0.95)))
        g.stroke(pill, with: .color(hex(accent, 0.7)), lineWidth: 1)
        g.draw(text, at: lp, anchor: .center)
    }
}
