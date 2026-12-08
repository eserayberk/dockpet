import SwiftUI

// MARK: - Oyunlar paneli (radyal menü › Oyunlar): oyunlar karakter paneli gibi 3 sütunlu ızgarada

enum GameKind: CaseIterable {
    case basketball, juggle, balloons, typing

    var title: String {
        switch self {
        case .basketball: return "Basketbol"
        case .juggle: return "Top sektirme"
        case .balloons: return "Balon patlatma"
        case .typing: return "Hızlı yazma"
        }
    }
}

let kGamesCardWidth: CGFloat = 292
func gamesWindowSize() -> CGSize { CGSize(width: kGamesCardWidth + kCardPad * 2, height: 420) }

final class GamesModel: ObservableObject {
    @Published var shown = false
    @Published var tailX: CGFloat = 0
    @Published var running: Set<GameKind> = []
    var onPick: (GameKind) -> Void = { _ in }
    var onClose: () -> Void = {}
}

struct GamesView: View {
    @ObservedObject var m: GamesModel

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
        .frame(width: gamesWindowSize().width)
        .frame(maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .scaleEffect(m.shown ? 1 : 0.5, anchor: UnitPoint(x: 0.5 + m.tailX / gamesWindowSize().width, y: 1))
        .opacity(m.shown ? 1 : 0)
        .animation(.spring(response: 0.36, dampingFraction: 0.72), value: m.shown)
    }

    var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "gamecontroller.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(zGreen)
                Text("Oyunlar")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer(minLength: 4)
                CloseButton(action: m.onClose)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(GameKind.allCases, id: \.self) { g in GameChip(kind: g, running: m.running.contains(g)) { m.onPick(g) } }
            }
        }
        .padding(14)
        .frame(width: kGamesCardWidth)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [hex(0x2F2949), hex(0x1E1A2E)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(LinearGradient(colors: [zGreen.opacity(0.55), zGreen.opacity(0.12)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 5)
    }
}

/// Oyun kartı: karakter kartı (`CharChip`) gibi; açık olan oyun yeşil çerçeveli
struct GameChip: View {
    let kind: GameKind
    let running: Bool
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Canvas { g, size in
                    switch kind {
                    case .basketball:
                        let k: CGFloat = 0.42
                        var h = g
                        h.translateBy(x: size.width / 2 - basketPt(0, 0, k: k).x, y: 4)
                        drawHoopBack(h, k: k)
                        drawHoopFront(h, k: k, score: 0, swish: 0, t: 0, close: 0, closeHover: false)
                        drawBasketball(g, at: pt(size.width / 2 + 22, size.height - 14), k: 0.45, spin: hover ? 1.2 : 0.3)
                    case .juggle:
                        // havadaki top, altında sektirme yayları, üstünde seri
                        var arcs = Path()
                        for (i, w) in [22, 14].enumerated() {
                            let y = size.height - 6 - CGFloat(i) * 8
                            arcs.move(to: pt(size.width / 2 - CGFloat(w), y)); arcs.addQuadCurve(to: pt(size.width / 2 + CGFloat(w), y), control: pt(size.width / 2, y - 10))
                        }
                        g.stroke(arcs, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 4]))
                        drawFootball(g, at: pt(size.width / 2, size.height - 38), k: 0.6, spin: hover ? 1.2 : 0.3)
                        var c = g
                        c.translateBy(x: size.width / 2 - ballRigPt(0, 0, k: 0.6).x, y: 4 - ballRigPt(0, BasketGame.juggleCounter.y + 19, k: 0.6).y)
                        drawJuggleCounter(c, k: 0.6, streak: 12, best: 34)
                    case .balloons:
                        drawBalloon(g, at: pt(size.width / 2 - 16, 26), r: 13, color: 0xFF5A5F, sway: 0.4)
                        drawBalloon(g, at: pt(size.width / 2 + 18, 18), r: 9, color: 0x5AC8FA, sway: -0.5)
                        drawBalloon(g, at: pt(size.width / 2 + 6, 44), r: 11, color: 0x9BE04A, sway: 0.2)
                        // tıklayan imleç
                        var arrow = g
                        arrow.translateBy(x: size.width / 2 - 6, y: 52)
                        var cur = Path()
                        cur.move(to: .zero); cur.addLine(to: pt(0, 18)); cur.addLine(to: pt(5, 13)); cur.addLine(to: pt(9, 21))
                        cur.addLine(to: pt(12, 20)); cur.addLine(to: pt(8, 12)); cur.addLine(to: pt(14, 12)); cur.closeSubpath()
                        arrow.fill(cur, with: .color(.white))
                        arrow.stroke(cur, with: .color(hex(0x1E1A2E)), lineWidth: 1.2)
                    case .typing:
                        // akan kelimeler
                        for (i, (w, y)) in [("kedi", 22.0), ("balon", 46.0), ("hız", 70.0)].enumerated() {
                            let t = g.resolve(Text(w).font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundColor(i == 1 ? hex(0x9BE04A) : .white.opacity(0.8)))
                            let x = size.width / 2 + CGFloat(i % 2 == 0 ? 8 : -6)
                            let ts = t.measure(in: CGSize(width: 100, height: 30))
                            g.fill(Path(roundedRect: CGRect(x: x - ts.width / 2 - 6, y: y - 9, width: ts.width + 12, height: 18), cornerRadius: 9),
                                   with: .color(hex(0x3A3456)))
                            g.draw(t, at: pt(x, y), anchor: .center)
                            var speed = Path()
                            speed.move(to: pt(x + ts.width / 2 + 10, y)); speed.addLine(to: pt(x + ts.width / 2 + 22, y))
                            g.stroke(speed, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        }
                    }
                }
                .frame(width: 80, height: 84)
                .allowsHitTesting(false)
                Text(kind.title)
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(running ? zGreen : .white.opacity(0.75))
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(running ? 0.09 : (hover ? 0.06 : 0.035))))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(running ? zGreen.opacity(0.8) : .clear, lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
    }
}
