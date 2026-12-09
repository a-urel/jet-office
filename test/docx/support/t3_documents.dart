/// Test helper: the templates of T3's proof set (decision 0024, T3), built by
/// hand as Word for Mac writes them, with the text and warnings their fill
/// with the fixed data gives.
///
/// [t3InvoiceTemplate] is an invoice, [t3ContractTemplate] a service
/// contract and [t3RemovedCommentTemplate] a section holding a whole comment.
/// The invoice and the contract hold picture placeholders, inline pictures
/// whose alt text (`wp:docPr/@descr`, or `@name` in the contract) is a value
/// tag, which their data fills with its images in each picture's box.
/// Their image is [stripedPng], 240 by 80. [t3PicturesTemplate] holds every
/// kind of placeholder and picture value the fill meets.
///
/// New in jet_office. Everything is fictional: the firm Acme A.Ş., the
/// customer Ayşe Yılmaz and the second party Örnek Ticaret Ltd. Şti. of
/// `tool/src/fill_data.dart`. Nothing touches the file system, so it runs in
/// Chrome.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/opc/ooxml.dart';

import '../../../tool/src/images.dart';
import '../../support/read_xlsx.dart';
import 'docx_builder.dart';
import 'template_documents.dart';

const String _a = 'http://schemas.openxmlformats.org/drawingml/2006/main';
const String _pic = 'http://schemas.openxmlformats.org/drawingml/2006/picture';

/// The Office 2016 SVG namespace, of `asvg:svgBlip`.
const String _asvg =
    'http://schemas.microsoft.com/office/drawing/2016/SVG/main';

/// The `uri` of the `a:ext` that holds an `asvg:svgBlip`.
const String _svgExt = '{96DAC541-7B7A-43D3-8B79-37D633B846F1}';

/// EMU in a centimetre.
const int _cm = 360000;

/// A paragraph of [inner] runs.
String _p(String inner) => templateParagraph(inner);

/// A paragraph of one run of [text].
String _line(String text) => _p(templateRun(text));

/// A paragraph of the style [style] (an id, such as `Heading2`) of [inner].
String _styled(String style, String inner) =>
    '<w:p><w:pPr><w:pStyle w:val="$style"/></w:pPr>$inner</w:p>';

/// A table cell of one paragraph of [inner] runs, [width] twentieths wide.
String _cell(String inner, int width) =>
    '<w:tc><w:tcPr><w:tcW w:w="$width" w:type="dxa"/></w:tcPr>${_p(inner)}'
    '</w:tc>';

/// A table [width] twentieths wide of [columns] equal columns and [rows]
/// (`w:tr` elements).
String _table(int columns, List<String> rows, {int width = 9072}) {
  final int column = width ~/ columns;
  return '<w:tbl><w:tblPr><w:tblW w:w="$width" w:type="dxa"/></w:tblPr>'
      '<w:tblGrid>${'<w:gridCol w:w="$column"/>' * columns}</w:tblGrid>'
      '${rows.join()}</w:tbl>';
}

/// A row of cells of [texts] (each a run), [width] twentieths each; a
/// header row (`w:tblHeader`) when [header].
String _row(List<String> texts, int width, {bool header = false}) =>
    '<w:tr>${header ? '<w:trPr><w:tblHeader/></w:trPr>' : ''}'
    '${texts.map((String t) => _cell(t.isEmpty ? '' : templateRun(t), width)).join()}'
    '</w:tr>';

/// A run holding an inline picture placeholder, as Word for Mac writes a
/// picture whose alt text was typed in the Alt Text pane: `wp:docPr` of the
/// id [id], the name [name] (by default `Picture <id>`) and, when given, the
/// description [descr]; a box of [cx] by [cy] EMU (`wp:extent` and the
/// `a:xfrm/a:ext` of `pic:spPr`); and the image of the relationship [rId].
/// The DrawingML namespaces are declared on its `w:drawing`. With [crop]
/// the image is cropped (`a:srcRect`, a tenth off each side, a twentieth off
/// the top); with [svgRId] the blip also names an SVG image of that
/// relationship (`asvg:svgBlip` in an `a:ext`), as Word writes an inserted
/// SVG beside its PNG fallback.
String placeholderRun({
  required int id,
  required int cx,
  required int cy,
  required String rId,
  String? descr,
  String? name,
  bool crop = false,
  String? svgRId,
}) {
  final String named = name ?? 'Picture $id';
  final String described = descr == null ? '' : ' descr="$descr"';
  final String blip = svgRId == null
      ? '<a:blip r:embed="$rId"/>'
      : '<a:blip r:embed="$rId"><a:extLst><a:ext uri="$_svgExt">'
            '<asvg:svgBlip xmlns:asvg="$_asvg" r:embed="$svgRId"/></a:ext>'
            '</a:extLst></a:blip>';
  return '<w:r w:rsidR="00A1B2C3"><w:rPr><w:noProof/></w:rPr>'
      '<w:drawing xmlns:wp="${Ns.wp}" xmlns:a="$_a" xmlns:pic="$_pic">'
      '<wp:inline distT="0" distB="0" distL="0" distR="0">'
      '<wp:extent cx="$cx" cy="$cy"/>'
      '<wp:effectExtent l="0" t="0" r="0" b="0"/>'
      '<wp:docPr id="$id" name="$named"$described/>'
      '<wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/>'
      '</wp:cNvGraphicFramePr><a:graphic><a:graphicData uri="$_pic">'
      '<pic:pic><pic:nvPicPr><pic:cNvPr id="$id" name="$named"$described/>'
      '<pic:cNvPicPr/></pic:nvPicPr><pic:blipFill>$blip'
      '${crop ? '<a:srcRect l="10000" t="5000" r="10000" b="5000"/>' : ''}'
      '<a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr>'
      '<a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic>'
      '</a:graphicData></a:graphic></wp:inline></w:drawing></w:r>';
}

/// [templateDocx] with a picture, its `word/media/image1.png` replaced by
/// [stripedPng], and, when [headerPicture], a relationships part for the
/// header whose `rId1` names that image too.
Uint8List _withLogo(Uint8List docx, {bool headerPicture = false}) {
  final Map<String, Uint8List> parts = readXlsxBytes(docx);
  return buildZip(<String, List<int>>{
    ...parts,
    'word/media/image1.png': stripedPng(),
    if (headerPicture)
      'word/_rels/header1.xml.rels': utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n'
        '<Relationships xmlns="$packageRelsNs">'
        '<Relationship Id="rId1" Type="${RelType.image}" '
        'Target="media/image1.png"/></Relationships>',
      ),
  });
}

/// The template of `t3_invoice_template` and `t3_invoice`, a Turkish invoice
/// on A4 as Word for Mac writes it.
///
/// * Header: a placeholder `descr="{{logo}}"` (a box of 4 by 1.5 cm) and
///   `{{firma.unvan}}` split over runs with its first brace bold.
/// * Body: the title; the invoice number with a comment on its tag; the date
///   and due date with formats; the customer block, a map section
///   `{{#musteri}}` of `{{ad}}`, `{{adres}}` and `{{vergi_no}}`; a line table
///   under a repeating header row whose one line row repeats `kalemler`, then
///   three totals rows; the paid and unpaid inline conditions, the unpaid one
///   showing the due date; the block list `notlar` of `{{.}}`; the bank
///   details; a signature placeholder `descr="{{imza}}"` (3 by 1.2 cm).
/// * Footer: the firm's address and `Sayfa PAGE / NUMPAGES`.
///
/// The body ends in a paragraph.
Uint8List t3InvoiceTemplate() {
  const int w = 2268;
  return _withLogo(
    templateDocx(
      body: <String>[
        _line('FATURA'),
        _p(
          templateRun('Fatura No: ') +
              commentAround(templateRun('{{fatura.no}}'), id: 0),
        ),
        _p(
          templateRun('Tarih: ') +
              templateRun('{{tarih') +
              templateRun(':dd.mm.yyyy}}'),
        ),
        _line('Vade: {{vade:dd.mm.yyyy}}'),
        _line('{{#musteri}}'),
        _line('Sayın {{ad}}'),
        _line('Adres: {{adres}}'),
        _line('Vergi No: {{vergi_no}}'),
        _line('{{/musteri}}'),
        _table(4, <String>[
          _row(
            <String>['Açıklama', 'Miktar', 'Birim Fiyat', 'Tutar'],
            w,
            header: true,
          ),
          _row(<String>[
            '{{#kalemler}}{{aciklama}}',
            '{{miktar:#,##0.##}}',
            '{{birim_fiyat:#,##0.00 ₺}}',
            '{{tutar:#,##0.00 ₺}}{{/kalemler}}',
          ], w),
          _row(<String>['Ara Toplam', '', '', '{{ara_toplam:#,##0.00 ₺}}'], w),
          _row(<String>['KDV %20', '', '', '{{kdv:#,##0.00 ₺}}'], w),
          _row(<String>[
            'Genel Toplam',
            '',
            '',
            '{{genel_toplam:#,##0.00 ₺}}',
          ], w),
        ]),
        _p(
          templateRun('Durum: ') +
              templateRun('{{#odendi}}Ödendi{{/odendi}}') +
              templateRun(
                '{{^odendi}}Ödenmedi, son ödeme {{vade:dd.mm.yyyy}}'
                '{{/odendi}}',
              ),
        ),
        _line('{{#notlar}}'),
        _line('Not: {{.}}'),
        _line('{{/notlar}}'),
        _p(
          templateRun('IBAN: ') +
              templateRun('{{firma') +
              templateRun('.iban}}'),
        ),
        _line('İmza:'),
        _p(
          placeholderRun(
            id: 2,
            descr: '{{imza}}',
            cx: 3 * _cm,
            cy: 432000,
            rId: 'rId14',
          ),
        ),
        _line('Saygılarımızla.'),
      ].join(),
      header: <String>[
        _p(
          placeholderRun(
            id: 1,
            descr: '{{logo}}',
            cx: 4 * _cm,
            cy: 540000,
            rId: 'rId1',
          ),
        ),
        _p(wordSplitTag('{{firma.unvan}}', boldFirstBrace: true)),
      ].join(),
      footer: <String>[
        _line('{{firma.adres}}'),
        _p(
          templateRun('Sayfa ') +
              tagInFieldResult('1') +
              templateRun(' / ') +
              tagInFieldResult('1', instruction: ' NUMPAGES '),
        ),
      ].join(),
      comments: commentOf(0, 'Numara muhasebeden alındı.'),
      picture: true,
    ),
    headerPicture: true,
  );
}

/// The text of `t3_invoice_template`: the tags as written, an empty line
/// for the signature's picture.
const List<String> t3InvoiceTemplateText = <String>[
  'FATURA',
  'Fatura No: {{fatura.no}}',
  'Tarih: {{tarih:dd.mm.yyyy}}',
  'Vade: {{vade:dd.mm.yyyy}}',
  '{{#musteri}}',
  'Sayın {{ad}}',
  'Adres: {{adres}}',
  'Vergi No: {{vergi_no}}',
  '{{/musteri}}',
  'Açıklama\tMiktar\tBirim Fiyat\tTutar',
  '{{#kalemler}}{{aciklama}}\t{{miktar:#,##0.##}}\t'
      '{{birim_fiyat:#,##0.00 ₺}}\t{{tutar:#,##0.00 ₺}}{{/kalemler}}',
  'Ara Toplam\t\t\t{{ara_toplam:#,##0.00 ₺}}',
  'KDV %20\t\t\t{{kdv:#,##0.00 ₺}}',
  'Genel Toplam\t\t\t{{genel_toplam:#,##0.00 ₺}}',
  'Durum: {{#odendi}}Ödendi{{/odendi}}'
      '{{^odendi}}Ödenmedi, son ödeme {{vade:dd.mm.yyyy}}{{/odendi}}',
  '{{#notlar}}',
  'Not: {{.}}',
  '{{/notlar}}',
  'IBAN: {{firma.iban}}',
  'İmza:',
  '',
  'Saygılarımızla.',
];

/// What the header and footer of `t3_invoice_template` show: the tags as
/// written, the logo's paragraph no line.
const List<String> t3InvoiceTemplateStories = <String>[
  '1 header: {{firma.unvan}}',
  '1 footer: {{firma.adres}}',
  '1 footer: Sayfa {PAGE} / {NUMPAGES}',
];

/// The text of `t3_invoice`, written by hand from `fillDocxInvoiceData()` in
/// Turkish: 12 lines (each `miktar` an odd number of halves, `birim_fiyat`
/// 250.00 rising by 12.50, `tutar` their product), the totals 8,675.00, 20
/// percent 1,735.00 and 10,410.00, unpaid with the due date, two notes, and
/// an empty line for the signature, a picture.
const List<String> t3InvoiceText = <String>[
  'FATURA',
  'Fatura No: FTR-2026-000123',
  'Tarih: 14.11.2026',
  'Vade: 14.12.2026',
  'Sayın Ayşe Yılmaz',
  'Adres: Cumhuriyet Caddesi No: 5, Konak / İzmir',
  'Vergi No: 1234567890',
  'Açıklama\tMiktar\tBirim Fiyat\tTutar',
  'Danışmanlık\t0,5\t250,00 ₺\t125,00 ₺',
  'Yazılım lisansı\t1,5\t262,50 ₺\t393,75 ₺',
  'Kurulum\t2,5\t275,00 ₺\t687,50 ₺',
  'Eğitim\t3,5\t287,50 ₺\t1.006,25 ₺',
  'Bakım sözleşmesi\t4,5\t300,00 ₺\t1.350,00 ₺',
  'Sunucu kiralama\t0,5\t312,50 ₺\t156,25 ₺',
  'Veri taşıma\t1,5\t325,00 ₺\t487,50 ₺',
  'Raporlama modülü\t2,5\t337,50 ₺\t843,75 ₺',
  'Destek paketi\t3,5\t350,00 ₺\t1.225,00 ₺',
  'Ağ yapılandırması\t4,5\t362,50 ₺\t1.631,25 ₺',
  'Yedekleme hizmeti\t0,5\t375,00 ₺\t187,50 ₺',
  'Güvenlik denetimi\t1,5\t387,50 ₺\t581,25 ₺',
  'Ara Toplam\t\t\t8.675,00 ₺',
  'KDV %20\t\t\t1.735,00 ₺',
  'Genel Toplam\t\t\t10.410,00 ₺',
  'Durum: Ödenmedi, son ödeme 14.12.2026',
  'Not: Teslim 30 gün içindedir.',
  'Not: Fiyatlara KDV dahildir.',
  'IBAN: TR00 0001 2345 6789 0123 4567 89',
  'İmza:',
  '',
  'Saygılarımızla.',
];

/// What the header and footer of `t3_invoice` show, filled.
const List<String> t3InvoiceStories = <String>[
  '1 header: Acme A.Ş.',
  '1 footer: Atatürk Bulvarı No: 1, Çankaya / Ankara',
  '1 footer: Sayfa {PAGE} / {NUMPAGES}',
];

/// The warnings of `t3_invoice`, as `(code, detail)`: none. The data fills
/// both placeholders, and the comment is on a tag outside any section.
const List<(DocxWarningCode, String?)> t3InvoiceWarnings =
    <(DocxWarningCode, String?)>[];

/// The template of `t3_contract_template` and `t3_contract`, a Turkish
/// service contract as Word for Mac writes it.
///
/// * The title; the two parties, block map sections `{{#taraf.hizmet_veren}}`
///   and `{{#taraf.hizmet_alan}}` of `{{unvan}}`, `{{adres}}` and
///   `{{temsilci}}`.
/// * The clauses, a block repeat `{{#maddeler}}` of a heading `Madde {{no}} –
///   {{baslik}}` (style `Heading2`, Word's definition added to the styles)
///   and a paragraph `{{metin}}`.
/// * The optional block `{{#gizlilik}}` of a heading and a clause holding a
///   tracked insertion and the bookmark `gizlilik`.
/// * A payment table under a repeating header row whose row repeats
///   `odemeler`.
/// * A closing sentence with `MERGEFIELD Sözleşme_Tarihi \@ "d MMMM yyyy"`.
/// * A signature table of two columns: each cell the party's name and a
///   placeholder whose `name` (not `descr`) is `{{imza.veren}}` and
///   `{{imza.alan}}`.
/// * The date `{{tarih:dd.mm.yyyy}}`; a footer `Sayfa PAGE`.
///
/// The body ends in a paragraph.
Uint8List t3ContractTemplate() {
  const int half = 4536;
  String party(String key, String label) => <String>[
    _line('{{#taraf.$key}}'),
    _line('$label: {{unvan}}'),
    _line('Adres: {{adres}}'),
    _line('Temsilci: {{temsilci}}'),
    _line('{{/taraf.$key}}'),
  ].join();
  String signature(String party, int id, String name) =>
      '<w:tc><w:tcPr><w:tcW w:w="$half" w:type="dxa"/></w:tcPr>'
      '${_line('{{taraf.$party.unvan}}')}'
      '${_p(placeholderRun(id: id, name: name, cx: 3 * _cm, cy: 432000, rId: 'rId14'))}'
      '</w:tc>';
  final Uint8List built = _withLogo(
    templateDocx(
      body: <String>[
        _line('HİZMET SÖZLEŞMESİ'),
        party('hizmet_veren', 'Hizmet Veren'),
        party('hizmet_alan', 'Hizmet Alan'),
        _line('{{#maddeler}}'),
        _styled('Heading2', templateRun('Madde {{no}} – {{baslik}}')),
        _line('{{metin}}'),
        _line('{{/maddeler}}'),
        _line('{{#gizlilik}}'),
        _styled('Heading2', templateRun('Gizlilik')),
        _p(
          bookmarkAround(
            templateRun(
                  'Taraflar, birbirlerinin ticari bilgilerini gizli '
                  'tutar',
                ) +
                insertion(' ve üçüncü kişilere açıklamaz', id: 21) +
                templateRun('.'),
            id: 22,
            name: 'gizlilik',
          ),
        ),
        _line('{{/gizlilik}}'),
        _line('Ödeme Planı'),
        _table(2, <String>[
          _row(<String>['Vade Tarihi', 'Tutar'], half, header: true),
          _row(<String>[
            '{{#odemeler}}{{tarih:dd.mm.yyyy}}',
            '{{tutar:#,##0.00 ₺}}{{/odemeler}}',
          ], half),
        ]),
        _p(
          templateRun('İşbu sözleşme ') +
              complexMergeField(
                ' MERGEFIELD Sözleşme_Tarihi \\@ "d MMMM yyyy" ',
                '«Sözleşme_Tarihi»',
              ) +
              templateRun(' tarihinde iki nüsha olarak imzalanmıştır.'),
        ),
        _table(2, <String>[
          '<w:tr>${signature('hizmet_veren', 3, '{{imza.veren}}')}'
              '${signature('hizmet_alan', 4, '{{imza.alan}}')}</w:tr>',
        ]),
        _line('Tarih: {{tarih:dd.mm.yyyy}}'),
      ].join(),
      footer: _p(templateRun('Sayfa ') + tagInFieldResult('1')),
      picture: true,
    ),
  );
  final DocxDocument doc = DocxDocument.open(built);
  doc.styles.ensure(DocxBuiltInStyle.heading2);
  return doc.save().bytes;
}

/// The text of `t3_contract_template`: the tags as written, the merge
/// field's cached result, an empty line for each signature's picture.
const List<String> t3ContractTemplateText = <String>[
  'HİZMET SÖZLEŞMESİ',
  '{{#taraf.hizmet_veren}}',
  'Hizmet Veren: {{unvan}}',
  'Adres: {{adres}}',
  'Temsilci: {{temsilci}}',
  '{{/taraf.hizmet_veren}}',
  '{{#taraf.hizmet_alan}}',
  'Hizmet Alan: {{unvan}}',
  'Adres: {{adres}}',
  'Temsilci: {{temsilci}}',
  '{{/taraf.hizmet_alan}}',
  '{{#maddeler}}',
  'Madde {{no}} – {{baslik}}',
  '{{metin}}',
  '{{/maddeler}}',
  '{{#gizlilik}}',
  'Gizlilik',
  'Taraflar, birbirlerinin ticari bilgilerini gizli tutar ve üçüncü '
      'kişilere açıklamaz.',
  '{{/gizlilik}}',
  'Ödeme Planı',
  'Vade Tarihi\tTutar',
  '{{#odemeler}}{{tarih:dd.mm.yyyy}}\t{{tutar:#,##0.00 ₺}}{{/odemeler}}',
  'İşbu sözleşme «Sözleşme_Tarihi» tarihinde iki nüsha olarak '
      'imzalanmıştır.',
  '{{taraf.hizmet_veren.unvan}}\n\t{{taraf.hizmet_alan.unvan}}\n',
  'Tarih: {{tarih:dd.mm.yyyy}}',
];

/// What the footer of `t3_contract_template` and `t3_contract` shows.
const List<String> t3ContractStories = <String>['1 footer: Sayfa {PAGE}'];

/// The text of `t3_contract`, written by hand from `fillDocxContractData()`
/// in Turkish: the two parties, five clauses, the confidentiality clause,
/// three payments, the merge field's date with the month's Turkish name, and
/// the signature cells' names over their pictures.
const List<String> t3ContractText = <String>[
  'HİZMET SÖZLEŞMESİ',
  'Hizmet Veren: Acme A.Ş.',
  'Adres: Atatürk Bulvarı No: 1, Çankaya / Ankara',
  'Temsilci: Ayşe Yılmaz',
  'Hizmet Alan: Örnek Ticaret Ltd. Şti.',
  'Adres: Cumhuriyet Caddesi No: 5, Konak / İzmir',
  'Temsilci: Ali Veli',
  'Madde 1 – Konu',
  'Bu sözleşmenin konusu, hizmet verenin hizmet alana yazılım bakım hizmeti '
      'vermesidir.',
  'Madde 2 – Süre',
  'Sözleşme imza tarihinde başlar ve bir yıl sürer.',
  'Madde 3 – Ücret',
  'Ücret, aşağıdaki ödeme planına göre ödenir.',
  'Madde 4 – Fesih',
  'Taraflardan her biri, otuz gün önceden yazılı bildirimle sözleşmeyi '
      'feshedebilir.',
  'Madde 5 – Uyuşmazlık',
  'Uyuşmazlıklarda Ankara mahkemeleri yetkilidir.',
  'Gizlilik',
  'Taraflar, birbirlerinin ticari bilgilerini gizli tutar ve üçüncü '
      'kişilere açıklamaz.',
  'Ödeme Planı',
  'Vade Tarihi\tTutar',
  '15.01.2027\t15.000,00 ₺',
  '15.04.2027\t15.000,00 ₺',
  '15.07.2027\t20.000,50 ₺',
  'İşbu sözleşme 1 Aralık 2026 tarihinde iki nüsha olarak imzalanmıştır.',
  'Acme A.Ş.\n\tÖrnek Ticaret Ltd. Şti.\n',
  'Tarih: 01.12.2026',
];

/// The warnings of `t3_contract`, as `(code, detail)`: none. The data fills
/// both signature placeholders, and the tracked insertion is in a kept
/// block.
const List<(DocxWarningCode, String?)> t3ContractWarnings =
    <(DocxWarningCode, String?)>[];

/// The template of `t3_removed_comment_template` and `t3_removed_comment`:
/// `Ana metin.`, the block section `{{#ek}}` of one paragraph holding a whole
/// comment (its range's start and end and its reference) and `Son.`. Filled
/// with `ek` `false`, the section goes with the comment's range and
/// reference, and the comment stays in the comments part, with neither (the
/// T3 Word check asks whether Word accepts that). The body ends in a
/// paragraph.
Uint8List t3RemovedCommentTemplate() => templateDocx(
  body: <String>[
    _line('Ana metin.'),
    _line('{{#ek}}'),
    _p(
      templateRun('Ek: ') +
          commentAround(templateRun('teslim tarihi değişebilir'), id: 0) +
          templateRun('.'),
    ),
    _line('{{/ek}}'),
    _line('Son.'),
  ].join(),
  comments: commentOf(0, 'Ek madde onaylanmadı.'),
);

/// The text of `t3_removed_comment_template`: the tags as written.
const List<String> t3RemovedCommentTemplateText = <String>[
  'Ana metin.',
  '{{#ek}}',
  'Ek: teslim tarihi değişebilir.',
  '{{/ek}}',
  'Son.',
];

/// The text of `t3_removed_comment`, filled with `ek` `false`.
const List<String> t3RemovedCommentText = <String>['Ana metin.', 'Son.'];

/// [docx] with an SVG image, `word/media/image2.svg` (a dark blue
/// rectangle, 240 by 80), its `Default` content type and the main part's
/// relationship `rId15` to it.
Uint8List _withSvg(Uint8List docx) {
  final Map<String, Uint8List> parts = readXlsxBytes(docx);
  String text(String name) => utf8.decode(parts[name]!);
  return buildZip(<String, List<int>>{
    ...parts,
    '[Content_Types].xml': utf8.encode(
      text('[Content_Types].xml').replaceFirst(
        '</Types>',
        '<Default Extension="svg" ContentType="image/svg+xml"/></Types>',
      ),
    ),
    'word/_rels/document.xml.rels': utf8.encode(
      text('word/_rels/document.xml.rels').replaceFirst(
        '</Relationships>',
        '<Relationship Id="rId15" Type="${RelType.image}" '
            'Target="media/image2.svg"/></Relationships>',
      ),
    ),
    'word/media/image2.svg': utf8.encode(
      '<svg xmlns="http://www.w3.org/2000/svg" width="240" height="80" '
      'viewBox="0 0 240 80"><rect width="240" height="80" fill="#1F3A68"/>'
      '</svg>',
    ),
  });
}

/// The template of `t3_pictures_template` and `t3_pictures`: every kind of
/// picture placeholder and picture value, as Word for Mac writes them, each
/// after a label in its paragraph.
///
/// * Header: a placeholder `descr="{{logo}}"` (4 by 1.5 cm) and the line
///   `Resimli şablon`.
/// * Body: the title; a placeholder named by `name="{{logo}}"` (4 by 1.5
///   cm); `{{genis}}` and `{{uzun}}`, each in a 3 cm square, for a wide and a
///   tall image; `{{logo}}` cropped (`a:srcRect`); `{{logo}}` whose blip also
///   names an SVG image (`asvg:svgBlip`); a table whose cell holds `{{imza}}`
///   (4 by 1 cm); a product table under a header row whose row repeats
///   `urunler`, each a name `{{ad}}` and a placeholder `{{resim}}` (2 cm
///   square); the text tags `{{imza_metin}}` and `{{simge}}`; a placeholder
///   `{{firma.unvan}}`, whose value is text; a placeholder `{{yok_resim}}`,
///   which the data lacks; a placeholder `{{logo}}` in a tracked insertion;
///   and `Son.`
///
/// The template's image is [stripedPng], 240 by 80, in the header and the
/// body; the SVG is `word/media/image2.svg`. The body ends in a paragraph.
Uint8List t3PicturesTemplate() {
  const int box = 3 * _cm;
  const int half = 4536;
  String labelled(String label, String picture) =>
      _p(templateRun(label) + picture);
  String body(int id, String descr, {int cx = 4 * _cm, int cy = 540000}) =>
      placeholderRun(id: id, descr: descr, cx: cx, cy: cy, rId: 'rId14');
  return _withSvg(
    _withLogo(
      templateDocx(
        body: <String>[
          _line('RESİMLER'),
          labelled(
            'Ad ile: ',
            placeholderRun(
              id: 2,
              name: '{{logo}}',
              cx: 4 * _cm,
              cy: 540000,
              rId: 'rId14',
            ),
          ),
          labelled('Geniş: ', body(3, '{{genis}}', cx: box, cy: box)),
          labelled('Uzun: ', body(4, '{{uzun}}', cx: box, cy: box)),
          labelled(
            'Kırpık: ',
            placeholderRun(
              id: 5,
              descr: '{{logo}}',
              cx: 4 * _cm,
              cy: 540000,
              rId: 'rId14',
              crop: true,
            ),
          ),
          labelled(
            'SVG: ',
            placeholderRun(
              id: 6,
              descr: '{{logo}}',
              cx: 4 * _cm,
              cy: 540000,
              rId: 'rId14',
              svgRId: 'rId15',
            ),
          ),
          _table(2, <String>[
            '<w:tr>${_cell(templateRun('İmza'), half)}'
                '${_cell(body(7, '{{imza}}', cy: _cm), half)}</w:tr>',
          ]),
          _line('Ürünler'),
          _table(2, <String>[
            _row(<String>['Ürün', 'Resim'], half, header: true),
            '<w:tr>${_cell(templateRun('{{#urunler}}{{ad}}'), half)}'
                '${_cell(body(8, '{{resim}}', cx: 2 * _cm, cy: 2 * _cm) + templateRun('{{/urunler}}'), half)}'
                '</w:tr>',
          ]),
          _line('Paraf: {{imza_metin}}'),
          _line('Simge: {{simge}}'),
          labelled('Unvan: ', body(9, '{{firma.unvan}}')),
          labelled('Yok: ', body(10, '{{yok_resim}}')),
          labelled(
            'Değişiklik: ',
            '<w:ins w:id="31" w:author="Ada" w:date="2026-01-01T00:00:00Z">'
                '${body(11, '{{logo}}')}</w:ins>',
          ),
          _line('Son.'),
        ].join(),
        header: <String>[
          _p(
            placeholderRun(
              id: 1,
              descr: '{{logo}}',
              cx: 4 * _cm,
              cy: 540000,
              rId: 'rId1',
            ),
          ),
          _line('Resimli şablon'),
        ].join(),
        picture: true,
      ),
      headerPicture: true,
    ),
  );
}

/// The text of `t3_pictures_template`: the tags as written, each label
/// before its picture, an empty cell for a picture alone in its cell.
const List<String> t3PicturesTemplateText = <String>[
  'RESİMLER',
  'Ad ile: ',
  'Geniş: ',
  'Uzun: ',
  'Kırpık: ',
  'SVG: ',
  'İmza\t',
  'Ürünler',
  'Ürün\tResim',
  '{{#urunler}}{{ad}}\t{{/urunler}}',
  'Paraf: {{imza_metin}}',
  'Simge: {{simge}}',
  'Unvan: ',
  'Yok: ',
  'Değişiklik: ',
  'Son.',
];

/// What the header of `t3_pictures_template` and `t3_pictures` shows: the
/// logo's paragraph no line.
const List<String> t3PicturesStories = <String>['1 header: Resimli şablon'];

/// The text of `t3_pictures`, filled with `fillDocxData()`: the labels, a
/// row per product, and the text tags gone, their pictures after the label.
const List<String> t3PicturesText = <String>[
  'RESİMLER',
  'Ad ile: ',
  'Geniş: ',
  'Uzun: ',
  'Kırpık: ',
  'SVG: ',
  'İmza\t',
  'Ürünler',
  'Ürün\tResim',
  'Masa\t',
  'Sandalye\t',
  'Lamba\t',
  'Paraf: ',
  'Simge: ',
  'Unvan: ',
  'Yok: ',
  'Değişiklik: ',
  'Son.',
];

/// The warnings of `t3_pictures`, as `(code, detail)`, in reading order:
/// the text value of `{{firma.unvan}}`, the missing `{{yok_resim}}` and the
/// placeholder in the tracked insertion, each left as it is.
const List<(DocxWarningCode, String?)> t3PicturesWarnings =
    <(DocxWarningCode, String?)>[
      (DocxWarningCode.templateValueNotPicture, '{{firma.unvan}}'),
      (DocxWarningCode.templateValueMissing, '{{yok_resim}}'),
      (DocxWarningCode.templatePlaceholderInRevision, '{{logo}}'),
    ];

/// A run holding an anchored (floating) picture placeholder, as Word for Mac
/// writes a picture set to "In Front of Text": [placeholderRun]'s drawing
/// with `wp:anchor` in place of `wp:inline`, its position [posH] EMU right
/// of the column and [posV] EMU below the paragraph, and the wrapping [wrap]
/// (none by default; `<wp:wrapSquare wrapText="bothSides"/>` for "Square").
/// With [sizeRel] the drawing is sized relative to the page
/// (`wp14:sizeRelH` and `wp14:sizeRelV` after its graphic).
String anchoredPlaceholderRun({
  required int id,
  required int cx,
  required int cy,
  required String rId,
  String? descr,
  String? name,
  int posH = 0,
  int posV = 0,
  String wrap = '<wp:wrapNone/>',
  bool sizeRel = false,
}) => placeholderRun(id: id, cx: cx, cy: cy, rId: rId, descr: descr, name: name)
    .replaceFirst(
      '<wp:inline distT="0" distB="0" distL="0" distR="0">',
      '<wp:anchor distT="0" distB="0" distL="0" distR="0" simplePos="0" '
          'relativeHeight="2" behindDoc="0" locked="0" layoutInCell="1" '
          'allowOverlap="1"><wp:simplePos x="0" y="0"/>'
          '<wp:positionH relativeFrom="column"><wp:posOffset>$posH'
          '</wp:posOffset></wp:positionH><wp:positionV '
          'relativeFrom="paragraph"><wp:posOffset>$posV</wp:posOffset>'
          '</wp:positionV>',
    )
    .replaceFirst(
      '<wp:effectExtent l="0" t="0" r="0" b="0"/>',
      '<wp:effectExtent l="0" t="0" r="0" b="0"/>$wrap',
    )
    .replaceFirst(
      '</wp:inline>',
      sizeRel
          ? '<wp14:sizeRelH xmlns:wp14="$wp14Namespace" relativeFrom="page">'
                '<wp14:pctWidth>20000</wp14:pctWidth></wp14:sizeRelH>'
                '<wp14:sizeRelV xmlns:wp14="$wp14Namespace" '
                'relativeFrom="page"><wp14:pctHeight>5000</wp14:pctHeight>'
                '</wp14:sizeRelV></wp:anchor>'
          : '</wp:anchor>',
    );

/// The Word 2010 drawing namespace, of `wp14:sizeRelH` and `wp14:sizeRelV`.
const String wp14Namespace =
    'http://schemas.microsoft.com/office/word/2010/wordprocessingDrawing';

/// The template of `t3_anchored_template` and `t3_anchored`: anchored
/// (floating) picture placeholders, as Word for Mac writes them.
///
/// * Header: a logo `descr="{{logo}}"` (4 by 1.5 cm) set to "In Front of
///   Text" (`wp:wrapNone`), 12 cm right of the column, and the line
///   `Yüzen logo`.
/// * Body: the title; `Kare: ` and a placeholder `descr="{{genis}}"` (a 3 cm
///   square) wrapped "Square" (`wp:wrapSquare`), 1 cm right of the column
///   and 0.5 cm below the paragraph; a paragraph of text around it; and
///   `Son.`
///
/// The template's image is [stripedPng], 240 by 80. The body ends in a
/// paragraph.
Uint8List t3AnchoredTemplate() => _withLogo(
  templateDocx(
    body: <String>[
      _line('YÜZEN RESİMLER'),
      _p(
        templateRun('Kare: ') +
            anchoredPlaceholderRun(
              id: 2,
              descr: '{{genis}}',
              cx: 3 * _cm,
              cy: 3 * _cm,
              rId: 'rId14',
              posH: _cm,
              posV: _cm ~/ 2,
              wrap: '<wp:wrapSquare wrapText="bothSides"/>',
            ),
      ),
      _line('Metin resmin çevresinden akar.'),
      _line('Son.'),
    ].join(),
    header: <String>[
      _p(
        anchoredPlaceholderRun(
          id: 1,
          descr: '{{logo}}',
          cx: 4 * _cm,
          cy: 540000,
          rId: 'rId1',
          posH: 12 * _cm,
        ),
      ),
      _line('Yüzen logo'),
    ].join(),
    picture: true,
  ),
  headerPicture: true,
);

/// The text of `t3_anchored_template` and `t3_anchored`: a floating picture
/// has no text, so filling it changes none.
const List<String> t3AnchoredText = <String>[
  'YÜZEN RESİMLER',
  'Kare: ',
  'Metin resmin çevresinden akar.',
  'Son.',
];

/// What the header of `t3_anchored_template` and `t3_anchored` shows: the
/// logo's paragraph shows no line.
const List<String> t3AnchoredStories = <String>['1 header: Yüzen logo'];
