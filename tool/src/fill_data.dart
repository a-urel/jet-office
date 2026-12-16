/// The fixed Turkish data `tool/fill_docx.dart` fills every document with, and
/// the T1 and T2 fixtures (`t1_values`, `t1_merge_fields`, `t2_values`,
/// `t2_empty`, `t2_nested`) and `t3_pictures` are filled with; and the data
/// of T3's proof set,
/// the invoice ([fillDocxInvoiceData], [fillDocxInvoiceLines]) and the
/// contract ([fillDocxContractData]) of `t3_invoice` and `t3_contract`.
///
/// Not ported from Quds; written for jet_office (decision 0024, T1 to T3). It
/// uses no `dart:io`, so the fixtures that import it run in a browser too.
/// Every name in it is fictional.
library;

import 'package:jet_core/jet_core.dart';
import 'package:jet_office/jet_office.dart'
    show DocxTemplatePicture, DocxTemplatePictureFit, OfficeImage;

import '../../test/fixtures/m4_fixtures.dart' show jpeg3x5, png4x2;
import 'images.dart';

/// The data of a fill: the values the T1 tags and merge fields name.
///
/// * `firma.unvan` and `firma.adres`, nested in the map `firma`;
/// * `tarih`, `DateTime(2026, 11, 14)`;
/// * `musteri.ad`, nested in the map `musteri`;
/// * `tutar`, `FormatDecimal('1234.56')`, and `miktar`, `FormatDecimal('2.5')`;
/// * the merge field keys `Ad`, `Müşteri Adı` and `Tarih`, whole names as a
///   `MERGEFIELD` looks them up (no dot paths);
/// * for T2's sections: `kalemler`, three invoice lines of `aciklama`,
///   `miktar` and `tutar` (the root `tutar` is their total); `odendi`,
///   `true`; `notlar`, two notes; `iskonto`, `false`; and `gruplar`, two
///   groups of a `baslik`, an `acil` flag and their own `kalemler` of `ad`
///   and `tutar`;
/// * for T3's pictures: `logo`, a red `stripedPng(240, 80, 0xB22222)` (not
///   the templates' blue one, so a swap shows) in its box keeping its ratio;
///   `imza`, the 3 by 5 JPEG `jpeg3x5` stretched to its box; and
///   `imza_metin`, the 4 by 2 PNG `png4x2` 60 points wide, for a text tag;
///   and for
///   `t3_pictures`: `genis` and `uzun`, a wide (300 by 100) and a tall (100
///   by 300) [stripedPng]; `simge`, a bare `OfficeImage` of a 48 by 16 one;
///   and `urunler`, three products of `ad` (`Masa`, `Sandalye`, `Lamba`) and
///   `resim`, a picture value or a bare image;
/// * for D7's control placeholders: `durum`, `odendi`, the value of a list
///   item; `onay`, `true`, for a check box; and `gorevler`, two tasks of
///   `ad`, `durum` and `onay`, for a repeated row of controls.
///
/// A new map every call, so a caller may change it.
Map<String, Object?> fillDocxData() => <String, Object?>{
  'firma': <String, Object?>{
    'unvan': 'Acme A.Ş.',
    'adres': 'Atatürk Bulvarı No: 1, Çankaya / Ankara',
  },
  'tarih': DateTime(2026, 11, 14),
  'musteri': <String, Object?>{'ad': 'Ayşe Yılmaz'},
  'tutar': FormatDecimal('1234.56'),
  'miktar': FormatDecimal('2.5'),
  'Ad': 'Ayşe',
  'Müşteri Adı': 'ayşe yılmaz',
  'Tarih': DateTime(2026, 11, 14),
  'kalemler': <Object?>[
    <String, Object?>{
      'aciklama': 'Danışmanlık',
      'miktar': FormatDecimal('2.5'),
      'tutar': FormatDecimal('1000'),
    },
    <String, Object?>{
      'aciklama': 'Yazılım lisansı',
      'miktar': FormatDecimal('1.5'),
      'tutar': FormatDecimal('234.56'),
    },
    <String, Object?>{
      'aciklama': 'Kurulum',
      'miktar': FormatDecimal('0.75'),
      'tutar': FormatDecimal('0'),
    },
  ],
  'odendi': true,
  'notlar': <Object?>['Teslim 30 gün içindedir.', 'Fiyatlara KDV dahildir.'],
  'iskonto': false,
  'gruplar': <Object?>[
    <String, Object?>{
      'baslik': 'Donanım',
      'acil': true,
      'kalemler': <Object?>[
        <String, Object?>{'ad': 'Klavye', 'tutar': FormatDecimal('450')},
      ],
    },
    <String, Object?>{
      'baslik': 'Hizmet',
      'acil': false,
      'kalemler': <Object?>[
        <String, Object?>{'ad': 'Kurulum', 'tutar': FormatDecimal('300')},
        <String, Object?>{'ad': 'Eğitim', 'tutar': FormatDecimal('1250.5')},
      ],
    },
  ],
  'logo': DocxTemplatePicture(OfficeImage(stripedPng(240, 80, 0xB22222))),
  'imza': DocxTemplatePicture(
    OfficeImage(jpeg3x5),
    fit: DocxTemplatePictureFit.stretch,
  ),
  'imza_metin': DocxTemplatePicture(OfficeImage(png4x2), widthPt: 60),
  'genis': DocxTemplatePicture(OfficeImage(stripedPng(300, 100))),
  'uzun': DocxTemplatePicture(OfficeImage(stripedPng(100, 300))),
  'simge': OfficeImage(stripedPng(48, 16)),
  'urunler': <Object?>[
    <String, Object?>{
      'ad': 'Masa',
      'resim': DocxTemplatePicture(OfficeImage(stripedPng(200, 100))),
    },
    <String, Object?>{'ad': 'Sandalye', 'resim': OfficeImage(stripedPng())},
    <String, Object?>{
      'ad': 'Lamba',
      'resim': OfficeImage(stripedPng(100, 200)),
    },
  ],
  'durum': 'odendi',
  'onay': true,
  'gorevler': <Object?>[
    <String, Object?>{'ad': 'Keşif', 'durum': 'odendi', 'onay': true},
    <String, Object?>{'ad': 'Teslimat', 'durum': 'bekliyor', 'onay': false},
  ],
};

/// [fillDocxData] with no lines, unpaid, no notes and the discount shown:
/// `kalemler` and `notlar` empty, `odendi` `false`, `iskonto` `true`.
Map<String, Object?> fillDocxEmptyData() => fillDocxData()
  ..['kalemler'] = <Object?>[]
  ..['odendi'] = false
  ..['notlar'] = <Object?>[]
  ..['iskonto'] = true;

/// [fillDocxData] with [count] lines `Kalem 1` to `Kalem <count>`, each of
/// `miktar` 1.5 and `tutar` 10.25, `odendi` [paid], and the root `tutar` their
/// exact total, computed in whole hundredths.
Map<String, Object?> fillDocxLines(int count, {required bool paid}) {
  final int hundredths = 1025 * count;
  final String total =
      '${hundredths ~/ 100}.${(hundredths % 100).toString().padLeft(2, '0')}';
  return fillDocxData()
    ..['kalemler'] = <Object?>[
      for (int i = 1; i <= count; i++)
        <String, Object?>{
          'aciklama': 'Kalem $i',
          'miktar': FormatDecimal('1.5'),
          'tutar': FormatDecimal('10.25'),
        },
    ]
    ..['odendi'] = paid
    ..['tutar'] = FormatDecimal(total);
}

/// Whether [data] has a value at [name], a tag's path joined by `.` (each
/// segment a key of a nested map), as a `{{}}` tag looks it up.
bool dataHasPath(Map<String, Object?> data, String name) {
  Object? current = data;
  for (final String segment in name.split('.')) {
    if (current is! Map || !current.containsKey(segment)) return false;
    current = current[segment];
  }
  return true;
}

/// The invoice of `t3_invoice`: [fillDocxInvoiceLines] with 12 lines.
Map<String, Object?> fillDocxInvoiceData() => fillDocxInvoiceLines(12);

/// The descriptions of the invoice lines, taken in turn.
const List<String> _invoiceItems = <String>[
  'Danışmanlık',
  'Yazılım lisansı',
  'Kurulum',
  'Eğitim',
  'Bakım sözleşmesi',
  'Sunucu kiralama',
  'Veri taşıma',
  'Raporlama modülü',
  'Destek paketi',
  'Ağ yapılandırması',
  'Yedekleme hizmeti',
  'Güvenlik denetimi',
];

/// [hundredths] as a decimal of two places, `1234.50` for 123450.
FormatDecimal _cents(int hundredths) => FormatDecimal(
  '${hundredths ~/ 100}.${(hundredths % 100).toString().padLeft(2, '0')}',
);

/// [fillDocxData] as the invoice of `t3_invoice` with [count] lines.
///
/// Line `i` (from 1) is `aciklama`, the descriptions of a fixed list of 12
/// taken in turn; `miktar`, an odd number of halves, 0.5 to 4.5 in turn;
/// `birim_fiyat`, 250.00 plus 12.50 for each step of a cycle of 12; and
/// `tutar`, their product, exact in hundredths. `ara_toplam` is the lines'
/// sum, `kdv` 20 percent of it rounded half up to a hundredth, and
/// `genel_toplam` their sum: all computed in whole hundredths and written
/// as `FormatDecimal` strings, never through a `double`.
///
/// Beside them: `fatura.no` `FTR-2026-000123`; `vade`, the due date
/// `DateTime(2026, 12, 14)`; the map `musteri` of `ad` (Ayşe Yılmaz, as in
/// [fillDocxData]), `adres` and `vergi_no`; `firma.iban`, a fictional IBAN,
/// beside the firm's name and address; `odendi` `false`; and the two
/// `notlar` of [fillDocxData], with its pictures `logo` and `imza`.
///
/// A new map every call.
Map<String, Object?> fillDocxInvoiceLines(int count) {
  int subtotal = 0;
  final List<Object?> lines = <Object?>[];
  for (int i = 1; i <= count; i++) {
    final int halves = 2 * ((i - 1) % 5) + 1;
    final int price = 25000 + 1250 * ((i - 1) % 12);
    final int amount = halves * price ~/ 2;
    subtotal += amount;
    lines.add(<String, Object?>{
      'aciklama': _invoiceItems[(i - 1) % _invoiceItems.length],
      'miktar': FormatDecimal('${halves ~/ 2}.5'),
      'birim_fiyat': _cents(price),
      'tutar': _cents(amount),
    });
  }
  final int vat = (subtotal * 20 + 50) ~/ 100;
  return fillDocxData()
    ..['firma'] = <String, Object?>{
      'unvan': 'Acme A.Ş.',
      'adres': 'Atatürk Bulvarı No: 1, Çankaya / Ankara',
      'iban': 'TR00 0001 2345 6789 0123 4567 89',
    }
    ..['fatura'] = <String, Object?>{'no': 'FTR-2026-000123'}
    ..['vade'] = DateTime(2026, 12, 14)
    ..['musteri'] = <String, Object?>{
      'ad': 'Ayşe Yılmaz',
      'adres': 'Cumhuriyet Caddesi No: 5, Konak / İzmir',
      'vergi_no': '1234567890',
    }
    ..['kalemler'] = lines
    ..['odendi'] = false
    ..['ara_toplam'] = _cents(subtotal)
    ..['kdv'] = _cents(vat)
    ..['genel_toplam'] = _cents(subtotal + vat);
}

/// The service contract of `t3_contract`: the two parties under `taraf`
/// (`hizmet_veren`, Acme A.Ş., and `hizmet_alan`, Örnek Ticaret Ltd. Şti.,
/// each of `unvan`, `adres` and `temsilci`); five `maddeler` of `no`,
/// `baslik` and `metin`; `gizlilik` `true`; three `odemeler` of `tarih` and
/// `tutar`; the merge field key `Sözleşme_Tarihi` and `tarih`, both
/// `DateTime(2026, 12, 1)`; and the signatures under `imza`: `veren`, the
/// 3 by 5 JPEG `jpeg3x5` stretched to its box, and `alan`, `stripedPng(160,
/// 60)` keeping its ratio. No `logo`.
///
/// A new map every call.
Map<String, Object?> fillDocxContractData() => <String, Object?>{
  'taraf': <String, Object?>{
    'hizmet_veren': <String, Object?>{
      'unvan': 'Acme A.Ş.',
      'adres': 'Atatürk Bulvarı No: 1, Çankaya / Ankara',
      'temsilci': 'Ayşe Yılmaz',
    },
    'hizmet_alan': <String, Object?>{
      'unvan': 'Örnek Ticaret Ltd. Şti.',
      'adres': 'Cumhuriyet Caddesi No: 5, Konak / İzmir',
      'temsilci': 'Ali Veli',
    },
  },
  'maddeler': <Object?>[
    <String, Object?>{
      'no': 1,
      'baslik': 'Konu',
      'metin':
          'Bu sözleşmenin konusu, hizmet verenin hizmet alana yazılım '
          'bakım hizmeti vermesidir.',
    },
    <String, Object?>{
      'no': 2,
      'baslik': 'Süre',
      'metin': 'Sözleşme imza tarihinde başlar ve bir yıl sürer.',
    },
    <String, Object?>{
      'no': 3,
      'baslik': 'Ücret',
      'metin': 'Ücret, aşağıdaki ödeme planına göre ödenir.',
    },
    <String, Object?>{
      'no': 4,
      'baslik': 'Fesih',
      'metin':
          'Taraflardan her biri, otuz gün önceden yazılı bildirimle '
          'sözleşmeyi feshedebilir.',
    },
    <String, Object?>{
      'no': 5,
      'baslik': 'Uyuşmazlık',
      'metin': 'Uyuşmazlıklarda Ankara mahkemeleri yetkilidir.',
    },
  ],
  'gizlilik': true,
  'odemeler': <Object?>[
    <String, Object?>{
      'tarih': DateTime(2027, 1, 15),
      'tutar': FormatDecimal('15000.00'),
    },
    <String, Object?>{
      'tarih': DateTime(2027, 4, 15),
      'tutar': FormatDecimal('15000.00'),
    },
    <String, Object?>{
      'tarih': DateTime(2027, 7, 15),
      'tutar': FormatDecimal('20000.50'),
    },
  ],
  'Sözleşme_Tarihi': DateTime(2026, 12, 1),
  'tarih': DateTime(2026, 12, 1),
  'imza': <String, Object?>{
    'veren': DocxTemplatePicture(
      OfficeImage(jpeg3x5),
      fit: DocxTemplatePictureFit.stretch,
    ),
    'alan': DocxTemplatePicture(OfficeImage(stripedPng(160, 60))),
  },
};
