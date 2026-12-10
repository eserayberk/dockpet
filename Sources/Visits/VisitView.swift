import SwiftUI
import UniformTypeIdentifiers
import WebKit

// MARK: Ziyaret paneli

final class VisitModel: ObservableObject {
    var previewNoScroll = false                // önizleme: ImageRenderer ScrollView içeriğini çizemez
    @Published var shown = false
    @Published var tailX: CGFloat = 0
    @Published var peers: [VisitPeer] = []
    @Published var selected: String?
    @Published var text = ""
    @Published var status: (text: String, bad: Bool)?
    var attachJob: UUID?                       // son ek seçimi: geç biten ses sıkıştırması eskisinin yerine geçmesin
    @Published var sending = false
    @Published var showIP = false
    @Published var ip = ""
    @Published var recent: [String] = []
    @Published var blocked: Set<String> = []
    @Published var peerQuery = ""                  // "Kime?" listesinde arama
    @Published var showRecent = false              // son gelenler listesi açık
    @Published var showBlocked = false             // engellenenler listesi açık
    @Published var image: VisitImage?              // götürülecek resim/GIF
    @Published var file: VisitFile?                // ya da dosya
    @Published var youtube: String?                // ya da YouTube video kimliği
    @Published var audio: VisitAudio?              // ya da ses
    var hasAttachment: Bool { image != nil || file != nil || youtube != nil || audio != nil }
    func clearAttachment() { image = nil; file = nil; youtube = nil; audio = nil; attachJob = nil }   // bekleyen ses sıkıştırması da düşer
    @Published var dropTarget = false
    @Published var showGIFs = false               // GIF seçici açık
    let gifs = GifPicker()
    var onPickGIF: (Klipy.Gif) -> Void = { _ in }
    var onSend: (VisitAction) -> Void = { _ in }
    var onPickImage: () -> Void = {}
    var onPasteImage: () -> Void = {}
    var onAddIP: () -> Void = {}
    var onRemoveIP: (String) -> Void = { _ in }
    var onBlock: (String) -> Void = { _ in }
    var onClose: () -> Void = {}
}

let kVisitCardWidth: CGFloat = 310
/// Ekranın kullanılabilir yüksekliğini aşmaz (küçük ekranda kart kaydırılır)
func visitWindowSize(_ screen: NSScreen? = nil) -> CGSize {
    CGSize(width: kVisitCardWidth + kCardPad * 2, height: min(860, (screen ?? NSScreen.main)?.visibleFrame.height ?? 860))
}

/// Ziyaret paneli: kartın tamamına resim/GIF bırakılabilir (pano senkron okunur, ⌘V ile aynı okuyucu)
final class VisitHostView: NSHostingView<VisitView> {
    weak var model: VisitModel?
    var onImage: (Data, String) -> Void = { _, _ in }
    var onFile: (URL) -> Void = { _ in }
    /// Resim olmayan dosya (Finder panoya/sürüklemeye simgesini de koyar: o resim sanılmasın diye önce bakılır)
    static func otherFile(_ pb: NSPasteboard) -> URL? {
        (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?
            .first { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image) != true }
    }
    required init(rootView: VisitView) {
        super.init(rootView: rootView)
        registerForDraggedTypes([.fileURL, .png, .tiff, NSPasteboard.PasteboardType(UTType.gif.identifier),
                                 NSPasteboard.PasteboardType(UTType.jpeg.identifier)])
    }
    @MainActor required dynamic init?(coder: NSCoder) { fatalError() }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard Self.otherFile(sender.draggingPasteboard) != nil || VisitImage.read(sender.draggingPasteboard) != nil else { return [] }
        model?.dropTarget = true
        return .copy
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { model?.dropTarget == true ? .copy : [] }
    override func draggingExited(_ sender: NSDraggingInfo?) { model?.dropTarget = false }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        model?.dropTarget = false
        if let u = Self.otherFile(sender.draggingPasteboard) { onFile(u); return true }
        guard let (d, n) = VisitImage.read(sender.draggingPasteboard) else { return false }
        onImage(d, n)
        return true
    }
}

/// Resim ya da oynayan GIF (GIF için NSImageView: SwiftUI Image animasyonu oynatmaz)
struct VisitImageView: View {
    let image: VisitImage
    var fill = false
    var body: some View {
        if image.isGIF {
            GIFView(data: image.data, fill: fill)
        } else if let ns = NSImage(data: image.data) {
            Image(nsImage: ns).resizable().aspectRatio(contentMode: fill ? .fill : .fit)
        }
    }
}

struct GIFView: NSViewRepresentable {
    let data: Data
    var fill = false
    func makeNSView(context: Context) -> NSImageView {
        let v = NSImageView()
        v.image = NSImage(data: data)
        v.animates = true
        v.imageScaling = fill ? .scaleAxesIndependently : .scaleProportionallyUpOrDown
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return v
    }
    func updateNSView(_ v: NSImageView, context: Context) {}
}

/// Gömülü YouTube oynatıcısı (youtube-nocookie). YouTube gömmede yönlendiren (Referer) ister: sayfa bir https kökünden yüklenir.
struct YouTubeEmbed: NSViewRepresentable {
    let id: String
    func makeNSView(context: Context) -> WKWebView {
        let v = WKWebView()
        v.setValue(false, forKey: "drawsBackground")
        let html = """
        <html><body style="margin:0;background:#000"><iframe style="position:fixed;inset:0;width:100%;height:100%;border:0" \
        src="https://www.youtube-nocookie.com/embed/\(id)?playsinline=1&rel=0" referrerpolicy="strict-origin-when-cross-origin" \
        allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen></iframe></body></html>
        """
        v.loadHTMLString(html, baseURL: URL(string: "https://dockpet.app/"))
        return v
    }
    func updateNSView(_ v: WKWebView, context: Context) {}
}

/// Misafirin bıraktığı hediye (resim/GIF, dosya ya da YouTube videosu): hafif eğik polaroid
/// Gelen dosyanın indirme durumu (kartta gösterilir)
final class GiftDownload: ObservableObject {
    @Published var progress: Double?
    @Published var saved = false
    @Published var error: String?
}

struct GiftView: View {
    let gift: VisitGift
    let from: String
    @ObservedObject var dl: GiftDownload
    let onOpen: () -> Void
    let onSave: (() -> Void)?            // KLIPY GIF'lerinde yok (kopyası saklanamaz)
    let onClose: () -> Void
    var onDrag: (Bool) -> Void = { _ in }     // true: sürükleniyor, false: bırakıldı
    @State private var shown = false
    var size: CGSize {
        switch gift {
        case .image(let im):
            let k = min(1, 200 / max(im.px.width, im.px.height))
            return CGSize(width: max(60, im.px.width * k), height: max(60, im.px.height * k))
        case .file(let f): return f.peek == nil ? CGSize(width: 170, height: 110) : CGSize(width: 230, height: 170)
        case .youtube: return CGSize(width: 320, height: 180)
        case .audio: return CGSize(width: 170, height: 110)
        }
    }
    @ViewBuilder var content: some View {
        switch gift {
        case .image(let im):
            VisitImageView(image: im).contentShape(Rectangle()).onTapGesture(perform: onOpen).help("Aç")
        case .file(let f):
            VStack(spacing: 5) {
                if let peek = f.peek {
                    Text(peek)
                        .font(.system(size: 10, design: .monospaced)).foregroundStyle(hex(0x2E2A40, 0.85))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(7)
                        .background(RoundedRectangle(cornerRadius: 4).fill(.white))
                        .clipped()
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(for: UTType(filenameExtension: (f.name as NSString).pathExtension) ?? .data))
                        .resizable().frame(width: 52, height: 52)
                }
                Text(f.name).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(hex(0x2E2A40))
                    .lineLimit(1).truncationMode(.middle)
                Text(dl.progress.map { "İndiriliyor… %\(Int($0 * 100))" } ?? (dl.saved ? "Kaydedildi ✓" : dl.error ?? FileChef.sizeText(f.size)))
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(dl.error != nil && dl.progress == nil ? zRed : hex(0x2E2A40, 0.5))
                    .lineLimit(1)
            }
            .padding(.horizontal, 8).padding(.vertical, f.peek == nil ? 0 : 6)
            .contentShape(Rectangle()).onTapGesture(perform: onOpen).help("İndirilenler'e kaydet")
        case .youtube(let id):
            YouTubeEmbed(id: id)
        case .audio(let a):
            VStack(spacing: 5) {
                Image(systemName: "play.circle.fill").font(.system(size: 40)).foregroundStyle(hex(0x6B5CE7))
                Text(a.name).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(hex(0x2E2A40))
                    .lineLimit(1).truncationMode(.middle)
                Text("Ses · \(a.durationText)").font(.system(size: 9.5, weight: .semibold, design: .rounded)).foregroundStyle(hex(0x2E2A40, 0.5))
            }
            .padding(.horizontal, 8)
            .contentShape(Rectangle()).onTapGesture(perform: onOpen).help("Çal / durdur")
        }
    }
    var body: some View {
        let w = size.width, h = size.height
        VStack(spacing: 7) {
            content
                .frame(width: w, height: h)
                .background(Color(white: 0.94))
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            HStack(spacing: 6) {
                Text("\(from) getirdi 🎁")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(hex(0x2E2A40))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let onSave {
                    let yt = { if case .youtube = gift { return true } else { return false } }()
                    Button(action: onSave) {
                        Image(systemName: yt ? "arrow.up.forward.circle.fill" : "arrow.down.circle.fill").font(.system(size: 15)).foregroundStyle(hex(0x6B5CE7))
                    }
                    .buttonStyle(PressStyle()).help(yt ? "YouTube'da aç" : "İndirilenler'e kaydet")
                } else if case .image = gift {
                    Text("KLIPY").font(.system(size: 8.5, weight: .heavy, design: .rounded)).foregroundStyle(hex(0x2E2A40, 0.4))
                }
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 15)).foregroundStyle(hex(0x2E2A40, 0.35))
                }
                .buttonStyle(PressStyle()).help("Kapat")
            }
            .frame(width: max(w, 150))
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white))
        .shadow(color: .black.opacity(0.35), radius: 10, x: 0, y: 4)
        .rotationEffect(.degrees({ if case .youtube = gift { return 0 } else { return -3 } }()))     // döndürülmüş web görünümü tıklamaları kaçırır
        // pencereyi her yerinden sürükle (tıklama ve butonlar çalışmaya devam eder)
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in onDrag(true) }.onEnded { _ in onDrag(false) })
        .padding(18)
        .scaleEffect(shown ? 1 : 0.3, anchor: .bottom)
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) { shown = true } }
    }
}

/// Yapışkan notta bir satıra en çok bu kadar harf sığar; aşan söz alt satıra geçer, not uzar
let kNoteCols = 20
/// Ekranda en çok bu kadar not kalır; yenisi gelince en eskisi kalkar
let kMaxNotes = 6
/// Mesajı kelime sınırından satırlara böler (kelime satırdan uzunsa ortadan)
func noteLines(_ text: String, cols: Int = kNoteCols) -> [String] {
    let cs = Array(text)
    return typingWrap(cs, cols: cols).map { String(cs[$0]).trimmingCharacters(in: .whitespaces) }
}

/// Misafirin mesajı: ekranda kalan sarı yapışkan not. Genişliği en uzun satır, yüksekliği satır sayısı kadar
struct NoteView: View {
    let text: String
    let from: String
    let onClose: () -> Void
    var onDrag: (Bool) -> Void = { _ in }
    @State private var shown = false
    static let font: NSFont = {
        let f = NSFont.systemFont(ofSize: 15, weight: .semibold)
        return f.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 15) } ?? f
    }()
    var body: some View {
        let lines = noteLines(text)
        let w = max(96, ceil(lines.map { ($0 as NSString).size(withAttributes: [.font: Self.font]).width }.max() ?? 0))
        VStack(alignment: .leading, spacing: 8) {
            Text(lines.joined(separator: "\n"))
                .font(Font(Self.font)).foregroundStyle(hex(0x3B3320))
                .lineSpacing(1)
                .fixedSize()
            Text("— \(from)")
                .font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(hex(0x3B3320, 0.55))
                .lineLimit(1).truncationMode(.tail)
                .frame(width: w, alignment: .trailing)
        }
        .frame(width: w, alignment: .leading)
        .padding(.horizontal, 14).padding(.top, 22).padding(.bottom, 11)
        .background(
            LinearGradient(colors: [hex(0xFFF2A0), hex(0xFFE36E)], startPoint: .top, endPoint: .bottom)
                .overlay(alignment: .top) { hex(0xF2C94C, 0.45).frame(height: 12) }          // yapışkan şerit
        )
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill").font(.system(size: 13)).foregroundStyle(hex(0x3B3320, 0.35))
            }
            .buttonStyle(PressStyle()).help("Kapat").padding(4)
        }
        .shadow(color: .black.opacity(0.3), radius: 8, x: 0, y: 4)
        .rotationEffect(.degrees(2))
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in onDrag(true) }.onEnded { _ in onDrag(false) })
        .padding(18)
        .scaleEffect(shown ? 1 : 0.3, anchor: .bottom)
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) { shown = true } }
    }
}

struct VisitView: View {
    @ObservedObject var m: VisitModel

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
        .frame(width: kVisitCardWidth + kCardPad * 2)
        .frame(maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .scaleEffect(m.shown ? 1 : 0.5, anchor: UnitPoint(x: 0.5 + m.tailX / (kVisitCardWidth + kCardPad * 2), y: 1))
        .opacity(m.shown ? 1 : 0)
        .animation(.spring(response: 0.36, dampingFraction: 0.72), value: m.shown)
    }

    func section(_ s: String) -> some View {
        Text(s.uppercased(with: Locale(identifier: "tr_TR")))
            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
            .foregroundStyle(.white.opacity(0.4))
            .padding(.leading, 3)
    }

    var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "figure.walk.departure")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(zGreen)
                Text("Ziyarete git")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                CloseButton(action: m.onClose)
            }
            if m.showGIFs {
                GifPickerView(p: m.gifs, onPick: m.onPickGIF, onBack: { m.showGIFs = false })
            } else {
                // küçük ekranda / çok Mac varken kart pencereye sığmazsa kaydırılır; açılan liste ve durum satırı görünür alana gelir
                ScrollViewReader { proxy in
                    FitOrScroll { form }
                        .onChange(of: m.showRecent) { _, v in if v { reveal("recent", proxy) } }
                        .onChange(of: m.showBlocked) { _, v in if v { reveal("blocked", proxy) } }
                        .onChange(of: m.status?.text) { _, v in if v != nil { reveal("status", proxy) } }
                }
            }
        }
        .padding(14)
        .frame(width: kVisitCardWidth)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [hex(0x2F2949), hex(0x1E1A2E)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(LinearGradient(colors: [zGreen.opacity(0.55), zGreen.opacity(0.12)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 5)
    }

    var form: some View {
        VStack(alignment: .leading, spacing: 8) {
            section("Kime?")
            peerList
            section("Mesaj (isteğe bağlı)")
            ZField(placeholder: "Ör. Toplantıya gel!", text: $m.text)
                .onChange(of: m.text) { _, v in if v.count > 60 { m.text = String(v.prefix(60)) } }
            section("Resim, GIF, dosya ya da YouTube (isteğe bağlı)")
            imageRow
            ForEach(VisitAction.groups, id: \.self) { g in
                section(g == "Özel" ? "\(gChar.genitive) özel hareketleri" : g)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(VisitAction.allCases.filter { $0.group == g && ($0.owner == nil || $0.owner == gChar) }, id: \.self) { a in actionButton(a) }
                }
            }
            if let st = m.status {
                HStack(spacing: 6) {
                    Image(systemName: st.bad ? "exclamationmark.triangle.fill" : (m.sending ? "antenna.radiowaves.left.and.right" : "checkmark.circle.fill"))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(st.bad ? zRed : zGreen)
                    Text(st.text)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.8))
                        .lineLimit(2)
                }
                .id("status")
            }
            if !m.recent.isEmpty || !m.blocked.isEmpty { recentRow }
        }
    }

    /// Ekin küçük önizlemesi, adı ve alt satırı
    @ViewBuilder var attachThumb: some View {
        if let im = m.image {
            VisitImageView(image: im, fill: true)
        } else if let f = m.file {
            Image(nsImage: NSWorkspace.shared.icon(for: UTType(filenameExtension: (f.name as NSString).pathExtension) ?? .data)).resizable()
        } else if m.audio != nil {
            Image(systemName: "waveform").font(.system(size: 18, weight: .bold)).foregroundStyle(zGreen)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(zGreen.opacity(0.15))
        } else if let id = m.youtube {
            AsyncImage(url: URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg")) { $0.resizable().aspectRatio(contentMode: .fill) }
                placeholder: { Image(systemName: "play.rectangle.fill").font(.system(size: 18)).foregroundStyle(zRed) }
        }
    }
    var attachText: (title: String, sub: String, send: String, icon: String) {
        if let im = m.image { return (im.name, "\(im.ext.uppercased()) · \(FileChef.sizeText(Int64(im.data.count)))", "Resmi götür", "gift.fill") }
        if let f = m.file { return (f.name, FileChef.sizeText(f.size), "Dosyayı götür", "doc.fill") }
        if let a = m.audio { return (a.name, "Ses · \(a.durationText) · \(FileChef.sizeText(Int64(a.data.count)))", "Sesi götür", "waveform") }
        return ("YouTube videosu", m.youtube ?? "", "Videoyu götür", "play.rectangle.fill")
    }

    /// Ek (resim/dosya/video): küçük önizleme + kaldır; yoksa seç/sürükle/yapıştır alanı (kartın tamamı bırakma hedefi)
    @ViewBuilder var imageRow: some View {
        if m.hasAttachment {
            let at = attachText
            VStack(spacing: 6) {
                HStack(spacing: 9) {
                    attachThumb
                        .frame(width: 40, height: 40)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(at.title)
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.95))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(at.sub)
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    Spacer(minLength: 4)
                    CloseButton(action: m.clearAttachment).help("Eki kaldır")
                }
                .padding(.horizontal, 8)
                .frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(zGreen.opacity(0.1)))
                let off = m.sending || m.selected == nil
                Button { m.onSend(.wave) } label: {
                    Label(at.send, systemImage: at.icon)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(hex(0x1E1A2E))
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(zGreen))
                        .opacity(off ? 0.4 : 1)
                }
                .buttonStyle(PressStyle())
                .disabled(off)
            }
        } else {
            HStack(spacing: 6) {
            Button(action: m.onPickImage) {
                HStack(spacing: 6) {
                    Image(systemName: "photo.on.rectangle.angled").font(.system(size: 12, weight: .semibold))
                    Text("Seç, sürükle ya da ⌘V")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                }
                .foregroundStyle(m.dropTarget ? zGreen : .white.opacity(0.85))
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(m.dropTarget ? zGreen.opacity(0.14) : .white.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(m.dropTarget ? zGreen.opacity(0.8) : .white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            do {
                Button { m.gifs.hasKey = Klipy.key != nil; m.showGIFs = true } label: {   // anahtar ayarlardan silinmiş olabilir
                    Text("GIF")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(zGreen)
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.07)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .help("GIF ara (KLIPY)")
            }
            Button(action: m.onPasteImage) {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(zGreen)
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.07)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .help("Panodan yapıştır (kopyalanan resim, GIF, dosya ya da YouTube bağlantısı)")
            }
        }
    }

    var peerList: some View {
        VStack(spacing: 4) {
            PeerPicker(peers: m.peers, query: $m.peerQuery, selected: m.selected, noScroll: m.previewNoScroll,
                       onRemoveIP: m.onRemoveIP, onPick: { m.selected = $0.id })
            if m.showIP {
                HStack(spacing: 6) {
                    ZField(placeholder: "IP adresi, ör. 192.168.1.20", text: $m.ip)
                        .onSubmit(m.onAddIP)
                    ChipButton(title: "Ekle", icon: "plus", filled: true, action: m.onAddIP)
                }
            } else {
                ChipButton(title: "IP ile ekle", icon: "plus") { m.showIP = true }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    func actionButton(_ a: VisitAction) -> some View {
        let off = m.sending || m.selected == nil
        return Button { m.onSend(a) } label: {
            VStack(spacing: 3) {
                Image(systemName: a.icon).font(.system(size: 13, weight: .bold))
                Text(a.title)                                          // uzun ad küçülmez, iki satıra iner
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.9)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Mac seçilmeden: renksiz ve sönük ama okunur (renkli yazıyı %40'a indirmek okunmuyordu)
            .foregroundStyle(off ? Color.white.opacity(0.5) : hex(a.color))
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(off ? 0.04 : 0.06)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .disabled(off)
    }

    /// Son gelenler ve engellenenler: ayrı, açılıp kapanan listeler (varsayılan kapalı); satıra tıklamak engeller / engeli kaldırır
    var recentRow: some View {
        let recent = m.recent.filter { !m.blocked.contains($0) }
        let blocked = m.blocked.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return VStack(alignment: .leading, spacing: 6) {
            if !recent.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    foldHeader("Son gelenler", recent.count, icon: "clock.arrow.circlepath", open: $m.showRecent)
                    if m.showRecent { ForEach(recent, id: \.self) { nameRow($0, blocked: false) } }
                }
                .id("recent")
            }
            if !blocked.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    foldHeader("Engellenenler", blocked.count, icon: "nosign", open: $m.showBlocked)
                    if m.showBlocked { scrollIfLong(blocked.count, noScroll: m.previewNoScroll, VStack(spacing: 4) { ForEach(blocked, id: \.self) { nameRow($0, blocked: true) } }) }
                }
                .id("blocked")
            }
        }
    }

    /// Açılır liste başlığı: düz etiket değil, buton (kenarlı, cümle düzeninde, sayı rozeti ve dönen ok)
    func foldHeader(_ title: String, _ count: Int, icon: String, open: Binding<Bool>) -> some View {
        let on = open.wrappedValue
        return Button { open.wrappedValue.toggle() } label: {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
                Text("\(count)")
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.horizontal, 6)
                    .frame(height: 16)
                    .background(Capsule().fill(.white.opacity(0.12)))
                Spacer()
                Image(systemName: "chevron.down")
                    .font(.system(size: 9.5, weight: .heavy))
                    .foregroundStyle(on ? zGreen : .white.opacity(0.75))
                    .rotationEffect(.degrees(on ? 0 : -90))
                    .animation(.easeOut(duration: 0.15), value: on)
            }
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.03)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.white.opacity(on ? 0.12 : 0.2), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityValue(on ? "Açık" : "Kapalı")
    }

    /// Satırın tamamı buton; sağdaki kapsül ne olacağını söyler
    func nameRow(_ n: String, blocked b: Bool) -> some View {
        Button { m.onBlock(n) } label: {
            HStack(spacing: 8) {
                Image(systemName: b ? "nosign" : "person.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(b ? zRed : .white.opacity(0.6))
                    .frame(width: 16)
                Text(n)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                Spacer()
                Chip(title: b ? "Engeli kaldır" : "Engelle", color: b ? zGreen : zRed)
            }
            .padding(.leading, 9)
            .padding(.trailing, 3)
            .frame(height: 28)                                     // scrollIfLong 28'lik satıra göre
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.05)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .padding(.leading, 10)                                     // başlığın altında: listeye ait olduğu belli
    }
}

/// Mac listesi: 4'ten çoksa arama çıkar ve liste kayar; satıra tıklamak `onPick` (ziyaret ve dosya gönderme panelleri)
struct PeerPicker: View {
    let peers: [VisitPeer]
    @Binding var query: String
    var selected: String?
    var noScroll = false                           // önizleme: ImageRenderer ScrollView içeriğini çizemez
    var onRemoveIP: (String) -> Void = { _ in }    // elle eklenen IP'yi listeden siler
    let onPick: (VisitPeer) -> Void

    var body: some View {
        VStack(spacing: 4) {
            if peers.filter({ !$0.isSelf }).isEmpty {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small).scaleEffect(0.7)
                    Text("Aynı ağda DockPet açık bir Mac aranıyor…")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .padding(.leading, 4)
            }
            let q = searchFold(query.trimmingCharacters(in: .whitespaces))
            let shown = q.isEmpty ? peers : peers.filter { searchFold($0.name).contains(q) }
            if peers.count > 4 {                                  // liste kaydırılıyorsa arama çıkar
                ZField(placeholder: "Mac ara", text: $query, search: true)
                if shown.isEmpty {
                    Text("Eşleşen Mac yok")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.5))
                        .padding(.leading, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            let rows = VStack(spacing: 4) {
                ForEach(shown) { p in
                    Button { onPick(p) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: p.isSelf ? "testtube.2" : (p.manual ? "network" : "laptopcomputer"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(selected == p.id ? zGreen : .white.opacity(0.6))
                                .frame(width: 16)
                            Text(p.name)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(p.isSelf || p.buildProblem != nil ? 0.6 : 0.95))
                                .lineLimit(1)
                            Spacer()
                            if p.buildProblem != nil {                     // gidilemez: nedeni gitmeye çalışınca durum satırında
                                Text(p.build.map { "sürüm " + $0.replacingOccurrences(of: "-dev", with: "") } ?? "eski sürüm")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(hex(0xFFB547))
                                    .lineLimit(1).fixedSize()
                            }
                            if p.manual {
                                Image(systemName: "xmark")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.75))
                                    .frame(width: 18, height: 18)
                                    .background(Circle().fill(.white.opacity(0.1)))
                                    .contentShape(Circle())
                                    .onTapGesture { onRemoveIP(p.name) }
                                    .help("Listeden çıkar")
                            }
                            if selected == p.id {
                                Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(zGreen)
                            }
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 28)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(selected == p.id ? zGreen.opacity(0.16) : Color.white.opacity(0.05)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                }
            }
            scrollIfLong(shown.count, noScroll: noScroll, rows)
        }
    }
}

/// 4'ten uzun liste kaydırılır: kart pencereye sığar, başlık kesilmez (4,5 satır görünür: devamı olduğu belli)
@ViewBuilder func scrollIfLong<V: View>(_ n: Int, noScroll: Bool, _ rows: V) -> some View {
    if n > 4 {
        Group {
            if noScroll { rows } else { LaneScroll { rows } }          // kartın içindeki liste: çubuk kendi şeridinde, dıştaki çubukla çakışmaz
        }
        .frame(height: 4 * 32 + 14, alignment: .top)
        .clipped()
    } else {
        rows
    }
}

/// Arama için katlar: büyük/küçük harf, şapka ve ı/i farkı yok ("Işıl" = "ışıl" = "isil" = "ISIL")
func searchFold(_ s: String) -> String {
    s.lowercased(with: Locale(identifier: "tr_TR")).folding(options: .diacriticInsensitive, locale: nil).replacingOccurrences(of: "ı", with: "i")
}
