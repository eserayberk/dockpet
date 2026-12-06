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

/// Kartın altındaki, karaktere bakan ok
struct Tail: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: pt(r.minX, r.minY))
        p.addQuadCurve(to: pt(r.midX, r.maxY), control: pt(r.midX - 2, r.minY + 2))
        p.addQuadCurve(to: pt(r.maxX, r.minY), control: pt(r.midX + 2, r.minY + 2))
        p.closeSubpath()
        return p
    }
}

struct ZSwitch: View {
    let isOn: Bool
    var body: some View {
        ZStack {
            Capsule().fill(isOn ? zGreen : Color.white.opacity(0.2))      // kapalıyken de anahtar olduğu belli olsun
            Capsule().strokeBorder(.white.opacity(isOn ? 0 : 0.2), lineWidth: 1)
            Circle()
                .fill(.white)
                .shadow(color: .black.opacity(0.3), radius: 1.5, x: 0, y: 1)
                .padding(2.5)
                .offset(x: isOn ? 7 : -7)
        }
        .frame(width: 36, height: 21)
        .animation(.spring(response: 0.28, dampingFraction: 0.68), value: isOn)
    }
}

struct ToggleRow: View {
    let icon: String
    let title: String
    let subtitle: String
    let isOn: Bool
    let index: Int
    let shown: Bool
    let action: () -> Void
    @State private var hover = false
    @State private var bump = false

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(isOn ? zGreen.opacity(0.18) : Color.white.opacity(0.06))
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isOn ? zGreen : .white.opacity(0.7))
                    .scaleEffect(bump ? 1.3 : 1)
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)                                                   // küçültme yok: satırlar arası yazı boyu aynı kalsın
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ZSwitch(isOn: isOn)
                .fixedSize()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(hover ? 0.08 : 0.035)))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture {
            action()
            withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { bump = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { bump = false }
            }
        }
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 8)
        .animation(.spring(response: 0.4, dampingFraction: 0.8).delay(shown ? 0.05 + Double(index) * 0.05 : 0), value: shown)
    }
}

/// Önizleme çiziliyor (--render): ImageRenderer ScrollView içeriğini çizemez
var gRenderingPreviews = false

/// Panel içeriği: sığarsa içeriği kadar uzar, sığmazsa kayar; kart hiçbir zaman kesilmez.
/// Hep aynı ScrollView'dur (ViewThatFits gibi düz görünümle yeni bir ScrollView arasında geçiş yapmaz): bölüm açılınca
/// kaydırma en başa dönmez, yazı kutusunun odağı kaybolmaz ve `ScrollViewReader` + `reveal` ile açılan bölüm görünür alana kaydırılır.
struct FitOrScroll<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        if gRenderingPreviews {
            content
        } else {
            HugHeight {
                LaneScroll(outset: kScrollLane) { content }            // çubuk kartın sağ kenar boşluğunda
                    .scrollBounceBehavior(.basedOnSize)
            }
        }
    }
}

/// Kaydırma çubuğunun şeridi: macOS'un üste binen çubuğu (dinlenirken ~7 pt, kenardan ~3 pt içeride) içeriği örtmesin
let kScrollLane: CGFloat = 12

/// Dikey ScrollView; çubuğun kendi şeridi var, içeriğin üstüne binmez.
/// `outset`: ScrollView dıştaki kenar boşluğuna o kadar taşar, içerik aynı kadar içeri çekilir: içeriğin genişliği ve
/// sol/sağ hizası değişmez, çubuk boşlukta durur (kartın 14 pt boşluğu). 0: içerik şerit kadar daralır
/// (kartın içindeki listeler: çubukları dıştaki kartın çubuğuyla aynı sütuna düşmez).
struct LaneScroll<Content: View>: View {
    var outset: CGFloat = 0
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView(.vertical, showsIndicators: true) { content.padding(.trailing, kScrollLane) }
            .padding(.trailing, -outset)
    }
}

/// Tek alt görünümü ideal yüksekliğinde tutar (ScrollView için: içeriğinin yüksekliği), önerilen yükseklikten fazla değil
struct HugHeight: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let s = subviews.first else { return .zero }
        let ideal = s.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: ideal.width, height: min(ideal.height, proposal.height ?? .infinity))
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: b.origin, proposal: ProposedViewSize(b.size))
    }
}

/// Yeni açılan bölümü görünür alana kaydırır: yeni satırlar yerleştikten sonra, en az kaydırmayla (zaten görünüyorsa kıpırdamaz)
func reveal(_ id: String, _ proxy: ScrollViewProxy) {
    DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(id) } }
}

/// Basınca küçülür, üstüne gelince hafifçe parlar: tıklanabilir olduğu belli olsun (devre dışıysa parlamaz).
/// `glow: false`: etiketi AppKit görünümü olan butonlar (GIF ızgarası) için
struct PressStyle: ButtonStyle {
    var glow = true
    func makeBody(configuration: Configuration) -> some View { Pressable(configuration: configuration, glow: glow) }
    private struct Pressable: View {
        let configuration: Configuration
        let glow: Bool
        @Environment(\.isEnabled) private var enabled
        @State private var hover = false
        var body: some View {
            configuration.label
                .brightness(glow && hover && enabled ? 0.08 : 0)
                .scaleEffect(configuration.isPressed ? 0.94 : 1)
                .onHover { hover = $0 }
                .animation(.easeOut(duration: 0.12), value: hover)
                .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
        }
    }
}

/// Yazı kutusu: kartın içine gömülü koyu zemin, görünür kenar, odakta yeşil çerçeve, okunur yer tutucu.
/// Kutunun her yerine tıklamak odaklar. `search`: büyüteç ve temizle düğmesi; `secure`: gizli (API anahtarı).
struct ZField: View {
    let placeholder: String
    @Binding var text: String
    var search = false
    var secure = false
    var mono = false
    @FocusState private var focused: Bool
    @State private var hover = false

    var body: some View {
        HStack(spacing: 7) {
            if search {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(focused ? zGreen : .white.opacity(0.65))
            }
            Group {
                if secure { SecureField("", text: $text) } else { TextField("", text: $text) }
            }
            .textFieldStyle(.plain)
            .focused($focused)
            .accessibilityLabel(placeholder)
            .placeholder(placeholder, when: text.isEmpty)
            .font(.system(size: 12, weight: .medium, design: mono && !text.isEmpty ? .monospaced : .rounded))
            .foregroundStyle(.white)
            if search && !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                }
                .buttonStyle(PressStyle())
                .help("Temizle")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.black.opacity(focused ? 0.34 : 0.26)))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
            .strokeBorder(focused ? zGreen.opacity(0.85) : .white.opacity(hover ? 0.3 : 0.18), lineWidth: focused ? 1.5 : 1))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.12), value: focused)
        .animation(.easeOut(duration: 0.12), value: hover)
    }
}

extension View {
    /// Sistemin soluk yer tutucusu yerine okunur olanı (metin boşken; tıklamayı alttaki kutuya bırakır)
    func placeholder(_ s: String, when empty: Bool) -> some View {
        overlay(alignment: .leading) {
            if empty { Text(s).foregroundStyle(.white.opacity(0.5)).lineLimit(1).allowsHitTesting(false) }
        }
    }
}

/// Küçük yazılı buton görünümü (Vazgeç, Ekle, Engelle…): renkli kapsül; `filled` ana eylem
struct Chip: View {
    let title: String
    var icon: String? = nil
    var color: Color = zGreen
    var filled = false
    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 9, weight: .heavy)) }
            Text(title).font(.system(size: 10.5, weight: .bold, design: .rounded)).lineLimit(1)
        }
        .foregroundStyle(filled ? hex(0x1E1A2E) : color)
        .padding(.horizontal, 9)
        .frame(height: 22)
        .background(Capsule().fill(filled ? color : color.opacity(0.16)))
        .fixedSize()
        .contentShape(Capsule())
    }
}

struct ChipButton: View {
    let title: String
    var icon: String? = nil
    var color: Color = zGreen
    var filled = false
    let action: () -> Void
    var body: some View {
        Button(action: action) { Chip(title: title, icon: icon, color: color, filled: filled) }
            .buttonStyle(PressStyle())
    }
}

struct PillButton: View {
    let icon: String
    let title: String
    var danger = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12, weight: .bold))
                Text(title).font(.system(size: 12.5, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(danger ? (hover ? .white : zRed) : (hover ? zGreen : .white))
            .frame(maxWidth: .infinity)
            .frame(height: 32)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(danger ? zRed.opacity(hover ? 0.85 : 0.14) : Color.white.opacity(hover ? 0.12 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(danger ? zRed.opacity(0.35) : (hover ? zGreen.opacity(0.5) : .white.opacity(0.08)), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.12), value: hover)
    }
}

struct CloseButton: View {
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(.white.opacity(hover ? 0.95 : 0.55))
                .frame(width: 22, height: 22)
                .background(Circle().fill(.white.opacity(hover ? 0.16 : 0.07)))
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
    }
}

/// Klavye odağı alabilen (Esc ile kapanan) ama uygulamayı öne getirmeyen panel
final class KeyPanel: NSPanel {
    var onCancel: () -> Void = {}
    override init(contentRect: NSRect, styleMask: NSWindow.StyleMask, backing: NSWindow.BackingStoreType, defer flag: Bool) {
        super.init(contentRect: contentRect, styleMask: styleMask, backing: backing, defer: flag)
        animationBehavior = .none   // içerik kendi açılış/kapanışını oynatır; macOS'un pencere animasyonu kapanışta kareleri ~0,4 sn durduruyordu
    }
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel() }
}
