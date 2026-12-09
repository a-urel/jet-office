// Tests replacing the image of a read inline picture (T3, plan P1, Rulings
// 7 to 10): `replacedPicture` gives a picture that shares the read element
// and shows the new image in the fitted box; the save gives the new image a
// media part (shared with one of equal bytes) and one image relationship of
// the part, rewrites the drawing (`writeRewrittenDrawing`) and takes it all
// back afterwards, so undo, a failed transaction and repeated saves leave
// nothing behind; the template's image stays. A replaced picture in a copy
// gets the copy's fresh drawing id. They build documents in memory, so they
// run on the web as well.
import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/common/image.dart' show checkImage;
import 'package:jet_office/src/docx/docx_document.dart'
    show changeLogOf, editsOf;
import 'package:jet_office/src/docx/model/inlines.dart'
    show copyInlines, setRunContent;
import 'package:jet_office/src/docx/model/run_content.dart'
    show fitImageInBox, pictureExtentEmu, replacedPicture;
import 'package:jet_office/src/opc/change_log.dart';
import 'package:jet_office/src/opc/ooxml.dart';
import 'package:test/test.dart';

import '../../../tool/src/docx_serialize.dart' show readTypedProperties;
import '../../../tool/src/part_compare.dart';
import '../../fixtures/m4_fixtures.dart';
import '../../support/read_xlsx.dart';
import '../support/drawings_document.dart';

/// A PNG of 8 by 2 pixels, other bytes than the template's [png4x2].
final Uint8List _png8x2 = pngOfSize(8, 2);

Map<String, Uint8List> _entries(Uint8List bytes) => readXlsxBytes(bytes);

String _text(Map<String, Uint8List> entries, String part) =>
    utf8.decode(entries[part]!);

List<String> _media(Map<String, Uint8List> entries) =>
    entries.keys.where((String k) => k.startsWith('word/media/')).toList()
      ..sort();

/// The image relationships of [rels], each as its id and target.
List<(String, String)> _images(String rels) => <(String, String)>[
  for (final Match m in RegExp(
    r'<Relationship [^>]*Id="([^"]*)"[^>]*Type="'
    '${RegExp.escape(RelType.image)}'
    r'"[^>]*Target="([^"]*)"',
  ).allMatches(rels))
    (m[1]!, m[2]!),
];

/// The value of every [attribute] of every [element] of [xml], in order.
List<String> _values(String xml, String element, String attribute) => <String>[
  for (final Match m in RegExp(
    '<${RegExp.escape(element)}\\b[^>]*?\\s$attribute="([^"]*)"',
  ).allMatches(xml))
    m[1]!,
];

/// The `w:drawing` elements of [xml], in order.
List<String> _drawings(String xml) => <String>[
  for (final Match m in RegExp('<w:drawing>.*?</w:drawing>').allMatches(xml))
    m[0]!,
];

/// The run holding the first picture of [blocks], cells searched too.
DocxRun _runOf(List<DocxBlock> blocks) {
  for (final DocxBlock block in blocks) {
    final List<DocxParagraph> paragraphs = block is DocxTable
        ? <DocxParagraph>[
            for (final DocxTableRow row in block.rows)
              for (final DocxTableCell cell in row.cells)
                ...cell.blocks.whereType<DocxParagraph>(),
          ]
        : <DocxParagraph>[if (block is DocxParagraph) block];
    for (final DocxParagraph p in paragraphs) {
      for (final DocxInline i in p.inlines) {
        if (i is DocxRun && i.content.any((c) => c is DocxPicture)) return i;
      }
    }
  }
  throw StateError('no picture');
}

/// Replaces the picture of [run] with [image], fitted in its box, by a
/// recorded run content edit, as the template fill will; returns it.
DocxPicture _replace(
  DocxRun run,
  OfficeImage image, {
  String? description = 'Logo',
  bool renameFromTag = false,
  bool stretch = false,
}) {
  final DocxPicture read = run.content.whereType<DocxPicture>().first;
  final ({int? cx, int? cy}) box = pictureExtentEmu(read);
  final ({int width, int height}) pixels = checkImage(image);
  final ({int cx, int cy}) fit = fitImageInBox(
    cx: box.cx,
    cy: box.cy,
    pixelWidth: pixels.width,
    pixelHeight: pixels.height,
    stretch: stretch,
  );
  final DocxPicture replaced = replacedPicture(
    read,
    image,
    cx: fit.cx,
    cy: fit.cy,
    description: description,
    renameFromTag: renameFromTag,
  );
  setRunContent(
    run,
    <DocxRunContent>[
      for (final DocxRunContent c in run.content)
        identical(c, read) ? replaced : c,
    ],
    '',
    const <DocxRunContent>[],
  );
  return replaced;
}

void main() {
  group('the model', () {
    test('a replaced picture reads its new image, size and description', () {
      final DocxDocument doc = DocxDocument.open(
        inlinePlaceholderDocument(extentCx: 1000000, extentCy: 1000000),
      );
      final DocxRun run = _runOf(doc.body.blocks);
      final DocxPicture read = run.content.whereType<DocxPicture>().single;
      expect(read.description, '{{logo}}');
      expect(pictureExtentEmu(read), (cx: 1000000, cy: 1000000));
      final OfficeImage image = OfficeImage(_png8x2);
      final DocxPicture replaced = _replace(run, image);
      expect(run.content.last, same(replaced));
      expect(run.text, 'Logo: ');
      expect(replaced.image, same(image));
      expect(replaced.widthPt, 1000000 / 12700);
      expect(replaced.heightPt, 250000 / 12700);
      expect(pictureExtentEmu(replaced), (cx: 1000000, cy: 250000));
      expect(replaced.description, 'Logo');
      expect(replaced.name, 'Picture 2');
      // The read picture is as it was.
      expect(read.image!.bytes, png4x2);
      expect(read.description, '{{logo}}');
    });

    test('a name that held the tag reads Picture <id>', () {
      final DocxDocument doc = DocxDocument.open(
        inlinePlaceholderDocument(descr: null, name: '{{logo}}'),
      );
      final DocxPicture replaced = _replace(
        _runOf(doc.body.blocks),
        OfficeImage(_png8x2),
        description: null,
        renameFromTag: true,
      );
      expect(replaced.name, 'Picture 2');
      expect(replaced.description, isNull);
    });

    test('a box that does not read takes the image size', () {
      final DocxDocument doc = DocxDocument.open(
        inlinePlaceholderDocument(extentCx: 0),
      );
      final DocxRun run = _runOf(doc.body.blocks);
      expect(pictureExtentEmu(run.content.whereType<DocxPicture>().single), (
        cx: 0,
        cy: 1000000,
      ));
      final DocxPicture replaced = _replace(run, OfficeImage(_png8x2));
      expect((replaced.widthPt, replaced.heightPt), (6, 1.5));
    });

    test('a built picture cannot be replaced', () {
      final DocxDocument doc = DocxDocument();
      final DocxPicture built = (doc.body.blocks.first as DocxParagraph)
          .addPicture(OfficeImage(png4x2));
      expect(
        () => replacedPicture(built, OfficeImage(_png8x2), cx: 1, cy: 1),
        throwsArgumentError,
      );
      final DocxDocument read = DocxDocument.open(inlinePlaceholderDocument());
      final DocxPicture picture = _runOf(
        read.body.blocks,
      ).content.whereType<DocxPicture>().single;
      expect(
        () => replacedPicture(picture, OfficeImage(_png8x2), cx: 0, cy: 1),
        throwsRangeError,
      );
    });
  });

  group('the save', () {
    test('save adds the media, a png default and one relationship, and '
        'rewrites the drawing', () {
      final Uint8List input = inlinePlaceholderDocument();
      final DocxDocument doc = DocxDocument.open(input);
      _replace(_runOf(doc.body.blocks), OfficeImage(_png8x2));
      final Map<String, Uint8List> entries = _entries(doc.save().bytes);
      expect(_media(entries), <String>[
        'word/media/image1.png',
        'word/media/image2.png',
      ]);
      expect(entries['word/media/image1.png'], png4x2);
      expect(entries['word/media/image2.png'], _png8x2);
      final List<(String, String)> rels = _images(
        _text(entries, 'word/_rels/document.xml.rels'),
      );
      expect(rels, hasLength(2));
      expect(rels.first, ('rId4', 'media/image1.png'));
      expect(rels.last.$2, 'media/image2.png');
      final String main = _text(entries, 'word/document.xml');
      expect(_values(main, 'a:blip', 'r:embed'), <String>[rels.last.$1]);
      expect(_values(main, 'wp:extent', 'cx'), <String>['2000000']);
      expect(_values(main, 'wp:extent', 'cy'), <String>['500000']);
      expect(_values(main, 'a:ext', 'cy'), <String>['500000']);
      expect(_values(main, 'wp:docPr', 'descr'), <String>['Logo']);
      expect(_values(main, 'pic:cNvPr', 'descr'), <String>['Logo']);
      final String types = _text(entries, '[Content_Types].xml');
      expect(RegExp('Extension="png"').allMatches(types), hasLength(1));
      expect(types, isNot(contains('image2.png')));
    });

    test('everything else is written as read', () {
      final Uint8List input = inlinePlaceholderDocument(
        svgBlip: true,
        crop: true,
      );
      final DocxDocument doc = DocxDocument.open(input);
      _replace(_runOf(doc.body.blocks), OfficeImage(_png8x2));
      final Map<String, Uint8List> entries = _entries(doc.save().bytes);
      final String embed = _images(
        _text(entries, 'word/_rels/document.xml.rels'),
      ).last.$1;
      final String before = _text(_entries(input), 'word/document.xml');
      final String after = _text(entries, 'word/document.xml');
      expect(_drawings(after), hasLength(1));
      // Ruling 8's changes, applied by hand to the template's part.
      final String expected = before
          .replaceAll('r:embed="rId4"', 'r:embed="$embed"')
          .replaceAll('cy="1000000"', 'cy="500000"')
          .replaceAll('descr="{{logo}}"', 'descr="Logo"')
          .replaceAll(
            '<a:ext uri="{96DAC541-7B7A-43D3-8B79-37D633B846F1}">'
                '<asvg:svgBlip r:embed="rId5"/></a:ext>',
            '',
          );
      expect(compareXml('word/document.xml', expected, after), isEmpty);
      expect(compareXml('word/document.xml', before, after), isNotEmpty);
      // The SVG part and its relationship stay, as the template's PNG does.
      expect(entries['word/media/image2.svg'], isNotNull);
      expect(entries.containsKey('word/media/image1.png'), isTrue);
    });

    test('equal bytes share the media part', () {
      final Uint8List input = inlinePlaceholderDocument();
      final DocxDocument doc = DocxDocument.open(input);
      _replace(_runOf(doc.body.blocks), OfficeImage(png4x2));
      final Map<String, Uint8List> entries = _entries(doc.save().bytes);
      expect(_media(entries), <String>['word/media/image1.png']);
      expect(
        compareXml(
          'word/_rels/document.xml.rels',
          _text(_entries(input), 'word/_rels/document.xml.rels'),
          _text(entries, 'word/_rels/document.xml.rels'),
        ),
        isEmpty,
      );
      final String main = _text(entries, 'word/document.xml');
      expect(_values(main, 'a:blip', 'r:embed'), <String>['rId4']);
    });

    test('a JPEG takes .jpeg and its default', () {
      final DocxDocument doc = DocxDocument.open(inlinePlaceholderDocument());
      _replace(_runOf(doc.body.blocks), OfficeImage(jpeg3x5));
      final Map<String, Uint8List> entries = _entries(doc.save().bytes);
      expect(_media(entries), <String>[
        'word/media/image1.png',
        'word/media/image2.jpeg',
      ]);
      expect(
        _text(entries, '[Content_Types].xml'),
        contains('<Default Extension="jpeg" ContentType="image/jpeg"/>'),
      );
      // 3 by 5 pixels in a box of 2,000,000 by 1,000,000 EMU.
      final String main = _text(entries, 'word/document.xml');
      expect(_values(main, 'wp:extent', 'cx'), <String>['600000']);
      expect(_values(main, 'wp:extent', 'cy'), <String>['1000000']);
    });

    test("in a header the header's rels gain the relationship; the main "
        "part's do not", () {
      final Uint8List input = inlinePlaceholderDocument(inHeader: true);
      final DocxDocument doc = DocxDocument.open(input);
      final DocxHeaderFooter header = doc.sections.single.header;
      _replace(_runOf(header.blocks), OfficeImage(_png8x2));
      final Map<String, Uint8List> entries = _entries(doc.save().bytes);
      expect(
        compareXml(
          'word/_rels/document.xml.rels',
          _text(_entries(input), 'word/_rels/document.xml.rels'),
          _text(entries, 'word/_rels/document.xml.rels'),
        ),
        isEmpty,
      );
      final List<(String, String)> rels = _images(
        _text(entries, 'word/_rels/header1.xml.rels'),
      );
      expect(rels.map(((String, String) r) => r.$2), <String>[
        'media/image1.png',
        'media/image2.png',
      ]);
      expect(
        _values(_text(entries, 'word/header1.xml'), 'a:blip', 'r:embed'),
        <String>[rels.last.$1],
      );
      expect(
        compareXml(
          'word/document.xml',
          _text(_entries(input), 'word/document.xml'),
          _text(entries, 'word/document.xml'),
        ),
        isEmpty,
      );
    });

    test('in a cell the drawing is rewritten', () {
      final DocxDocument doc = DocxDocument.open(
        inlinePlaceholderDocument(inCell: true),
      );
      _replace(_runOf(doc.body.blocks), OfficeImage(_png8x2));
      final String main = _text(
        _entries(doc.save().bytes),
        'word/document.xml',
      );
      expect(_values(main, 'wp:extent', 'cy'), <String>['500000']);
      expect(main, contains('<w:tc>'));
    });
  });

  group('undo and saves', () {
    test('undo restores the template picture; save, save gives the same '
        'bytes; save, replace, save, undo, save gives the first file', () {
      final Uint8List input = inlinePlaceholderDocument();
      final DocxDocument doc = DocxDocument.open(input);
      final DocxRun run = _runOf(doc.body.blocks);
      final DocxPicture read = run.content.whereType<DocxPicture>().single;
      final Uint8List first = doc.save().bytes;
      final ChangeSet set = editsOf(doc).transaction(() {
        _replace(run, OfficeImage(_png8x2));
      });
      final Uint8List replaced = doc.save().bytes;
      expect(_media(_entries(replaced)), hasLength(2));
      expect(doc.save().bytes, replaced);
      changeLogOf(doc).revertSet(set);
      expect(run.content.last, same(read));
      final Uint8List undone = doc.save().bytes;
      // The main part is written from the model once edited, so its XML
      // declaration loses the template's line break: equal by comparison.
      expect(comparePackages(first, undone), isEmpty);
      expect(comparePackages(input, undone), isEmpty);
      expect(_media(_entries(undone)), <String>['word/media/image1.png']);
      expect(doc.save().bytes, undone);
      changeLogOf(doc).reapplySet(set);
      expect(doc.save().bytes, replaced);
    });

    test('a transaction that throws after a replace leaves no media, type or '
        'relationship', () {
      final Uint8List input = inlinePlaceholderDocument();
      final DocxDocument doc = DocxDocument.open(input);
      final DocxRun run = _runOf(doc.body.blocks);
      expect(
        () => editsOf(doc).transaction(() {
          _replace(run, OfficeImage(jpeg3x5));
          throw StateError('stop');
        }),
        throwsStateError,
      );
      expect(run.content.last, isA<DocxPicture>());
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });
  });

  test('a replaced picture in a copy gets a fresh docPr id, cNvPr equal', () {
    final DocxDocument doc = DocxDocument.open(
      inlinePlaceholderDocument(descr: null, name: '{{logo}}'),
    );
    final DocxParagraph p = doc.body.blocks.first as DocxParagraph;
    final List<DocxInline> source = List<DocxInline>.of(p.inlines);
    for (int i = 0; i < 2; i++) {
      for (final DocxInline copy in copyInlines(source, maxDepth: 256).items) {
        p.insertInline(p.inlines.length, copy);
      }
    }
    final List<DocxRun> runs = p.inlines.cast<DocxRun>();
    expect(runs, hasLength(3));
    _replace(runs[1], OfficeImage(_png8x2), renameFromTag: true);
    _replace(runs[2], OfficeImage(jpeg3x5), renameFromTag: true);
    final Map<String, Uint8List> entries = _entries(doc.save().bytes);
    final String main = _text(entries, 'word/document.xml');
    final List<String> ids = _values(main, 'wp:docPr', 'id');
    expect(ids, hasLength(3));
    expect(ids.first, '2');
    expect(ids.toSet(), hasLength(3));
    expect(_values(main, 'pic:cNvPr', 'id'), ids);
    expect(_values(main, 'wp:docPr', 'name'), <String>[
      '{{logo}}',
      'Picture 2',
      'Picture 2',
    ]);
    expect(_values(main, 'pic:cNvPr', 'name'), <String>[
      '{{logo}}',
      'Picture 2',
      'Picture 2',
    ]);
    final List<String> embeds = _values(main, 'a:blip', 'r:embed');
    expect(embeds.first, 'rId4');
    expect(embeds.toSet(), hasLength(3));
    expect(_media(entries), <String>[
      'word/media/image1.png',
      'word/media/image2.png',
      'word/media/image3.jpeg',
    ]);
  });

  test('the saved file reads back typed', () {
    final DocxDocument doc = DocxDocument.open(
      inlinePlaceholderDocument(svgBlip: true, crop: true),
    );
    _replace(_runOf(doc.body.blocks), OfficeImage(_png8x2));
    final DocxDocument back = DocxDocument.open(doc.save().bytes);
    final DocxPicture picture = _runOf(
      back.body.blocks,
    ).content.whereType<DocxPicture>().single;
    expect(picture.image!.bytes, _png8x2);
    expect(picture.widthPt, 2000000 / 12700);
    expect(picture.heightPt, 500000 / 12700);
    expect(picture.description, 'Logo');
    expect(picture.name, 'Picture 2');
    expect(() => readTypedProperties(back), returnsNormally);
  });
}
