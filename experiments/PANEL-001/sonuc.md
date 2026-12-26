# PANEL-001 — iki farklı model mi, aynı model iki kez mi?

Tasarım ve karar kuralı ölçümden önce S-0052'de donduruldu; sorular ve düzenek
`52fe9ed` commit'indedir. Sayılar `sonuc.json`'dadır ve ham cevaplardan
(`cevap/`) yeniden üretilir: `python3 -I tools/panel-deneyi/puanla.py experiments/PANEL-001`.

**Karar: bu görevde PANEL'in faydası gösterilmedi.** 60 çağrının 60'ı geçerlidir; 240 soru.

| Kol (soru başına iki çağrı) | İkisi de doğru | İşaretli | Sessiz yanlış |
|---|---:|---:|---:|
| PANEL: Claude + Codex | 121 | 83 | 36 |
| Claude iki kez | 95 | 129 | 16 |
| Codex iki kez | 151 | 37 | 52 |
| PANEL, ikinci eşleme (betimsel) | 106 | 109 | 25 |

*Sessiz yanlış*: iki cevap aynı yanlışta birleşir, rapor uyarı göstermez.
*İşaretli*: cevaplar farklıdır veya biri kararsızdır.

- **Codex iki kez** ile karşılaştırınca PANEL'in sessiz yanlışı daha azdır (yalnız
  birinde sessiz yanlış olan sorular 12'ye 28, Holm p = 0,017).
- **Claude iki kez** ile karşılaştırınca PANEL'in sessiz yanlışı daha çoktur (23'e 3,
  Holm p = 0,0002). Kural iki karşılaştırmada da üstünlük istiyordu; bu yüzden
  “gösterilmedi”.
- **Tek cevap** (betimsel): yanlış sayısı Claude 46 ve 33, Codex 66 ve 75. PANEL'in
  sessiz yanlışının, içindeki Claude cevabının yanlışından (46) az olması tanım
  gereğidir, fayda kanıtı değildir.

## Sonuç görüldükten sonra bakılanlar (karara girmez)

- Claude 480 cevabın 151'inde kararsız kaldı, Codex hiç kalmadı. “Claude iki kez”
  kolunun az sessiz yanlışı, daha çok soruyu işaretlemesiyle (129'a 83) birlikte
  gelir. Ölçü, işaretlemenin insana yüklediği işi hesaba katmaz.
- 36 PANEL sessiz yanlışının hepsi yanlış iddianın doğru sanılmasıdır.
- Bir çağrıdaki 16 soru bağımsız olmayabilir, McNemar ise bağımsız sayar. Grup
  düzeyinde işaret-değiştirme sınaması (15 grup, düzeltilmemiş) Claude karşılaştırmasında
  p = 0,041, Codex karşılaştırmasında p = 0,085 verir; yani PANEL'in Codex'e üstünlüğü
  zayıf dayanaklıdır.

## Sınırlar

Tek görev türü (küçük sentetik işlevlerin makine kodu), iki model
(`claude-opus-5-5`, `gpt-5.6-sol`), düşük effort, araçsız tek çağrı, birbirini görmeyen
katılımcılar. Codex cevaplayan modelin adını bildirmez; yazılan ad istenen modeldir.
Gerçek inceleme işine, başka modellere veya tartışmalı panele genellenmez.
