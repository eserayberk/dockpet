import SwiftUI

// MARK: - Hızlı yazma kartı (Oyunlar › Hızlı yazma): kelimeler sağdan karaktere doğru akar

let kTypingCardWidth: CGFloat = 360
func typingWindowSize() -> CGSize { CGSize(width: kTypingCardWidth + kCardPad * 2, height: 260) }

final class TypingModel: ObservableObject {
    @Published var shown = false
    @Published var tailX: CGFloat = 0
    let runner: TypeRunner
    init(runner: TypeRunner) { self.runner = runner }
}

/// Süre: "23,4"
func typingSeconds(_ s: Double) -> String { String(format: "%.1f", s).replacingOccurrences(of: ".", with: ",") }

struct TypingView: View {
    @ObservedObject var m: TypingModel

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            card
            Tail()
                .fill(hex(0x1E1A2E))
                .frame(width: 20, height: 10)
                .offset(x: m.tailX, y: -1)
        }
        .padding(kCardPad)
        .frame(width: typingWindowSize().width)
        .frame(maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .scaleEffect(m.shown ? 1 : 0.5, anchor: UnitPoint(x: 0.5 + m.tailX / typingWindowSize().width, y: 1))
        .opacity(m.shown ? 1 : 0)
        .animation(.spring(response: 0.36, dampingFraction: 0.72), value: m.shown)
    }

    var card: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: gRenderingPreviews)) { tl in
            let r = m.runner, now = CACurrentMediaTime(), t = gRenderingPreviews ? 1 : tl.date.timeIntervalSinceReferenceDate   // --render: saat sabit
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "keyboard.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(zGreen)
                    Text("Hızlı yazma").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white)
                    Spacer(minLength: 4)
                    Text("⏱ \(typingSeconds(r.elapsed)) sn")
                        .font(.system(size: 15, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(hex(0xFFB547))
                    Text("rekor \(typingSeconds(r.best))")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(.white.opacity(0.55))
                }
                Canvas { g, size in drawTypingTrack(g, size: size, r: r, t: t, wrong: now - r.wrongAt < 0.25) }
                    .frame(height: 96)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.04)))
                Text(r.over ? "Boşluk ya da Enter: yeniden · Esc: çık" : "\(r.done) kelime · yanlış harf yazılmaz · Esc: çık")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .padding(14)
            .frame(width: kTypingCardWidth)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [hex(0x2F2949), hex(0x1E1A2E)], startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [(now - r.wrongAt < 0.25 ? hex(0xE5484D) : zGreen).opacity(0.7), zGreen.opacity(0.12)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 5)
        }
    }
}

/// Yol: solda koşan karakter, sağdan akan kelimeler (öndekinin yazılan harfleri yeşil); kelime yaklaştıkça yol kızarır
func drawTypingTrack(_ g: GraphicsContext, size: CGSize, r: TypeRunner, t: Double, wrong: Bool) {
    let runnerW: CGFloat = 58, left = runnerW + 6, right = size.width - 8
    let danger = 1 - min(1, (r.queue.first?.x ?? 1) / 0.35)
    if danger > 0 {
        g.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: left + (right - left) * 0.3, height: size.height), cornerRadius: 12),
               with: .linearGradient(Gradient(colors: [hex(0xE5484D, 0.35 * Double(danger)), hex(0xE5484D, 0)]),
                                     startPoint: .zero, endPoint: pt(left + (right - left) * 0.3, 0)))
    }
    var lane = Path()
    lane.move(to: pt(left, size.height - 14)); lane.addLine(to: pt(right, size.height - 14))
    g.stroke(lane, with: .color(.white.opacity(0.15)), style: StrokeStyle(lineWidth: 2, dash: [6, 6], dashPhase: CGFloat(t * 80 * (1 + Double(r.speed) * 4))))
    // koşan karakter (küçük); oyun bitince sersemlemiş
    var pg = g
    pg.translateBy(x: runnerW / 2 - kWinW * 0.3 / 2, y: size.height - kWinH * 0.3)
    pg.scaleBy(x: 0.3, y: 0.3)
    let s = PetState()
    s.noGlow = true
    s.walking = !r.over
    s.walkPhase = CGFloat(t * 14)
    s.facing = 1
    s.look = CGPoint(x: 0.8, y: 0)
    s.dizzy = r.over ? 1 : 0
    s.mouth = r.over ? 1.3 : 1.05
    let saved = gSize
    gSize = 1
    renderScene(&pg, size: CGSize(width: kWinW, height: kWinH), t: t, s: s)
    gSize = saved
    // kelimeler: öndeki büyük ve parlak
    for (i, w) in r.queue.enumerated().reversed() {
        let front = i == 0
        let x = left + w.x * (right - left)
        let typed = front ? r.typed : 0
        var text = Text("")
        for (j, ch) in w.text.enumerated() {
            text = text + Text(String(ch)).foregroundColor(j < typed ? hex(0x9BE04A) : (front ? .white : .white.opacity(0.55)))
        }
        let rt = g.resolve(text.font(.system(size: front ? 19 : 15, weight: .heavy, design: .rounded)))
        let ts = rt.measure(in: CGSize(width: 400, height: 40))
        let c = pt(min(right - ts.width / 2 - 10, max(left + ts.width / 2 + 10, x + ts.width / 2)), size.height / 2 - 6)
        let pill = Path(roundedRect: CGRect(x: c.x - ts.width / 2 - 10, y: c.y - ts.height / 2 - 4, width: ts.width + 20, height: ts.height + 8),
                        cornerRadius: (ts.height + 8) / 2)
        g.fill(pill, with: .color(front ? (wrong ? hex(0xE5484D, 0.55) : hex(0x3A3456)) : hex(0x2B2545, 0.8)))
        if front { g.stroke(pill, with: .color(hex(0xFFB547, 0.8)), lineWidth: 1.5) }
        g.draw(rt, at: c, anchor: .center)
    }
    if r.over {
        g.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 12), with: .color(hex(0x1E1A2E, 0.72)))
        let rec = r.best <= r.elapsed + 0.001
        let msg = g.resolve(Text(rec ? "Yeni rekor! 🏆" : "Yakalandın!").font(.system(size: 20, weight: .heavy, design: .rounded))
            .foregroundColor(hex(0xFFB547)))
        let sub = g.resolve(Text("\(typingSeconds(r.elapsed)) sn · \(r.done) kelime").font(.system(size: 12.5, weight: .bold, design: .rounded))
            .foregroundColor(.white.opacity(0.85)))
        g.draw(msg, at: pt(size.width / 2 + 20, size.height / 2 - 12), anchor: .center)
        g.draw(sub, at: pt(size.width / 2 + 20, size.height / 2 + 14), anchor: .center)
    }
}

/// Kartın klavyesi: tuşları oyuna verir (yalnız bu kart anahtar penceredeyken; başka uygulamaya yazı gitmez)
final class TypingKeyView: NSView {
    var onKey: (NSEvent) -> Void = { _ in }
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with e: NSEvent) { onKey(e) }
}
