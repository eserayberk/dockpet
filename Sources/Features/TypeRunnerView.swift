import SwiftUI

// MARK: - Hızlı yazma kartı (Oyunlar › Hızlı yazma): WPM testi gibi metin; takipçi arkadan gelir

let kTypingCardWidth: CGFloat = 470
func typingWindowSize() -> CGSize { CGSize(width: kTypingCardWidth + kCardPad * 2, height: 330) }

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
                .fill(hex(0x17151F))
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
            let wrong = now - r.wrongAt < 0.25
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: "keyboard.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(.white.opacity(0.55))
                    Text("Hızlı yazma").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.85))
                    Spacer(minLength: 4)
                    stat("\(typingSeconds(r.elapsed)) sn", hex(0xFFB547))
                    stat("\(r.wpm) wpm", .white.opacity(0.8))
                    stat("rekor \(typingSeconds(r.best))", .white.opacity(0.4))
                }
                Canvas { g, size in drawTypingText(g, size: size, r: r, t: t, wrong: wrong) }
                    .frame(height: 168)
                Text(r.over ? "Boşluk ya da Enter: yeniden · Esc: çık"
                            : r.pos == 0 ? "Yazmaya başla: takipçi arkandan geliyor · Esc: çık" : "Yanlış harf yazılmaz · Esc: çık")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.4))
            }
            .padding(16)
            .frame(width: kTypingCardWidth)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(hex(0x17151F))
                    // tehlike ışıltısı: takipçi yaklaştıkça üstten kızarır, uzaktayken hafif yeşil
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(LinearGradient(stops: [.init(color: hex(0xE5484D, 0.05 + 0.4 * Double(r.danger)), location: 0),
                                                     .init(color: hex(0x3FB950, 0.14 * Double(1 - r.danger)), location: 0.5),
                                                     .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder((wrong ? hex(0xE5484D) : .white).opacity(wrong ? 0.8 : 0.08), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 5)
        }
    }

    func stat(_ s: String, _ c: Color) -> some View {
        Text(s).font(.system(size: 12.5, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(c)
    }
}

/// Metin: yazılanlar parlak, kalanı sönük, aşağıdaki satırlar giderek kaybolur; imleç kırmızı çubuk. Takipçi metnin altında
/// parlayan kırmızı bir çizgidir. İmlecin satırı ikinci satırda durur (üstte yazılan bir satır)
func drawTypingText(_ g: GraphicsContext, size: CGSize, r: TypeRunner, t: Double, wrong: Bool) {
    let font = Font.system(size: 19, weight: .medium, design: .monospaced)
    let charW = g.resolve(Text("M").font(font)).measure(in: CGSize(width: 100, height: 100)).width
    let lineH: CGFloat = 34
    let lines = typingWrap(r.text, cols: max(10, Int(size.width / charW) - 1))
    let cur = lines.firstIndex { $0.contains(r.pos) } ?? max(0, lines.count - 1)
    let first = max(0, cur - 1), pacer = Int(floor(r.pacer))
    for (row, li) in (first..<min(lines.count, first + 5)).enumerated() {
        let range = lines[li]
        let y = CGFloat(row) * lineH + lineH / 2
        let fade = row <= 2 ? 1.0 : (row == 3 ? 0.45 : 0.18)
        var text = Text("")
        for i in range {
            let c: Color = i < r.pos ? .white : .white.opacity(0.38)
            text = text + Text(String(r.text[i])).foregroundColor(c)
        }
        var lg = g
        lg.opacity = fade
        lg.draw(lg.resolve(text.font(font)), at: pt(0, y), anchor: .leading)
        // takipçi: metnin altında kırmızı, parlayan çizgi
        if range.contains(pacer) || (pacer >= range.upperBound && li == lines.count - 1) {
            let x = CGFloat(pacer - range.lowerBound) * charW
            var glow = g
            glow.addFilter(.blur(radius: 4))
            glow.fill(Path(CGRect(x: x - 2, y: y + 13, width: charW + 4, height: 4)), with: .color(hex(0xE5484D, 0.9)))
            g.fill(Path(roundedRect: CGRect(x: x, y: y + 13, width: charW, height: 2.5), cornerRadius: 1.2), with: .color(hex(0xFF6B5E)))
        }
        // imleç: kırmızı çubuk; yanlış harfte titrer
        if li == cur {
            let x = CGFloat(r.pos - range.lowerBound) * charW + (wrong ? CGFloat(sin(t * 60)) * 2 : 0)
            let bar = Path(roundedRect: CGRect(x: x - 1, y: y - 13, width: 2.6, height: 26), cornerRadius: 1.3)
            var glow = g
            glow.addFilter(.blur(radius: 5))
            glow.fill(bar, with: .color(hex(0xFF5A4A, 0.9)))
            g.fill(bar, with: .color(hex(0xFF5A4A)))
        }
    }
    if r.over {
        g.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 12), with: .color(hex(0x17151F, 0.8)))
        let rec = r.best <= r.elapsed + 0.001
        let msg = g.resolve(Text(rec ? "Yeni rekor! 🏆" : "Yakalandın!").font(.system(size: 24, weight: .heavy, design: .rounded))
            .foregroundColor(hex(rec ? 0xFFB547 : 0xFF6B5E)))
        let sub = g.resolve(Text("\(typingSeconds(r.elapsed)) sn · \(r.wpm) wpm · \(r.done) kelime")
            .font(.system(size: 13.5, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.85)))
        g.draw(msg, at: pt(size.width / 2, size.height / 2 - 14), anchor: .center)
        g.draw(sub, at: pt(size.width / 2, size.height / 2 + 16), anchor: .center)
    }
}

/// Kartın klavyesi: tuşları oyuna verir (yalnız bu kart anahtar penceredeyken; başka uygulamaya yazı gitmez)
final class TypingKeyView: NSView {
    var onKey: (NSEvent) -> Void = { _ in }
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with e: NSEvent) { onKey(e) }
}
