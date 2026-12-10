#!/bin/zsh
# Arkadaşlara gönderilecek DockPet.dmg'yi hazırlar: Apple Silicon + Intel, macOS 14 ve üstü.
#   ./package.sh                     → dist/DockPet.dmg
#
# Uyarısız açılması için (isteğe bağlı): bu Mac'te "Developer ID Application" sertifikası varsa
# onunla imzalanır. Ayrıca Apple onayı (notarization) için bir kez kimlik kaydet:
#   xcrun notarytool store-credentials dockpet --apple-id <e-posta> --team-id <TAKIM> --password <uygulamaya özel şifre>
# sonra:
#   NOTARY_PROFILE=dockpet ./package.sh
set -e
cd "$(dirname "$0")"

CHANNEL=release ARCHS="arm64 x86_64" ./build.sh

OUT=dist
STAGE=$OUT/DockPet
rm -rf "$OUT"
mkdir -p "$STAGE"
ditto DockPet.app "$STAGE/DockPet.app"

# imza: Developer ID varsa onunla (uyarısız açılabilsin), yoksa yerel imza
ID=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 "Developer ID Application" | sed -E 's/.*"(.+)"/\1/')
if [[ -n "$ID" ]]; then
  echo "İmzalanıyor: $ID"
  codesign --force --deep --options runtime --timestamp -s "$ID" "$STAGE/DockPet.app"
else
  echo "Developer ID yok: yerel imza (arkadaşın ilk açılışta 'Yine de Aç' demeli)"
  codesign --force --deep -s - "$STAGE/DockPet.app"
fi

ln -s /Applications "$STAGE/Uygulamalar"
cat > "$STAGE/Önce bunu oku.txt" <<'TXT'
DockPet — Dock'un üstünde yaşayan zombi 🧟

KURULUM (1 dakika)
1. DockPet'i yandaki "Uygulamalar" klasörünün üstüne sürükle.
2. Uygulamalar'dan DockPet'e çift tıkla.

İLK AÇILIŞTA UYARI ÇIKARSA ("Apple doğrulayamadı")
DockPet Apple'dan ücretli imza almadığı için macOS ilk seferde bunu sorar.
1. Uyarıda "Bitti"ye bas. (Çöp Sepeti'ne TAŞIMA.)
2. Sistem Ayarları → Gizlilik ve Güvenlik → en aşağı in.
3. "DockPet engellendi" yazısının yanındaki "Yine de Aç"a bas, bilgisayar şifreni gir.
4. Açılan pencerede tekrar "Aç"a bas.
Bunu yalnızca bir kez yaparsın; sonra DockPet bilgisayar açılınca kendiliğinden gelir.

"YEREL AĞDAKİ AYGITLARI BULSUN MU?" SORULURSA
"İzin Ver" de. Böylece aynı Wi-Fi'daki arkadaşlarının zombileri seni ziyaret edebilir,
seninki de onlara gidebilir.

NASIL KULLANILIR
• Zombiyi sürükle, fırlat, tıkla (çok dürtersen sinirlenir!).
• Sağ tık → menü: Ziyarete git, Ayarlar, sohbet.
• Ziyarete git: aynı ağdaki bir arkadaşını seç, bir hareket gönder; zombin ekranından
  çıkıp onun ekranına gider, hareketi yapar ve geri döner.
• Klavye kısayolları: ⌃⌥R rastgele patlama, ⌃⌥1…8 hareketler, ⌃⌥N nah, ⌃⌥S sakinleştir.
  Hepsi Ayarlar → Kısayollar'dan değiştirilebilir.
• Kapatmak için: sağ tık → Ayarlar → Çıkış.

AYARLAR → GENEL
• "Ayıp hareketler": kapatırsan nah / orta parmak yerine yumruk sallar.
• "Ziyaretçi kabul et": kapatırsan kimse sana gelemez. Ziyaret panelinde
  son gelenlerin adına tıklayarak tek tek de engelleyebilirsin.

Gereken: macOS 14 (Sonoma) ya da üstü.
TXT

hdiutil create -volname "DockPet" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$OUT/DockPet.dmg" >/dev/null

if [[ -n "$ID" ]]; then
  codesign --force --timestamp -s "$ID" "$OUT/DockPet.dmg"
  if [[ -n "$NOTARY_PROFILE" ]]; then
    echo "Apple onayına gönderiliyor (birkaç dakika sürebilir)…"
    xcrun notarytool submit "$OUT/DockPet.dmg" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$OUT/DockPet.dmg"
  fi
fi

rm -rf "$STAGE"
echo "Hazır: $(pwd)/$OUT/DockPet.dmg ($(du -h "$OUT/DockPet.dmg" | cut -f1))"
