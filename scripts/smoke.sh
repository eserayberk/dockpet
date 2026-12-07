#!/bin/zsh
# Canlı duman testi: bu klasördeki DockPet'i gerçekten açar; kısayol, ziyaret, fizik, tepki, pencere oyunu, hatırlatıcı,
# dosya bırakma ve Ayarlar yollarını sırayla dener. Her adımda uygulamanın çökmediğini ve beklenenin olduğunu denetler.
#
#   scripts/smoke.sh [--no-build] [all | <karakter> …]      varsayılan: seçili karakter (~5 dk); all: hepsi (~15 dk)
#
# Dikkat:
# - Çalışan DockPet kapanır, bu klasördeki derleme açılır ve sonunda açık kalır (karakter ve konum geri konur).
# - Sürükleme adımlarında imleç kısa süre oynar, sonra yerine döner: test sürerken fareye dokunma.
# - Ekran kilitliyse çalışmaz. Klavye olayı göndermez. Görüntüler yalnız pet penceresinden alınır (screencapture -l).
# - Kendi kendine ziyaret gerçek ağdan gider: Ayarlar'da "ziyaretçiler" açık olmalı.
# Rapor: .build/smoke/<zaman>/ (özet.txt ve adım görüntüleri). Bir adım bile FAIL ise çıkış kodu 1.
set -u
zmodload zsh/datetime                                # $EPOCHREALTIME
cd "$(git rev-parse --show-toplevel)" || exit 2
ROOT=$PWD; APP=$ROOT/DockPet.app; B=$APP/Contents/MacOS/DockPet; H=$ROOT/.build/smoke/helper
OUT=$ROOT/.build/smoke/$(date +%Y%m%d-%H%M%S); mkdir -p $OUT
DBG=$(getconf DARWIN_USER_TEMP_DIR)dockpet-debug.txt     # uygulamanın NSTemporaryDirectory()'si
build=1; [[ ${1:-} == --no-build ]] && { build=0; shift }

if [[ ! -x $H || scripts/smoke/helper.swift -nt $H ]]; then
    swiftc -O scripts/smoke/helper.swift -o $H || exit 2
fi
$H unlocked || { echo "Ekran kilitli: kilidi aç, sonra yeniden dene."; exit 2 }
if (( build )); then ./build.sh >$OUT/derleme.txt 2>&1 || { echo "Derleme hatası: $OUT/derleme.txt"; exit 2 }; fi

pass=0; fail=0
log()  { print -r -- "$*" | tee -a $OUT/özet.txt }
ok()   { pass=$((pass + 1)); log "PASS  $*" }
bad()  { fail=$((fail + 1)); log "FAIL  $*" }
pause() { sleep $1; $H nudge }                       # bekle, sonra boşta süreyi sıfırla (150 sn boşta → uyur)
alive() { pgrep -x DockPet >/dev/null }
PET=""
petrect() { $H wins | awk -v id=$PET '$1 == id { print $2, $3, $4, $5 }' }
panels() {                                           # pet, efekt katmanı ve menü çubuğu öğesi dışındaki pencereler: GxY …
    $H wins | awk -v id=$PET '$1 != id && $7 != "tam" && !($3 < 40 && $5 < 50) { print $4 "x" $5 }' | sort | tr '\n' ' '
}
shot() { [[ -n $PET ]] && screencapture -x -o -l$PET "$OUT/$1.png" 2>/dev/null }
DL=""
dbg() {                                              # çalışan kopyanın durum satırını DL'ye alır (--mood debug)
    : >$DBG; $B --mood debug; local i
    for i in {1..20}; do [[ -s $DBG ]] && break; sleep 0.05; done
    DL=$(<$DBG)
}
fld() { print -r -- $DL | tr ' ' '\n' | awk -F= -v k=$1 '$1 == k { print $2; exit }' }   # fld giden
launch() {                                           # launch [open argümanları]: kapatır, açar, pet penceresini bekler
    pkill -x DockPet; local i
    for i in {1..50}; do alive || break; sleep 0.1; done
    open $APP ${@:+--args} "$@"
    PET=""
    for i in {1..60}; do
        sleep 0.25
        PET=$($H wins | awk '$7 != "tam" { a = $4 * $5; if (a > m) { m = a; id = $1 } } END { print id }')   # en büyüğü
        [[ -n $PET ]] && break
    done
    [[ -n $PET ]] || { bad "açılış: pet penceresi 15 sn'de çıkmadı"; return 1 }
    $H wins >>$OUT/pencereler.txt
    pause 2
}
check_alive() { alive || { bad "$1: uygulama kapandı (çöktü?)"; launch; return 1 } }

# 1-2 sn aralıkla durum satırına bakarak ziyaretin başlayıp bitmesini bekler
LASTVISIT=0
visit() {                                            # visit <hareket>
    local m=$1 started=0 i st
    while (( EPOCHREALTIME - LASTVISIT < 8.5 )); do sleep 0.25; done   # aynı göndericiden 8 sn'de bir ziyaret (VisitSession)
    LASTVISIT=$EPOCHREALTIME
    $B --visit $m ""
    for i in {1..90}; do
        sleep 0.5
        dbg; st="$(fld giden)/$(fld misafir)/$(fld bomba)"
        if [[ $st != "-/-/-" ]]; then started=1; (( i == 6 )) && shot "ziyaret_$m"
        elif (( started )); then break; fi
        (( i % 20 == 0 )) && $H nudge
    done
    check_alive "ziyaret $m" || return
    if (( ! started )); then bad "ziyaret $m: başlamadı (durum: $(fld durum); ziyaretçiler kapalı olabilir)"
    elif [[ $st != "-/-/-" ]]; then bad "ziyaret $m: 1 dk'da bitmedi ($st)"
    else ok "ziyaret $m"; fi
    pause 0.5
}

quirk() {                                            # quirk <kimlik> <süre>: kısayolla başlar, süresinde biter
    local q=$1 d=$2
    $B --hotkey $q; sleep 0.4
    dbg; local a=$(fld eylem)
    sleep $(( d / 2 )); shot "tuhaflik_$q"; sleep $(( d / 2 + 0.6 ))
    check_alive "tuhaflık $q" || return
    dbg; local e=$(fld eylem)
    if [[ $a != $q ]]; then bad "tuhaflık $q: kısayolla başlamadı (eylem=$a)"
    elif [[ $e == $q ]]; then bad "tuhaflık $q: ${d} sn'de bitmedi"
    else ok "tuhaflık $q"; fi
    pause 0.3
}

cpu() {                                              # cpu <saniye>: tek çekirdeğin yüzdesi
    local pid=$(pgrep -x DockPet) t0 t1
    t0=$(ps -o cputime= -p $pid | awk -F: '{ print $1 * 60 + $2 }'); sleep $1
    t1=$(ps -o cputime= -p $pid | awk -F: '{ print $1 * 60 + $2 }')
    awk -v a=$t0 -v b=$t1 -v s=$1 'BEGIN { printf "%.0f", (b - a) / s * 100 }'
}

landed() {                                           # landed <adım>: 8 sn içinde bir ekranın zeminine inip durur mu
    local i r                                        # (iki ekranda fırlatılan karakter yandaki ekrana geçip onun zeminine iner)
    for i in {1..32}; do sleep 0.25; dbg; [[ $(fld yerde) == true ]] && break; done
    check_alive "$1" || return
    r=($(petrect))
    if [[ $(fld yerde) == true ]]; then ok "$1 (x ${r[1]})"; else bad "$1: zemine inmedi (y ${r[2]:-?})"; fi
}

# --- hazırlık
orig_char=$(defaults read local.dockpet character 2>/dev/null || echo "")
orig_x=$(defaults read local.dockpet petX 2>/dev/null || echo "")
restore() {
    [[ -n $orig_char ]] && defaults write local.dockpet character -string $orig_char
    if [[ -n $orig_x ]]; then defaults write local.dockpet petX -float $orig_x; else defaults delete local.dockpet petX 2>/dev/null; fi
}
trap 'restore; pkill -x DockPet; open $APP; exit 130' INT TERM
LIST=$($B --list)
chars=("$@")
[[ ${chars[1]:-} == all ]] && chars=($(print -r -- $LIST | awk '$1 != "ortak" { print $1 }'))
(( ${#chars} )) || chars=(${orig_char:-$(print -r -- $LIST | awk 'NR == 2 { print $1 }')})
start=$(date +%s); touch $OUT/.start
log "DockPet duman testi · $(git rev-parse --short HEAD) · karakterler: ${chars[*]}"

# --- karakter başına: kısayolla tuhaflıklar, ziyaretle özel hareketler
first=1
for k in $chars; do
    row=$(print -r -- $LIST | awk -v k=$k '$1 == k')
    [[ -n $row ]] || { bad "bilinmeyen karakter: $k"; continue }
    defaults write local.dockpet character -string $k
    launch || continue
    log "— $k"
    if (( first )); then log "bilgi  boşta CPU: %$(cpu 20) (tek çekirdek, 20 sn)"; first=0; fi
    for e in ${(s:,:)${${(z)row}[2]}}; do quirk ${e%%:*} ${e##*:}; done
    for e in ${(s:,:)${${(z)row}[3]}}; do visit ${e%%:*}; done
done

# --- ortak: son açılan karakterle
log "— ortak"
for e in ${(s:,:)$(print -r -- $LIST | awk '$1 == "ortak" { print $3 }')}; do visit ${e%%:*}; done

for m in screenshot trash notification charged lowbattery nah finger fist anger calm; do
    $B --mood $m; pause 1.5
    check_alive "tepki $m" && ok "tepki $m"
done
$B --rage; sleep 0.5
dbg; if [[ $(fld patlama) == true ]]; then ok "öfke nöbeti"; else bad "öfke nöbeti: başlamadı"; fi
pause 6; $B --mood calm; pause 1
$B --mood sleep; sleep 1
log "bilgi  uyurken CPU: %$(cpu 15) (tek çekirdek, 15 sn)"
$B --mood wake; pause 1
check_alive "uyku" && ok "uyku ve uyanma"

# fizik: fırlatma ve sürükleme, sonra zemine iniş. Tutma noktası karakterin yeri (panel=): iki ekranın sınırında pencereden kayık çizilir
$B --mood throw; landed "fırlatma (sağa)"
$B --mood throwleft; landed "fırlatma (sola)"
r=($(petrect)); g=$(( r[4] / 230.0 ))
dbg; bx=$(( $(fld panel) + r[3] / 2 )); by=$(( r[2] + r[4] - 54 * g )); dx=$(( bx > 600 ? -250 : 250 ))
$H drag $bx $by $(( bx + dx )) $(( by - 60 )); landed "sürükle-bırak"
r2=($(petrect)); (( ${r2[1]:-0} != r[1] )) || bad "sürükle-bırak: pet yerinden oynamadı"
pause 1

# pencere oyunları: petin yanında, ayak hizasında geniş bir pencere
r=($(petrect)); g=$(( r[4] / 230.0 ))
foot=$(( r[2] + r[4] - 24 * g )); wx=$(( r[1] + r[3] / 2 + 70 * g ))
$H window $wx $(( foot - 160 )) 360 160 30 & helper=$!
sleep 1
for h in winLean winHide winPush; do
    $B --hotkey $h; pause 5; shot "pencere_$h"
    check_alive "pencere oyunu $h" && ok "pencere oyunu $h"
done
kill $helper 2>/dev/null; wait $helper 2>/dev/null
pause 3

# hatırlatıcı: pet penceresinde ipucu balonu olarak çıkar
$B --remind water; sleep 1.5
dbg; if [[ $(fld hatırlatma) == water ]]; then ok "hatırlatıcı (su)"; else bad "hatırlatıcı (su): başlamadı"; fi
check_alive "hatırlatıcı"

# dosya bırakma: resim (belge Claude'la özetlenir; resimde kendiliğinden iş yok) → bırakma paneli 352×640
cp docs/art-bible-tuval.png $OUT/birak.png
r=($(petrect)); dbg; bx=$(( $(fld panel) + r[3] / 2 )); by=$(( r[2] + r[4] - 54 * g ))
sx=$(( bx > 600 ? bx - 330 : bx + 210 )); sy=$(( by - 40 ))
$H dragsrc $OUT/birak.png $sx $sy 12 & helper=$!
sleep 1.5
$H drag $(( sx + 60 )) $(( sy + 40 )) $bx $by; sleep 2
if [[ $(panels) == *352x640* ]]; then ok "dosya bırakma paneli"; else bad "dosya bırakma: panel çıkmadı (pencereler: $(panels))"; fi
kill $helper 2>/dev/null; wait $helper 2>/dev/null
check_alive "dosya bırakma"

# Ayarlar: açılışta --open-settings → 324 genişlikte panel
launch --open-settings && sleep 2
if [[ $(panels) == *324x* ]]; then ok "Ayarlar paneli"; else bad "Ayarlar paneli çıkmadı (pencereler: $(panels))"; fi

# --- çökme raporları ve kapanış
crashes=$(find ~/Library/Logs/DiagnosticReports -name 'DockPet*' -newer $OUT/.start 2>/dev/null)
[[ -z $crashes ]] && ok "çökme raporu yok" || bad "çökme raporu: $crashes"
restore; launch >/dev/null
trap - INT TERM
log "Sonuç: $pass PASS, $fail FAIL · $(( $(date +%s) - start )) sn · rapor: $OUT"
(( fail == 0 ))
