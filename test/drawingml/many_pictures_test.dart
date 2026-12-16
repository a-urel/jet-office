// Adding many pictures: what each one costs, and that the parts, names and
// relationships it gets are those a walk over everything gives.
//
// No test may fail on time, so the cost is the number of entries visited
// (`lib/src/opc/visit_count.dart`): twice the pictures may visit twice the
// entries, not four times. The rest pins behaviour. Random parts and images
// go in and out of a package beside a plain model of them, and random edits
// of a workbook and a document, undone and redone, are saved and their parts
// digested; the digests were taken before the walks were replaced.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart'
    as docx
    show changeLogOf;
import 'package:jet_office/src/drawingml/media.dart';
import 'package:jet_office/src/opc/change_log.dart';
import 'package:jet_office/src/opc/ooxml.dart';
import 'package:jet_office/src/opc/package.dart';
import 'package:jet_office/src/opc/visit_count.dart' as count;
import 'package:jet_office/src/xlsx/model/xlsx_workbook.dart'
    as xlsx
    show changeLogOf;
import 'package:test/test.dart';

import '../docx/support/docx_builder.dart';
import '../fixtures/fixtures.dart';
import '../fixtures/m4_fixtures.dart';
import '../support/read_xlsx.dart';

/// An image of its own for each [i].
OfficeImage _image(int i) =>
    OfficeImage(Uint8List.fromList(<int>[...png4x2, i & 255, i >> 8 & 255]));

/// The entries visited while [body] runs.
int _visits(void Function() body) {
  count.visits = 0;
  body();
  return count.visits;
}

/// A digest of the names and bytes of the parts of each file added, the same
/// on the VM and on the web (the files themselves are deflated differently).
final class _Digest {
  int _a = 7;
  int _b = 11;

  void _add(List<int> bytes) {
    for (final int byte in bytes) {
      _a = (_a * 31 + byte) % 1000003;
      _b = (_b * 37 + byte) % 999983;
    }
  }

  void add(Uint8List file) {
    readXlsxBytes(file).forEach((String name, Uint8List bytes) {
      _add(utf8.encode(name));
      _add(bytes);
    });
  }

  @override
  String toString() => '$_a/$_b';
}

/// Random edits in a change log, with the sets to undo and redo.
final class _Editor {
  _Editor(this.log, this.random);

  final ChangeLog log;
  final Random random;
  final List<ChangeSet> _done = <ChangeSet>[];
  final List<ChangeSet> _undone = <ChangeSet>[];

  void step(void Function() edit) {
    final int roll = random.nextInt(10);
    if (roll < 3 && _done.isNotEmpty) {
      final ChangeSet set = _done.removeLast();
      log.undo(set);
      _undone.add(set);
    } else if (roll < 5 && _undone.isNotEmpty) {
      final ChangeSet set = _undone.removeLast();
      log.redo(set);
      _done.add(set);
    } else {
      _done.add(log.transaction(edit, keep: true));
      _undone.clear();
    }
  }
}

/// A document whose main part has image relationships that name no part, one
/// of them percent-encoded, beside one to `word/media/image3.png`.
Uint8List _awkwardDocument() => buildDocx(
  document:
      '<w:document xmlns:w="${Ns.w}" xmlns:r="${Ns.rel}"><w:body><w:p/>'
      '</w:body></w:document>',
  extra: <String, List<int>>{
    '[Content_Types].xml': utf8.encode(
      '<Types xmlns="$contentTypesNs">'
      '<Default Extension="rels" ContentType="${ContentType.relationships}"/>'
      '<Default Extension="png" ContentType="image/png"/>'
      '<Override PartName="/word/document.xml" '
      'ContentType="${ContentType.wmlDocument}"/></Types>',
    ),
    'word/_rels/document.xml.rels': utf8.encode(
      '<Relationships xmlns="$packageRelsNs">'
      '<Relationship Id="rId1" Type="${RelType.image}" '
      'Target="media/image3.png"/>'
      '<Relationship Id="rId2" Type="${RelType.image}" '
      'Target="media/image%34.png"/>'
      '<Relationship Id="rId3" Type="${RelType.image}" '
      'Target="media/image6.png"/>'
      '<Relationship Id="rId5" Type="${RelType.image}" '
      'Target="media/IMAGE3.png"/>'
      '</Relationships>',
    ),
    'word/media/image3.png': _image(0).bytes,
  },
);

void main() {
  group('twice the pictures visit at most about twice the entries', () {
    int added(int n) {
      final XlsxSheet sheet = XlsxWorkbook().addSheet('S');
      return _visits(() {
        for (int i = 0; i < n; i++) {
          sheet.addPicture(
            XlsxPicture(_image(i), XlsxOneCellAnchor(XlsxAnchorPoint(i, 0))),
          );
        }
      });
    }

    int saved(int n) {
      final DocxDocument doc = DocxDocument();
      for (int i = 0; i < n; i++) {
        doc.body.addParagraph().addPicture(_image(i));
      }
      return _visits(doc.save);
    }

    // `rId1` is held back, as by a name in the file that names nothing, so
    // every search starts at a free number it may not take.
    int related(int n) {
      final OpcPackage package = OpcPackage.empty();
      return _visits(() {
        for (int i = 0; i < n; i++) {
          package.addRelationship(
            '',
            type: 't',
            target: 'x$i',
            reservedIds: const <String>{'rId1'},
          );
        }
      });
    }

    for (final (String name, int Function(int) run)
        in <(String, int Function(int))>[
          ('added to a sheet', added),
          ('saved in a document', saved),
          ('related past an id held back', related),
        ]) {
      test(name, () {
        final int once = run(150);
        final int twice = run(300);
        expect(twice, lessThan(once * 2.5), reason: '$once, then $twice');
        expect(twice, lessThan(300 * 20));
      });
    }
  });

  test('random parts and images are found as a walk finds them', () {
    for (int seed = 1; seed <= 20; seed++) {
      final Random random = Random(seed);
      final OpcPackage package = OpcPackage.empty();
      final DrawingMediaIndex index = DrawingMediaIndex(package);
      // What the index holds, in the order it was told.
      final Map<String, OfficeImage> held = <String, OfficeImage>{};
      final List<(DetachedPart, OfficeImage)> out =
          <(DetachedPart, OfficeImage)>[];
      for (int step = 0; step < 120; step++) {
        final int roll = random.nextInt(10);
        if (roll < 5) {
          final String folder = <String>[
            'word/media/',
            'xl/media/',
            'XL/Media/sub/',
            'word/',
          ][random.nextInt(4)];
          final String name = package.addPart(
            '$folder${random.nextBool() ? 'image' : 'p.1.x'}'
                '${random.nextInt(40)}.${random.nextBool() ? 'png' : 'jpeg'}',
            'image/png',
            DrawingMediaContent(png4x2),
          );
          // Now and then bytes, or the very list, another part holds.
          final OfficeImage image = held.isNotEmpty && random.nextInt(4) == 0
              ? held.values.elementAt(random.nextInt(held.length))
              : _image(random.nextInt(60));
          index.add(name, image);
          held[name.substring(1).toLowerCase()] = image;
        } else if (roll < 8 && held.isNotEmpty) {
          final String key = held.keys.elementAt(random.nextInt(held.length));
          out.add((package.detachPart(key), held.remove(key)!));
          index.forget(key);
        } else if (out.isNotEmpty) {
          final (DetachedPart part, OfficeImage image) = out.removeAt(
            random.nextInt(out.length),
          );
          if (package.hasPart(part.name)) continue;
          package.restorePart(part);
          index.add(part.name, image);
          held[part.name.substring(1).toLowerCase()] = image;
        }

        final List<String> names = package.partNames.toList();
        int highest = 0;
        for (final String name in names) {
          if (!RegExp(
            '^/(xl|word)/media/',
            caseSensitive: false,
          ).hasMatch(name)) {
            continue;
          }
          final int number = int.parse(
            RegExp(r'(\d+)\.[^/.]*$').firstMatch(name)![1]!,
          );
          highest = max(highest, number);
        }
        expect(index.nextNumber(), highest + 1, reason: 'seed $seed');

        for (final String name in <String>[
          '/word',
          '/word/media',
          '/word/media/_',
          '/XL/media/sub',
          '/xl/media/sub/x/y',
          if (names.isNotEmpty) ...<String>[
            names[random.nextInt(names.length)],
            '${names[random.nextInt(names.length)]}/below',
            '${names[random.nextInt(names.length)]}x',
          ],
        ]) {
          final String key = name.toLowerCase();
          expect(
            package.isNewPartName(name),
            names.every((String other) {
              final String o = other.toLowerCase();
              return o != key &&
                  !o.startsWith('$key/') &&
                  !key.startsWith('$o/');
            }),
            reason: 'seed $seed, $name',
          );
        }

        // The very list first, in the order held, else equal bytes.
        if (held.isEmpty) continue;
        final OfficeImage wanted = held.values.elementAt(
          random.nextInt(held.length),
        );
        final String first = held.entries
            .firstWhere(
              (MapEntry<String, OfficeImage> e) =>
                  identical(e.value.bytes, wanted.bytes),
            )
            .key;
        expect(index.partFor(wanted)?.toLowerCase(), first);
        final String? equal = index.partFor(
          OfficeImage(Uint8List.fromList(wanted.bytes)),
        );
        if (equal == null) {
          // The first lookup by bytes reads the folders of media only.
          expect(first, isNot(matches('^(xl|word)/media/')));
        } else {
          expect(held[equal.toLowerCase()], wanted);
        }
      }
    }
  });

  test('a part name of many folders costs no more than its length', () {
    // The names of the folders of these eight would take eight gigabytes.
    final OpcPackage package = OpcPackage.empty();
    for (int i = 0; i < 8; i++) {
      package.addPart(
        '/$i${'/a' * 32000}',
        'image/png',
        DrawingMediaContent(png4x2),
      );
    }
    expect(package.isNewPartName('/word/media/image1.png'), isTrue);
    expect(package.isNewPartName('/0/a/a'), isFalse);
    expect(package.isNewPartName('/0${'/a' * 31999}'), isFalse);
    expect(package.isNewPartName('/0${'/a' * 32001}'), isFalse);
    expect(package.isNewPartName('/8${'/a' * 32000}'), isTrue);
  });

  test('a media folder is told by the case folding of a pattern', () {
    final OpcPackage package = OpcPackage.empty();
    for (final String name in <String>[
      '/xl/med\u0130a/image7.png',
      '/XL/Media/image2.png',
    ]) {
      package.addPart(name, 'image/png', DrawingMediaContent(png4x2));
    }
    expect(DrawingMediaIndex(package).nextNumber(), 3);
  });

  test('a part given another image is no more found by its old one', () {
    final OpcPackage package = OpcPackage.empty();
    final DrawingMediaIndex index = DrawingMediaIndex(package);
    final String name = package.addPart(
      '/word/media/image1.png',
      'image/png',
      DrawingMediaContent(_image(1).bytes),
    );
    final OfficeImage first = _image(1);
    final OfficeImage second = _image(2);
    index
      ..add(name, first)
      ..add(name, second);
    expect(index.partFor(first), isNull);
    expect(index.partFor(second), 'word/media/image1.png');
  });

  test('a relationship gets the lowest free id after others went', () {
    final Random random = Random(5);
    final OpcPackage package = OpcPackage.empty();
    final Set<String> used = <String>{};
    for (int step = 0; step < 400; step++) {
      if (used.isNotEmpty && random.nextInt(3) == 0) {
        final String id = used.elementAt(random.nextInt(used.length));
        package.removeRelationship('', id);
        used.remove(id);
        continue;
      }
      final Set<String> reserved = <String>{
        for (int i = 0; i < 3; i++) 'rId${random.nextInt(60)}',
      };
      int n = 1;
      while (used.contains('rId$n') || reserved.contains('rId$n')) {
        n++;
      }
      final RelationshipsMark mark = package.markRelationships('');
      final String id = package.addRelationship(
        '',
        type: 't',
        target: 'x$step',
        reservedIds: reserved,
      );
      expect(id, 'rId$n');
      if (random.nextInt(4) == 0) {
        package.restoreRelationships(mark);
      } else {
        used.add(id);
      }
    }
  });

  group('random edits save the parts they saved before', () {
    test('of a workbook', () {
      final _Digest digest = _Digest();
      for (int seed = 1; seed <= 6; seed++) {
        final Random random = Random(seed);
        final XlsxWorkbook book = XlsxWorkbook.open(
          allFixtures()
              .firstWhere((Fixture f) => f.name == 'm4_images')
              .build(),
        );
        final _Editor editor = _Editor(xlsx.changeLogOf(book), random);
        for (int step = 1; step <= 60; step++) {
          editor.step(() {
            final XlsxSheet sheet =
                book.sheets[random.nextInt(book.sheets.length)];
            final int pictures = sheet.pictures.length;
            final int roll = random.nextInt(10);
            final XlsxAnchor anchor = XlsxOneCellAnchor(
              XlsxAnchorPoint(random.nextInt(20), random.nextInt(5)),
              width: 8,
              height: 4,
            );
            if (pictures > 0 && roll < 3) {
              sheet.removePictureAt(random.nextInt(pictures));
            } else if (pictures > 0 && roll < 4) {
              sheet.movePictureAt(random.nextInt(pictures), anchor);
            } else if (roll < 5) {
              sheet.insertRows(1, 1);
            } else {
              sheet.addPicture(XlsxPicture(_image(random.nextInt(12)), anchor));
            }
          });
          if (step % 5 == 0) digest.add(book.save().bytes);
        }
      }
      expect('$digest', '754627/406773');
    });

    test('of a document with dangling relationships', () {
      final _Digest digest = _Digest();
      for (int seed = 1; seed <= 6; seed++) {
        final Random random = Random(seed);
        final DocxDocument doc = DocxDocument.open(_awkwardDocument());
        final _Editor editor = _Editor(docx.changeLogOf(doc), random);
        for (int step = 1; step <= 40; step++) {
          editor.step(() {
            final OfficeImage image = _image(random.nextInt(12));
            final int blocks = doc.body.blocks.length;
            switch (random.nextInt(5)) {
              case 0 when blocks > 1:
                doc.body.removeBlockAt(random.nextInt(blocks));
              case 1:
                doc.sections.first.footer.addParagraph().addPicture(image);
              case 2:
                doc.body.addParagraph().addHyperlink(
                  'x',
                  url: 'https://example.com/$step',
                );
              default:
                doc.body.addParagraph().addPicture(image);
            }
          });
          if (step % 5 == 0) digest.add(doc.save().bytes);
        }
      }
      expect('$digest', '484208/81433');
    });
  });
}
