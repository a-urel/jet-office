/// Test helper: random documents around one table of contents (plan D8, Task
/// 3.3), for `DocxTableOfContents.updateEntries`.
///
/// New in jet_office. A `TOC` field spreads over paragraphs that may hold text
/// before and after it, halves of bookmarks whose other half is elsewhere,
/// section breaks, controls and tables; making its entries anew must leave all
/// of that as it was. [contentsCases] builds such bodies at random, well formed
/// and stored, so a seed gives the same ones on the VM and in a browser, and
/// [exerciseContents] updates one and checks what it left.
///
/// The document says itself what to expect. A text outside the field reads
/// `x<n>y`, one inside it `i<n>`; the name of a bookmark ends in where its
/// start and its end stand: `b` before the field, `i` in it, `a` after it, `-`
/// for a bookmark that never ends.
library;

import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart' show changeLogOf;
import 'package:jet_office/src/opc/change_log.dart';
import 'package:jet_office/src/opc/ooxml.dart' show Ns;

import '../../../tool/src/part_compare.dart';
import '../../support/fuzz_mutations.dart';
import 'content_control_documents.dart' show mainXml;
import 'docx_fuzz.dart' show docxRebuildStored;
import 'localized_document.dart';
import 'styles_documents.dart';

/// What [exerciseContents] found.
enum ContentsOutcome {
  /// The entries were made anew and everything else kept.
  updated,

  /// They were right already.
  unchanged,

  /// The table says it cannot be updated (`canUpdate`).
  refused,
}

/// The [count] documents of [seed].
Iterable<FuzzCase> contentsCases(int seed, int count) sync* {
  final Xorshift32 random = Xorshift32(seed);
  for (int index = 0; index < count; index++) {
    final _Body body = _Body(random)..write();
    yield (
      seed: seed,
      index: index,
      mutation: 'contents ${body.shape}',
      bytes: docxRebuildStored(
        docxWithStyles(
          document:
              '<w:document xmlns:w="${Ns.w}"><w:body>${body.xml}'
              '<w:p><w:r><w:t>Son</w:t></w:r></w:p>'
              '<w:sectPr>${_page(11906, 16838)}</w:sectPr>'
              '</w:body></w:document>',
          styles: _styles,
        ),
      ),
    );
  }
}

final String _styles = stylesXmlOf(<String>[
  styleXml('paragraph', 'Normal', 'Normal', attributes: ' w:default="1"'),
  for (int i = 1; i <= 2; i++)
    styleXml(
      'paragraph',
      'Balk$i',
      'heading $i',
      children: '<w:pPr><w:outlineLvl w:val="${i - 1}"/></w:pPr>',
    ),
  styleXml('paragraph', 'T1', 'toc 1'),
  styleXml('paragraph', 'T2', 'toc 2'),
]);

String _page(int width, int height, [String attributes = '']) =>
    '<w:pgSz w:w="$width" w:h="$height"$attributes/>'
    '<w:pgMar w:top="1417" w:right="1417" w:bottom="1417" w:left="1417" '
    'w:header="708" w:footer="708" w:gutter="0"/>';

final String _break =
    '<w:sectPr>${_page(16838, 11906, ' w:orient="landscape"')}</w:sectPr>';

const String _tabs =
    '<w:tabs><w:tab w:val="left" w:pos="440"/>'
    '<w:tab w:val="right" w:leader="dot" w:pos="5000"/></w:tabs>';

String _run(String content) => '<w:r>$content</w:r>';

String _text(String text) => _run('<w:t>$text</w:t>');

String _mark(String type) => _run('<w:fldChar w:fldCharType="$type"/>');

String _field(String instruction) =>
    '${_mark('begin')}'
    '${_run('<w:instrText xml:space="preserve">$instruction</w:instrText>')}'
    '${_mark('separate')}';

String _paragraph(String inner, {String? style, String more = ''}) =>
    '<w:p><w:pPr>${style == null ? '' : '<w:pStyle w:val="$style"/>'}$more'
    '</w:pPr>$inner</w:p>';

String _entry(String text, String anchor) =>
    '<w:hyperlink w:anchor="$anchor" w:history="1">${_text(text)}'
    '${_run('<w:tab/>')}${_field(' PAGEREF $anchor \\h ')}${_text('7')}'
    '${_mark('end')}</w:hyperlink>';

/// One random body.
final class _Body {
  _Body(this._random);

  final Xorshift32 _random;
  final StringBuffer _out = StringBuffer();

  /// Where the writer stands: `b`, `i` or `a`, as in a bookmark's name.
  String _where = 'b';
  int _texts = 0;

  /// The ids of the bookmarks not ended yet, and where each one's halves are.
  final List<int> _open = <int>[];
  final Map<int, String> _halves = <int, String>{};

  /// How the field stands: its paragraphs, or `one`, and `control` around it.
  String shape = '';

  /// The body, with the bookmarks' names finished.
  String get xml => _out.toString().replaceAllMapped(
    RegExp('w:name="b([0-9]+)"'),
    (Match m) =>
        'w:name="b${m[1]}_${_halves[int.parse(m[1]!)]!.padRight(2, '-')}"',
  );

  bool _chance(int of) => _random.nextInt(of) == 0;

  void write() {
    if (_chance(2)) _out.write(_paragraph(_text('Bas'), style: 'Balk1'));
    _blocks(_random.nextInt(3));
    final bool control = _chance(4);
    if (control) _out.write('<w:sdt><w:sdtPr/><w:sdtContent>');
    if (_chance(4)) {
      shape = 'one';
      _out.write(_filled(begins: true, ends: true));
    } else {
      final int between = _random.nextInt(4);
      shape = '${between + 2}';
      _out.write(_filled(begins: true));
      _blocks(between);
      _out.write(_filled(ends: true));
    }
    if (control) {
      shape += ' control';
      _out.write('</w:sdtContent></w:sdt>');
    }
    _blocks(_random.nextInt(3));
    if (!_chance(3)) _out.write(_paragraph(_text('Ara'), style: 'Balk2'));
  }

  String _start() {
    final int id = _halves.length + 1;
    _open.add(id);
    _halves[id] = _where;
    return '<w:bookmarkStart w:id="$id" w:name="b$id"/>';
  }

  String _end() {
    if (_open.isEmpty) return '';
    final int id = _open.removeAt(_random.nextInt(_open.length));
    _halves[id] = _halves[id]! + _where;
    return '<w:bookmarkEnd w:id="$id"/>';
  }

  String _inline() => switch (_random.nextInt(9)) {
    0 || 1 => _text(_where == 'i' ? 'i${_texts++}' : 'x${_texts++}y'),
    2 => _start(),
    3 => _end(),
    4 => _run(''),
    5 =>
      _where == 'i' ? _entry('i${_texts++}', '_Toc${_random.nextInt(5)}') : '',
    6 => _run('<w:tab/>'),
    _ => '',
  };

  /// A paragraph of random content, in which the field [begins] or [ends].
  String _filled({bool begins = false, bool ends = false}) {
    final StringBuffer inner = StringBuffer();
    void some() {
      for (int i = _random.nextInt(4); i > 0; i--) {
        inner.write(_inline());
      }
    }

    some();
    if (begins) {
      _where = 'i';
      inner.write(
        _field(_chance(2) ? r'TOC \o "1-2"' : r'TOC \o "1-3" \h \z \u'),
      );
      some();
    }
    if (ends) {
      _where = 'a';
      inner.write(_mark('end'));
      some();
    }
    return _paragraph(
      inner.toString(),
      style: const <String?>[
        null,
        'T1',
        'T2',
        'Balk1',
        'Balk2',
      ][_random.nextInt(5)],
      more: _chance(12)
          ? _break
          : _chance(3)
          ? _tabs
          : '',
    );
  }

  void _blocks(int count) {
    for (int i = 0; i < count; i++) {
      _out.write(switch (_random.nextInt(10)) {
        0 =>
          '<w:sdt><w:sdtPr/><w:sdtContent>${_filled()}</w:sdtContent></w:sdt>',
        1 => _start(),
        2 => _end(),
        3 =>
          '<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="4000"/></w:tblGrid>'
              '<w:tr><w:tc><w:tcPr/>${_filled()}</w:tc></w:tr></w:tbl>',
        _ => _filled(),
      });
    }
  }
}

/// The body [xml] without its `TOC` field, from its first mark to its last:
/// the entries repeat the text of headings that stand outside.
String _withoutField(String xml) {
  int depth = 0;
  int? from;
  for (final RegExpMatch m in RegExp(
    '<w:fldChar w:fldCharType="(begin|end)"/>',
  ).allMatches(xml)) {
    from ??= m.start;
    depth += m[1] == 'begin' ? 1 : -1;
    if (depth == 0) return xml.replaceRange(from, m.end, '');
  }
  throw StateError('the field has no end');
}

/// Updates the one table of contents of [bytes], a document of
/// [contentsCases], and throws a [StateError] naming what is wrong when:
///
/// * a second update changes something, or one that says it changed nothing
///   did;
/// * a text outside the field is gone or out of order, a section break is
///   gone, or a bookmark with a half outside the field has lost one or has its
///   end before its start;
/// * the saved document reads back with other entries;
/// * undoing the update does not give the document before it, or redoing it
///   the one after it.
ContentsOutcome exerciseContents(Uint8List bytes) {
  Never fail(String what) => throw StateError(what);
  final DocxDocument doc = DocxDocument.open(bytes);
  final List<DocxTableOfContents> tables = doc.body.tablesOfContents;
  if (tables.length != 1) fail('${tables.length} tables');
  final DocxTableOfContents table = tables.single;
  if (!table.canUpdate) return ContentsOutcome.refused;
  final Uint8List before = doc.save().bytes;
  bool changed = false;
  final ChangeSet set = changeLogOf(doc).transaction(() {
    changed = table.updateEntries();
  });
  if (!changed) {
    if (set.changes.isNotEmpty) {
      fail('updateEntries() changed the document and returned false');
    }
    return ContentsOutcome.unchanged;
  }
  if (table.updateEntries()) fail('a second update changed the entries');

  final Uint8List saved = doc.save().bytes;
  final String xml = mainXml(saved);
  final String old = mainXml(before);
  final RegExp outside = RegExp('>x[0-9]+y<');
  Iterable<String?> texts(String xml) =>
      outside.allMatches(_withoutField(xml)).map((RegExpMatch m) => m[0]);
  if (texts(old).join() != texts(xml).join()) {
    fail(
      'the text outside the field changed: '
      '${texts(old).join()} to ${texts(xml).join()}',
    );
  }
  int breaks(String xml) => 'w:orient="landscape"'.allMatches(xml).length;
  if (breaks(old) != breaks(xml)) fail('a section break is gone');
  for (final RegExpMatch m in RegExp(
    'w:name="(b([0-9]+)_(..))"',
  ).allMatches(old)) {
    final String halves = m[3]!;
    if (halves == 'ii' || halves == 'i-') continue;
    final List<RegExpMatch> starts = RegExp(
      '<w:bookmarkStart[^>]*w:name="${m[1]}"',
    ).allMatches(xml).toList();
    final List<RegExpMatch> ends = RegExp(
      '<w:bookmarkEnd w:id="${m[2]}"/>',
    ).allMatches(xml).toList();
    if (starts.length != 1 || ends.length != (halves.endsWith('-') ? 0 : 1)) {
      fail('${m[1]}: ${starts.length} starts and ${ends.length} ends');
    }
    if (ends.isNotEmpty && ends.single.start < starts.single.start) {
      fail('${m[1]} ends before it starts');
    }
  }
  String entries(DocxTableOfContents t) => <String>[
    for (final DocxContentsEntry e in t.entries)
      '${e.level}|${e.text}|${e.anchor}|${e.pageText}',
  ].join('\n');
  final List<DocxTableOfContents> reopened = DocxDocument.open(
    saved,
  ).body.tablesOfContents;
  if (reopened.length != 1 || entries(reopened.single) != entries(table)) {
    fail('the saved entries read differently');
  }
  changeLogOf(doc).revertSet(set);
  if (comparePackages(before, doc.save().bytes).isNotEmpty) {
    fail('undoing the update leaves a difference');
  }
  changeLogOf(doc).reapplySet(set);
  if (comparePackages(saved, doc.save().bytes).isNotEmpty) {
    fail('redoing the update leaves a difference');
  }
  return ContentsOutcome.updated;
}
