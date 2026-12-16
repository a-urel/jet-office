/// Test helper: the documents of D7's proof set (decision 0030), written by
/// hand in the form Word for Mac gives content controls: the owner's
/// `content_controls_reference.docx` is the source of every `w:sdt` here.
///
/// [d7ControlsDocx] holds the seven kinds that have a value (text, rich text,
/// check box, drop-down, combo box, date, picture) in sentences, a repeating
/// section, and a control in every place one stands: in a sentence, around paragraphs, in another control, in a cell, around a cell
/// and around rows, in a header, and bound to a custom XML part.
/// [d7Template] is a Turkish form whose controls are placeholders, their
/// `w:tag` a value tag.
///
/// New in jet_office. Everything is fictional. Nothing touches the file
/// system, so it runs in Chrome.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/src/opc/ooxml.dart';

import '../../support/read_xlsx.dart';
import 'content_control_documents.dart' show sdt;
import 'docx_builder.dart';
import 't3_documents.dart' show placeholderRun;
import 'template_documents.dart';

/// The `w:storeItemID` of [d7ControlsDocx]'s custom XML part.
const String d7StoreItemId = '{0F1E2D3C-4B5A-4697-8879-6A5B4C3D2E1F}';

const String _xmlDeclaration =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n';
const String _relType =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const String _customXmlNs =
    'http://schemas.openxmlformats.org/officeDocument/2006/customXml';

/// EMU in a centimetre.
const int _cm = 360000;

/// The list items of the drop-down and the combo box, as in the owner's file.
const String _regions =
    '<w:listItem w:displayText="Kuzey" w:value="K"/>'
    '<w:listItem w:displayText="Güney" w:value="G"/>'
    '<w:listItem w:displayText="Doğu" w:value="D"/>';

const String _states =
    '<w:listItem w:displayText="Bekliyor" w:value="bekliyor"/>'
    '<w:listItem w:displayText="Ödendi" w:value="odendi"/>';

/// The `w:sdtPr` children of a control: its title, its tag (none when empty),
/// its id, then [kind], which is what follows `w:id` in the schema.
String _pr(String title, int id, String kind, {String tag = ''}) =>
    '<w:alias w:val="$title"/>${tag.isEmpty ? '' : '<w:tag w:val="$tag"/>'}'
    '<w:id w:val="$id"/>$kind';

/// The `w14:checkbox` of a check box, [checked] or not, with the characters
/// [on] and [off] (hexadecimal) of [font]: Word's own by default.
String _checkBox({
  required bool checked,
  String font = 'MS Gothic',
  String on = '2612',
  String off = '2610',
}) =>
    '<w14:checkbox><w14:checked w14:val="${checked ? 1 : 0}"/>'
    '<w14:checkedState w14:val="$on" w14:font="$font"/>'
    '<w14:uncheckedState w14:val="$off" w14:font="$font"/></w14:checkbox>';

/// The run Word shows a check box with: `☒` or `☐` in MS Gothic.
String _mark({required bool checked}) => templateRun(
  checked ? '☒' : '☐',
  rPr:
      '<w:rFonts w:ascii="MS Gothic" w:eastAsia="MS Gothic" '
      'w:hAnsi="MS Gothic" w:hint="eastAsia"/>',
);

/// A `w:date` of the day [day] (`yyyy-MM-dd`; none when empty), shown by
/// [format] in Turkish.
String _date(String format, [String day = '']) =>
    '<w:date${day.isEmpty ? '' : ' w:fullDate="${day}T00:00:00Z"'}>'
    '<w:dateFormat w:val="$format"/><w:lid w:val="tr-TR"/>'
    '<w:storeMappedDataAs w:val="dateTime"/><w:calendar w:val="gregorian"/>'
    '</w:date>';

/// A run of the prompt [text], in the style of one.
String _prompt(String text) =>
    templateRun(text, rPr: '<w:rStyle w:val="PlaceholderText"/>');

/// A paragraph of the label [label] and [inner].
String _line(String label, [String inner = '']) =>
    templateParagraph('${templateRun(label)}$inner');

String _cell(String content) =>
    '<w:tc><w:tcPr><w:tcW w:w="3024" w:type="dxa"/></w:tcPr>$content</w:tc>';

/// A table of three columns with single borders.
String _table(String rows) {
  const String border = 'w:val="single" w:sz="4" w:space="0" w:color="auto"';
  return '<w:tbl><w:tblPr><w:tblW w:w="9072" w:type="dxa"/><w:tblBorders>'
      '<w:top $border/><w:left $border/><w:bottom $border/>'
      '<w:right $border/><w:insideH $border/><w:insideV $border/>'
      '</w:tblBorders></w:tblPr><w:tblGrid>${'<w:gridCol w:w="3024"/>' * 3}'
      '</w:tblGrid>$rows</w:tbl>';
}

String _row(List<String> cells) => '<w:tr>${cells.join()}</w:tr>';

/// [templateDocx] with the declarations Word writes for what a control holds
/// on the main part's root, the prompt's character style, and the parts
/// [extra] with their relationships [rels] and content types [types].
Uint8List _package({
  required String body,
  required String header,
  Map<String, List<int>> extra = const <String, List<int>>{},
  String rels = '',
  String types = '',
}) {
  final Map<String, Uint8List> parts = readXlsxBytes(
    templateDocx(body: body, header: header, picture: true),
  );
  List<int> edited(String name, String from, String to) {
    final String text = utf8.decode(parts[name]!);
    if (!text.contains(from)) throw StateError('$name holds no "$from".');
    return utf8.encode(text.replaceFirst(from, to));
  }

  return buildZip(<String, List<int>>{
    ...parts,
    'word/document.xml': edited(
      'word/document.xml',
      '<w:document ',
      '<w:document xmlns:mc="http://schemas.openxmlformats.org/'
          'markup-compatibility/2006" xmlns:w14="${Ns.w14}" '
          'xmlns:w15="http://schemas.microsoft.com/office/word/2012/wordml" '
          'mc:Ignorable="w14 w15" ',
    ),
    'word/styles.xml': edited(
      'word/styles.xml',
      '</w:styles>',
      '<w:style w:type="character" w:styleId="PlaceholderText">'
          '<w:name w:val="Placeholder Text"/>'
          '<w:basedOn w:val="DefaultParagraphFont"/>'
          '<w:uiPriority w:val="99"/><w:semiHidden/>'
          '<w:rPr><w:color w:val="666666"/></w:rPr></w:style></w:styles>',
    ),
    'word/_rels/document.xml.rels': edited(
      'word/_rels/document.xml.rels',
      '</Relationships>',
      '$rels</Relationships>',
    ),
    '[Content_Types].xml': edited(
      '[Content_Types].xml',
      '</Types>',
      '$types</Types>',
    ),
    ...extra,
  });
}

/// The document of `d7_controls`: one control of each of the seven kinds
/// that have a value and a repeating section, each told apart
/// by its title, and one in every place a control stands.
///
/// * In sentences: plain text of one line and of two, rich text with a bold
///   word, a checked and an empty check box, a drop-down showing `Güney`, a combo box showing a text that is no item, a date, a
///   picture, a locked text, a prompt, a text tagged `{{firma.unvan}}`, and a
///   control in a control.
/// * `Blok`, around two paragraphs and another block control, `İç blok`.
/// * A table: a control in a cell's sentence, a block control in a cell, one
///   around a cell and a repeating section around a row.
/// * `Bağlı`, bound to `sozlesme/no` of the custom XML part `item1.xml`.
/// * The header's, `Üst bilgi`.
///
/// The body ends in a paragraph.
Uint8List d7ControlsDocx() => _package(
  header: _line(
    'Üst bilgi: ',
    sdt(_pr('Üst bilgi', 1001, '<w:text/>'), templateRun('Üst metin')),
  ),
  body: <String>[
    _line('İçerik denetimleri.'),
    _line(
      'Düz metin: ',
      sdt(
        _pr('Düz metin', -992791735, '<w:text/>', tag: 'duz'),
        templateRun('Kuzey Yapı'),
      ),
    ),
    _line(
      'İki satır: ',
      sdt(
        _pr('İki satır', 1002, '<w:text w:multiLine="1"/>'),
        '<w:r><w:t>Birinci satır</w:t><w:br/><w:t>ikinci satır</w:t></w:r>',
      ),
    ),
    _line(
      'Zengin metin: ',
      sdt(
        _pr('Zengin metin', 1003, ''),
        '${templateRun('Bu kelime ')}${templateRun('kalın', rPr: '<w:b/>')}',
      ),
    ),
    _line(
      'İşaretli kutu: ',
      sdt(
        _pr('İşaretli kutu', 1004, _checkBox(checked: true)),
        _mark(checked: true),
      ),
    ),
    _line(
      'Boş kutu: ',
      sdt(
        _pr('Boş kutu', 1005, _checkBox(checked: false)),
        _mark(checked: false),
      ),
    ),
    _line(
      'Açılır liste: ',
      sdt(
        _pr('Açılır liste', 1007, '<w:dropDownList>$_regions</w:dropDownList>'),
        templateRun('Güney'),
      ),
    ),
    _line(
      'Birleşik kutu: ',
      sdt(
        _pr('Birleşik kutu', 1008, '<w:comboBox>$_regions</w:comboBox>'),
        templateRun('Batı'),
      ),
    ),
    _line(
      'Tarih: ',
      sdt(
        _pr('Tarih', 1009, _date('d MMMM yyyy', '2026-12-15')),
        templateRun('15 Aralık 2026'),
      ),
    ),
    _line(
      'Resim: ',
      sdt(
        _pr('Resim', 1010, '<w:picture/>'),
        placeholderRun(
          id: 21,
          cx: 2 * _cm,
          cy: _cm,
          rId: 'rId14',
          name: 'Resim 1',
          descr: 'Örnek resim',
        ),
      ),
    ),
    _line(
      'Kilitli: ',
      sdt(
        _pr('Kilitli', 1011, '<w:lock w:val="sdtContentLocked"/><w:text/>'),
        templateRun('Değişmez'),
      ),
    ),
    _line(
      'İstem: ',
      sdt(
        _pr('İstem', 1012, '<w:showingPlcHdr/><w:text/>'),
        _prompt('Metin girmek için buraya tıklayın veya dokunun.'),
      ),
    ),
    _line(
      'Etiketli: ',
      sdt(
        _pr('Etiketli', 1013, '<w:text/>', tag: '{{firma.unvan}}'),
        templateRun('Firma adı'),
      ),
    ),
    _line(
      'İç içe: ',
      sdt(
        _pr('Dış', 1014, ''),
        '${templateRun('dışta, ')}'
        '${sdt(_pr('İç', 1015, '<w:text/>'), templateRun('içte'))}',
      ),
    ),
    sdt(
      _pr('Blok', 1016, ''),
      '${_line('Blok birinci paragraf.')}'
      '${sdt(_pr('İç blok', 1017, ''), _line('İç bloğun paragrafı.'))}'
      '${_line('Blok son paragraf.')}',
    ),
    _table(
      '${_row(<String>[_cell(_line('Hücre içinde')), _cell(_line('Önce ', sdt(_pr('Hücre içi', 1018, '<w:text/>'), templateRun('bir')))), _cell('${sdt(_pr('Hücre bloğu', 1019, ''), _line('hücrede blok'))}${_line('ve sonrası')}')])}'
      '${_row(<String>[_cell(_line('Bütün hücre')), sdt(_pr('Bütün hücre', 1020, '<w:text/>'), _cell(_line('iki'))), _cell(_line('yanındaki'))])}'
      '${sdt(_pr('Yinelenen satır', 1021, '<w15:repeatingSection/>'), sdt('<w:id w:val="1022"/><w15:repeatingSectionItem/>', _row(<String>[_cell(_line('Satır')), _cell(_line('üç')), _cell(_line('dört'))])))}',
    ),
    _line(
      'Bağlı: ',
      sdt(
        _pr(
          'Bağlı',
          1023,
          '<w:dataBinding w:prefixMappings="xmlns:s=\'urn:jet-office:sozlesme\'" '
              'w:xpath="/s:sozlesme[1]/s:no[1]" '
              'w:storeItemID="$d7StoreItemId"/><w:text/>',
        ),
        templateRun('2026-17'),
      ),
    ),
    _line('Son.'),
  ].join(),
  types:
      '<Override PartName="/customXml/itemProps1.xml" ContentType='
      '"application/vnd.openxmlformats-officedocument.customXmlProperties+xml"/>',
  rels:
      '<Relationship Id="rId15" Type="$_relType/customXml" '
      'Target="../customXml/item1.xml"/>',
  extra: <String, List<int>>{
    'customXml/item1.xml': utf8.encode(
      '$_xmlDeclaration<sozlesme xmlns="urn:jet-office:sozlesme">'
      '<no>2026-17</no></sozlesme>',
    ),
    'customXml/itemProps1.xml': utf8.encode(
      '$_xmlDeclaration<ds:datastoreItem ds:itemID="$d7StoreItemId" '
      'xmlns:ds="$_customXmlNs"><ds:schemaRefs>'
      '<ds:schemaRef ds:uri="urn:jet-office:sozlesme"/></ds:schemaRefs>'
      '</ds:datastoreItem>',
    ),
    'customXml/_rels/item1.xml.rels': utf8.encode(
      '$_xmlDeclaration<Relationships xmlns="$packageRelsNs">'
      '<Relationship Id="rId1" Type="$_relType/customXmlProps" '
      'Target="itemProps1.xml"/></Relationships>',
    ),
  },
);

/// A document of one empty check box, `Simgeli kutu`, whose marks are Wingdings
/// characters, the one it shows a `w:sym`, as Word writes one. It is no fixture:
/// LibreOffice re-saves the codes `00FE` and `00A8` as `fe` and `a8`, which the
/// Open XML SDK refuses. `tool/write_d7_check.dart` writes it for the owner.
Uint8List d7SymbolDocx() => _package(
  header: _line('Simgeli kutu'),
  body: <String>[
    _line(
      'Simgeli kutu: ',
      sdt(
        _pr(
          'Simgeli kutu',
          1006,
          _checkBox(checked: false, font: 'Wingdings', on: '00FE', off: '00A8'),
        ),
        '<w:r><w:sym w:font="Wingdings" w:char="F0A8"/></w:r>',
      ),
    ),
    _line('Son.'),
  ].join(),
);

/// The body text of `d7_controls` as the model reads it: what a control
/// around a cell or a row holds is not in the table's `rows` and `cells`, so
/// it is not here.
const List<String> d7ControlsText = <String>[
  'İçerik denetimleri.',
  'Düz metin: Kuzey Yapı',
  'İki satır: Birinci satır',
  'ikinci satır',
  'Zengin metin: Bu kelime kalın',
  'İşaretli kutu: ☒',
  'Boş kutu: ☐',
  'Açılır liste: Güney',
  'Birleşik kutu: Batı',
  'Tarih: 15 Aralık 2026',
  'Resim: ',
  'Kilitli: Değişmez',
  'İstem: Metin girmek için buraya tıklayın veya dokunun.',
  'Etiketli: Firma adı',
  'İç içe: dışta, içte',
  'Blok birinci paragraf.',
  'İç bloğun paragrafı.',
  'Blok son paragraf.',
  'Hücre içinde\tÖnce bir\thücrede blok',
  've sonrası',
  'Bütün hücre\tyanındaki',
  'Bağlı: 2026-17',
  'Son.',
];

/// The body text of `d7_controls` as LibreOffice exports and re-saves it: it
/// drops the controls around a cell and a row, so their text is in the table.
final String d7ControlsLibreOfficeText = d7ControlsText
    .join('\n')
    .replaceFirst(
      'Bütün hücre\tyanındaki',
      'Bütün hücre\tiki\tyanındaki\nSatır\tüç\tdört',
    );

/// What the header of `d7_controls` shows.
const List<String> d7ControlsStories = <String>[
  '1 header: Üst bilgi: Üst metin',
];

/// The template of `d7_template` and `d7_template_filled`, a Turkish service
/// form whose controls are placeholders for `fillDocxData()`: each has a value
/// tag as its `w:tag` and shows a prompt.
///
/// * Header: the firm's name in a plain text control.
/// * In sentences: plain and rich text, a date shown as `dd.MM.yyyy`, a
///   drop-down whose value is an item's, a check box, a picture in its box, a
///   text the data lacks (`{{yok}}`), a `MERGEFIELD` of a date with slashes,
///   and a rich text control left empty by a section removed in it.
/// * A table whose second row repeats `gorevler`, with a text, a drop-down
///   and a check box per task.
/// * `Açıklama`, a rich text control around two paragraphs with tags in them.
///
/// The body ends in a paragraph.
Uint8List d7Template() => _package(
  header: _line(
    'Servis formu: ',
    sdt(
      _pr('Firma', 2001, '<w:showingPlcHdr/><w:text/>', tag: '{{firma.unvan}}'),
      _prompt('Firma'),
    ),
  ),
  body: <String>[
    _line('Servis formu'),
    _line(
      'Müşteri: ',
      sdt(
        _pr(
          'Müşteri',
          2002,
          '<w:showingPlcHdr/><w:text/>',
          tag: '{{musteri.ad}}',
        ),
        _prompt('Müşterinin adı'),
      ),
    ),
    _line(
      'Adres: ',
      sdt(
        _pr('Adres', 2003, '<w:showingPlcHdr/>', tag: '{{firma.adres}}'),
        _prompt('Adres'),
      ),
    ),
    _line(
      'Tarih: ',
      sdt(
        _pr(
          'Tarih',
          2004,
          '<w:showingPlcHdr/>${_date('dd.MM.yyyy')}',
          tag: '{{tarih}}',
        ),
        _prompt('Tarih seçin'),
      ),
    ),
    _line(
      'Durum: ',
      sdt(
        _pr(
          'Durum',
          2005,
          '<w:showingPlcHdr/><w:dropDownList>$_states</w:dropDownList>',
          tag: '{{durum}}',
        ),
        _prompt('Bir öğe seçin'),
      ),
    ),
    _line(
      'Onay: ',
      sdt(
        _pr('Onay', 2006, _checkBox(checked: false), tag: '{{onay}}'),
        _mark(checked: false),
      ),
    ),
    _line(
      'İmza: ',
      sdt(
        _pr('İmza', 2007, '<w:showingPlcHdr/><w:picture/>', tag: '{{imza}}'),
        placeholderRun(
          id: 31,
          cx: 2 * _cm,
          cy: 2 * _cm,
          rId: 'rId14',
          name: 'Resim 1',
        ),
      ),
    ),
    _line(
      'Eksik: ',
      sdt(
        _pr('Eksik', 2008, '<w:showingPlcHdr/><w:text/>', tag: '{{yok}}'),
        _prompt('Verisi olmayan alan'),
      ),
    ),
    _line(
      'Birleştirme alanı: ',
      complexMergeField(r' MERGEFIELD Tarih \@ "dd/MM/yyyy" ', '«Tarih»'),
    ),
    _line(
      'İndirim: ',
      sdt(
        _pr('İndirim', 2009, ''),
        templateRun('{{#iskonto}}İndirim uygulandı.{{/iskonto}}'),
      ),
    ),
    _table(
      '${_row(<String>[
        for (final String t in <String>['Görev', 'Durum', 'Onay']) _cell(_line(t)),
      ])}'
      '${_row(<String>[_cell(_line('{{#gorevler}}', sdt(_pr('Görev', 2010, '<w:showingPlcHdr/><w:text/>', tag: '{{ad}}'), _prompt('Görev')))), _cell(templateParagraph(sdt(_pr('Görev durumu', 2011, '<w:showingPlcHdr/><w:dropDownList>$_states</w:dropDownList>', tag: '{{durum}}'), _prompt('Bir öğe seçin')))), _cell(templateParagraph('${sdt(_pr('Görev onayı', 2012, _checkBox(checked: false), tag: '{{onay}}'), _mark(checked: false))}${templateRun('{{/gorevler}}')}'))])}',
    ),
    sdt(
      _pr('Açıklama', 2013, ''),
      '${_line('Sayın {{musteri.ad}}, toplam {{tutar:#,##0.00}} TL tutarındadır.')}'
      '${_line('Bu kutu bir içerik denetimidir.')}',
    ),
    _line('Son.'),
  ].join(),
);

/// The body text of `d7_template`.
const List<String> d7TemplateText = <String>[
  'Servis formu',
  'Müşteri: Müşterinin adı',
  'Adres: Adres',
  'Tarih: Tarih seçin',
  'Durum: Bir öğe seçin',
  'Onay: ☐',
  'İmza: ',
  'Eksik: Verisi olmayan alan',
  'Birleştirme alanı: «Tarih»',
  'İndirim: {{#iskonto}}İndirim uygulandı.{{/iskonto}}',
  'Görev\tDurum\tOnay',
  '{{#gorevler}}Görev\tBir öğe seçin\t☐{{/gorevler}}',
  'Sayın {{musteri.ad}}, toplam {{tutar:#,##0.00}} TL tutarındadır.',
  'Bu kutu bir içerik denetimidir.',
  'Son.',
];

/// What the header of `d7_template` shows.
const List<String> d7TemplateStories = <String>[
  '1 header: Servis formu: Firma',
];

/// The body text of `d7_template_filled`: the template filled with
/// `fillDocxData()` in Turkish.
const List<String> d7TemplateFilledText = <String>[
  'Servis formu',
  'Müşteri: Ayşe Yılmaz',
  'Adres: Atatürk Bulvarı No: 1, Çankaya / Ankara',
  'Tarih: 14.11.2026',
  'Durum: Ödendi',
  'Onay: ☒',
  'İmza: ',
  'Eksik: Verisi olmayan alan',
  'Birleştirme alanı: 14/11/2026',
  'İndirim: ',
  'Görev\tDurum\tOnay',
  'Keşif\tÖdendi\t☒',
  'Teslimat\tBekliyor\t☐',
  'Sayın Ayşe Yılmaz, toplam 1.234,56 TL tutarındadır.',
  'Bu kutu bir içerik denetimidir.',
  'Son.',
];

/// What the header of `d7_template_filled` shows.
const List<String> d7TemplateFilledStories = <String>[
  '1 header: Servis formu: Acme A.Ş.',
];
