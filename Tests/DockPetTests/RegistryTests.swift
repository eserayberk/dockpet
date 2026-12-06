import Carbon
import XCTest
@testable import DockPet

/// Karakter kaydı: enum'ların derlemede yakaladığı ve art bible'ın istediği sayılar
final class RegistryTests: XCTestCase {
    func testRegistryHasNoProblems() {
        XCTAssertEqual(registryProblems(), [])
    }

    func testEveryCharacterHasQuirksAndSpecialMoves() {
        for k in CharKind.allCases {
            let d = k.def
            XCTAssertGreaterThanOrEqual(d.quirks.count, 3, "\(k): art bible 9. bölüm en az üç tuhaflık ister")
            for q in d.quirks {
                XCTAssertTrue((2.5...8).contains(q.duration), "\(k).\(q.act.rawValue): süre \(q.duration) sn, 2,5–8 olmalı")
                XCTAssertNotNil(q.tick, "\(k).\(q.act.rawValue): boşta tuhaflığın anahtar anları yok")
                XCTAssertFalse(q.title.isEmpty)
            }
            XCTAssertGreaterThanOrEqual(d.moves.count, 2, "\(k): en az iki özel ziyaret hareketi")
            for m in d.moves {
                XCTAssertTrue([VisitAction.wave, .heart, .dance, .fist].contains(m.fallback), "\(k).\(m.action.rawValue): yedek eski sürümlerin bildiği bir hareket olmalı")
                XCTAssertNotNil(m.run, "\(k).\(m.action.rawValue): koreografisi yok")
                XCTAssertEqual(m.action.owner, k)
            }
        }
    }

    func testQuirkShortcutsFollowTheQuirkOrder() {
        let digits = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4].map(UInt32.init)
        for k in CharKind.allCases {
            for (i, q) in k.def.quirks.prefix(4).enumerated() {
                XCTAssertEqual(HotkeyAction.quirk(q.act).defaultCombo?.key, digits[i], "\(k).\(q.act.rawValue) ⌃⌥\(i + 1) olmalı")
            }
        }
    }

    func testVisitOnlyQuirksHaveNoOwner() {
        XCTAssertNil(PetAct.eggGun.owner)
        XCTAssertNil(PetAct.flyKick.owner)
        XCTAssertNotNil(PetAct(rawValue: "eggGun"), "test kancası yalnız ziyarette oynayanları da başlatabilmeli")
    }
}
