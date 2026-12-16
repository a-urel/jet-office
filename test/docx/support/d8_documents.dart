/// Test helper: the documents of D8's proof set (decision 0032), written by
/// hand in the form Word for Mac gives a table of contents: what Word wrote
/// when it made its automatic table in `contents_start.docx`
/// (`tool/write_d8_check.dart`) is the source of every entry, style and
/// content control here.
///
/// [d8ContentsWordDocx] holds a table in Word's content control, a loose one
/// and one whose instruction has a `\t`, which the library reads and does not
/// update. [d8Template] is a Turkish contract template with a table over
/// headings that hold tags, repeat and go.
///
/// New in jet_office. Everything is fictional. Nothing touches the file
/// system, so it runs in Chrome.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../../support/read_xlsx.dart';
import 'docx_builder.dart';
import 'localized_document.dart' show styleXml;
import 'template_documents.dart';

/// The styles Word for Mac in Turkish adds with the headings and the table:
/// their ids are Turkish, their names English.
final String _styles = <String>[
  for (int i = 1; i <= 3; i++)
    styleXml(
      'paragraph',
      'Balk$i',
      'heading $i',
      children:
          '<w:basedOn w:val="Normal"/><w:next w:val="Normal"/>'
          '<w:uiPriority w:val="9"/><w:qFormat/>'
          '<w:pPr><w:keepNext/><w:keepLines/>'
          '<w:spacing w:before="${i == 1 ? 360 : 160}" w:after="80"/>'
          '<w:outlineLvl w:val="${i - 1}"/></w:pPr>'
          '<w:rPr><w:b/><w:sz w:val="${44 - 6 * i}"/></w:rPr>',
    ),
  styleXml(
    'paragraph',
    'zelBalk',
    'Özel Başlık',
    attributes: ' w:customStyle="1"',
    children: '<w:basedOn w:val="Balk2"/><w:qFormat/>',
  ),
  styleXml(
    'paragraph',
    'TBal',
    'TOC Heading',
    children:
        '<w:basedOn w:val="Balk1"/><w:next w:val="Normal"/>'
        '<w:uiPriority w:val="39"/><w:unhideWhenUsed/><w:qFormat/>'
        '<w:pPr><w:spacing w:before="480" w:after="0" w:line="276" '
        'w:lineRule="auto"/><w:outlineLvl w:val="9"/></w:pPr>'
        '<w:rPr><w:b/><w:bCs/><w:sz w:val="28"/><w:szCs w:val="28"/></w:rPr>',
  ),
  for (int i = 1; i <= 3; i++)
    styleXml(
      'paragraph',
      'T$i',
      'toc $i',
      children:
          '<w:basedOn w:val="Normal"/><w:next w:val="Normal"/>'
          '<w:autoRedefine/><w:uiPriority w:val="39"/><w:unhideWhenUsed/>'
          '<w:pPr><w:spacing w:before="${i == 3 ? 0 : 120}" w:after="0"/>'
          '<w:ind w:left="${240 * (i - 1)}"/></w:pPr>',
    ),
  styleXml(
    'character',
    'Kpr',
    'Hyperlink',
    children:
        '<w:uiPriority w:val="99"/><w:unhideWhenUsed/>'
        '<w:rPr><w:color w:val="467886"/><w:u w:val="single"/></w:rPr>',
  ),
].join();

String _styled(String style, String inner, [String pPr = '']) =>
    '<w:p><w:pPr><w:pStyle w:val="$style"/>$pPr</w:pPr>$inner</w:p>';

String _line(String text) => templateParagraph(templateRun(text));

/// A heading of [style] with the bookmark Word gives one that a table lists.
/// [newPage] starts a page with it.
String _heading(
  String style,
  String text,
  int bookmark, {
  bool newPage = false,
}) => _styled(
  style,
  bookmarkAround(templateRun(text), id: bookmark, name: _anchor(bookmark)),
  newPage ? '<w:pageBreakBefore/>' : '',
);

String _anchor(int bookmark) => '_Toc${248340757 + bookmark}';

const String _hidden = '<w:rPr><w:noProof/><w:webHidden/></w:rPr>';

String _hiddenRun(String content) => '<w:r>$_hidden$content</w:r>';

String _mark(String type) => '<w:fldChar w:fldCharType="$type"/>';

/// What an entry holds, as Word writes it: the heading's text in the
/// `Hyperlink` style, a tab and the page number field, in a link to the
/// heading's bookmark.
String _entry(String text, int bookmark, int page) =>
    '<w:hyperlink w:anchor="${_anchor(bookmark)}" w:history="1">'
    '<w:r><w:rPr><w:rStyle w:val="Kpr"/><w:noProof/></w:rPr>'
    '<w:t xml:space="preserve">$text</w:t></w:r>'
    '${_hiddenRun('<w:tab/>')}${_hiddenRun(_mark('begin'))}'
    '${_hiddenRun('<w:instrText xml:space="preserve"> PAGEREF '
    '${_anchor(bookmark)} \\h </w:instrText>')}'
    '${_hiddenRun(_mark('separate'))}${_hiddenRun('<w:t>$page</w:t>')}'
    '${_hiddenRun(_mark('end'))}</w:hyperlink>';

/// The paragraphs of a table: [entries] as (level, text, bookmark, page), the
/// field begun in the first and ended in a paragraph of its own, as Word does.
String _table(String instruction, List<(int, String, int, int)> entries) {
  final StringBuffer out = StringBuffer();
  for (final (int i, (int level, String text, int bookmark, int page))
      in entries.indexed) {
    out.write(
      _styled(
        'T$level',
        '${i > 0 ? '' : '<w:r>${_mark('begin')}</w:r>'
                      '<w:r><w:instrText xml:space="preserve"> $instruction '
                      '</w:instrText></w:r><w:r>${_mark('separate')}</w:r>'}'
            '${_entry(text, bookmark, page)}',
        '<w:tabs><w:tab w:val="right" w:leader="dot" w:pos="9062"/></w:tabs>'
            '<w:rPr><w:noProof/></w:rPr>',
      ),
    );
  }
  out.write('<w:p><w:r>${_mark('end')}</w:r></w:p>');
  return out.toString();
}

/// The content control Word puts around a table of its gallery, with the
/// title it writes in it.
String _inControl(int id, String table) =>
    '<w:sdt><w:sdtPr><w:id w:val="$id"/><w:docPartObj>'
    '<w:docPartGallery w:val="Table of Contents"/><w:docPartUnique/>'
    '</w:docPartObj></w:sdtPr><w:sdtContent>'
    '${_styled('TBal', templateRun('İçindekiler Tablosu'))}$table'
    '</w:sdtContent></w:sdt>';

/// A document of [body] with a page number in its footer and [_styles].
Uint8List _docx(String body) {
  final Uint8List built = templateDocx(
    body: body,
    footer: templateParagraph(templateRun('Sayfa ') + tagInFieldResult('1')),
  );
  final Map<String, Uint8List> parts = readXlsxBytes(built);
  return buildZip(<String, List<int>>{
    ...parts,
    'word/styles.xml': utf8.encode(
      utf8
          .decode(parts['word/styles.xml']!)
          .replaceFirst('</w:styles>', '$_styles</w:styles>'),
    ),
  });
}

/// `d8_contents_word`: five headings on three pages, one of them in a custom
/// style based on `heading 2`, and three tables over them:
///
/// * Word's automatic table in its content control, with its title;
/// * a loose one of levels 1 and 2, without a control or a title;
/// * one of the custom style alone (`\t "Özel Başlık;1"`), which
///   `DocxTableOfContents.canUpdate` refuses.
Uint8List d8ContentsWordDocx() => _docx(
  <String>[
    _line('Word biçiminde üç tablo.'),
    _inControl(
      341670209,
      _table(r'TOC \o "1-3" \h \z \u', <(int, String, int, int)>[
        (1, 'Giriş', 0, 2),
        (2, 'Amaç', 1, 2),
        (3, 'Ayrıntı', 2, 2),
        (2, 'Özel stilli başlık', 3, 2),
        (1, 'Kapsam', 4, 3),
      ]),
    ),
    _line('Denetimsiz tablo:'),
    _table(r'TOC \o "1-2" \h \z', <(int, String, int, int)>[
      (1, 'Giriş', 0, 2),
      (2, 'Amaç', 1, 2),
      (1, 'Kapsam', 4, 3),
    ]),
    _line('Yalnız özel stilin tablosu:'),
    _table(r'TOC \h \z \t "Özel Başlık;1"', <(int, String, int, int)>[
      (1, 'Özel stilli başlık', 3, 2),
    ]),
    _heading('Balk1', 'Giriş', 0, newPage: true),
    _line('Girişin metni.'),
    _heading('Balk2', 'Amaç', 1),
    _heading('Balk3', 'Ayrıntı', 2),
    _heading('zelBalk', 'Özel stilli başlık', 3),
    _heading('Balk1', 'Kapsam', 4, newPage: true),
    _line('Son.'),
  ].join(),
);

/// The text of `d8_contents_word`.
const List<String> d8ContentsWordText = <String>[
  'Word biçiminde üç tablo.',
  'İçindekiler Tablosu',
  'Giriş\t2',
  'Amaç\t2',
  'Ayrıntı\t2',
  'Özel stilli başlık\t2',
  'Kapsam\t3',
  '',
  'Denetimsiz tablo:',
  'Giriş\t2',
  'Amaç\t2',
  'Kapsam\t3',
  '',
  'Yalnız özel stilin tablosu:',
  'Özel stilli başlık\t2',
  '',
  'Giriş',
  'Girişin metni.',
  'Amaç',
  'Ayrıntı',
  'Özel stilli başlık',
  'Kapsam',
  'Son.',
];

/// What the footer of every D8 document of one section shows.
const List<String> d8Stories = <String>['1 footer: Sayfa {PAGE}'];

/// `d8_template`: a contract whose contents table Word made from the template,
/// so its entries hold the tags as they stand in the headings.
///
/// * `Taraflar: {{musteri.ad}}`, a heading with a tag.
/// * `{{#gruplar}}`: a heading `{{baslik}}` on a page of its own and, for each
///   of its `kalemler`, a heading `{{ad}}` of level 2 and its amount.
/// * The annex `{{#iskonto}}`, which the data removes, and `{{#odendi}}`,
///   which it keeps.
///
/// `fillDocxData()` fills it.
Uint8List d8Template() => _template(r'TOC \o "1-3" \h \z \u');

/// [d8Template] with a table the library does not update: its instruction has
/// a `\t`.
Uint8List d8TemplateWithOwnStyle() =>
    _template(r'TOC \o "1-3" \h \z \t "Özel Başlık;1"');

Uint8List _template(String instruction) => _docx(
  <String>[
    _line('HİZMET SÖZLEŞMESİ – {{firma.unvan}}'),
    _inControl(
      341670210,
      _table(instruction, <(int, String, int, int)>[
        (1, 'Taraflar: {{musteri.ad}}', 0, 2),
        (1, '{{baslik}}', 1, 3),
        (2, '{{ad}}', 2, 3),
        (1, 'Ek: İskonto koşulları', 3, 4),
        (1, 'Ek: Ödeme belgesi', 4, 5),
      ]),
    ),
    _heading('Balk1', 'Taraflar: {{musteri.ad}}', 0, newPage: true),
    _line('Bu sözleşme {{firma.unvan}} ile {{musteri.ad}} arasındadır.'),
    _line('{{#gruplar}}'),
    _heading('Balk1', '{{baslik}}', 1, newPage: true),
    _line('{{#kalemler}}'),
    _heading('Balk2', '{{ad}}', 2),
    _line('Bedeli {{tutar:#,##0.00 ₺}} tutarındadır.'),
    _line('{{/kalemler}}'),
    _line('{{/gruplar}}'),
    _line('{{#iskonto}}'),
    _heading('Balk1', 'Ek: İskonto koşulları', 3, newPage: true),
    _line('İskonto peşin ödemede uygulanır.'),
    _line('{{/iskonto}}'),
    _line('{{#odendi}}'),
    _heading('Balk1', 'Ek: Ödeme belgesi', 4, newPage: true),
    _line('Bedel ödenmiştir.'),
    _line('{{/odendi}}'),
    _line('Tarih: {{tarih:dd.mm.yyyy}}'),
  ].join(),
);

/// The text of `d8_template`.
const List<String> d8TemplateText = <String>[
  'HİZMET SÖZLEŞMESİ – {{firma.unvan}}',
  'İçindekiler Tablosu',
  'Taraflar: {{musteri.ad}}\t2',
  '{{baslik}}\t3',
  '{{ad}}\t3',
  'Ek: İskonto koşulları\t4',
  'Ek: Ödeme belgesi\t5',
  '',
  'Taraflar: {{musteri.ad}}',
  'Bu sözleşme {{firma.unvan}} ile {{musteri.ad}} arasındadır.',
  '{{#gruplar}}',
  '{{baslik}}',
  '{{#kalemler}}',
  '{{ad}}',
  'Bedeli {{tutar:#,##0.00 ₺}} tutarındadır.',
  '{{/kalemler}}',
  '{{/gruplar}}',
  '{{#iskonto}}',
  'Ek: İskonto koşulları',
  'İskonto peşin ödemede uygulanır.',
  '{{/iskonto}}',
  '{{#odendi}}',
  'Ek: Ödeme belgesi',
  'Bedel ödenmiştir.',
  '{{/odendi}}',
  'Tarih: {{tarih:dd.mm.yyyy}}',
];

/// The entries of `d8_template_filled`, as (level, text).
const List<(int, String)> d8TemplateFilledEntries = <(int, String)>[
  (1, 'Taraflar: Ayşe Yılmaz'),
  (1, 'Donanım'),
  (2, 'Klavye'),
  (1, 'Hizmet'),
  (2, 'Kurulum'),
  (2, 'Eğitim'),
  (1, 'Ek: Ödeme belgesi'),
];

/// The text of `d8_template_filled`, written by hand from `fillDocxData()` in
/// Turkish. The entries end in the tab before a page number only Word knows.
final List<String> d8TemplateFilledText = <String>[
  'HİZMET SÖZLEŞMESİ – Acme A.Ş.',
  'İçindekiler Tablosu',
  for (final (int, String) e in d8TemplateFilledEntries) '${e.$2}\t',
  '',
  'Taraflar: Ayşe Yılmaz',
  'Bu sözleşme Acme A.Ş. ile Ayşe Yılmaz arasındadır.',
  'Donanım',
  'Klavye',
  'Bedeli 450,00 ₺ tutarındadır.',
  'Hizmet',
  'Kurulum',
  'Bedeli 300,00 ₺ tutarındadır.',
  'Eğitim',
  'Bedeli 1.250,50 ₺ tutarındadır.',
  'Ek: Ödeme belgesi',
  'Bedel ödenmiştir.',
  'Tarih: 14.11.2026',
];
