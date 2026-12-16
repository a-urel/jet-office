/// The content controls the library makes: [DocxNewContentControl], which
/// `DocxParagraph.addContentControl` adds, and the rich text control that
/// `addContentControl` of a body, a header, a footer or a cell adds.
///
/// Not ported from Quds; written for jet_office.
///
/// A new control holds what Word for Mac writes for the same one (plan D7,
/// 2c), without `w:placeholder`, so Word shows its own prompt once a user
/// empties it. Each save gives it an id (`w:id`), which the model does not
/// keep (Ruling 9).
///
/// @docImport 'blocks.dart';
library;

import '../../opc/ooxml.dart' show Ns;
import '../../opc/opaque_xml.dart' show KeptAttribute;
import '../../xml/xml_escape.dart';
import '../../xml/xml_pull_reader.dart';
import '../content_control_codecs.dart';
import '../date_picture.dart';
import '../properties.dart';
import 'blocks.dart';
import 'content_control_edits.dart';
import 'content_controls.dart';
import 'edit_sink.dart';
import 'inlines.dart';

/// A content control to add to a paragraph (`DocxParagraph.addContentControl`):
/// its kind, its value, and its title and tag.
///
/// It describes a control and is none itself: it can be added more than once,
/// each time as a control of its own, which is then edited as a
/// [DocxContentControl].
///
/// Every constructor takes a `title`, which Word shows on the control, and a
/// `tag`, a name for programs; one over 64 characters or holding a character
/// XML forbids throws [ArgumentError].
final class DocxNewContentControl {
  DocxNewContentControl._(
    this._type,
    this._runs, {
    (String, Object)? kind,
    String? title,
    String? tag,
  }) : _kind = kind,
       _title = title,
       _tag = tag {
    checkContentControlLabel(_title, 'title');
    checkContentControlLabel(_tag, 'tag');
  }

  /// A control that takes text of one formatting, holding [text]. Several
  /// lines make it one that takes line breaks (`w:multiLine`).
  factory DocxNewContentControl.plainText(
    String text, {
    String? title,
    String? tag,
  }) {
    final List<String> lines = contentControlLines(text);
    return DocxNewContentControl._(
      DocxContentControlType.plainText,
      () => contentControlRuns(lines),
      kind: ('text', lines.length > 1),
      title: title,
      tag: tag,
    );
  }

  /// A control that takes any text, formatted as the user likes, holding
  /// [text].
  factory DocxNewContentControl.richText(
    String text, {
    String? title,
    String? tag,
  }) => DocxNewContentControl._(
    DocxContentControlType.richText,
    () => contentControlRuns(contentControlLines(text)),
    title: title,
    tag: tag,
  );

  /// A check box, [checked] or not, with the characters of Word's own: `☒`
  /// and `☐` in MS Gothic.
  factory DocxNewContentControl.checkBox({
    bool checked = false,
    String? title,
    String? tag,
  }) => DocxNewContentControl._(
    DocxContentControlType.checkBox,
    () => <DocxRun>[newCheckBoxRun(checked: checked)],
    kind: (
      'w14:checkbox',
      ContentControlCheckBox(
        checked: checked,
        checkedState: (character: checkedGlyph, font: checkBoxFont),
        uncheckedState: (character: uncheckedGlyph, font: checkBoxFont),
      ),
    ),
    title: title,
    tag: tag,
  );

  /// A list of [items] a user chooses one from, showing the item whose value,
  /// else whose text, is [selected]; nothing without one.
  ///
  /// Two items of one value, an item holding a character XML forbids, and a
  /// [selected] that is no item throw [ArgumentError].
  factory DocxNewContentControl.dropDownList(
    List<DocxContentControlItem> items, {
    String? selected,
    String? title,
    String? tag,
  }) {
    final ContentControlList list = _checkedList(items);
    String text = '';
    if (selected != null) {
      final DocxContentControlItem? item = findContentControlItem(
        list.items,
        selected,
      );
      if (item == null) {
        throw ArgumentError.value(
          selected,
          'selected',
          'is neither the value nor the text of an item',
        );
      }
      text = item.text;
    }
    return DocxNewContentControl._(
      DocxContentControlType.dropDownList,
      () => contentControlRuns(contentControlLines(text)),
      kind: ('dropDownList', list),
      title: title,
      tag: tag,
    );
  }

  /// A list of [items] a user chooses one from or types a text in place of,
  /// showing [text], an item's or any other; nothing without one.
  ///
  /// Two items of one value and an item holding a character XML forbids throw
  /// [ArgumentError].
  factory DocxNewContentControl.comboBox(
    List<DocxContentControlItem> items, {
    String? text,
    String? title,
    String? tag,
  }) => DocxNewContentControl._(
    DocxContentControlType.comboBox,
    () => contentControlRuns(contentControlLines(text ?? '')),
    kind: ('comboBox', _checkedList(items)),
    title: title,
    tag: tag,
  );

  /// A date a user picks from a calendar, showing the day [date]'s own fields
  /// name, without its time, by [format] in [language].
  ///
  /// [format] is a Word date picture, such as `dd.MM.yyyy` or `d MMMM yyyy`,
  /// and [language] a language tag, such as `tr-TR`. The month and day names
  /// here are Turkish, German or, for every other language, English; Word
  /// shows its own once the user picks a date.
  ///
  /// An empty [format], or one with a part that cannot be expressed, a
  /// [language] that is no language tag, and a year outside 1 to 9999 throw
  /// [ArgumentError].
  factory DocxNewContentControl.date(
    DateTime date, {
    required String format,
    String language = 'en-US',
    String? title,
    String? tag,
  }) {
    if (format.isEmpty || wordDatePicture(format) == null) {
      throw ArgumentError.value(
        format,
        'format',
        'must be a date picture such as dd.MM.yyyy',
      );
    }
    _checkXml(format, 'format');
    if (!_languageTag.hasMatch(language)) {
      throw ArgumentError.value(
        language,
        'language',
        'must be a language tag such as tr-TR',
      );
    }
    final ContentControlDate value = ContentControlDate(
      fullDate: checkedContentControlDate(date),
      format: format,
      language: language,
      storeAs: 'dateTime',
      calendar: 'gregorian',
    );
    final String text = contentControlDateText(value, value.fullDate!);
    return DocxNewContentControl._(
      DocxContentControlType.date,
      () => contentControlRuns(<String>[text]),
      kind: ('date', value),
      title: title,
      tag: tag,
    );
  }

  static final RegExp _languageTag = RegExp(
    r'^[A-Za-z]{2,8}(-[A-Za-z0-9]{1,8})*$',
  );

  static void _checkXml(String value, String name) {
    if (scrubXmlText(value).removed > 0) {
      throw ArgumentError.value(
        value,
        name,
        'must not hold a character XML forbids',
      );
    }
  }

  static ContentControlList _checkedList(List<DocxContentControlItem> items) {
    final Set<String> values = <String>{};
    for (final DocxContentControlItem item in items) {
      _checkXml(item.text, 'items');
      _checkXml(item.value, 'items');
      if (!values.add(item.value)) {
        throw ArgumentError.value(
          item.value,
          'items',
          'must not hold two items of one value',
        );
      }
    }
    return ContentControlList(items);
  }

  final DocxContentControlType _type;

  /// New runs of what the control shows.
  final List<DocxRun> Function() _runs;

  /// The element that names the kind, by its name in the schema, and its
  /// value; `null` for a rich text control, which has none.
  final (String, Object)? _kind;

  final String? _title;
  final String? _tag;

  @override
  String toString() =>
      'DocxNewContentControl(${_type.name}, ${_tag ?? _title ?? ''})';
}

/// A new control of what [control] describes, in no paragraph.
DocxInlineContentControl buildContentControl(DocxNewContentControl control) =>
    readInlineContentControl(
      data: (DocxEditSink Function() sink) =>
          _newData(sink, control._title, control._tag, control._kind),
      inlines: <DocxInline>[...control._runs()],
      holdsRuns: true,
      breaksFields: false,
    );

/// A new rich text control around one paragraph of [text], in no container.
/// A [title] or [tag] Word does not take throws [ArgumentError].
DocxBlockContentControl buildBlockContentControl({
  required String text,
  String? title,
  String? tag,
}) {
  checkContentControlLabel(title, 'title');
  checkContentControlLabel(tag, 'tag');
  return readBlockContentControl(
    data: (DocxEditSink Function() sink) => _newData(sink, title, tag, null),
    blocks: <DocxBlock>[DocxParagraph.text(text)],
  );
}

/// A new control around [blocks], which are in nothing, as Word puts one around
/// a table of contents from its gallery: Word shows its "Update Table" button
/// on it (decision 0033).
DocxBlockContentControl buildContentsControl(List<DocxBlock> blocks) {
  final XmlPullReader r = XmlPullReader(
    '<w:sdtPr xmlns:w="${Ns.w}"><w:docPartObj>'
    '<w:docPartGallery w:val="Table of Contents"/><w:docPartUnique/>'
    '</w:docPartObj></w:sdtPr>',
  )..next();
  final PropertyContainer properties = PropertyContainer.read(
    r,
    contentControlPropertiesSchema,
  ).withoutDeclarations();
  return readBlockContentControl(
    data: (DocxEditSink Function() sink) => _dataOver(properties, sink),
    blocks: blocks,
  );
}

/// The data of a new control. Its values are in what it was built from, as
/// one of a file has them in what was read, so undoing an edit of one leaves
/// them.
ContentControlData _newData(
  DocxEditSink Function() sink,
  String? title,
  String? tag,
  (String, Object)? kind,
) {
  final ContentControlPropertySet values =
      ContentControlPropertySet(
          const PropertyContainer.empty(),
          () => DocxEditSink.none,
        )
        ..setValue('alias', title)
        ..setValue('tag', tag);
  if (kind != null) values.setValue(kind.$1, kind.$2);
  final ContentControlData data = _dataOver(values.source, sink);
  data.properties.takeValuesSetOn(values);
  return data;
}

/// The data of a new control whose `w:sdtPr` is [properties].
ContentControlData _dataOver(
  PropertyContainer properties,
  DocxEditSink Function() sink,
) => ContentControlData(
  properties: properties,
  endProperties: null,
  attributes: const <KeptAttribute>[],
  namespaces: const <String, String>{},
  contentAttributes: const <KeptAttribute>[],
  contentNamespaces: const <String, String>{},
  sink: sink,
  isNew: true,
);
