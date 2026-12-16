/// Test helper: random templates from a grammar, for `DocxTemplate` (plan D7,
/// Task 4.3).
///
/// New in jet_office. The mutations of `template_fuzz.dart` change one place
/// of a template written by hand; this builds whole templates, well formed,
/// in which content controls, sections, fields, links, tracked insertions and
/// tables hold each other at random, each control with a random kind and a
/// `w:tag` that may be a placeholder. Byte mutation seldom gives two of them
/// nested in a new way. A section's closing tag is sometimes left out or
/// misnamed, and an empty merge field is one of the pieces.
///
/// [grammarCases] gives the cases of a seed, each a `FuzzCase`, so
/// `test/docx/template/template_grammar_fuzz_test.dart` and
/// `tool/fuzz_docx.dart --grammar` run them as they run the mutations, through
/// [exerciseGrammar]: `exerciseTemplate`, and the template must fill as the
/// same one does with every tag in one run ([withWholeTags]). The documents are
/// stored, not deflated, so a seed gives the same ones on the VM and in a
/// browser.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/opc/ooxml.dart' show Ns;

import '../../support/fuzz_mutations.dart';
import '../../support/read_xlsx.dart';
import '../../xlsx/read/support/zip_builder.dart';
import 'docx_fuzz.dart' show docxRebuildStored;
import 'template_documents.dart';
import 'template_fuzz.dart' show exerciseTemplate, fillFuzzTemplate;

/// The names of value tags and of control placeholders: texts, a date, a
/// number, a check, an item, a picture, lists, the section's own item, a name
/// the data lacks and the image that cannot be read.
const List<String> _values = <String>[
  '.',
  'a',
  'ad',
  'durum',
  'onay',
  'tarih',
  'tutar',
  'firma.unvan',
  'imza',
  'logo',
  'gorevler',
  'yok',
  'kotu',
];

/// The names of sections: lists, conditions true and false, a map and a name
/// the data lacks.
const List<String> _sections = <String>[
  'a',
  'gorevler',
  'notlar',
  'odendi',
  'iskonto',
  'firma',
  'onay',
  'yok',
];

/// How deep the pieces of a document hold each other, at most.
const int _maxDepth = 5;

/// The first [count] documents of [seed]; `mutation` reads
/// `grammar word/document.xml: <the body's outline>`.
Iterable<FuzzCase> grammarCases(int seed, int count) sync* {
  final Xorshift32 random = Xorshift32(seed);
  for (int index = 0; index < count; index++) {
    final _Grammar g = _Grammar(random);
    final String body = g.blocks(0);
    final String header = g.blocks(3);
    yield (
      seed: seed,
      index: index,
      mutation: 'grammar word/document.xml: ${g.outline}',
      bytes: docxRebuildStored(
        templateWithPicture(body: '$body<w:p/>', header: '$header<w:p/>'),
      ),
    );
  }
}

/// Runs `exerciseTemplate` on [bytes], a document of [grammarCases], and throws
/// a [StateError] when its body or header shows another text once filled, or
/// warns of other things, than the same document with each tag in one run: how
/// Word split a tag changes nothing a reader sees.
void exerciseGrammar(Uint8List bytes) {
  exerciseTemplate(bytes, exact: true);
  final List<String> split = _filledTexts(bytes);
  final List<String> whole = _filledTexts(withWholeTags(bytes));
  for (int i = 0; i < split.length; i++) {
    if (split[i] != whole[i]) {
      throw StateError(
        'split tags fill to ${split[i]}, whole ones ${whole[i]}',
      );
    }
  }
}

/// [bytes], a document of [grammarCases], with each split tag in one run.
Uint8List withWholeTags(Uint8List bytes) =>
    buildZipOrdered(<(String, List<int>)>[
      for (final MapEntry<String, Uint8List> e in readXlsxBytes(bytes).entries)
        (
          e.key,
          _stories.contains(e.key)
              ? utf8.encode(
                  _splitTags.entries.fold(
                    utf8.decode(e.value),
                    (String xml, MapEntry<String, String> tag) =>
                        xml.replaceAll(tag.key, tag.value),
                  ),
                )
              : e.value,
        ),
    ], store: true);

/// The parts of a document of the grammar that hold tags.
const List<String> _stories = <String>['word/document.xml', 'word/header1.xml'];

/// Every tag the grammar writes, split and in one run.
final Map<String, String> _splitTags = <String, String>{
  for (final String tag in <String>[
    for (final String name in _values) '{{$name}}',
    for (final String name in _sections)
      for (final String sigil in const <String>['#', '^', '/'])
        '{{$sigil$name}}',
  ])
    wordSplitTag(tag): templateRun(tag),
};

/// What each part of [_stories] shows once [bytes] is filled, opaque content
/// too, then the codes of the warnings, but for the one about a mark a repeat
/// leaves out: a split tag holds a bookmark of Word's.
List<String> _filledTexts(Uint8List bytes) {
  final DocxResult filled = fillFuzzTemplate(DocxTemplate(bytes));
  final Map<String, Uint8List> parts = readXlsxBytes(filled.bytes);
  return <String>[
    for (final String name in _stories)
      <String>[
        for (final RegExpMatch m in RegExp(
          '<w:t(?: [^>]*)?>([^<]*)</w:t>|</w:p>|<w:p/>|<(w:drawing)>',
        ).allMatches(utf8.decode(parts[name]!)))
          m[1] ?? (m[2] == null ? '\n' : '<${m[2]}>'),
      ].join(),
    <String>[
      for (final DocxWarning w in filled.warnings)
        if (w.code != DocxWarningCode.templateRepeatDroppedAnnotation)
          w.code.name,
    ].join(' '),
  ];
}

/// `templateDocx` with the picture the body's drawings name.
Uint8List templateWithPicture({required String body, required String header}) =>
    templateDocx(body: body, header: header, picture: true);

/// Writes one document's pieces, and an [outline] of them for a failure's
/// report.
final class _Grammar {
  _Grammar(this._random);

  final Xorshift32 _random;
  final StringBuffer outline = StringBuffer();
  int _id = 100;

  bool _one(int of) => _random.nextInt(of) == 0;

  String _of(List<String> list) => list[_random.nextInt(list.length)];

  /// Writes [name] and what [inner] gives, in brackets, in the outline.
  String _piece(String name, String Function() inner) {
    outline.write('$name(');
    final String xml = inner();
    outline.write(')');
    return xml;
  }

  /// One to three blocks.
  String blocks(int depth) {
    final StringBuffer out = StringBuffer();
    for (int n = 1 + _random.nextInt(3); n > 0; n--) {
      out.write(_block(depth));
    }
    return out.toString();
  }

  String _block(int depth) {
    final int pick = depth >= _maxDepth ? 0 : _random.nextInt(10);
    switch (pick) {
      case 0 || 1 || 2 || 3 || 4:
        return _piece('p', () => _paragraph(_inlines(depth + 1)));
      case 5 || 6:
        // A section of blocks, its tags alone in paragraphs.
        final String name = _of(_sections);
        return _piece('#$name', () {
          final String held = blocks(depth + 1);
          return '${_paragraph(_tag(_opener(name)))}$held'
              '${_closer(name, (String tag) => _paragraph(_tag(tag)))}';
        });
      case 7 || 8:
        return _control(() => '${blocks(depth + 1)}<w:p/>');
      default:
        return _piece('tbl', () => _table(depth + 1));
    }
  }

  String _paragraph(String inner) => '<w:p>$inner</w:p>';

  String _opener(String name) => '{{${_one(5) ? '^' : '#'}$name}}';

  /// The closing tag of [name] as [write] writes it; one in twelve is left
  /// out and one in twelve names another section.
  String _closer(String name, String Function(String tag) write) {
    final int pick = _random.nextInt(12);
    if (pick == 0) {
      outline.write('!open');
      return '';
    }
    if (pick == 1) outline.write('!crossed');
    return write('{{/${pick == 1 ? _of(_sections) : name}}}');
  }

  /// A table of a header row and one or two rows, which a section in the
  /// first cell of the first and the last cell of the last may repeat.
  String _table(int depth) {
    final bool repeated = _one(2);
    final String name = _of(_sections);
    final int rows = 1 + _random.nextInt(2);
    final StringBuffer out = StringBuffer(
      '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/></w:tblPr><w:tblGrid>'
      '<w:gridCol w:w="3000"/><w:gridCol w:w="3000"/></w:tblGrid>',
    );
    for (int r = 0; r < rows; r++) {
      final String first = repeated && r == 0 ? _tag(_opener(name)) : '';
      final String last = repeated && r == rows - 1 ? _closer(name, _tag) : '';
      final String cells =
          '<w:tc><w:tcPr/>${_paragraph(first + _inlines(depth + 1))}</w:tc>'
          '<w:tc><w:tcPr/>${_one(3) ? blocks(depth + 1) : ''}'
          '${_paragraph(_inlines(depth + 1) + last)}</w:tc>';
      // One row in six stands in a control of its own, which is opaque.
      out.write(
        _one(6)
            ? '<w:sdt><w:sdtPr/><w:sdtContent><w:tr>$cells</w:tr>'
                  '</w:sdtContent></w:sdt>'
            : '<w:tr>$cells</w:tr>',
      );
    }
    return (out..write('</w:tbl>')).toString();
  }

  /// None to three inlines.
  String _inlines(int depth) {
    final StringBuffer out = StringBuffer();
    for (int n = _random.nextInt(4); n > 0; n--) {
      out.write(_inline(depth));
    }
    return out.toString();
  }

  String _inline(int depth) {
    final int pick = _random.nextInt(depth >= _maxDepth ? 5 : 12);
    switch (pick) {
      case 0:
        outline.write('t ');
        return _run('metin ');
      case 1 || 2:
        final String name = _of(_values);
        outline.write('{$name}');
        return _tag('{{$name}}');
      case 3:
        final String result = _one(2) ? '' : '«Ad»';
        final String name = _of(const <String>['Ad', 'yok', 'Tarih', 'a']);
        outline.write(result.isEmpty ? 'field0 ' : 'field ');
        return _one(3)
            ? simpleMergeField(' MERGEFIELD $name ', result)
            : complexMergeField(' MERGEFIELD $name ', result);
      case 4:
        outline.write('pic ');
        final String descr = _one(2) ? ' descr="{{${_of(_values)}}}"' : '';
        return inlinePictureRun(
          id: _id++,
        ).replaceFirst('<wp:docPr', '<wp:docPr$descr');
      case 5 || 6 || 7:
        return _control(() => _inlines(depth + 1));
      case 8 || 9:
        final String name = _of(_sections);
        return _piece('#$name', () {
          final String open = _tag(_opener(name));
          final String held = _inlines(depth + 1);
          return '$open$held${_closer(name, _tag)}';
        });
      case 10:
        return _piece(
          'link',
          () =>
              '<w:hyperlink w:anchor="Ust">${_inlines(depth + 1)}'
              '</w:hyperlink>',
        );
      default:
        final int id = _id++;
        return _piece(
          'ins',
          () =>
              '<w:ins w:id="$id" w:author="Ada" '
              'w:date="2026-01-01T00:00:00Z">${_inlines(depth + 1)}</w:ins>',
        );
    }
  }

  String _run(String text) => templateRun(text);

  /// [tag] in one run, or in several as Word may split it.
  String _tag(String tag) => _one(2) ? wordSplitTag(tag) : _run(tag);

  /// A control of a random kind around what [content] gives. Two in three
  /// have a tag, most of them a placeholder; one in four shows its prompt and
  /// one in eight is bound.
  String _control(String Function() content) {
    final (String kind, String pr) = _kind();
    final String tag = switch (_random.nextInt(9)) {
      0 || 1 || 2 => '',
      3 => 'duz',
      4 => '{{#${_of(_sections)}}}',
      _ => '{{${_of(_values)}}}',
    };
    final int id = _id++;
    return _piece(
      'sdt:$kind${tag.isEmpty ? '' : '=$tag'}',
      () =>
          '<w:sdt><w:sdtPr>'
          '${tag.isEmpty ? '' : '<w:tag w:val="$tag"/>'}<w:id w:val="$id"/>'
          '${_one(4) ? '<w:showingPlcHdr/>' : ''}'
          '${_one(8) ? '<w:dataBinding w:xpath="/a" w:storeItemID="{0}"/>' : ''}'
          '$pr</w:sdtPr><w:sdtContent>${content()}</w:sdtContent></w:sdt>',
    );
  }

  (String, String) _kind() => switch (_random.nextInt(8)) {
    0 => ('rich', ''),
    1 => ('text', '<w:text/>'),
    2 => (
      'check',
      '<w14:checkbox xmlns:w14="${Ns.w14}"><w14:checked w14:val="0"/>'
          '</w14:checkbox>',
    ),
    3 => (
      'list',
      '<w:dropDownList><w:listItem w:displayText="Ödendi" '
          'w:value="odendi"/><w:listItem w:displayText="Bekliyor" '
          'w:value="bekliyor"/></w:dropDownList>',
    ),
    4 => ('combo', '<w:comboBox><w:listItem w:value="odendi"/></w:comboBox>'),
    5 => (
      'date',
      '<w:date><w:dateFormat w:val="d MMMM yyyy"/><w:lid w:val="tr-TR"/>'
          '</w:date>',
    ),
    6 => ('picture', '<w:picture/>'),
    _ => ('group', '<w:group/>'),
  };
}
