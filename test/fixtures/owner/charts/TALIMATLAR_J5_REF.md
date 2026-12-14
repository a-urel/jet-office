# Grafik referansı J5: etiketi silinmiş küçük dilimler

Bu adımlar, Excel for Mac'in bir pasta grafiğinde elle silinen veri
etiketlerini dosyaya nasıl yazdığını görmek içindir. J5'te `jet_charts`, ekranda
`minShare` eşiğinin altında kalan dilimlerin etiketlerini dosyada da siler.
Bunun için Excel'in yazdığı biçim bu dosyadan okunur ve yazıcı ona göre yapılır.
O zamana kadar biçim tahmindir.

Yalnızca senin çalıştırman sonuç sayılır; hiçbir sonuç uydurulmaz. Menü
adlarını Türkçe Excel'e göre yazdım; bir ad farklıysa yanındaki İngilizce
adına bak. Hiçbir adım renge bakmanı istemez: dilimleri değerlerinden ve
kategori adlarından tanırsın.

## 1. Çalışma kitabı

1. Excel'de yeni, boş bir çalışma kitabı aç.
2. İlk sayfanın adını `Veri` yap: sayfa sekmesine çift tıkla, adı yaz,
   Return'e bas.
3. Hücrelere aşağıdakileri yaz. A1 boş kalsın. Sayıların toplamı 100'dür;
   böylece her dilimin payı sayısının yüzdesidir.

   |   | A      | B     |
   |---|--------|-------|
   | 1 |        | Satış |
   | 2 | Kuzey  | 50    |
   | 3 | Güney  | 30    |
   | 4 | Doğu   | 12    |
   | 5 | Batı   | 5     |
   | 6 | Merkez | 3     |

   En küçük iki dilim **Batı** (5) ve **Merkez** (3) olacak.

## 2. Pasta grafiği

1. `A1:B6` aralığını seç.
2. **Ekle > Grafik > Pasta** (Insert > Chart > Pie) menüsünden ilk **2-B
   Pasta** türünü seç. Grafik `Satış` başlığıyla gelir. Başka hiçbir ayara
   dokunma.
3. Grafiğin başlığına tıkla ve başlığı `Pasta eşik` yap.
4. Grafiği seç. **Grafik Tasarımı > Grafik Öğesi Ekle > Veri Etiketleri > En
   İyi Sığdırma** (Chart Design > Add Chart Element > Data Labels > Best Fit)
   seç. Beş dilimin her birinde bir sayı görünür: 50, 30, 12, 5 ve 3.
5. **Batı'nın etiketini sil:**
   1. `5` yazan etikete bir kez tıkla. Bu, serinin bütün etiketlerini seçer.
   2. Aynı `5` etiketine bir kez daha tıkla. Artık yalnızca o etiket seçilidir
      (etrafında tek bir çerçeve görünür).
   3. Delete tuşuna bas.
   4. İmleci `5` etiketinin dilimine götürüp bekleyince çıkan ipucunda
      **Nokta "Batı"** (Point "Batı") yazdığını, silmeden önce kontrol
      edebilirsin.
6. **Merkez'in etiketini sil:** aynı yolla `3` yazan etiketi seç ve sil.
7. Kontrol et: grafikte artık yalnızca üç etiket var: `50`, `30` ve `12`.
   Beş dilim de duruyor. Bir dilim ya da başka bir etiket silindiyse **Düzen >
   Geri Al** (Cmd+Z) ile geri al ve adımı tekrarla.

## 3. Kaydet

1. **Dosya > Farklı Kaydet** (File > Save As). Ad `chart_reference_j5.xlsx`,
   biçim **Excel Çalışma Kitabı (.xlsx)**, yer **Masaüstü**. Kaydet.
2. Excel'in tam sürümünü not al (**Excel > Excel Hakkında**).
3. Dosyayı Masaüstünden bu klasöre kopyala. Komut deponun kök klasöründen
   çalışır:

   ```bash
   cp ~/Desktop/chart_reference_j5.xlsx test/fixtures/owner/charts/
   ```

4. Kopyaladığını ve Excel'in sürümünü yöneticiye (master oturumu) yaz.
   Dosyayı sen commit etme: bu klasörün `README.md` dosyasına satırını
   yönetici ekler ve dosyayla birlikte commit eder.

Dosya geldikten sonra hiç kimse onu değiştirmez; bir değişiklik için senden
yeni bir dosya istenir.
