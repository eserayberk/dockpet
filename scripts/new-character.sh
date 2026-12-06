#!/bin/zsh
# Yeni karakterin iskeleti (art bible §10): klasörünü, iki dosyasını ve Registry.swift'teki iki satırını yazar.
#   scripts/new-character.sh <case> <Ad>     ör. scripts/new-character.sh mantar Mantarcık
#   scripts/new-character.sh --selftest      geçici bir kopyada iskelet kurar ve çıktıyı denetler
# <case>: küçük harfli ASCII ad; CharKind case'i ve ayarlarda/ağda saklanan ham değer, sonradan değişmez. Klasör: Mantar.
# Çizim dosyası art bible iskeletidir (build_brief.py Part E; dockpet-character skill'inde integrate.py her turda baştan yazar).
# Kod dosyası Eduardo'nun düzenindedir. Yer tutucular `// DOLDUR: <ne>` ile işaretli: derlenir, --render çalışır, ama biri
# kaldıkça `swift test` (RegistryTests.testNoScaffoldPlaceholders), dolayısıyla scripts/check.sh geçmez.
# Geri almak: git checkout Sources/Characters/Registry.swift && rm -r Sources/Characters/<Klasör>
set -e
cd "$(dirname "$0")/.."
exec python3 - "$@" <<'PY'
import pathlib, re, shutil, sys, tempfile

sys.path.insert(0, ".claude/skills/dockpet-character/scripts")
sys.dont_write_bytecode = True
import build_brief, integrate   # iskelet çizim build_brief'in Part E'si, dosya biçimi integrate.py'ninki: üçü aynı kalır

MARK = "// DOLDUR:"   # Tests/DockPetTests/RegistryTests.swift aynı işareti arar
KEYWORDS = set("""as associatedtype async await break case catch class continue default defer deinit do else enum extension
fallthrough false fileprivate for func guard if import in init inout internal is let nil open operator private protocol public
repeat rethrows return self some static struct subscript super switch throw throws true try typealias var where while any""".split())


def die(msg):
    sys.exit(f"new-character: {msg}")


def suffixes(name):
    """Türkçe ünlü uyumu: (dative, genitive, "Sen …"): Mantarcık'a, Mantarcık'ın, Mantarcık'sın. Okunuşu yazılışından ayrılan adı (Foster'a) yazar düzeltir."""
    low = name.replace("I", "ı").replace("İ", "i").lower()
    vowels = [ch for ch in low if ch in "aeıioöuü"] or ["e"]
    v, after_vowel = vowels[-1], low[-1] in "aeıioöuü"
    a = "a" if v in "aıou" else "e"
    i = {"a": "ı", "ı": "ı", "o": "u", "u": "u", "e": "i", "i": "i", "ö": "ü", "ü": "ü"}[v]
    return f"{name}'{'y' * after_vowel}{a}", f"{name}'{'n' * after_vowel}{i}n", f"{name}'s{i}n"


def ids(c):
    """İskeletin koyduğu, registryProblems'ın tekliğini denetlediği adlar"""
    previews = ["quirk1", "quirk2", "quirk3", "idle", "look", "drag", "wave", "bored", "sleep", "hover", "angry", "nah", "rage"]
    return ([f"{c}Quirk{n}" for n in (1, 2, 3)] + [f"{c}Move{n}" for n in (1, 2)] + [f"{c}_{p}" for p in previews]
            + [f"visit_highfive_{c}", f"visit_poke_{c}"] + [f"visit_{c}move{n}_{h}" for n in (1, 2) for h in ("mochi", "komiser")])


def check(root, c, title):
    if not re.fullmatch(r"[a-z][a-z0-9]*", c):
        die(f"'{c}' olmaz: <case> küçük harfli ASCII bir ad olmalı (harfle başlar, yalnız a-z ve 0-9), ör. mantar")
    if c in KEYWORDS:
        die(f"'{c}' Swift'in anahtar sözcüğü: başka bir ad seç")
    if not title.strip() or re.search(r'["\\\n]', title):
        die("<Ad> boş olamaz, tırnak, ters bölü ya da satır sonu içeremez")
    registry = (root / "Sources/Characters/Registry.swift").read_text(encoding="utf-8")
    m = re.search(r"^enum CharKind\b[^\n]*\{\n    case ([a-z][\w, ]*)$", registry, re.M)
    if not m:
        die("Registry.swift'te `enum CharKind` case satırı bulunamadı: script'i güncelle")
    if c in [k.strip() for k in m.group(1).split(",")]:
        die(f"'{c}' zaten bir karakter (CharKind). Var olan karakteri yeniden çizmek için dockpet-character skill'ine bak (rework)")
    folder = root / "Sources/Characters" / integrate.folder(c)
    if folder.exists():
        die(f"{folder.relative_to(root)} zaten var")
    src = build_brief.sources(root)
    used = re.search(rf"^\s*(?:(?:private|fileprivate|static)\s+)*(?:let|var|func|case|enum|struct|class)\s+{c}\b.*", src, re.M)
    if used:
        die(f"'{c}' adı kodda zaten tanımlı ({used.group(0).strip()[:80]}): çakışmasın diye başka bir ad seç")
    literals = set(re.findall(r'"([^"\\\n]*)"', src))
    clash = [i for i in ids(c) if i in literals]
    if clash:
        die(f"iskeletin koyacağı adlar kodda zaten var: {', '.join(clash)}. Başka bir ad seç")
    return registry, m


ART_MARK = f"{MARK} çizim. Bu art bible iskeletidir (yer tutucu şekil, renk ve sayılar); integrate.py her turda baştan yazar, elle çiziyorsan bu satırı sil\n"

CHARFX = """case .__c__:
    return CharFX(motes: [0x4BE05A, 0xFF6FA8, 0xE9F7D8], accent: 0xFF6FA8, drool: [0xBDE8A8, 0x8FCB7A], dust: 0x7FA36F, sigh: 0xE9F7D8,
                  mouthY: 500, brain: pt(455, 160), brainX: 295...615, brainYs: 90...230, zY: 220, eyes: [pt(380, 390), pt(530, 390)],
                  mouth: pt(455, 500), steamX: (265, 645), steamY: 300...360, top: 90, hand: .__c__,
                  hugRest: pt(605, 535), hugPivot: pt(595, 520), hugHand: pt(595, 690))"""

HANDPAL = "static let __c__ = HandPal(skin: (0x5FB548, 0x3D7F2E), light: (0x8FD07A, 0x5FB548), outline: 0x285A1F, nail: 0x285A1F, tip: 0xBDE8A8)"

CODE = """import SwiftUI

// __title__: kimlik, ölçüler ve davranış. Çizimi __T__Art.swift'te.
// scripts/new-character.sh kurdu. DOLDUR işaretli her satır bir yer tutucudur: doldurup işareti sil (art bible §10).
// İşaret kaldıkça `swift test` (RegistryTests), dolayısıyla scripts/check.sh geçmez ve PR açılmaz.
// DOLDUR: adlar kesinleşince CompatibilityTests'teki üç listeye ekle: "__c__" (karakter), tuhaflık ve özel hareket adları; PR'da nedenini yaz
extension CharacterDef {
    static let __c__ = CharacterDef(
        title: "__title__", askLabel: "__dative__ sor", genitive: "__genitive__", dative: "__dative__",   // DOLDUR: Türkçe ekler ünlü uyumuyla tahmin edildi, okunuşa göre kontrol et (Foster okunuşuyla Foster'a)
        jokeWord: "__c__",   // DOLDUR: sohbette espri konusu olan tek kelime
        persona: "Sen __youare__: macOS Dock'unun üstünde yaşayan, <görünüş>, <huy> bir <tür> masaüstü asistanı.",   // DOLDUR: sohbet kişiliği (art bible §10)
        burst: [0x5FB548, 0xFF6FA8, 0xFFFFFF],   // DOLDUR: seçilince patlayan üç kıvılcım rengi, paletten; ilki ziyaret panelindeki özel hareket rengi
        fx: .__c__, draw: draw__T__,
        brainHit: .rect(CGRect(x: 295, y: 90, width: 320, height: 140)),   // DOLDUR: tıklanan objenin kutusu, çizimden ölç (en az 300 × 120, art bible §3)
        highFivePalm: pt(378, 512),   // DOLDUR: tam açılmış sağ avuç (merkezden dışarı x, SVG y), çizimden ölç: --audit "highFivePalm çizilen avuç" satırına yazar
        quirks: [Quirk(act: .__c__Quirk1, title: "1. tuhaflık", duration: 4, tick: PetController.tick__T__Quirk1),   // DOLDUR: üç tuhaflığın Türkçe adı (Ayarlar › Kısayollar, ⌃⌥1–3) ve süresi, 2,5–8 sn (art bible §9)
            Quirk(act: .__c__Quirk2, title: "2. tuhaflık", duration: 3, tick: PetController.tick__T__Quirk2),
            Quirk(act: .__c__Quirk3, title: "3. tuhaflık", duration: 5, tick: PetController.tick__T__Quirk3)],
        moves: [VisitMove(action: .__c__Move1, title: "1. özel hareket", icon: "star.fill", duration: 3, fallback: .wave, run: { c, gu, t in c.guest__T__Move1(gu, at: t.at, dt: t.dt, now: t.now) }),   // DOLDUR: iki özel ziyaret hareketinin adı, SF Symbol ikonu, süresi ve eski sürümler için yedeği: wave, heart, dance ya da fist (art bible §9)
            VisitMove(action: .__c__Move2, title: "2. özel hareket", icon: "sparkles", duration: 3, fallback: .heart, run: { c, gu, t in c.guest__T__Move2(gu, at: t.at, dt: t.dt, now: t.now) })],
        previews: __c__Previews, visitPreviews: __c__VisitPreviews)
}

// MARK: Tuhaflıklar

// Çizim bunları `s.act == .__c__Quirk1` diye okur: adı değiştirirsen __T__Art.swift'te de değiştir. Ham değer kısayol ayarında saklanır.
extension PetAct {
    static let __c__Quirk1 = PetAct("__c__Quirk1")
    static let __c__Quirk2 = PetAct("__c__Quirk2")
    static let __c__Quirk3 = PetAct("__c__Quirk3")
}

/// Anahtar anlar: bakış, ağız, sıçrama, parçacık, yazı (p: 0…1)
extension PetController {
    func tick__T__Quirk1(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {   // DOLDUR: 1. tuhaflığın anahtar anları, ilerleme yüzdesiyle (Eduardo.swift'teki gibi)
        actLook = pt(0.6, -0.6)
        if once(0, p > 0.5) { flash = ("1. tuhaflık", 0xFFFFFF, now + 1.2) }
    }

    func tick__T__Quirk2(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {   // DOLDUR: 2. tuhaflığın anahtar anları
        actLook = pt(-0.6, 0.4)
        if once(0, p > 0.5) { flash = ("2. tuhaflık", 0xFFFFFF, now + 1.2) }
    }

    func tick__T__Quirk3(_ p: CGFloat, _ now: CFTimeInterval, _ dt: CGFloat) {   // DOLDUR: 3. tuhaflığın anahtar anları
        actLook = pt(0, -0.9)
        if once(0, p > 0.5) { flash = ("3. tuhaflık", 0xFFFFFF, now + 1.2) }
    }
}

// MARK: Ziyaret hareketleri

// Ad ağda gider: merge'den sonra değiştirme.
extension VisitAction {
    static let __c__Move1 = VisitAction("__c__Move1")
    static let __c__Move2 = VisitAction("__c__Move2")
}

extension PetController {
    func guest__T__Move1(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {   // DOLDUR: 1. özel hareketin koreografisi: misafir kendi parçalarıyla oynar, ev sahibinde iz ve tepki (art bible §9)
        guestLunge(gu, reach: 60, e: lungeEnv(at, from: 0.2, hit: 1, hold: 1.8, back: 2.6), dt: dt)
        guard gu.once(70, at >= 1), outgoing == nil, !state.dragging else { return }
        flash = ("1. özel hareket", 0xFFFFFF, now + 1.5)
    }

    func guest__T__Move2(_ gu: Guest, at: Double, dt: CGFloat, now: CFTimeInterval) {   // DOLDUR: 2. özel hareketin koreografisi
        guestLunge(gu, reach: 60, e: lungeEnv(at, from: 0.2, hit: 1, hold: 1.8, back: 2.6), dt: dt)
        guard gu.once(70, at >= 1), outgoing == nil, !state.dragging else { return }
        flash = ("2. özel hareket", 0xFFFFFF, now + 1.5)
    }
}

// MARK: Önizlemeler (DockPet --render; art bible 11)

private let __c__Previews: [PosePreview] = [
        // DOLDUR: her tuhaflığın anahtar anı (actP) ve dosya adı: __c___<tuhaflık>
        ("__c___quirk1", { gChar = .__c__; $0.act = .__c__Quirk1; $0.actP = 0.5 }),
        ("__c___quirk2", { gChar = .__c__; $0.act = .__c__Quirk2; $0.actP = 0.5 }),
        ("__c___quirk3", { gChar = .__c__; $0.act = .__c__Quirk3; $0.actP = 0.5 }),
        ("__c___idle", { _ in gChar = .__c__ }),
        ("__c___look", { gChar = .__c__; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("__c___drag", { gChar = .__c__; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("__c___wave", { gChar = .__c__; $0.waving = true; $0.mouth = 1.12 }),
        ("__c___bored", { gChar = .__c__; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("__c___sleep", { gChar = .__c__; $0.sleep = 1; $0.mouth = 0.4 }),
        ("__c___hover", { gChar = .__c__; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("__c___angry", { s in gChar = .__c__; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("__c___nah", { s in gChar = .__c__; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("__c___rage", { s in gChar = .__c__; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 })
]

private let __c__VisitPreviews: [VisitPreview] = [
        VisitPreview(name: "visit_highfive___c__", guest: .__c__, host: .fox, setup: { h, g in raiseHand(g, .open); g.gestureSide = 1; raiseHand(h, .open); h.gestureSide = -1; return (highFiveReach(.__c__, .fox), nil) }),
        VisitPreview(name: "visit_poke___c__", guest: .__c__, host: .aira, setup: { h, g in raiseHand(g, .point); g.gestureSide = 1; h.tilt = 9; return (CharKind.__c__.def.punchReach, nil) }),
        // DOLDUR: iki özel hareketin kilit anı, Mochi (en geniş) ve Komiser (en uzun) üstünde; dosya adı visit_<hareket>_<ev sahibi> (art bible §9)
        VisitPreview(name: "visit___c__move1_mochi", guest: .__c__, host: .blob, setup: { h, g in g.tilt = 8; h.mouth = 1.2; return (60, nil) }),
        VisitPreview(name: "visit___c__move1_komiser", guest: .__c__, host: .komiser, setup: { h, g in g.tilt = 8; h.mouth = 1.2; return (60, nil) }),
        VisitPreview(name: "visit___c__move2_mochi", guest: .__c__, host: .blob, setup: { h, g in g.tilt = -8; h.mouth = 1.2; return (60, nil) }),
        VisitPreview(name: "visit___c__move2_komiser", guest: .__c__, host: .komiser, setup: { h, g in g.tilt = -8; h.mouth = 1.2; return (60, nil) })
]
"""


def scaffold(root, c, title):
    registry, m = check(root, c, title)
    T = integrate.folder(c)
    def fill(text):
        dative, genitive, youare = suffixes(title)
        for k, v in (("__T__", T), ("__c__", c), ("__dative__", dative), ("__genitive__", genitive), ("__youare__", youare), ("__title__", title)):
            text = text.replace(k, v)
        return text
    skel = re.search(r"```swift\n(.*?)\n```", build_brief.SKELETON, re.S)
    if not skel or not skel.group(1).startswith("// MARK: art\n"):
        die("build_brief.py'deki iskelet (SKELETON) bulunamadı: script'i güncelle")
    art = ART_MARK + fill(skel.group(1)[len("// MARK: art\n"):])
    art_path = integrate.write(root, c, title, art, fill(CHARFX), fill(HANDPAL))
    code_path = art_path.with_name(f"{T}.swift")
    code_path.write_text(fill(CODE), encoding="utf-8")
    registry = registry[:m.end()] + f", {c}" + registry[m.end():]
    last = list(re.finditer(r"^        case \.\w+: return \.\w+$", registry, re.M))
    if not last:
        die("Registry.swift'te `case .x: return .x` satırları bulunamadı: script'i güncelle")
    registry = registry[:last[-1].end()] + f"\n        case .{c}: return .{c}" + registry[last[-1].end():]
    (root / "Sources/Characters/Registry.swift").write_text(registry, encoding="utf-8")
    return art_path, code_path


def selftest():
    for name, want in [("Aira", ("Aira'ya", "Aira'nın", "Aira'sın")), ("Erpiliç", ("Erpiliç'e", "Erpiliç'in", "Erpiliç'sin")),
                       ("Mochi", ("Mochi'ye", "Mochi'nin", "Mochi'sin")), ("Coco", ("Coco'ya", "Coco'nun", "Coco'sun")),
                       ("Fındık", ("Fındık'a", "Fındık'ın", "Fındık'sın")), ("Komiser", ("Komiser'e", "Komiser'in", "Komiser'sin")),
                       ("Cute Chibi", ("Cute Chibi'ye", "Cute Chibi'nin", "Cute Chibi'sin")), ("Gülü", ("Gülü'ye", "Gülü'nün", "Gülü'sün"))]:
        assert suffixes(name) == want, (name, suffixes(name))
    with tempfile.TemporaryDirectory() as d:
        root = pathlib.Path(d)
        shutil.copytree("Sources", root / "Sources")
        before = (root / "Sources/Characters/Registry.swift").read_text(encoding="utf-8")
        for bad in ["Selftest", "1selftest", "man-tar", "çiçek", "default", "eduardo", "body", ""]:
            try:
                scaffold(root, bad, "Ad")
                raise AssertionError(f"'{bad}' kabul edildi")
            except SystemExit:
                pass
        for bad in ['Man"tar', " "]:
            try:
                scaffold(root, "selftest", bad)
                raise AssertionError(f"ad '{bad}' kabul edildi")
            except SystemExit:
                pass
        assert (root / "Sources/Characters/Registry.swift").read_text(encoding="utf-8") == before, "reddedilen girdi dosya yazdı"
        art, code = scaffold(root, "selftest", "Mantarcık")
        reg = (root / "Sources/Characters/Registry.swift").read_text(encoding="utf-8")
        assert re.search(r"^    case zombie,[^\n]*, selftest$", reg, re.M), reg
        assert reg.count("case .selftest: return .selftest") == 1 and reg.count(": return .") == before.count(": return .") + 1, reg
        a, k = art.read_text(encoding="utf-8"), code.read_text(encoding="utf-8")
        assert art == root / "Sources/Characters/Selftest/SelftestArt.swift" and code == root / "Sources/Characters/Selftest/Selftest.swift"
        for needle in ["// MARK: - Mantarcık", "enum SelftestArt", "func drawSelftest(_ g: inout GraphicsContext", "pal: .selftest",
                       "extension HandPal {\n    static let selftest = HandPal(", "extension CharFX {\n    static let selftest = CharFX(", MARK]:
            assert needle in a, needle
        for needle in ['title: "Mantarcık", askLabel: "Mantarcık\'a sor", genitive: "Mantarcık\'ın", dative: "Mantarcık\'a"',
                       "Sen Mantarcık'sın", "fx: .selftest, draw: drawSelftest", "PetController.tickSelftestQuirk1", "c.guestSelftestMove2(",
                       '("selftest_quirk1", { gChar = .selftest;', 'VisitPreview(name: "visit_selftestmove2_komiser", guest: .selftest']:
            assert needle in k, needle
        assert not re.search(r"__[a-zA-Z]+__", a + k), "doldurulmamış şablon adı"
        for act in set(re.findall(r"\.(selftestQuirk\d)\b", a)):
            assert f'static let {act} = PetAct("{act}")' in k, f"çizimin okuduğu .{act} kod dosyasında yok"
        assert k.count(MARK) >= 10 and a.count(MARK) == 1, (k.count(MARK), a.count(MARK))
        try:
            scaffold(root, "selftest", "Mantarcık")
            raise AssertionError("aynı karakter iki kez kuruldu")
        except SystemExit:
            pass
        # dockpet-character skill'i: integrate.py iskelet çizimin üstüne her turda baştan yazar, kod dosyasına dokunmaz
        integrate.write(root, "selftest", "Mantarcık", "enum SelftestArt {}\nfunc drawSelftest() {}",
                        "case .selftest:\n    return CharFX(top: 1)", "static let selftest = HandPal(tip: 1)")
        a2 = art.read_text(encoding="utf-8")
        assert MARK not in a2 and "CharFX(top: 1)" in a2 and code.read_text(encoding="utf-8") == k, a2
    print("selftest OK")


def main():
    args = sys.argv[1:]
    if args == ["--selftest"]:
        return selftest()
    if len(args) != 2 or args[0].startswith("-"):
        sys.exit("kullanım: scripts/new-character.sh <case> <Ad>   ör. scripts/new-character.sh mantar Mantarcık\n"
                 "          scripts/new-character.sh --selftest")
    c, title = args
    root = pathlib.Path(".")
    art, code = scaffold(root, c, title)
    n = code.read_text(encoding="utf-8").count(MARK) + art.read_text(encoding="utf-8").count(MARK)
    print(f"new-character: {art} (çizim: art bible iskeleti)\nnew-character: {code} (kimlik, tuhaflıklar, ziyaret hareketleri, önizlemeler)\n"
          f"new-character: Sources/Characters/Registry.swift (+ case {c})\n"
          f"Sırada: ./build.sh ve DockPet.app/Contents/MacOS/DockPet --render <boş klasör>. `{MARK}` yazan {n} yeri doldurup işareti sil\n"
          f"(art bible §10); kalanları `swift test --filter RegistryTests` sayar, biri kaldıkça scripts/check.sh geçmez.")


main()
PY
