import XCTest
@testable import DockPet

/// Küçük, saf kurallar: gelen ziyaret, beşlik, Coco'nun konuşması
final class RulesTests: XCTestCase {
    private func msg(act: String? = nil, move: String? = nil, char: String? = nil) -> VisitMsg {
        VisitMsg(t: "visit", from: "Ali", act: act, char: char, move: move)
    }

    func testSpecialMovePlaysForItsOwner() {
        let r = resolveVisit(msg(act: "dance", move: "tantrum", char: "haydo"))
        XCTAssertEqual(r?.act, .tantrum); XCTAssertEqual(r?.visitor, .haydo)
    }

    func testSpecialMoveFromAnotherCharacterPlaysItsFallback() {
        XCTAssertEqual(resolveVisit(msg(act: "dance", move: "tantrum", char: "zombie"))?.act, .dance)
        XCTAssertEqual(resolveVisit(msg(act: "dance", move: "tantrum"))?.act, .dance, "karakter yoksa zombi sayılır")
        XCTAssertEqual(resolveVisit(msg(move: "caneSwing", char: "aira"))?.act, .fist)
    }

    func testUnknownMoveFallsBackToAct() {
        XCTAssertEqual(resolveVisit(msg(act: "wave", move: "gelecekteBirHareket", char: "fox"))?.act, .wave)
    }

    func testRemovedLegacyMovesBecomeAPunch() {
        XCTAssertEqual(resolveVisit(msg(act: "laser"))?.act, .fist)
        XCTAssertNil(resolveVisit(msg(act: "boyleBirSeyYok")))
        XCTAssertNil(resolveVisit(msg()))
    }

    func testUnknownCharacterIsTheFallback() {
        XCTAssertEqual(resolveVisit(msg(act: "heart", char: "uzayli"))?.visitor, .zombie)
    }

    func testHighFivePalmSource() {
        let cases: [(CharKind, CharKind, CharKind)] = [   // misafir, ev sahibi, hedeflenen avuç
            (.chibi, .foster, .foster), (.foster, .chibi, .foster), (.chibi, .fox, .fox), (.foster, .zombie, .zombie),
            (.zombie, .chibi, .zombie), (.fox, .aira, .fox), (.chibi, .chibi, .chibi)]
        for (v, h, want) in cases { XCTAssertEqual(highFivePalmSource(visitor: v, host: h), want, "\(v) → \(h)") }
    }

    func testHighFiveReach() {
        XCTAssertEqual(highFiveReach(.zombie, .aira), (100 + 82) / 2 + 18, accuracy: 0.001, "uyarlanmayan kollar: yumruk mesafelerinin ortası")
        XCTAssertEqual(highFiveReach(.chibi, .fox), (306 + 189) * kScale, accuracy: 0.001, "uyarlanan kol avuçların x'ine uzanır")
    }

    /// Art bible §12: frekansı durumla değiştirmek yasak. `t` mutlak zaman (~10⁹ sn); `sin(t * (a + b * s.x))`'te durum azıcık
    /// değişince faz her karede sıçrar ve parça titrer (Foster uykuya dalarken). Durum olmayan değişken: `// sabit frekans`.
    func testNoStateModulatedFrequency() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Sources").standardized
        let pattern = try NSRegularExpression(pattern: #"(sin|cos)\((CGFloat\(|Double\()?f?t\)?\s*\*\s*\([^()]*[A-Za-z_]"#)
        var hits: [String] = []
        for case let url as URL in FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)! where url.pathExtension == "swift" {
            for (i, line) in try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n").enumerated()
            where !line.contains("sabit frekans") && pattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
                hits.append("\(url.lastPathComponent):\(i + 1)")
            }
        }
        XCTAssertEqual(hits, [], "Frekansı durumla değiştirme (art bible §12): iki sabit frekansı durumla karıştır")
    }

    func testCocoOnlySaysCoco() {
        XCTAssertEqual(cocoSpeak("BÖÖ!"), "COCOO!")
        XCTAssertEqual(cocoSpeak("Tamam, sakinim 😌"), "Coco coco. 😌")
        XCTAssertEqual(cocoSpeak("Hoş geldin! 👋"), "COCOO! 👋")
        XCTAssertEqual(cocoSpeak("Su içme vakti"), "Coco, Coco coco.")
        XCTAssertEqual(CharKind.coco.def.speech?("Selam"), "Coco.")
        XCTAssertNil(CharKind.zombie.def.speech)
    }

    /// Yapışkan not: satır en çok kNoteCols harf, kelime sınırından bölünür; kısa mesaj tek satır
    func testNoteLinesWrapAtMaxColumns() {
        XCTAssertEqual(noteLines("Toplantıya gel!"), ["Toplantıya gel!"])
        let lines = noteLines("Öğle yemeğine çıkıyoruz, sen de gel; aşağıda bekliyoruz")
        XCTAssertEqual(lines, ["Öğle yemeğine", "çıkıyoruz, sen de", "gel; aşağıda", "bekliyoruz"])
        XCTAssertTrue(lines.allSatisfy { $0.count <= kNoteCols })
        XCTAssertEqual(noteLines(String(repeating: "a", count: 45)).map(\.count), [20, 20, 5])     // boşluksuz uzun söz ortadan bölünür
    }

    /// Ziyaret kuralı: aynı derleme geçer; sürüm ya da yayın/geliştirme farkı gönderene okunur bir nedenle durur
    func testVisitBuildProblem() {
        XCTAssertNil(visitBuildProblem(from: "1.13", to: "1.13"))
        XCTAssertNil(visitBuildProblem(from: "1.13-dev", to: "1.13-dev"))
        XCTAssertEqual(visitBuildProblem(from: "1.13", to: "1.12"), "Karşıdaki DockPet eski sürümde (1.12, seninki 1.13). O güncellenince ziyaret edebilirsin")
        XCTAssertEqual(visitBuildProblem(from: "1.9", to: "1.10"), "DockPet'in eski sürümde (1.9, karşıdaki 1.10). Güncelleme 30 dakika içinde kendiliğinden gelir")
        XCTAssertEqual(visitBuildProblem(from: "1.13", to: "1.13-dev"), "Karşıdaki geliştirme sürümü kullanıyor, ziyaret edilemez")
        XCTAssertEqual(visitBuildProblem(from: "1.13-dev", to: "1.13"), "Geliştirme sürümüyle yalnız geliştirme sürümleri ziyaret edilebilir")
        XCTAssertNotNil(visitBuildProblem(from: "1.13", to: nil))
    }

    func testAnalyticsStaysOffOutsideTheApp() {
        XCTAssertFalse(Analytics.on, "yalnız AppDelegate açar: testler, --render ve check.sh olay göndermez")
    }

    /// Olaylar tek istekte gider: her biri kendi zamanıyla; JSON'a çevrilemeyen olay düşer, gerisini bozmaz
    func testAnalyticsBatchIsJSON() throws {
        let snap: [String: AnyHashable] = ["walk": true, "size": 1.25, "hotkeys_off": 2, "claude_model": "Sonnet"]
        let at = Date(timeIntervalSince1970: 1_800_000_000)
        let active = try XCTUnwrap(Analytics.entry("active", snap.mapValues(\.base), id: "test", at: at), "ayar görüntüsü JSON'a çevrilmeli")
        XCTAssertNil(Analytics.entry("bozuk", ["x": Date()], id: "test"), "JSON'a çevrilemeyen alan")
        let data = try XCTUnwrap(Analytics.batch([active, try XCTUnwrap(Analytics.entry("panel", ["panel": "chat"], id: "test"))]))
        let body = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNotNil(body["api_key"])
        let events = try XCTUnwrap(body["batch"] as? [[String: Any]])
        XCTAssertEqual(events.map { $0["event"] as? String }, ["active", "panel"])
        XCTAssertEqual(events[0]["distinct_id"] as? String, "test")
        XCTAssertEqual(events[0]["timestamp"] as? String, "2027-01-15T08:00:00.000Z", "gönderildiği değil, yaşandığı zaman")
        let props = try XCTUnwrap(events[0]["properties"] as? [String: Any])
        XCTAssertEqual(props["walk"] as? Bool, true)
        XCTAssertEqual(props["size"] as? Double, 1.25)
        XCTAssertNotNil(props["$app_version"])
    }
}
