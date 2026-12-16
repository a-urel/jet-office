// Reads the table of contents of the owner's `long.docx`, saved by Word for
// Mac (decision 0032): 13 entries of level 1, and compares the headings this
// library finds in `contents_reference.docx` with the list Word made of them.
// VM only: it reads files from disk.
//
// Until the owner puts the reference file among the fixtures, the environment
// variable `JET_OFFICE_CONTENTS_REFERENCE` may name it; without either, its
// tests are skipped.
@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart' show contentsSourceOf;
import 'package:jet_office/src/docx/model/table_of_contents.dart'
    show ContentsSource;
import 'package:jet_office/src/docx/model/table_of_contents_edits.dart';
import 'package:jet_office/src/docx/toc_instruction.dart';
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';
import '../support/content_control_documents.dart' show mainXml;

/// The reference file, or `null` when it is nowhere yet.
File? _referenceFile() {
  for (final String? path in <String?>[
    'test/fixtures/owner/docx/contents_reference.docx',
    Platform.environment['JET_OFFICE_CONTENTS_REFERENCE'],
  ]) {
    if (path != null && path.isNotEmpty && File(path).existsSync()) {
      return File(path);
    }
  }
  return null;
}

/// The contents table's control in the package [bytes], without its ids, the
/// page numbers, the formatting of runs and paragraph marks (`w:rPr`,
/// `w:sdtEndPr`), the runs that hold nothing and the revision ids.
String _controlShape(Uint8List bytes) {
  final String xml = mainXml(bytes);
  return xml
      .substring(xml.indexOf('<w:sdt>'), xml.indexOf('</w:sdt>'))
      .replaceAll(
        RegExp('<w:(rPr|sdtEndPr)>.*?</w:(rPr|sdtEndPr)>(</w:sdtEndPr>)?'),
        '',
      )
      .replaceAll(RegExp('<w:id w:val="[0-9-]+"/>'), '')
      .replaceAll(RegExp(' (w:rsid[A-Za-z]*|w14:[A-Za-z]+)="[^"]*"'), '')
      .replaceAll(' xml:space="preserve"', '')
      .replaceAll(RegExp('<w:t>[0-9]+</w:t>'), '')
      .replaceAll(RegExp('<w:(r|pPr)(/>|></w:(r|pPr)>)'), '');
}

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

  final File? reference = _referenceFile();
  group(
    'contents_reference.docx',
    () {
      DocxDocument open() => DocxDocument.open(reference!.readAsBytesSync());

      test('Word lists six headings, over three levels', () {
        final DocxTableOfContents table = open().body.tablesOfContents.single;
        expect(table.instruction, r'TOC \o "1-3" \h \z \u');
        expect(table.canUpdate, isTrue);
        expect(
          <(int?, String, String?, String?)>[
            for (final DocxContentsEntry e in table.entries)
              (e.level, e.text, e.pageText, e.anchor),
          ],
          <(int?, String, String?, String?)>[
            (1, 'Giriş', '1', '_Toc248340757'),
            (2, 'Amaç', '1', '_Toc248340758'),
            (3, 'Ayrıntı', '1', '_Toc248340759'),
            (1, 'İki satırlı başlık', '1', '_Toc248340760'),
            (2, 'Tablodaki başlık', '1', '_Toc248340761'),
            (2, 'Özel stilli başlık', '1', '_Toc248340762'),
          ],
        );
      });

      test('its headings give Word\'s own list, with Word\'s bookmarks', () {
        final DocxDocument doc = open();
        final ContentsSource source = contentsSourceOf(doc);
        final DocxTableOfContents table = doc.body.tablesOfContents.single;
        final List<DocxContentsEntry> entries = table.entries;
        final List<ContentsHeading> headings = contentsHeadingsIn(
          source,
          parseTocInstruction(table.instruction)!,
          doc.styles,
        );
        expect(
          <(int?, String)>[
            for (final ContentsHeading h in headings) (h.level, h.text),
          ],
          <(int?, String)>[
            for (final DocxContentsEntry e in entries) (e.level, e.text),
          ],
        );
        for (int i = 0; i < headings.length; i++) {
          expect(headings[i].isShownBy(entries[i]), isTrue, reason: '$i');
        }
        // Without being told which names are in use, so the bookmarks are
        // found in the headings themselves.
        final ContentsBookmarks bookmarks = ContentsBookmarks(source);
        expect(headings.map(bookmarks.nameFor), <String?>[
          for (final DocxContentsEntry e in entries) e.anchor,
        ]);
        expect(
          comparePackages(reference!.readAsBytesSync(), doc.save().bytes),
          isEmpty,
        );
      });

      test("the created XML equals the reference file's, less ids, numbers "
          'and the formatting of runs and paragraph marks', () {
        final Uint8List bytes = reference!.readAsBytesSync();
        final DocxDocument doc = DocxDocument.open(bytes);
        final int index = doc.body.blocks.indexWhere(
          (DocxBlock b) => b is DocxBlockContentControl,
        );
        final String title =
            ((doc.body.blocks[index] as DocxBlockContentControl).blocks.first
                    as DocxParagraph)
                .text;
        doc.body
          ..removeBlockAt(index)
          ..insertTableOfContents(index, title: title);
        expect(_controlShape(doc.save().bytes), _controlShape(bytes));
      });

      test("an update leaves Word's own table as it is", () {
        final Uint8List bytes = reference!.readAsBytesSync();
        final DocxDocument doc = DocxDocument.open(bytes);
        final DocxTableOfContents table = doc.body.tablesOfContents.single;
        expect(table.canUpdate, isTrue);
        expect(table.updateEntries(), isFalse);
        expect(comparePackages(bytes, doc.save().bytes), isEmpty);
      });
    },
    skip: reference == null
        ? 'contents_reference.docx is not here; name it in '
              'JET_OFFICE_CONTENTS_REFERENCE'
        : false,
  );
}
