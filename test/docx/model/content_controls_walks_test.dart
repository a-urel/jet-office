// Tests that every walk of the model goes into a content control: what is
// edited, added, copied or moved inside one is resolved, numbered, related and
// saved as it is outside. They build documents in memory, so they run on the
// web as well.
import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/model/blocks.dart'
    show copyBlocks, maxBuiltTableNesting;
import 'package:jet_office/src/docx/model/inlines.dart' show copyInlines;
import 'package:jet_office/src/docx/model/template_copies.dart' show CopyResult;
import 'package:jet_office/src/opc/ooxml.dart';
import 'package:test/test.dart';

import '../../../tool/src/docx_ids.dart';
import '../../fixtures/m4_fixtures.dart' show png4x2;
import '../../support/read_xlsx.dart';
import '../support/docx_builder.dart';

const String _decls =
    'xmlns:w="${Ns.w}" xmlns:r="${Ns.rel}" xmlns:w14="${Ns.w14}"';

Uint8List _docx(String body) => buildDocx(
  document:
      '<w:document $_decls><w:body>$body<w:sectPr/></w:body></w:document>',
);

DocxDocument _open(
  String body, {
  DocxReadLimits limits = const DocxReadLimits(),
}) => DocxDocument.open(_docx(body), limits: limits);

String _r(String text) => '<w:r><w:t>$text</w:t></w:r>';

String _p(String inlines) => '<w:p>$inlines</w:p>';

String _sdt(String content, {String pr = ''}) =>
    '<w:sdt><w:sdtPr>$pr</w:sdtPr><w:sdtContent>$content</w:sdtContent>'
    '</w:sdt>';

String _id(int id) => '<w:id w:val="$id"/>';

String _main(DocxDocument doc) => utf8.decode(
  readXlsxBytes(Uint8List.fromList(doc.save().bytes))['word/document.xml']!,
);

DocxBlockContentControl _control(DocxDocument doc, [int index = 0]) =>
    doc.body.blocks[index] as DocxBlockContentControl;

void main() {
  group('added in a control, saved and read back:', () {
    late DocxDocument doc;
    late DocxParagraph p;

    setUp(() {
      doc = _open('${_sdt(_p(_r('a')))}${_p('')}');
      p = _control(doc).blocks.single as DocxParagraph;
    });

    DocxParagraph reopened() =>
        _control(DocxDocument.open(doc.save().bytes)).blocks.single
            as DocxParagraph;

    test('a picture', () {
      p.addPicture(OfficeImage(png4x2));
      final DocxRun run = reopened().inlines.last as DocxRun;
      expect((run.content.single as DocxPicture).image!.bytes, png4x2);
    });

    test('a link', () {
      p.addHyperlink('site', url: 'https://example.com/a');
      expect(
        (reopened().inlines.last as DocxHyperlink).url,
        'https://example.com/a',
      );
    });

    test('a chart', () {
      p.addChart(
        DocxChart(
          Chart(
            kind: ChartKind.column,
            series: <ChartSeries>[
              ChartSeries(
                name: ChartData<String>(values: const <String?>['S']),
                categories: ChartData<Object>(
                  values: const <Object?>['a', 'b'],
                ),
                values: ChartData<double>(values: const <double?>[1, 2]),
              ),
            ],
          ),
        ),
      );
      final DocxRun run = reopened().inlines.last as DocxRun;
      expect(run.content.single, isA<DocxChartDrawing>());
    });

    test('a bookmark', () {
      p.addBookmarkEnd(p.addBookmarkStart('mark'));
      final DocxParagraph after = reopened();
      final DocxBookmarkStart start =
          after.inlines[after.inlines.length - 2] as DocxBookmarkStart;
      expect(start.name, 'mark');
      expect((after.inlines.last as DocxBookmarkEnd).id, start.id);
    });

    test('a list number, warned about when no list has it', () {
      p.properties.numbering = DocxNumberingRef(9);
      final DocxWarning w = doc.save().warnings.single;
      expect(w.code, DocxWarningCode.numberingNotFound);
      expect(w.locations, <String>['body/sdt[0]/p[0]']);
      final DocxNumberingInstance list = doc.numbering.addBulletList();
      p.properties.numbering = DocxNumberingRef(list.id);
      expect(doc.save().warnings, isEmpty);
      expect(reopened().properties.numbering, DocxNumberingRef(list.id));
    });
  });

  test('a style in a control resolves in the document it goes to', () {
    String styled(String name) =>
        '<w:r><w:rPr><w:rStyle w:val="$name"/></w:rPr><w:t>x</w:t></w:r>';
    final DocxDocument from = _open(
      '${_sdt('${_p('${_r('a')}${_sdt(styled('Gone'))}')}'
      '<w:tbl><w:tr><w:tc>${_p(styled('Lost'))}</w:tc></w:tr></w:tbl>')}'
      '${_p('')}',
    );
    final DocxBlock control = from.body.blocks.first;
    from.body.removeBlockAt(0);
    final DocxDocument to = DocxDocument();
    to.styles;
    to.body.insertBlock(0, control);
    final DocxResult saved = to.save();
    expect(
      <String>[
        for (final DocxWarning w in saved.warnings)
          if (w.code == DocxWarningCode.styleNotFound)
            '${w.detail} ${w.locations.single}',
      ],
      <String>[
        'Gone body/sdt[0]/p[0]/r[1]',
        'Lost body/sdt[0]/tbl[0]/tr[0]/tc[0]/p[0]/r[0]',
      ],
    );
    final DocxDocument again = DocxDocument.open(saved.bytes);
    expect(_control(again).text, 'ax\nx');
  });

  test('a picture added in a control goes with it to another document', () {
    final DocxDocument from = _open('${_sdt(_p(_r('a')))}${_p('')}');
    (_control(from).blocks.single as DocxParagraph).addPicture(
      OfficeImage(png4x2),
    );
    final DocxBlockContentControl control = _control(from);
    from.body.removeBlockAt(0);
    final DocxDocument to = DocxDocument();
    to.body.insertBlock(0, control);
    final DocxParagraph p =
        _control(DocxDocument.open(to.save().bytes)).blocks.single
            as DocxParagraph;
    expect(
      ((p.inlines.last as DocxRun).content.single as DocxPicture).image!.bytes,
      png4x2,
    );
  });

  group('a copy of a control', () {
    const String comment =
        '<w:commentRangeStart w:id="4"/>'
        '<w:r><w:t>b</w:t></w:r><w:commentRangeEnd w:id="4"/>'
        '<w:r><w:commentReference w:id="4"/></w:r>';

    test('drops the annotations in it and keeps the original', () {
      final DocxDocument doc = _open(
        '${_sdt(_p('$comment${_sdt(comment)}'))}${_p('')}',
      );
      final String before = _main(doc);
      final CopyResult<DocxBlock> copy = copyBlocks(
        doc.body.blocks.sublist(0, 1),
        maxDepth: 256,
      );
      expect(copy.dropped, contains('commentRangeStart'));
      expect(copy.dropped, contains('commentReference'));
      expect(_main(doc), before);
      doc.body.insertBlock(1, copy.items.single);
      expect(RegExp('<w:comment').allMatches(_main(doc)), hasLength(6));
      expect(_control(doc, 1).text, 'bb');
    });

    test('saves an id of its own each time; the original keeps its', () {
      final DocxDocument doc = _open(
        '${_sdt(_p(_sdt(_r('a'), pr: _id(12))), pr: _id(11))}${_p('')}',
      );
      for (int i = 0; i < 2; i++) {
        doc.body.insertBlock(
          1,
          copyBlocks(doc.body.blocks.sublist(0, 1), maxDepth: 256).items.single,
        );
      }
      expect(
        <int?>[for (final c in doc.body.contentControls) c.id],
        <int?>[11, 12, null, null, null, null],
      );
      final Uint8List saved = doc.save().bytes;
      final List<int?> ids = <int?>[
        for (final c in DocxDocument.open(saved).body.contentControls) c.id,
      ];
      expect(ids.take(2), <int>[11, 12]);
      expect(ids.toSet(), hasLength(6));
      expect(ids, isNot(contains(null)));
      expect(duplicateIds(saved), isEmpty);
      // The copies' ids stay the save's, so the model still has none.
      expect(doc.body.contentControls.last.id, isNull);
    });

    test('among inlines saves an id of its own', () {
      final DocxDocument doc = _open(
        '${_p(_sdt(_r('a'), pr: _id(7)))}${_p('')}',
      );
      final DocxParagraph from = doc.body.blocks[0] as DocxParagraph;
      final DocxParagraph to = doc.body.blocks[1] as DocxParagraph;
      to.insertInline(0, copyInlines(from.inlines, maxDepth: 256).items.single);
      expect((to.inlines.single as DocxContentControl).id, isNull);
      final List<int?> ids = <int?>[
        for (final c in DocxDocument.open(
          doc.save().bytes,
        ).body.contentControls)
          c.id,
      ];
      expect(ids.first, 7);
      expect(ids.last, isNot(anyOf(7, isNull)));
    });

    test('keeps its other properties and its end properties', () {
      final DocxDocument doc = _open(
        '<w:sdt><w:sdtPr><w:alias w:val="T"/><w:tag w:val="t"/>'
        '<w:dataBinding w:xpath="/a" w:storeItemID="{0}"/><w:text/></w:sdtPr>'
        '<w:sdtEndPr><w:rPr><w:b/></w:rPr></w:sdtEndPr>'
        '<w:sdtContent>${_p(_r('a'))}</w:sdtContent></w:sdt>${_p('')}',
      );
      final DocxContentControl copy =
          copyBlocks(doc.body.blocks.sublist(0, 1), maxDepth: 256).items.single
              as DocxContentControl;
      expect(copy.title, 'T');
      expect(copy.tag, 't');
      expect(copy.isBound, isTrue);
      expect(copy.type, DocxContentControlType.plainText);
      doc.body.insertBlock(1, copy as DocxBlock);
      expect(RegExp('<w:sdtEndPr>').allMatches(_main(doc)), hasLength(2));
      expect(RegExp('<w:dataBinding ').allMatches(_main(doc)), hasLength(2));
    });
  });

  test('a repeated section copies a control that holds a section break', () {
    final DocxTemplate template = DocxTemplate(
      _docx(
        '${_p(_r('{{#a}}'))}'
        '${_sdt('<w:p><w:pPr><w:sectPr/></w:pPr>${_r('x')}</w:p>')}'
        '${_p(_r('{{/a}}'))}${_p('')}',
      ),
    );
    final DocxDocument filled = DocxDocument.open(
      template.fill(<String, Object?>{
        'a': <Object?>[<String, Object?>{}, <String, Object?>{}],
      }).bytes,
    );
    expect(
      filled.body.blocks.whereType<DocxBlockContentControl>(),
      hasLength(2),
    );
    expect(filled.sections, hasLength(1));
  });

  group('controls nest at most $maxBuiltTableNesting deep by the API', () {
    const DocxReadLimits deep = DocxReadLimits(maxDepth: 2000);

    String nested(int levels, String inner) {
      String out = inner;
      for (int i = 0; i < levels; i++) {
        out = _sdt(out);
      }
      return out;
    }

    test('among blocks, a cell in a control counted', () {
      DocxDocument open(int levels) => _open(
        '${nested(levels, _p(''))}'
        '${nested(30, '<w:tbl><w:tr><w:tc>${_p('')}</w:tc></w:tr></w:tbl>')}'
        '${_p('')}',
        limits: deep,
      );
      for (final (int levels, bool fits) in <(int, bool)>[
        (maxBuiltTableNesting - 30, true),
        (maxBuiltTableNesting - 29, false),
      ]) {
        final DocxDocument doc = open(levels);
        final DocxBlock control = doc.body.blocks.first;
        doc.body.removeBlockAt(0);
        DocxBlock at = doc.body.blocks.first;
        while (at is DocxBlockContentControl) {
          at = at.blocks.single;
        }
        final DocxTableCell cell = (at as DocxTable).rows.single.cells.single;
        if (fits) {
          cell.insertBlock(0, control);
          expect(doc.body.contentControls, hasLength(maxBuiltTableNesting));
        } else {
          expect(() => cell.insertBlock(0, control), throwsArgumentError);
          expect(cell.blocks, hasLength(1));
          doc.body.insertBlock(0, control);
        }
      }
    });

    test('among inlines', () {
      for (final (int levels, bool fits) in <(int, bool)>[
        (maxBuiltTableNesting, true),
        (maxBuiltTableNesting + 1, false),
      ]) {
        final DocxDocument doc = _open(
          '${_p(nested(levels, _r('x')))}${_p('')}',
          limits: deep,
        );
        final DocxParagraph p = doc.body.blocks.first as DocxParagraph;
        final DocxInline control = p.inlines.single;
        p.removeInlineAt(0);
        void insert() =>
            (doc.body.blocks.last as DocxParagraph).insertInline(0, control);
        fits ? insert() : expect(insert, throwsArgumentError);
      }
    });
  });
}
