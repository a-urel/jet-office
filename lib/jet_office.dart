/// Generates, reads and modifies XLSX and DOCX files in pure Dart.
///
/// Bytes in, bytes out: the library imports no Flutter, `dart:io` or
/// `dart:ui`, so it runs on the web, desktop, mobile and a Dart server alike.
/// It has no editors, no rendering and no PDF.
///
/// Two writers produce XLSX files with the same calls and the same bytes:
/// [XlsxWriter] keeps the file in memory and returns it from
/// [XlsxWriter.close] as an [XlsxResult], and [XlsxStreamWriter] sends it
/// to a `Sink<List<int>>` as each part finishes. Both hand out one
/// [XlsxSheetWriter] at a time from [XlsxWriterBase.addSheet]; its rows take
/// plain Dart values and the wrappers [XlsxCell], [XlsxDate],
/// [XlsxDecimal], [XlsxFormula], [XlsxHyperlink] and [XlsxRichText], styled
/// with [XlsxStyle]. [XlsxListExport] writes a whole filtered list, with an
/// optional caption and totals row, in one call.
///
/// Data the writer has to change to store, such as text with characters XML
/// forbids or a sheet name Excel refuses, is repaired and reported as an
/// [XlsxWarning], aggregated per sheet and [XlsxWarningCode].
/// [XlsxWarning.message] gives its text in English, German or Turkish
/// ([OfficeLocale]). A programmer error is thrown instead: [ArgumentError]
/// naming the field, [StateError] for a call out of order, and
/// [XlsxLimitError] past one of the [XlsxLimits]; their messages are in
/// English only.
///
/// Every call is synchronous: cells are encoded in
/// [XlsxSheetWriter.row], and `close()` writes the workbook-level parts and
/// finishes the ZIP. An `async` API would not move that work off the
/// calling thread, so the library does not offer one. To keep a user
/// interface responsive, run the writer in an isolate (`Isolate.run`) or a
/// web worker and send the bytes of the [XlsxResult], or the chunks an
/// [XlsxStreamWriter] sends to its sink, back to the caller.
///
/// [XlsxReader] reads an XLSX file from bytes, such as a user's upload for
/// a data import. It treats the file as untrusted: opening it reads only the
/// ZIP directory, the content types, the package and workbook
/// relationships, the workbook and its styles. [XlsxReader.sheets] lists
/// each [XlsxReadSheet], and [XlsxReader.date1904] gives the date system.
/// [XlsxReader.rows] (by name) and [XlsxReader.rowsAt] (by index) parse a
/// sheet lazily as its [XlsxReadRow]s are taken, each holding
/// [XlsxReadCell]s whose values are `String`, `bool`, [XlsxDecimal],
/// `DateTime`, `Duration`, [XlsxErrorValue] or `null`. A cell also carries
/// its formula text, its [XlsxFormulaGroup] and its number format
/// ([XlsxReadCell.numberFormatId], [XlsxReadCell.numberFormat],
/// [XlsxReadCell.isDate]). [XlsxReader.merges] and [XlsxReader.mergesAt]
/// list a sheet's merged ranges.
///
/// A file that cannot be read at all (not a ZIP, encrypted, a legacy
/// `.xls`, malformed XML, or past one of the [XlsxReadLimits]) throws an
/// [XlsxReadException] whose [XlsxReadFailure] says why; a cell or sheet
/// that cannot be read exactly is kept as far as possible and reported in
/// [XlsxReader.warnings], with the same [XlsxWarning] type the writers use.
/// A sheet's warnings are complete once its rows have been iterated to the
/// end, except [XlsxWarningCode.mergeRangeInvalid], which appears only once
/// its merges are read ([XlsxReader.merges] or [XlsxReader.mergesAt]).
/// Reading is synchronous, like writing: for a responsive user
/// interface, run the reader in an isolate or a web worker too, and send
/// the values it reads back to the caller.
///
/// [NumberFormatter], from the jet_core package that holds the number format
/// engine (decision 0012), shows a cell value as Excel for Mac does: it
/// applies the cell's number format code with the separators and words of
/// a [FormatLocale] and returns a [FormattedValue], whose text is what the
/// cell shows and whose parts mark the padding and fill a viewer lays out.
/// jet_office re-exports the engine's types, so a caller needs no import of
/// jet_core. [XlsxCellFormatting.formatCell] takes an [XlsxReadCell]
/// directly. A code the engine cannot read shows as `General`, and the
/// result's [FormattedValue.warning] says so; [XlsxFormatWarning.xlsxCode]
/// gives the [XlsxWarningCode] of that [FormatWarning], and
/// [XlsxFormatColor.xlsxColor] the [XlsxColor] of a [FormattedValue.color].
/// [XlsxDecimal] and [XlsxErrorValue] are the engine's [FormatDecimal] and
/// [FormatErrorValue], so a cell's value goes to it unconverted.
///
/// [XlsxWorkbook] is the workbook model: [XlsxWorkbook.open] reads a file,
/// within the same [XlsxReadLimits] and with the same [XlsxReadException]s
/// as the reader, and [XlsxWorkbook.new] starts an empty one. Its
/// [XlsxSheet]s load on first use; [XlsxSheet.cellAt] and [XlsxSheet.rows]
/// return the reader's [XlsxReadCell]s and [XlsxReadRow]s, and
/// [XlsxSheet.setCell] takes the writer's values (strings, numbers, `bool`,
/// `DateTime`, [XlsxDate], [XlsxDecimal], [XlsxFormula], [XlsxRichText],
/// [XlsxHyperlink], an [XlsxCell] of them and `null`), checked and repaired
/// as the writer does.
/// [XlsxSheet.styleAt] and [XlsxSheet.setStyle] read and set a cell's
/// [XlsxStyle], [XlsxSheet.rowFormat] and [XlsxSheet.setRowFormat] a row's
/// [XlsxRowFormat], [XlsxSheet.column] and [XlsxSheet.setColumn] an
/// [XlsxColumn]; [XlsxSheet.merges], [XlsxSheet.merge] and
/// [XlsxSheet.unmerge] the merged ranges; [XlsxSheet.view],
/// [XlsxSheet.tabColor] and [XlsxSheet.visibility] how a sheet shows. A
/// sheet reads and sets its links ([XlsxSheet.hyperlinks],
/// [XlsxSheet.removeHyperlink]), its own defined names
/// ([XlsxSheet.definedNames]), its validations and conditional formats
/// ([XlsxSheet.dataValidations], [XlsxSheet.conditionalFormats]), its
/// print settings ([XlsxSheet.printArea], [XlsxSheet.printTitles],
/// [XlsxSheet.pageSetup], [XlsxSheet.headerFooter]), its filter
/// ([XlsxSheet.autoFilter]) and its [XlsxSheet.protection]; the workbook
/// its names ([XlsxWorkbook.definedNames]), its
/// [XlsxWorkbook.protection] and its [XlsxWorkbook.properties].
/// [XlsxWorkbook.activeSheet] is the sheet Excel opens on, and
/// [XlsxWorkbook.resolveColor] gives the colour an [XlsxColor] shows, from
/// the theme or [XlsxWorkbook.indexedColors]. A style is appended to the
/// styles, so no existing index moves. [XlsxWorkbook.save] returns an
/// [XlsxResult] and [XlsxWorkbook.saveTo] streams to a sink. Saving keeps
/// every part the model did not change: what it never loaded is copied from
/// the file, and what it does not understand inside a part it loaded is kept
/// as written, so an opened file comes back with only the cells that were
/// set changed. A sheet also reads and edits its objects: rich text cells
/// ([XlsxSheet.richTextAt], and [XlsxSheet.setCell] with an [XlsxRichText]),
/// notes ([XlsxSheet.notes], [XlsxSheet.noteAt], [XlsxSheet.setNote]),
/// pictures ([XlsxSheet.pictures], [XlsxSheet.addPicture],
/// [XlsxSheet.movePictureAt], [XlsxSheet.removePictureAt]), tables
/// ([XlsxSheet.tables], [XlsxSheet.addTable], [XlsxSheet.setTableStyle],
/// [XlsxSheet.resizeTable], [XlsxSheet.removeTable]) and charts
/// ([XlsxSheet.charts], each an [XlsxSheetChart] showing a [Chart], typed as
/// an [XlsxChart] when writing it again loses nothing, [XlsxSheet.addChart],
/// [XlsxSheet.replaceChartAt], [XlsxSheet.moveChartAt],
/// [XlsxSheet.removeChartAt], and [XlsxSheet.writeChartData], which binds a
/// chart to cells; the chart types of the jet_charts_core package are
/// re-exported, so a caller needs no import of it). A shape, a form control
/// or a threaded comment beside them is kept as written, and removing a table
/// turns the formulas that name it into plain ranges, as Excel's Convert to
/// Range does.
///
/// A sheet edits its structure: [XlsxSheet.insertRows], [XlsxSheet.deleteRows],
/// [XlsxSheet.insertColumns] and [XlsxSheet.deleteColumns] move cells,
/// formats, merges, tables, notes, pictures and every reference to them, in
/// every formula, name, rule, chart and table, as Excel does, and
/// [XlsxSheet.renameTable] renames a table in the formulas that name it.
/// [XlsxWorkbook.renameSheet], [XlsxWorkbook.moveSheet] and
/// [XlsxWorkbook.addSheet] (with a position) do the same for sheets. An edit
/// Excel refuses throws a [StateError] and changes nothing. A structural edit
/// drops the calculation chain and asks Excel to recalculate on load.
/// [XlsxWorkbook.transaction] runs edits as one [XlsxChangeSet], an
/// all-or-nothing group of [XlsxChange] records that [XlsxWorkbook.undo] and
/// [XlsxWorkbook.redo] take back and reapply; the library keeps no undo
/// stack, the caller holds the sets. Row and column indexes are 0-based, as
/// everywhere in the API. The model's names are fixed as of milestone W6: a
/// rename later is a breaking change. [lexFormula] splits a formula
/// into [XlsxFormulaToken]s of an [XlsxFormulaTokenKind], whose texts joined
/// give the formula back.
///
/// [DocxDocument] is the Word document model. [DocxDocument.new] starts a
/// document like Word for Mac's blank one: A4 portrait, Aptos 12, no document
/// properties.
/// [DocxDocument.open] reads a DOCX file within [DocxReadLimits]; a file it
/// cannot read throws a [DocxReadException] whose [DocxReadFailure] says why,
/// and so does a part that turns out broken when it first loads. Its [DocxBody]
/// loads on first access and holds the [DocxBlock]s of the document: each
/// [DocxParagraph] holds [DocxInline]s, and each [DocxRun] holds
/// [DocxRunContent] (text, tabs, breaks), with the paragraph and run style
/// typed, and [DocxRunProperties] and [DocxParagraphProperties] that give the
/// formatting (bold, size, colour, alignment, indentation, borders, tab stops
/// and the rest of the typed members) as values such as [DocxColor] and
/// [DocxIndentation], where `null` means "not set here"; a property or value
/// the model does not understand is kept as written and reads `null`. A
/// [DocxTable] gives its rows and cells, and a cell its blocks; the table, the
/// row and the cell give their formatting as [DocxTableProperties],
/// [DocxTableRowProperties] and [DocxTableCellProperties]. [DocxBody.addTable]
/// adds a table as Word's Insert Table writes it, with the document's `Table
/// Grid` style, and [DocxTable.addRow] fills it row by row with text;
/// [DocxTableCell.addTable] nests one. Rows, cells and blocks of a cell are
/// added, removed and replaced like the blocks of the body,
/// [DocxTable.mergeCells] merges a range, and a table built in no document, or
/// read in another, has its styles resolved when it goes in. A table lists only
/// its typed rows and cells (one inside a content control is kept in place, not
/// listed), the API nests tables at most 80 deep, [DocxBody.addTable] takes at
/// most [maxTableColumns] columns, and a table with no row is not saved. What
/// the model does not type, such as content controls, tracked changes,
/// floating drawings and a `w:fldSimple`, is kept as written in a
/// [DocxOpaqueBlock], a [DocxOpaqueInline] or a [DocxOpaqueRunContent], which
/// can be removed but not changed; the parts the model does not read are kept
/// as written too. [DocxDocument.sections] gives each [DocxSection], with its
/// page, margins, columns and numbering, and [DocxBody.addSection] adds one. A
/// section gives its [DocxHeaderFooter]s: a [DocxStory] of blocks as the
/// [DocxBody] is, read on the first access to its blocks, its own or a previous
/// section's. Reading one creates nothing, and [DocxDocument.evenAndOddHeaders]
/// says whether the even ones show. A `w:sectPr` in a table cell or in a
/// content control starts no section. A complex field of one paragraph is a
/// [DocxField] among its inlines, built with [DocxField.new] or a helper such
/// as [DocxField.page]; the model does not evaluate it, and its text is the
/// result cached in the file. A field that is not plain stays runs, whose
/// [DocxFieldMark]s and [DocxFieldInstruction]s are their content: one across
/// paragraphs, one in an instruction, one with two `separate` marks or a
/// `w:instrText` in its result, and one nested more than 32 deep in results.
/// Blocks and inlines are added, removed and replaced, and a run's text and the
/// styles are set; each edit is atomic. [DocxDocument.save] returns a
/// [DocxResult] and [DocxDocument.saveTo] streams to a sink. As for a workbook,
/// saving keeps every part the model did not change: a body never accessed is
/// copied from the file, and what a loaded body does not type is written back
/// as it was. Characters XML forbids are removed from text when it is set and
/// reported at save as a [DocxWarning]. The visible text of an opaque inline
/// holding `mc:AlternateContent` or a text box is empty.
///
/// Pictures, hyperlinks, bookmarks and document properties are typed. An
/// inline picture is a [DocxPicture], run content that gives its size in
/// points, name, description and `OfficeImage`;
/// [DocxParagraph.addPicture] adds a PNG or JPEG in the body, a cell, a header
/// or a footer. A [DocxHyperlink] is an inline holding inlines, with its
/// external `url` or internal `anchor`; [DocxParagraph.addHyperlink] adds one
/// in the character style `Hyperlink`. [DocxBookmarkStart] and
/// [DocxBookmarkEnd] mark a bookmark, added with
/// [DocxParagraph.addBookmarkStart] and [DocxParagraph.addBookmarkEnd], and a
/// name breaking Word's rules is repaired as [repairBookmarkName] says. The
/// media parts, relationships and ids these need are given by each save and
/// never stored in the model. [DocxDocument.properties] gives the core,
/// extended and custom properties as `OfficeProperties`, the type
/// [XlsxWorkbook.properties] gives too; a new document has none until one is
/// set. A chart is a [DocxChartDrawing] (decision 0028):
/// [DocxParagraphCharts.addChart] adds a [DocxChart] inline with its embedded
/// workbook, and [DocxRunCharts.replaceChartAt],
/// [DocxRunCharts.resizeChartAt] and [DocxRunCharts.removeChartAt] edit one.
/// A floating picture and a `w:fldSimple` stay opaque.
///
/// A content control (`w:sdt`, decision 0030) is a `DocxContentControl`: a
/// [DocxBlockContentControl] among blocks or a [DocxInlineContentControl] among
/// a paragraph's inlines, with its content typed as any other and its kind,
/// title, tag, lock, items, date and checked state read from the file.
/// [DocxStory.contentControls] lists those of a story. One around a table row
/// or cell stays opaque.
///
/// [DocxDocument.styles] gives the document's [DocxStyles]: the
/// [DocxDocumentDefaults] and each [DocxStyle] of the styles part, by
/// id or by name, whose name, links and [DocxParagraphProperties] and
/// [DocxRunProperties] are set like a paragraph's; [DocxStyles.add] adds a
/// custom style, and [DocxBuiltInStyle] names Word's built-in styles, which
/// are found by their English name and added with Word's definition on
/// demand, so that `style = 'Heading1'` lands on `Balk1` in a Turkish
/// document. The styles part loads on first access, a part nothing changed
/// is saved as it was read, and a document without one gains it at save once
/// it holds something. A style set through the API that the document does
/// not define is reported at save ([DocxWarningCode.styleNotFound]).
///
/// [DocxDocument.numbering] gives the document's lists, a [DocxNumbering]:
/// each [DocxAbstractNumbering] holds the [DocxNumberingLevel]s that say
/// how a level is numbered ([DocxNumberFormat], [DocxLevelAlignment]),
/// and each [DocxNumberingInstance], which a paragraph names through
/// [DocxNumberingInstance.ref], uses one of them, with a
/// [DocxLevelOverride] per level whose start it changes.
/// [DocxNumbering.addBulletList] and [DocxNumbering.addNumberedList] add the
/// lists Word's Bullets and Numbering buttons write, [DocxBody.addListItem]
/// puts a paragraph in one, and [DocxNumbering.addInstance] starts a new
/// list of a definition. A paragraph put in a list the document does not
/// define is reported at save ([DocxWarningCode.numberingNotFound]).
///
/// [DocxListExport] writes a whole list into a document in one call, as
/// [XlsxListExport] does into a sheet: a table of one [DocxListColumn] per
/// column whose header row repeats on every page, an optional caption above
/// it and totals row below it, numbers and dates shown through
/// [NumberFormatter] with each column's number format, and a page header
/// (logo, title, date) and footer (page numbers).
/// [DocxListExport.writeTo] writes into the last section of a
/// [DocxDocument], and [DocxListExport.toDocx] makes a document of its own.
///
/// [DocxTemplate] fills a Word template with data: `{{path}}` and
/// `{{path:format}}` tags and `MERGEFIELD`s show values as [NumberFormatter]
/// does, in [DocxTemplateOptions.locale]; `{{#path}}`, `{{^path}}` and
/// `{{/path}}` sections repeat table rows, blocks or inline content for each
/// item of a list, show or remove content by a condition, or give a map as
/// the scope of the tags inside; a picture whose alternative text is a tag
/// shows the data's image in its box ([DocxTemplatePicture],
/// [DocxTemplatePictureFit]), and a picture given to a text tag becomes an
/// inline picture. The template opens once and [DocxTemplate.fill] makes a
/// new document per call; [DocxTemplate.fillDocument] fills a
/// [DocxDocument] in place as one edit. [DocxTemplate.tags] lists every tag
/// as a [DocxTemplateTag] of a [DocxTemplateTagKind]. A table of contents
/// whose headings the fill changed gets its entries anew
/// ([DocxTemplateOptions.contentsUpdate], a [DocxContentsUpdate]). What
/// cannot be filled stays as written and is reported as a [DocxWarning] whose
/// code starts with `template`.
///
/// This file is the whole public API. Everything under `lib/src/` is private,
/// and a type is public only once it is exported here.
///
/// @docImport 'package:jet_charts_core/jet_charts_core.dart';
/// @docImport 'package:jet_core/jet_core.dart';
/// @docImport 'src/common/locale.dart';
/// @docImport 'src/docx/builtin_styles.dart';
/// @docImport 'src/docx/docx_document.dart';
/// @docImport 'src/docx/list_export.dart';
/// @docImport 'src/docx/model/blocks.dart';
/// @docImport 'src/docx/model/formatting.dart';
/// @docImport 'src/docx/model/inlines.dart';
/// @docImport 'src/docx/model/numbering.dart';
/// @docImport 'src/docx/model/numbering_formats.dart';
/// @docImport 'src/docx/model/paragraph_properties.dart';
/// @docImport 'src/docx/model/run_content.dart';
/// @docImport 'src/docx/model/run_properties.dart';
/// @docImport 'src/docx/model/sections.dart';
/// @docImport 'src/docx/model/styles.dart';
/// @docImport 'src/docx/model/table_formatting.dart';
/// @docImport 'src/docx/model/table_properties.dart';
/// @docImport 'src/docx/read_exception.dart';
/// @docImport 'src/docx/read_limits.dart';
/// @docImport 'src/docx/template/contents.dart';
/// @docImport 'src/docx/template/template.dart';
/// @docImport 'src/docx/warnings.dart';
/// @docImport 'src/office_charts/docx_charts.dart';
/// @docImport 'src/xlsx/cell_formatting.dart';
/// @docImport 'src/xlsx/chart.dart';
/// @docImport 'src/xlsx/color.dart';
/// @docImport 'src/xlsx/column.dart';
/// @docImport 'src/xlsx/formula/formula_lexer.dart';
/// @docImport 'src/xlsx/formula/formula_token.dart';
/// @docImport 'src/xlsx/hyperlink.dart';
/// @docImport 'src/xlsx/limits.dart';
/// @docImport 'src/xlsx/list_export.dart';
/// @docImport 'src/xlsx/model/change_set.dart';
/// @docImport 'src/xlsx/model/xlsx_sheet.dart';
/// @docImport 'src/xlsx/model/xlsx_workbook.dart';
/// @docImport 'src/xlsx/read/read_cell.dart';
/// @docImport 'src/xlsx/read/read_exception.dart';
/// @docImport 'src/xlsx/read/read_limits.dart';
/// @docImport 'src/xlsx/read/xlsx_reader.dart';
/// @docImport 'src/xlsx/rich_text.dart';
/// @docImport 'src/xlsx/row_format.dart';
/// @docImport 'src/xlsx/sheet_writer.dart';
/// @docImport 'src/xlsx/style.dart';
/// @docImport 'src/xlsx/values.dart';
/// @docImport 'src/xlsx/warnings.dart';
/// @docImport 'src/xlsx/xlsx_writer.dart';
library;

export 'package:jet_charts_core/jet_charts_core.dart'
    show
        Chart,
        ChartAxis,
        ChartAxisBinding,
        ChartColor,
        ChartData,
        ChartDataLabels,
        ChartExportColors,
        ChartGrouping,
        ChartKind,
        ChartLegend,
        ChartLegendPosition,
        ChartSchemeColor,
        ChartSeries,
        ChartSpacing,
        ChartTextStyle,
        ChartTheme,
        ChartTitle,
        ChartTooltipStyle;
export 'package:jet_core/jet_core.dart'
    show
        FormatDecimal,
        FormatErrorValue,
        FormatColor,
        FormatFill,
        FormatLocale,
        FormatPadding,
        FormatPart,
        FormatText,
        FormatWarning,
        FormattedValue,
        NumberFormatter;
export 'src/common/image.dart' show OfficeImage, OfficeImageFormat;
export 'src/common/locale.dart' show OfficeLocale;
export 'src/common/properties.dart' show OfficeProperties;
export 'src/docx/builtin_styles.dart' show DocxBuiltInStyle;
export 'src/docx/docx_document.dart'
    show
        DocxBody,
        DocxDocument,
        DocxHeaderFooter,
        DocxHeaderFooterType,
        DocxResult,
        DocxStory;
export 'src/docx/list_export.dart' show DocxListColumn, DocxListExport;
export 'src/docx/model/blocks.dart'
    show
        DocxBlock,
        DocxBlockContentControl,
        DocxOpaqueBlock,
        DocxParagraph,
        DocxTable,
        DocxTableCell,
        DocxTableRow;
export 'src/docx/model/content_controls.dart'
    show
        DocxContentControl,
        DocxContentControlItem,
        DocxContentControlLock,
        DocxContentControlType;
export 'src/docx/model/formatting.dart'
    show
        DocxAlignment,
        DocxBorder,
        DocxBorderStyle,
        DocxColor,
        DocxFonts,
        DocxHighlight,
        DocxIndentation,
        DocxLineRule,
        DocxLineSpacing,
        DocxNumberingRef,
        DocxParagraphBorders,
        DocxShading,
        DocxShadingPattern,
        DocxSpacing,
        DocxTabAlignment,
        DocxTabLeader,
        DocxTabStop,
        DocxThemeColor,
        DocxUnderline,
        DocxUnderlineStyle,
        DocxVerticalAlign;
export 'src/docx/model/inlines.dart'
    show
        DocxBookmarkEnd,
        DocxBookmarkStart,
        DocxField,
        DocxHyperlink,
        DocxInline,
        DocxInlineContentControl,
        DocxOpaqueInline,
        DocxRun,
        repairBookmarkName;
export 'src/docx/model/new_content_controls.dart' show DocxNewContentControl;
export 'src/docx/model/numbering.dart'
    show
        DocxAbstractNumbering,
        DocxLevelOverride,
        DocxNumbering,
        DocxNumberingInstance,
        DocxNumberingLevel,
        DocxNumberingLevelProperty;
export 'src/docx/model/numbering_formats.dart'
    show DocxLevelAlignment, DocxNumberFormat;
export 'src/docx/model/paragraph_properties.dart'
    show DocxParagraphProperties, DocxParagraphProperty;
export 'src/docx/model/run_content.dart'
    show
        DocxBreak,
        DocxBreakType,
        DocxCarriageReturn,
        DocxChart,
        DocxChartDrawing,
        DocxFieldInstruction,
        DocxFieldMark,
        DocxFieldMarkType,
        DocxOpaqueRunContent,
        DocxPicture,
        DocxRunContent,
        DocxTab,
        DocxText;
export 'src/docx/model/run_properties.dart'
    show DocxRunProperties, DocxRunProperty;
export 'src/docx/model/section_formatting.dart'
    show
        DocxColumn,
        DocxColumns,
        DocxLineNumberRestart,
        DocxLineNumbering,
        DocxPageMargins,
        DocxPageNumbering,
        DocxPageOrientation,
        DocxPageSize,
        DocxSectionStart,
        DocxSectionVerticalAlignment;
export 'src/docx/model/sections.dart' show DocxSection;
export 'src/docx/model/styles.dart'
    show DocxDocumentDefaults, DocxStyle, DocxStyleType, DocxStyles;
export 'src/docx/model/table_formatting.dart'
    show
        DocxCellBorders,
        DocxCellVerticalAlignment,
        DocxRowHeight,
        DocxRowHeightRule,
        DocxTableAlignment,
        DocxTableBorders,
        DocxTableLayout,
        DocxTableLook,
        DocxTableMargins,
        DocxTableWidth,
        DocxTableWidthKind,
        DocxTextDirection,
        DocxVerticalMerge;
export 'src/docx/model/table_of_contents.dart'
    show DocxContentsEntry, DocxTableOfContents;
export 'src/docx/model/table_properties.dart'
    show
        DocxTableCellProperties,
        DocxTableCellProperty,
        DocxTableProperties,
        DocxTableProperty,
        DocxTableRowProperties,
        DocxTableRowProperty,
        maxTableColumns;
export 'src/docx/read_exception.dart' show DocxReadException, DocxReadFailure;
export 'src/docx/read_limits.dart' show DocxReadLimits;
export 'src/docx/template/contents.dart' show DocxContentsUpdate;
export 'src/docx/template/template.dart'
    show
        DocxTemplate,
        DocxTemplateOptions,
        DocxTemplatePicture,
        DocxTemplatePictureFit,
        DocxTemplateTag,
        DocxTemplateTagKind;
export 'src/docx/warnings.dart' show DocxWarning, DocxWarningCode;
export 'src/office_charts/docx_charts.dart'
    show DocxParagraphCharts, DocxRunCharts;
export 'src/xlsx/alignment.dart'
    show
        XlsxAlignment,
        XlsxHorizontalAlignment,
        XlsxProtection,
        XlsxReadingOrder,
        XlsxVerticalAlignment;
export 'src/xlsx/border.dart' show XlsxBorder, XlsxBorderSide, XlsxBorderStyle;
export 'src/xlsx/cell_formatting.dart'
    show XlsxCellFormatting, XlsxFormatColor, XlsxFormatWarning;
export 'src/xlsx/chart.dart' show XlsxChart, XlsxSheetChart;
export 'src/xlsx/color.dart' show XlsxColor, XlsxColorKind;
export 'src/xlsx/column.dart' show XlsxColumn;
export 'src/xlsx/comparison.dart' show XlsxComparison;
export 'src/xlsx/conditional_format.dart'
    show
        XlsxAverageRule,
        XlsxCellValueRule,
        XlsxCfValue,
        XlsxCfValueType,
        XlsxColorScale,
        XlsxConditionalFormat,
        XlsxConditionalRule,
        XlsxDataBar,
        XlsxDataBarAxis,
        XlsxDuplicateRule,
        XlsxExpressionRule,
        XlsxIconSet,
        XlsxIconSetType,
        XlsxTextOperator,
        XlsxTextRule,
        XlsxTopBottomRule;
export 'src/xlsx/data_validation.dart'
    show XlsxDataValidation, XlsxValidationErrorStyle, XlsxValidationType;
export 'src/xlsx/defined_name.dart' show XlsxDefinedName;
export 'src/xlsx/drawing.dart'
    show
        XlsxAnchor,
        XlsxAnchorPoint,
        XlsxOneCellAnchor,
        XlsxPicture,
        XlsxPictureResize,
        XlsxTwoCellAnchor;
export 'src/xlsx/fill.dart'
    show
        XlsxFill,
        XlsxGradientFill,
        XlsxGradientStop,
        XlsxPatternFill,
        XlsxPatternType;
export 'src/xlsx/font.dart'
    show XlsxFont, XlsxFontScheme, XlsxFontScript, XlsxUnderline;
export 'src/xlsx/formula/formula_lexer.dart' show lexFormula;
export 'src/xlsx/formula/formula_token.dart'
    show XlsxFormulaToken, XlsxFormulaTokenKind;
export 'src/xlsx/header_footer.dart' show XlsxHeaderFooter;
export 'src/xlsx/hyperlink.dart' show XlsxHyperlink;
export 'src/xlsx/limits.dart' show XlsxLimitError, XlsxLimits;
export 'src/xlsx/list_export.dart' show XlsxListColumn, XlsxListExport;
export 'src/xlsx/model/change_set.dart'
    show XlsxChange, XlsxChangeKind, XlsxChangeSet;
export 'src/xlsx/model/xlsx_sheet.dart' show XlsxCellNote, XlsxSheet;
export 'src/xlsx/model/xlsx_workbook.dart' show XlsxWorkbook;
export 'src/xlsx/note.dart' show XlsxNote;
export 'src/xlsx/number_format.dart' show XlsxNumFmt;
export 'src/xlsx/page_setup.dart'
    show
        XlsxOrientation,
        XlsxPageMargins,
        XlsxPageOrder,
        XlsxPageSetup,
        XlsxPaperSize;
export 'src/xlsx/range.dart' show XlsxRange;
export 'src/xlsx/read/read_cell.dart'
    show
        XlsxErrorValue,
        XlsxFormulaGroup,
        XlsxFormulaGroupKind,
        XlsxReadCell,
        XlsxReadRow;
export 'src/xlsx/read/read_exception.dart'
    show XlsxReadException, XlsxReadFailure;
export 'src/xlsx/read/read_limits.dart' show XlsxReadLimits;
export 'src/xlsx/read/xlsx_reader.dart' show XlsxReadSheet, XlsxReader;
export 'src/xlsx/rich_text.dart' show XlsxRichText, XlsxTextRun;
export 'src/xlsx/row_format.dart' show XlsxRowFormat;
export 'src/xlsx/sheet_protection.dart'
    show XlsxSheetProtection, XlsxWorkbookProtection;
export 'src/xlsx/sheet_view.dart'
    show XlsxPane, XlsxSheetView, XlsxSheetVisibility;
export 'src/xlsx/sheet_writer.dart' show XlsxSheetWriter;
export 'src/xlsx/style.dart' show XlsxStyle;
export 'src/xlsx/table.dart'
    show XlsxTable, XlsxTableColumn, XlsxTableStyle, XlsxTotalsFunction;
export 'src/xlsx/values.dart' show XlsxCell, XlsxDate, XlsxDecimal, XlsxFormula;
export 'src/xlsx/warnings.dart' show XlsxWarning, XlsxWarningCode;
export 'src/xlsx/xlsx_writer.dart'
    show XlsxResult, XlsxStreamWriter, XlsxWriter, XlsxWriterBase;
