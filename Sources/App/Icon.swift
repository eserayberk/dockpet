import SwiftUI

// MARK: - Uygulama ikonu: DockPet --icon <klasör>
//
// Zombinin kafası (gerçek çizim: drawZombieHead) mor, yuvarlak köşeli bir karede. Klasöre DockPet-icon.png (1024 px),
// DockPet.iconset (standart boyutlar) ve iconutil ile DockPet.icns yazar. Depodaki ikon: `--icon art`.

/// 1024 birimlik tuval, y aşağı. macOS ızgarası: 824 × 824 yuvarlatılmış kare, kenarlarda 100 boşluk
private func drawIcon(_ g: inout GraphicsContext, size: CGSize) {
    g.scaleBy(x: size.width / 1024, y: size.height / 1024)
    let body = Path(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerRadius: 185, style: .circular)
    var sg = g
    sg.addFilter(.shadow(color: hex(0x000000, 0.35), radius: 14, x: 0, y: 12))
    sg.fill(body, with: .color(hex(0x2A1058)))
    g.withCGContext { c in       // zemin: koyu morun içinden parlak mora (iki merkezli radyal gradyan yalnız CoreGraphics'te var)
        let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
        func col(_ v: UInt32, _ a: CGFloat = 1) -> CGColor {
            CGColor(colorSpace: rgb, components: [CGFloat((v >> 16) & 255) / 255, CGFloat((v >> 8) & 255) / 255, CGFloat(v & 255) / 255, a])!
        }
        c.addPath(body.cgPath); c.clip()
        let bg = CGGradient(colorsSpace: rgb, colors: [col(0x7B4BD6), col(0x3B1773)] as CFArray, locations: [0, 1])!
        c.drawRadialGradient(bg, startCenter: pt(512, 324), startRadius: 0, endCenter: pt(512, 464), endRadius: 560, options: [.drawsAfterEndLocation])
        let sheen = CGGradient(colorsSpace: rgb, colors: [col(0xFFFFFF, 0.16), col(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!   // üstte yumuşak ışık
        c.drawLinearGradient(sheen, start: pt(512, 100), end: pt(512, 424), options: [])
    }
    var hg = g
    hg.addFilter(.shadow(color: hex(0x1A0838, 0.55), radius: 15, x: 0, y: 18))
    hg.drawLayer { l in          // gölge her parçaya değil, bütün kafaya bir kez düşsün
        l.translateBy(x: 512 - 450, y: 504 - 353)          // kafanın SVG ortası (450, 353) ikonun (512, 504) noktasına
        drawZombieHead(l, t: 0, s: PetState(), panic: false)   // t = 0: kafa dik, kulaklar düz, gözler açık
    }
}

@MainActor
func renderIcon(to dir: String) -> Bool {
    let fm = FileManager.default, out = URL(fileURLWithPath: dir), set = out.appendingPathComponent("DockPet.iconset")
    try? fm.removeItem(at: set)
    do { try fm.createDirectory(at: set, withIntermediateDirectories: true) } catch { print("HATA:", error.localizedDescription); return false }
    func png(_ px: Int, _ url: URL) -> Bool {
        let r = ImageRenderer(content: Canvas { g, size in drawIcon(&g, size: size) }.frame(width: 1024, height: 1024))
        r.scale = CGFloat(px) / 1024
        // Eski ikon (make_icon.swift) renkleri CGColor(red:…) ile, yani Generic RGB'de veriyordu; ikon hep biraz açık tonlu
        // oldu. Aynı görünsün diye çizim Generic RGB sayılıp sRGB'ye çevrilir.
        let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let drawn = r.cgImage?.copy(colorSpace: NSColorSpace.genericRGB.cgColorSpace!), let ctx else { print("HATA: çizilemedi"); return false }
        ctx.draw(drawn, in: CGRect(x: 0, y: 0, width: px, height: px))
        guard let cg = ctx.makeImage(), let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]),
              (try? data.write(to: url)) != nil else { print("HATA: yazılamadı:", url.path); return false }
        return true
    }
    let sizes = [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256),
                 ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)]
    guard sizes.allSatisfy({ png($0.1, set.appendingPathComponent("icon_\($0.0).png")) }),
          png(1024, out.appendingPathComponent("DockPet-icon.png")) else { return false }
    let icns = out.appendingPathComponent("DockPet.icns")
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    p.arguments = ["-c", "icns", set.path, "-o", icns.path]
    guard (try? p.run()) != nil else { print("HATA: iconutil çalışmadı"); return false }
    p.waitUntilExit()
    print(p.terminationStatus == 0 ? "Hazır: \(icns.path)" : "HATA: iconutil başarısız")
    return p.terminationStatus == 0
}
