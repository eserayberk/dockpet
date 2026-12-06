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

/// Misafir zombinin çizimi için (tam ekran katmanı okur)
struct GuestDraw {
    let s: PetState
    let name: String
    let text: String
    let showText: Bool
    var prop: VisitProp? = nil
    var spectators: [PetState] = []
}

/// Karşıdan gelen misafir zombi: kenardan yürüyerek girer, hareketi yapar, koşarak çıkar
final class Guest {
    let s = PetState()
    let act: VisitAction
    let from: String
    let text: String
    var gift: VisitGift?              // götürdüğü resim/dosya/video: hareket başlarken bırakır
    let dir: CGFloat                  // geldiği kenar: -1 sol, +1 sağ (ev sahibinin o tarafında durur)
    let edgeX: CGFloat
    let targetX: CGFloat
    let hostStartX: CGFloat
    let ground: CGFloat               // pencere alt kenarı (ekran koordinatı)
    let screen: CGRect
    var startAt: CFTimeInterval       // ev sahibi evde değilse bekleme süresince ileri kayar
    let enterT: Double, actT: Double, exitT: Double
    var x: CGFloat
    var exitFromX: CGFloat
    var lift: CGFloat = 0, vy: CGFloat = 0
    var sqV: CGFloat = 0, headV: CGFloat = 0, brainV: CGFloat = 0
    var fired: Set<Int> = []
    var nextGlyph: CFTimeInterval = 0
    var prop: VisitProp?
    lazy var spectators: [PetState] = (act.move?.spectators ?? []).filter { $0 != gChar }.prefix(2).map { kind in
        let pet = PetState()
        pet.charOverride = kind
        return pet
    }
    var escapeInterrupted = false
    var mouthT: CGFloat?              // hareketin istediği ağız açıklığı (bu kare)
    var total: Double { enterT + actT + exitT }
    var face: CGFloat { -dir }        // ev sahibine bakar
    let shakeOnly: Bool               // yumruk yalnız sallanır (ev sahibi ayıp hareketleri kapatmış)

    init(act: VisitAction, from: String, text: String, hostX: CGFloat, ground: CGFloat, screen: CGRect, delay: Double,
         char: CharKind = .fallback, shakeOnly: Bool = false, gift: VisitGift? = nil) {
        s.charOverride = char
        self.shakeOnly = shakeOnly
        self.gift = gift
        self.act = act
        self.from = from
        self.text = text
        self.ground = ground
        self.screen = screen
        let w = winSize().width
        hostStartX = hostX
        let roomL = hostX - screen.minX, roomR = screen.maxX - hostX
        var d: CGFloat = roomL > roomR ? -1 : 1                     // geniş taraftan gelir
        if act == .tantrum || (act == .fist && min(roomL, roomR) > w) { d = -d }         // yumrukta dar taraftan: ev sahibi geniş tarafa uçsun
        dir = d
        edgeX = dir < 0 ? screen.minX - w * 0.6 : screen.maxX + w * 0.6
        targetX = act == .tantrum ? max(screen.minX + 55 * gSize, min(screen.maxX - 55 * gSize, hostX + dir * w * 0.62)) : hostX + dir * w * 0.62
        let dist = abs(targetX - edgeX)
        let v = max(150 * max(0.6, gSize), dist / 4.5) * (act == .boo ? 0.6 : 1)     // böö: sinsice, yavaş
        enterT = Double(dist / v)
        exitT = Double(dist / (v * 1.8))
        actT = act.actDuration + (text.isEmpty ? 0 : max(0, 3.4 - act.actDuration))
        startAt = CACurrentMediaTime() + max(0, min(4, delay))
        x = edgeX
        exitFromX = edgeX
        s.facing = -dir
    }

    func once(_ id: Int, _ cond: Bool = true) -> Bool {
        guard cond else { return false }
        return fired.insert(id).inserted
    }
}

// MARK: Misafir çizimi

/// Misafir: kendi karakteriyle gövde, isim etiketi ve mesaj balonu (tam ekran katmanında)
func drawGuest(_ g: inout GraphicsContext, size: CGSize, t: Double, gd: GuestDraw, o: CGPoint) {
    let gs = gd.s
    let w = winSize()
    for pet in gd.spectators {
        var runner = g
        runner.opacity *= Double(smooth01(seg(gs.tantrumTime ?? 1, 0, 0.35)))
        runner.translateBy(x: pet.origin.x - o.x, y: size.height - (pet.origin.y - o.y) - w.height)
        drawCharacter(&runner, size: w, t: t, s: pet)
    }
    var cg = g
    cg.translateBy(x: gs.origin.x - o.x, y: size.height - (gs.origin.y - o.y) - w.height)
    drawCharacter(&cg, size: w, t: t, s: gs)
    if let pr = gd.prop { drawVisitProp(g, pr, size: size, o: o) }

    // isim etiketi: kafanın üstünde
    let topW = petWorld(gs, 455, charFX(gs.charOverride ?? .fallback).top)
    let top = pt(topW.x - o.x, size.height - (topW.y - o.y))
    let tag = g.resolve(Text(gd.name).font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundColor(.white))
    let ts = tag.measure(in: CGSize(width: 200, height: 40))
    let tagRect = CGRect(x: top.x - ts.width / 2 - 8, y: top.y - ts.height - 14, width: ts.width + 16, height: ts.height + 6)
    g.fill(Path(roundedRect: tagRect, cornerRadius: tagRect.height / 2), with: .color(hex(0x3B1773, 0.9)))
    g.stroke(Path(roundedRect: tagRect, cornerRadius: tagRect.height / 2), with: .color(zGreen.opacity(0.7)), lineWidth: 1.2)
    g.draw(tag, at: pt(tagRect.midX, tagRect.midY))

    // mesaj balonu
    guard gd.showText, !gd.text.isEmpty else { return }
    let bt = g.resolve(Text(gd.text).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundColor(hex(0x1E1A2E)))
    let bs = bt.measure(in: CGSize(width: 220, height: 200))
    let bw = bs.width + 22, bh = bs.height + 14
    let bx = min(max(top.x - bw / 2, 8), size.width - bw - 8)
    let br = CGRect(x: bx, y: tagRect.minY - bh - 12, width: bw, height: bh)
    var tail = Path()
    tail.move(to: pt(top.x - 7, br.maxY - 1))
    tail.addLine(to: pt(top.x, br.maxY + 9))
    tail.addLine(to: pt(top.x + 7, br.maxY - 1))
    tail.closeSubpath()
    g.fill(Path(roundedRect: br, cornerRadius: 12), with: .color(.white))
    g.fill(tail, with: .color(.white))
    g.stroke(Path(roundedRect: br, cornerRadius: 12), with: .color(hex(0x1E1A2E, 0.15)), lineWidth: 1)
    g.draw(bt, in: br.insetBy(dx: 11, dy: 7))
}
