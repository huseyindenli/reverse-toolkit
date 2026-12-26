# PANEL-002 — iki farklı model mi, aynı model iki kez mi?

Geçersiz sayılan PANEL-001'in yerine geçer (S-0052-A1). Ölçü ve karar kuralı S-0052'de
donduruldu ve değiştirilmedi; sorular ve düzenek ilk çağrıdan önce `5874180`
commit'indedir. Sayılar `sonuc.json`'dadır ve ham cevaplardan (`cevap/`) yeniden üretilir:
`python3 -I -B tools/panel-deneyi/puanla.py experiments/PANEL-002`.

**Karar: bu görevde PANEL'in faydası gösterilmedi.** 60 çağrının 60'ı geçerlidir; 240 soru.

| Kol (soru başına iki çağrı) | İkisi de doğru | İşaretli | Sessiz yanlış |
|---|---:|---:|---:|
| PANEL: Claude + Codex | 124 | 83 | 33 |
| Claude iki kez | 99 | 137 | 4 |
| Codex iki kez | 158 | 35 | 47 |
| PANEL, ikinci eşleme (betimsel) | 107 | 120 | 13 |

*Sessiz yanlış*: iki cevap aynı yanlışta birleşir, rapor uyarı göstermez.
*İşaretli*: cevaplar farklıdır veya biri kararsızdır.

- **Claude iki kez** ile karşılaştırınca PANEL'in sessiz yanlışı daha çoktur (yalnız
  birinde sessiz yanlış olan sorular 29'a 0, Holm p < 0,0001).
- **Codex iki kez** ile karşılaştırınca daha azdır (10'a 24, Holm p = 0,024).
- Kural iki karşılaştırmada da üstünlük istiyordu; bu yüzden “gösterilmedi”.
- **Tek cevap** (betimsel): yanlış sayısı Claude 48 ve 15, Codex 61 ve 68. PANEL'in
  sessiz yanlışının, içindeki tek cevaplardan çok olamaması tanım gereğidir; fayda
  kanıtı değildir.

## Sonuç görüldükten sonra bakılanlar (karara girmez)

- Claude 480 cevabın 146'sında kararsız kaldı, Codex hiç kalmadı. “Claude iki kez”
  kolunun az sessiz yanlışı daha çok soruyu işaretlemesiyle (137'ye 83) birlikte gelir.
  Ölçü, işaretlemenin insana yüklediği işi hesaba katmaz.
- Aynı model, aynı sorular ve farklı sıra ile Claude'un yanlışı 48'den 15'e değişti;
  hangi Claude cevabının PANEL'e girdiği sonucu belirgin etkiler (33'e 13).
- 33 PANEL sessiz yanlışının hepsi yanlış iddianın doğru sanılmasıdır.
- Bir çağrıdaki 16 soru bağımsız olmayabilir, McNemar ise bağımsız sayar. Grup düzeyinde
  işaret-değiştirme sınaması (15 grup, düzeltilmemiş) Claude karşılaştırmasında p = 0,001,
  Codex karşılaştırmasında p = 0,25 verir: PANEL'in Codex'e üstünlüğü bu sınamada görünmez.

## Sınırlar

Tek görev türü (küçük sentetik işlevlerin makine kodu), iki model (`claude-opus-5-5`,
`gpt-5.6-sol`), düşük effort, araçsız tek çağrı, birbirini görmeyen katılımcılar. Claude'un
modeli ve Codex'in modeli ile effort'u araçların kendi bildirimidir; Claude effort'unu
bildirmez. Gerçek inceleme işine, başka modellere veya tartışmalı panele genellenmez.
