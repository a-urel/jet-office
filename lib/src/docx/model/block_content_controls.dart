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
/// (`body/sdt[0]/p[1]`). A block stays in its control until it is taken
/// out ([removeBlockAt]), even after the control left its container.
///
/// Use [setText] to give the control a value: setting the text of a run inside
/// ends neither the placeholder state ([isShowingPlaceholder]) nor a binding
/// ([isBound]), and Word then still shows the text as a prompt, or replaces it
/// by the bound value.
final class DocxBlockContentControl extends DocxBlock
    implements DocxContentControl {
  DocxBlockContentControl._read(
    ContentControlData Function(DocxEditSink Function() sink) data,
    this._blocks, {
    bool closes = false,
  }) : _readBlank = closes || !_blocks.every(_isRangeMarker)
           ? null
           : List<DocxBlock>.of(_blocks),
       super._() {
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

  /// The blocks read, when they showed nothing: none, or range markers alone;
  /// `null` for a control read with content.
  final List<DocxBlock>? _readBlank;

  late final List<DocxBlock> _blocksView = UnmodifiableListView<DocxBlock>(
    _blocks,
  );

  /// The blocks the control holds, in order: what a body can hold. The list
  /// cannot be modified, and shows later edits; use [addParagraph],
  /// [insertBlock], [removeBlockAt] and [replaceBlockAt].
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
  set title(String? value) => _data.title = value;

  @override
  String? get tag => _data.tag;

  @override
  set tag(String? value) => _data.tag = value;

  @override
  int? get id => _data.id;

  @override
  DocxContentControlLock get lock => _data.lock;

  @override
  set lock(DocxContentControlLock value) => _data.lock = value;

  @override
  bool get isShowingPlaceholder => _data.isShowingPlaceholder;

  @override
  bool get isBound => _data.isBound;

  @override
  void setText(String text) => setContentControlText(this, text);

  @override
  List<DocxContentControlItem> get items => _data.items;

  @override
  void selectItem(String valueOrText) =>
      selectContentControlItem(this, valueOrText);

  @override
  bool? get isChecked => _data.isChecked;

  @override
  set isChecked(bool? value) => setContentControlChecked(this, value);

  @override
  DateTime? get date => _data.date;

  @override
  void setDate(DateTime date) => setContentControlDate(this, date);

  /// Appends a new paragraph that holds [text] and returns it, as
  /// [DocxTableCell.addParagraph] does in a cell.
  DocxParagraph addParagraph([String text = '']) {
    final DocxParagraph paragraph = DocxParagraph.text(text);
    insertBlock(_blocks.length, paragraph);
    return paragraph;
  }

  /// Appends a new table of [columns] columns, with no rows yet, and returns
  /// it, as [DocxTableCell.addTable] does in a cell: without [columnWidthsPt]
  /// the columns share the width of the cell around the control, if it is in
  /// one, else the page's.
  DocxTable addTable({required int columns, List<double>? columnWidthsPt}) {
    int widthTwips = _pageTextWidthTwips;
    for (Object? at = _container; at != null; at = parentOf(at)) {
      if (at is DocxTableCell) {
        widthTwips = at._widthToShare(columns);
        break;
      }
    }
    final DocxTable table = newTable(
      columns,
      columnWidthsPt,
      widthTwips: widthTwips,
    );
    _sink.atomically(() {
      table.properties.style = _sink.ensureStyle(DocxBuiltInStyle.tableGrid);
      insertBlock(_blocks.length, table);
    });
    return table;
  }

  /// Inserts [block] at [index], from 0 to the number of blocks.
  ///
  /// It edits the blocks alone: the placeholder state and a binding stay
  /// ([isShowingPlaceholder], [isBound]).
  ///
  /// An [index] out of that range throws [RangeError]. A [block] already in a
  /// container throws [StateError]: remove it there first. A [block] that
  /// holds this control, that would nest tables or content controls past 80
  /// deep, or that is a paragraph with a section break, which starts no
  /// section in a control, throws [ArgumentError]. Nothing changes then.
  ///
  /// In a control of a document, the styles set on [block] are resolved as
  /// `DocxBody.insertBlock` says, and it may throw the same
  /// `DocxReadException`.
  void insertBlock(int index, DocxBlock block) {
    _checkNoBreak(block);
    insertBlockInControl(this, index, block);
  }

  /// Removes the block at [index]. The block is then in no container and can
  /// be inserted again. A control left without blocks is written with an empty
  /// paragraph, which is not in [blocks] until the file is read again.
  ///
  /// An [index] that is not one of a block throws [RangeError].
  void removeBlockAt(int index) => removeBlockInControl(this, index);

  /// Puts [block] in place of the block at [index]. The block replaced is
  /// then in no container.
  ///
  /// An [index] that is not one of a block throws [RangeError], and the rest
  /// is as for [insertBlock].
  void replaceBlockAt(int index, DocxBlock block) {
    _checkNoBreak(block);
    primitives.replaceBlock(_sink, this, _blocks, index, block);
  }

  /// Throws [ArgumentError] when [block], in no container, is a paragraph
  /// with a section break.
  static void _checkNoBreak(DocxBlock block) {
    if (block is DocxParagraph &&
        block._container == null &&
        block._section != null) {
      throw ArgumentError.value(
        block,
        'block',
        'must not bring a section break into a content control',
      );
    }
  }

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

/// Whether [control] must be written with an empty `w:p` after its blocks:
/// its blocks show nothing, trailing range markers aside, and were not read so.
bool controlNeedsParagraph(DocxBlockContentControl control) =>
    control._blocks.every(_isRangeMarker) &&
    !_blocksAsRead(control._blocks, control._readBlank);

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
/// [DocxTableCell.insertBlock] does in a cell: a section break goes in, for
/// the template fill, which copies a block of a control beside it.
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

/// Inserts [blocks] in order at [index] of the blocks of [control], as one
/// edit; the rest is as for [insertBlockInControl].
void insertBlocksInControl(
  DocxBlockContentControl control,
  int index,
  List<DocxBlock> blocks,
) => primitives.insertBlocks(
  control._sink,
  control,
  control._blocks,
  index,
  blocks,
);

/// Inserts [blocks] in order at [index] of the blocks of [cell], as one edit;
/// the rest is as for [DocxTableCell.insertBlock].
void insertBlocksInCell(
  DocxTableCell cell,
  int index,
  List<DocxBlock> blocks,
) => primitives.insertBlocks(cell._sink, cell, cell._blocks, index, blocks);

/// Removes the block at [index] of the blocks of [control]. One left with none
/// is written with an empty paragraph ([controlNeedsParagraph]).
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
