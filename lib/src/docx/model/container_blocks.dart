/// The blocks of whatever holds blocks, by one set of functions: a story, a
/// table cell and a content control each have edits of their own.
///
/// Not ported from Quds; written for jet_office.
library;

import '../docx_document.dart' show DocxStory, insertBlocksInStory;
import 'blocks.dart';

/// The blocks of [container], a story, a table cell or a content control.
List<DocxBlock> containerBlocks(Object container) => switch (container) {
  final DocxStory story => story.blocks,
  final DocxTableCell cell => cell.blocks,
  final DocxBlockContentControl control => control.blocks,
  _ => throw ArgumentError.value(container, 'container', 'holds no blocks'),
};

/// Inserts [block] at [index] of [container], a story, a table cell or a
/// content control.
void insertContainerBlock(Object container, int index, DocxBlock block) {
  switch (container) {
    case final DocxStory story:
      story.insertBlock(index, block);
    case final DocxTableCell cell:
      cell.insertBlock(index, block);
    case final DocxBlockContentControl control:
      insertBlockInControl(control, index, block);
    default:
      throw ArgumentError.value(container, 'container', 'holds no blocks');
  }
}

/// Inserts [blocks] in order at [index] of [container], a story, a table cell
/// or a content control, as one edit.
void insertContainerBlocks(
  Object container,
  int index,
  List<DocxBlock> blocks,
) {
  switch (container) {
    case final DocxStory story:
      insertBlocksInStory(story, index, blocks);
    case final DocxTableCell cell:
      insertBlocksInCell(cell, index, blocks);
    case final DocxBlockContentControl control:
      insertBlocksInControl(control, index, blocks);
    default:
      throw ArgumentError.value(container, 'container', 'holds no blocks');
  }
}

/// Removes the block at [index] of [container], a story, a table cell or a
/// content control.
void removeContainerBlockAt(Object container, int index) {
  switch (container) {
    case final DocxStory story:
      story.removeBlockAt(index);
    case final DocxTableCell cell:
      cell.removeBlockAt(index);
    case final DocxBlockContentControl control:
      removeBlockInControl(control, index);
    default:
      throw ArgumentError.value(container, 'container', 'holds no blocks');
  }
}
