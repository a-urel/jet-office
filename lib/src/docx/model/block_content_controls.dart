/// Content controls among blocks: [DocxBlockContentControl].
///
/// Not ported from Quds; written for jet_office. It is a part of the blocks'
/// library because [DocxBlock] is sealed; `content_controls.dart` has what
/// the inline and the block form share.
///
/// The content of a control is read by the rules of a story's blocks. It
/// counts as no story of its own: a section break inside it starts no
/// section, and a table in it nests as one beside it does.
part of 'blocks.dart';

/// A content control among the blocks of a body, a header, a footer or a
/// table cell, a `w:sdt`.
///
/// The container shows a control as one block; [blocks] shows what it holds.
/// Its paragraphs and tables are edited as any other, each edit one change of
/// the document's log, and the locations of its warnings go through it
/// (`body/sdt[0]/p[1]`). A block stays in its control: it cannot be inserted
/// elsewhere, even after the control left its container.
///
/// Setting the text of a run inside does not end the placeholder state
/// ([isShowingPlaceholder]) or a binding ([isBound]): Word then still shows
/// the text as a prompt, or replaces it by the bound value.
final class DocxBlockContentControl extends DocxBlock
    implements DocxContentControl {
  DocxBlockContentControl._read(
    ContentControlData Function(DocxEditSink Function() sink) data,
    this._blocks,
  ) : super._() {
    _data = data(() => _sink);
    for (final DocxBlock block in _blocks) {
      if (block._container != null) {
        throw StateError('The block is already in a container.');
      }
      block._container = this;
    }
  }

  /// What the file holds of the control besides its content.
  late final ContentControlData _data;

  DocxEditSink _sink = DocxEditSink.none;

  final List<DocxBlock> _blocks;

  late final List<DocxBlock> _blocksView = UnmodifiableListView<DocxBlock>(
    _blocks,
  );

  /// The blocks the control holds, in order: what a body can hold. The list
  /// cannot be modified.
  List<DocxBlock> get blocks => _blocksView;

  /// The text of the control: the text of its paragraphs joined by `\n`, as
  /// [DocxTableCell.text] joins those of a cell. A prompt counts
  /// ([isShowingPlaceholder]).
  @override
  String get text {
    final List<String> lines = <String>[];
    _addLinesOf(_blocks, lines);
    return lines.join('\n');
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
      'DocxBlockContentControl(${type.name}, ${tag ?? title ?? ''})';
}

/// A control the reader or a copy builds: [data] gives what the file holds
/// besides the content, for the sink its edits go to, and [blocks] the
/// content, which is the control's from now on. A block already in a
/// container throws [StateError].
DocxBlockContentControl readBlockContentControl({
  required ContentControlData Function(DocxEditSink Function() sink) data,
  required List<DocxBlock> blocks,
}) => DocxBlockContentControl._read(data, blocks);

/// What the file holds of [control] besides its content.
ContentControlData blockContentControlDataOf(DocxBlockContentControl control) =>
    control._data;

/// The content controls around [block], the innermost first, through the cells
/// and tables between them; not [block] itself.
Iterable<DocxBlockContentControl> blockControlsAround(DocxBlock block) sync* {
  for (Object? at = block._container; at != null; at = parentOf(at)) {
    if (at is DocxBlockContentControl) yield at;
  }
}

/// Inserts [block] at [index] of the blocks of [control], as
/// [DocxTableCell.insertBlock] does in a cell: for the template fill, which
/// expands a section inside a control.
void insertBlockInControl(
  DocxBlockContentControl control,
  int index,
  DocxBlock block,
) => primitives.insertBlock(
  control._sink,
  control,
  control._blocks,
  index,
  block,
);

/// Removes the block at [index] of the blocks of [control]. It may be left
/// with none, which Word does not write: the caller then inserts one.
void removeBlockInControl(DocxBlockContentControl control, int index) =>
    primitives.removeBlock(control._sink, control, control._blocks, index);

/// Every content control of [blocks] in reading order, each before those it
/// holds: the ones among blocks, in the cells of tables and among the inlines
/// of paragraphs, in a hyperlink or a field too.
Iterable<DocxContentControl> contentControlsIn(
  Iterable<DocxBlock> blocks,
) sync* {
  for (final DocxBlock block in blocks) {
    final List<DocxContentControl> found = <DocxContentControl>[];
    visitBlocks(block, (DocxBlock b) {
      if (b is DocxBlockContentControl) {
        found.add(b);
      } else if (b is DocxParagraph) {
        for (final DocxInline inline in b._inlines) {
          _addControlsIn(inline, found);
        }
      }
    });
    yield* found;
  }
}

void _addControlsIn(DocxInline inline, List<DocxContentControl> found) {
  if (inline is DocxInlineContentControl) found.add(inline);
  for (final DocxInline held in heldInlinesOf(inline) ?? const <DocxInline>[]) {
    _addControlsIn(held, found);
  }
}

/// How many content controls among blocks nest in [item] (a block, a row or a
/// cell), itself counted.
int _blockControlNestingIn(Object item) {
  final Iterable<Object> held = switch (item) {
    DocxTable() => item._rows,
    DocxTableRow() => item._cells,
    DocxTableCell() => item._blocks,
    DocxBlockContentControl() => item._blocks,
    _ => const <Object>[],
  };
  int deepest = 0;
  for (final Object h in held) {
    final int nesting = _blockControlNestingIn(h);
    if (nesting > deepest) deepest = nesting;
  }
  return item is DocxBlockContentControl ? deepest + 1 : deepest;
}

/// Whether [block] is in a content control, directly or in a table there.
bool _isInControl(DocxBlock block) => blockControlsAround(block).isNotEmpty;
