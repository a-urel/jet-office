/// The inlines of a paragraph, the children of `w:p`: runs, complex fields
/// (`fields.dart`), bookmark marks (`bookmarks.dart`), hyperlinks
/// (`hyperlinks.dart`), content controls (`inline_content_controls.dart`),
/// and opaque inlines for everything else.
///
/// Not ported from Quds; written for jet_office.
///
/// A [DocxRun] holds its content ([DocxRunContent]) and its properties
/// (`w:rPr`, a [PropertySet], typed by [DocxRunProperties]). Setting
/// its text splits the string into text, tabs and breaks and removes the
/// characters XML forbids; the run records how many it removed, and the
/// save reports them.
///
/// A [DocxOpaqueInline] keeps an element the model does not type, such as a
/// tracked change (`w:ins`, `w:del`), a content control or a hyperlink inside
/// one of them, and carries its visible text ([VisibleTextCollector]),
/// computed once when it is built.
///
/// The top-level functions are the model's internal surface for the reader,
/// the writer and the document; none of them is exported.
library;

import 'dart:collection';

import '../../opc/change_log.dart' show Change;
import '../../opc/ooxml.dart' show Ns;
import '../../opc/opaque_xml.dart';
import '../../xml/xml_escape.dart';
import '../../xml/xml_pull_reader.dart';
import '../properties.dart';
import '../run_property_codecs.dart' show runPropertiesSchema;
import '../story_reader.dart' show eachChild, isW, readerOfCaptured;
import 'blocks.dart';
import 'content_control_edits.dart';
import 'content_controls.dart';
import 'edit_sink.dart';
import 'property_set.dart';
import 'run_content.dart';
import 'run_properties.dart';
import 'template_copies.dart';

part 'bookmarks.dart';
part 'fields.dart';
part 'hyperlinks.dart';
part 'inline_content_controls.dart';

/// One child of a paragraph, or an inline of a [DocxField], of a
/// [DocxHyperlink] or of a [DocxInlineContentControl].
sealed class DocxInline {
  DocxInline._();

  /// The paragraph the inline is in, or `null` while it is in none. An
  /// inline of a field, a hyperlink or a content control is in the paragraph
  /// of what holds it.
  DocxParagraph? _paragraph;

  /// The field that holds the inline, or `null`.
  DocxField? _field;

  /// The inline that holds this one, or `null`: a [DocxHyperlink] or a
  /// [DocxInlineContentControl]. It holds its inlines for good. A field is
  /// not one: [_field].
  _InlineContainer? _container;

  /// The text the inline shows: the run's text, the visible text inside an
  /// opaque inline, a field's result, or the text of the inlines of a
  /// hyperlink or of a content control.
  String get text;
}

/// An inline that holds inlines and lets the template fill and the API edit
/// them one by one, unlike a [DocxField], which is replaced whole: a
/// [DocxHyperlink] or a [DocxInlineContentControl].
///
/// It is a mixin of its own and not `on DocxInline`, as it would otherwise
/// count among the sealed type's subtypes and every switch would need it.
base mixin _InlineContainer {
  /// The paragraph the container is in, or `null`.
  DocxParagraph? get _paragraph;

  /// The inlines held, in order.
  List<DocxInline> get _inlines;

  /// Makes each inline held this container's.
  void _hold() {
    for (final DocxInline inline in _inlines) {
      inline._container = this;
    }
  }

  DocxEditSink get _sink {
    final DocxParagraph? paragraph = _paragraph;
    return paragraph == null ? DocxEditSink.none : editSinkOf(paragraph);
  }

  /// Puts [added] in place of the inlines `[start, end)`, as one change
  /// applied through its paragraph's sink. The change holds only those that go
  /// and come, not the whole list, which many edits of a long one would copy
  /// each time.
  void _splice(int start, int end, List<DocxInline> added) => _sink.apply(
    _ContainerEdit(
      this,
      start,
      _inlines.sublist(start, end),
      List<DocxInline>.of(added),
    ),
  );

  /// Puts [added] where [gone] is, from [start] on, without reporting it. An
  /// inline that goes leaves the paragraph but stays the container's, so it
  /// can go nowhere else and a revert can put it back; one that comes is the
  /// container's and in its paragraph.
  void _swap(int start, List<DocxInline> gone, List<DocxInline> added) {
    for (final DocxInline inline in gone) {
      setParagraphOf(inline, null);
    }
    _inlines.replaceRange(start, start + gone.length, added);
    for (final DocxInline inline in added) {
      inline._container = this;
      setParagraphOf(inline, _paragraph);
    }
  }
}

/// An edit of a container's inlines (some removed, replaced or inserted by the
/// template fill): those from [_start] on that go, and those that come.
final class _ContainerEdit implements Change {
  _ContainerEdit(this._holder, this._start, this._before, this._after);

  final _InlineContainer _holder;
  final int _start;
  final List<DocxInline> _before;
  final List<DocxInline> _after;

  @override
  void revert() => _holder._swap(_start, _after, _before);

  @override
  void reapply() => _holder._swap(_start, _before, _after);
}

/// A run's content and the number of characters removed from the text that
/// produced it, as `runTextOf` returns and `restoreRunText` takes.
typedef DocxRunText = ({List<DocxRunContent> content, int removed});

/// A run of text with one set of properties, `w:r`.
final class DocxRun extends DocxInline {
  /// A new run that holds [text], split and scrubbed as [text] is when set.
  ///
  /// It belongs to no paragraph until it is inserted into one.
  DocxRun([String text = ''])
    : _source = const PropertyContainer.empty(),
      _attributes = const <KeptAttribute>[],
      super._() {
    _setText(text);
  }

  DocxRun._read(this._source, this._attributes, List<DocxRunContent> content)
    : super._() {
    _content.addAll(content);
  }

  /// The run's `w:rPr` as read.
  final PropertyContainer _source;

  /// The run's properties: [_source] with the values set.
  late final DocxRunProperties _properties = newRunProperties(
    _source,
    () => _sink,
  );

  /// The attributes of `w:r` the reader kept, such as `w:rsidR`.
  final List<KeptAttribute> _attributes;

  final List<DocxRunContent> _content = <DocxRunContent>[];

  late final List<DocxRunContent> _contentView =
      UnmodifiableListView<DocxRunContent>(_content);

  /// How many characters XML forbids were removed when the text was set.
  int _removed = 0;

  /// The sink of the document the run was read in; `null` for a new run.
  DocxEditSink? _readIn;

  DocxEditSink get _sink {
    final DocxParagraph? paragraph = _paragraph;
    return paragraph == null ? DocxEditSink.none : editSinkOf(paragraph);
  }

  /// The run's formatting (`w:rPr`). It is the same object every time; a
  /// new run has none set.
  DocxRunProperties get properties => _properties;

  /// The id of the run's character style (`w:rStyle`), or `null` for none.
  /// A shortcut for [DocxRunProperties.style] of [properties], which has
  /// the rules: the id set may read back as the document's own, and a set
  /// on a run of a document throws a `DocxReadException` when its styles
  /// part cannot be read.
  String? get style => _properties.style;

  set style(String? value) => _properties.style = value;

  /// The run's content, in order. The list cannot be modified; set [text]
  /// to change it.
  List<DocxRunContent> get content => _contentView;

  /// The run's text: each [DocxText] as it is, `\t` for a [DocxTab], `\n`
  /// for a [DocxBreak] of any type and for a [DocxCarriageReturn], and
  /// nothing for a [DocxPicture] or opaque content.
  ///
  /// Setting it replaces the whole content: `\t` becomes a [DocxTab], and
  /// `\n`, `\r\n` and a lone `\r` each become one line [DocxBreak]. Whatever
  /// else the run held is removed with it: an inline picture
  /// ([DocxPicture]), opaque content (other drawings, note and comment
  /// references, `mc:AlternateContent`), the marks and instruction of a field
  /// ([DocxFieldMark], [DocxFieldInstruction]) and carriage returns
  /// ([DocxCarriageReturn]) are gone, so set the text of a run that holds
  /// only text. Characters XML forbids (control characters other than tab,
  /// LF and CR, U+FFFE, U+FFFF and lone surrogates) are removed; the save
  /// reports how many with `DocxWarningCode.invalidCharactersRemoved` at the
  /// run's location.
  ///
  /// Setting a text that gives the content the run already has, with the
  /// same number of removed characters, changes nothing: the content as
  /// read is kept, and no edit is recorded.
  @override
  String get text {
    final StringBuffer out = StringBuffer();
    for (final DocxRunContent c in _content) {
      out.write(textOfRunContent(c));
    }
    return out.toString();
  }

  set text(String value) {
    final ScrubResult scrubbed = scrubXmlText(value);
    final List<DocxRunContent> next = _split(scrubbed.text);
    if (scrubbed.removed == _removed && _sameContent(next)) {
      return;
    }
    final DocxRunText previous = runTextOf(this);
    _apply(next, scrubbed.removed);
    _sink.runTextSet(this, previous);
  }

  void _setText(String value) {
    final ScrubResult scrubbed = scrubXmlText(value);
    _apply(_split(scrubbed.text), scrubbed.removed);
  }

  void _apply(List<DocxRunContent> content, int removed) {
    _removed = removed;
    _content
      ..clear()
      ..addAll(content);
  }

  /// Whether [other] equals the run's content, kind by kind. Opaque content
  /// is equal only to itself, so a run holding any is never the same as
  /// split text.
  bool _sameContent(List<DocxRunContent> other) {
    if (other.length != _content.length) {
      return false;
    }
    for (int i = 0; i < other.length; i++) {
      if (other[i] != _content[i]) {
        return false;
      }
    }
    return true;
  }
}

/// An inline the model does not type, kept as written.
final class DocxOpaqueInline extends DocxInline {
  DocxOpaqueInline._(this._xml, this.text, this._holdsRuns, this._breaksFields)
    : super._();

  final OpaqueXml _xml;

  /// Whether a run or a `w:fldSimple` is inside the element, which can then
  /// not sit in the instruction of a field.
  final bool _holdsRuns;

  /// Whether the field marks inside the element do not pair among themselves,
  /// so some of them belong to a field around it.
  final bool _breaksFields;

  /// The element's local name, such as `ins` or `proofErr`.
  String get localName => _xml.localName;

  /// The element's namespace URI, or the empty string.
  String get namespaceUri => _xml.namespaceUri;

  /// The visible text inside the element: inserted and moved-in text counts,
  /// deleted and moved-away text does not ([VisibleTextCollector] has the
  /// rule).
  @override
  final String text;

  @override
  String toString() => 'DocxOpaqueInline($localName)';
}

/// The text of one piece of run content.
String textOfRunContent(DocxRunContent content) => switch (content) {
  DocxText(:final String text) => text,
  DocxTab() => '\t',
  DocxBreak() || DocxCarriageReturn() => '\n',
  DocxFieldMark() ||
  DocxFieldInstruction() ||
  DocxPicture() ||
  DocxChartDrawing() ||
  DocxOpaqueRunContent() => '',
};

/// Splits [text] into text, tabs and line breaks; `\r\n` is one break.
List<DocxRunContent> _split(String text) {
  final List<DocxRunContent> out = <DocxRunContent>[];
  int start = 0;
  void flush(int end) {
    if (end > start) {
      out.add(DocxText(text.substring(start, end)));
    }
  }

  for (int i = 0; i < text.length; i++) {
    final int c = text.codeUnitAt(i);
    if (c == 0x09) {
      flush(i);
      out.add(const DocxTab());
      start = i + 1;
    } else if (c == 0x0A || c == 0x0D) {
      flush(i);
      out.add(const DocxBreak());
      if (c == 0x0D && i + 1 < text.length && text.codeUnitAt(i + 1) == 0x0A) {
        i++;
      }
      start = i + 1;
    }
  }
  flush(text.length);
  return out;
}

/// A run as the reader builds it: its `w:rPr` as read (by
/// `runPropertiesSchema`), the kept attributes of `w:r`, and its content as
/// read.
DocxRun readRun({
  required PropertyContainer properties,
  required List<KeptAttribute> attributes,
  required List<DocxRunContent> content,
}) => DocxRun._read(properties, attributes, content);

/// The `w:rPr` of [run] as read, without the values set since.
PropertyContainer runPropertiesOf(DocxRun run) => run._source;

/// The properties of [run], for the writer.
PropertySet runPropertySetOf(DocxRun run) =>
    propertySetOfRunProperties(run._properties);

/// Whether [run] is in a paragraph of a document, so its edits are recorded
/// and a chart it holds can reach the document's package.
bool runInDocument(DocxRun run) => !identical(run._sink, DocxEditSink.none);

/// The sink of the document [run] was read in, or `null` for a new run.
DocxEditSink? runReadInOf(DocxRun run) => run._readIn;

/// Records that [run] was read in the document of [sink].
void setRunReadIn(DocxRun run, DocxEditSink sink) {
  run._readIn = sink;
}

/// The attributes of `w:r` the reader kept on [run], in source order.
List<KeptAttribute> runAttributesOf(DocxRun run) => run._attributes;

/// How many characters XML forbids were removed when [run]'s text was last
/// set; 0 for a run whose text was never set.
int removedCharactersOf(DocxRun run) => run._removed;

/// A copy of [run]'s content with its removed count, for `restoreRunText`.
DocxRunText runTextOf(DocxRun run) => (
  content: List<DocxRunContent>.unmodifiable(run._content),
  removed: run._removed,
);

/// Puts [state] back as [run]'s content and removed count, without calling
/// any sink: how a recorded text edit is undone or redone.
void restoreRunText(DocxRun run, DocxRunText state) {
  run._content
    ..clear()
    ..addAll(state.content);
  run._removed = state.removed;
}

/// Sets [run]'s content to [before], then [text] split into text, tabs and
/// breaks and scrubbed as [DocxRun.text] splits and scrubs it, then [after]:
/// how the template fill puts a value in a run and keeps the content around
/// the tag it replaces.
///
/// The run counts the characters removed from [text] as its removed count,
/// so the save reports them with `DocxWarningCode.invalidCharactersRemoved`
/// as for [DocxRun.text]. The edit is one change reported to the run's sink
/// (`DocxEditSink.runTextSet`), and a content equal to the run's, with the
/// same removed count, changes and records nothing.
///
/// With [addRemoved] the characters removed from [text] are added to the
/// run's removed count instead of replacing it, as when a second span of one
/// run is filled; an undo restores the count it had.
void setRunContent(
  DocxRun run,
  List<DocxRunContent> before,
  String text,
  List<DocxRunContent> after, {
  bool addRemoved = false,
}) {
  final ScrubResult scrubbed = scrubXmlText(text);
  final List<DocxRunContent> next = <DocxRunContent>[
    ...before,
    ..._split(scrubbed.text),
    ...after,
  ];
  final int removed = addRemoved
      ? run._removed + scrubbed.removed
      : scrubbed.removed;
  if (removed == run._removed && run._sameContent(next)) return;
  final DocxRunText previous = runTextOf(run);
  run._apply(next, removed);
  run._sink.runTextSet(run, previous);
}

/// A new run holding [text], split and scrubbed as [DocxRun.text] is, with
/// [source]'s run properties as they are now: its `w:rPr` as read and the
/// values set on it through the API since. It has none of [source]'s `w:r`
/// attributes (`w:rsidR` and the like), and belongs to no paragraph.
///
/// It counts as read where [source] was, so a `w:rStyle` it takes as read is
/// a reference of that document's, as [source]'s is. Later sets on either run
/// do not reach the other.
DocxRun copyRunWithText(DocxRun source, String text) =>
    copyRunWithContent(source, const <DocxRunContent>[]).._setText(text);

/// A new run holding [content], otherwise as [copyRunWithText] makes one. A
/// field mark in it stays the same mark, so what points at the mark follows it
/// to the new run.
DocxRun copyRunWithContent(DocxRun source, List<DocxRunContent> content) {
  final DocxRun copy = DocxRun._read(
    source._source,
    const <KeptAttribute>[],
    const <DocxRunContent>[],
  );
  propertySetOfRunProperties(
    copy._properties,
  ).takeValuesSetOn(propertySetOfRunProperties(source._properties));
  copy
    .._readIn = source._readIn
    .._apply(content, 0);
  return copy;
}

/// A new run holding [text], split and scrubbed as [DocxRun.text] is, with
/// the `w:rPr` of the first `w:r` inside the opaque `w:fldSimple` [field], in
/// document order, read as the reader reads a run's; a run of no properties
/// when [field] holds no run, or its first run no `w:rPr`. It has no `w:r`
/// attributes and belongs to no paragraph.
///
/// The run counts as read in the document of [field]'s paragraph, as a run
/// read from the file would. [field]'s slice is read again, nested at most
/// [maxDepth] deep; it was read under the part's limit already.
DocxRun runOfSimpleField(
  DocxOpaqueInline field,
  String text, {
  int maxDepth = 256,
}) {
  final DocxRun run = DocxRun._read(
    _firstRunPropertiesIn(field._xml, maxDepth) ??
        const PropertyContainer.empty(),
    const <KeptAttribute>[],
    const <DocxRunContent>[],
  );
  final DocxParagraph? paragraph = field._paragraph;
  final DocxEditSink? sink = paragraph == null ? null : editSinkOf(paragraph);
  run
    .._readIn = identical(sink, DocxEditSink.none) ? null : sink
    .._setText(text);
  return run;
}

/// A new run without text of the properties [rPr], a `w:rPr` captured from the
/// part; it counts as read in the document of [readIn], if that is one.
DocxRun runOfCapturedProperties(
  OpaqueXml rPr, {
  DocxEditSink? readIn,
  int maxDepth = 256,
}) => DocxRun._read(
  PropertyContainer.read(readerOfCaptured(rPr, maxDepth), runPropertiesSchema),
  const <KeptAttribute>[],
  const <DocxRunContent>[],
).._readIn = identical(readIn, DocxEditSink.none) ? null : readIn;

/// The `w:rPr` of the first `w:r` inside [xml], or `null` when it holds no
/// run or that run has no `w:rPr`.
PropertyContainer? _firstRunPropertiesIn(OpaqueXml xml, int maxDepth) {
  final XmlPullReader r = readerOfCaptured(xml, maxDepth);
  final int depth = r.depth;
  while (r.next()) {
    if (r.eventType == XmlEventType.endElement && r.depth < depth) break;
    if (r.eventType != XmlEventType.startElement || !isW(r, 'r')) continue;
    PropertyContainer? properties;
    eachChild(r, () {
      if (properties == null && isW(r, 'rPr')) {
        properties = PropertyContainer.read(r, runPropertiesSchema);
      } else {
        r.skip();
      }
    });
    return properties;
  }
  return null;
}

/// The paragraph that [inline] is in, the container that holds it there and
/// its index in what holds it: the container is `null` for an inline of the
/// paragraph itself.
///
/// Throws [StateError] for an inline in no paragraph, or held by a
/// [DocxField], which the template replaces whole and never edits inside.
(DocxParagraph, _InlineContainer?, int) _holderOf(DocxInline inline) {
  final DocxParagraph? paragraph = inline._paragraph;
  if (paragraph == null) {
    throw StateError('The inline is in no paragraph.');
  }
  if (inline._field != null) {
    throw StateError('The inline is in a field; replace the field whole.');
  }
  final _InlineContainer? holder = inline._container;
  final List<DocxInline> inlines = holder == null
      ? paragraph.inlines
      : holder._inlines;
  final int index = inlines.indexWhere((DocxInline i) => identical(i, inline));
  if (index < 0) {
    throw StateError('The inline is in no paragraph.');
  }
  return (paragraph, holder, index);
}

/// Whether an inline held by [holder] is in a hyperlink, through any content
/// controls around it.
bool _isUnderHyperlink(_InlineContainer? holder) {
  for (
    _InlineContainer? at = holder;
    at != null;
    at = (at as DocxInline)._container
  ) {
    if (at is DocxHyperlink) return true;
  }
  return false;
}

/// Whether [inline] is a hyperlink or holds one.
bool _holdsHyperlink(DocxInline inline) =>
    inline is DocxHyperlink ||
    (heldInlinesOf(inline)?.any(_holdsHyperlink) ?? false);

/// Removes [inline] from the paragraph, the hyperlink or the content control
/// that holds it, as one change: through the paragraph's own recorded edit
/// ([DocxParagraph.removeInlineAt]) for an inline of the paragraph, and as an
/// edit of the holder's inlines for one of a hyperlink or a control. A run
/// removed from one stays its holder's, as [DocxHyperlink] has it, so it
/// cannot go elsewhere, and an undo puts it back.
///
/// Throws [StateError] for an inline in no paragraph, or held by a
/// [DocxField], before anything changes.
void removeHeldInline(DocxInline inline) {
  final (DocxParagraph paragraph, _InlineContainer? holder, int index) =
      _holderOf(inline);
  if (holder == null) {
    paragraph.removeInlineAt(index);
  } else {
    holder._splice(index, index + 1, const <DocxInline>[]);
  }
}

/// Puts [replacement], which nothing may hold, where [inline] is, in its
/// paragraph, its hyperlink or its content control, as one change, as
/// [removeHeldInline] edits them. [inline] is then in no paragraph.
///
/// The styles [replacement] names are not resolved against the document's:
/// give it runs of the document's own (`copyRunWithText`,
/// `runOfSimpleField`) or of no style.
///
/// Throws [StateError] for an [inline] in no paragraph or held by a
/// [DocxField], and for a [replacement] that is held anywhere, and
/// [ArgumentError] for a [DocxHyperlink], or a content control that holds
/// one, put in a hyperlink; all before anything changes.
void replaceHeldInline(DocxInline inline, DocxInline replacement) {
  final (DocxParagraph paragraph, _InlineContainer? holder, int index) =
      _holderOf(inline);
  if (replacement._paragraph != null ||
      replacement._field != null ||
      replacement._container != null) {
    throw StateError(
      'The replacement is already in a paragraph or in another inline.',
    );
  }
  if (holder == null) {
    replaceInlineAt(paragraph, index, replacement);
    return;
  }
  if (_isUnderHyperlink(holder) && _holdsHyperlink(replacement)) {
    throw ArgumentError.value(
      replacement,
      'replacement',
      'must not be a hyperlink inside a hyperlink',
    );
  }
  holder._splice(index, index + 1, <DocxInline>[replacement]);
}

/// Puts [replacements], in order, where [inline] is, in its paragraph, its
/// hyperlink or its content control; with none, removes [inline]. In a
/// paragraph the first takes [inline]'s place as [replaceHeldInline] does and
/// each other is inserted after it (`DocxParagraph.insertInline`), one change
/// each; in a hyperlink or a control it is one edit of the holder's inlines.
/// Make it inside a transaction to undo it whole. [inline] is then in no
/// paragraph.
///
/// Throws [StateError] for an [inline] in no paragraph or held by a
/// [DocxField], and for a replacement that is held anywhere, and
/// [ArgumentError] for a [DocxHyperlink], or a content control that holds
/// one, put in a hyperlink; all before anything changes.
void spliceHeldInline(DocxInline inline, List<DocxInline> replacements) {
  final (DocxParagraph paragraph, _InlineContainer? holder, int index) =
      _holderOf(inline);
  for (final DocxInline replacement in replacements) {
    if (replacement._paragraph != null ||
        replacement._field != null ||
        replacement._container != null) {
      throw StateError(
        'A replacement is already in a paragraph or in another inline.',
      );
    }
    if (_isUnderHyperlink(holder) && _holdsHyperlink(replacement)) {
      throw ArgumentError.value(
        replacement,
        'replacements',
        'must not hold a hyperlink to go inside a hyperlink',
      );
    }
  }
  if (holder != null) {
    holder._splice(index, index + 1, replacements);
    return;
  }
  if (replacements.isEmpty) {
    paragraph.removeInlineAt(index);
    return;
  }
  replaceInlineAt(paragraph, index, replacements.first);
  for (int i = 1; i < replacements.length; i++) {
    paragraph.insertInline(index + i, replacements[i]);
  }
}

/// Copies of [source], inlines of one list, for a section of the template
/// fill that repeats (plan T2, Ruling 10): new objects in no paragraph, each
/// marked as a copy (`isTemplateCopy`), so a save gives what they hold new
/// ids; [source] is unchanged.
///
/// A copy leaves out every typed bookmark mark and every element of
/// `copyDroppedNames`, wherever it is: an inline of the list, of a field, of
/// a hyperlink or of a content control, run content, or an element inside a
/// kept inline or run content (`withoutAnnotations`). A run left empty keeps
/// its properties. The result's `dropped` names what was left out.
///
/// A copied run keeps its `w:rPr` as read and the values set on it since,
/// as [copyRunWithText] copies them, its `w:r` attributes and its removed
/// count, and counts as read where its source was; later sets on either run
/// do not reach the other. A field copies its runs and keeps its result's
/// place, a hyperlink its start tag (or its targets, for one the API built)
/// and its inlines, a content control its properties and its inlines (its
/// id reads `null`, as each save gives a copy one of its own), and a picture
/// is a new one: one read keeps its element
/// and its image, one the API built its image, size, name and description.
/// An opaque inline keeps its visible text. Kept elements are read again,
/// nested at most [maxDepth] deep: give the document's
/// `DocxReadLimits.maxDepth`, under which they were read already; a deeper
/// one throws a `DocxReadException` (`withoutAnnotations`).
CopyResult<DocxInline> copyInlines(
  List<DocxInline> source, {
  required int maxDepth,
}) {
  final Set<String> dropped = <String>{};
  final List<DocxInline> items = _copyInlineList(source, dropped, maxDepth);
  items.forEach(markTemplateCopy);
  return (items: items, dropped: dropped);
}

/// Copies of [source] as [copyInlines] makes them, but not marked: the
/// inlines of a copied paragraph, which is marked itself. What a copy leaves
/// out is added to [dropped].
List<DocxInline> copiedInlinesOf(
  List<DocxInline> source,
  Set<String> dropped,
  int maxDepth,
) => _copyInlineList(source, dropped, maxDepth);

List<DocxInline> _copyInlineList(
  List<DocxInline> source,
  Set<String> dropped,
  int maxDepth,
) => <DocxInline>[
  for (final DocxInline inline in source)
    ?_copyInline(inline, dropped, maxDepth),
];

/// A copy of [inline], or `null` when a copy leaves it out; what it leaves
/// out is added to [dropped].
DocxInline? _copyInline(DocxInline inline, Set<String> dropped, int maxDepth) {
  switch (inline) {
    case DocxRun():
      return _copyRun(inline, dropped, maxDepth);
    case DocxBookmarkStart():
      dropped.add('bookmarkStart');
      return null;
    case DocxBookmarkEnd():
      dropped.add('bookmarkEnd');
      return null;
    case DocxOpaqueInline():
      if (isDroppedByCopy(inline.namespaceUri, inline.localName)) {
        dropped.add(inline.localName);
        return null;
      }
      final (:OpaqueXml xml, dropped: Set<String> inside) = withoutAnnotations(
        inline._xml,
        maxDepth,
      );
      dropped.addAll(inside);
      return DocxOpaqueInline._(
        xml,
        inline.text,
        inline._holdsRuns,
        inline._breaksFields,
      );
    case DocxField():
      final List<DocxInline> inlines = <DocxInline>[];
      int resultStart = inline._resultStart;
      for (int i = 0; i < inline._inlines.length; i++) {
        final DocxInline? copy = _copyInline(
          inline._inlines[i],
          dropped,
          maxDepth,
        );
        if (copy != null) {
          inlines.add(copy);
        } else if (i < inline._resultStart) {
          resultStart--;
        }
      }
      return DocxField._read(inlines, resultStart);
    case DocxHyperlink():
      return DocxHyperlink._copy(
        inline,
        _copyInlineList(inline._inlines, dropped, maxDepth),
      );
    case DocxInlineContentControl():
      final OpaqueXml? end = copiedEndProperties(
        inline._data,
        dropped,
        maxDepth,
      );
      return DocxInlineContentControl._read(
        (DocxEditSink Function() sink) => ContentControlData.copyOf(
          inline._data,
          endProperties: end,
          sink: sink,
        ),
        _copyInlineList(inline._inlines, dropped, maxDepth),
        inline._holdsRuns,
        inline._breaksFields,
      );
  }
}

/// A copy of [source], as [copyInlines] copies a run.
DocxRun _copyRun(DocxRun source, Set<String> dropped, int maxDepth) {
  final List<DocxRunContent> content = <DocxRunContent>[];
  for (final DocxRunContent c in source._content) {
    switch (c) {
      case DocxPicture():
        content.add(copyOfPicture(c));
      case DocxChartDrawing():
        content.add(copyOfChartDrawing(c));
      case DocxFieldMark():
        content.add(copyOfFieldMark(c));
      case DocxOpaqueRunContent():
        final OpaqueXml xml = opaqueRunContentXml(c);
        if (isDroppedByCopy(xml.namespaceUri, xml.localName)) {
          dropped.add(xml.localName);
          continue;
        }
        final (xml: OpaqueXml kept, dropped: Set<String> inside) =
            withoutAnnotations(xml, maxDepth);
        dropped.addAll(inside);
        content.add(identical(kept, xml) ? c : opaqueRunContentLike(c, kept));
      default:
        content.add(c);
    }
  }
  final DocxRun copy = DocxRun._read(
    source._source,
    source._attributes,
    content,
  );
  propertySetOfRunProperties(
    copy._properties,
  ).takeValuesSetOn(propertySetOfRunProperties(source._properties));
  copy
    .._readIn = source._readIn
    .._removed = source._removed;
  return copy;
}

/// Splits [run] before the character [offset] of its content at
/// [contentIndex], a [DocxText], and returns the new run: [run] keeps the
/// content before, and a new run with [run]'s properties as they are now
/// (as [copyRunWithText] copies them), its `w:r` attributes and the content
/// from there on goes right after [run], in what holds it.
/// The new run counts as read where [run] was; [run] keeps its removed
/// count. It is marked as a copy (`isTemplateCopy`), so a save renews its
/// ids, when [run] is one, or when [run]'s `w:rPr` as read holds a revision
/// (`w:ins`, `w:del`, `w:moveFrom`, `w:moveTo`, `w:rPrChange`): two runs
/// must not share its `w:id`.
///
/// An [offset] of 0 leaves [run] the content before the text, and one at
/// the text's end leaves the new run the content after it; either may be
/// empty. [offset] counts UTF-16 code units: split between characters.
///
/// It is one change: the text edit and the insertion are applied together
/// through the paragraph's sink, so an undo gives one run back.
///
/// Throws [StateError] for a run in no paragraph or held by a [DocxField],
/// [RangeError] for a [contentIndex] that is not one of [run]'s content or an
/// [offset] outside 0 to the text's length, and [ArgumentError] for content
/// that is not a [DocxText] or an [offset] between the two halves of a
/// surrogate pair; all before anything changes.
DocxRun splitRunAt(DocxRun run, int contentIndex, int offset) {
  final (DocxParagraph paragraph, _InlineContainer? holder, int index) =
      _holderOf(run);
  final List<DocxRunContent> content = run._content;
  RangeError.checkValidIndex(contentIndex, content, 'contentIndex');
  final DocxRunContent piece = content[contentIndex];
  if (piece is! DocxText) {
    throw ArgumentError.value(
      contentIndex,
      'contentIndex',
      'must be the index of a DocxText',
    );
  }
  final String text = piece.text;
  RangeError.checkValueInInterval(offset, 0, text.length, 'offset');
  if (offset > 0 &&
      offset < text.length &&
      _isHighSurrogate(text.codeUnitAt(offset - 1)) &&
      _isLowSurrogate(text.codeUnitAt(offset))) {
    throw ArgumentError.value(
      offset,
      'offset',
      'must not fall between the two halves of a surrogate pair',
    );
  }
  final List<DocxRunContent> before = <DocxRunContent>[
    ...content.sublist(0, contentIndex),
    if (offset == text.length)
      piece
    else if (offset > 0)
      DocxText(text.substring(0, offset)),
  ];
  final List<DocxRunContent> after = <DocxRunContent>[
    if (offset == 0)
      piece
    else if (offset < text.length)
      DocxText(text.substring(offset)),
    ...content.sublist(contentIndex + 1),
  ];
  final DocxRun added = DocxRun._read(run._source, run._attributes, after);
  propertySetOfRunProperties(
    added._properties,
  ).takeValuesSetOn(propertySetOfRunProperties(run._properties));
  added._readIn = run._readIn;
  // Both halves hold the run's properties, and a copy's content: the new
  // half is renewed as a copy at save when either holds an id.
  if (isTemplateCopy(run) || _holdsRevision(run._source)) {
    markTemplateCopy(added);
  }
  editSinkOf(paragraph).atomically(() {
    final DocxRunText previous = runTextOf(run);
    run._apply(before, run._removed);
    run._sink.runTextSet(run, previous);
    if (holder == null) {
      paragraph.insertInline(index + 1, added);
    } else {
      holder._splice(index + 1, index + 1, <DocxInline>[added]);
    }
  });
  return added;
}

bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;

bool _isLowSurrogate(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;

/// The revision elements a run's `w:rPr` may hold, each with a `w:id`.
const List<String> _runRevisionNames = <String>[
  'ins',
  'del',
  'moveFrom',
  'moveTo',
  'rPrChange',
];

/// Whether the `w:rPr` [properties] holds a revision, whose `w:id` two
/// runs must not share.
bool _holdsRevision(PropertyContainer properties) =>
    _runRevisionNames.any(properties.holds);

/// Whether the `w:rPr` of [run] as read holds a revision, with a `w:id` that
/// a copy of the run must not share.
bool runHoldsRevision(DocxRun run) => _holdsRevision(run._source);

/// The local names, in WordprocessingML, of the marks a filled field keeps
/// ([fieldMarkCopies]): elements that hold no content and may be one half of
/// a pair whose other half is outside the field (Ruling 6's transparent
/// inlines but `w:del` and `w:moveFrom`, which hold the old result's text).
const Set<String> carriedMarkNames = <String>{
  'proofErr',
  'commentRangeStart',
  'commentRangeEnd',
  'moveFromRangeStart',
  'moveFromRangeEnd',
  'moveToRangeStart',
  'moveToRangeEnd',
  'permStart',
  'permEnd',
};

/// Copies, in file order, of the bookmark marks and the [carriedMarkNames]
/// marks [field] holds, in its instruction, its result and the fields,
/// hyperlinks and content controls inside them, for a fill that replaces
/// [field] whole to put back after its value: without them half a bookmark or
/// comment range would go.
///
/// A copy is written as its original: a mark read from the file keeps its
/// element, and the end of a built bookmark whose start is copied too names
/// the copied start. The originals stay [field]'s, so an undo that puts
/// [field] back has them.
List<DocxInline> fieldMarkCopies(DocxField field) {
  final List<DocxInline> out = <DocxInline>[];
  final Map<DocxBookmarkStart, DocxBookmarkStart> starts =
      Map<DocxBookmarkStart, DocxBookmarkStart>.identity();
  visitInlines(field, (DocxInline inline) {
    switch (inline) {
      case DocxBookmarkStart():
        final OpaqueXml? xml = inline._xml;
        final DocxBookmarkStart copy = xml == null
            ? DocxBookmarkStart._built(inline.name, inline._repairedFrom)
            : DocxBookmarkStart._read(xml, inline.id, inline.name);
        starts[inline] = copy;
        out.add(copy);
      case DocxBookmarkEnd():
        final OpaqueXml? xml = inline._xml;
        final DocxBookmarkStart? start = inline.start;
        out.add(
          xml != null
              ? DocxBookmarkEnd._read(xml, inline.id)
              : DocxBookmarkEnd._built(starts[start] ?? start),
        );
      case DocxOpaqueInline():
        if (inline.namespaceUri == Ns.w &&
            carriedMarkNames.contains(inline.localName)) {
          out.add(
            DocxOpaqueInline._(
              inline._xml,
              inline.text,
              inline._holdsRuns,
              inline._breaksFields,
            ),
          );
        }
      default:
        break;
    }
  });
  return out;
}

/// The paragraph [inline] is in, or `null`.
DocxParagraph? paragraphOf(DocxInline inline) => inline._paragraph;

/// Records that [inline], and every inline it holds, is now in [paragraph]
/// (`null`: in none). Only the paragraph's own edits call it.
void setParagraphOf(DocxInline inline, DocxParagraph? paragraph) {
  inline._paragraph = paragraph;
  final List<DocxInline>? held = switch (inline) {
    DocxField() => inline._inlines,
    DocxHyperlink() => inline._inlines,
    DocxInlineContentControl() => inline._inlines,
    DocxRun() ||
    DocxOpaqueInline() ||
    DocxBookmarkStart() ||
    DocxBookmarkEnd() => null,
  };
  if (held != null) {
    for (final DocxInline h in held) {
      setParagraphOf(h, paragraph);
    }
  }
}

/// Whether [inline] is held by a hyperlink.
bool isInHyperlink(DocxInline inline) => inline._container is DocxHyperlink;

/// Whether [inline] is held by a content control.
bool isInInlineControl(DocxInline inline) =>
    inline._container is DocxInlineContentControl;

/// The content controls around [inline] in its paragraph, the innermost first,
/// through the hyperlinks and fields between them; not [inline] itself.
Iterable<DocxInlineContentControl> inlineControlsAround(
  DocxInline inline,
) sync* {
  DocxInline? at = inline;
  while (at != null) {
    at = (at._container ?? at._field) as DocxInline?;
    if (at is DocxInlineContentControl) yield at;
  }
}

/// An opaque inline for the element [xml] captured.
///
/// [text] is its visible text, when the reader computed it while capturing;
/// without it, [visibleText] computes it from [xml]. [holdsRuns] says that a
/// run or a `w:fldSimple` is inside it, and [breaksFields] that the field
/// marks inside it do not pair among themselves.
DocxOpaqueInline opaqueInline(
  OpaqueXml xml, {
  String? text,
  bool holdsRuns = false,
  bool breaksFields = false,
}) =>
    DocxOpaqueInline._(xml, text ?? visibleText(xml), holdsRuns, breaksFields);

/// The element [inline] keeps, for the writer.
OpaqueXml opaqueInlineXml(DocxOpaqueInline inline) => inline._xml;

/// Whether a run or a `w:fldSimple` is inside [inline].
bool opaqueInlineHoldsRuns(DocxOpaqueInline inline) => inline._holdsRuns;

/// Whether the field marks inside [inline] do not pair among themselves.
bool opaqueInlineBreaksFields(DocxOpaqueInline inline) => inline._breaksFields;

/// The local names, in WordprocessingML, of the containers whose runs are
/// visible text.
const Set<String> _visibleContainers = <String>{
  'ins',
  'moveTo',
  'hyperlink',
  'smartTag',
  'customXml',
  'fldSimple',
  'dir',
  'bdo',
  'sdtContent',
};

/// The text the inline element [node] shows, as a paragraph's text counts
/// it ([VisibleTextCollector] has the rule).
///
/// It parses [node]'s slice again, nested at most [maxDepth] deep; the
/// reader instead collects the text while it captures the element. Throws
/// an [XmlParseException] for an entity in a `w:t` that cannot be decoded.
String visibleText(OpaqueXml node, {int maxDepth = 256}) {
  // A root that declares the bindings the slice inherited, so its prefixes
  // resolve as they did in the document.
  final StringBuffer source = StringBuffer('<r');
  node.inheritedNamespaces.forEach((String prefix, String uri) {
    source
      ..write(prefix.isEmpty ? ' xmlns="' : ' xmlns:$prefix="')
      ..write(escapeXmlAttribute(scrubXmlText(uri).text))
      ..write('"');
  });
  source
    ..write('>')
    ..write(node.xml)
    ..write('</r>');
  final XmlPullReader r = XmlPullReader(
    source.toString(),
    maxDepth: maxDepth + 1,
  );
  r.nextTag();
  r.nextTag();
  final VisibleTextCollector collector = VisibleTextCollector();
  OpaqueXml.capture(r, onEvent: collector.add);
  return collector.text;
}

/// What an open element of a slice contributes to its visible text.
enum _Visible {
  /// A container whose runs are visible: `w:ins`, `w:hyperlink` and the
  /// others of [_visibleContainers], or the slice itself.
  container,

  /// A `w:sdt`: only its `w:sdtContent` is visible.
  sdt,

  /// A `w:r`.
  run,

  /// A `w:t` in a run: its character data is the text.
  text,

  /// Anything else: nothing inside it is visible.
  hidden,
}

/// Collects the visible text of an inline element from the events of its
/// capture: pass [add] as `onEvent` to `OpaqueXml.capture`.
///
/// Runs (`w:r`) give their `w:t` text, `\t` for `w:tab`, and `\n` for
/// `w:br` and `w:cr`; nothing else in a run is text (`w:delText`,
/// `w:delInstrText`, `w:instrText`, drawings and other content give `''`).
/// Inserted and moved-in text counts: `w:ins`, `w:moveTo`, `w:hyperlink`,
/// `w:smartTag`, `w:customXml`, `w:fldSimple`, `w:dir` and `w:bdo` give the
/// text of their children in order, recursively, and `w:sdt` gives that of
/// its `w:sdtContent` only, never the placeholders of `w:sdtPr`. Deleted and
/// moved-away text does not: `w:del` and `w:moveFrom` give `''` wherever
/// they are nested, so a `w:del` inside a `w:ins` is deleted. Any other
/// element, or one in another namespace, gives `''`. Elements are matched by
/// namespace and local name, never by prefix.
final class VisibleTextCollector {
  final StringBuffer _out = StringBuffer();

  /// What each open element contributes, innermost last.
  final List<_Visible> _open = <_Visible>[];

  /// The visible text collected so far.
  String get text => _out.toString();

  /// The length of [text], without building it.
  int get length => _out.length;

  /// Takes the event [r] is on. Throws an [XmlParseException] for character
  /// data in a `w:t` holding an entity that cannot be decoded.
  void add(XmlPullReader r) {
    switch (r.eventType) {
      case XmlEventType.startElement:
        _open.add(_kindOf(r, _open.isEmpty ? _Visible.container : _open.last));
      case XmlEventType.endElement:
        if (_open.isNotEmpty) _open.removeLast();
      case XmlEventType.characters || XmlEventType.cdata:
        if (_open.isNotEmpty && _open.last == _Visible.text) {
          _out.write(r.text);
        }
      default:
        break;
    }
  }

  /// What the element [r] starts contributes inside a [parent], writing
  /// the text of a tab or break at once.
  _Visible _kindOf(XmlPullReader r, _Visible parent) {
    if (parent == _Visible.hidden ||
        parent == _Visible.text ||
        r.namespaceUri != Ns.w) {
      return _Visible.hidden;
    }
    final String name = r.localName;
    switch (parent) {
      case _Visible.container:
        if (name == 'r') return _Visible.run;
        if (name == 'sdt') return _Visible.sdt;
        return _visibleContainers.contains(name)
            ? _Visible.container
            : _Visible.hidden;
      case _Visible.sdt:
        return name == 'sdtContent' ? _Visible.container : _Visible.hidden;
      case _Visible.run:
        switch (name) {
          case 't':
            return _Visible.text;
          case 'tab':
            _out.write('\t');
          case 'br' || 'cr':
            _out.write('\n');
        }
        return _Visible.hidden;
      case _Visible.text || _Visible.hidden:
        return _Visible.hidden;
    }
  }
}
