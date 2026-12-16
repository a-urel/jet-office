/// The fixtures of milestone D7 (content controls, decision 0030): a document
/// with each of the seven control kinds that have a value, and a control in
/// every place one stands (`d7_controls`), the controls
/// the model makes, each kind as made and edited (`d7_built`), and a Turkish
/// form whose controls are template placeholders, unfilled and filled
/// (`d7_template`, `d7_template_filled`).
///
/// New in jet_office. Every control is told apart by its title and its text,
/// never by its colour (the owner's Word check). No fixture ends in a table
/// (`docxFixtures()` says why).
library;

import 'package:jet_office/jet_office.dart';

import '../../tool/src/fill_data.dart';
import '../docx/support/d7_documents.dart';
import 'docx_fixture.dart';

/// The D7 fixtures, in a fixed order.
List<DocxFixture> d7Fixtures() => <DocxFixture>[
  DocxFixture(
    'd7_controls',
    d7ControlsText.join('\n'),
    () => DocxDocument.open(d7ControlsDocx()).save(),
    libreOfficeText: d7ControlsLibreOfficeText,
    resavedText: d7ControlsLibreOfficeText,
    headerFooterText: d7ControlsStories.join('\n'),
  ),
  DocxFixture(
    'd7_built',
    d7BuiltText.join('\n'),
    () => _built().save(),
    headerFooterText: d7BuiltStories.join('\n'),
  ),
  DocxFixture(
    'd7_template',
    d7TemplateText.join('\n'),
    () => DocxDocument.open(d7Template()).save(),
    headerFooterText: d7TemplateStories.join('\n'),
  ),
  DocxFixture(
    'd7_template_filled',
    d7TemplateFilledText.join('\n'),
    () => DocxTemplate(d7Template()).fill(
      fillDocxData(),
      options: const DocxTemplateOptions(locale: FormatLocale.trTR),
    ),
    headerFooterText: d7TemplateFilledStories.join('\n'),
    expectedWarnings: const <DocxWarningCode, int>{
      DocxWarningCode.templateValueMissing: 1,
    },
  ),
];

/// The body text of `d7_built`: each kind of control as made, then as edited.
const List<String> d7BuiltText = <String>[
  'Kitaplığın denetimleri.',
  'Düz metin: ilk metin',
  'Düz metin, değişmiş: birinci satır',
  'ikinci satır',
  'Zengin metin: zengin',
  'Zengin metin, değişmiş: yeni metin',
  'Kutu: ☐',
  'Kutu, değişmiş: ☒',
  'Liste: Seçenek A',
  'Liste, değişmiş: Seçenek B',
  'Birleşik kutu: Seçenek A',
  'Birleşik kutu, değişmiş: listede yok',
  'Tarih: 16 Aralık 2026',
  'Tarih, değişmiş: 1 Ocak 2027',
  'Kutunun ilk paragrafı',
  'Kutuya eklenen paragraf',
  'A1\tB1',
  'Tablodan sonra',
  // A cell ends in a paragraph, so the model adds one after the control.
  'Hücre\tHücredeki denetim',
  '',
  'Son.',
];

/// What the header of `d7_built` shows.
const List<String> d7BuiltStories = <String>['1 header: Üst bilgi denetimi'];

List<DocxContentControlItem> _items() => <DocxContentControlItem>[
  const DocxContentControlItem('Seçenek A', value: 'a'),
  const DocxContentControlItem('Seçenek B', value: 'b'),
];

/// `d7_built`: two controls of each kind `DocxParagraph.addContentControl`
/// takes, the second edited through its setters; a block control of the body
/// with a paragraph and a table added in it; and one in a cell and one in the
/// header.
DocxDocument _built() {
  final DocxDocument doc = DocxDocument();
  final DocxBody body = doc.body..removeBlockAt(0);
  body.addParagraph('Kitaplığın denetimleri.');
  void pair(
    String label,
    DocxNewContentControl control,
    void Function(DocxContentControl) edit,
  ) {
    body.addParagraph('$label: ').addContentControl(control);
    edit(body.addParagraph('$label, değişmiş: ').addContentControl(control));
  }

  pair(
    'Düz metin',
    DocxNewContentControl.plainText('ilk metin', title: 'Düz', tag: 'duz'),
    (DocxContentControl c) => c.setText('birinci satır\nikinci satır'),
  );
  pair(
    'Zengin metin',
    DocxNewContentControl.richText('zengin', title: 'Zengin'),
    (DocxContentControl c) => c
      ..setText('yeni metin')
      ..title = 'Zengin, yeni',
  );
  pair(
    'Kutu',
    DocxNewContentControl.checkBox(title: 'Kutu'),
    (DocxContentControl c) => c.isChecked = true,
  );
  pair(
    'Liste',
    DocxNewContentControl.dropDownList(_items(), selected: 'a', title: 'Liste'),
    (DocxContentControl c) => c.selectItem('b'),
  );
  pair(
    'Birleşik kutu',
    DocxNewContentControl.comboBox(
      _items(),
      text: 'Seçenek A',
      title: 'Birleşik',
    ),
    (DocxContentControl c) => c.setText('listede yok'),
  );
  pair(
    'Tarih',
    DocxNewContentControl.date(
      DateTime(2026, 12, 16),
      format: 'd MMMM yyyy',
      language: 'tr-TR',
      title: 'Tarih',
    ),
    (DocxContentControl c) => c.setDate(DateTime(2027)),
  );
  final DocxBlockContentControl block = body.addContentControl(
    text: 'Kutunun ilk paragrafı',
    title: 'Blok',
  )..addParagraph('Kutuya eklenen paragraf');
  block.addTable(columns: 2).addRow(<String?>['A1', 'B1']);
  block.addParagraph('Tablodan sonra');
  final DocxTable table = body.addTable(columns: 2)
    ..addRow(<String?>['Hücre', null]);
  final DocxTableCell cell = table.rows.single.cells.last;
  cell.addContentControl(text: 'Hücredeki denetim', title: 'Hücre');
  cell.removeBlockAt(0);
  body.addParagraph('Son.');
  doc.sections.single.header.addContentControl(
    text: 'Üst bilgi denetimi',
    title: 'Üst bilgi',
  );
  return doc;
}
