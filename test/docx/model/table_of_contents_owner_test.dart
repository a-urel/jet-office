// Reads the table of contents of the owner's `long.docx`, saved by Word for
// Mac (decision 0032): 13 entries of level 1. VM only: it reads a file from
// disk.
@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';

void main() {
  final Uint8List input = File(
    'test/fixtures/owner/docx/long.docx',
  ).readAsBytesSync();

  test('long.docx has 13 entries of level 1', () {
    final DocxTableOfContents table = DocxDocument.open(
      input,
    ).body.tablesOfContents.single;
    expect(table.instruction, r' TOC \o "1-1" \h \* MERGEFORMAT ');
    expect(table.canUpdate, isTrue);
    final List<DocxContentsEntry> entries = table.entries;
    expect(entries, hasLength(13));
    expect(entries.map((DocxContentsEntry e) => e.level).toSet(), <int>{1});
    expect(
      (entries.first.text, entries.first.pageText, entries.first.anchor),
      ('1. Genel Bakış', '4', '_Toc244618910'),
    );
    expect(
      (entries.last.pageText, entries.last.anchor),
      ('16', '_Toc244618922'),
    );
  });

  test('blocks and text of long.docx are unchanged, and so is the file', () {
    final DocxDocument doc = DocxDocument.open(input);
    final List<DocxBlock> blocks = doc.body.blocks.toList();
    List<String> texts() => <String>[
      for (final DocxBlock b in doc.body.blocks)
        if (b is DocxParagraph) b.text,
    ];
    final List<String> before = texts();
    final DocxTableOfContents table = doc.body.tablesOfContents.single;
    expect(table.canUpdate, isTrue);
    expect(table.entries, isNotEmpty);
    expect(doc.body.blocks, blocks);
    expect(texts(), before);
    expect(comparePackages(input, doc.save().bytes), isEmpty);
  });
}
