// ignore_for_file: avoid_dynamic_calls
// Pins what the exported run and paragraph properties, styles and document
// defaults offer: only the typed members (and clear), none of the untyped
// property set behind them or of the styles part's internals. It
// imports the public library only, so it runs on the web as well.
import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/opc/ooxml.dart' show Ns;
import 'package:test/test.dart';

import 'support/docx_builder.dart';
import 'support/numbering_documents.dart';

/// The members of the internal property set, as calls on [p].
Map<String, void Function()> _internalCalls(dynamic p, String child) =>
    <String, void Function()>{
      'setValue': () => p.setValue(child, 1e9),
      'valueOf': () => p.valueOf(child),
      'isSet': () => p.isSet(child),
      'stateOf': () => p.stateOf(child),
      'restore': () => p.restore(child, null),
      'clearChild': () => p.clearChild(child),
      'writeTo': () => p.writeTo(null, 'rPr'),
      'source': () => p.source,
      'schema': () => p.schema,
      'writesNothing': () => p.writesNothing,
    };

void main() {
  test('DocxRunProperties exposes no member of the internal property set', () {
    final dynamic p = DocxRun('a').properties;
    _internalCalls(p, 'sz').forEach((String name, void Function() call) {
      expect(call, throwsA(isA<NoSuchMethodError>()), reason: name);
    });
    expect((p as DocxRunProperties).sizePt, isNull);
  });

  test(
    'DocxParagraphProperties exposes no member of the internal property set',
    () {
      final dynamic p = DocxParagraph().properties;
      _internalCalls(p, 'ind').forEach((String name, void Function() call) {
        expect(call, throwsA(isA<NoSuchMethodError>()), reason: name);
      });
      expect((p as DocxParagraphProperties).indentation, isNull);
    },
  );

  test('DocxSection exposes no member of the internal property set', () {
    final dynamic s = DocxDocument().sections.single;
    _internalCalls(s, 'pgSz').forEach((String name, void Function() call) {
      expect(call, throwsA(isA<NoSuchMethodError>()), reason: name);
    });
    expect((s as DocxSection).pageSize, isNotNull);
  });

  test('DocxStyle exposes no member of the internal property set', () {
    final dynamic s = DocxStyle(
      type: DocxStyleType.paragraph,
      id: 'Note',
      name: 'Note',
    );
    _internalCalls(s, 'uiPriority').forEach((String n, void Function() call) {
      expect(call, throwsA(isA<NoSuchMethodError>()), reason: n);
    });
    expect((s as DocxStyle).uiPriority, isNull);
  });

  test('DocxDocumentDefaults and DocxStyles expose no internals', () {
    final DocxStyles styles = DocxDocument().styles;
    final dynamic d = styles.defaults;
    _internalCalls(d, 'rPrDefault').forEach((String n, void Function() call) {
      expect(call, throwsA(isA<NoSuchMethodError>()), reason: n);
    });
    final dynamic st = styles;
    for (final MapEntry<String, void Function()> e in <String, void Function()>{
      'root': () => st.root,
      'children': () => st.children,
      'encode': () => st.encode(),
      'writeTo': () => st.writeTo(null, 'styles'),
      'resolveLink': () => st.resolveLink('Normal'),
    }.entries) {
      expect(e.value, throwsA(isA<NoSuchMethodError>()), reason: e.key);
    }
    expect(styles.byId('Normal'), isNotNull);
  });

  test('a numbering level and a level override expose no member of the '
      'internal property set', () {
    final DocxNumbering numbering = DocxDocument.open(
      docxWithNumbering(),
    ).numbering;
    final dynamic level = numbering.abstractNumberings[1].levels[0];
    _internalCalls(level, 'start').forEach((String n, void Function() call) {
      expect(call, throwsA(isA<NoSuchMethodError>()), reason: n);
    });
    expect((level as DocxNumberingLevel).start, 1);
    final dynamic o = numbering.instances[1].overrides.single;
    _internalCalls(o, 'startOverride').forEach((String n, void Function() c) {
      expect(c, throwsA(isA<NoSuchMethodError>()), reason: n);
    });
    expect((o as DocxLevelOverride).startOverride, 5);
    for (final MapEntry<String, void Function()> e in <String, void Function()>{
      'level clearChild': () => (level as dynamic).clearChild('start'),
      'level clear by name': () => (level as dynamic).clear('start'),
      'override clear': () => (o as dynamic).clear('startOverride'),
    }.entries) {
      expect(
        e.value,
        throwsA(anyOf(isA<NoSuchMethodError>(), isA<TypeError>())),
        reason: e.key,
      );
    }
  });

  test('the numbering, its definitions and instances expose no internals', () {
    final DocxNumbering numbering = DocxDocument.open(
      docxWithNumbering(),
    ).numbering;
    final dynamic n = numbering;
    final dynamic a = numbering.abstractNumberings.first;
    final dynamic i = numbering.instances.first;
    for (final MapEntry<String, void Function()> e in <String, void Function()>{
      'root': () => n.root,
      'children': () => n.children,
      'edits': () => n.edits,
      'encode': () => n.encode(),
      'abstractById': () => n.abstractById(0),
      'lastIndexOf': () => n.lastIndexOf('num'),
      'abstract start': () => a.start,
      'abstract children': () => a.children,
      'abstract attachment': () => a.attachment,
      'instance start': () => i.start,
      'instance children': () => i.children,
      'instance attachment': () => i.attachment,
      'level set': () => (a.levels.first as dynamic).set,
      'level pPr': () => (a.levels.first as dynamic).pPr,
    }.entries) {
      expect(e.value, throwsA(isA<NoSuchMethodError>()), reason: e.key);
    }
    expect(numbering.instances.first.abstractId, 0);
  });

  test('the members of a level and an override have no setter where they '
      'are read-only', () {
    final DocxNumbering numbering = DocxDocument.open(
      docxWithNumbering(),
    ).numbering;
    final dynamic level = numbering.abstractNumberings.first.levels.first;
    final dynamic o = numbering.instances[1].overrides.single;
    final dynamic a = numbering.abstractNumberings.first;
    final dynamic i = numbering.instances.first;
    for (final MapEntry<String, void Function()> e in <String, void Function()>{
      'level.level': () => level.level = 1,
      'override.level': () => o.level = 1,
      'abstract.id': () => a.id = 1,
      'instance.id': () => i.id = 1,
      'instance.abstractId': () => i.abstractId = 1,
    }.entries) {
      expect(e.value, throwsA(isA<NoSuchMethodError>()), reason: e.key);
    }
  });

  test('the properties of a style and of the defaults have no setter', () {
    final dynamic style = DocxStyle(
      type: DocxStyleType.paragraph,
      id: 'Note',
      name: 'Note',
    );
    final dynamic defaults = DocxDocument().styles.defaults;
    for (final dynamic o in <dynamic>[style, defaults]) {
      expect(
        () => o.runProperties = DocxRun('a').properties,
        throwsA(isA<NoSuchMethodError>()),
      );
      expect(
        () => o.paragraphProperties = DocxParagraph().properties,
        throwsA(isA<NoSuchMethodError>()),
      );
    }
  });

  test('content controls expose no internals and only their setters', () {
    final DocxDocument doc = DocxDocument.open(
      buildDocx(
        document:
            '<w:document xmlns:w="${Ns.w}"><w:body><w:sdt><w:sdtContent><w:p>'
            '<w:sdt><w:sdtContent/></w:sdt></w:p></w:sdtContent></w:sdt>'
            '</w:body></w:document>',
      ),
    );
    final List<DocxContentControl> controls = doc.body.contentControls.toList();
    expect(controls, hasLength(2));
    for (final dynamic c in controls) {
      _internalCalls(c, 'tag').forEach((String n, void Function() call) {
        expect(call, throwsA(isA<NoSuchMethodError>()), reason: n);
      });
      for (final MapEntry<String, void Function()> e
          in <String, void Function()>{
            'data': () => c.data,
            'properties': () => c.properties,
            'type': () => c.type = DocxContentControlType.date,
            'id': () => c.id = 1,
            'text': () => c.text = 'a',
            'isBound': () => c.isBound = false,
            'isShowingPlaceholder': () => c.isShowingPlaceholder = false,
            'items': () => c.items = <DocxContentControlItem>[],
            'date': () => c.date = DateTime(2026),
          }.entries) {
        expect(e.value, throwsA(isA<NoSuchMethodError>()), reason: e.key);
      }
      final DocxContentControl control = c as DocxContentControl;
      expect(control.type, DocxContentControlType.richText);
      expect(control.lock, DocxContentControlLock.unlocked);
      expect(control.items, isEmpty);
    }
  });

  test('tables, rows and cells are exported and expose no internals', () {
    final DocxDocument doc = DocxDocument.open(
      buildDocx(
        document:
            '<w:document xmlns:w="${Ns.w}"><w:body><w:tbl><w:tr><w:tc><w:p/>'
            '</w:tc></w:tr></w:tbl></w:body></w:document>',
      ),
    );
    final DocxBlock block = doc.body.blocks.single;
    final DocxTable table = block as DocxTable;
    final DocxTableRow row = table.rows.single;
    final DocxTableCell cell = row.cells.single;
    expect(cell.blocks.single, isA<DocxParagraph>());
    expect(cell.text, '');
    for (final dynamic o in <dynamic>[table, row, cell]) {
      expect(() => o.children, throwsA(isA<NoSuchMethodError>()));
      expect(() => o.source, throwsA(isA<NoSuchMethodError>()));
    }
  });

  test('the values of tables, rows and cells are exported', () {
    expect(DocxTableWidth.points(72).widthPt, 72);
    expect(DocxTableWidth.percent(50).kind, DocxTableWidthKind.percent);
    expect(DocxTableLayout.values, hasLength(2));
    expect(DocxTableAlignment.values, hasLength(3));
    expect(const DocxTableBorders().top, isNull);
    expect(const DocxCellBorders().topLeftToBottomRight, isNull);
    expect(DocxTableMargins(leftPt: 5.4).leftPt, 5.4);
    expect(const DocxTableLook(firstRow: true).firstRow, isTrue);
    expect(DocxRowHeight(20, rule: DocxRowHeightRule.exact).heightPt, 20);
    expect(DocxVerticalMerge.values, hasLength(2));
    expect(DocxCellVerticalAlignment.values, hasLength(3));
    expect(DocxTextDirection.values, hasLength(6));
  });

  test('the properties of tables, rows and cells are exported', () {
    final DocxDocument doc = DocxDocument.open(
      buildDocx(
        document:
            '<w:document xmlns:w="${Ns.w}"><w:body><w:tbl><w:tr><w:tc><w:p/>'
            '</w:tc></w:tr></w:tbl></w:body></w:document>',
      ),
    );
    final DocxTable table = doc.body.blocks.single as DocxTable;
    final DocxTableProperties tableProperties = table.properties;
    final DocxTableRowProperties rowProperties = table.rows.single.properties;
    final DocxTableCellProperties cellProperties =
        table.rows.single.cells.single.properties;
    tableProperties.layout = DocxTableLayout.fixed;
    rowProperties.cantSplit = true;
    cellProperties.gridSpan = maxTableColumns;
    expect(tableProperties.layout, DocxTableLayout.fixed);
    expect(table.rows.single.isHeader, isFalse);
    expect(cellProperties.gridSpan, 63);
    tableProperties.clear(DocxTableProperty.layout);
    rowProperties.clear(DocxTableRowProperty.cantSplit);
    cellProperties.clear(DocxTableCellProperty.gridSpan);
    expect(tableProperties.layout, isNull);
    for (final dynamic o in <dynamic>[
      tableProperties,
      rowProperties,
      cellProperties,
    ]) {
      expect(() => o.set, throwsA(isA<NoSuchMethodError>()));
      expect(() => o.source, throwsA(isA<NoSuchMethodError>()));
    }
  });

  test('the table of contents is exported and exposes no internals', () {
    final DocxDocument doc = DocxDocument();
    doc.body.addParagraph().addField(DocxField(r'TOC \o "1-3"', result: 'a'));
    final dynamic toc = doc.body.tablesOfContents.single;
    for (final void Function() call in <void Function()>[
      () => toc.begin,
      () => toc.source,
      () => toc.entries = const <DocxContentsEntry>[],
    ]) {
      expect(call, throwsA(isA<NoSuchMethodError>()));
    }
    final DocxContentsEntry entry = (toc as DocxTableOfContents).entries.single;
    expect(entry.text, 'a');
  });

  test('the list export is exported', () {
    const DocxListColumn column = DocxListColumn('A', widthPt: 50);
    final DocxListExport export = DocxListExport(<DocxListColumn>[column]);
    expect(export.columns.single, column);
    expect(export.headerShading, 'D9D9D9');
    expect(export.footerBefore, 'Page ');
  });

  test('the template fill is exported', () {
    const DocxTemplateOptions options = DocxTemplateOptions();
    expect(options.removeMissing, isFalse);
    expect(options.maxCopies, 100000);
    expect(options.maxSectionDepth, 32);
    expect(options.maxTags, 1000000);
    expect(DocxTemplateTagKind.values, hasLength(8));
    expect(DocxTemplateTagKind.picture, isNotNull);
    expect(DocxTemplatePictureFit.values, hasLength(2));
    expect(DocxTemplatePicture, isNotNull);
    expect(DocxTemplate, isNotNull);
    expect(DocxTemplateTag, isNotNull);
  });

  test('the chart names of C3 are exported', () {
    final DocxChart chart = DocxChart(
      Chart(kind: ChartKind.pie, series: const <ChartSeries>[]),
    );
    expect(chart.widthPt, 432);
    expect(chart.theme, ChartTheme.office);
    expect(DocxChartDrawing, isNotNull);
    expect(const DocxReadLimits().maxChartPartBytes, 32 * 1024 * 1024);
    expect(DocxWarningCode.chartInvalid, isNotNull);
    expect(DocxWarningCode.chartValueOmitted, isNotNull);
    expect(DocxWarningCode.chartDataReplaced, isNotNull);
    final DocxParagraph p = DocxParagraph();
    final DocxChartDrawing added = p.addChart(
      DocxChart(
        Chart(
          kind: ChartKind.column,
          series: <ChartSeries>[
            ChartSeries(
              name: ChartData<String>(values: <String?>['A']),
              categories: ChartData<Object>(values: <Object?>['x']),
              values: ChartData<double>(values: <double?>[1]),
            ),
          ],
        ),
      ),
    );
    final DocxRun run = p.inlines.single as DocxRun;
    expect(run.content.single, same(added));
    expect(run.resizeChartAt(0, widthPt: 100, heightPt: 80).widthPt, 100);
    run.removeChartAt(0);
    expect(run.content, isEmpty);
    expect(
      () => run.replaceChartAt(
        0,
        Chart(kind: ChartKind.pie, series: const <ChartSeries>[]),
      ),
      throwsRangeError,
    );
  });
}
