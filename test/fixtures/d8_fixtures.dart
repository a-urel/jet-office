/// The fixtures of milestone D8 (tables of contents, decision 0032): the
/// tables the library makes (`d8_contents`), tables as Word for Mac writes them
/// (`d8_contents_word`), and a Turkish contract template whose headings hold
/// tags, repeat and go, unfilled and filled (`d8_template`,
/// `d8_template_filled`).
///
/// New in jet_office. No fixture ends in a table (`docxFixtures()` says why).
library;

import 'package:jet_office/jet_office.dart';

import '../../tool/src/fill_data.dart';
import '../docx/support/d8_documents.dart';
import 'docx_fixture.dart';

/// The D8 fixtures, in a fixed order.
List<DocxFixture> d8Fixtures() => <DocxFixture>[
  DocxFixture(
    'd8_contents',
    d8ContentsText.join('\n'),
    () => _contents().save(),
    headerFooterText: d8ContentsStories.join('\n'),
  ),
  DocxFixture(
    'd8_contents_word',
    d8ContentsWordText.join('\n'),
    () => DocxDocument.open(d8ContentsWordDocx()).save(),
    headerFooterText: d8Stories.join('\n'),
  ),
  DocxFixture(
    'd8_template',
    d8TemplateText.join('\n'),
    () => DocxDocument.open(d8Template()).save(),
    headerFooterText: d8Stories.join('\n'),
  ),
  DocxFixture(
    'd8_template_filled',
    d8TemplateFilledText.join('\n'),
    () => DocxTemplate(d8Template()).fill(
      fillDocxData(),
      options: const DocxTemplateOptions(locale: FormatLocale.trTR),
    ),
    headerFooterText: d8Stories.join('\n'),
  ),
];

/// The text of `d8_contents`: the entries end in the tab before a page number
/// only Word knows.
const List<String> d8ContentsText = <String>[
  'Kitaplığın yaptığı tablolar.',
  'İçindekiler',
  'Giriş\t',
  'Amaç\t',
  'Ayrıntı\t',
  'Kapsam\t',
  'Sorumluluklar\t',
  'Ekler\t',
  '',
  'Giriş',
  'Girişin metni.',
  'Amaç',
  'Ayrıntı',
  'Kapsam',
  'Sorumluluklar',
  'Dikey bölümün sonu.',
  'Yatay sayfanın tablosu:',
  'Giriş\t',
  'Kapsam\t',
  'Ekler\t',
  '',
  'Ekler',
  'Son.',
];

/// What the footers of `d8_contents` show: the second section inherits the
/// first one's.
const List<String> d8ContentsStories = <String>[
  '1 footer: Sayfa {PAGE}',
  '2 footer: Sayfa {PAGE}',
];

/// `d8_contents`: headings of three levels over two sections, the second on a
/// landscape page, with a titled table of all levels on the first page and one
/// of level 1 alone on the landscape page, whose page numbers stand at that
/// page's right margin.
DocxDocument _contents() {
  final DocxDocument doc = DocxDocument();
  final DocxBody body = doc.body..removeBlockAt(0);
  void heading(String text, DocxBuiltInStyle style, {bool newPage = false}) {
    final DocxParagraph p = body.addParagraph(text)
      ..style = doc.styles.ensure(style);
    if (newPage) p.properties.pageBreakBefore = true;
  }

  body.addParagraph('Kitaplığın yaptığı tablolar.');
  heading('Giriş', DocxBuiltInStyle.heading1, newPage: true);
  body.addParagraph('Girişin metni.');
  heading('Amaç', DocxBuiltInStyle.heading2);
  heading('Ayrıntı', DocxBuiltInStyle.heading3);
  heading('Kapsam', DocxBuiltInStyle.heading1, newPage: true);
  heading('Sorumluluklar', DocxBuiltInStyle.heading2);
  body.addParagraph('Dikey bölümün sonu.');
  doc.sections.single.footer.addParagraph('Sayfa ').addField(DocxField.page());
  body.addSection().pageSize = DocxPageSize.a4(landscape: true);
  body.addParagraph('Yatay sayfanın tablosu:');
  final int second = body.blocks.length;
  heading('Ekler', DocxBuiltInStyle.heading1);
  body
    ..addParagraph('Son.')
    ..insertTableOfContents(second, maxLevel: 1)
    ..insertTableOfContents(1, title: 'İçindekiler');
  return doc;
}
