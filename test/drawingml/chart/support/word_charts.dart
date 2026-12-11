/// Estimates of the chart parts Word for Mac writes in a document, until the
/// owner's `test/fixtures/owner/docx/chart_reference.docx` (decision 0028,
/// point 11; `docs/word-checks.md`, "C3 reference file") shows them.
///
/// **These are estimates, not Word's bytes.** Each is Excel's part of
/// `excel_charts.dart` with `c:externalData` added where the schema puts it
/// (after `c:txPr`, before `c:printSettings`), naming the relationship `rId3`
/// with `c:autoUpdate val="0"`, as Word writes a chart's embedded workbook
/// (ECMA-376 and Word files elsewhere). What Word writes beyond that (whether
/// it keeps `c:printSettings`, writes `c:clrMapOvr`, the `c16r3` extension,
/// its `c:roundedCorners`) is the plan's estimate (Part 2c) and settled by the
/// owner's file, whose parts replace these in P4
/// (`docs/drawingml-charts.md`, "Reading and typing").
library;

import 'excel_charts.dart';

/// The `c:externalData` element of the estimates.
const String wordExternalDataEstimate =
    '<c:externalData r:id="rId3"><c:autoUpdate val="0"/></c:externalData>';

/// [excelColumnChart] with [wordExternalDataEstimate] before
/// `c:printSettings`: an estimate of Word's default column chart.
final String wordColumnChartEstimate = excelColumnChart.replaceFirst(
  '<c:printSettings>',
  '$wordExternalDataEstimate<c:printSettings>',
);

/// [excelLineChart] with [wordExternalDataEstimate] before
/// `c:printSettings`: an estimate of Word's default line chart.
final String wordLineChartEstimate = excelLineChart.replaceFirst(
  '<c:printSettings>',
  '$wordExternalDataEstimate<c:printSettings>',
);
