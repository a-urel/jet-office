// Tests tool/write_d8_check.dart: the probe files of D8, which ask Word for
// Mac in four ways to update a table of contents. It writes files, so it runs
// on the VM only.
@TestOn('vm')
library;

import 'dart:io';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../../tool/write_d8_check.dart';
import '../support/read_xlsx.dart';

const String _document = 'word/document.xml';
const String _settings = 'word/settings.xml';
const String _dirty = ' w:dirty="true"';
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

  test('writes the four files and prints each', () {
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    final int code = runD8Check(
      <String>['--probe', '${temp.path}/probe'],
      out: out,
      err: err,
    );
    expect(code, 0, reason: '$err');
    expect(out.toString().trim().split('\n'), <String>[
      for (int i = 1; i <= 4; i++) '${temp.path}/probe/deneme_$i.docx',
    ]);
    for (int i = 1; i <= 4; i++) {
      expect(File('${temp.path}/probe/deneme_$i.docx').existsSync(), isTrue);
    }
  });

  test('1 asks nothing, 2 sets updateFields, 3 marks the field dirty, '
      '4 does both', () {
    final List<Map<String, String>> files = parts();
    expect(
      <bool>[for (final f in files) f[_settings]!.contains(_update)],
      <bool>[false, true, false, true],
    );
    expect(
      <int>[for (final f in files) _dirty.allMatches(f[_document]!).length],
      <int>[0, 0, 1, 1],
    );
    // The mark that carries it is the contents table's begin.
    expect(
      files[2][_document],
      contains(
        '<w:fldChar w:fldCharType="begin"$_dirty/></w:r>'
        '<w:r><w:instrText xml:space="preserve"> TOC ',
      ),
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
            .replaceFirst('>Deneme ${i + 1}<', '>Deneme 1<'),
      };
      expect(plain, files[0]);
    }
  });

  test('each says which one it is in its first line, and its contents table '
      'has the headings without a page number or a list number', () {
    final List<String> paths = writeD8Probe('${temp.path}/probe');
    for (int i = 0; i < 4; i++) {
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

  test('exit code 2 on unusable arguments', () {
    for (final List<String> args in <List<String>>[
      <String>[],
      <String>['--probe'],
      <String>['out'],
      <String>['out', '--probe'],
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
