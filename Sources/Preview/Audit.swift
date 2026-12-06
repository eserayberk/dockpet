import SwiftUI

// MARK: - Ölçüm: DockPet --audit [karakter …]
//
// Art bible §12'nin sayıyla ölçülebilen maddelerini ölçer, karakter başına PASS/FAIL tablosu basar; biri bile
// geçmezse çıkış kodu 1. Pozlar `--render`'dakilerdir (`posePreviews`, t = 1). Çizim şeffaf zeminde, pencerenin
// çevresinde boşlukla yapılır ki pencereden taşan kısım da ölçülsün. Ölçülemeyen maddeler en sonda "elle kontrol".

private let kAuditPx: CGFloat = 2             // px / pt: 1 px ≈ 3,2 SVG birimi
private let kAuditPad: CGFloat = 120          // pencerenin her yanındaki boşluk (pt)
private let kSolid: UInt8 = 127               // gövde: alfa > %50 (yer gölgesi en çok ~%30, sayılmaz)
private let kVisible: UInt8 = 13              // ışıltı: alfa > %5; daha saydam kuyruk hiçbir zeminde görünmez

/// Şeffaf zeminde çizilmiş bir poz: öncül çarpılmış RGBA ve SVG dönüşümü
private struct Shot {
    let w: Int, h: Int, rgba: [UInt8]
    let win: CGSize, k: CGFloat              // pencere (pt), SVG birimi → pt
    let openHands: [CGPoint]                 // çizilen açık avuçların ortası (pencere pt)

    func alpha(_ x: Int, _ y: Int) -> UInt8 { rgba[(y * w + x) * 4 + 3] }
    var unitsPerPx: CGFloat { 1 / (kAuditPx * k) }
    /// pencere noktası ↔ SVG
    func svg(_ p: CGPoint) -> CGPoint { pt(kSvgFootX + (p.x - win.width / 2) / k, kSvgFootY + (p.y - (win.height - kFootPad)) / k) }
    func window(_ q: CGPoint) -> CGPoint { pt(win.width / 2 + (q.x - kSvgFootX) * k, win.height - kFootPad + (q.y - kSvgFootY) * k) }
    /// pikselin sol üst köşesi → SVG
    func svgEdge(_ x: Int, _ y: Int) -> CGPoint { svg(pt(CGFloat(x) / kAuditPx - kAuditPad, CGFloat(y) / kAuditPx - kAuditPad)) }
    var windowBox: CGRect { let a = svg(.zero), b = svg(pt(win.width, win.height)); return CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y) }
    func alpha(atSvg q: CGPoint) -> UInt8 {
        let p = window(q), x = Int((p.x + kAuditPad) * kAuditPx), y = Int((p.y + kAuditPad) * kAuditPx)
        return x >= 0 && y >= 0 && x < w && y < h ? alpha(x, y) : 0
    }
    /// bir satırda alfası `a`'yı aşan ilk ve son piksel
    func span(row y: Int, _ a: UInt8 = kSolid) -> ClosedRange<Int>? {
        guard let x0 = (0..<w).first(where: { alpha($0, y) > a }), let x1 = (0..<w).last(where: { alpha($0, y) > a }) else { return nil }
        return x0...x1
    }
    /// SVG kutusuna çevrilmiş piksel kutusu
    func svgBox(_ x0: Int, _ x1: Int, _ y0: Int, _ y1: Int) -> CGRect {
        let p = svgEdge(x0, y0), q = svgEdge(x1 + 1, y1 + 1)
        return CGRect(x: p.x, y: p.y, width: q.x - p.x, height: q.y - p.y)
    }
    /// alfası `a`'yı aşan piksellerin SVG kutusu
    func box(_ a: UInt8) -> CGRect? {
        var x0 = w, x1 = -1, y0 = h, y1 = -1
        for y in 0..<h { if let s = span(row: y, a) { x0 = min(x0, s.lowerBound); x1 = max(x1, s.upperBound); y0 = min(y0, y); y1 = y } }
        return x1 < 0 ? nil : svgBox(x0, x1, y0, y1)
    }
}

/// Pozu (o anki gSize ve gChar ile) çizer. `bodyOnly`: yalnız karakter (ek katman ve yüz izleri olmadan; dinlenme ölçüleri)
@MainActor
private func shoot(_ s: PetState, glow: Bool, bodyOnly: Bool = false) -> Shot {
    let win = winSize()
    s.noGlow = !glow
    let rec = HandRecorder()
    var base = CGAffineTransform.identity
    let view = Canvas { g, _ in
        base = g.transform
        var g = g
        g.translateBy(x: kAuditPad, y: kAuditPad)
        rec.record {
            if bodyOnly { drawCharacter(&g, size: win, t: 1, s: s); return }
            drawPetBody(g, size: win, t: 1, s: s, front: false)
            drawPetBody(g, size: win, t: 1, s: s, front: true)
        }
    }.frame(width: win.width + 2 * kAuditPad, height: win.height + 2 * kAuditPad)
    let r = ImageRenderer(content: view)
    r.scale = kAuditPx
    guard let cg = r.cgImage else { fatalError("ImageRenderer çizemedi") }
    let w = cg.width, h = cg.height
    var px = [UInt8](repeating: 0, count: w * h * 4)
    px.withUnsafeMutableBytes { buf in
        let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    }
    let inv = base.inverted()      // drawHand avuç ortasını orijin alır; kayıtlı dönüşüm çizim yüzeyinin (px) dönüşümünü de içerir
    let hands = rec.openPalms.map { m -> CGPoint in let p = CGPoint.zero.applying(m.concatenating(inv)); return pt(p.x - kAuditPad, p.y - kAuditPad) }
    return Shot(w: w, h: h, rgba: px, win: win, k: kScale * gSize, openHands: hands)
}

private struct Check {
    let id: ArtRule, ok: Bool, rule: String, value: String
    var notes: [String] = []
}

private func f(_ v: CGFloat) -> String { String(format: "%.0f", v) }
private func range(_ a: CGFloat, _ b: CGFloat) -> String { "\(f(a))…\(f(b))" }
private func size(_ r: CGRect) -> String { "\(f(r.width)) × \(f(r.height))" }

@MainActor
private func audit(_ kind: CharKind, poses: [PosePreview]) -> [Check] {
    func fresh(_ setup: (PetState) -> Void = { _ in }) -> PetState {
        gSize = 1; gChar = kind
        let s = PetState(); s.charOverride = kind; setup(s); return s
    }
    var out: [Check] = []
    let restState = fresh()
    let rest = shoot(restState, glow: false, bodyOnly: true)
    guard let body = rest.box(kSolid) else { return [Check(id: .feet, ok: false, rule: "Çizim", value: "dinlenme pozunda hiçbir şey çizilmedi")] }

    // Zemin: en alttaki, en az 100 birim geniş satır (tek tük damla sayılmaz). Taban: zeminin 20 birim üstüne kadar en geniş
    // satır. Ayak ortası: alttaki 8 birimin ağırlık merkezi (yere değen kuyruk ucu ortayı kaydırmasın)
    let wide = Int(100 / rest.unitsPerPx), band = Int(20 / rest.unitsPerPx), feet = Int(8 / rest.unitsPerPx)
    if let floor = (0..<rest.h).last(where: { y in rest.span(row: y).map { $0.count >= wide } ?? false }) {
        var widest = 0, sum = 0.0, n = 0
        for y in (floor - band)...floor {
            guard let s = rest.span(row: y) else { continue }
            widest = max(widest, s.count)
            if y >= floor - feet { for x in s where rest.alpha(x, y) > kSolid { sum += Double(x); n += 1 } }
        }
        let cx = rest.svg(pt(CGFloat(sum / Double(n) + 0.5) / kAuditPx - kAuditPad, 0)).x, bottom = rest.svgEdge(0, floor + 1).y
        out.append(Check(id: .feet, ok: abs(cx - kSvgFootX) <= 12 && abs(bottom - kSvgFootY) <= 12, rule: "Ayak ortası (455, 792) ±12",
                         value: "(\(f(cx)), \(f(bottom)))"))
        let base = CGFloat(widest) * rest.unitsPerPx
        out.append(Check(id: .base, ok: base >= 245, rule: "Taban ≥ 250 (alttaki 20 birim, tolerans 5)", value: f(base)))
    } else {
        out.append(Check(id: .feet, ok: false, rule: "Ayak ortası (455, 792) ±12", value: "zemin satırı bulunamadı"))
    }
    let height = kSvgFootY - body.minY
    out.append(Check(id: .height, ok: (650...720).contains(height), rule: "Boy 650–720 (792 − tepe)", value: "\(f(height)) (tepe y \(f(body.minY)))"))

    // Pencere: her poz ışıltısıyla; asılı pozlar (`hanging`, s.grab) tam ekran katmanında çizilir, muaf
    var union: CGRect?, count = 0, bad: [String] = []
    for (name, setup) in poses {
        let s = PetState()
        gSize = 1; gChar = .zombie
        setup(s)
        guard (s.charOverride ?? gChar) == kind, s.grab == nil else { continue }
        count += 1
        let shot = shoot(s, glow: true)
        guard let b = shot.box(kVisible) else { continue }
        let wb = shot.windowBox
        union = union.map { $0.union(b) } ?? b
        let over = [("sol", wb.minX - b.minX), ("sağ", b.maxX - wb.maxX), ("üst", wb.minY - b.minY), ("alt", b.maxY - wb.maxY)].filter { $0.1 > 0 }
        if !over.isEmpty {
            bad.append("\(name): x \(range(b.minX, b.maxX)), y \(range(b.minY, b.maxY)) (pencere x \(range(wb.minX, wb.maxX)), y \(range(wb.minY, wb.maxY)))"
                       + "; taşan: " + over.map { "\($0.0) \(f($0.1))" }.joined(separator: ", "))
        }
    }
    gSize = 1
    out.append(Check(id: .window, ok: bad.isEmpty && count > 0, rule: "Pencere, ışıltı dahil (\(count) poz)",
                     value: union.map { "en dış: x \(range($0.minX, $0.maxX)), y \(range($0.minY, $0.maxY))" } ?? "poz yok", notes: bad))

    // Tıklanan obje: brainHover'da büyüyüp çerçeve alan bölge (çerçeve dahil). Boyut kuralı tıklama alanına uygulanır
    // (aşağıda); çizilen nesne küçük olabilir ama tıklama alanı onun üstünde olmalı
    let hover = shoot(fresh { $0.brainHover = true }, glow: false, bodyOnly: true)
    var hx0 = rest.w, hx1 = -1, hy0 = rest.h, hy1 = -1
    for i in stride(from: 0, to: rest.rgba.count, by: 4) where (0..<4).contains(where: { abs(Int(rest.rgba[i + $0]) - Int(hover.rgba[i + $0])) > 24 }) {
        let x = (i / 4) % rest.w, y = (i / 4) / rest.w
        hx0 = min(hx0, x); hx1 = max(hx1, x); hy0 = min(hy0, y); hy1 = max(hy1, y)
    }
    let obj = hx1 < 0 ? nil : rest.svgBox(hx0, hx1, hy0, hy1)

    // brainHit: .rect doğrudan; .custom pencere ızgarasında (1 px) denenir. Objenin üstünde: iki kutu birbirinin ortasını içerir
    var hit: CGRect?
    switch kind.def.brainHit {
    case .rect(let r): hit = r
    case .custom:
        let step = 1 / kAuditPx
        for y in stride(from: step / 2, to: rest.win.height, by: step) {
            for x in stride(from: step / 2, to: rest.win.width, by: step) where brainHit(pt(x, y), size: rest.win, t: 1, s: restState) {
                let q = rest.svg(pt(x, y)), c = CGRect(x: q.x - rest.unitsPerPx / 2, y: q.y - rest.unitsPerPx / 2, width: rest.unitsPerPx, height: rest.unitsPerPx)
                hit = hit.map { $0.union(c) } ?? c
            }
        }
    }
    if let h = hit {
        let onObj = obj.map { h.contains(pt($0.midX, $0.midY)) && $0.contains(pt(h.midX, h.midY)) } ?? false
        out.append(Check(id: .brainHit, ok: h.width >= 300 && h.height >= 120 && onObj, rule: "brainHit ≥ 300 × 120, objenin üstünde",
                         value: "\(size(h)), x \(range(h.minX, h.maxX)) y \(range(h.minY, h.maxY))" + (onObj ? "" : "; objeyle örtüşmüyor")))
    } else {
        out.append(Check(id: .brainHit, ok: false, rule: "brainHit ≥ 300 × 120, objenin üstünde", value: "hiçbir nokta tıklanmıyor"))
    }

    let fx = charFX(kind)
    out.append(Check(id: .top, ok: abs(fx.top - body.minY) <= 15, rule: "CharFX.top ölçülen tepe ±15", value: "\(f(fx.top)), ölçülen \(f(body.minY))"))
    let mirrored = fx.eyes.count == 2 && abs(fx.eyes[0].x + fx.eyes[1].x - 2 * kSvgFootX) <= 4 && abs(fx.eyes[0].y - fx.eyes[1].y) <= 4
    let off = (fx.eyes + [fx.mouth]).filter { rest.alpha(atSvg: $0) <= kSolid }
    out.append(Check(id: .anchors, ok: mirrored && off.isEmpty, rule: "Göz ve ağız çapaları çizimde, gözler aynalı",
                     value: "gözler " + fx.eyes.map { "(\(f($0.x)), \(f($0.y)))" }.joined(separator: " ") + ", ağız (\(f(fx.mouth.x)), \(f(fx.mouth.y)))"
                        + (mirrored ? "" : "; x = 455'e göre aynalı değil") + (off.isEmpty ? "" : "; çizim dışında: \(off.count)")))

    // Sarılma: hugPose'un (hugPivot, hugHand) verdiği açık avuç yandakinin hugRest'ine iniyor mu (önizlemedeki hugBoth duruşu)
    var worst: (CGFloat, String) = (0, ""), missing: [String] = []
    for partner in [CharKind.pati, .komiser, .blob] where partner != kind {
        for side in [1.0, -1.0] as [CGFloat] {
            let shot = shoot(fresh { $0.hug = 1; $0.hugSide = side; $0.hugPartner = partner; $0.tilt = 6 * side }, glow: false, bodyOnly: true)
            let r = charFX(partner).hugRest, rest = pt(side > 0 ? 2 * kSvgFootX - r.x : r.x, r.y)   // yandakinin bize bakan omzu
            // yandaki kHugReach ötede, -6·side eğik (iskeletteki gibi ayakların 50 pt üstünden döner); bizim SVG'mize çevir
            let a = -6 * side * .pi / 180, k = kScale, v = pt((rest.x - kSvgFootX) * k, (rest.y - kSvgFootY) * k + 50)
            let w = pt(v.x * cos(a) - v.y * sin(a) + side * kHugReach, v.x * sin(a) + v.y * cos(a) - 50)
            let target = pt(kSvgFootX + w.x / k, kSvgFootY + w.y / k)
            let label = "\(side > 0 ? "sağ" : "sol") kol, \(partner.rawValue)"
            guard let d = shot.openHands.map(shot.svg).map({ hypot($0.x - target.x, $0.y - target.y) }).min() else { missing.append(label); continue }
            if d >= worst.0 { worst = (d, label) }
        }
    }
    out.append(Check(id: .hug, ok: missing.isEmpty && worst.0 <= 30, rule: "Sarılma: avuç yandakinin hugRest'inde ≤ 30",
                     value: missing.isEmpty ? "en uzak \(f(worst.0)) (\(worst.1))" : "açık avuç çizilmedi: " + missing.joined(separator: "; ")))

    // highFivePalm: tam kalkmış sağ açık avuç; uyarlanan kol (highFiveRank > 0) kendi avuç yüksekliğine uzatılır
    let def = kind.def
    let five = shoot(fresh { raiseHand($0, .open); $0.gestureSide = 1; if def.highFiveRank > 0 { $0.highFivePalmY = def.highFivePalm.y } }, glow: false, bodyOnly: true)
    if let p = five.openHands.map(five.svg).max(by: { $0.x < $1.x }) {
        let m = pt(p.x - kSvgFootX, p.y)
        out.append(Check(id: .palm, ok: hypot(m.x - def.highFivePalm.x, m.y - def.highFivePalm.y) <= 12, rule: "highFivePalm çizilen avuç ±12",
                         value: "(\(f(def.highFivePalm.x)), \(f(def.highFivePalm.y))), ölçülen (\(f(m.x)), \(f(m.y)))"))
    } else {
        out.append(Check(id: .palm, ok: false, rule: "highFivePalm çizilen avuç ±12", value: "el hareketinde açık avuç çizilmedi"))
    }
    return out
}

@MainActor
func runAudit(_ kinds: [CharKind]) -> Bool {
    let poses = posePreviews()
    print("DockPet --audit: art bible §12'nin ölçülebilen maddeleri. SVG birimi; pozlar --render'dakiler (t = 1); pencere 1×'te",
          "x \(range(kSvgFootX - kWinW / 2 / kScale, kSvgFootX + kWinW / 2 / kScale)), y \(range(kSvgFootY - (kWinH - kFootPad) / kScale, kSvgFootY + kFootPad / kScale));",
          "gövde alfa > %50, ışıltı alfa > %5.")
    var allOK = true
    for kind in kinds {
        let checks = audit(kind, poses: poses), excused = kind.def.ruleExceptions
        let ok = checks.allSatisfy { $0.ok || excused[$0.id] != nil }
        allOK = allOK && ok
        let anyExcused = checks.contains { !$0.ok && excused[$0.id] != nil }
        print("\n\(kind.title) (\(kind.rawValue)): \(ok ? (anyExcused ? "PASS (istisnalı)" : "PASS") : "FAIL")")
        for c in checks {
            let mark = c.ok ? "PASS" : excused[c.id] != nil ? "İSTİSNA" : "FAIL"
            print("  \(mark.padding(toLength: 7, withPad: " ", startingAt: 0)) \(c.rule.padding(toLength: 44, withPad: " ", startingAt: 0)) \(c.value)")
            if !c.ok, let why = excused[c.id] { print("          gerekçe: \(why)") }
            for n in c.notes { print("          \(n)") }
        }
        // istisna yazılmış ama artık geçen madde: listeden silinmeli
        for c in checks where c.ok && excused[c.id] != nil { print("  uyarı: \(c.id.rawValue) istisnası artık gereksiz, ruleExceptions'tan sil") }
    }
    gSize = 1; gChar = .fallback
    print("""

    Elle kontrol (ölçülmez; önizlemelere bak): önden çizim ve kol/kulak simetrisi; siyah kontur yok, çizgi ≥ 8, ifade şekli ≥ 40;
    kafa/yüz boyun ≥ %45'i; ışıltı doygun, açık parçaların koyu kenarı, yüz koyu zeminde, yer gölgesi yumuşak; ağız 0,4 / 1 / 1,3;
    7. bölümdeki her alana tepki; öfke; 13 ortak ziyaret hareketi (HandPal, el hareketi açısı, punchReach); hugRest'in omuzda olması;
    iki özel ziyaret hareketi; 10. bölümdeki kayıt noktaları; 11. bölümdeki önizlemeler.
    """)
    return allOK
}
