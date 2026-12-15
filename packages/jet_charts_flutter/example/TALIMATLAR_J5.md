# J5 kontrolü (E4): etiket eşiği, yuvarlak çubuklar ve bakılmamış görünümler

Bu adımlar J5'in Excel ve Word kontrolüdür (karar 0029). Üç şeye bakılır:

- Pasta ve halka grafiklerinde küçük dilimlerin etiketi dosyada da siliniyor
  mu (`minShare` eşiği)?
- Uygulamada yuvarlak uçlu çizilen çubuklar Excel ve Word'de köşeli mi?
- Daha önce hiç gözle bakılmamış birkaç görünüm (E5).

Yalnızca senin baktığın sonuç sayılır; hiçbir sonuç uydurulmaz. Hiçbir adım
renge bakmanı istemez: grafikleri türünden, başlığından ve adından,
dilimleri kategori adından ve değerinden tanırsın. Menü adları Türkçe Excel'e
göredir; yanında İngilizcesi var.

Komutların hepsi deponun kök klasöründen çalışır.

## Hazırlık

1. Dosyaları yaz ve doğrula:

   ```bash
   dart run tool/write_j5_check.dart build/j5
   dotnet run --project tool/ooxml_validate -- build/j5
   dotnet run --project tool/ooxml_validate -- build/j5/reference
   dart run packages/jet_charts_flutter/example/tool/write_excel_gallery.dart build/excel_gallery
   ```

   İlk komut dört dosya yazar: `build/j5/j5_charts.xlsx`,
   `build/j5/j5_charts.docx`, `build/j5/reference/chart_reference_j5.xlsx`
   ve `build/j5/reference/chart_reference_j5_edited.xlsx`. İki doğrulama da
   `2 file(s), no errors.` demeli. Son komut
   `Wrote gallery.xlsx with 32 charts and 2 sparklines to build/excel_gallery.`
   der.

   Depo `.claude` altındaysa Excel ve Word dosyaları oradan açamayabilir. O
   zaman dışarı kopyala ve kopyaları aç:

   ```bash
   mkdir -p ~/Documents/jet_charts_j5
   cp -R build/j5 build/excel_gallery/gallery.xlsx ~/Documents/jet_charts_j5/
   ```

2. Uygulamayı başlat:

   ```bash
   (cd packages/jet_charts_flutter/example && flutter run -d macos)
   ```

   Excel'in dili Türkçeyse sağ üstteki `Türkçe (tr-TR)` anahtarını aç.

## A. Dosyalar açılıyor mu

1. Şu dosyaları Excel'de aç: `j5_charts.xlsx`,
   `reference/chart_reference_j5.xlsx`,
   `reference/chart_reference_j5_edited.xlsx`. `j5_charts.docx`'i Word'de
   aç. Herhangi biri onarım önerirse kabul etme, dur ve iletiyi aynen yaz:
   bu, dosyayı yazan kodun hatasıdır. Her dosya için `açıldı` ya da iletiyi
   yaz.

## B. Etiketi olmayan dilimler

Her grafikte, etiketi görünmeyen dilimleri kategori adı ve değeriyle yaz
(örneğin `Batı 5`). Dilimin kendisi her zaman görünür; yalnızca etiketi
eksik olabilir. Hangi dilimin hangisi olduğunu görmek için imleci dilimin
üstünde beklet: çıkan ipucu kategori adını ve değeri söyler.

2. `j5_charts.xlsx`, `Veri` sayfası, başlığı `Pasta eşik` olan pasta
   grafiği.
3. Aynı sayfada başlığı `Halka eşik` olan halka grafiği. İki halka vardır
   (iç halka `2025`, dış halka `2026`); her halka için ayrı yaz.
4. `j5_charts.docx`'teki `Pasta eşik` ve `Halka eşik` grafikleri (Word).
   2. ve 3. adımla aynı mı?
5. `reference/chart_reference_j5_edited.xlsx`, `Veri` sayfası, `Pasta eşik`
   grafiği. Bu, senin dosyandaki pastanın eşiği %20'ye çıkarılmış
   hâlidir. Aynı sayfada `Eklenen grafik` adlı, aynı veriden bir sütun
   grafiği de olmalı; var mı?
6. `gallery.xlsx`'te `pie_threshold` ve `donut_center` sayfaları. Her
   birini uygulamadaki aynı adlı grafikle karşılaştır: etiketi olmayan
   dilimler ikisinde aynı mı?

## C. Yuvarlak çubuklar

7. `j5_charts.xlsx`'te başlığı `Kanal` olan sütun grafiği ve
   `j5_charts.docx`'teki `Kanal` grafiği. Çubukların uçları köşeli mi,
   yuvarlak mı? Beklenen: köşeli (yuvarlak uç yalnızca ekranda çizilir).
8. `gallery.xlsx`'te `column_rounded` ve `bar_rounded_stacked` sayfaları,
   uygulamadaki aynı adlı grafiklerle yan yana. Excel'de uçlar köşeli mi,
   uygulamada yuvarlak mı? Uygulamada negatif bir çubuğun yuvarlak ucu
   sıfır çizgisinden uzak taraf mı? Yığılmış çubukta (`bar_rounded_stacked`)
   yalnızca her yığının dış ucu mu yuvarlak?

## D. Daha önce bakılmamış görünümler (E5)

Bunlar `gallery.xlsx` ile uygulamayı yan yana koyarak bakılır.

9. `line_smooth`: başlığı `A smooth and a straight line`. `Smooth`
   serisinin eğrisi en yüksek işaretçinin (Salı, `9`) üstüne çıkıyor mu?
   Excel'de ve uygulamada ayrı yaz.
10. `sparkline_line`: `D2` hücresindeki mini grafiğin çizgisi, uygulamadaki
    `sparkline_line`'ın çizgisinden kalın mı, ince mi, aynı mı?
11. `combo_area_column_line`: alan, sütun ve çizgiden hangisi önde,
    hangisi arkada? Excel'de ve uygulamada sırayla yaz (örneğin
    `önde çizgi, sonra sütun, arkada alan`).
12. `scatter_labels`: başlığı `Price and volume`, değerleri yazılı dağılım
    grafiği. Etiketler noktanın neresinde (sağında, üstünde, ortasında)?
    Excel'de ve uygulamada ayrı yaz.
13. `donut_two_series` ve `donut_center`: halka grafiğinde etiketler halkanın
    neresinde (halkanın ortasında mı, dışında mı)? Excel'de ve uygulamada
    ayrı yaz.

## E. Pano sayfası

14. Uygulamada `Dashboard` düğmesine bas. Sayfada 14 küçük grafik iki kez
    vardır (`light` ve `dark`). Her grafiğin altında `overlaps: 0` yazıyor
    mu? `column_rounded` grafiğinin (başlığı `Kanal`) çubukları yuvarlak mı?
    `pie_threshold` grafiğinde (`Pasta eşik`) etiketi olmayan dilimler
    hangileri? Sayfanın üst satırının ne dediğini de yaz.

## Ne gönderilecek

Her adım için numarasıyla bir satır yaz, örneğin
`5: etiketsiz Doğu 12, Batı 5, Merkez 3; Eklenen grafik var`. Excel'in ve
Word'ün tam sürümünü yaz (**Excel > Excel Hakkında**, **Word > Word
Hakkında**). Dosyaları kaydetmeden kapat.

Sonuç, seninle birlikte yazılır: `build/j5` dosyalarınınki (1 ile 5 ve 7)
kök klasördeki `docs/excel-checks.md` dosyasının "J5" bölümüne, galeri ve
uygulamanınki (6 ve 8 ile 14)
`packages/jet_charts_core/docs/excel-checks.md` dosyasının "J5 values"
bölümüne.

## Sonuçlar (E4)

Bu bölümü yalnızca sahibi doldurur.

| Tarih | Excel / Word sürümü | Adım | Sonuç | Not |
|---|---|---|---|---|
