// Architecture guard: what W5 (structural editing) makes public is exactly
// the plan's list, and the formula machinery behind it stays private.
@TestOn('vm')
library;

import 'package:test/test.dart';

import 'support/lib_sources.dart';

/// The public names W5 adds beside the members of `XlsxSheet` and
/// `XlsxWorkbook`.
const Set<String> _w5Names = <String>{
  'XlsxChange',
  'XlsxChangeKind',
  'XlsxChangeSet',
  'XlsxFormulaToken',
  'XlsxFormulaTokenKind',
  'lexFormula',
};

/// The names a barrel `export ... show` directive lists, by exported path.
Map<String, Set<String>> _exports(String barrel) => <String, Set<String>>{
  for (final RegExpMatch m in RegExp(
    r'''export\s+'([^']*)'\s+show\s+([^;]*);''',
  ).allMatches(barrel))
    m.group(1)!: <String>{
      for (final String n in m.group(2)!.split(','))
        if (n.trim().isNotEmpty) n.trim(),
    },
};

void main() {
  final List<LibSource> sources = libSources();
  final String barrel = sources
      .firstWhere((LibSource s) => s.path == 'lib/jet_office.dart')
      .code;
  final Map<String, Set<String>> exports = _exports(barrel);

  test('the barrel exports the W5 types and function, and only them from '
      'the formula and change set files', () {
    final Set<String> fromW5Files = <String>{
      for (final MapEntry<String, Set<String>> e in exports.entries)
        if (e.key.startsWith('src/xlsx/formula/') ||
            e.key == 'src/xlsx/model/change_set.dart')
          ...e.value,
    };
    expect(fromW5Files, _w5Names);
  });

  test('no other name of the formula, reference or change files is public', () {
    final Set<String> exported = <String>{
      for (final Set<String> names in exports.values) ...names,
    };
    final RegExp declaration = RegExp(
      r'^(?:abstract |final |sealed |base |interface |mixin )*'
      r'(?:class|enum|typedef|extension type|mixin)\s+([A-Za-z]\w*)',
      multiLine: true,
    );
    int seen = 0;
    for (final LibSource s in sources) {
      final bool internal =
          s.path.startsWith('lib/src/xlsx/formula/') ||
          s.path == 'lib/src/xlsx/model/reference_holders.dart' ||
          s.path == 'lib/src/xlsx/model/change_set.dart';
      if (!internal) continue;
      for (final RegExpMatch m in declaration.allMatches(s.code)) {
        final String name = m.group(1)!;
        if (name.startsWith('_') || _w5Names.contains(name)) continue;
        seen++;
        expect(exported, isNot(contains(name)), reason: '$name in ${s.path}');
      }
    }
    expect(seen, greaterThan(5), reason: 'the scan found the internals');
    // The functions of the formula layer.
    for (final String name in <String>[
      'rewriteFormula',
      'rewriteSqref',
      'ReferenceShift',
      'ReferenceRegistry',
      'referenceRegistryOf',
    ]) {
      expect(exported, isNot(contains(name)), reason: name);
    }
  });

  test('the barrel exports the template picture names', () {
    final Set<String> fromTemplate =
        exports['src/docx/template/template.dart'] ?? <String>{};
    expect(
      fromTemplate,
      containsAll(<String>[
        'DocxTemplatePicture',
        'DocxTemplatePictureFit',
        'DocxTemplateTagKind',
      ]),
    );
  });

  test('the barrel exports the content control names of D7, and not what '
      'holds their properties', () {
    expect(exports['src/docx/model/content_controls.dart'], <String>{
      'DocxContentControl',
      'DocxContentControlItem',
      'DocxContentControlLock',
      'DocxContentControlType',
    });
    expect(exports['src/docx/model/new_content_controls.dart'], <String>{
      'DocxNewContentControl',
    });
    expect(
      exports['src/docx/model/inlines.dart'],
      contains('DocxInlineContentControl'),
    );
    expect(
      exports['src/docx/model/blocks.dart'],
      contains('DocxBlockContentControl'),
    );
  });

  test('the barrel exports the DOCX chart names of C3, and not the chart '
      'part handle', () {
    final Set<String> fromRunContent =
        exports['src/docx/model/run_content.dart'] ?? <String>{};
    expect(
      fromRunContent,
      containsAll(<String>['DocxChart', 'DocxChartDrawing']),
    );
    for (final String name in <String>[
      'DocxChartPart',
      'docxChartIds',
      'readChart',
      'copyOfChartDrawing',
      'chartDrawingXml',
      'chartDrawingPart',
      'chartDrawingContent',
      'DocxChartContent',
      'docxChartPartIds',
      'keptChartIds',
      'chartReplaceSource',
      'builtChartDrawing',
      'replacedChartDrawing',
      'resizedChartDrawing',
      'checkDocxChart',
    ]) {
      expect(fromRunContent, isNot(contains(name)), reason: name);
    }
    expect(exports['src/office_charts/docx_charts.dart'], <String>{
      'DocxParagraphCharts',
      'DocxRunCharts',
    });
    expect(exports.keys, isNot(contains('src/docx/model/charts.dart')));
  });

  test('every export of the barrel has a show list', () {
    final int directives = RegExp(
      r'^export\s',
      multiLine: true,
    ).allMatches(barrel).length;
    expect(directives, greaterThan(0));
    expect(
      exports.length,
      directives,
      reason: 'an export without show would make a whole file public',
    );
  });

  test('the barrel exports no part of the change log', () {
    expect(barrel, isNot(contains('opc/change_log.dart')));
  });
}
