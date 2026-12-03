# DockPet — Karakter Art Bible

Son güncelleme: 2 Aralık 2026. Koordinatlar ve değerler `main.swift` ile birebir; kod değişince bu dosya da güncellenir.

## Amaç ve temel ilke

DockPet karakterleri resim değil, **kodla çizilen vektör parçalardır**. Her parça her karede (60 fps) ayrı ayrı oynatılır: kafa boyundan döner, kollar omuzdan sallanır, çene açılır, göz kapakları iner. Bu yüzden teslim edilen şey bir görsel değil, **parçalarına ayrılmış bir çizim**dir.

Bu belge yeni bir karakter hazırlayan kişi içindir. Neyi hangi ölçüde, hangi katmanlarla ve hangi durumlar için çizmen gerektiğini anlatır. Buradaki sayılar `main.swift` içindeki gerçek değerlerdir. Bir kurala uymayan çizim de kullanılabilir, ama her sapma kodda ek iş demektir.

Üç hazır örnek var. Ölçü almak için üçüne de bak:

- **Zombi:** parça parça SVG'den gelir (`enum Z`, `drawZombie`). Yeni karakter için en yakın örnek budur.
- **Mochi:** tamamen koddan üretilir; gövdesi her karede yeniden hesaplanan bir jöle (`drawBlobOne`). Gözlerini ve ağzını zombiden ödünç alır.
- **Aira:** koddan çizilmiş chibi şeker kız (`drawAira`; palet `enum AK`, şekiller `enum AS`). Kafası ayrı bir bağlamda döner (`airaHead`), tıklanan "beyni" şeker tokasıdır. Kendi gözü ve ağzı olan bir karakter için örnek budur.

İki yol var: ya bu belgeye uyan bir SVG teslim edersin, ya da karakteri tarif edersin ve Claude Mochi gibi koddan çizer. Bu belge birinci yol içindir; ikinci yolda da 4, 6, 7 ve 9. bölümler geçerlidir.

## Tuval, koordinat sistemi ve ölçek

Karakter, zombiyle aynı tuvale çizilir: **ayakların ortası x = 455, zemin y = 792**, y aşağı doğru büyür. Boy 650–720 birim olmalı; zombi 694 birim (kafa tepesi y = 98), ekranda 1x boyutta \~108 pt eder.

| Ölçü | Değer | Not |
| --- | --- | --- |
| Çapa noktası | (455, 792) | Ayakların ortası; karakter bu noktaya oturtulur |
| Ölçek | 1 birim = 0,155 pt × boyut | 1x'te 100 birim = 15,5 pt; 1 pt ≈ 6,5 birim; Retina'da 1 piksel ≈ 3,2 birim |
| Boyut ayarı | 0,1× – 2× | 0,1×'te karakter \~11 pt'ye iner; 2×'te \~215 pt olur |
| Önerilen boy | 650–720 birim | Kafa tepesi y ≈ 70–140 aralığında |
| Önerilen genişlik | ≤ 760 birim | Zombi x 88–812 (724 birim), Mochi \~715 birim |
| Güvenli alan | x 80–830, y 60–792 | Kollar kalkınca da bu kutunun içinde kalmalı |
| Pencere sınırı (1x) | x −319…1229, y −537…818 | Gövde bunun dışına taşarsa kesilir; parçacıklar artık kesilmiyor |
| Eğilme ekseni | ayakların \~50 pt üstü (y ≈ 470) | Tüm gövde bu noktadan sağa sola yatar |

Kodda zombinin oranlarına göre sabitlenmiş birkaç nokta var. Karakter bunlara yakın durursa ek iş çıkmaz; uzaksa bu sabitler karaktere özel yapılır:

- **Kafa tepesi y = 98:** konuşma balonları, ipuçları ve radyal menünün yarıçapı buna göre konumlanıyor.
- **Kafa merkezi y = 450:** radyal menünün merkezi ve fotoğraf flaşının çıktığı yer.
- **Kafa hizası y = 330:** etrafta dönen sinekler (yalnız zombi).
- **Baş dönmesi yıldızları:** zombide y = 110, Mochi'de y = 175. Yeni karakter için kafa tepesinin \~10–20 birim altı verilir.

Karakter her zaman **önden** çizilir; yürürken ayna görüntüsüne çevrilmez, yönü yalnız gözler gösterir. Profil ya da üç çeyrek açılı bir tasarım bu sistemde çalışmaz.

![Tuval şablonu: zombinin ölçüleri, SVG birimleri](art-bible-tuval.png)

Kesikli yatay çizgiler, kodun zombiye göre sabit kabul ettiği yüksekliklerdir; renkli noktalar parçaların döndüğü noktalardır. Yeni karakterin parçaları bu çizgilere ne kadar yakın durursa koda o kadar az dokunulur.

## Silüet, oran ve okunabilirlik

Karakter, **0,3× boyutta (\~32 pt) siyah bir silüet olarak bile tanınmalı.** Dock'un üstünde çoğu zaman göz ucuyla görülür; ayrıntı değil şekil okunur.

- **İri kafa, kısa gövde.** Zombinin kafası ve beyni toplam boyun %73'ü (y 98–608). Mochi'de yüz gövdenin üst yarısını kaplar. Kafa ya da yüz bölgesi boyun en az %45'i olmalı.
- **Büyük gözler.** Zombinin her gözü 60 × 144 birim, yani 1x'te \~9 × 22 pt. Daha küçük göz, uzaktan ifade kaybı demek.
- **Geniş, düz taban.** Karakter y = 792'de yere basar ve ezilme (squash) ayak hizasından ölçeklenir. Taban en az 250 birim genişlikte olmalı; sivri ya da tek ayaklı taban sallanıyormuş gibi durur.
- **x = 455'e göre simetri.** Kollar, kulaklar ve gözler çift ve aynadır; dönme noktaları da simetrik verilir. Yama, dikiş, eğik bir boynuz gibi tek taraflı süsler sorun değil.
- **Ayrıntı alt sınırı.** Çizgi en az 8 birim (1x'te \~1,2 pt). İfade taşıyan her şey (göz bebeği, ağız, kaş) en az 40 birim olmalı; yoksa 0,5×'te kaybolur.
- **İnce uzun çıkıntı yok.** Anten, kuyruk ya da uzun saç güvenli alanı aşar, kenarda kesilir ve küçük boyda titrer. Gerekiyorsa kalın ve kısa tut.

Aileye benzerlik için iki mevcut karakterin ortak noktaları korunur:

- **Tıklanan bir "beyin".** Zombide kafanın tepesinde, Mochi'de jölenin içinde yüzer. Tıklanınca pano geçmişi açılır. Yeni karakterde de görünür, ayrı renkli ve en az 300 × 120 birimlik bir bölge olmalı.
- **Mor kapsül gözler ve dişli ağız.** Mochi bunları zombiden alır. Aynısını kullanmak en ucuz yol; farklı göz ya da ağız ayrı kod ister (6. bölüm).
- **Çevresinde yumuşak ışıltı** ve şeker tonlarında doygun bir palet (4. bölüm).

## Renk ve çizgi dili

**Siyah kontur yok.** Parçalar birbirinden çizgiyle değil, ton ve renk farkıyla ayrılır. Hacmi gradyanlar, yarı saydam gölgeler ve beyaz parlamalar verir.

- **Her büyük parça iki duraklı doğrusal gradyanla boyanır:** üst açık, alt koyu. Örnek: zombinin kafası `#7FBD34 → #4F9C26`, şortu `#C98A1C → #A9661C`. Yön, parçanın kendi sınır kutusuna göre verilir (0,0 → 0,1 = yukarıdan aşağı).
- **Ayrıntı çizgisi aynı rengin koyusudur,** siyah ya da gri değil. Zombinin kulağında `#84C236` üstüne `#4A8F22` çizgi, şortta `#C98A1C` üstüne `#9C5F17` bel çizgisi.
- **Gölge,** aynı tonun %35–55 opaklıkta bir elipsidir (göbek gölgesi `#3F8A20` @ %45).
- **Parlama:** sol üstten gelen ışıkta 2–5 küçük beyaz elips, %50–85 opaklıkta. Beyin ve kollardaki parlamalar böyle.
- **Işıltı (aura):** gövdenin çevresine iki katman bulanık renk çizilir (55 ve 14 birim bulanıklık). Her bölge için bir ışıltı rengi seçilir; zombide gövde `#B8FF5A`, beyin `#FF7CC0`, Mochi'de `#FF4FC8`. Karakteri hem açık hem koyu duvar kâğıdında okunur kılan şey bu ışıltıdır.

Arka planı bilemeyiz: herhangi bir duvar kâğıdı, açık ya da koyu Dock. Bu yüzden ana renk **doygun ve orta açıklıkta** olmalı. Neredeyse beyaz, neredeyse siyah ya da gri bir gövde bazı arka planlarda kaybolur.

Palet rollere göre verilir. Mevcut üç karakter aşağıda; son sütunu sen doldur:

| Rol | Zombi | Mochi | Aira | Yeni karakter |
| --- | --- | --- | --- | --- |
| Ana ten (açık → koyu) | `#9CCC3C` `#7FBD34` `#4F9C26` | `#FF9EE0` `#FF3FB0` `#F2148C` | ten `#FFEADF` `#FFCDBB`; saç `#FFC8E4` `#FF8CC6` `#E7609F` |  |
| Gölge tonu | `#3F8A20` | `#C4006E` | saç `#E7609F`, ten `#FFCDBB` |  |
| Vurgu / beyin | `#F76AA3` `#E83F7C` `#CF2460` | turkuaz `#8FFFF0` `#3FE6D6` `#17BFB4` | şeker `#FF4F9A` `#D9307A`, sargı `#FFE680` `#FFBE3D` |  |
| Göz (üst → alt) + parlama | `#5A2AA6` `#3B1773` + `#DCCBFF` | zombiyle aynı | iris `#5B2FB8` `#8E5DF0` `#62E3EC`, kirpik `#3D1D4F` |  |
| Göz kapağı | `#86BF36` | `#FF3FB0` | `#FFCDBB` |  |
| Ağız içi, dil, diş | `#4F0A34`, `#A3155C`, `#F6EFB4` | zombiyle aynı | `#8E1F4F`, `#FF8FAE` |  |
| Giysi / aksesuar | şort `#C98A1C` | — | elbise `#C8FFF0` `#A6F0DF` `#5CCDB6`, ayakkabı `#FF6FA8` |  |
| Işıltı | `#B8FF5A`, beyin `#FF7CC0` | `#FF4FC8` | `#FF9AD5`, şeker `#FFE680` |  |

Öfke kızarıklığı (yüze çeneden dolan `#F02E27`) üç karakterde de var: zombide ve Aira'da yüze çeneden, Mochi'de jöleye dipten dolar. Yeni karakter için kızarmanın hangi parçalara dolacağını belirt.

## Katman yapısı ve adlandırma

Hareket eden her parça ayrı bir kapalı şekil olmalı ve kendi dönme noktasıyla gelmeli. Kod bu parçaları arkadan öne şu sırayla çizer: ışıltı → gövde → kollar → bacaklar ya da alt gövde → kafa grubu (kulaklar, beyin, kafa, yüz, gözler, burun, ağız) → eller.

| Katman (`id`) | Gerekli mi | Dönme noktası / çapa | Ne yapar |
| --- | --- | --- | --- |
| `body` | Evet | ayak ortası (455, 792) | Nefes alır, ezilir, uzar, sağa sola yatar |
| `arm-l`, `arm-r` | Evet | omuz (zombide 322,600 ve 588,598) | Omuzdan −6° ile +96° arası döner; el sallarken 1,45× uzar |
| `leg-l`, `leg-r` ya da `lower` | Evet | ayak tabanı y = 792 | Yürürken ve tepinirken her bacak 22 birime kadar ayrı kalkar |
| `head` | Evet | boyun (zombide 455, 600) | ±30 birim yaylanır, birkaç derece yana yatar, uykuda \~20 birim düşer |
| `face` | Evet | `head` ile birlikte | Kafanın içine kırpılır; öfkede kızarıklığın dolduğu yüzey |
| `eye-l`, `eye-r`, `eye-hl` | Evet | gözün dikey ortası (zombide y = 334) | Bakar, kırpar, kapak iner (6. bölüm) |
| `mouth`, `tongue`, `teeth` | Evet | ağzın üst kenarı (zombide y = 428) | Çene üst kenardan aşağı açılır; dişler sabit, dil çeneyle iner |
| `brain`, `brain-shade`, `brain-folds` | Evet | beynin tabanı (zombide 450, 250) | Fırlar, yalpalar, jöle gibi titrer; üstüne gelince parlar; tıklanınca pano açılır |
| `ear-l`, `ear-r` | İsteğe bağlı | kulağın kökü (zombide 200,400 ve 712,395) | Yaylanmayla kanat çırpar |
| `nose`, `cheek-l`, `cheek-r` | İsteğe bağlı | `head` ile birlikte | Sabit süs; uykuda burundan balon şişer |
| Aksesuar (şapka, şort…) | İsteğe bağlı | bağlı olduğu parça | Hangi parçayla hareket ettiğini yaz |

Çizim kuralları:

1. **Örtülen yerleri de çiz.** Kolun altındaki gövde, kafanın altındaki boyun eksiksiz olmalı; parça hareket edince orada boşluk görünmemeli.
2. **Eklemlerde bindirme bırak.** Kol omuzdan gövdenin içine \~60 birim girmeli. Kafa gövdeye \~40 birim binmeli (zombide kafa altı y = 608, gövde üstü y = 570).
3. **Bacaklar x = 455 dikey çizgisinden ikiye bölünebilmeli.** Kod sol ve sağ yarıyı bu çizgiden kırparak ayrı kaldırır.
4. **Dönme noktalarını işaretle.** Ayrı bir `pivots` katmanına her nokta için küçük bir daire koy ve adını ver (`pivot-arm-l` gibi).
5. **Her parça bir `<path>`, adı `id`'sinde.** Dönüşüm (transform) taşıyan grup, `<use>`, maske, filtre, yazı ve gömülü resim olmasın; dışa aktarmadan önce hepsini düzleştir.
6. **Daire, elips ve yuvarlak köşeli dikdörtgen ilkel olarak kalabilir** (`<ellipse>`, `<rect rx>`); kodda karşılıkları var.
7. **Path komutları:** uygulamanın ayrıştırıcısı yalnız mutlak `M L Q C Z` okur. Figma ya da Illustrator çıktısındaki göreli komutları ve yayları (`A`) Claude dönüştürür; yine de az noktalı, sade eğriler tercih edilir.
8. **Tuval:** `viewBox="0 0 910 820"` en kolayıdır; tüm koordinatlar 2. bölümdeki sisteme göre olmalı.

## Yüz

En ucuz yol, **zombinin göz ve ağız çizimini olduğu gibi kullanmak**: Mochi de bunu yapıyor, sadece yerini ve ölçeğini değiştiriyor (gözler %90, ağız %72). Bu durumda senden yalnız gözlerin ve ağzın yüzdeki konumu ile ölçeği gerekir. Karakterin kendine özgü gözü ya da ağzı olacaksa aşağıdaki her hâli ayrı çizmelisin.

### Gözler

Zombinin gözleri 60 × 144 birimlik, 30 birim yuvarlatılmış mor kapsüllerdir (x 296–356 ve 550–610, y 262–406). Üstlerinde 10 × 15 birimlik açık lila bir parlama durur (`#DCCBFF`); bakışı gösteren asıl şey bu parlamadır.

| Hâl | Ne olur | Çizmen gereken |
| --- | --- | --- |
| Bakış | Göz ±9 birim yana, ±10 birim yukarı aşağı kayar; parlama +6 birim daha kayar | Gözün çevresinde en az 15 birim boş yüz alanı |
| Kırpma | 4,6 saniyede bir, her üç kırpmadan birinde iki kez; göz dikeyde %8'e iner | Ek çizim gerekmez |
| Göz kapağı | Sıkılınca %48'e, uykulu iken %62'ye kadar iner; kenarında kavisli koyu bir çizgi var | Kapak rengi ve kenar çizgisinin rengi |
| Uyku | Göz, kapalı bir kavise (︶) dönüşür, 15 birim kalınlıkta | Kapalı göz şekli ve rengi |
| Panik (sürükleme, havada) | Göz %8 büyür, ±4 birim titrer, kapak kalkar | Ek çizim gerekmez |
| Esneme, hapşırık öncesi, göz dinlendirme hatırlatması | Göz sıkılır ya da kapanır | Ek çizim gerekmez |
| Öfke | Kapak çapraz kesilir, kaş iner | Kaş rengi ve yeri (Aira'da perçemin üstünde) |

### Ağız

Zombinin dinlenme yüzü **açık bir sırıtıştır**: üstte iki diş, içinde dil görünür. Ağzın açıklığı tek bir sayıyla yönetilir; çene, ağzın düz üst kenarından (y = 428) aşağı doğru ölçeklenir.

| Açıklık | Nerede |
| --- | --- |
| 0,4 | Uyku, çiğnemenin kapalı anı |
| 0,5–0,8 | Gıcık, sıkılmış, hapşırık |
| 1 | Normal |
| 1,1–1,2 | Sürüklenirken, dosya üstüne gelince ("Bırak, yiyeyim!"), kelebek izlerken |
| 1,3 | Esneme |

Ağız çizerken:

- **Üst kenar düz ve yatay olmalı.** Çene oradan açılıp kapandığı için eğri bir üst kenar kapanırken bozulur.
- **Dişler üst kenara bağlıdır, dil alt kenara.** Ağız kapandıkça dil yukarı itilir, dişler yerinde kalır.
- **0,4 açıklıkta da okunmalı.** Kapalıya yakın hâli ince bir çizgiye inmemeli.
- Farklı bir ağız tasarlıyorsan (gaga, tek diş, ağızsız) en az üç hâlini çiz: kapalıya yakın (0,4), normal (1) ve ardına kadar açık (1,3).

## Hareket ve durumlar

Kare kare animasyon çizmiyorsun; kod parçaları her karede kendisi oynatıyor. Senden istenen, **her durum için tek bir anahtar poz eskizi**: parçaların o durumda nerede ve nasıl durduğu. Kod bu pozların arasını kendisi doldurur. Eskizler PNG olabilir; uygulamaya girmez, yalnız kodlarken referanstır.

Parçaların uç noktalarda da düzgün görünmesi gerekir. Kollar aşağı sarkmaktan (−26°) başın üstüne kalkmaya (+96°) kadar döner. Gövde %18 basılıp yayılabilir ya da uzayabilir.

| Durum | Ne zaman | Kodun yaptığı | Poz eskizi |
| --- | --- | --- | --- |
| Boşta / nefes | Her zaman | Gövde %2 şişip iner; kollar ±3° salınır; kafa ±1,6° yatar | Evet (ana poz) |
| Yürüme | Gezinme açıkken | Bacaklar sırayla 22 birim kalkar; kollar ±14° sallanır; gövde ±4° paytak sallanır ve 2,5 pt zıplar; gözler gidiş yönüne bakar | Evet (iki uç an) |
| Sürükleme / havada | Kullanıcı tutup taşıyınca, fırlatılınca | Tutulduğu noktadan sarkar ve sarkaç gibi sallanır (ayaktan tutulunca baş aşağı); kollar yere doğru sarkıp geriden gelir, kafa boyundan geride kalır, gözler büyür, ağız açılır. Bırakınca dönerek düşer, inince doğrulur; fırlatılınca takla atar | Evet |
| İniş | Yere düşünce | Gövde basılır (0,18), kafa 16 birim yaylanır, beyin 32 birim fırlar | Evet |
| Baş dönmesi | Takladan sonra | Başın üstünde üç yıldız döner | Hayır |
| Uyku | Mac boşta kalınca | Kafa 16–20 birim düşer ve 7° yatar, kollar sarkar, gözler kapalı kavis, nefes yavaşlar, burundan balon şişer, Z'ler çıkar | Evet |
| Sıkılma | Uzun süre etkileşim yoksa | Kapaklar %48 iner, kafa sarkar, ayağıyla tempo tutar | Evet |
| Esneme | Sıkılmışken arada bir | Kollar havaya (66°), gözler sıkılır, ağız 1,3 açılır, kafa geri gider | Evet |
| El sallama | Claude Code izin ya da yanıt beklerken | Sağ kol kafanın yanında 72° sallanır, 1,45× uzar | Evet |
| Gerinme | "Ayağa kalk" hatırlatması | İki kol yavaşça 62° ±20° kalkar | Evet |
| Göz dinlendirme | Hatırlatma | Gözler kapanır | Hayır |
| Yazma temposu | Kullanıcı hızlı yazınca | Kollar sırayla klavyeye vurur gibi iner kalkar | Hayır |
| Müzik | Ses çalınca | Kafa ritimle ±6° sallanır; nota parçacıkları uçar | Hayır |
| Poz | Ekran görüntüsü alınınca | Kollar V şeklinde (96°), flaş patlar | Evet |
| Beyin üzerinde | İmleç beynin üstündeyken | Beyin %3,5 büyür, çevresine parlak çerçeve gelir | Hayır |
| Dosya üstünde / çiğneme | Dosya sürüklenip bırakılınca | Ağız açılır, yukarı bakar; bırakılınca çiğner, salya damlar | Evet |

### Öfke hareketleri: her karakterde

Öfke, 8 patlama hareketi, 3 el hareketi ve başka Mac'e ziyaret **üç karakterde de** çalışır; yeni karakter de bunları desteklemek zorundadır. Hareketin mantığı ortaktır (`stepRage`); karakter yalnız kendi parçasını, çapa noktalarını ve renklerini verir.

| Hareket | Zombi | Mochi | Aira | Yeni karakter verir |
| --- | --- | --- | --- | --- |
| Öfke (gıcık → sinirli) | Yüz çeneden yukarı kızarır, çatık kaş, 💢 damar, ışıltı kızarır, titrer | Jöle dipten kızarır, kaşlar zombiden, 💢 sağ üstte | Yüz kızarır, kaşlar perçemin üstünden görünür, 💢 alında | Kaş çizimi, kızarma alanı, damar noktası |
| El hareketleri (nah, orta parmak, yumruk) | Yeşil parmaklı el, kol 55° | Pembe jöle el, kol ucunda | Ten rengi el, pembe tırnak, kol 92° (kollar kısa) | El paleti (`HandPal`), elin kol ucundaki yeri |
| Volkan | Beyin fırlar, yeşil lav | Jöle beyni fırlar, pembe-turkuaz lav | Şeker toka fırlar, şeker renkli serpinti | Fırlayan parça, lavın çıktığı nokta, lav renkleri |
| Kafa atma | Kafa fırlar, boyunda kütük kalır | Jöle beyni fırlatılır | Şeker toka fırlatılır | Fırlatılan parça ve yere değme yarıçapı |
| Dev | 1,4× büyür, göğüs ve pazılar şişer, koyu yeşil | 1,4× büyür, kollar uzar | 1,4× büyür, kollar şişer | Ortak; ek kas çizimi isteğe bağlı |
| Lazer | Göz bebeklerinden iki ışın | Aynı, Mochi'nin gözlerinden | Aynı, iri anime gözlerinden | İki göz merkezi |
| Ateş | Yeşil alev | Pembe-nane alev | Pembe-sarı-lila alev | Ağız noktası, yana kayma, alev ve yanık rengi |
| Hortum, klonlar, ışınlanma | Ortak; huninin rengi zerrelerin ilk rengi | Ortak | Ortak | Hiçbir şey (otomatik) |
| Ziyaret | Misafir karşı Mac'te kendi karakteriyle çizilir | Aynı | Aynı | Misafir etiketinin yüksekliği |

Çizerken uyulacak kurallar:

- Gövde dönüşümü ortaktır: `moveTransform` (titreme, patlamada şişme, dev, ışınlanırken küçülme, hortumda dönme) `gSize` ölçeğinden hemen sonra çağrılır; eğime `vanish × 540 − fireDir × 7` eklenir.
- Öfke kırmızısı `#F02E27`. 💢 damarı `drawAngerVein`, lazer parıltısı `drawEyeGlow` çizer; kopyalanmaz.
- Fırlayan parça (`brainAway`, `headAway`) gövdede gizlenir, tam ekran katmanında `drawMoveVisuals` çizer; bunun için parçanın çizimi ayrı bir fonksiyonda durur (`paintBlobBrain`, `paintAiraCandy`).
- Patlamada iki yumruk havaya kalkar, sinirliyken sağ yumruk sallanır ve sağ ayak yere vurur; bacağı olmayan karakter (Mochi) yerinde zıplar.
- Dev zıplamasında havada olmak panik sayılmaz: `panic = dragging || (airborne && rageMove == nil)`.
- Sinekler ve boşta tuhaflıklar karaktere özel kalır; bunlar ortak hareket değildir. Tutulunca (`grab`) gövdeyi ortak kod döndürür; karakter yalnız kollarını `hangLimb × side` açısıyla yere doğru sarkıtır (Mochi gibi gövdeden çıkan kollarda taban −78°).

## Efekt çapaları ve parçacık renkleri

Parçacıklar karakterin belli noktalarından çıkar ve karaktere özel renklerle boyanır. Bunların hepsi tek bir yerde, `charFX()` içinde durur (`main.swift`). Yeni karakter için her satıra bir değer ver; koordinatlar 2. bölümdeki SVG sistemindedir.

| Değer | Ne için | Zombi | Mochi | Aira | Yeni karakter |
| --- | --- | --- | --- | --- | --- |
| Ağız yüksekliği | Salya ve kırıntıların çıktığı y | 560 | 650 | 530 |  |
| Beyin noktası | Beyinden çıkan parıltıların merkezi | 450, 150 | 455, 326 | 455, 150 |  |
| Parıltı alanı | Beynin üstünde parıltıların doğduğu kutu (x aralığı, y aralığı) | x 240–660, y 120–200 | x 330–580, y 290–350 | x 320–590, y 110–190 |  |
| Uyku Z'leri | Z'lerin çıktığı y | 230 | 250 | 200 |  |
| Tıklama alanı | Pano geçmişini açan bölge | Beynin sınır kutusu + 6–8 birim pay | 350 × 170 birimlik kutu, merkez 455, 326 | 318 × 124 birimlik kutu, sol üst 296, 88 |  |
| Zerreler (4 renk) | Etrafta yüzen ışıltı tozu; ilki hortum hunisinin ve dev olmanın rengi | `#B8F04A` `#E6F55A` `#7FE36B` `#9BE04A` | `#FF9EE0` `#FF6FAE` `#FFD1EC` `#8FFFF0` | `#FFB3DA` `#FFE680` `#9FF0DC` `#C9B3FF` |  |
| Vurgu | Kıvılcım ve vurgu parçacıkları | `#F76AA3` | `#3FE6D6` | `#FFE680` |  |
| Salya (3 renk) | Çiğnerken damlayan damlalar | `#9BE04A` `#B8F04A` `#E83F7C` | `#FF6FAE` `#FF9EE0` `#3FE6D6` | `#FF8FC8` `#FFE680` `#9FF0DC` |  |
| Toz | Yürüme ve iniş tozu | `#B5C98A` | `#F7B8D8` | `#F5C6DC` |  |
| İç çekme | Sıkılınca ağızdan çıkan puf | `#D7F0B0` | `#FFD1EC` | `#FFE0F0` |  |
| Karakter değişimi (3 renk) | Ayarlarda karakter seçilince patlayan kıvılcımlar | `#B8F04A` `#F76AA3` beyaz | `#FF9EE0` `#3FE6D6` beyaz | `#FF8CC6` `#FFE680` beyaz |  |
| Volkanda fırlayan parça (`pop`) | Volkanda uçan parçanın merkezi | 450, 190 (beyin) | 455, 326 (jöle beyni) | 455, 150 (şeker toka) |  |
| Fırlatılan parça (`toss`, `tossR`) | Kafa atmada uçan parça; yarıçap yere değdiği yükseklik (pt) | 455, 430 (kafa), 45 pt | 455, 326, 24 pt | 455, 150, 12 pt |  |
| Lav çıkışı (`lava`) | Volkanın püskürdüğü nokta | 450, 250 | 455, 215 | 455, 205 |  |
| Lazer gözleri (`eyes`) | Işınların çıktığı iki nokta | 331, 334 · 575, 334 | 343, 490 · 563, 490 | 365, 432 · 545, 432 |  |
| Ateş ağzı (`mouth`, `mouthW`) | Alevin çıktığı nokta ± yana kayma | 455, 500 ± 60 | 455, 640 ± 44 | 455, 520 ± 24 |  |
| Buhar (`steamX`, `steamY`) | Sinirlenince buharın çıktığı iki x, y aralığı | 95 / 805, y 360–400 (kulaklar) | 155 / 755, y 400–450 (yanlar) | 103 / 807, y 300–340 (puflar) |  |
| Misafir etiketi (`top`) | Ziyarette isim etiketinin yüksekliği | 92 | 180 | 92 |  |
| Lav renkleri (4) | Volkan lavı, dev olmanın şok dalgası | `#9BE04A` `#B8F04A` `#E6F55A` `#6FD12E` | `#FF3FB0` `#FF9EE0` `#3FE6D6` `#FFD1EC` | `#FF8FC8` `#FFE680` `#9FF0DC` `#FFFFFF` |  |
| Alev renkleri (4) | Ateş hareketi | `#7CFF3A` `#B8F04A` `#4FE34F` `#E6F55A` | `#FF4FC8` `#FF9EE0` `#8FFFF0` `#FFFFFF` | `#FF6FB0` `#FFB3DA` `#FFE680` `#C9B3FF` |  |
| Yanık izi | Ateşin yerde bıraktığı iz | `#9BFF4A` | `#FF6FCF` | `#FF8FC8` |  |
| El paleti (`hand`) | Parmaklı elin teni (üst / alt), konturu, tırnağı | `#93D03C` / `#5FA82A`, `#3F7F1C`, `#D2EE7A` | `#FF9EE0` / `#FF3FB0`, `#C4006E`, `#FFE6F6` | `#FFF2EA` / `#FFCDBB`, `#D98C80`, `#FF9CC6` |  |

Renkler için kural basit: zerreler ve toz karakterin ten tonundan, vurgu ve salyanın biri beynin renginden gelir. Toz biraz soluk olmalı; Dock'un üstünde gözü yormamalı.

## Kişilik ve davranış

Karakterin sesi üç yerde duyulur: ayarlardaki adı, sohbet kişiliği ve kendi kendine yaptığı üç tuhaflık.

**Ad ve etiketler.** Ayarlarda görünen ad ("Zombi", "Mochi") ve menüdeki sohbet düğmesi ("Zombiye sor", "Mochi'ye sor"). Türkçe ek doğru olsun diye ikisini de yazılı ver.

**Sohbet kişiliği.** Tek cümlelik bir kimlik, şu kalıpta:

> Sen \<Ad>'sın: macOS Dock'unun üstünde yaşayan, \<görünüşü>, \<huyu> bir \<türü> masaüstü asistanı.

Mochi'ninki: "pembe, yarı saydam, içinde turkuaz bir beyin yüzen sevimli ve esprili bir jöle". Buna bir şaka türü eklenir ("arada bir jöle esprisi yapabilirsin ama abartma") ve sohbet ekranındaki hazır soru ("Bana bir jöle şakası anlat"). Geri kalanı, yani kısa ve samimi cevap verme, kullanıcının dilinde konuşma, ortaktır.

Aira'nınki: "Sen Aira'sın: macOS Dock'unun üstünde yaşayan, pamuk şeker pembesi saçlı, başında kocaman bir şeker toka taşıyan, tatlı mı tatlı, şeker mi şeker, neşeli bir anime kızı masaüstü asistanı." Şaka kelimesi "şeker".

**Boşta tuhaflıklar.** Her karakterin tam üç tane vardır; karakter arada bir kendi kendine birini yapar. Her biri 2,5–8 saniye sürer ve ilerlemesi %0'dan %100'e giden bir hikâyedir. Mevcutlar:

- **Zombi:** kulağı düşer ve geri takar (4,2 sn), hapşırınca beyni fırlar (2,6 sn), etrafında dönen sineği şaplakla yakalar (5 sn).
- **Mochi:** ikiye bölünüp birbirine bakan iki minik Mochi olur (3,6 sn), köpük hapşırır (2,6 sn), bir kelebeği izler (7,5 sn).
- **Aira:** henüz yok; tasarım onaylanınca üç tuhaflık eklenecek (`PetAct.forChar`).

Her tuhaflığı bir satırda tarif et. İlk satır örnektir, kodda böyle çalışıyor:

| Tuhaflık | Süre | Anahtar anlar (ilerleme) | Hareket eden parçalar | Ek çizim |
| --- | --- | --- | --- | --- |
| Örnek: kulak düşmesi | 4,2 sn | %0–20 sol kulak dönerek yere düşer · %42–50 sol el yere uzanır · %50–78 kulağı alıp kafaya kaldırır · %80–95 kol geri iner | `ear-l`, `arm-l`, gözler kulağa bakar | Yok |
| 1. |  |  |  |  |
| 2. |  |  |  |  |
| 3. |  |  |  |  |

Sinek ya da kelebek gibi tuhaflığa ait yeni bir nesne varsa onu ayrı bir SVG olarak, kendi çapa noktasıyla ver.

## Teslim paketi ve kontrol listesi

Teslim dört parçadır. `<ad>` yerine karakterin adını küçük harfle yaz (örnek: `mochi.svg`).

| Dosya | İçeriği |
| --- | --- |
| `<ad>.svg` | Ana çizim: 5. bölümdeki tüm katmanlar ve `pivots` katmanı, 2. bölümdeki tuvalde |
| `<ad>-pozlar.png` | 7. bölümde "Evet" olan 12 anahtar poz (yürüme iki kare), bir sayfada |
| Palet ve çapalar | 4. ve 8. bölümdeki tabloların "Yeni karakter" sütunu; bu belgede doldurulabilir |
| Kişilik | Ad, menü etiketi, kimlik cümlesi ve 9. bölümdeki üç tuhaflık; bu belgede doldurulabilir |

Teslimden önce kontrol et:

- [ ] Ayakların ortası (455, 792), taban düz ve en az 250 birim geniş
- [ ] Boy 650–720 birim; kollar kalkıkken de güvenli alanın (x 80–830, y 60–792) içinde
- [ ] Karakter önden çizili; kollar, kulaklar, gözler x = 455'e göre aynalı
- [ ] Hareket eden her parça ayrı, kapalı bir `<path>` ve `id`'si var
- [ ] Örtülen yerler eksiksiz; eklemlerde bindirme var (kol \~60, kafa \~40 birim)
- [ ] Her dönme noktası `pivots` katmanında adlandırılmış
- [ ] Dönüşümlü grup, maske, filtre, yazı ya da gömülü resim yok
- [ ] Siyah kontur yok; çizgiler en az 8 birim, ifade taşıyan şekiller en az 40 birim
- [ ] 32 pt'ye küçültülünce silüet tanınıyor; açık ve koyu arka planda ayrı ayrı bakıldı
- [ ] Tıklanacak "beyin" görünür, ayrı renkli ve en az 300 × 120 birim
- [ ] Ağzın üst kenarı düz; özel ağız varsa 0,4 / 1 / 1,3 hâlleri çizili
- [ ] Palet, parçacık renkleri, çapa noktaları ve öfke hareketi çapaları (fırlayan parça, gözler, ağız, buhar, el paleti) dolduruldu
- [ ] Üç tuhaflık anahtar anlarıyla tarif edildi

Paket gelince Claude karakteri koda ekler ve `--render` ile her durumun önizlemesini çıkarır; onaydan sonra ayarlardaki seçicide görünür.
