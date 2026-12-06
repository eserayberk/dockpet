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

/// Genel sekmesindeki karakter satırı: seçili karakteri gösterir, tıklayınca karakter paneli açılır
struct CharacterRow: View {
    @ObservedObject var m: SettingsModel
    @State private var hover = false
    var body: some View {
        Button { m.picking = true } label: {
            HStack(spacing: 10) {
                CharThumb(kind: m.character)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Karakter")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("\(m.character.title) · \(CharKind.allCases.count) karakter")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(hover ? 0.8 : 0.45))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(hover ? 0.08 : 0.035)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .opacity(m.shown ? 1 : 0)
        .offset(y: m.shown ? 0 : 8)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: m.shown)
    }
}

/// Seçili karakterin yuvarlak içinde küçük, durağan hâli
struct CharThumb: View {
    let kind: CharKind
    var body: some View {
        Canvas { g, _ in
            let saved = gSize
            gSize = 1
            let s = PetState()
            s.charOverride = kind
            s.noGlow = true
            renderScene(&g, size: CGSize(width: kWinW, height: kWinH), t: 1, s: s)
            gSize = saved
        }
        .frame(width: kWinW, height: kWinH)
        .scaleEffect(0.24, anchor: .bottom)
        .frame(width: 30, height: 36, alignment: .bottom)
        .frame(width: 30, height: 30, alignment: .top)                    // ayak payı dışarıda kalsın
        .background(zGreen.opacity(0.18))
        .clipShape(Circle())
        .allowsHitTesting(false)
    }
}

/// Karakter paneli: bütün karakterler 3 sütunlu ızgarada; 9'dan fazlası kaydırılır
struct CharacterPanel: View {
    @ObservedObject var m: SettingsModel
    var body: some View {
        let grid = LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(CharKind.allCases, id: \.self) { k in CharChip(kind: k, selected: m.character == k) { m.onCharacter(k) } }
        }
        VStack(alignment: .leading, spacing: 10) {
            Button { m.picking = false } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left").font(.system(size: 11, weight: .bold))
                    Text("Karakterler").font(.system(size: 13, weight: .bold, design: .rounded))
                    Text("\(CharKind.allCases.count)")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.horizontal, 6)
                        .frame(height: 17)
                        .background(Capsule().fill(.white.opacity(0.08)))
                    Spacer()
                }
                .foregroundStyle(.white)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            if CharKind.allCases.count > 9 && !m.previewNoScroll {
                LaneScroll { grid }.frame(height: 3.5 * 113 + 3 * 8)     // 3,5 satır: yarım görünen satır kaydırılabildiğini belli eder (kart 113, ara 8)
            } else {
                grid
            }
        }
    }
}

struct CharChip: View {
    let kind: CharKind
    let selected: Bool
    let action: () -> Void
    @State private var hover = false
    @State private var still = PetState()
    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
                    Canvas { g, _ in
                        let saved = gSize
                        gSize = 1
                        still.charOverride = kind
                        still.squash = hover ? CGFloat(sin(tl.date.timeIntervalSinceReferenceDate * 9)) * 0.03 : 0
                        renderScene(&g, size: CGSize(width: kWinW, height: kWinH), t: tl.date.timeIntervalSinceReferenceDate, s: still)
                        gSize = saved
                    }
                    .frame(width: kWinW, height: kWinH)
                    .scaleEffect(0.5, anchor: .bottom)
                    .frame(width: 80, height: 84, alignment: .bottom)
                    .clipped()
                    .allowsHitTesting(false)                           // küçültülen önizlemenin görünmez alanı yukarıdaki düğmeyi örtmesin
                }
                Text(kind.title)
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(selected ? zGreen : .white.opacity(0.75))
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(selected ? 0.09 : (hover ? 0.06 : 0.035))))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(selected ? zGreen.opacity(0.8) : .clear, lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
    }
}
