/// The writes of a content control's value: its text, its item, its check and
/// its date (plan D7, Rulings 10 to 17).
///
/// Not ported from Quds; written for jet_office.
///
/// Each write checks its control and its value first, so a refused one
/// changes nothing. It is one edit: it starts with
/// [beginContentControlWrite], which ends the placeholder state and drops a
/// data binding, then sets the properties and puts runs in place of the
/// content.
library;

import 'package:jet_core/jet_core.dart' show FormatLocale, NumberFormatter;

import '../../opc/ooxml.dart' show Ns;
import '../../opc/opaque_xml.dart' show KeptAttribute, OpaqueXml;
import '../../xml/xml_escape.dart';
import '../../xml/xml_pull_reader.dart';
import '../content_control_codecs.dart';
import '../date_picture.dart';
import '../properties.dart';
import '../run_property_codecs.dart' show runPropertiesSchema;
import 'blocks.dart';
import 'content_controls.dart';
import 'formatting.dart' show DocxFonts;
import 'inlines.dart';
import 'run_content.dart';
import 'template_copies.dart';

/// What [DocxContentControl.setText] does.
void setContentControlText(DocxContentControl control, String text) {
  final ContentControlData data = contentControlDataOf(control);
  final DocxContentControlType type = data.type;
  switch (type) {
    case DocxContentControlType.plainText ||
        DocxContentControlType.richText ||
        DocxContentControlType.comboBox ||
        DocxContentControlType.dropDownList ||
        DocxContentControlType.date:
      break;
    case DocxContentControlType.checkBox ||
        DocxContentControlType.picture ||
        DocxContentControlType.docPart ||
        DocxContentControlType.repeatingSection ||
        DocxContentControlType.repeatingSectionItem ||
        DocxContentControlType.group ||
        DocxContentControlType.citation ||
        DocxContentControlType.bibliography ||
        DocxContentControlType.equation ||
        DocxContentControlType.other:
      throw StateError('The text of a ${type.name} control cannot be set.');
  }
  final List<String> lines = contentControlLines(text);
  _write(
    control,
    lines,
    properties: (ContentControlPropertySet p) {
      switch (type) {
        case DocxContentControlType.plainText when lines.length > 1:
          p.setValue('text', true);
        case DocxContentControlType.comboBox:
          _chosen(p, 'comboBox', null);
        case DocxContentControlType.dropDownList:
          _chosen(p, 'dropDownList', null);
        case DocxContentControlType.date:
          // The date would no longer be the one shown.
          final ContentControlDate? date =
              p.valueOf('date') as ContentControlDate?;
          if (date != null) p.setValue('date', _dated(date, null));
        default:
          break;
      }
    },
  );
}

/// What [DocxContentControl.selectItem] does.
void selectContentControlItem(DocxContentControl control, String valueOrText) {
  final ContentControlData data = contentControlDataOf(control);
  final bool isCombo = data.type == DocxContentControlType.comboBox;
  if (!isCombo && data.type != DocxContentControlType.dropDownList) {
    throw StateError('A ${data.type.name} control has no items.');
  }
  final DocxContentControlItem? item = findContentControlItem(
    data.items,
    valueOrText,
  );
  if (item == null && !isCombo) {
    throw ArgumentError.value(
      valueOrText,
      'valueOrText',
      'is neither the value nor the text of an item',
    );
  }
  _write(
    control,
    contentControlLines(item?.text ?? valueOrText),
    properties: (ContentControlPropertySet p) =>
        _chosen(p, isCombo ? 'comboBox' : 'dropDownList', item?.value),
  );
}

/// The item of [items] whose value is [valueOrText], else the first that
/// shows it, else `null`.
DocxContentControlItem? findContentControlItem(
  List<DocxContentControlItem> items,
  String valueOrText,
) {
  for (final DocxContentControlItem item in items) {
    if (item.value == valueOrText) return item;
  }
  for (final DocxContentControlItem item in items) {
    if (item.text == valueOrText) return item;
  }
  return null;
}

/// Sets `w:lastValue` of the list [name] to [value], or removes it, where the
/// file writes one; Word does not need it.
void _chosen(ContentControlPropertySet p, String name, String? value) {
  final ContentControlList? list = p.valueOf(name) as ContentControlList?;
  if (list == null || list.lastValue == null) return;
  p.setValue(name, ContentControlList(list.items, lastValue: value));
}

/// What setting [DocxContentControl.isChecked] does.
void setContentControlChecked(DocxContentControl control, bool? value) {
  final ContentControlData data = contentControlDataOf(control);
  if (data.type != DocxContentControlType.checkBox) {
    throw StateError('A ${data.type.name} control cannot be checked.');
  }
  if (value == null) {
    throw ArgumentError.notNull('isChecked');
  }
  // The state it has: a mark Word wrote as a w:sym stays one.
  final DocxRun? mark = firstTextRunOf(control);
  if (data.isChecked == value &&
      !data.mayShowPlaceholder &&
      !data.isBound &&
      mark != null &&
      mark.content.isNotEmpty) {
    return;
  }
  final ContentControlCheckBox? box =
      data.properties.valueOf('w14:checkbox') as ContentControlCheckBox?;
  final (:String text, :String font) = _glyphOf(box, checked: value);
  _write(
    control,
    <String>[text],
    font: font,
    properties: (ContentControlPropertySet p) => p.setValue(
      'w14:checkbox',
      ContentControlCheckBox(
        checked: value,
        checkedState: box?.checkedState,
        uncheckedState: box?.uncheckedState,
      ),
    ),
  );
}

/// The font of the characters Word gives a new check box.
const String checkBoxFont = 'MS Gothic';

/// The character Word gives a new check box when it is checked (U+2612), and
/// when it is not (U+2610), in hex digits as the file spells them.
const String checkedGlyph = '2612', uncheckedGlyph = '2610';

/// What [box] shows when it is [checked] or not: its own character and font,
/// or Word's when it names none that can be shown.
({String text, String font}) _glyphOf(
  ContentControlCheckBox? box, {
  required bool checked,
}) {
  final ContentControlGlyph? glyph = checked
      ? box?.checkedState
      : box?.uncheckedState;
  final String? text = _characterOf(glyph?.character);
  if (text == null) {
    return (
      text: _characterOf(checked ? checkedGlyph : uncheckedGlyph)!,
      font: checkBoxFont,
    );
  }
  final String? font = glyph?.font;
  return (
    text: text,
    font: font == null || font.isEmpty || scrubXmlText(font).removed > 0
        ? checkBoxFont
        : font,
  );
}

final RegExp _hex = RegExp(r'^[0-9A-Fa-f]{1,6}$');

/// The character of the code point [hex], or `null` when it names none that a
/// text can hold.
String? _characterOf(String? hex) {
  if (hex == null || !_hex.hasMatch(hex)) return null;
  final int code = int.parse(hex, radix: 16);
  if (code <= 0x20 || code > 0x10FFFF) return null;
  final String text = String.fromCharCode(code);
  return scrubXmlText(text).removed > 0 ? null : text;
}

/// A new run of the character of a new check box, [checked] or not, with the
/// `w:rFonts` Word writes: its hint has Word take the East Asian font.
DocxRun newCheckBoxRun({required bool checked}) {
  final (:String text, :String font) = _glyphOf(null, checked: checked);
  return _glyphRun(text, font);
}

DocxRun _glyphRun(String text, String font) {
  final String name = escapeXmlAttribute(font);
  final XmlPullReader r = XmlPullReader(
    '<w:rPr xmlns:w="${Ns.w}"><w:rFonts w:ascii="$name" w:eastAsia="$name" '
    'w:hAnsi="$name" w:hint="eastAsia"/></w:rPr>',
  )..nextTag();
  return readRun(
    properties: PropertyContainer.read(
      r,
      runPropertiesSchema,
    ).withoutDeclarations(),
    attributes: const <KeptAttribute>[],
    content: <DocxRunContent>[DocxText(text)],
  );
}

/// What [DocxContentControl.setDate] does.
void setContentControlDate(DocxContentControl control, DateTime date) {
  final ContentControlData data = contentControlDataOf(control);
  if (data.type != DocxContentControlType.date) {
    throw StateError('A ${data.type.name} control has no date.');
  }
  final DateTime day = checkedContentControlDate(date);
  final ContentControlDate value =
      data.properties.valueOf('date') as ContentControlDate? ??
      const ContentControlDate();
  _write(
    control,
    <String>[contentControlDateText(value, day)],
    properties: (ContentControlPropertySet p) =>
        p.setValue('date', _dated(value, day)),
  );
}

ContentControlDate _dated(ContentControlDate value, DateTime? day) =>
    ContentControlDate(
      fullDate: day,
      format: value.format,
      language: value.language,
      storeAs: value.storeAs,
      calendar: value.calendar,
    );

/// The day of [date], by its own fields, in UTC as `w:fullDate` is read.
/// [ArgumentError] for a year the four digits of one cannot hold.
DateTime checkedContentControlDate(DateTime date) {
  if (date.year < 1 || date.year > 9999) {
    throw ArgumentError.value(date, 'date', 'must be in the years 1 to 9999');
  }
  return DateTime.utc(date.year, date.month, date.day);
}

/// The text a date control of [value]'s picture and language shows for [day]:
/// the language's short date when the picture is missing or has a part that
/// [wordDatePicture] cannot express.
String contentControlDateText(ContentControlDate value, DateTime day) {
  final FormatLocale locale = _localeOf(value.language);
  final String? picture = wordDatePicture(value.format ?? '');
  String code = picture == null || picture.isEmpty
      ? locale.builtinCodes[14]!
      : _literalSlashes(picture);
  DateTime shown = day;
  if (day.year < 1901) {
    // Excel's calendar starts in 1900 and has a wrong weekday until March.
    // Days and weekdays repeat every 400 years, so a later year shows them,
    // and the code holds the year itself.
    code = _withYear(code, '${day.year}'.padLeft(4, '0'));
    int year = day.year;
    while (year < 1901) {
      year += 400;
    }
    shown = DateTime.utc(year, day.month, day.day);
  }
  return NumberFormatter(locale: locale).format(shown, numberFormat: code).text;
}

/// The date [code] with each `/` quoted, outside its quoted text and its
/// `AM/PM`: a bare one shows the language's own separator, a dot in Turkish.
String _literalSlashes(String code) => code.replaceAllMapped(
  RegExp('"[^"]*"|AM/PM|/'),
  (Match m) => m[0] == '/' ? '"/"' : m[0]!,
);

/// The date [code] with the four digits [year] in place of its `yyyy`, and
/// the last two in place of its `yy`, outside its quoted text.
String _withYear(String code, String year) => code.replaceAllMapped(
  RegExp('"[^"]*"|y+'),
  (Match m) => switch (m[0]!) {
    final String quoted when quoted.startsWith('"') => quoted,
    'y' || 'yy' => '"${year.substring(2)}"',
    _ => '"$year"',
  },
);

/// The locale that shows the dates of the language tag [language]: Turkish,
/// German, or English for every other.
FormatLocale _localeOf(String? language) =>
    switch (language?.split('-').first.toLowerCase()) {
      'tr' => FormatLocale.trTR,
      'de' => FormatLocale.deDE,
      _ => FormatLocale.enUS,
    };

/// The lines of [text], which `\r\n`, `\n` and `\r` end.
List<String> contentControlLines(String text) =>
    text.split(RegExp('\r\n|\n|\r'));

/// New runs of [lines] without formatting, as a control holds its text.
List<DocxRun> contentControlRuns(List<String> lines) => <DocxRun>[
  for (int i = 0; i < lines.length; i++) DocxRun(_runText(lines, i)),
];

/// Writes [lines] into [control] as one edit, each a run of its own that a
/// line break starts, after the first, and sets [properties]. With [font] the
/// runs are in it.
///
/// The runs take the properties of the control's first run. When the control
/// showed its prompt they take those of `w:sdtPr/w:rPr`, which Word gives what
/// a user types there, if it has any. A control that shows [lines] and no
/// prompt keeps its content.
void _write(
  DocxContentControl control,
  List<String> lines, {
  required void Function(ContentControlPropertySet properties) properties,
  String? font,
}) {
  final ContentControlData data = contentControlDataOf(control);
  final bool wasPrompt = data.mayShowPlaceholder;
  data.sink.atomically(() {
    beginContentControlWrite(control);
    properties(data.properties);
    if (!wasPrompt && _shows(control, lines, font)) return;
    final List<DocxRun> runs = _runsFor(
      control,
      lines,
      font,
      wasPrompt: wasPrompt,
    );
    switch (control) {
      case DocxInlineContentControl():
        replaceControlInlines(control, runs);
      case DocxBlockContentControl():
        _replaceBlocks(control, runs);
    }
  });
}

/// The text of the run of line [index] of [lines].
String _runText(List<String> lines, int index) =>
    index == 0 ? lines[0] : '\n${lines[index]}';

/// Whether [control] holds what [_write] would put there: the runs of
/// [lines], in [font] if there is one, in one paragraph.
bool _shows(DocxContentControl control, List<String> lines, String? font) {
  final List<DocxInline> inlines;
  switch (control) {
    case DocxInlineContentControl():
      inlines = control.inlines;
    case DocxBlockContentControl(blocks: [final DocxParagraph paragraph]):
      inlines = paragraph.inlines;
    default:
      return false;
  }
  if (inlines.length != lines.length) return false;
  for (int i = 0; i < lines.length; i++) {
    final DocxInline inline = inlines[i];
    if (inline is! DocxRun || removedCharactersOf(inline) > 0) return false;
    final DocxRun line = DocxRun(_runText(lines, i));
    if (removedCharactersOf(line) > 0 ||
        inline.content.length != line.content.length) {
      return false;
    }
    for (int j = 0; j < line.content.length; j++) {
      if (inline.content[j] != line.content[j]) return false;
    }
    if (font != null && inline.properties.fonts != DocxFonts.all(font)) {
      return false;
    }
  }
  return true;
}

/// The new runs of [lines] for [control].
List<DocxRun> _runsFor(
  DocxContentControl control,
  List<String> lines,
  String? font, {
  required bool wasPrompt,
}) {
  final ContentControlData data = contentControlDataOf(control);
  final DocxRun? first = firstTextRunOf(control);
  final OpaqueXml? typed = wasPrompt ? data.runProperties : null;
  final DocxRun? source = typed == null
      ? first
      : runOfCapturedProperties(
          typed,
          readIn: (first == null ? null : runReadInOf(first)) ?? data.sink,
        );
  if (typed != null && isPromptStyle(data.sink, source!.style)) {
    runPropertySetOf(source).clearChild('rStyle');
  }
  // What a w:rPr as read holds of a tracked change has an id, which only one
  // run may keep: none of these when the w:sdtPr has it.
  final bool hasIds =
      source != null && (isTemplateCopy(source) || runHoldsRevision(source));
  return <DocxRun>[
    for (int i = 0; i < lines.length; i++)
      _runOfLine(
        source,
        _runText(lines, i),
        font,
        isCopy: hasIds && (i > 0 || typed != null || isTemplateCopy(source)),
      ),
  ];
}

DocxRun _runOfLine(
  DocxRun? source,
  String text,
  String? font, {
  required bool isCopy,
}) {
  if (source == null) {
    return font == null ? DocxRun(text) : _glyphRun(text, font);
  }
  final DocxRun run = copyRunWithText(source, text);
  if (font != null) run.properties.fonts = DocxFonts.all(font);
  if (isCopy) markTemplateCopy(run);
  return run;
}

/// Leaves [control] one paragraph, of [runs]: its first with that one's
/// properties, or a new one when it holds none.
void _replaceBlocks(DocxBlockContentControl control, List<DocxRun> runs) {
  DocxParagraph? kept;
  for (final DocxBlock block in control.blocks) {
    if (block is DocxParagraph) {
      kept = block;
      break;
    }
  }
  for (int i = control.blocks.length - 1; i >= 0; i--) {
    if (!identical(control.blocks[i], kept)) removeBlockInControl(control, i);
  }
  final DocxParagraph paragraph = kept ?? DocxParagraph();
  for (int i = paragraph.inlines.length - 1; i >= 0; i--) {
    paragraph.removeInlineAt(i);
  }
  for (final DocxRun run in runs) {
    paragraph.insertInline(paragraph.inlines.length, run);
  }
  if (kept == null) insertBlockInControl(control, 0, paragraph);
}
