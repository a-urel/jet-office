// Tests of what a template fill does with the document's tables of contents
// (decision 0032; plan D8, Rulings 15 to 22): when it makes the entries anew,
// when it leaves them, what it warns about, and the tables in sections. The
// documents are built in memory, so these tests run on the web as well.
import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart'
    show changeLogOf, isSettingsLoaded, isStylesLoaded;
import 'package:jet_office/src/docx/template/fill.dart';
import 'package:jet_office/src/opc/ooxml.dart';
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';
import '../../support/read_xlsx.dart';
import '../../support/timing.dart';
import '../support/docx_builder.dart';
import '../support/localized_document.dart';
import '../support/styles_documents.dart';

final String _styles = stylesXmlOf(<String>[
  styleXml('paragraph', 'Normal', 'Normal', attributes: ' w:default="1"'),
  for (int i = 1; i <= 3; i++) ...<String>[
    styleXml('paragraph', 'Balk$i', 'heading $i'),
    styleXml('paragraph', 'T$i', 'toc $i'),
  ],
]);

/// A document of [body], with the styles part [styles], the settings part
/// [settings] when given, a header of [header] when given, and the comment 1
/// when [comment] says so.
Uint8List _docx(
  String body, {
  String? styles,
  String? settings,
  String? header,
  bool comment = false,
}) {
  final Map<String, Uint8List> parts = readXlsxBytes(
    docxWithStyles(
      document:
          '<w:document xmlns:w="${Ns.w}" xmlns:r="${Ns.rel}"><w:body>$body'
          '<w:p><w:r><w:t>Son</w:t></w:r></w:p><w:sectPr>'
          '${header == null ? '' : '<w:headerReference w:type="default" r:id="rId91"/>'}'
          '<w:pgSz w:w="11906" w:h="16838"/>'
          '<w:pgMar w:top="1417" w:right="1417" w:bottom="1417" '
          'w:left="1417" w:header="708" w:footer="708" w:gutter="0"/>'
          '</w:sectPr></w:body></w:document>',
      styles: styles ?? _styles,
    ),
  );
  final Map<String, List<int>> out = <String, List<int>>{...parts};
  void add(String name, String type, String relType, String id, String xml) {
    out['word/$name'] = utf8.encode(xml);
    out['[Content_Types].xml'] = utf8.encode(
      utf8
          .decode(out['[Content_Types].xml']!)
          .replaceFirst(
            '</Types>',
            '<Override PartName="/word/$name" ContentType="$type"/></Types>',
          ),
    );
    out['word/_rels/document.xml.rels'] = utf8.encode(
      utf8
          .decode(out['word/_rels/document.xml.rels']!)
          .replaceFirst(
            '</Relationships>',
            '<Relationship Id="$id" Type="$relType" Target="$name"/>'
                '</Relationships>',
          ),
    );
  }

  if (settings != null) {
    add(
      'settings.xml',
      ContentType.wmlSettings,
      RelType.settings,
      'rId90',
      settings,
    );
  }
  if (header != null) {
    add(
      'header1.xml',
      ContentType.wmlHeader,
      RelType.header,
      'rId91',
      '<w:hdr xmlns:w="${Ns.w}">$header</w:hdr>',
    );
  }
  if (comment) {
    add(
      'comments.xml',
      ContentType.wmlComments,
      RelType.comments,
      'rId92',
      '<w:comments xmlns:w="${Ns.w}"><w:comment w:id="1" w:author="Ada">'
          '<w:p><w:r><w:t>Not</w:t></w:r></w:p></w:comment></w:comments>',
    );
  }
  return buildZip(out);
}

String _run(String content) => '<w:r>$content</w:r>';

String _text(String text) => _run('<w:t xml:space="preserve">$text</w:t>');

String _p(String inner, [String? style]) =>
    '<w:p>${style == null ? '' : '<w:pPr><w:pStyle w:val="$style"/></w:pPr>'}'
    '$inner</w:p>';

/// A paragraph of the body.
String _t(String text) => _p(_text(text));

/// A heading, its bookmark `_Toc<id>` around it when [id] is given.
String _h(String text, {int level = 1, int? id}) => _p(
  id == null
      ? _text(text)
      : '<w:bookmarkStart w:id="$id" w:name="_Toc$id"/>${_text(text)}'
            '<w:bookmarkEnd w:id="$id"/>',
  'Balk$level',
);

String _mark(String type) => _run('<w:fldChar w:fldCharType="$type"/>');

String _begin(String instruction) =>
    '${_mark('begin')}'
    '${_run('<w:instrText xml:space="preserve">$instruction</w:instrText>')}'
    '${_mark('separate')}';

const String _toc = r' TOC \o "1-3" \h \z \u ';

/// A table of contents of [instruction] as Word writes one: an entry for each
/// of [entries] (`text|bookmark|page`), and its `end` in a paragraph alone.
String _table(List<String> entries, {String instruction = _toc}) {
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < entries.length; i++) {
    final [String text, String anchor, String page] = entries[i].split('|');
    out.write(
      _p(
        '${i == 0 ? _begin(instruction) : ''}'
            '<w:hyperlink w:anchor="$anchor" w:history="1">${_text(text)}'
            '${_run('<w:tab/>')}${_begin(' PAGEREF $anchor \\h ')}${_text(page)}'
            '${_mark('end')}</w:hyperlink>',
        'T1',
      ),
    );
  }
  if (entries.isEmpty) out.write(_p(_begin(instruction)));
  out.write(_p(_mark('end')));
  return out.toString();
}

typedef _Filled = ({
  DocxDocument doc,
  DocxDocument saved,
  List<DocxWarning> warnings,
});

/// Fills the document [bytes] with [data]; also as it reads after a save.
_Filled _fill(
  Uint8List bytes,
  Map<String, Object?> data, {
  DocxTemplateOptions options = const DocxTemplateOptions(),
}) {
  final DocxDocument doc = DocxDocument.open(bytes);
  final List<DocxWarning> warnings = DocxTemplate.fillDocument(
    doc,
    data,
    options: options,
  );
  return (
    doc: doc,
    saved: DocxDocument.open(doc.save().bytes),
    warnings: warnings,
  );
}

/// `text|page` of each entry of each table of [doc].
List<List<String>> _entries(DocxDocument doc) => <List<String>>[
  for (final DocxTableOfContents table in doc.body.tablesOfContents)
    <String>[
      for (final DocxContentsEntry e in table.entries)
        '${e.text}|${e.pageText ?? ''}',
    ],
];

/// The text of the paragraph that is block [index] of the body.
String _textOf(DocxDocument doc, int index) =>
    (doc.body.blocks[index] as DocxParagraph).text;

/// The only table's entries.
List<String> _one(DocxDocument doc) => _entries(doc).single;

/// `code: detail` of each warning.
List<String> _said(List<DocxWarning> warnings) => <String>[
  for (final DocxWarning w in warnings) '${w.code.name}: ${w.detail}',
];

/// The names of the bookmarks of the paragraphs of [doc] that hold text.
List<String> _bookmarks(DocxDocument doc) => <String>[
  for (final DocxParagraph p in doc.body.blocks.whereType<DocxParagraph>())
    for (final DocxBookmarkStart b in p.inlines.whereType<DocxBookmarkStart>())
      b.name,
];

const DocxTemplateOptions _entriesOnly = DocxTemplateOptions(
  contentsUpdate: DocxContentsUpdate.entries,
);

const DocxTemplateOptions _none = DocxTemplateOptions(
  contentsUpdate: DocxContentsUpdate.none,
);

/// A contract whose title is a tag, its table as Word made it from the
/// template.
final Uint8List _contract = _docx(
  '${_table(<String>['{{baslik}}|_Toc1|1', 'Taraflar|_Toc2|2'])}'
  '${_h('{{baslik}}', id: 1)}${_h('Taraflar', id: 2)}${_t('{{not}}')}',
);

void main() {
  group('when the entries are made anew', () {
    test('a fill that changes a heading updates the table and asks Word', () {
      final _Filled r = _fill(_contract, <String, Object?>{
        'baslik': 'Kira',
        'not': 'x',
      });
      expect(_one(r.saved), <String>['Kira|', 'Taraflar|']);
      expect(
        r.saved.body.tablesOfContents.single.entries.map(
          (DocxContentsEntry e) => e.anchor,
        ),
        <String>['_Toc1', '_Toc2'],
      );
      expect(r.saved.updateFieldsOnOpen, isTrue);
      expect(r.warnings, isEmpty);
    });

    test('a fill that changes no heading leaves the table and its numbers', () {
      // The entries are stale already: a fill is not what repairs them.
      final Uint8List bytes = _docx(
        '${_table(<String>['Eski|_Toc1|7'])}${_h('Yeni', id: 1)}'
        '${_t('{{not}}')}',
      );
      final _Filled r = _fill(bytes, <String, Object?>{'not': 'x'});
      expect(_one(r.saved), <String>['Eski|7']);
      expect(r.saved.updateFieldsOnOpen, isFalse);
      expect(r.warnings, isEmpty);
    });

    test('fill({}) has no difference', () {
      final DocxDocument doc = DocxDocument.open(_contract);
      DocxTemplate.fillDocument(doc, const <String, Object?>{});
      expect(comparePackages(_contract, doc.save().bytes), isEmpty);
      expect(isStylesLoaded(doc), isFalse);
      expect(isSettingsLoaded(doc), isFalse);
    });

    test('a document without a table has no part read for one', () {
      final DocxDocument doc = DocxDocument.open(_docx(_h('{{a}}')));
      DocxTemplate.fillDocument(doc, <String, Object?>{'a': 'A'});
      expect(isStylesLoaded(doc), isFalse);
      expect(isSettingsLoaded(doc), isFalse);
      expect(doc.updateFieldsOnOpen, isFalse);
    });

    test('one clause removed and a like one doubled updates', () {
      // The texts and levels of the headings stay: A, A.
      final Uint8List bytes = _docx(
        '${_table(<String>['A|_Toc1|1', 'A|_Toc2|2'])}'
        '${_t('{{#bir}}')}${_h('A', id: 1)}${_t('{{/bir}}')}'
        '${_t('{{#iki}}')}${_h('A', id: 2)}${_t('{{/iki}}')}',
      );
      final _Filled r = _fill(bytes, <String, Object?>{
        'bir': false,
        'iki': <Object?>[1, 2],
      });
      expect(_one(r.saved), <String>['A|', 'A|']);
      expect(
        r.saved.body.tablesOfContents.single.entries.map(
          (DocxContentsEntry e) => e.anchor,
        ),
        <String>['_Toc2', '_Toc100000001'],
      );
      expect(r.warnings, isEmpty);
    });

    test('a table whose range the change is not in stays', () {
      final Uint8List bytes = _docx(
        '${_table(<String>['Bir|_Toc1|3'], instruction: r'TOC \o "1-1" \h')}'
        '${_table(<String>['Bir|_Toc1|3', '{{a}}|_Toc2|4'])}'
        '${_h('Bir', id: 1)}${_h('{{a}}', level: 2, id: 2)}',
      );
      final _Filled r = _fill(bytes, <String, Object?>{'a': 'A'});
      expect(_entries(r.saved), <List<String>>[
        <String>['Bir|3'],
        <String>['Bir|', 'A|'],
      ]);
      expect(r.warnings, isEmpty);
    });

    test('the option entries makes them anew and asks nothing', () {
      final _Filled r = _fill(_contract, <String, Object?>{
        'baslik': 'Kira',
        'not': 'x',
      }, options: _entriesOnly);
      expect(_one(r.saved), <String>['Kira|', 'Taraflar|']);
      expect(isSettingsLoaded(r.doc), isFalse);
      expect(r.saved.updateFieldsOnOpen, isFalse);
      expect(r.warnings, isEmpty);
    });

    test('the option none leaves them', () {
      final _Filled r = _fill(_contract, <String, Object?>{
        'baslik': 'Kira',
        'not': 'x',
      }, options: _none);
      expect(_one(r.saved), <String>['{{baslik}}|1', 'Taraflar|2']);
      expect(isStylesLoaded(r.doc), isFalse);
      expect(r.saved.updateFieldsOnOpen, isFalse);
    });

    test('the default asks Word', () {
      expect(
        const DocxTemplateOptions().contentsUpdate,
        DocxContentsUpdate.entriesAndAskWord,
      );
    });

    test('a fill and its contents are one change', () {
      final DocxDocument doc = DocxDocument.open(_contract);
      final r = fillTemplateWithChanges(doc, <String, Object?>{
        'baslik': 'Kira',
        'not': 'x',
      }, const FillSettings());
      final Uint8List filled = doc.save().bytes;
      changeLogOf(doc).revertSet(r.changes);
      expect(doc.updateFieldsOnOpen, isFalse);
      expect(comparePackages(_contract, doc.save().bytes), isEmpty);
      changeLogOf(doc).reapplySet(r.changes);
      expect(comparePackages(filled, doc.save().bytes), isEmpty);
    });

    test('a tag in the title of the table and one in a header fill', () {
      final Uint8List bytes = _docx(
        '${_t('{{icindekiler}}')}${_table(<String>['{{a}}|_Toc1|1'])}'
        '${_h('{{a}}', id: 1)}',
        header: _t('{{a}}'),
      );
      final _Filled r = _fill(bytes, <String, Object?>{
        'icindekiler': 'İçindekiler',
        'a': 'A',
      });
      expect(_textOf(r.saved, 0), 'İçindekiler');
      expect(
        (r.saved.sections.single.header.blocks.single as DocxParagraph).text,
        'A',
      );
      expect(_one(r.saved), <String>['A|']);
      expect(r.warnings, isEmpty);
    });

    test('a fill of a header alone leaves the table', () {
      final Uint8List bytes = _docx(
        '${_table(<String>['Bir|_Toc1|5'])}${_h('Bir', id: 1)}',
        header: _t('{{a}}'),
      );
      final _Filled r = _fill(bytes, <String, Object?>{'a': 'A'});
      expect(_one(r.saved), <String>['Bir|5']);
      expect(r.saved.updateFieldsOnOpen, isFalse);
    });
  });

  group('the warnings of what stands in a table', () {
    test('an updated table warns about no tag', () {
      final _Filled r = _fill(
        _docx(
          '${_table(<String>['{{#m}}|_Toc9|1', '{{ad}}|_Toc1|1', '{{kötü|_Toc9|1', '{{/m}}|_Toc9|1'])}'
          '${_t('{{#m}}')}${_h('{{ad}}', id: 1)}${_t('{{/m}}')}',
        ),
        <String, Object?>{
          'm': <Object?>[
            <String, Object?>{'ad': 'Bir'},
            <String, Object?>{'ad': 'İki'},
          ],
        },
      );
      expect(_one(r.saved), <String>['Bir|', 'İki|']);
      expect(r.warnings, isEmpty);
    });

    test('a missing name warns as before', () {
      const Map<String, Object?> data = <String, Object?>{'baslik': 'Kira'};
      final _Filled r = _fill(_contract, data);
      expect(_said(r.warnings), <String>['templateValueMissing: {{not}}']);
      // One the table lists: its heading warns, the entry no more.
      final _Filled other = _fill(_contract, <String, Object?>{'not': 'x'});
      expect(_one(other.saved), <String>['{{baslik}}|1', 'Taraflar|2']);
      expect(_said(other.warnings), <String>[
        'templateTagMalformed: {{baslik}}',
        'templateValueMissing: {{baslik}}',
      ]);
    });

    test('option none warns as before, in the same order', () {
      final _Filled r = _fill(_contract, <String, Object?>{
        'baslik': 'Kira',
      }, options: _none);
      expect(_said(r.warnings), <String>[
        'templateTagMalformed: {{baslik}}',
        'templateValueMissing: {{not}}',
      ]);
      expect(r.warnings.first.locations, <String>['body/p[0]']);
    });

    test('of two tables only the one left warns', () {
      final _Filled r = _fill(
        _docx(
          '${_table(<String>['{{a}} x|_Toc1|1'], instruction: r' TOC \o "1-3" \t "Ek,1" ')}'
          '${_table(<String>['{{a}} y|_Toc1|1'])}${_h('{{a}}', id: 1)}',
        ),
        <String, Object?>{'a': 'A'},
      );
      expect(_entries(r.saved), <List<String>>[
        <String>['{{a}} x|1'],
        <String>['A|'],
      ]);
      expect(_said(r.warnings), <String>[
        'templateTagMalformed: {{a}}',
        r'templateContentsNotUpdated: TOC \o "1-3" \t "Ek,1"',
      ]);
      expect(r.warnings.first.count, 1);
    });

    test('a tag in the result of another field stays and warns', () {
      final _Filled r = _fill(
        _docx(
          '${_p(_begin(' QUOTE x '))}${_t('{{a}}')}${_p(_mark('end'))}'
          '${_table(<String>['{{a}}|_Toc1|1'])}${_h('{{a}}', id: 1)}',
        ),
        <String, Object?>{'a': 'A'},
      );
      expect(_said(r.warnings), <String>['templateTagMalformed: {{a}}']);
      expect(r.warnings.single.locations, <String>['body/p[1]']);
      expect(_textOf(r.saved, 1), '{{a}}');
    });
  });

  group('a table that cannot be updated', () {
    const String custom = r' TOC \o "1-3" \t "Ek,1" ';

    test(r'a TOC with \t warns and asks Word', () {
      final _Filled r = _fill(
        _docx(
          '${_table(<String>['X|_Toc1|1'], instruction: custom)}'
          '${_h('{{a}}', id: 1)}',
        ),
        <String, Object?>{'a': 'A'},
      );
      expect(_one(r.saved), <String>['X|1']);
      expect(r.saved.updateFieldsOnOpen, isTrue);
      expect(_said(r.warnings), <String>[
        r'templateContentsNotUpdated: TOC \o "1-3" \t "Ek,1"',
      ]);
      expect(r.warnings.single.part, '/word/document.xml');
    });

    test('the option entries warns and asks nothing', () {
      final _Filled r = _fill(
        _docx(
          '${_table(<String>['X|_Toc1|1'], instruction: custom)}'
          '${_h('{{a}}', id: 1)}',
        ),
        <String, Object?>{'a': 'A'},
        options: _entriesOnly,
      );
      expect(r.saved.updateFieldsOnOpen, isFalse);
      expect(_said(r.warnings), hasLength(1));
    });

    test('it says nothing when no heading changed', () {
      final _Filled r = _fill(
        _docx(
          '${_table(<String>['X|_Toc1|1'], instruction: custom)}'
          '${_h('Bir', id: 1)}${_t('{{a}}')}',
        ),
        <String, Object?>{'a': 'A'},
      );
      expect(r.saved.updateFieldsOnOpen, isFalse);
      expect(r.warnings, isEmpty);
    });

    test('the second of two tables that share a paragraph is left', () {
      final String two =
          '${_p('${_begin(_toc)}${_text('X')}', 'T1')}'
          '${_p('${_mark('end')}${_begin(_toc)}')}'
          '${_p(_text('Y'), 'T1')}${_p(_mark('end'))}';
      final _Filled r = _fill(
        _docx('$two${_h('{{a}}', id: 1)}'),
        <String, Object?>{'a': 'A'},
      );
      expect(_entries(r.saved), <List<String>>[
        <String>['A|'],
        <String>['Y|'],
      ]);
      expect(_said(r.warnings), <String>[
        r'templateContentsNotUpdated: TOC \o "1-3" \h \z \u',
      ]);
      expect(r.saved.updateFieldsOnOpen, isTrue);
    });
  });

  group('a part that does not read does not fail the fill', () {
    final String body =
        '${_table(<String>['{{a}}|_Toc1|1'])}${_h('{{a}}', id: 1)}';
    final Map<String, Uint8List> files = <String, Uint8List>{
      'a malformed styles part': _docx(body, styles: '<w:styles'),
      'a malformed settings part': _docx(body, settings: '<w:settings'),
      'settings that bind the namespace only as the default': _docx(
        body,
        settings: '<settings xmlns="${Ns.w}"/>',
      ),
    };
    files.forEach((String name, Uint8List bytes) {
      test(name, () {
        final DocxDocument doc = DocxDocument.open(bytes);
        final List<DocxWarning> warnings = DocxTemplate.fillDocument(
          doc,
          <String, Object?>{'a': 'A'},
        );
        expect(_said(warnings), <String>[
          'templateTagMalformed: {{a}}',
          r'templateContentsNotUpdated: TOC \o "1-3" \h \z \u',
        ]);
        final Uint8List saved = doc.save().bytes;
        final DocxDocument read = DocxDocument.open(saved);
        expect(_textOf(read, 2), 'A');
        expect(_textOf(read, 0), startsWith('{{a}}'));
        final Map<String, Uint8List> before = readXlsxBytes(bytes);
        final Map<String, Uint8List> after = readXlsxBytes(saved);
        for (final String part in <String>[
          'word/styles.xml',
          'word/settings.xml',
        ]) {
          expect(after[part], before[part], reason: part);
        }
      });
    });

    test('the option entries needs no settings', () {
      final _Filled r = _fill(
        files['a malformed settings part']!,
        <String, Object?>{'a': 'A'},
        options: _entriesOnly,
      );
      expect(_one(r.saved), <String>['A|']);
      expect(r.warnings, isEmpty);
    });
  });

  group('tables and headings in sections', () {
    test('three clauses give three entries with three anchors', () {
      final _Filled r = _fill(
        _docx(
          '${_table(<String>['{{ad}}|_Toc1|1'])}'
          '${_t('{{#m}}')}${_h('{{ad}}', id: 1)}${_t('x')}${_t('{{/m}}')}',
        ),
        <String, Object?>{
          'm': <Object?>[
            for (final String ad in <String>['Bir', 'İki', 'Üç'])
              <String, Object?>{'ad': ad},
          ],
        },
      );
      expect(_one(r.saved), <String>['Bir|', 'İki|', 'Üç|']);
      final List<String?> anchors = <String?>[
        for (final DocxContentsEntry e
            in r.saved.body.tablesOfContents.single.entries)
          e.anchor,
      ];
      expect(anchors, <String>['_Toc1', '_Toc100000001', '_Toc100000002']);
      expect(_bookmarks(r.saved), anchors);
      expect(r.warnings, isEmpty);
    });

    test('a removed clause leaves no entry', () {
      final _Filled r = _fill(
        _docx(
          '${_table(<String>['Bir|_Toc1|1', 'Gizlilik|_Toc2|2'])}'
          '${_h('Bir', id: 1)}'
          '${_t('{{#g}}')}${_h('Gizlilik', id: 2)}${_t('{{/g}}')}',
        ),
        <String, Object?>{'g': false},
      );
      expect(_one(r.saved), <String>['Bir|']);
      expect(r.warnings, isEmpty);
    });

    test('a table in a removed section is gone, and nothing is said', () {
      final _Filled r = _fill(
        _docx(
          '${_t('{{#g}}')}${_table(<String>['{{a}}|_Toc1|1'])}${_t('{{/g}}')}'
          '${_h('{{a}}', id: 1)}',
        ),
        <String, Object?>{'g': false, 'a': 'A'},
      );
      expect(r.saved.body.tablesOfContents, isEmpty);
      expect(r.saved.updateFieldsOnOpen, isFalse);
      expect(r.warnings, isEmpty);
    });

    test('each copy lists every heading', () {
      final _Filled r = _fill(
        _docx(
          '${_t('{{#m}}')}${_table(<String>['{{ad}}|_Toc1|1'])}'
          '${_h('{{ad}}', id: 1)}${_t('{{/m}}')}${_h('Ek', id: 2)}',
        ),
        <String, Object?>{
          'm': <Object?>[
            for (final String ad in <String>['Bir', 'İki', 'Üç'])
              <String, Object?>{'ad': ad},
          ],
        },
      );
      const List<String> all = <String>['Bir|', 'İki|', 'Üç|', 'Ek|'];
      expect(_entries(r.saved), <List<String>>[all, all, all]);
      expect(r.warnings, isEmpty);
    });

    test('a table in a repeated section stops at maxCopies', () {
      final Uint8List bytes = _docx(
        '${_t('{{#m}}')}${_table(<String>['{{ad}}|_Toc1|1'])}'
        '${_h('{{ad}}', id: 1)}${_t('{{/m}}')}',
      );
      final Map<String, Object?> data = <String, Object?>{
        'm': <Object?>[
          for (final String ad in <String>['Bir', 'İki', 'Üç'])
            <String, Object?>{'ad': ad},
        ],
      };
      // Two copies of three blocks are 6, two tables of three entries 6 more.
      final _Filled r = _fill(
        bytes,
        data,
        options: const DocxTemplateOptions(maxCopies: 14),
      );
      const List<String> all = <String>['Bir|', 'İki|', 'Üç|'];
      expect(_entries(r.saved), <List<String>>[
        all,
        all,
        <String>['{{ad}}|1'],
      ]);
      expect(_said(r.warnings), <String>[
        'templateTagMalformed: {{ad}}',
        r'templateLimitExceeded: TOC \o "1-3" \h \z \u',
      ]);
      expect(r.warnings.first.count, 1);
      expect(r.saved.updateFieldsOnOpen, isTrue);
      final _Filled whole = _fill(
        bytes,
        data,
        options: const DocxTemplateOptions(maxCopies: 15),
      );
      expect(whole.warnings, isEmpty);
    });

    test('a repeated heading with a comment still warns', () {
      String clause(String heading) =>
          '${_table(<String>['A|_Toc1|1'])}'
          '${_t('{{#m}}')}$heading${_t('{{/m}}')}';
      final Map<String, Object?> data = <String, Object?>{
        'm': <Object?>[1, 2],
      };
      final String commented = _p(
        '<w:bookmarkStart w:id="1" w:name="_Toc1"/>'
            '<w:commentRangeStart w:id="1"/>${_text('A')}'
            '<w:commentRangeEnd w:id="1"/>'
            '${_run('<w:commentReference w:id="1"/>')}<w:bookmarkEnd w:id="1"/>',
        'Balk1',
      );
      final _Filled r = _fill(_docx(clause(commented), comment: true), data);
      expect(_one(r.saved), <String>['A|', 'A|']);
      expect(_said(r.warnings), <String>[
        'templateRepeatDroppedAnnotation: {{#m}}',
      ]);
      final _Filled named = _fill(
        _docx(
          clause(
            _p(
              '<w:bookmarkStart w:id="1" w:name="madde"/>${_text('A')}'
                  '<w:bookmarkEnd w:id="1"/>',
              'Balk1',
            ),
          ),
        ),
        data,
      );
      expect(_said(named.warnings), <String>[
        'templateRepeatDroppedAnnotation: {{#m}}',
      ]);
    });

    test('a dropped _Toc bookmark warns when no table was updated', () {
      final Map<String, Object?> data = <String, Object?>{
        'm': <Object?>[1, 2],
      };
      final String clause =
          '${_t('{{#m}}')}${_h('A', id: 1)}'
          '<w:bookmarkStart w:id="5" w:name="_Toc5"/><w:bookmarkEnd w:id="5"/>'
          '${_t('{{/m}}')}';
      const String dropped = 'templateRepeatDroppedAnnotation: {{#m}}';
      final Uint8List with_ = _docx('${_table(<String>['A|_Toc1|1'])}$clause');
      expect(_said(_fill(with_, data).warnings), isEmpty);
      expect(_said(_fill(with_, data, options: _none).warnings), <String>[
        dropped,
      ]);
      expect(_said(_fill(_docx(clause), data).warnings), <String>[dropped]);
      final Uint8List custom = _docx(
        '${_table(<String>['A|_Toc1|1'], instruction: r'TOC \o \t "Ek,1"')}'
        '$clause',
      );
      expect(_said(_fill(custom, data).warnings), <String>[
        dropped,
        r'templateContentsNotUpdated: TOC \o \t "Ek,1"',
      ]);
    });

    test('rows and inlines that repeat a heading are listed', () {
      String cell(String inner) => '<w:tc>$inner</w:tc>';
      final _Filled r = _fill(
        _docx(
          '${_table(<String>['x|_Toc1|1'])}'
          '<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="4000"/></w:tblGrid>'
          '<w:tr>${cell(_h('{{#m}}{{.}}{{/m}}', id: 1))}</w:tr></w:tbl>'
          '${_h('{{#n}}{{.}} {{/n}}')}',
        ),
        <String, Object?>{
          'm': <Object?>['Bir', 'İki'],
          'n': <Object?>['a', 'b'],
        },
      );
      expect(_one(r.saved), hasLength(2));
      expect(_one(r.saved).last, 'a b|');
      expect(r.warnings, isEmpty);
    });

    test('10,000 tables of one heading are written in linear time', () {
      final Uint8List bytes = _docx(
        '${_h('{{a}}', id: 1)}${_t('{{#m}}')}${_table(<String>['x|_Toc1|1'])}'
        '${_t('{{/m}}')}',
      );
      Duration fill(int count) {
        final DocxDocument doc = DocxDocument.open(bytes);
        final Stopwatch watch = Stopwatch()..start();
        final List<DocxWarning> warnings = DocxTemplate.fillDocument(
          doc,
          <String, Object?>{'a': 'A', 'm': List<Object?>.filled(count, 1)},
        );
        watch.stop();
        expect(warnings, isEmpty);
        expect(_entries(doc), everyElement(<String>['A|']));
        return watch.elapsed;
      }

      expect(superlinearGrowth(fill, small: 2500, large: 10000), isNull);
    }, timeout: const Timeout(Duration(minutes: 4)));

    test('a table and a heading in a section repeated 10,000 times', () {
      final Uint8List bytes = _docx(
        '${_t('{{#m}}')}${_table(<String>['{{.}}|_Toc1|1'])}'
        '${_h('{{.}}', id: 1)}${_t('{{/m}}')}',
      );
      Duration fill(int count) {
        final DocxDocument doc = DocxDocument.open(bytes);
        final Stopwatch watch = Stopwatch()..start();
        final List<DocxWarning> warnings = DocxTemplate.fillDocument(
          doc,
          <String, Object?>{
            'm': List<Object?>.generate(count, (int i) => 'Madde $i'),
          },
        );
        watch.stop();
        expect(doc.body.tablesOfContents, hasLength(count));
        expect(
          warnings.map((DocxWarning w) => w.code).toSet(),
          <DocxWarningCode>{
            DocxWarningCode.templateTagMalformed,
            DocxWarningCode.templateLimitExceeded,
          },
        );
        return watch.elapsed;
      }

      expect(superlinearGrowth(fill, small: 2500, large: 10000), isNull);
    }, timeout: const Timeout(Duration(minutes: 4)));
  });
}
