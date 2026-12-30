# Quake III Arena in Common Lisp: test results (2026-12-30)

*[Türkçesi aşağıda.](#türkçe)*

This page contains measurements only. The game's files, code extracted from it
and the source of the rewrite are not in this repository. This is a private
experiment, not connected with or endorsed by id Software.

Three programs were compared: the **original** `quake3.exe` (Steam copy, run
with Proton), the **first version** of the Common Lisp rewrite, and a separate
**fast version** of it.

## Original and fast version

Full screen 1920x1080, vertical sync off. Four pairs of runs, with the same
counter for both programs (Mesa `GALLIUM_HUD` frame time).

| | Original | Fast version |
|---|---|---|
| Demo `four`, mean | 276 fps | 254 fps |
| q3dm7 match with bots, mean | 261 fps | 247 fps |
| Longest frame in the demo (by run) | 5–13 ms | 10–21 ms |
| Longest frame in the match (by run) | 11–15 ms | 16–27 ms (*) |

(*) Three runs after a fix to how bots are loaded; before the fix it was
18–105 ms. The match speeds were measured before the fix.

Demo means pair by pair (original / fast): 291/278, 343/278, 247/232, 222/229.

## First and fast version

Demo `four`, hidden 1920x1080 window, four alternating runs: median
181 fps → 217 fps, longest frame 60.7 ms → 17.1 ms.

## Correctness

- Fast version against first version: 139 demo frames and 105 pictures from 35 maps, identical byte for byte.
- Bot decisions against the original machine code: 5 matches, 229,513 calls, 0 differences.
- Network packets against the original machine code: 6,399 operations, identical byte for byte.
- Pictures against the original game's own drawing code: mean deviation 0.51/255 over 70 frames. This was done with the first version and not repeated with the fast one.

## Limits

- One computer: Ryzen 5 4600H, integrated Radeon, Linux, SBCL 2.6.3.
- Other work was running on the computer during the measurements, and speeds varied noticeably between runs.
- The bot matches are not the same match replayed; each program played its own with the same settings.
- Network play between two real computers was not tried. Nothing here has been independently verified.

---

## Türkçe

Oyunun kendi dosyaları, çıkarılmış kodu ve yeniden yazımın kodu burada yoktur; yalnız ölçüm sonuçları vardır.

Üç program karşılaştırıldı: **özgün** `quake3.exe` (Steam, Proton ile), Common Lisp **eski sürüm** ve ondan ayrı tutulan **hızlı sürüm**.

### Özgün ve hızlı sürüm

Tam ekran 1920x1080, ekran eşitlemesi kapalı. Dört çift ölçüm; iki program için aynı sayaç (Mesa `GALLIUM_HUD` kare süresi).

| | Özgün | Hızlı sürüm |
|---|---|---|
| Demo `four`, ortalama | 276 fps | 254 fps |
| q3dm7 botlu maç, ortalama | 261 fps | 247 fps |
| Demoda en uzun kare (turlara göre) | 5–13 ms | 10–21 ms |
| Maçta en uzun kare (turlara göre) | 11–15 ms | 16–27 ms (*) |

(*) Bot yükleme düzeltmesinden sonraki üç ölçüm; düzeltmeden önce 18–105 ms idi. Maç hızları düzeltmeden öncedir.

Demo ortalamaları çift çift (özgün / hızlı): 291/278, 343/278, 247/232, 222/229.

### Eski ve hızlı sürüm

Demo `four`, gizli pencere 1920x1080, dönüşümlü dört tur: ortanca 181 fps → 217 fps, en uzun kare 60,7 ms → 17,1 ms.

### Doğruluk

- Hızlı sürüm ile eski sürüm: demoda 139 kare, 35 haritadan 105 resim, bayt bayt aynı.
- Bot kararları, özgün makine koduyla: 5 maç, 229.513 çağrı, fark 0.
- Ağ paketleri, özgün makine koduyla: 6.399 işlem, bayt bayt aynı.
- Görüntü, özgün oyunun kendi çizim koduyla: 70 karede ortalama sapma 0,51/255. Bu karşılaştırma eski sürümle yapıldı, hızlı sürümle tekrarlanmadı.

### Sınırlar

- Tek bilgisayar: Ryzen 5 4600H, tümleşik Radeon, Linux, SBCL 2.6.3.
- Ölçüm sırasında bilgisayarda başka işler de çalışıyordu; hızlar turdan tura belirgin oynadı.
- Botlu maçlar birebir aynı maç değildir; iki programda aynı ayarla ayrı ayrı oynandı.
- İki ayrı bilgisayar arasında ağ oyunu denenmedi. Bağımsız doğrulama yapılmadı.
