#!/bin/zsh
# PR öncesi yerel denetim (CI yok): testleri çalıştırır (swift test), bu dalı ve tabanı derler, önizlemelerini çıkarır, piksel piksel karşılaştırır.
#   scripts/check.sh [taban]     taban varsayılan origin/main; dalın ondan ayrıldığı commit'le (merge-base) karşılaştırılır
# Çıkış 0: testler geçti, önizlemeler aynı ya da yalnız ±1 yuvarlama · 1: test, derleme ya da kayıt hatası, gerçek fark ya da eksik önizleme.
# Önizlemeler .build/check/ altında kalır: yeni/ (bu dal), taban/ ve taban-2/ (tabanın iki render'ı; arası farklıysa gürültü).
# Çalışan DockPet'e dokunmaz: yalnız ./build.sh (kurmaz) ve --render (arayüzsüz) çalışır.
set -e
cd "$(dirname "$0")/.."
REF=${1:-origin/main}
OUT=$PWD/.build/check
TMP=$(mktemp -d)
cleanup() { git worktree remove --force "$TMP/base" 2>/dev/null || true; rm -rf "${TMP:?}" }
trap cleanup EXIT
trap 'exit 130' INT TERM

if [[ $REF == origin/* ]]; then git fetch -q origin "${REF#origin/}" 2>/dev/null || echo "uyarı: git fetch olmadı, yerel $REF kullanılıyor"; fi
BASE=$(git merge-base "$REF" HEAD)
[[ -z $(git status --porcelain) ]] || echo "uyarı: commit edilmemiş değişiklikler de derlenip karşılaştırılıyor"
git worktree add -q --detach "$TMP/base" "$BASE"

echo "derleniyor: bu dal ve taban $(git rev-parse --short "$BASE") aynı anda (~1 dk)…"
./build.sh > "$TMP/head.log" 2>&1 & h=$!
(cd "$TMP/base" && ./build.sh) > "$TMP/base.log" 2>&1 & b=$!
swiftc -O scripts/pngdiff.swift -o "$TMP/pngdiff" > "$TMP/pngdiff.log" 2>&1 & p=$!
swift test > "$TMP/test.log" 2>&1 & t=$!
hs=0 bs=0 ps=0 ts=0
wait $h || hs=$?
wait $b || bs=$?
wait $p || ps=$?
wait $t || ts=$?
(( hs == 0 )) || { grep -E 'error' -A3 "$TMP/head.log" | head -30; echo "HATA: bu dal derlenemedi"; exit 1 }
(( bs == 0 )) || { grep -E 'error' -A3 "$TMP/base.log" | head -30; echo "HATA: taban derlenemedi"; exit 1 }
(( ps == 0 )) || { cat "$TMP/pngdiff.log"; echo "HATA: pngdiff derlenemedi"; exit 1 }
(( ts == 0 )) || { grep -E "error:|failed" "$TMP/test.log" | head -40; echo "HATA: swift test geçmedi"; exit 1 }
grep -E "Executed [0-9]+ tests" "$TMP/test.log" | tail -1 | sed 's/^[[:space:]]*/testler: /'

# Sırayla: eski sürümlerin --render'ı kullanıcının ayarlar sekmesini yazıp geri koyar, aynı anda çalışırsa birbirini bozar.
# Bu dal iki taban render'ının arasında: SwiftUI birkaç panelde dakikalar içinde ±1 kayabiliyor, kayma tabanlar arasında görünür (gürültü).
render() {   # <uygulama> <klasör>
  rm -rf "${2:?}"; mkdir -p "$2"
  "$1/Contents/MacOS/DockPet" --render "$2" > "$2.log" 2>&1 || { cat "$2.log"; echo "HATA: --render başarısız: $2"; exit 1 }
}
echo "önizlemeler çıkarılıyor (~40 sn)…"
render "$TMP/base/DockPet.app" "$OUT/taban"
render DockPet.app "$OUT/yeni"
render "$TMP/base/DockPet.app" "$OUT/taban-2"

echo
echo "Önizleme karşılaştırması: $(git rev-parse --short HEAD) ($(git branch --show-current)) ↔ taban $(git rev-parse --short "$BASE") ($REF ile ortak ata)"
rc=0
"$TMP/pngdiff" "$OUT/taban" "$OUT/yeni" "$OUT/taban-2" || rc=$?
echo "önizlemeler: $OUT/{yeni,taban}"
exit $rc
