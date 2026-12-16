// Tests tool/write_d8_check.dart: the probe files of D8, which ask Word for
// Mac in six ways to update a table of contents, the document Word puts its
// own table in, and the files of D8's Word check. It writes files, so it runs
// on the VM only.
@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../../tool/src/part_compare.dart';
import '../../tool/write_d8_check.dart';
import '../support/read_xlsx.dart';

const String _document = 'word/document.xml';
const String _settings = 'word/settings.xml';
const String _dirty = ' w:dirty="true"';
const String _lock = ' w:fldLock="true"';
const String _update = '<w:updateFields w:val="true"/>';

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('d8_check'));
  tearDown(() => temp.deleteSync(recursive: true));

  /// The parts of the probe files, in order, each part's text by its name.
  List<Map<String, String>> parts() => <Map<String, String>>[
    for (final String path in writeD8Probe('${temp.path}/probe'))
      readXlsx(File(path).readAsBytesSync()),
  ];

  test('writes the six files and prints each', () {
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    final int code = runD8Check(
      <String>['--probe', '${temp.path}/probe'],
      out: out,
      err: err,
    );
    expect(code, 0, reason: '$err');
    expect(out.toString().trim().split('\n'), <String>[
      for (int i = 1; i <= 6; i++) '${temp.path}/probe/deneme_$i.docx',
    ]);
    for (int i = 1; i <= 6; i++) {
      expect(File('${temp.path}/probe/deneme_$i.docx').existsSync(), isTrue);
    }
  });

  test('1 asks nothing, 2 sets updateFields, 3 marks the table dirty, 4 does '
      'both, 5 marks each PAGEREF dirty, 6 locks the table and sets '
      'updateFields', () {
    const String toc = '<w:instrText xml:space="preserve"> TOC ';
    const String page = '<w:instrText xml:space="preserve"> PAGEREF ';
    final List<Map<String, String>> files = parts();
    int begins(Map<String, String> f, String mark, String instruction) =>
        '<w:fldChar w:fldCharType="begin"$mark/></w:r><w:r>$instruction'
            .allMatches(f[_document]!)
            .length;
    expect(
      <(bool, int, int, int)>[
        for (final f in files)
          (
            f[_settings]!.contains(_update),
            begins(f, _dirty, toc),
            begins(f, _dirty, page),
            begins(f, _lock, toc),
          ),
      ],
      <(bool, int, int, int)>[
        (false, 0, 0, 0),
        (true, 0, 0, 0),
        (false, 1, 0, 0),
        (true, 1, 0, 0),
        (false, 0, 3, 0),
        (true, 0, 0, 1),
      ],
    );
    // No mark stands anywhere else.
    expect(
      <int>[
        for (final f in files)
          _dirty.allMatches(f[_document]!).length +
              _lock.allMatches(f[_document]!).length,
      ],
      <int>[0, 0, 1, 1, 3, 1],
    );
  });

  test('the files differ in nothing but the flags and the first line', () {
    final List<Map<String, String>> files = parts();
    for (int i = 1; i < files.length; i++) {
      final Map<String, String> plain = <String, String>{
        ...files[i],
        _settings: files[i][_settings]!.replaceAll(_update, ''),
        _document: files[i][_document]!
            .replaceAll(_dirty, '')
            .replaceAll(_lock, '')
            .replaceFirst('>Deneme ${i + 1}<', '>Deneme 1<'),
      };
      expect(plain, files[0]);
    }
  });

  test('each says which one it is in its first line, and its contents table '
      'has the headings without a page number or a list number', () {
    final List<String> paths = writeD8Probe('${temp.path}/probe');
    for (int i = 0; i < 6; i++) {
      final DocxDocument doc = DocxDocument.open(
        File(paths[i]).readAsBytesSync(),
      );
      final List<DocxParagraph> paragraphs = doc.body.blocks
          .cast<DocxParagraph>()
          .toList();
      expect(
        <String>[for (final DocxParagraph p in paragraphs) p.text],
        <String>[
          'Deneme ${i + 1}',
          'Birinci başlık\t',
          'İkinci başlık\t',
          'Üçüncü başlık\t',
          '',
          'Birinci başlık',
          'İkinci başlık',
          'Üçüncü başlık',
        ],
      );
      expect(doc.warnings, isEmpty);
      // Each heading starts a page of its own, so the numbers are 2, 3, 4.
      expect(
        <bool?>[
          for (final DocxParagraph p in paragraphs.skip(5))
            p.properties.pageBreakBefore,
        ],
        <bool>[true, true, true],
      );
    }
  });

  test('every entry links to a bookmark its heading has', () {
    final String xml = parts().first[_document]!;
    final List<String> anchors = <String>[
      for (final RegExpMatch m in RegExp('w:anchor="([^"]*)"').allMatches(xml))
        m.group(1)!,
    ];
    expect(anchors, hasLength(3));
    for (final String anchor in anchors) {
      expect(xml, contains('w:name="$anchor"'));
      expect(xml, contains(' PAGEREF $anchor \\h '));
    }
  });

  test('the start document has every kind of heading asked about and no '
      'contents table or style of one', () {
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    final int code = runD8Check(
      <String>['--start', '${temp.path}/start'],
      out: out,
      err: err,
    );
    expect(code, 0, reason: '$err');
    final String path = '${temp.path}/start/contents_start.docx';
    expect(out.toString().trim(), path);

    final DocxDocument doc = DocxDocument.open(File(path).readAsBytesSync());
    expect(doc.body.tablesOfContents, isEmpty);
    (String, String?) line(DocxBlock b) => switch (b) {
      DocxParagraph() => (b.text, b.style),
      DocxTable() => line(b.rows.single.cells.single.blocks.single),
      _ => throw StateError('$b'),
    };
    expect(
      <(String, String?)>[for (final DocxBlock b in doc.body.blocks) line(b)],
      <(String, String?)>[
        ('', null),
        ('Giriş', 'Heading1'),
        ('Amaç', 'Heading2'),
        ('Ayrıntı', 'Heading3'),
        ('İki satırlı\nbaşlık', 'Heading1'),
        ('', 'Heading1'),
        ('Tablodaki başlık', 'Heading2'),
        ('Özel stilli başlık', 'OzelBaslik'),
        ('Son', null),
      ],
    );
    // The custom style has its level from its base alone.
    final DocxStyle custom = doc.styles.byId('OzelBaslik')!;
    expect(custom.basedOn, 'Heading2');
    expect(custom.paragraphProperties.outlineLevel, isNull);
    for (final DocxBuiltInStyle style in DocxBuiltInStyle.values) {
      if (style.name.toLowerCase().startsWith('toc')) {
        expect(doc.styles.idOf(style), isNull, reason: style.name);
      }
    }
  });

  group('the Word check', () {
    /// The owner files the check would find: `long.docx`, and in the place of
    /// the reference file the start document with a table the library made.
    String owner() {
      final String dir = '${temp.path}/owner';
      Directory(dir).createSync();
      File('test/fixtures/owner/docx/long.docx').copySync('$dir/long.docx');
      final DocxDocument doc = DocxDocument.open(
        File(writeD8Start(dir)).readAsBytesSync(),
      )..body.insertTableOfContents(0, title: 'İçindekiler Tablosu');
      File('$dir/contents_reference.docx').writeAsBytesSync(doc.save().bytes);
      return dir;
    }

    List<String> entries(DocxDocument doc) => <String>[
      for (final DocxContentsEntry e
          in doc.body.tablesOfContents.single.entries)
        '${e.text}|${e.pageText ?? ''}',
    ];

    test('writes the fixtures and the owner files saved and updated', () {
      final String dir = owner();
      final StringBuffer out = StringBuffer();
      final StringBuffer err = StringBuffer();
      final int code = runD8Check(
        <String>['${temp.path}/d8'],
        out: out,
        err: err,
        ownerDir: dir,
      );
      expect(code, 0, reason: '$err');
      final List<String> paths = out.toString().trim().split('\n');
      expect(paths, <String>[
        for (final String name in <String>[
          'd8_contents',
          'd8_contents_word',
          'd8_template',
          'd8_template_filled',
          'owner/contents_reference',
          'owner/contents_reference_updated',
          'owner/long',
          'owner/long_updated',
        ])
          '${temp.path}/d8/$name.docx',
      ]);
      for (final String name in contentsFiles) {
        final Uint8List before = File('$dir/$name').readAsBytesSync();
        expect(
          comparePackages(
            before,
            File('${temp.path}/d8/owner/$name').readAsBytesSync(),
          ),
          isEmpty,
        );
        final List<String> old = entries(DocxDocument.open(before));
        final DocxDocument updated = DocxDocument.open(
          File(
            '${temp.path}/d8/owner/${name.replaceFirst('.', '_updated.')}',
          ).readAsBytesSync(),
        );
        expect(updated.updateFieldsOnOpen, isTrue);
        // The page numbers are dropped, as only Word knows them.
        expect(entries(updated), <String>[
          '${old.first.split('|').first}$renamedSuffix|',
          for (final String e in old.skip(1)) '${e.split('|').first}|',
          '$addedHeading|',
        ]);
      }
    });

    test('names the owner files that are not there', () {
      final StringBuffer out = StringBuffer();
      final int code = runD8Check(
        <String>['${temp.path}/d8'],
        out: out,
        err: StringBuffer(),
        ownerDir: '${temp.path}/none',
      );
      expect(code, 0);
      expect(out.toString().trim().split('\n').skip(4), <String>[
        for (final String name in contentsFiles)
          'no owner contents file: ${temp.path}/none/$name is not there',
      ]);
    });
  });

  test('exit code 2 on unusable arguments', () {
    for (final List<String> args in <List<String>>[
      <String>[],
      <String>['--probe'],
      <String>['--start'],
      <String>['out', '--probe'],
      <String>['out', 'other'],
      <String>['--probe', 'a', 'b'],
    ]) {
      final StringBuffer err = StringBuffer();
      expect(runD8Check(args, out: StringBuffer(), err: err), 2);
      expect(err.toString(), contains('usage'));
    }
  });

  test('exit code 1 when the files cannot be written', () {
    final File file = File('${temp.path}/file')..writeAsStringSync('x');
    final StringBuffer err = StringBuffer();
    expect(
      runD8Check(<String>['--probe', file.path], out: StringBuffer(), err: err),
      1,
    );
    expect(err.toString(), contains('write_d8_check failed'));
  });
}
