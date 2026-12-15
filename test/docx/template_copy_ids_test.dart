// Tests the ids a save gives what the template fill's copies hold (T2,
// decision 0024; plan T2, Rulings 4 and 9): a copied drawing gets a new
// `wp:docPr` id, a copied revision a new `w:id` in the one id space of
// bookmarks, comments and revisions, a copied content control a new
// `w:sdtPr/w:id`, and a copied paragraph loses `w14:paraId` and `w14:textId`,
// while a document without copies saves byte for byte as before. They build
// documents in memory, so they run on the web as well.
import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/model/blocks.dart' show copyBlocks;
import 'package:jet_office/src/docx/model/inlines.dart'
    show copyInlines, splitRunAt;
import 'package:jet_office/src/opc/ooxml.dart';
import 'package:jet_office/src/xml/xml_pull_reader.dart';
import 'package:test/test.dart';

import '../../tool/src/docx_ids.dart';
import '../fixtures/docx_fixtures.dart';
import '../support/read_xlsx.dart';
import 'support/docx_builder.dart';

const String _pic = 'http://schemas.openxmlformats.org/drawingml/2006/picture';
const String _a = 'http://schemas.openxmlformats.org/drawingml/2006/main';
const String _wps =
    'http://schemas.microsoft.com/office/word/2010/wordprocessingShape';

const String _decls =
    'xmlns:w="${Ns.w}" xmlns:r="${Ns.rel}" xmlns:wp="${Ns.wp}" '
    'xmlns:w14="${Ns.w14}" xmlns:mc="${Ns.mc}" xmlns:a="$_a" '
    'xmlns:pic="$_pic" xmlns:wps="$_wps"';

/// A run of an inline picture whose `wp:docPr` and `pic:cNvPr` ids are [id].
String _picture(String id) =>
    '<w:r><w:drawing><wp:inline><wp:extent cx="50800" cy="25400"/>'
    '<wp:docPr id="$id" name="Picture $id"/>'
    '<a:graphic><a:graphicData uri="$_pic"><pic:pic><pic:nvPicPr>'
    '<pic:cNvPr id="$id" name="Picture $id"/><pic:cNvPicPr/></pic:nvPicPr>'
    '<pic:blipFill><a:blip r:embed="rId9"/></pic:blipFill><pic:spPr/>'
    '</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r>';

Uint8List _docx(String body, {String? header}) {
  if (header == null) {
    return buildDocx(
      document:
          '<w:document $_decls><w:body>$body<w:sectPr/></w:body>'
          '</w:document>',
    );
  }
  return buildDocx(
    document:
        '<w:document $_decls><w:body>$body<w:sectPr>'
        '<w:headerReference w:type="default" r:id="rId11"/></w:sectPr>'
        '</w:body></w:document>',
    extra: <String, List<int>>{
      '[Content_Types].xml': utf8.encode(
        '<Types xmlns="$contentTypesNs">'
        '<Default Extension="rels" ContentType="${ContentType.relationships}"/>'
        '<Override PartName="/word/document.xml" '
        'ContentType="${ContentType.wmlDocument}"/>'
        '<Override PartName="/word/header1.xml" '
        'ContentType="${ContentType.wmlHeader}"/></Types>',
      ),
      'word/_rels/document.xml.rels': utf8.encode(
        '<Relationships xmlns="$packageRelsNs">'
        '<Relationship Id="rId11" Type="${RelType.header}" '
        'Target="header1.xml"/></Relationships>',
      ),
      'word/header1.xml': utf8.encode('<w:hdr $_decls>$header</w:hdr>'),
    },
  );
}

DocxDocument _open(String body, {String? header}) =>
    DocxDocument.open(_docx(body, header: header));

/// One element of a saved part: its namespace, local name, attributes by
/// qualified name and its parent's local name.
typedef _Element = ({
  String ns,
  String name,
  Map<String, String> attributes,
  String parent,
});

/// Every element of [part] in the saved [bytes], in order.
List<_Element> _elements(Uint8List bytes, String part) {
  final XmlPullReader r = XmlPullReader(
    utf8.decode(readXlsxBytes(bytes)[part]!),
  );
  final List<String> open = <String>[''];
  final List<_Element> out = <_Element>[];
  while (r.next()) {
    if (r.eventType == XmlEventType.startElement) {
      out.add((
        ns: r.namespaceUri,
        name: r.localName,
        attributes: <String, String>{
          for (int i = 0; i < r.attributeCount; i++)
            r.attributeQualifiedName(i): r.attributeValue(i),
        },
        parent: open.last,
      ));
      open.add(r.localName);
    } else if (r.eventType == XmlEventType.endElement) {
      open.removeLast();
    }
  }
  return out;
}

List<String> _docPrIds(Uint8List bytes, [String part = 'word/document.xml']) =>
    <String>[
      for (final _Element e in _elements(bytes, part))
        if (e.ns == Ns.wp && e.name == 'docPr') e.attributes['id']!,
    ];

List<String> _cNvPrIds(Uint8List bytes) => <String>[
  for (final _Element e in _elements(bytes, 'word/document.xml'))
    if (e.ns == _pic && e.name == 'cNvPr') e.attributes['id']!,
];

/// The `w:id` of every `w:<name>` of the main part.
List<String> _wIds(Uint8List bytes, String name) => <String>[
  for (final _Element e in _elements(bytes, 'word/document.xml'))
    if (e.ns == Ns.w && e.name == name) e.attributes['w:id']!,
];

List<String> _sdtIds(Uint8List bytes) => <String>[
  for (final _Element e in _elements(bytes, 'word/document.xml'))
    if (e.ns == Ns.w && e.name == 'id' && e.parent == 'sdtPr')
      e.attributes['w:val']!,
];

DocxParagraph _p(DocxStory story, int index) =>
    story.blocks[index] as DocxParagraph;

/// Inserts copies of the inlines of paragraph [from] of [story] at the end of
/// paragraph [to], [times] times.
void _copyInto(DocxStory story, int from, int to, {int times = 1}) {
  for (int t = 0; t < times; t++) {
    for (final DocxInline inline in copyInlines(
      maxDepth: _depth,
      _p(story, from).inlines,
    ).items) {
      _p(story, to).insertInline(_p(story, to).inlines.length, inline);
    }
  }
}

/// The nesting a copy reads kept elements to, as the default read limits.
const int _depth = 256;

void main() {
  test('an unmarked document saves its parts byte-equal', () {
    for (final DocxFixture fixture in docxFixtures()) {
      final Uint8List bytes = fixture.build().bytes;
      final DocxDocument doc = DocxDocument.open(bytes);
      doc.body.blocks;
      final Map<String, Uint8List> saved = readXlsxBytes(doc.save().bytes);
      final Map<String, Uint8List> original = readXlsxBytes(bytes);
      expect(saved.keys, unorderedEquals(original.keys), reason: fixture.name);
      for (final String part in original.keys) {
        expect(saved[part], original[part], reason: '${fixture.name} $part');
      }
    }
  });

  test('copied pictures get new docPr ids, cNvPr equal to their docPr', () {
    final DocxDocument doc = _open(
      '<w:p>${_picture('7')}</w:p><w:p/>',
      header: '<w:p>${_picture('30')}</w:p>',
    );
    _copyInto(doc.body, 0, 1, times: 2);

    final Uint8List saved = doc.save().bytes;

    final List<String> ids = _docPrIds(saved);
    expect(ids, hasLength(3));
    expect(ids.first, '7');
    expect(ids.toSet(), hasLength(3));
    for (final String id in ids.skip(1)) {
      expect(int.parse(id), greaterThan(30));
    }
    expect(_cNvPrIds(saved), ids);
  });

  test('a copied chart is a chart with a new docPr id and a part of its '
      'own', () {
    const String chartNs =
        'http://schemas.openxmlformats.org/drawingml/2006/chart';
    final DocxDocument doc = DocxDocument.open(
      buildDocx(
        document:
            '<w:document $_decls><w:body><w:p><w:r><w:drawing><wp:inline>'
            '<wp:extent cx="5486400" cy="3200400"/>'
            '<wp:docPr id="7" name="Chart 7"/><a:graphic>'
            '<a:graphicData uri="$chartNs"><c:chart xmlns:c="$chartNs" '
            'r:id="rId5"/></a:graphicData></a:graphic></wp:inline>'
            '</w:drawing></w:r></w:p><w:p/><w:sectPr/></w:body></w:document>',
        extra: <String, List<int>>{
          '[Content_Types].xml': utf8.encode(
            '<Types xmlns="$contentTypesNs"><Default Extension="rels" '
            'ContentType="${ContentType.relationships}"/>'
            '<Override PartName="/word/document.xml" '
            'ContentType="${ContentType.wmlDocument}"/>'
            '<Override PartName="/word/charts/chart1.xml" ContentType='
            '"application/vnd.openxmlformats-officedocument.drawingml.'
            'chart+xml"/></Types>',
          ),
          'word/_rels/document.xml.rels': utf8.encode(
            '<Relationships xmlns="$packageRelsNs"><Relationship Id="rId5" '
            'Type="http://schemas.openxmlformats.org/officeDocument/2006/'
            'relationships/chart" Target="charts/chart1.xml"/>'
            '</Relationships>',
          ),
          'word/charts/chart1.xml': utf8.encode('<c:chartSpace/>'),
        },
      ),
    );
    _copyInto(doc.body, 0, 1, times: 2);
    final List<DocxChartDrawing> charts = <DocxChartDrawing>[
      for (final DocxParagraph p in doc.body.blocks.cast<DocxParagraph>())
        for (final DocxRun r in p.inlines.whereType<DocxRun>())
          ...r.content.whereType<DocxChartDrawing>(),
    ];
    expect(charts, hasLength(3));
    expect(charts.toSet(), hasLength(3), reason: 'each copy its own object');
    expect(charts.map((DocxChartDrawing c) => c.name).toSet(), <String>{
      'Chart 7',
    });

    final Uint8List saved = doc.save().bytes;

    final List<String> ids = _docPrIds(saved);
    expect(ids, hasLength(3));
    expect(ids.first, '7');
    expect(ids.toSet(), hasLength(3));
    // Each copy names a part of its own (C3 plan P3, Task 3.3), a copy of
    // the part as read.
    final Map<String, Uint8List> parts = readXlsxBytes(saved);
    final List<String> rIds = <String>[
      for (final Match m in RegExp(
        r'<c:chart [^>]*r:id="([^"]+)"',
      ).allMatches(utf8.decode(parts['word/document.xml']!)))
        m[1]!,
    ];
    expect(rIds, hasLength(3));
    expect(rIds.first, 'rId5');
    expect(rIds.toSet(), hasLength(3));
    expect(utf8.decode(parts['word/charts/chart2.xml']!), '<c:chartSpace/>');
    expect(utf8.decode(parts['word/charts/chart3.xml']!), '<c:chartSpace/>');
    expect(duplicateIds(saved), isEmpty);
    final DocxDocument back = DocxDocument.open(saved);
    expect(<DocxChartDrawing>[
      for (final DocxParagraph p in back.body.blocks.cast<DocxParagraph>())
        for (final DocxRun r in p.inlines.whereType<DocxRun>())
          ...r.content.whereType<DocxChartDrawing>(),
    ], hasLength(3));
  });

  test('copies of a read and an added chart get their own parts and '
      'workbooks; two drawings naming one part are found', () {
    final DocxDocument source = DocxDocument();
    (source.body.blocks.first as DocxParagraph).addChart(
      DocxChart(
        Chart(
          kind: ChartKind.column,
          series: <ChartSeries>[
            ChartSeries(
              name: ChartData<String>(values: <String?>['North']),
              categories: ChartData<Object>(values: <Object?>['Q1', 'Q2']),
              values: ChartData<double>(values: <double?>[1, 2]),
            ),
          ],
        ),
      ),
    );
    source.body.addParagraph();
    final Uint8List input = source.save().bytes;
    final DocxDocument doc = DocxDocument.open(input);
    final DocxParagraph first = doc.body.blocks.first as DocxParagraph;
    first.addChart(
      DocxChart(
        Chart(
          kind: ChartKind.pie,
          series: <ChartSeries>[
            ChartSeries(
              name: ChartData<String>(values: <String?>['Share']),
              categories: ChartData<Object>(values: <Object?>['a', 'b']),
              values: ChartData<double>(values: <double?>[3, 4]),
            ),
          ],
        ),
      ),
    );
    _copyInto(doc.body, 0, 1, times: 2);

    final Uint8List saved = doc.save().bytes;

    final Map<String, Uint8List> parts = readXlsxBytes(saved);
    final List<String> charts =
        parts.keys.where((String k) => k.startsWith('word/charts/c')).toList()
          ..sort();
    expect(charts, hasLength(6));
    expect(
      parts.keys.where((String k) => k.startsWith('word/embeddings/')),
      hasLength(6),
    );
    for (final String chart in charts) {
      final String name = chart.substring('word/charts/'.length);
      expect(
        utf8.decode(parts['word/charts/_rels/$name.rels']!),
        contains('../embeddings/Microsoft_Excel_Worksheet'),
      );
    }
    expect(duplicateIds(saved), isEmpty);
    expect(duplicateIds(saved, template: input), isEmpty);
    expect(doc.save().bytes, saved, reason: 'the copies save the same twice');

    // The check finds two drawings naming one part.
    final String main = utf8.decode(parts['word/document.xml']!);
    final RegExp chartId = RegExp(r'(<c:chart [^>]*r:id=")(rId\d+)"');
    final String firstId = chartId.firstMatch(main)![2]!;
    final String twice = main.replaceAllMapped(
      chartId,
      (Match m) => '${m[1]}$firstId"',
    );
    expect(twice, isNot(main));
    final Map<String, List<int>> broken = <String, List<int>>{
      ...parts,
      'word/document.xml': utf8.encode(twice),
    };
    expect(
      duplicateIds(buildZip(broken)),
      contains(startsWith('chart part id /word/')),
    );

    // Not when the story's relationships part cannot be read: the model
    // reads those charts as opaque content, which copies repeat as read.
    final String rels = utf8.decode(parts['word/_rels/document.xml.rels']!);
    expect(
      duplicateIds(
        buildZip(<String, List<int>>{
          ...broken,
          'word/_rels/document.xml.rels': utf8.encode(
            rels.replaceFirst('charts/chart', 'charts/c<w:r>hart'),
          ),
        }),
      ),
      isEmpty,
    );
    // Nor when the relationship names a part the file lacks or is of
    // another type: the model reads such a chart as opaque too.
    expect(
      duplicateIds(
        buildZip(<String, List<int>>{
          ...parts,
          'word/document.xml': utf8.encode(
            main.replaceAllMapped(chartId, (Match m) => '${m[1]}rId4"'),
          ),
        }),
      ),
      isEmpty,
      reason: 'rId4 is no chart relationship',
    );
    expect(
      duplicateIds(
        buildZip(<String, List<int>>{
          ...broken,
          'word/_rels/document.xml.rels': utf8.encode(
            rels.replaceAll('charts/chart', 'charts/c&lt;w:r&gt;hart'),
          ),
        }),
      ),
      isEmpty,
    );
  });

  test('fill({}) gives a template with charts back unchanged', () {
    final DocxDocument source = DocxDocument();
    (source.body.blocks.first as DocxParagraph)
      ..addRun('{{#rows}}')
      ..addChart(
        DocxChart(
          Chart(
            kind: ChartKind.column,
            series: <ChartSeries>[
              ChartSeries(
                name: ChartData<String>(values: <String?>['North']),
                categories: ChartData<Object>(values: <Object?>['Q1']),
                values: ChartData<double>(values: <double?>[1]),
              ),
            ],
          ),
        ),
      )
      ..addRun('{{/rows}}');
    source.body.addParagraph();
    final Uint8List template = source.save().bytes;
    expect(DocxTemplate(template).fill(<String, Object?>{}).bytes, template);
    final Uint8List twice = DocxTemplate(template).fill(<String, Object?>{
      'rows': <Map<String, Object?>>[<String, Object?>{}, <String, Object?>{}],
    }).bytes;
    expect(duplicateIds(twice, template: template), isEmpty);
    expect(
      readXlsxBytes(
        twice,
      ).keys.where((String k) => k.startsWith('word/charts/c')),
      hasLength(2),
    );
  });

  test('a drawing inside a copied content control gets a new id', () {
    final DocxDocument doc = _open(
      '<w:sdt><w:sdtPr><w:id w:val="3"/></w:sdtPr><w:sdtContent>'
      '<w:p>${_picture('7')}</w:p></w:sdtContent></w:sdt><w:p/>',
      header: '<w:p>${_picture('30')}</w:p>',
    );
    final DocxBlock sdt = doc.body.blocks.first;
    expect(sdt, isA<DocxBlockContentControl>());
    final List<DocxBlock> copies = <DocxBlock>[
      ...copyBlocks(maxDepth: _depth, <DocxBlock>[sdt]).items,
      ...copyBlocks(maxDepth: _depth, <DocxBlock>[sdt]).items,
    ];
    for (int i = 0; i < copies.length; i++) {
      doc.body.insertBlock(1 + i, copies[i]);
    }

    final Uint8List saved = doc.save().bytes;

    final List<String> ids = _docPrIds(saved);
    expect(ids, hasLength(3));
    expect(ids.first, '7');
    expect(ids.toSet(), hasLength(3));
    for (final String id in ids.skip(1)) {
      expect(int.parse(id), greaterThan(30));
    }
    expect(_cNvPrIds(saved), ids);
    expect(_docPrIds(saved, 'word/header1.xml'), <String>['30']);
  });

  test('a drawing inside copied mc:AlternateContent run content gets a new '
      'id', () {
    final DocxDocument doc = _open(
      '<w:p><w:r><mc:AlternateContent><mc:Choice Requires="wps">'
      '<w:drawing><wp:anchor><wp:docPr id="12" name="Shape"/></wp:anchor>'
      '</w:drawing></mc:Choice><mc:Fallback><w:pict/></mc:Fallback>'
      '</mc:AlternateContent></w:r></w:p><w:p/>',
      header: '<w:p>${_picture('30')}</w:p>',
    );
    doc.body.insertBlock(
      1,
      copyBlocks(maxDepth: _depth, <DocxBlock>[_p(doc.body, 0)]).items[0],
    );

    final List<String> ids = _docPrIds(doc.save().bytes);

    expect(ids, hasLength(2));
    expect(ids.first, '12');
    expect(int.parse(ids[1]), greaterThan(30));
  });

  test('copied revisions get new w:id above every annotation id of the '
      'file', () {
    final DocxDocument doc = _open(
      '<w:p><w:bookmarkStart w:id="3" w:name="b"/>'
      '<w:commentRangeStart w:id="9"/>'
      '<w:ins w:id="5" w:author="A"><w:r><w:t>x</w:t></w:r></w:ins>'
      '<w:commentRangeEnd w:id="9"/><w:bookmarkEnd w:id="3"/></w:p><w:p/>',
    );
    _copyInto(doc.body, 0, 1);

    final Uint8List saved = doc.save().bytes;

    expect(_wIds(saved, 'ins'), <String>['5', '10']);
  });

  test('copied revisions inside runs and properties are renumbered', () {
    final DocxDocument doc = _open(
      '<w:p><w:pPr><w:rPr><w:ins w:id="2" w:author="A"/></w:rPr></w:pPr>'
      '<w:r><w:rPr><w:b/><w:rPrChange w:id="4" w:author="A"><w:rPr/>'
      '</w:rPrChange></w:rPr><w:t>x</w:t></w:r>'
      '<w:del w:id="6" w:author="A"><w:r><w:delText>y</w:delText></w:r>'
      '</w:del></w:p>',
    );
    doc.body.insertBlock(
      1,
      copyBlocks(maxDepth: _depth, <DocxBlock>[_p(doc.body, 0)]).items[0],
    );

    final Uint8List saved = doc.save().bytes;

    expect(_wIds(saved, 'ins').first, '2');
    expect(_wIds(saved, 'rPrChange').first, '4');
    expect(_wIds(saved, 'del').first, '6');
    final Set<String> all = <String>{
      ..._wIds(saved, 'ins'),
      ..._wIds(saved, 'rPrChange'),
      ..._wIds(saved, 'del'),
    };
    expect(all, hasLength(6));
    for (final String id in <String>[
      _wIds(saved, 'ins')[1],
      _wIds(saved, 'rPrChange')[1],
      _wIds(saved, 'del')[1],
    ]) {
      expect(int.parse(id), greaterThan(6));
    }
  });

  test('copied content controls get new w:sdtPr ids', () {
    final DocxDocument doc = _open(
      '<w:sdt><w:sdtPr><w:id w:val="-12345"/></w:sdtPr><w:sdtContent>'
      '<w:p><w:r><w:t>a</w:t></w:r></w:p></w:sdtContent></w:sdt>'
      '<w:sdt><w:sdtPr><w:id w:val="77"/></w:sdtPr><w:sdtContent>'
      '<w:p><w:r><w:t>b</w:t></w:r></w:p></w:sdtContent></w:sdt>'
      '<w:p/>',
    );
    final List<DocxBlock> copies = copyBlocks(
      maxDepth: _depth,
      doc.body.blocks.sublist(0, 2),
    ).items;
    for (int i = 0; i < copies.length; i++) {
      doc.body.insertBlock(2 + i, copies[i]);
    }

    final List<String> ids = _sdtIds(doc.save().bytes);

    expect(ids.take(2), <String>['-12345', '77']);
    expect(ids.toSet(), hasLength(4));
    for (final String id in ids.skip(2)) {
      expect(int.parse(id), greaterThan(77));
    }
  });

  test('a split copied run gives its second half new revision and drawing '
      'ids', () {
    final DocxDocument doc = _open(
      '<w:p><w:r><w:rPr><w:b/><w:rPrChange w:id="7" w:author="A"><w:rPr/>'
      '</w:rPrChange></w:rPr><w:t>ab</w:t><w:drawing><wp:inline>'
      '<wp:extent cx="50800" cy="25400"/><wp:docPr id="3" name="P"/>'
      '<a:graphic><a:graphicData uri="$_pic"><pic:pic><pic:nvPicPr>'
      '<pic:cNvPr id="3" name="P"/><pic:cNvPicPr/></pic:nvPicPr>'
      '<pic:blipFill><a:blip r:embed="rId9"/></pic:blipFill><pic:spPr/>'
      '</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r>'
      '</w:p><w:p/>',
    );
    final DocxRun copy =
        copyInlines(maxDepth: _depth, _p(doc.body, 0).inlines).items.single
            as DocxRun;
    _p(doc.body, 1).insertInline(0, copy);
    splitRunAt(copy, 0, 1);

    final Uint8List saved = doc.save().bytes;

    final List<String> changes = _wIds(saved, 'rPrChange');
    expect(changes, hasLength(3));
    expect(changes.first, '7');
    expect(changes.toSet(), hasLength(3));
    final List<String> drawings = _docPrIds(saved);
    expect(drawings, hasLength(2));
    expect(drawings.first, '3');
    expect(drawings[1], isNot('3'));
    expect(_cNvPrIds(saved), drawings);
  });

  test('splitting a run whose properties hold a revision gives each half '
      'its own id', () {
    final DocxDocument doc = _open(
      '<w:p><w:r><w:rPr><w:b/><w:rPrChange w:id="7" w:author="A"><w:rPr/>'
      '</w:rPrChange></w:rPr><w:t>ab</w:t></w:r></w:p>',
    );
    splitRunAt(_p(doc.body, 0).inlines.single as DocxRun, 0, 1);

    expect(_wIds(doc.save().bytes, 'rPrChange'), <String>['7', '8']);
  });

  test('an id past the largest 32-bit integer takes the lowest free one', () {
    final DocxDocument doc = _open(
      '<w:sdt><w:sdtPr><w:id w:val="2147483647"/></w:sdtPr><w:sdtContent>'
      '<w:p><w:ins w:id="2147483647" w:author="A"><w:r><w:t>a</w:t></w:r>'
      '</w:ins><w:ins w:id="0" w:author="A"><w:r><w:t>b</w:t></w:r>'
      '</w:ins></w:p></w:sdtContent></w:sdt><w:p/>',
    );
    doc.body.insertBlock(
      1,
      copyBlocks(maxDepth: _depth, <DocxBlock>[doc.body.blocks.first]).items[0],
    );

    final Uint8List saved = doc.save().bytes;

    expect(_sdtIds(saved), <String>['2147483647', '1']);
    expect(_wIds(saved, 'ins'), <String>['2147483647', '0', '1', '2']);
  });

  test('two drawings of one old id in a copy get two new ids', () {
    final DocxDocument doc = _open(
      '<w:p>${_picture('1')}${_picture('1')}</w:p><w:p/>',
    );
    _copyInto(doc.body, 0, 1);

    final List<String> ids = _docPrIds(doc.save().bytes);

    expect(ids, hasLength(4));
    expect(ids.take(2), <String>['1', '1']);
    expect(ids.skip(2).toSet(), hasLength(2));
    expect(ids.skip(2), isNot(contains('1')));
  });

  test('each picture of a copied group gets its own new id', () {
    const String wpg =
        'http://schemas.microsoft.com/office/word/2010/wordprocessingGroup';
    String pic(String id) =>
        '<pic:pic><pic:nvPicPr><pic:cNvPr id="$id" name="P$id"/>'
        '<pic:cNvPicPr/></pic:nvPicPr><pic:blipFill/><pic:spPr/></pic:pic>';
    final DocxDocument doc = _open(
      '<w:p><w:r><w:drawing><wp:inline><wp:extent cx="1" cy="1"/>'
      '<wp:docPr id="5" name="Group 5"/><a:graphic>'
      '<a:graphicData uri="$wpg"><wpg:wgp xmlns:wpg="$wpg"><wpg:cNvGrpSpPr/>'
      '<wpg:grpSpPr/>${pic('6')}${pic('7')}</wpg:wgp></a:graphicData>'
      '</a:graphic></wp:inline></w:drawing></w:r></w:p><w:p/>',
    );
    _copyInto(doc.body, 0, 1);

    final Uint8List saved = doc.save().bytes;

    final List<String> docPr = _docPrIds(saved);
    final List<String> cNvPr = _cNvPrIds(saved);
    expect(docPr.first, '5');
    expect(cNvPr.take(2), <String>['6', '7']);
    final Set<String> all = <String>{...docPr, ...cNvPr};
    expect(all, hasLength(6));
  });

  test('copies lose w14:paraId and w14:textId', () {
    final DocxDocument doc = _open(
      '<w:p w14:paraId="1A2B3C4D" w14:textId="77777777" w:rsidR="00AB12CD">'
      '<w:r><w:t>x</w:t></w:r></w:p>',
    );
    doc.body.insertBlock(
      1,
      copyBlocks(maxDepth: _depth, <DocxBlock>[_p(doc.body, 0)]).items[0],
    );

    final List<Map<String, String>> paragraphs = <Map<String, String>>[
      for (final _Element e in _elements(doc.save().bytes, 'word/document.xml'))
        if (e.ns == Ns.w && e.name == 'p') e.attributes,
    ];

    expect(paragraphs, hasLength(2));
    expect(paragraphs[0]['w14:paraId'], '1A2B3C4D');
    expect(paragraphs[0]['w14:textId'], '77777777');
    expect(paragraphs[1].containsKey('w14:paraId'), isFalse);
    expect(paragraphs[1].containsKey('w14:textId'), isFalse);
    expect(paragraphs[1]['w:rsidR'], '00AB12CD');
  });

  test('one old id repeated in a copy maps to one new id', () {
    final DocxDocument doc = _open(
      '<w:p><w:r><mc:AlternateContent>'
      '<mc:Choice Requires="wps"><w:drawing><wp:anchor>'
      '<wp:docPr id="4" name="Shape 4"/></wp:anchor></w:drawing></mc:Choice>'
      '<mc:Fallback><w:drawing><wp:inline><wp:docPr id="4" name="Shape 4"/>'
      '</wp:inline></w:drawing></mc:Fallback>'
      '</mc:AlternateContent></w:r></w:p><w:p/>',
    );
    _copyInto(doc.body, 0, 1);

    final List<String> ids = _docPrIds(doc.save().bytes);

    expect(ids, hasLength(4));
    expect(ids.take(2), <String>['4', '4']);
    expect(ids[2], ids[3]);
    expect(ids[2], isNot('4'));
  });

  test('a copy inside a copy is renumbered once', () {
    final DocxDocument doc = _open(
      '<w:p><w:ins w:id="5" w:author="A"><w:r><w:t>x</w:t></w:r></w:ins>'
      '</w:p>',
    );
    final DocxBlock copy = copyBlocks(maxDepth: _depth, <DocxBlock>[
      _p(doc.body, 0),
    ]).items[0];
    doc.body.insertBlock(1, copy);
    doc.body.insertBlock(
      2,
      copyBlocks(maxDepth: _depth, <DocxBlock>[copy]).items[0],
    );

    final List<String> ids = _wIds(doc.save().bytes, 'ins');

    expect(ids, hasLength(3));
    expect(ids.toSet(), hasLength(3));
    expect(ids, <Object>['5', '6', '7']);
  });

  test('an inline copy inside a block copy is renumbered by its own mark', () {
    final DocxDocument doc = _open(
      '<w:p><w:ins w:id="5" w:author="A"><w:r><w:t>x</w:t></w:r></w:ins>'
      '</w:p>',
    );
    final DocxParagraph copy =
        copyBlocks(maxDepth: _depth, <DocxBlock>[_p(doc.body, 0)]).items[0]
            as DocxParagraph;
    doc.body.insertBlock(1, copy);
    for (final DocxInline inline in copyInlines(
      maxDepth: _depth,
      _p(doc.body, 0).inlines,
    ).items) {
      copy.insertInline(copy.inlines.length, inline);
    }

    final List<String> ids = _wIds(doc.save().bytes, 'ins');

    expect(ids, hasLength(3));
    expect(ids.toSet(), hasLength(3));
  });

  test("a file's own processing instruction of the copy's name stays in the "
      'source and disturbs no renewal', () {
    final DocxDocument doc = _open(
      '<w:p><w:ins w:id="5" w:author="A"><?jet-office-copy-end?>'
      '<w:r><w:t>x</w:t></w:r><?jet-office-copy?></w:ins></w:p><w:p/>',
    );
    _copyInto(doc.body, 0, 1);

    final Uint8List saved = doc.save().bytes;

    expect(_wIds(saved, 'ins'), <String>['5', '6']);
    final String main = utf8.decode(readXlsxBytes(saved)['word/document.xml']!);
    expect('<?jet-office-copy?>'.allMatches(main), hasLength(1));
    expect('<?jet-office-copy-end?>'.allMatches(main), hasLength(1));
  });

  test('built bookmark ids and fresh revision ids never collide', () {
    final DocxDocument doc = _open(
      '<w:p><w:ins w:id="5" w:author="A"><w:r><w:t>x</w:t></w:r></w:ins>'
      '</w:p><w:p/>',
    );
    final DocxParagraph target = _p(doc.body, 1);
    final DocxBookmarkStart start = target.addBookmarkStart('mark');
    _copyInto(doc.body, 0, 1);
    target.addBookmarkEnd(start);

    final Uint8List saved = doc.save().bytes;

    final List<String> ins = _wIds(saved, 'ins');
    final List<String> bookmarks = _wIds(saved, 'bookmarkStart');
    expect(ins, hasLength(2));
    expect(bookmarks, hasLength(1));
    expect(<String>{...ins, ...bookmarks}, hasLength(3));
    expect(int.parse(bookmarks.single), greaterThan(5));
    expect(int.parse(ins[1]), greaterThan(5));
  });

  test("a built bookmark's id is above every revision id of the file", () {
    final DocxDocument doc = _open(
      '<w:p><w:bookmarkStart w:id="1" w:name="b"/>'
      '<w:ins w:id="40" w:author="A"><w:r><w:t>x</w:t></w:r></w:ins>'
      '<w:bookmarkEnd w:id="1"/></w:p><w:p/>',
    );
    final DocxParagraph target = _p(doc.body, 1);
    target.addBookmarkEnd(target.addBookmarkStart('mark'));

    expect(_wIds(doc.save().bytes, 'bookmarkStart'), <String>['1', '41']);
  });

  test('saving twice gives the same bytes', () {
    final DocxDocument doc = _open(
      '<w:p w14:paraId="1A2B3C4D">${_picture('7')}'
      '<w:ins w:id="5" w:author="A"><w:r><w:t>x</w:t></w:r></w:ins></w:p>'
      '<w:sdt><w:sdtPr><w:id w:val="77"/></w:sdtPr><w:sdtContent>'
      '<w:p/></w:sdtContent></w:sdt><w:p/>',
    );
    _copyInto(doc.body, 0, 2, times: 2);
    for (final DocxBlock block in copyBlocks(
      maxDepth: _depth,
      doc.body.blocks.sublist(0, 2),
    ).items.reversed) {
      doc.body.insertBlock(3, block);
    }

    expect(doc.save().bytes, doc.save().bytes);
  });

  test('ids in a header copy are unique across body and header', () {
    final DocxDocument doc = _open(
      '<w:p>${_picture('1')}</w:p><w:p/>',
      header: '<w:p>${_picture('2')}</w:p><w:p/>',
    );
    final DocxHeaderFooter header = doc.sections.first.header;
    _copyInto(doc.body, 0, 1);
    _copyInto(header, 0, 1);

    final Uint8List saved = doc.save().bytes;

    final List<String> ids = <String>[
      ..._docPrIds(saved),
      ..._docPrIds(saved, 'word/header1.xml'),
    ];
    expect(ids, hasLength(4));
    expect(ids.toSet(), hasLength(4));
  });
}
