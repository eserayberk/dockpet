#!/usr/bin/env swift
// DockPet uygulama ikonunu üretir: zombinin kafası (Sources/Characters/Zombie/ZombieArt.swift'teki SVG şekilleriyle aynı) mor bir kare zeminde.
//   swift art/make_icon.swift            → art/DockPet.icns
import AppKit

// MARK: - SVG yol çözücü (Sources/Drawing/Geometry.swift'teki svgPath ile aynı, CoreGraphics için)

func svg(_ d: String) -> CGPath {
    var tokens: [String] = []
    var cur = ""
    for ch in d {
        if ch.isLetter {
            if !cur.isEmpty { tokens.append(cur); cur = "" }
            tokens.append(String(ch))
        } else if ch == " " || ch == "," {
            if !cur.isEmpty { tokens.append(cur); cur = "" }
        } else if ch == "-" && !cur.isEmpty {
            tokens.append(cur); cur = "-"
        } else { cur.append(ch) }
    }
    if !cur.isEmpty { tokens.append(cur) }
    let p = CGMutablePath()
    var i = 0
    var cmd = "M"
    func n() -> CGFloat { defer { i += 1 }; return CGFloat(Double(tokens[i]) ?? 0) }
    while i < tokens.count {
        if let c = tokens[i].first, c.isLetter {
            cmd = tokens[i]; i += 1
            if cmd == "Z" { p.closeSubpath(); continue }
        }
        switch cmd {
        case "M": p.move(to: CGPoint(x: n(), y: n())); cmd = "L"
        case "L": p.addLine(to: CGPoint(x: n(), y: n()))
        case "Q": let c = CGPoint(x: n(), y: n()); p.addQuadCurve(to: CGPoint(x: n(), y: n()), control: c)
        case "C": let c1 = CGPoint(x: n(), y: n()); let c2 = CGPoint(x: n(), y: n()); p.addCurve(to: CGPoint(x: n(), y: n()), control1: c1, control2: c2)
        default: i += 1
        }
    }
    return p
}

func col(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}

func linear(_ c: CGContext, _ path: CGPath, _ stops: [(CGFloat, UInt32)], from a: CGPoint = CGPoint(x: 0, y: 0), to b: CGPoint = CGPoint(x: 0, y: 1)) {
    let r = path.boundingBox
    let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: stops.map { col($0.1) } as CFArray, locations: stops.map { $0.0 })!
    c.saveGState()
    c.addPath(path); c.clip()
    c.drawLinearGradient(g, start: CGPoint(x: r.minX + a.x * r.width, y: r.minY + a.y * r.height),
                         end: CGPoint(x: r.minX + b.x * r.width, y: r.minY + b.y * r.height), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    c.restoreGState()
}

func fill(_ c: CGContext, _ path: CGPath, _ color: CGColor) {
    c.addPath(path); c.setFillColor(color); c.fillPath()
}

func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGPath {
    CGPath(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2), transform: nil)
}

// MARK: - Zombi şekilleri (Sources/Characters/Zombie/ZombieArt.swift, enum Z)

let head = svg("M198 250 L712 250 Q727 250 728 266 C737 410 700 608 455 608 C210 608 171 410 180 266 Q181 250 198 250 Z")
let face = svg("M170 240 L740 240 C742 380 690 566 455 566 C220 566 168 380 170 240 Z")
let brain = svg("M222 250 C200 250 197 226 204 208 C213 180 242 162 290 166 C285 125 320 97 365 98 C405 98 440 120 450 152 C470 130 505 124 540 130 C575 136 598 155 602 176 C640 164 685 180 695 212 C701 233 696 250 678 250 Z")
let brainShade = svg("M190 252 L190 226 C230 198 276 208 304 228 C344 196 420 194 456 224 C500 198 562 200 602 224 C640 204 684 210 706 228 L706 252 Z")
let brainFolds = [svg("M290 166 C296 192 318 208 348 208")]
let mouth = svg("M282 425 L628 430 Q641 431 640 445 C634 528 560 582 455 582 C348 582 274 525 268 440 Q267 425 282 425 Z")
let tongue = svg("M350 600 C350 540 392 506 430 510 C442 511 450 518 456 526 C462 518 472 511 486 510 C528 508 562 540 562 600 Z")
let toothL = svg("M303 410 L395 410 L395 452 Q395 464 383 464 L315 464 Q303 464 303 452 Z")
let toothR = svg("M500 412 L592 412 L592 454 Q592 466 580 466 L512 466 Q500 466 500 454 Z")
let nose = svg("M448 350 L490 392 L408 392 Z")
let earL = svg("M204 336 L190 336 C150 316 96 330 88 392 C82 446 128 478 190 462 L204 462 Z")
let earR = svg("M708 334 L718 334 C760 312 808 330 812 388 C814 440 772 468 718 452 L708 452 Z")
let earRHi = svg("M740 340 C772 328 800 346 802 388 C803 414 792 432 776 442 C784 410 778 366 740 340 Z")
let eyeL = CGPath(roundedRect: CGRect(x: 296, y: 262, width: 60, height: 144), cornerWidth: 30, cornerHeight: 30, transform: nil)
let eyeR = CGPath(roundedRect: CGRect(x: 550, y: 262, width: 60, height: 144), cornerWidth: 30, cornerHeight: 30, transform: nil)

/// Zombinin kafası, SVG koordinatında (x 88–812, y 98–608)
func drawHead(_ c: CGContext) {
    fill(c, earL, col(0x6FB42E)); linear(c, earL, [(0, 0x84C236), (1, 0x5AA529)], from: CGPoint(x: 0, y: 0), to: CGPoint(x: 1, y: 1))
    linear(c, earR, [(0, 0x8AC838), (1, 0x5AA529)], from: CGPoint(x: 1, y: 0), to: CGPoint(x: 0, y: 1))
    fill(c, earRHi, col(0xA2D444, 0.5))
    c.setStrokeColor(col(0x4A8F22)); c.setLineWidth(17); c.setLineCap(.round)
    c.move(to: CGPoint(x: 112, y: 384)); c.addLine(to: CGPoint(x: 154, y: 418))
    c.move(to: CGPoint(x: 150, y: 378)); c.addLine(to: CGPoint(x: 118, y: 424)); c.strokePath()

    // beyin
    linear(c, brain, [(0, 0xF76AA3), (0.6, 0xE83F7C), (1, 0xCF2460)])
    c.saveGState(); c.addPath(brain); c.clip()
    fill(c, brainShade, col(0xC31F5A, 0.55))
    c.setStrokeColor(col(0xD93470, 0.6)); c.setLineWidth(7)
    for f in brainFolds { c.addPath(f); c.strokePath() }
    for (e, a) in [(oval(345, 130, 27, 12), 0.6), (oval(397, 124, 6, 6), 0.55), (oval(243, 197, 16, 9), 0.55), (oval(535, 151, 24, 10), 0.5), (oval(646, 188, 18, 8), 0.5)] as [(CGPath, CGFloat)] {
        fill(c, e, col(0xFFFFFF, a))
    }
    c.restoreGState()

    // kafa + yüz
    linear(c, head, [(0, 0x7FBD34), (1, 0x4F9C26)])
    c.saveGState(); c.addPath(head); c.clip()
    linear(c, face, [(0, 0x9CCC3C), (0.55, 0x8CC437), (1, 0x76B62F)])
    fill(c, CGPath(rect: CGRect(x: 170, y: 250, width: 570, height: 9), transform: nil), col(0x5C9F27, 0.55))
    c.restoreGState()
    fill(c, oval(237, 368, 22, 37), col(0xC9DC2C, 0.9))
    fill(c, oval(657, 368, 20, 34), col(0xC9DC2C, 0.9))

    // gözler (ikonda parlaması biraz büyütüldü)
    for (eye, hx) in [(eyeL, 331.0), (eyeR, 575.0)] as [(CGPath, CGFloat)] {
        linear(c, eye, [(0, 0x5A2AA6), (1, 0x3B1773)])
        fill(c, oval(hx, 296, 15, 22), col(0xDCCBFF))
        fill(c, oval(hx - 6, 360, 6, 6), col(0xFFFFFF, 0.55))
    }
    fill(c, nose, col(0x4D8F22))

    // ağız
    linear(c, mouth, [(0, 0x4F0A34), (1, 0x6D0F45)])
    c.saveGState(); c.addPath(mouth); c.clip()
    fill(c, tongue, col(0xA3155C))
    linear(c, toothL, [(0, 0xF6EFB4), (1, 0xE3D88C)])
    linear(c, toothR, [(0, 0xF6EFB4), (1, 0xE3D88C)])
    c.restoreGState()
}

// MARK: - İkon

func renderIcon(_ px: Int) -> Data {
    let S = CGFloat(px)
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: S / 1024, y: S / 1024)
    c.interpolationQuality = .high

    // macOS ikon ızgarası: 824×824 yuvarlatılmış kare, kenarlarda 100 boşluk
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let squircle = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // gölge
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: col(0x000000, 0.35))
    fill(c, squircle, col(0x2A1058))
    c.restoreGState()

    // zemin: koyu morun içinden parlak mora
    c.saveGState(); c.addPath(squircle); c.clip()
    let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [col(0x7B4BD6), col(0x3B1773)] as CFArray, locations: [0, 1])!
    c.drawRadialGradient(bg, startCenter: CGPoint(x: 512, y: 700), startRadius: 0, endCenter: CGPoint(x: 512, y: 560), endRadius: 560, options: [.drawsAfterEndLocation])
    // üstte yumuşak ışık
    let sheen = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [col(0xFFFFFF, 0.16), col(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(sheen, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 600), options: [])

    // zombi kafası: SVG (y aşağı) → ikon (y yukarı), ortalanmış
    let k: CGFloat = 1.0                                 // 724 birim → ~724 px
    let cx: CGFloat = 450, cy: CGFloat = 353             // kafanın SVG'deki orta noktası
    c.translateBy(x: 512, y: 520)
    c.scaleBy(x: k, y: -k)
    c.translateBy(x: -cx, y: -cy)
    // kafanın altına yumuşak gölge
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -18), blur: 30, color: col(0x1A0838, 0.55))
    c.beginTransparencyLayer(auxiliaryInfo: nil)      // gölge her parçaya değil, bütün kafaya bir kez düşsün
    drawHead(c)
    c.endTransparencyLayer()
    c.restoreGState()
    c.restoreGState()

    let img = c.makeImage()!
    return NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let here = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
let root = here.path.isEmpty || here.path == "." ? URL(fileURLWithPath: fm.currentDirectoryPath) : here
let tmp = fm.temporaryDirectory.appendingPathComponent("DockPet-\(getpid()).iconset")
try? fm.removeItem(at: tmp)
try! fm.createDirectory(at: tmp, withIntermediateDirectories: true)

for (name, px) in [("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64),
                   ("icon_128x128", 128), ("icon_128x128@2x", 256), ("icon_256x256", 256), ("icon_256x256@2x", 512),
                   ("icon_512x512", 512), ("icon_512x512@2x", 1024)] {
    try! renderIcon(px).write(to: tmp.appendingPathComponent("\(name).png"))
}
try! renderIcon(1024).write(to: root.appendingPathComponent("DockPet-icon.png"))

let out = root.appendingPathComponent("DockPet.icns")
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", tmp.path, "-o", out.path]
try! p.run(); p.waitUntilExit()
try? fm.removeItem(at: tmp)
print(p.terminationStatus == 0 ? "Hazır: \(out.path)" : "iconutil başarısız")
