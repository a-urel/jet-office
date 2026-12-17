import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../read/support/workbook_builder.dart';
import 'support/workbook_support.dart';

Uint8List _package(String body, {String open = '<worksheet xmlns="$mainNs">'}) {
  final String close = open.startsWith('<x:') ? '</x:worksheet>' : '';
  return buildWorkbook(<String, String>{
    'S': close.isEmpty
        ? '$open<sheetData/>$body</worksheet>'
        : '$open<x:sheetData/>$body$close',
  });
}

XlsxWorkbook _open(String body) => XlsxWorkbook.open(_package(body));

String _xml(XlsxWorkbook book) =>
    partText(book.save().bytes, 'xl/worksheets/sheet1.xml');

/// The element [name] of the saved first sheet, or an empty text.
String _element(XlsxWorkbook book, String name) =>
    RegExp(
      '<(\\w+:)?$name[ >].*?</(\\w+:)?$name>',
    ).firstMatch(_xml(book))?.group(0) ??
    '';

List<String> _invalid(XlsxWorkbook book) => <String>[
  for (final XlsxWarning w in book.warnings)
    if (w.code == XlsxWarningCode.featureEntryInvalid)
      '${w.detail} x${w.count}',
];

/// What Excel holds beside manual breaks: an automatic one, one over a span
/// of a print area, one a PivotTable made, and attributes not known here.
const String _rich =
    '<rowBreaks count="4" manualBreakCount="2">'
    '<brk id="10" min="2" max="6" man="1"/>'
    '<brk id="20" max="16383"/>'
    '<brk id="30" max="16383" man="true" pt="1" foo="bar"/>'
    '<brk id="40" max="16383" man="0"/></rowBreaks>';

void main() {
  group('reading', () {
    test('lists the manual breaks of each direction in ascending order', () {
      final XlsxSheet sheet = _open(
        '<rowBreaks count="3" manualBreakCount="2">'
        '<brk id="30" max="16383" man="1"/><brk id="20" max="16383"/>'
        '<brk id="10" max="16383" man="true"/></rowBreaks>'
        '<colBreaks count="1" manualBreakCount="1">'
        '<brk id="4" max="1048575" man="1"/></colBreaks>',
      ).sheets.single;
      expect(sheet.rowBreaks, <int>[10, 30]);
      expect(sheet.columnBreaks, <int>[4]);
      expect(() => sheet.rowBreaks.add(1), throwsUnsupportedError);
    });

    test('a break stored twice, for two print areas, is listed once', () {
      final XlsxSheet sheet = _open(
        '<rowBreaks count="2" manualBreakCount="2">'
        '<brk id="10" max="3" man="1"/><brk id="10" min="5" max="8" man="1"/>'
        '</rowBreaks>',
      ).sheets.single;
      expect(sheet.rowBreaks, <int>[10]);
    });

    test('a sheet without breaks has none', () {
      final XlsxSheet sheet = _open('').sheets.single;
      expect(sheet.rowBreaks, isEmpty);
      expect(sheet.columnBreaks, isEmpty);
    });

    test('a break that cannot be read is reported once and stays', () {
      const String bad =
          '<rowBreaks count="5" manualBreakCount="4">'
          '<brk id="x" max="16383" man="1"/><brk id="1048576" man="1"/>'
          '<brk id="7" man="maybe"/><brk max="16383" man="1"/>'
          '<brk id="9" max="16383" man="1"/></rowBreaks>';
      final XlsxWorkbook book = _open(bad);
      expect(book.sheets.single.rowBreaks, <int>[9]);
      expect(book.sheets.single.rowBreaks, <int>[9]);
      expect(_invalid(book), <String>['rowBreaks x1']);
      expect(_element(book, 'rowBreaks'), bad);
      book.sheets.single.rowBreaks = <int>[];
      expect(
        _element(book, 'rowBreaks'),
        '<rowBreaks count="4" manualBreakCount="3">'
        '<brk id="x" max="16383" man="1"/><brk id="1048576" man="1"/>'
        '<brk id="7" man="maybe"/><brk max="16383" man="1"/></rowBreaks>',
      );
    });
  });

  group('setting', () {
    test('writes the breaks as Excel does, in schema position', () {
      final XlsxWorkbook book = _open(
        '<headerFooter><oddHeader>H</oddHeader></headerFooter>'
        '<ignoredErrors><ignoredError sqref="A1" numberStoredAsText="1"/>'
        '</ignoredErrors>',
      );
      book.sheets.single
        ..columnBreaks = <int>[3]
        ..rowBreaks = <int>[24, 5, 24];
      expect(
        _xml(book),
        contains(
          '</headerFooter><rowBreaks count="2" manualBreakCount="2">'
          '<brk id="5" max="16383" man="1"/>'
          '<brk id="24" max="16383" man="1"/></rowBreaks>'
          '<colBreaks count="1" manualBreakCount="1">'
          '<brk id="3" max="1048575" man="1"/></colBreaks><ignoredErrors>',
        ),
      );
      final XlsxSheet saved = XlsxWorkbook.open(
        book.save().bytes,
      ).sheets.single;
      expect(saved.rowBreaks, <int>[5, 24]);
      expect(saved.columnBreaks, <int>[3]);
    });

    test('works in a workbook made from nothing', () {
      final XlsxWorkbook book = XlsxWorkbook();
      final XlsxSheet sheet = book.addSheet('Rapor')..rowBreaks = <int>[1];
      expect(sheet.rowBreaks, <int>[1]);
      final XlsxWorkbook saved = XlsxWorkbook.open(book.save().bytes);
      expect(saved.sheet('Rapor').rowBreaks, <int>[1]);
    });

    test('uses the prefix of the worksheet', () {
      final XlsxWorkbook book = XlsxWorkbook.open(
        _package('', open: '<x:worksheet xmlns:x="$mainNs">'),
      );
      book.sheets.single.rowBreaks = <int>[2];
      expect(
        _element(book, 'rowBreaks'),
        '<x:rowBreaks count="1" manualBreakCount="1">'
        '<x:brk id="2" max="16383" man="1"/></x:rowBreaks>',
      );
    });

    test('keeps automatic breaks, spans and attributes it does not type', () {
      final XlsxWorkbook book = _open(_rich);
      final XlsxSheet sheet = book.sheets.single;
      expect(sheet.rowBreaks, <int>[10, 30]);
      sheet.rowBreaks = <int>[10, 25, 30];
      expect(
        _element(book, 'rowBreaks'),
        '<rowBreaks count="5" manualBreakCount="3">'
        '<brk id="10" min="2" max="6" man="1"/>'
        '<brk id="20" max="16383"/>'
        '<brk id="25" max="16383" man="1"/>'
        '<brk id="30" max="16383" man="true" pt="1" foo="bar"/>'
        '<brk id="40" max="16383" man="0"/></rowBreaks>',
      );
      sheet.rowBreaks = <int>[];
      expect(
        _element(book, 'rowBreaks'),
        '<rowBreaks count="2" manualBreakCount="0">'
        '<brk id="20" max="16383"/><brk id="40" max="16383" man="0"/>'
        '</rowBreaks>',
      );
    });

    test('an automatic break set by hand becomes manual in its place', () {
      final XlsxWorkbook book = _open(_rich);
      book.sheets.single.rowBreaks = <int>[20, 40];
      expect(
        _element(book, 'rowBreaks'),
        '<rowBreaks count="2" manualBreakCount="2">'
        '<brk id="20" max="16383" man="1"/><brk id="40" max="16383" man="1"/>'
        '</rowBreaks>',
      );
    });

    test('writes both counts where the file left them out', () {
      final XlsxWorkbook book = _open(
        '<rowBreaks><brk id="10" max="16383" man="1"/></rowBreaks>',
      );
      book.sheets.single.rowBreaks = <int>[10, 12];
      expect(
        _element(book, 'rowBreaks'),
        startsWith('<rowBreaks count="2" manualBreakCount="2">'),
      );
    });

    test('the element goes with its last break', () {
      final XlsxWorkbook book = _open(
        '<rowBreaks count="1" manualBreakCount="1">'
        '<brk id="10" max="16383" man="1"/></rowBreaks>',
      );
      book.sheets.single.rowBreaks = <int>[];
      expect(_xml(book), isNot(contains('Breaks')));
    });

    test('content that is no break outlives the last break', () {
      const String other = '<f:note xmlns:f="urn:f" v="1"/>';
      final XlsxWorkbook book = _open(
        '<rowBreaks count="1" manualBreakCount="1">'
        '<brk id="10" max="16383" man="1"/>$other</rowBreaks>',
      );
      book.sheets.single.rowBreaks = <int>[];
      expect(
        _element(book, 'rowBreaks'),
        '<rowBreaks count="0" manualBreakCount="0">$other</rowBreaks>',
      );
    });

    test('an equal set is no edit, in any order', () {
      final XlsxWorkbook book = _open(_rich);
      final XlsxChangeSet set = book.transaction(() {
        book.sheets.single
          ..rowBreaks = <int>[30, 10, 10]
          ..columnBreaks = <int>[];
      });
      expect(set.changes, isEmpty);
      expect(_element(book, 'rowBreaks'), _rich);
    });

    test('a row or column outside the sheet, or the first, throws', () {
      final XlsxWorkbook book = _open(_rich);
      final XlsxSheet sheet = book.sheets.single;
      for (final int bad in <int>[-1, 0, XlsxLimits.maxRows]) {
        expect(
          () => sheet.rowBreaks = <int>[5, bad],
          throwsA(
            isA<ArgumentError>().having((e) => e.name, 'name', 'rows[1]'),
          ),
        );
      }
      for (final int bad in <int>[-1, 0, XlsxLimits.maxColumns]) {
        expect(
          () => sheet.columnBreaks = <int>[bad],
          throwsA(
            isA<ArgumentError>().having((e) => e.name, 'name', 'columns[0]'),
          ),
        );
      }
      expect(_element(book, 'rowBreaks'), _rich);
      sheet
        ..rowBreaks = <int>[1, XlsxLimits.maxRows - 1]
        ..columnBreaks = <int>[1, XlsxLimits.maxColumns - 1];
    });

    test('a direction takes 1,026 manual breaks and no more', () {
      const int max = XlsxLimits.maxPageBreaks;
      expect(max, 1026);
      List<int> first(int n) => <int>[for (int i = 1; i <= n; i++) i];
      final XlsxSheet sheet = _open(_rich).sheets.single
        ..rowBreaks = first(max)
        ..columnBreaks = first(max);
      expect(
        () => sheet.rowBreaks = first(max + 1),
        throwsA(
          isA<XlsxLimitError>()
              .having((e) => e.limit, 'limit', 'rowBreaks')
              .having((e) => e.max, 'max', max),
        ),
      );
      expect(
        () => sheet.columnBreaks = first(max + 1),
        throwsA(
          isA<XlsxLimitError>().having((e) => e.limit, 'limit', 'colBreaks'),
        ),
      );
      expect(sheet.rowBreaks, hasLength(max));
    });

    test('a file past the limit reads, and its breaks can be removed', () {
      final XlsxSheet sheet = _open(
        '<rowBreaks count="1030" manualBreakCount="1030">'
        '${<String>[for (int i = 1; i <= 1030; i++) '<brk id="$i" man="1"/>'].join()}'
        '</rowBreaks>',
      ).sheets.single;
      expect(sheet.rowBreaks, hasLength(1030));
      sheet.rowBreaks = sheet.rowBreaks;
      sheet.rowBreaks = sheet.rowBreaks.sublist(1);
      expect(sheet.rowBreaks, hasLength(1029));
      expect(
        () => sheet.rowBreaks = <int>[...sheet.rowBreaks.skip(1), 2000],
        throwsA(isA<XlsxLimitError>()),
      );
    });
  });

  group('edits of the sheet', () {
    XlsxWorkbook made() => _open('')
      ..sheets.single.rowBreaks = <int>[10, 20]
      ..sheets.single.columnBreaks = <int>[4];

    test('set breaks shift with inserted and deleted rows and columns', () {
      final XlsxSheet sheet = made().sheets.single
        ..insertRows(5, 3)
        ..insertColumns(0, 2);
      expect(sheet.rowBreaks, <int>[13, 23]);
      expect(sheet.columnBreaks, <int>[6]);
      sheet
        ..deleteRows(13, 1)
        ..deleteColumns(0, 1);
      expect(sheet.rowBreaks, <int>[22]);
      expect(sheet.columnBreaks, <int>[5]);
    });

    test(
      'a break whose row becomes the first goes, and undo brings it back',
      () {
        final XlsxWorkbook book = made();
        final String before = _element(book, 'rowBreaks');
        final XlsxSheet sheet = book.sheets.single;
        final XlsxChangeSet set = book.transaction(
          () => sheet.deleteRows(0, 10),
        );
        expect(
          _element(book, 'rowBreaks'),
          '<rowBreaks count="1" manualBreakCount="1">'
          '<brk id="10" max="16383" man="1"/></rowBreaks>',
        );
        book.undo(set);
        expect(_element(book, 'rowBreaks'), before);
        sheet.deleteColumns(0, 4);
        expect(_element(book, 'colBreaks'), isEmpty);
      },
    );

    test('an id that names no place to break at does not shift', () {
      const String odd =
          '<rowBreaks count="2" manualBreakCount="2">'
          '<brk id="0" max="16383" man="1"/>'
          '<brk id="1048576" max="16383" man="1"/></rowBreaks>';
      final XlsxWorkbook book = _open(odd);
      final XlsxSheet sheet = book.sheets.single..insertRows(0, 3);
      expect(_element(book, 'rowBreaks'), odd);
      sheet.deleteRows(0, 1);
      expect(_element(book, 'rowBreaks'), odd);
      expect(sheet.rowBreaks, isEmpty);
    });

    test('a break without a span stays when the first row or column goes', () {
      final XlsxSheet sheet = _open(
        '<rowBreaks count="1"><brk id="10" man="1"/></rowBreaks>'
        '<colBreaks count="1"><brk id="4" man="1"/></colBreaks>',
      ).sheets.single;
      sheet
        ..deleteRows(0, 1)
        ..deleteColumns(0, 1);
      expect(sheet.rowBreaks, <int>[9]);
      expect(sheet.columnBreaks, <int>[3]);
    });

    test('a set is undone and redone', () {
      final XlsxWorkbook book = _open(_rich);
      final XlsxSheet sheet = book.sheets.single;
      final XlsxChangeSet set = book.transaction(() {
        sheet
          ..rowBreaks = <int>[20, 50]
          ..columnBreaks = <int>[2];
      });
      final String after = _xml(book);
      book.undo(set);
      expect(_element(book, 'rowBreaks'), _rich);
      expect(_element(book, 'colBreaks'), isEmpty);
      book.redo(set);
      expect(_xml(book), after);
      expect(sheet.rowBreaks, <int>[20, 50]);
    });

    test('a renamed and moved sheet keeps its breaks', () {
      final XlsxWorkbook book = made()..addSheet('T');
      book
        ..renameSheet(book.sheets.first, 'Veri 2026')
        ..moveSheet(book.sheets.first, 1);
      final XlsxSheet saved = XlsxWorkbook.open(
        book.save().bytes,
      ).sheet('Veri 2026');
      expect(saved.rowBreaks, <int>[10, 20]);
      expect(saved.columnBreaks, <int>[4]);
    });
  });
}
