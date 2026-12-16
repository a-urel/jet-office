/// Writes the files of D8, the DOCX table of contents, which the owner opens
/// in Word for Mac, to a directory that is created.
///
/// ```bash
/// dart run tool/write_d8_check.dart build/d8
/// dart run tool/write_d8_check.dart --probe build/d8-probe
/// dart run tool/write_d8_check.dart --start build/d8-start
/// ```
///
/// With a directory alone it writes the files of D8's Word check
/// ([writeD8Check]): the four `d8_*` fixtures, and from the owner's files with
/// a contents table, `contents_reference.docx` and `long.docx`, each saved
/// unchanged and, as `<name>_updated.docx`, with its first heading renamed, a
/// heading added on a page of its own at the end, the table updated and Word
/// asked to fill in the page numbers. A file that is not there is named and
/// left out. The steps are in `docs/word-checks.md`, "D8" (Turkish).
///
/// `--start` writes `contents_start.docx`, a document of headings in which the
/// owner has Word put its automatic contents table ([writeD8Start]). `--probe`
/// writes the six probe files, which the rest of this comment is about.
///
/// The library computes no page number, so a contents table it writes needs
/// Word to fill them in. Two marks ask Word to do that when it opens a
/// document. The six files differ only in those marks, a lock and their first
/// line, which names the file:
///
/// - `deneme_1.docx` (`Deneme 1`): neither mark.
/// - `deneme_2.docx` (`Deneme 2`): `w:updateFields` in the settings part,
///   which asks for every field of the document.
/// - `deneme_3.docx` (`Deneme 3`): `w:dirty` on the `TOC` field's `begin`,
///   which asks for that field alone.
/// - `deneme_4.docx` (`Deneme 4`): both.
/// - `deneme_5.docx` (`Deneme 5`): `w:dirty` on each entry's `PAGEREF`
///   field and not on the `TOC` field, so only the page numbers are asked
///   for.
/// - `deneme_6.docx` (`Deneme 6`): `w:updateFields`, with the `TOC` field
///   locked (`w:fldLock`), so that Word may leave the table alone and still
///   fill in the page numbers.
///
/// The owner opened 2 and 3 on 2026-12-16: Word asks twice, once for the
/// document and once for the table, and at every open until the document is
/// changed and saved. 5 and 6 look for a way around the second question and
/// the repeated one.
///
/// Each has a contents table of three entries with empty `PAGEREF` results,
/// as the library will write them, then three headings, each on a page of its
/// own: 2, 3 and 4. The third heading has an automatic list number, `Madde
/// 1.`, which its entry lacks: if it appears there, Word has rebuilt the
/// entries and not only their page numbers.
///
/// Their parts are written by hand, not by the model, so the answer does not
/// depend on code that waits for it. The steps are in `docs/word-checks.md`,
/// "D8 probe" (Turkish); the results go there too, from the owner only. Run
/// from the repository root. Exit code 2 on unusable arguments, 1 on any
/// error.
///
/// Not ported from Quds; written for jet_office.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/opc/ooxml.dart';

import '../test/fixtures/d8_fixtures.dart';
import '../test/fixtures/docx_fixture.dart';
import '../test/xlsx/read/support/zip_builder.dart';

/// The folder of the owner's Word files.
const String _ownerFolder = 'test/fixtures/owner/docx';

/// The owner's files that have a contents table: D8's reference file and the
/// long document.
const List<String> contentsFiles = <String>[
  'contents_reference.docx',
  'long.docx',
];

/// What the first heading of an updated file has after its old text.
const String renamedSuffix = ' (yeni ad)';

/// The heading added at the end of an updated file.
const String addedHeading = 'Eklenen başlık';

void main(List<String> args) {
  exitCode = runD8Check(args, out: stdout, err: stderr);
}

/// Runs the tool with [args], printing each file written to [out] and
/// problems to [err]; returns the exit code. [ownerDir] is where the owner's
/// Word files are looked for.
int runD8Check(
  List<String> args, {
  required StringSink out,
  required StringSink err,
  String ownerDir = _ownerFolder,
}) {
  final bool usable = switch (args) {
    [final String dir] => !dir.startsWith('-'),
    ['--probe' || '--start', _] => true,
    _ => false,
  };
  if (!usable) {
    err.writeln(
      'usage: dart run tool/write_d8_check.dart [--probe|--start] <outDir>',
    );
    return 2;
  }
  try {
    switch (args.first) {
      case '--probe':
        writeD8Probe(args.last).forEach(out.writeln);
      case '--start':
        out.writeln(writeD8Start(args.last));
      default:
        writeD8Check(args.single, ownerDir: ownerDir).forEach(out.writeln);
        for (final String name in contentsFiles) {
          if (File('$ownerDir/$name').existsSync()) continue;
          out.writeln('no owner contents file: $ownerDir/$name is not there');
        }
    }
  } on Object catch (e) {
    err.writeln('write_d8_check failed: $e');
    return 1;
  }
  return 0;
}

/// Writes the files of the Word check to [dir], the owner's under `owner/`,
/// and returns their paths, in the order of the library comment.
List<String> writeD8Check(String dir, {String ownerDir = _ownerFolder}) {
  final List<String> paths = <String>[
    for (final DocxFixture f in d8Fixtures())
      _save('$dir/${f.name}.docx', f.build().bytes),
  ];
  for (final String name in contentsFiles) {
    final File file = File('$ownerDir/$name');
    if (!file.existsSync()) continue;
    final Uint8List bytes = file.readAsBytesSync();
    final String stem = name.substring(0, name.length - '.docx'.length);
    paths
      ..add(_save('$dir/owner/$name', DocxDocument.open(bytes).save().bytes))
      ..add(_save('$dir/owner/${stem}_updated.docx', _updated(name, bytes)));
  }
  return paths;
}

/// The owner's file [name] ([bytes]) with its first heading renamed, a heading
/// added, its contents table updated and Word asked for the page numbers.
Uint8List _updated(String name, Uint8List bytes) {
  final DocxDocument doc = DocxDocument.open(bytes);
  final String style = doc.styles.ensure(DocxBuiltInStyle.heading1);
  final DocxRun last = doc.body.blocks
      .whereType<DocxParagraph>()
      .firstWhere((DocxParagraph p) => p.style == style)
      .inlines
      .whereType<DocxRun>()
      .last;
  last.text = '${last.text}$renamedSuffix';
  (doc.body.addParagraph(
    addedHeading,
  )..style = style).properties.pageBreakBefore = true;
  if (!doc.body.tablesOfContents.single.updateEntries()) {
    throw StateError('$name: the contents table did not change');
  }
  doc.updateFieldsOnOpen = true;
  return doc.save().bytes;
}

String _save(String path, Uint8List bytes) {
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);
  return path;
}

/// Writes the six probe files to [dir] and returns their paths, in the order
/// of the library comment.
List<String> writeD8Probe(String dir) {
  Directory(dir).createSync(recursive: true);
  return <String>[
    for (final (int i, _Marks marks) in _marks.indexed)
      _write('$dir/deneme_${i + 1}.docx', _entries('Deneme ${i + 1}', marks)),
  ];
}

/// Writes `contents_start.docx` to [dir] and returns its path.
///
/// The first paragraph is empty, for the table. Under it stand the headings
/// whose place in Word's table is to be seen: levels 1 to 3, one with a line
/// break, an empty one, one in a table cell and one in a custom style that has
/// its outline level from `heading 2` alone. The document has no style of a
/// contents table, so Word adds its own.
String writeD8Start(String dir) {
  final DocxDocument doc = DocxDocument();
  final String h1 = doc.styles.ensure(DocxBuiltInStyle.heading1);
  final String h2 = doc.styles.ensure(DocxBuiltInStyle.heading2);
  final String h3 = doc.styles.ensure(DocxBuiltInStyle.heading3);
  doc.styles.add(
    DocxStyle(
      type: DocxStyleType.paragraph,
      id: 'OzelBaslik',
      name: 'Özel Başlık',
      basedOn: h2,
      quickFormat: true,
    ),
  );
  final DocxBody body = doc.body;
  while (body.blocks.isNotEmpty) {
    body.removeBlockAt(0);
  }
  body.addParagraph();
  body.addParagraph('Giriş').style = h1;
  body.addParagraph('Amaç').style = h2;
  body.addParagraph('Ayrıntı').style = h3;
  body.addParagraph('İki satırlı\nbaşlık').style = h1;
  body.addParagraph().style = h1;
  final DocxTable table = body.addTable(columns: 1)
    ..addRow(<String>['Tablodaki başlık']);
  (table.rows.single.cells.single.blocks.single as DocxParagraph).style = h2;
  body.addParagraph('Özel stilli başlık').style = 'OzelBaslik';
  body.addParagraph('Son');
  Directory(dir).createSync(recursive: true);
  final String path = '$dir/contents_start.docx';
  File(path).writeAsBytesSync(doc.save().bytes);
  return path;
}

/// What one file asks of Word: `w:updateFields` in the settings, `w:dirty`
/// on the `TOC` field, `w:dirty` on each `PAGEREF` field, and `w:fldLock` on
/// the `TOC` field.
typedef _Marks = ({
  bool updateFields,
  bool tocDirty,
  bool pagesDirty,
  bool tocLocked,
});

/// The marks of each file, in order.
final List<_Marks> _marks = <_Marks>[
  _with(),
  _with(updateFields: true),
  _with(tocDirty: true),
  _with(updateFields: true, tocDirty: true),
  _with(pagesDirty: true),
  _with(updateFields: true, tocLocked: true),
];

_Marks _with({
  bool updateFields = false,
  bool tocDirty = false,
  bool pagesDirty = false,
  bool tocLocked = false,
}) => (
  updateFields: updateFields,
  tocDirty: tocDirty,
  pagesDirty: pagesDirty,
  tocLocked: tocLocked,
);

/// The headings, each with its bookmark.
const List<(String, String)> _headings = <(String, String)>[
  ('Birinci başlık', '_Toc100000001'),
  ('İkinci başlık', '_Toc100000002'),
  ('Üçüncü başlık', '_Toc100000003'),
];

String _write(String path, Map<String, String> parts) {
  File(path).writeAsBytesSync(
    buildZip(<String, List<int>>{
      for (final MapEntry<String, String> part in parts.entries)
        part.key: utf8.encode(part.value),
    }),
  );
  return path;
}

const String _xml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';

Map<String, String> _entries(String title, _Marks marks) => <String, String>{
  '[Content_Types].xml':
      '$_xml<Types xmlns="http://schemas.openxmlformats.org/package/2006/'
      'content-types">'
      '<Default Extension="rels" ContentType="${ContentType.relationships}"/>'
      '<Override PartName="/word/document.xml" '
      'ContentType="${ContentType.wmlDocument}"/>'
      '<Override PartName="/word/styles.xml" '
      'ContentType="${ContentType.wmlStyles}"/>'
      '<Override PartName="/word/settings.xml" '
      'ContentType="${ContentType.wmlSettings}"/>'
      '<Override PartName="/word/numbering.xml" '
      'ContentType="${ContentType.wmlNumbering}"/>'
      '</Types>',
  '_rels/.rels': _relationships(<(String, String)>[
    (RelType.officeDocument, 'word/document.xml'),
  ]),
  'word/_rels/document.xml.rels': _relationships(<(String, String)>[
    (RelType.styles, 'styles.xml'),
    (RelType.settings, 'settings.xml'),
    (RelType.numbering, 'numbering.xml'),
  ]),
  'word/document.xml': _document(title, marks),
  'word/styles.xml': _styles,
  'word/settings.xml':
      '$_xml<w:settings xmlns:w="${Ns.w}">'
      '${marks.updateFields ? '<w:updateFields w:val="true"/>' : ''}'
      // Without it Word opens the file in compatibility mode.
      '<w:compat><w:compatSetting w:name="compatibilityMode" '
      'w:uri="http://schemas.microsoft.com/office/word" w:val="15"/>'
      '</w:compat></w:settings>',
  'word/numbering.xml': _numbering,
};

String _relationships(List<(String, String)> targets) =>
    '$_xml<Relationships xmlns="${Ns.packageRel}">'
    '${<String>[for (final (int i, (String type, String target)) in targets.indexed) //
    '<Relationship Id="rId${i + 1}" Type="$type" Target="$target"/>'].join()}'
    '</Relationships>';

String _mark(String type, {bool dirty = false, bool locked = false}) =>
    '<w:r><w:fldChar w:fldCharType="$type"'
    '${locked ? ' w:fldLock="true"' : ''}${dirty ? ' w:dirty="true"' : ''}/>'
    '</w:r>';

String _instruction(String text) =>
    '<w:r><w:instrText xml:space="preserve">$text</w:instrText></w:r>';

/// The main part: the title line, the contents table, whose field ends in a
/// paragraph of its own as Word writes it, and the headings.
String _document(String title, _Marks marks) {
  final StringBuffer b = StringBuffer()
    ..write('$_xml<w:document xmlns:w="${Ns.w}"><w:body>')
    ..write('<w:p><w:r><w:t>$title</w:t></w:r></w:p>');
  for (final (int i, (String text, String bookmark)) in _headings.indexed) {
    b.write('<w:p><w:pPr><w:pStyle w:val="TOC1"/></w:pPr>');
    if (i == 0) {
      b
        ..write(_mark('begin', dirty: marks.tocDirty, locked: marks.tocLocked))
        ..write(_instruction(r' TOC \o "1-3" \h \z \u '))
        ..write(_mark('separate'));
    }
    b
      ..write('<w:hyperlink w:anchor="$bookmark" w:history="1">')
      ..write('<w:r><w:rPr><w:rStyle w:val="Hyperlink"/></w:rPr>')
      ..write('<w:t>$text</w:t></w:r><w:r><w:tab/></w:r>')
      ..write(_mark('begin', dirty: marks.pagesDirty))
      ..write(_instruction(' PAGEREF $bookmark \\h '))
      ..write(_mark('separate'))
      ..write(_mark('end'))
      ..write('</w:hyperlink></w:p>');
  }
  b.write('<w:p>${_mark('end')}</w:p>');
  for (final (int i, (String text, String bookmark)) in _headings.indexed) {
    b
      ..write('<w:p><w:pPr><w:pStyle w:val="Heading1"/><w:pageBreakBefore/>')
      ..write(
        i == _headings.length - 1
            ? '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr>'
            : '',
      )
      ..write('</w:pPr><w:bookmarkStart w:id="$i" w:name="$bookmark"/>')
      ..write('<w:r><w:t>$text</w:t></w:r><w:bookmarkEnd w:id="$i"/></w:p>');
  }
  b.write(
    '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
    '<w:pgMar w:top="1417" w:right="1417" w:bottom="1417" w:left="1417" '
    'w:header="708" w:footer="708" w:gutter="0"/></w:sectPr>'
    '</w:body></w:document>',
  );
  return b.toString();
}

/// Word's built-in styles the document uses, with the tab of an entry at the
/// text width less 10 twips.
const String _styles =
    '$_xml<w:styles xmlns:w="${Ns.w}">'
    '<w:docDefaults><w:rPrDefault><w:rPr>'
    '<w:rFonts w:ascii="Arial" w:hAnsi="Arial" w:cs="Arial"/>'
    '<w:sz w:val="24"/><w:szCs w:val="24"/><w:lang w:val="tr-TR"/>'
    '</w:rPr></w:rPrDefault></w:docDefaults>'
    '<w:style w:type="paragraph" w:default="1" w:styleId="Normal">'
    '<w:name w:val="Normal"/><w:qFormat/></w:style>'
    '<w:style w:type="character" w:default="1" '
    'w:styleId="DefaultParagraphFont">'
    '<w:name w:val="Default Paragraph Font"/><w:uiPriority w:val="1"/>'
    '<w:semiHidden/></w:style>'
    '<w:style w:type="paragraph" w:styleId="Heading1">'
    '<w:name w:val="heading 1"/><w:basedOn w:val="Normal"/>'
    '<w:next w:val="Normal"/><w:uiPriority w:val="9"/><w:qFormat/>'
    '<w:pPr><w:keepNext/><w:spacing w:before="240" w:after="120"/>'
    '<w:outlineLvl w:val="0"/></w:pPr>'
    '<w:rPr><w:b/><w:sz w:val="36"/></w:rPr></w:style>'
    '<w:style w:type="paragraph" w:styleId="TOC1">'
    '<w:name w:val="toc 1"/><w:basedOn w:val="Normal"/>'
    '<w:next w:val="Normal"/><w:autoRedefine/><w:uiPriority w:val="39"/>'
    '<w:unhideWhenUsed/><w:pPr><w:tabs>'
    '<w:tab w:val="right" w:leader="dot" w:pos="9062"/></w:tabs>'
    '<w:spacing w:after="100"/></w:pPr></w:style>'
    '<w:style w:type="character" w:styleId="Hyperlink">'
    '<w:name w:val="Hyperlink"/><w:basedOn w:val="DefaultParagraphFont"/>'
    '<w:uiPriority w:val="99"/><w:unhideWhenUsed/>'
    '<w:rPr><w:u w:val="single"/></w:rPr></w:style>'
    '</w:styles>';

/// One list, `Madde 1.`, for the third heading.
const String _numbering =
    '$_xml<w:numbering xmlns:w="${Ns.w}">'
    '<w:abstractNum w:abstractNumId="0">'
    '<w:multiLevelType w:val="singleLevel"/>'
    '<w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/>'
    '<w:lvlText w:val="Madde %1."/><w:lvlJc w:val="left"/>'
    '<w:pPr><w:ind w:left="1701" w:hanging="1701"/></w:pPr></w:lvl>'
    '</w:abstractNum>'
    '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>'
    '</w:numbering>';
