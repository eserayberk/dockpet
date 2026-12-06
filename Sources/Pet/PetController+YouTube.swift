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

extension PetController {
    // MARK: YouTube

    @objc func youtubeEvent(_ n: Notification) {
        guard let s = (n.userInfo as? [String: String])?["url"], let u = URL(string: s), YouTube.isYouTube(u) else { return }
        eatYouTube(u)
    }

    /// Pano geçmişindeki başlıksız YouTube linklerinin başlığını (oEmbed) getir
    func fetchYouTubeTitles() {
        for it in clipStore.items where (it.title == nil || (it.author ?? "").isEmpty) && !fetchingTitles.contains(it.id) {
            let t = it.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.contains(" "), let u = URL(string: t), YouTube.isYouTube(u) else { continue }
            fetchingTitles.insert(it.id)          // bu oturumda bir kez dene
            Task { @MainActor [weak self] in
                if let info = await YouTube.info(u) {
                    self?.clipStore.setInfo(it.id, title: info.title, author: info.author)
                } else if it.title == nil, let cached = SummaryCache.shared.get(u)?.title {
                    self?.clipStore.setInfo(it.id, title: cached, author: "")   // ağ yoksa özet kaydındaki başlık
                }
            }
        }
    }

    func eatYouTube(_ url: URL) {
        guard dropModel.busy == nil else { brainV -= 120; return }
        if let e = SummaryCache.shared.get(url) {                  // daha önce özetlendiyse hemen göster
            closeMenu(); closeSettings(); closeClipboard(); closeChat()
            dropModel.reset([url])
            dropModel.title = e.title
            dropModel.resultTitle = "Video özeti"
            dropModel.resultText = e.text
            let f = DateFormatter()
            f.locale = Locale(identifier: "tr_TR")
            f.dateFormat = "d MMM HH:mm"
            dropModel.note = "Kaydedilmiş özet (\(f.string(from: e.date))). Güncellemek için \"Yeniden özetle\"."
            brainV -= 200
            sqV += 1.2
            openDrop()
            return
        }
        closeMenu()
        closeSettings()
        closeClipboard()
        closeChat()
        dropModel.reset([url])
        sqV += 2.6
        headV += 140
        brainV -= 340
        chomp(CACurrentMediaTime())
        burst(.spark, at: world(455, 520), count: 10, speed: 40...140, life: 0.4...0.8, size: 3...5,
              colors: [0xFF5050, 0xFFF3A0, 0xFFFFFF])
        openDrop()
        runDrop(.summarize)
    }

    func youtubeSummary(_ url: URL) {
        let m = dropModel
        guard AgyCLI.shared.path != nil else {
            m.error = "Antigravity CLI (agy) bulunamadı. Kurulumdan sonra tekrar dene."
            return
        }
        m.busy = "Videoya bakıyorum…"
        m.resultText = nil
        m.note = nil
        m.error = nil
        Task { @MainActor [weak self] in
            let info = await YouTube.info(url)
            if let info { m.title = info.title }
            var transcript: String?
            if let yt = AgyCLI.shared.ytdlp {
                m.busy = "Altyazıyı indiriyorum…"
                transcript = await YouTube.transcript(url, ytdlp: yt)
            }
            m.busy = "Gemini özetliyor…"
            let head = "Video: \(url.absoluteString)" + (info.map { "\nBaşlık: \($0.title)\nKanal: \($0.author)" } ?? "")
            let format = "Biçim: önce 1-2 cümlelik genel özet, sonra 5-7 maddelik ana noktalar (her madde '• ' ile başlasın). Türkçe yaz. Plan yazma, dosya oluşturma, doğrudan cevap ver."
            let prompt: String
            if let tr = transcript {
                prompt = "Aşağıda bir YouTube videosunun altyazısı var. Videoyu bu altyazıya dayanarak özetle; araç kullanma.\n\(format)\n\n\(head)\n\nALTYAZI:\n" + String(tr.prefix(200_000))
            } else {
                prompt = "Bu YouTube videosunu özetle. Gerekirse read_url_content veya search_web ile videonun içeriği hakkında bilgi topla; uydurma, emin olmadığın yeri belirt.\n\(format)\n\n\(head)"
            }
            self?.agyProcess = AgyCLI.shared.ask(prompt, onDelta: { full in
                m.resultTitle = "Video özeti"
                m.resultText = full
            }, onDone: { [weak self] r in
                self?.agyProcess = nil
                m.busy = nil
                switch r {
                case .success(let s):
                    m.resultTitle = "Video özeti"
                    m.resultText = s
                    m.copied = false
                    SummaryCache.shared.put(url, .init(title: m.title, text: s, note: nil, date: Date()))
                    self?.clipModel.summarized = SummaryCache.shared.keys
                    m.note = transcript != nil
                        ? "Gemini (Antigravity) · videonun altyazısından özetlendi."
                        : "Gemini (Antigravity) · altyazı alınamadı; özet videonun sayfası ve web bilgisine dayanıyor."
                          + (AgyCLI.shared.ytdlp == nil ? " Gerçek içerikten özet için yt-dlp kur: brew install yt-dlp" : "")
                    self?.dropFinished()
                case .failure(let e):
                    m.error = e.localizedDescription
                }
            })
        }
    }
}
