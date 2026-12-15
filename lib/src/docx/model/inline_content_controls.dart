/// Content controls among a paragraph's inlines: [DocxInlineContentControl].
///
/// Not ported from Quds; written for jet_office. It is a part of the inlines'
/// library because [DocxInline] is sealed; `content_controls.dart` has what
/// the inline and the block form share.
///
/// The content of a control is read by the rules of a paragraph's inlines,
/// and the plain fields among it are grouped inside the control alone, as a
/// hyperlink's are. To a field around it, a control is what the opaque
/// inline it was before D7 was: the reader records whether a run is inside
/// it and whether the field marks inside it pair among themselves, so the
/// fields of a paragraph are grouped as they were.
part of 'inlines.dart';

/// A content control among the inlines of a paragraph, a `w:sdt`.
///
/// [DocxParagraph.inlines] shows a control as one inline; [inlines] shows
/// what it holds, and the paragraph's text includes [text]. Its runs are
/// ordinary [DocxRun]s whose text and properties can be set: each such edit
/// is one change of the document's log, as for a run of the paragraph, and a
/// run of a control counts in the run locations of its paragraph's warnings
/// (`p[i]/r[j]`), in file order. An inline stays in its control: it cannot
/// be inserted elsewhere, even after the control left its paragraph.
///
/// Setting the text of a run inside does not end the placeholder state
/// ([isShowingPlaceholder]) or a binding ([isBound]): Word then still shows
/// the text as a prompt, or replaces it by the bound value.
final class DocxInlineContentControl extends DocxInline
    with _InlineContainer
    implements DocxContentControl {
  DocxInlineContentControl._read(
    ContentControlData Function(DocxEditSink Function() sink) data,
    this._inlines,
    this._holdsRuns,
    this._breaksFields,
  ) : super._() {
    _data = data(() => _sink);
    _hold();
  }

  /// What the file holds of the control besides its content.
  late final ContentControlData _data;

  @override
  final List<DocxInline> _inlines;

  late final List<DocxInline> _inlinesView = UnmodifiableListView<DocxInline>(
    _inlines,
  );

  /// Whether a run or a `w:fldSimple` is inside the element, which can then
  /// not sit in the instruction of a field.
  final bool _holdsRuns;

  /// Whether the field marks inside the element do not pair among themselves,
  /// so some of them belong to a field around it.
  final bool _breaksFields;

  /// The inlines the control holds, in order: what a paragraph can hold. The
  /// list cannot be modified.
  List<DocxInline> get inlines => _inlinesView;

  /// The text of [inlines], as a paragraph's text is made of its inlines'. A
  /// prompt counts ([isShowingPlaceholder]).
  @override
  String get text {
    final StringBuffer out = StringBuffer();
    for (final DocxInline inline in _inlines) {
      out.write(inline.text);
    }
    return out.toString();
  }

  @override
  DocxContentControlType get type => _data.type;

  @override
  String? get title => _data.title;

  @override
  String? get tag => _data.tag;

  @override
  int? get id => _data.id;

  @override
  DocxContentControlLock get lock => _data.lock;

  @override
  bool get isShowingPlaceholder => _data.isShowingPlaceholder;

  @override
  bool get isBound => _data.isBound;

  @override
  List<DocxContentControlItem> get items => _data.items;

  @override
  bool? get isChecked => _data.isChecked;

  @override
  DateTime? get date => _data.date;

  @override
  String toString() =>
      'DocxInlineContentControl(${type.name}, ${tag ?? title ?? ''})';
}

/// A control the reader or a copy builds: [data] gives what the file holds
/// besides the content, for the sink its edits go to, and [inlines] the
/// content, grouped by [groupFields], which is the control's from now on.
/// [holdsRuns] and [breaksFields] are what an opaque inline of the same
/// element would hold ([opaqueInline]).
DocxInlineContentControl readInlineContentControl({
  required ContentControlData Function(DocxEditSink Function() sink) data,
  required List<DocxInline> inlines,
  required bool holdsRuns,
  required bool breaksFields,
}) => DocxInlineContentControl._read(data, inlines, holdsRuns, breaksFields);

/// What the file holds of [control] besides its content.
ContentControlData inlineContentControlDataOf(
  DocxInlineContentControl control,
) => control._data;

/// How many content controls nest in [inline], itself counted.
int controlNestingIn(DocxInline inline) {
  int deepest = 0;
  for (final DocxInline held in heldInlinesOf(inline) ?? const <DocxInline>[]) {
    final int nesting = controlNestingIn(held);
    if (nesting > deepest) deepest = nesting;
  }
  return inline is DocxInlineContentControl ? deepest + 1 : deepest;
}
