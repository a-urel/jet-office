/// Content controls, `w:sdt`: what the inline and the block form share.
///
/// Not ported from Quds; written for jet_office.
///
/// Word's content controls are boxes a user fills in: text, a check box, a
/// list, a date, a picture. A control is an inline of a paragraph
/// (`DocxInlineContentControl`, `inline_content_controls.dart`) or a block
/// of a body, a header, a footer or a table cell (`DocxBlockContentControl`,
/// `block_content_controls.dart`); both implement [DocxContentControl]. One
/// around a table row or a table cell stays an opaque child of its table.
///
/// [ContentControlData] holds what the two forms read and keep alike: the
/// start tags' attributes, the `w:sdtPr` (a [PropertySet] over
/// `contentControlPropertiesSchema`) and the `w:sdtEndPr`. Each getter of the
/// interface is answered there.
library;

import '../../opc/opaque_xml.dart';
import '../content_control_codecs.dart';
import '../properties.dart';
import 'blocks.dart';
import 'edit_sink.dart';
import 'inlines.dart';
import 'property_set.dart';
import 'template_copies.dart';

/// What a content control is for.
enum DocxContentControlType {
  /// Formatted text, paragraphs, tables and pictures; also a control that
  /// names no kind.
  richText,

  /// Text of one format (`w:text`).
  plainText,

  /// A check box (`w14:checkbox`).
  checkBox,

  /// A list that also takes typed text (`w:comboBox`).
  comboBox,

  /// A list to choose from (`w:dropDownList`).
  dropDownList,

  /// A date (`w:date`).
  date,

  /// A picture (`w:picture`).
  picture,

  /// Content from Word's galleries (`w:docPartObj`, `w:docPartList`), such as
  /// a table of contents or a page number.
  docPart,

  /// A part that repeats (`w15:repeatingSection`).
  repeatingSection,

  /// One item of a [repeatingSection] (`w15:repeatingSectionItem`).
  repeatingSectionItem,

  /// Content that cannot be edited but in the controls inside it (`w:group`).
  group,

  /// A citation (`w:citation`).
  citation,

  /// A bibliography (`w:bibliography`).
  bibliography,

  /// An equation (`w:equation`).
  equation,

  /// A kind this library does not know, or a control that names several.
  other,
}

/// What Word lets a user change of a content control (`w:lock`).
enum DocxContentControlLock {
  /// The control can be deleted and its content edited.
  unlocked,

  /// The control cannot be deleted (`sdtLocked`).
  control,

  /// The content cannot be edited (`contentLocked`).
  content,

  /// Neither (`sdtContentLocked`).
  controlAndContent,
}

/// An item of a list's content control ([DocxContentControl.items]).
final class DocxContentControlItem {
  /// An item that shows [text] and stands for [value], by default [text].
  const DocxContentControlItem(this.text, {String? value})
    : value = value ?? text;

  /// What the list shows.
  final String text;

  /// What the item stands for; an item of a file that names none stands for
  /// its [text].
  final String value;

  @override
  bool operator ==(Object other) =>
      other is DocxContentControlItem &&
      other.text == text &&
      other.value == value;

  @override
  int get hashCode => Object.hash(text, value);

  @override
  String toString() => 'DocxContentControlItem($text, value: $value)';
}

/// A content control of a document, `w:sdt`: a `DocxInlineContentControl` in
/// a paragraph or a `DocxBlockContentControl` among blocks.
///
/// A property the file spells in a way this library cannot read gives `null`
/// (for [lock], [DocxContentControlLock.unlocked]) and is written as read.
abstract interface class DocxContentControl {
  /// What the control is for.
  DocxContentControlType get type;

  /// The title Word shows on the control (`w:alias`), or `null`.
  String? get title;

  /// The tag, a name for programs that Word shows only in the control's
  /// properties (`w:tag`), or `null`.
  String? get tag;

  /// The control's id as read (`w:id`), or `null`.
  ///
  /// It is also `null` for a copy the library made of a control: each save
  /// gives a copy an id of its own, which the model does not keep.
  int? get id;

  /// What Word lets a user change. It binds Word only, not this library.
  DocxContentControlLock get lock;

  /// Whether the control shows its prompt, such as "Click to enter text",
  /// and no content of its own (`w:showingPlcHdr`).
  bool get isShowingPlaceholder;

  /// Whether the control shows a value of the document's custom XML
  /// (`w:dataBinding`). Word puts that value in the control when it opens the
  /// file.
  bool get isBound;

  /// The text the control shows; the text of its paragraphs for a block one,
  /// joined with line feeds. A prompt counts ([isShowingPlaceholder]).
  String get text;

  /// The items of a [DocxContentControlType.comboBox] or
  /// [DocxContentControlType.dropDownList], in order; empty for another kind,
  /// and when one of the items cannot be read. The list cannot be modified.
  List<DocxContentControlItem> get items;

  /// Whether a [DocxContentControlType.checkBox] is checked; `null` for
  /// another kind.
  bool? get isChecked;

  /// The date of a [DocxContentControlType.date] (`w:fullDate`), or `null`
  /// for none and for another kind. Its fields are those the file writes, in
  /// a UTC [DateTime]; the file names no time zone Word would respect.
  DateTime? get date;
}

/// What the file holds of a control besides its content, and what both forms
/// of control answer from it.
final class ContentControlData {
  /// The parts of a `w:sdt` as read: [properties] its `w:sdtPr`, the empty
  /// container when it has none; [endProperties] its `w:sdtEndPr`;
  /// [attributes] and [namespaces] of `w:sdt`, and [contentAttributes] and
  /// [contentNamespaces] of `w:sdtContent`. Edits of the properties are
  /// reported to the sink [sink] gives.
  ContentControlData({
    required PropertyContainer properties,
    required this.endProperties,
    required this.attributes,
    required this.namespaces,
    required this.contentAttributes,
    required this.contentNamespaces,
    required DocxEditSink Function() sink,
    this.isCopy = false,
  }) : _sink = sink,
       properties = ContentControlPropertySet(properties, sink);

  /// The data of a copy of the control of [source], whose edits go to the
  /// sink [sink] gives.
  ///
  /// It keeps the source's `w:id` in its properties, so a save writes one
  /// where the source has it; the writer gives a copy's a new value
  /// (`CopyIds`), and [id] reads `null`.
  ContentControlData.copyOf(
    ContentControlData source, {
    required this.endProperties,
    required DocxEditSink Function() sink,
  }) : _sink = sink,
       properties = ContentControlPropertySet(source.properties.source, sink)
         ..takeValuesSetOn(source.properties),
       attributes = source.attributes,
       namespaces = source.namespaces,
       contentAttributes = source.contentAttributes,
       contentNamespaces = source.contentNamespaces,
       isCopy = true;

  final DocxEditSink Function() _sink;

  /// The `w:sdtPr`: as read, with the values set.
  final ContentControlPropertySet properties;

  /// The `w:sdtEndPr` as read, or `null`.
  final OpaqueXml? endProperties;

  /// The attributes of `w:sdt`.
  final List<KeptAttribute> attributes;

  /// The namespaces `w:sdt` declares.
  final Map<String, String> namespaces;

  /// The attributes of `w:sdtContent`.
  final List<KeptAttribute> contentAttributes;

  /// The namespaces `w:sdtContent` declares.
  final Map<String, String> contentNamespaces;

  /// Whether this is a copy the library made, so a save renews its id.
  final bool isCopy;

  /// What [DocxContentControl.type] says.
  DocxContentControlType get type => contentControlTypeOf(properties);

  /// What [DocxContentControl.title] says.
  String? get title => properties.valueOf('alias') as String?;

  /// What [DocxContentControl.tag] says.
  String? get tag => properties.valueOf('tag') as String?;

  /// What [DocxContentControl.id] says.
  int? get id => isCopy ? null : properties.valueOf('id') as int?;

  /// What [DocxContentControl.lock] says.
  DocxContentControlLock get lock =>
      properties.valueOf('lock') as DocxContentControlLock? ??
      DocxContentControlLock.unlocked;

  /// What [DocxContentControl.isShowingPlaceholder] says.
  bool get isShowingPlaceholder =>
      properties.valueOf('showingPlcHdr') as bool? ?? false;

  /// What [DocxContentControl.isBound] says.
  bool get isBound =>
      properties.holds('dataBinding') || properties.holds('w15:dataBinding');

  /// Whether a write took the data binding the control was read with
  /// ([beginContentControlWrite]), which each save reports
  /// (`contentControlBindingRemoved`); an undo of the write takes it back.
  /// A copy of the control says what the control said.
  bool get bindingRemoved =>
      !isBound &&
      (properties.source.holds('dataBinding') ||
          properties.source.holds('w15:dataBinding'));

  /// What [DocxContentControl.items] says.
  List<DocxContentControlItem> get items => switch (type) {
    DocxContentControlType.comboBox => _itemsOf('comboBox'),
    DocxContentControlType.dropDownList => _itemsOf('dropDownList'),
    _ => const <DocxContentControlItem>[],
  };

  List<DocxContentControlItem> _itemsOf(String name) =>
      (properties.valueOf(name) as ContentControlList?)?.items ??
      const <DocxContentControlItem>[];

  /// What [DocxContentControl.isChecked] says.
  bool? get isChecked => type == DocxContentControlType.checkBox
      ? (properties.valueOf('w14:checkbox') as ContentControlCheckBox?)?.checked
      : null;

  /// What [DocxContentControl.date] says.
  DateTime? get date => type == DocxContentControlType.date
      ? (properties.valueOf('date') as ContentControlDate?)?.fullDate
      : null;
}

/// The name of the built-in style Word gives a control's prompt; its id is
/// localized.
const String _promptStyleName = 'placeholder text';

/// The id Word gives the style [_promptStyleName] in an English document.
const String _promptStyleId = 'PlaceholderText';

/// Readies [control] for content of its own, as one edit: what every write to
/// a control starts with (plan D7, Rulings 11 and 17).
///
/// The placeholder state ends: `w:showingPlcHdr` goes, and so does the style
/// named `Placeholder Text` from the control's runs (those the model shows, not
/// one in a tracked insertion), or the content would still look like a prompt. In a document that does not define the style a
/// run names, the id `PlaceholderText` is taken for it. `w:placeholder` stays,
/// so Word shows the prompt again once a user empties the control. A control
/// that shows its own content keeps its runs' styles, and one inside
/// [control] keeps its own prompt.
///
/// The data binding goes, or Word would show the bound value in place of the
/// content when it opens the file; each save then reports the control
/// ([ContentControlData.bindingRemoved]). The bound custom XML is not
/// changed.
void beginContentControlWrite(DocxContentControl control) {
  final ContentControlData data = contentControlDataOf(control);
  final DocxEditSink sink = data._sink();
  sink.atomically(() {
    // One that cannot be read may mean the state, and goes as well.
    if (data.properties.holds('showingPlcHdr') &&
        data.properties.valueOf('showingPlcHdr') != false) {
      for (final DocxRun run in _ownRunsOf(control)) {
        final PropertySet properties = runPropertySetOf(run);
        final Object? id = properties.valueOf('rStyle');
        if (id is! String) continue;
        final String? name = sink.styleNameOf(id);
        if (name == null
            ? id == _promptStyleId
            : name.toLowerCase() == _promptStyleName) {
          properties.clearChild('rStyle');
        }
      }
    }
    data.properties
      ..clearChild('showingPlcHdr')
      ..clearChild('dataBinding')
      ..clearChild('w15:dataBinding');
  });
}

/// What the file holds of [control] besides its content.
ContentControlData contentControlDataOf(DocxContentControl control) =>
    switch (control) {
      DocxInlineContentControl() => inlineContentControlDataOf(control),
      DocxBlockContentControl() => blockContentControlDataOf(control),
      _ => throw ArgumentError.value(
        control,
        'control',
        'is not a control of this library',
      ),
    };

/// The runs of [control] in file order, without those of the controls in it.
Iterable<DocxRun> _ownRunsOf(DocxContentControl control) sync* {
  Iterable<DocxRun> ofInlines(Iterable<DocxInline> inlines) sync* {
    for (final DocxInline inline in inlines) {
      if (inline is DocxRun) {
        yield inline;
      } else if (inline is! DocxInlineContentControl) {
        yield* ofInlines(heldInlinesOf(inline) ?? const <DocxInline>[]);
      }
    }
  }

  Iterable<DocxRun> ofBlocks(Iterable<DocxBlock> blocks) sync* {
    for (final DocxBlock block in blocks) {
      switch (block) {
        case DocxParagraph():
          yield* ofInlines(block.inlines);
        case DocxTable():
          for (final DocxTableRow row in block.rows) {
            for (final DocxTableCell cell in row.cells) {
              yield* ofBlocks(cell.blocks);
            }
          }
        case DocxBlockContentControl() || DocxOpaqueBlock():
          break;
      }
    }
  }

  if (control is DocxInlineContentControl) yield* ofInlines(control.inlines);
  if (control is DocxBlockContentControl) yield* ofBlocks(control.blocks);
}

/// The `w:sdtEndPr` a copy of the control of [data] keeps: without what a
/// copy leaves out (`withoutAnnotations`), whose names go to [dropped].
OpaqueXml? copiedEndProperties(
  ContentControlData data,
  Set<String> dropped,
  int maxDepth,
) {
  final OpaqueXml? end = data.endProperties;
  if (end == null) return null;
  final (:OpaqueXml xml, dropped: Set<String> inside) = withoutAnnotations(
    end,
    maxDepth,
  );
  dropped.addAll(inside);
  return xml;
}

/// The properties of a content control, its `w:sdtPr`.
final class ContentControlPropertySet extends PropertySet {
  /// The properties [source], read by [contentControlPropertiesSchema], whose
  /// edits go to the sink [sink] gives.
  ContentControlPropertySet(
    PropertyContainer source,
    DocxEditSink Function() sink,
  ) : super(source, contentControlPropertiesSchema, sink);

  /// Whether the child [name] is written: set, or read and not removed.
  bool holds(String name) =>
      isSet(name) ? stateOf(name).value != null : source.holds(name);
}

/// The kind [properties] names, from the kind element they hold.
DocxContentControlType contentControlTypeOf(
  ContentControlPropertySet properties,
) {
  DocxContentControlType? found;
  for (final MapEntry<String, DocxContentControlType> e
      in contentControlKinds.entries) {
    final bool held = properties.schema.codecOf(e.key) == null
        ? properties.source.holds(e.key)
        : properties.holds(e.key);
    if (!held) continue;
    if (found != null) return DocxContentControlType.other;
    found = e.value;
  }
  if (holdsUnknownKind(properties.source)) return DocxContentControlType.other;
  return found ?? DocxContentControlType.richText;
}
