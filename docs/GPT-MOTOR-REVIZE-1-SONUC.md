# GPT motoru, revize 1: karar

Aynı gizli sınavlar, aynı veri. Karar bölüm bölüm.

| Bölüm | GPT revize 1 | Bizim | Karar |
|---|---|---|---|
| Geometri | önceki teslimle aynı, sınavı geçiyor | geçiyor | Eşit. Uygulamadaki kalıyor. |
| Işık, uyumlu obje (128) | 0,7 / 2,0 | 1,6 / 4,5 | GPT daha az bozuyor. |
| Işık, ışığı farklı obje (128) | 6,8 / 15,6 | **5,7 / 12,4** | Asıl iş bu. Bizimki 91, GPT 37 görselde daha iyi. Uygulamadaki kalıyor. |
| Işık, %80 çimen (48) | 0,2 / 0,5 | 2,9 / 6,8 | GPT neredeyse hiç dokunmuyor. |
| Otomatik ufuk, ayrı 10 foto | 6/10 %2 içinde | 7/10 | **İkisi birlikte 8/10, ikisi aynı yeri gösterince 8/8.** GPT modülü ikinci görüş olarak alındı (`IkinciUfuk.swift`). |
| Düşen gölge | bacaklar ayrı okunuyor, geride duran ayaktan kopuk | aynı kopukluk vardı | Bizde düzeltildi. |
| Temas gölgesi | zayıf | belirgin | Uygulamadaki kalıyor. |
| Derleme | Swift 6.2 Linux'ta `Doku.swift:70` derlenmiyor | derleniyor | |

Işık sayıları CIEDE2000 medyan / %90, düşük iyi. İki motorun ortalaması da denendi: 6,0; kazanç yok.

**Doku eşleştirme (`ortakYuzey`) sayılmadı.** Verdiğimiz sahnelerin içinde objenin kendisi duruyordu; GPT bunu bulup rengi oradan okuyor ve raporunda açıkça yazmış. Gerçek işte PNG sahnede yoktur. Hata sınav setindeydi. O yol kapalıyken alınan sonuç esas alındı.

Yeni revize istenmedi: kalan fark (ışığı farklı obje) iki motorda da tek fotoğraftan kestirme sınırına dayanıyor. Uygulamadaki çözüm Beyaz göster ve Prova.
