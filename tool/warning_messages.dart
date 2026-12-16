/// Prints every warning message in every language as a Markdown table, the
/// sheet a native speaker reads.
///
/// ```bash
/// dart run tool/warning_messages.dart > docs/warning-messages.md
/// ```
///
/// New in jet_office. Each message is built for a sample warning through the
/// same `WarningCollector` path as the architecture guard
/// `test/architecture/warning_messages_test.dart`: sheet `Daten`, cells
/// `A1, B2`, count 2 (a sheet-name code names one sheet, asked for as
/// `Daten:1` or `daten`, so its count is 1 and it names no cell;
/// `sheetPartMissing` is also one sheet and no cell). `unresolvedNumberFormat`
/// has a second row for the warning without a format id, the one that
/// gathers every format id after the first ten of a sheet.
/// `styleEntryInvalid` names no cell: its sample is one entry with a
/// detail, and its second row the warning without one, which counts the
/// entries after the first ten (2 here). `layoutInvalid` is likewise one
/// setting of sheet `Daten` with a detail, and a second row without one.
/// `invalidCharactersRemoved` has a second row for a chart's text (no cell,
/// the chart `Chart 1`), and `chartValueOmitted` names the chart `Chart 1`
/// and no cell.
/// `test/tool/warning_messages_test.dart` compares the output with the
/// committed `docs/warning-messages.md`, so the file cannot drift.
library;

import 'dart:io';

import 'package:jet_office/src/common/locale.dart';
import 'package:jet_office/src/docx/warnings.dart';
import 'package:jet_office/src/xlsx/warnings.dart';

/// The sample warning of [code]: sheet `Daten`, cells `A1, B2`, count 2.
///
/// [detail] is the format id of `unresolvedNumberFormat`; null gives the
/// warning without one.
///
/// With [chart], `invalidCharactersRemoved` is the warning about a chart's
/// text: no cell, the chart `Chart 1`.
XlsxWarning _sample(
  XlsxWarningCode code, {
  String? detail = '27',
  bool chart = false,
}) {
  const String entry = 'font 3: The font size "abc" is not a finite number.';
  const String layoutEntry = 'row 3: ht "abc" is not a row height.';
  const String featureEntry = 'dataValidation: sqref "abc" is not a range.';
  final WarningCollector collector = WarningCollector();
  switch (code) {
    case XlsxWarningCode.sheetNameChanged:
      collector.add(code, sheet: 'Daten', originalName: 'Daten:1');
    case XlsxWarningCode.sheetNameDuplicated:
      collector.add(code, sheet: 'Daten', originalName: 'daten');
    case XlsxWarningCode.sheetPartMissing:
      collector.add(code, sheet: 'Daten');
    case XlsxWarningCode.mergeRangeInvalid:
      collector.add(code, sheet: 'Daten');
      collector.add(code, sheet: 'Daten');
    case XlsxWarningCode.layoutInvalid:
      if (detail == null) {
        for (var i = 0; i < 12; i++) {
          collector.add(code, sheet: 'Daten', detail: 'row $i');
        }
        return collector.warnings.last;
      }
      collector.add(code, sheet: 'Daten', detail: layoutEntry);
    case XlsxWarningCode.featureEntryInvalid:
      if (detail == null) {
        for (var i = 0; i < 12; i++) {
          collector.add(code, sheet: 'Daten', detail: 'dataValidation $i');
        }
        return collector.warnings.last;
      }
      collector.add(code, sheet: 'Daten', detail: featureEntry);
    case XlsxWarningCode.referenceNotShifted:
      collector.add(
        code,
        sheet: 'Daten',
        detail: '/xl/pivotTables/pivotTable1.xml: insert Daten!3:4',
      );
    case XlsxWarningCode.styleEntryInvalid:
      if (detail == null) {
        for (var i = 0; i < 12; i++) {
          collector.add(code, sheet: 'Daten', detail: 'font $i');
        }
        return collector.warnings.last;
      }
      collector.add(code, sheet: 'Daten', detail: entry);
    case XlsxWarningCode.unresolvedNumberFormat:
      collector
        ..add(code, sheet: 'Daten', cell: 'A1', detail: detail)
        ..add(code, sheet: 'Daten', cell: 'B2', detail: detail);
    case XlsxWarningCode.chartValueOmitted:
      collector.add(code, sheet: 'Daten', detail: 'Chart 1');
    case XlsxWarningCode.invalidCharactersRemoved when chart:
      collector.add(code, sheet: 'Daten', detail: 'Chart 1');
    case XlsxWarningCode.invalidCharactersRemoved:
    case XlsxWarningCode.textTruncated:
    case XlsxWarningCode.intPrecisionLost:
    case XlsxWarningCode.dateOutsideExcelRange:
    case XlsxWarningCode.dateInNonDateFormat:
    case XlsxWarningCode.tableColumnRenamed:
    case XlsxWarningCode.tableHeaderAdjusted:
    case XlsxWarningCode.formulaUnlexable:
    case XlsxWarningCode.sharedStringInvalid:
    case XlsxWarningCode.numberInvalid:
    case XlsxWarningCode.booleanInvalid:
    case XlsxWarningCode.cellTypeUnsupported:
    case XlsxWarningCode.formulaWithoutValue:
    case XlsxWarningCode.cellReferenceInvalid:
    case XlsxWarningCode.cellDuplicated:
    case XlsxWarningCode.rowOutOfOrder:
    case XlsxWarningCode.cellOutsideSheet:
    case XlsxWarningCode.styleInvalid:
    case XlsxWarningCode.serialOutOfRange:
    case XlsxWarningCode.phantomLeapDay:
    case XlsxWarningCode.dateTextInvalid:
    case XlsxWarningCode.errorValueInvalid:
    case XlsxWarningCode.formulaGroupInvalid:
    case XlsxWarningCode.numberFormatInvalid:
    case XlsxWarningCode.numberFormatUnsupported:
    case XlsxWarningCode.numberFormatLocaleDependent:
      collector
        ..add(code, sheet: 'Daten', cell: 'A1')
        ..add(code, sheet: 'Daten', cell: 'B2');
  }
  return collector.warnings.single;
}

/// The sample DOCX warning of [code]: part `/word/document.xml`, locations
/// `body/p[0]` and `body/p[1]`, count 2, and for the two content type codes
/// the detail they name; `numberingNotFound` names the list `7` and
/// `styleNotFound` the style `Foo`; `bookmarkNameRepaired` names `2 Totals!`;
/// each `template` code counts 1 at `body/p[0]` and names `{{musteri.unvan}}`;
/// `chartInvalid`, `chartValueOmitted` and `chartDataReplaced` count 2,
/// name the chart `Chart 1` and no location.
/// With [one], `invalidCharactersRemoved`, `numberingNotFound`,
/// `styleNotFound`, `bookmarkNameRepaired` and the three chart codes count 1 (at
/// `body/p[0]` for the first four), for their singular text.
DocxWarning _docxSample(DocxWarningCode code, {bool one = false}) {
  final DocxWarningCollector collector = DocxWarningCollector();
  switch (code) {
    case DocxWarningCode.invalidCharactersRemoved:
      collector.add(code, part: '/word/document.xml', location: 'body/p[0]');
      if (!one) {
        collector.add(code, part: '/word/document.xml', location: 'body/p[1]');
      }
    case DocxWarningCode.contentTypeMissing:
      collector.add(
        code,
        part: '/word/document.xml',
        detail: 'application/xml',
      );
    case DocxWarningCode.mainPartContentTypeUnexpected:
      collector.add(code, part: '/word/document.xml', detail: 'text/plain');
    case DocxWarningCode.numberingNotFound:
      for (int i = 0; i < (one ? 1 : 2); i++) {
        collector.add(
          code,
          part: '/word/document.xml',
          location: 'body/p[$i]',
          detail: '7',
        );
      }
    case DocxWarningCode.styleNotFound:
      for (int i = 0; i < (one ? 1 : 2); i++) {
        collector.add(
          code,
          part: '/word/document.xml',
          location: 'body/p[$i]',
          detail: 'Foo',
        );
      }
    case DocxWarningCode.propertyValueInvalid:
      collector.add(code, part: '/docProps/core.xml', detail: 'cp:revision');
    case DocxWarningCode.bookmarkNameRepaired:
      for (int i = 0; i < (one ? 1 : 2); i++) {
        collector.add(
          code,
          part: '/word/document.xml',
          location: 'body/p[$i]',
          detail: '2 Totals!',
        );
      }
    case DocxWarningCode.chartInvalid:
    case DocxWarningCode.chartValueOmitted:
    case DocxWarningCode.chartDataReplaced:
      for (int i = 0; i < (one ? 1 : 2); i++) {
        collector.add(code, part: '/word/document.xml', detail: 'Chart 1');
      }
    case DocxWarningCode.contentControlBindingRemoved:
      for (int i = 0; i < (one ? 1 : 2); i++) {
        collector.add(
          code,
          part: '/word/document.xml',
          location: 'body/sdt[$i]',
          detail: 'adres',
        );
      }
    case DocxWarningCode.templateValueMissing:
    case DocxWarningCode.templateTagMalformed:
    case DocxWarningCode.templateSectionMalformed:
    case DocxWarningCode.templateValueNotText:
    case DocxWarningCode.templateValueNotPicture:
    case DocxWarningCode.templateFormatWarning:
    case DocxWarningCode.templateSwitchUnsupported:
    case DocxWarningCode.templateFieldNotTyped:
    case DocxWarningCode.templateTagInRevision:
    case DocxWarningCode.templateTagInContentControl:
    case DocxWarningCode.templateValueNotInList:
    case DocxWarningCode.templateTagNotTyped:
    case DocxWarningCode.templateRepeatDroppedAnnotation:
    case DocxWarningCode.templateRemovalDroppedAnnotation:
    case DocxWarningCode.templateLimitExceeded:
      collector.add(
        code,
        part: '/word/document.xml',
        location: 'body/p[0]',
        detail: '{{musteri.unvan}}',
      );
    case DocxWarningCode.templateContentsNotUpdated:
      collector.add(code, part: '/word/document.xml', detail: r'TOC \t "Ek,1"');
  }
  return collector.warnings.single;
}

/// A table cell: [text] with `|` escaped so it cannot end the cell.
String _cell(String text) => text.replaceAll('|', r'\|');

/// The Markdown of `docs/warning-messages.md`.
String warningMessagesMarkdown() {
  final StringBuffer out = StringBuffer()
    ..writeln('# Warning messages')
    ..writeln()
    ..writeln('Generated by `tool/warning_messages.dart`. Do not edit it by')
    ..writeln('hand; regenerate it with:')
    ..writeln()
    ..writeln('```bash')
    ..writeln('dart run tool/warning_messages.dart > docs/warning-messages.md')
    ..writeln('```')
    ..writeln()
    ..writeln('`test/tool/warning_messages_test.dart` fails when this file')
    ..writeln('differs from the tool output.')
    ..writeln()
    ..writeln('Every message is built for a sample warning: sheet `Daten`,')
    ..writeln('cells `A1, B2`, count 2. The two sheet-name codes name one')
    ..writeln('sheet instead, asked for as `Daten:1` (changed) or `daten`')
    ..writeln('(duplicated). `sheetPartMissing` names one sheet and no cell;')
    ..writeln('`mergeRangeInvalid` counts 2 and names no cell, and')
    ..writeln('`unresolvedNumberFormat` uses format 27; its second row is the')
    ..writeln('warning without a format id, which gathers the format ids after')
    ..writeln('the first ten of a sheet. `styleEntryInvalid` names no')
    ..writeln('cell: its first row is one entry, its second the warning')
    ..writeln('without a detail, which counts the entries after the first')
    ..writeln('ten. `layoutInvalid` names no cell either: its first row is one')
    ..writeln('setting of sheet `Daten`, its second the warning without a')
    ..writeln('detail, which counts the settings after the first ten.')
    ..writeln('`featureEntryInvalid` names no cell: its first row is one entry')
    ..writeln('of sheet `Daten`, its second the warning without a detail,')
    ..writeln('which counts the entries after the first ten. A workbook\'s')
    ..writeln('entry says "the workbook" instead of the sheet.')
    ..writeln('`invalidCharactersRemoved` (chart) and `chartValueOmitted`')
    ..writeln('name the chart `Chart 1` of sheet `Daten` and no cell.')
    ..writeln()
    ..writeln('The native-speaker check of the German and Turkish text is')
    ..writeln('recorded under "Native-speaker check" in')
    ..writeln('[`excel-checks.md`](excel-checks.md), not here.')
    ..writeln()
    ..writeln('| Code | en | de | tr |')
    ..writeln('|---|---|---|---|');
  void row(String name, XlsxWarning w) => out.writeln(
    '| $name | ${_cell(w.message(OfficeLocale.en))} '
    '| ${_cell(w.message(OfficeLocale.de))} '
    '| ${_cell(w.message(OfficeLocale.tr))} |',
  );
  for (final XlsxWarningCode code in XlsxWarningCode.values) {
    row('`${code.name}`', _sample(code));
    if (code == XlsxWarningCode.invalidCharactersRemoved) {
      row('`${code.name}` (chart)', _sample(code, chart: true));
    }
    if (code == XlsxWarningCode.unresolvedNumberFormat) {
      row('`${code.name}` (no id)', _sample(code, detail: null));
    }
    if (code == XlsxWarningCode.styleEntryInvalid ||
        code == XlsxWarningCode.layoutInvalid ||
        code == XlsxWarningCode.featureEntryInvalid) {
      row('`${code.name}` (no detail)', _sample(code, detail: null));
    }
  }
  out
    ..writeln()
    ..writeln('## DOCX')
    ..writeln()
    ..writeln('Every DOCX message is built for a sample warning: part')
    ..writeln('`/word/document.xml`. `invalidCharactersRemoved` counts 2 and')
    ..writeln('names `body/p[0]` and `body/p[1]`; `contentTypeMissing` names')
    ..writeln('`application/xml` and `mainPartContentTypeUnexpected` names')
    ..writeln('`text/plain`; `numberingNotFound` counts 2, names `body/p[0]`')
    ..writeln('and `body/p[1]` and the list `7`; `styleNotFound` counts 2,')
    ..writeln('names `body/p[0]` and `body/p[1]` and the style `Foo`;')
    ..writeln('`propertyValueInvalid` names `/docProps/core.xml` and')
    ..writeln('`cp:revision`; `bookmarkNameRepaired` counts 2 and names')
    ..writeln('`2 Totals!`. The second `invalidCharactersRemoved`,')
    ..writeln('`numberingNotFound`, `styleNotFound` and')
    ..writeln('`bookmarkNameRepaired` rows count 1 and name `body/p[0]`, for')
    ..writeln('the singular. Each `template` code counts 1, names `body/p[0]`')
    ..writeln('and the tag `{{musteri.unvan}}`. `chartInvalid`,')
    ..writeln('`chartValueOmitted` and `chartDataReplaced` count 2 and name')
    ..writeln('the chart `Chart 1` and no location; their second rows count')
    ..writeln('1. `contentControlBindingRemoved` counts 2 and names')
    ..writeln('`body/sdt[0]`, `body/sdt[1]` and the control `adres`; its')
    ..writeln('second row counts 1.')
    ..writeln()
    ..writeln('| Code | en | de | tr |')
    ..writeln('|---|---|---|---|');
  void docxRow(String name, DocxWarning w) => out.writeln(
    '| $name | ${_cell(w.message(OfficeLocale.en))} '
    '| ${_cell(w.message(OfficeLocale.de))} '
    '| ${_cell(w.message(OfficeLocale.tr))} |',
  );
  for (final DocxWarningCode code in DocxWarningCode.values) {
    docxRow('`docx: ${code.name}`', _docxSample(code));
    if (code == DocxWarningCode.invalidCharactersRemoved ||
        code == DocxWarningCode.numberingNotFound ||
        code == DocxWarningCode.styleNotFound ||
        code == DocxWarningCode.bookmarkNameRepaired ||
        code == DocxWarningCode.chartInvalid ||
        code == DocxWarningCode.chartValueOmitted ||
        code == DocxWarningCode.chartDataReplaced ||
        code == DocxWarningCode.contentControlBindingRemoved) {
      docxRow('`docx: ${code.name}` (one)', _docxSample(code, one: true));
    }
  }
  return out.toString();
}

void main() {
  stdout.write(warningMessagesMarkdown());
}
