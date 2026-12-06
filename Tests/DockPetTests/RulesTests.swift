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

    func testCocoOnlySaysCoco() {
        XCTAssertEqual(cocoSpeak("BÖÖ!"), "COCOO!")
        XCTAssertEqual(cocoSpeak("Tamam, sakinim 😌"), "Coco coco. 😌")
        XCTAssertEqual(cocoSpeak("Hoş geldin! 👋"), "COCOO! 👋")
        XCTAssertEqual(cocoSpeak("Su içme vakti"), "Coco, Coco coco.")
        XCTAssertEqual(CharKind.coco.def.speech?("Selam"), "Coco.")
        XCTAssertNil(CharKind.zombie.def.speech)
    }
}
