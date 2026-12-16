// Tests tool/write_d7_check.dart: the files of the owner's D7 Word check.
// It writes files and reads the owner's folder, so it runs on the VM only.
@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../../tool/src/part_compare.dart';
import '../../tool/write_d7_check.dart';

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('d7_check'));
  tearDown(() => temp.deleteSync(recursive: true));

  DocxDocument open(String path) =>
      DocxDocument.open(File(path).readAsBytesSync());

  DocxContentControl control(DocxDocument doc, String title) => doc
      .body
      .contentControls
      .singleWhere((DocxContentControl c) => c.title == title);

  test('writes the six files without an owner folder, and says so', () {
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    final int code = runD7Check(
      <String>['${temp.path}/d7'],
      out: out,
      err: err,
      ownerDir: '${temp.path}/none',
    );
    expect(code, 0, reason: '$err');
    expect(
      <String>[
        for (final String p in out.toString().trim().split('\n').take(6))
          p.split('/d7/').last,
      ],
      <String>[
        'd7_controls.docx',
        'd7_built.docx',
        'd7_template.docx',
        'd7_template_filled.docx',
        'd7_symbol.docx',
        'd7_symbol_edited.docx',
      ],
    );
    expect(out.toString(), contains('no owner content control reference'));
    expect(Directory('${temp.path}/d7/reference').existsSync(), isFalse);
    expect(
      control(open('${temp.path}/d7/d7_symbol.docx'), 'Simgeli kutu').isChecked,
      isFalse,
    );
    expect(
      control(
        open('${temp.path}/d7/d7_symbol_edited.docx'),
        'Simgeli kutu',
      ).isChecked,
      isTrue,
    );
  });

  test("with the owner's folder: the reference round trip, its edits and "
      'two controls added to every other file', () {
    final Directory owner = Directory('test/fixtures/owner/docx');
    if (!File('${owner.path}/$referenceFile').existsSync()) {
      markTestSkipped('no owner content control reference');
      return;
    }
    final List<String> written = writeD7Check(
      '${temp.path}/d7',
      ownerDir: owner.path,
    );
    final Uint8List input = File(
      '${owner.path}/$referenceFile',
    ).readAsBytesSync();
    final String roundTrip = written.singleWhere(
      (String p) => p.endsWith('reference/$referenceFile'),
    );
    expect(comparePackages(input, File(roundTrip).readAsBytesSync()), isEmpty);

    final DocxDocument edited = open(
      written.singleWhere(
        (String p) => p.endsWith('_edited.docx') && p.contains('/reference/'),
      ),
    );
    for (final MapEntry<String, String> e in editedTexts.entries) {
      expect(control(edited, e.key).text, e.value, reason: e.key);
      expect(control(edited, e.key).isShowingPlaceholder, isFalse);
    }
    expect(control(edited, 'İşaretli kutu').isChecked, isFalse);
    expect(control(edited, 'Boş kutu').isChecked, isTrue);
    expect(control(edited, 'Açılır liste').text, 'Doğu');
    expect(control(edited, 'Tarih').date, DateTime.utc(2027));
    expect(
      control(edited, 'Başlık').isBound,
      isFalse,
      reason: 'a bound control is unbound when written (decision 0030)',
    );
    // Every control of the body was set but the picture, which has no setter.
    final DocxDocument before = DocxDocument.open(input);
    for (final DocxContentControl c in before.body.contentControls) {
      if (c.type == DocxContentControlType.picture) continue;
      expect(
        control(edited, c.title!).text,
        isNot(c.text),
        reason: '${c.title} was set',
      );
    }

    final List<String> others = <String>[
      for (final FileSystemEntity e in owner.listSync())
        if (e is File &&
            e.path.endsWith('.docx') &&
            !e.uri.pathSegments.last.startsWith(r'~$') &&
            !e.path.endsWith(referenceFile))
          e.uri.pathSegments.last,
    ];
    expect(others, isNotEmpty);
    for (final String name in others) {
      final DocxDocument doc = open(
        written.singleWhere((String p) => p.endsWith('owner/$name')),
      );
      expect(control(doc, addedCheckTitle).isChecked, isTrue, reason: name);
      expect(control(doc, addedTextTitle).text, addedText, reason: name);
    }
  });

  test('exit code 2 on unusable arguments', () {
    final StringBuffer err = StringBuffer();
    expect(runD7Check(<String>[], out: StringBuffer(), err: err), 2);
    expect(err.toString(), contains('usage'));
  });
}
