import XCTest
@testable import DockPet

/// Kurulu eski sürümlerle ve kullanıcıların kayıtlı ayarlarıyla uyumluluk: bu listeler değişirse ziyaretler ya da ayarlar bozulur.
/// Bir liste bilerek değişiyorsa (yeni karakter, yeni hareket) burayı da güncelle ve PR'da nedenini yaz.
final class CompatibilityTests: XCTestCase {
    /// Ayarlardaki sıra ve ağda/ayarlarda saklanan ham değer
    func testCharacterRawValuesAndOrder() {
        XCTAssertEqual(CharKind.allCases.map(\.rawValue), ["zombie", "blob", "aira", "komiser", "pati", "fox", "haydo", "eduardo", "bidik", "chibi", "coco", "foster", "panter", "zamazingo", "perry", "patrick", "jack", "johnny"])
        XCTAssertEqual(CharKind(rawValue: "yok") ?? .fallback, .zombie)
    }

    /// Kısayol ayarları tuhaflığın ham değeriyle saklanır
    func testQuirkRawValues() {
        XCTAssertEqual(Set(kQuirks.keys.map(\.rawValue)), ["adjustSpecs", "bubbleGum", "bubbleSneeze", "butterfly", "caneSwing", "catStretch", "cocoCoconutBonk", "cocoFlamingo", "cocoRuffle", "earDrop", "eggGun", "flapPanic", "flyCatch", "flyKick", "fosterKick", "groom", "groundPeck", "hatFix", "hatTip", "heartCatch", "hornPolish", "howl", "jackLeap", "jackMeditate", "jackSlash", "johnnyComb", "johnnyFlex", "johnnyKarate", "layEgg", "lensPeek", "panterHatPolish", "panterSmugSwish", "panterTongueLick", "patrickDrum", "patrickIceCream", "patrickThink", "perryAgent", "perryChatter", "perryWatch", "photoSnap", "pounce", "purr", "pushUps", "quickDraw", "ribbonTidy", "salute", "scan", "shyBow", "sirenTest", "sneeze", "snuffle", "split", "starPolish", "susLook", "tailChase", "tailTuck", "twirl", "yeehaw"])
    }

    /// Ziyaret mesajında `act`/`move` olarak gider
    func testVisitActionRawValues() {
        XCTAssertEqual(Set(VisitAction.allCases.map(\.rawValue)), ["bakaBaka", "bearHug", "bite", "bomb", "boo", "caneSwing", "coconutThrow", "dance", "eggBarrage", "eggToss", "fanCool", "finger", "fist", "flies", "flyKick", "foam", "fosterKick", "freeze", "giantHeart", "gift", "heart", "highFive", "hornBump", "hug", "jackBow", "jackSwordSlash", "jelly", "johnnyCombHost", "johnnyFlirt", "lasso", "magnifyInspect", "nah", "panterHat", "patrickBellyBump", "patrickIceCreamHead", "peck", "perryChop", "perryHatThrow", "photoSnap", "pie", "pinkify", "poke", "rub", "slap", "snowDive", "sprinkle", "tailTickle", "tantrum", "ticket", "tongueLick", "wave", "yarnRoll"])
    }

    func testHostMarkRawValues() {
        XCTAssertEqual(Set(kHostMarkPainters.keys.map(\.rawValue)), ["bite", "coconut", "feathers", "fur", "hat", "heartCheeks", "iceCream", "impactStars", "jelly", "pompadour", "rope", "snow", "soot", "sprinkles", "ticket", "tongue", "tuft", "yarn", "yolk"])
    }

    /// UserDefaults anahtarları: değişirse kullanıcıların ayarları kaybolur
    func testUserDefaultsKeys() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Sources").standardized
        var text = ""
        for case let url as URL in FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)! where url.pathExtension == "swift" {
            text += try String(contentsOf: url, encoding: .utf8)
        }
        var keys = Set<String>()
        for pattern in [#"forKey: *"([^"]+)""#, #"@AppStorage\("([^"]+)"\)"#] {
            let re = try NSRegularExpression(pattern: pattern)
            for m in re.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                keys.insert(String(text[Range(m.range(at: 1), in: text)!]))
            }
        }
        XCTAssertEqual(keys, ["autoStartOff", "balloonBest", "character", "claudeModel", "clipOff", "drawsBackground", "effectsOff", "hotkeys", "hotkeysOff", "juggleBest", "klipyCustomer", "klipyKey", "moodOff", "petSize", "petX", "reactOff", "rem.\\(k.rawValue).min", "rem.\\(k.rawValue).on", "rem.water.count.", "rudeOff", "settingsTab", "statsID", "statsOff", "typingBest", "visitBlocked", "visitManual", "visitRecent", "visitorsOff", "voiceOn", "walkMode", "windowPush", "windowsOn"])
    }

    /// Mesaj biçimi (v1): alan adları eski sürümlerle aynı kalmalı
    func testVisitMessageFieldNames() throws {
        var m = VisitMsg(t: "visit", from: "Ali", id: "1", act: "dance", text: "selam", delay: 1, dur: 3, reason: "r", char: "haydo", move: "tantrum")
        m.gif = "https://static.klipy.com/x.gif"; m.img = Data([1]); m.fname = "a.txt"; m.fsize = 1; m.fid = "f"; m.fport = 1
        m.peek = "p"; m.yt = "dQw4w9WgXcQ"; m.snd = Data([2]); m.sname = "s.m4a"
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(m)) as! [String: Any]
        XCTAssertEqual(Set(json.keys), ["v", "t", "from", "id", "act", "text", "delay", "dur", "reason", "char", "move", "gif", "img",
                                        "fname", "fsize", "fid", "fport", "peek", "yt", "snd", "sname", "ver"])
        XCTAssertEqual(json["v"] as? Int, 1)
    }

    /// Eski bir sürümün gönderdiği mesaj çözülebilmeli
    func testDecodesAnOldVersionMessage() throws {
        let old = #"{"v":1,"t":"visit","from":"Ali","id":"x","act":"fist","delay":1.5}"#
        let m = try JSONDecoder().decode(VisitMsg.self, from: Data(old.utf8))
        XCTAssertEqual(m.act, "fist"); XCTAssertNil(m.move); XCTAssertNil(m.char)
        XCTAssertNil(m.ver, "eski sürüm derlemesini göndermez: varsayılan değer çözülürken kullanılmaz")
        XCTAssertEqual(resolveVisit(m)?.act, .fist)
        XCTAssertEqual(resolveVisit(m)?.visitor, .zombie)
    }
}
