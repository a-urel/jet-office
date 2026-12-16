/// Writes the documents the owner opens in the D7 Word check (DOCX content
/// controls, decision 0030), to a directory that is created.
///
/// ```bash
/// dart run tool/write_d7_check.dart build/d7
/// ```
///
/// - The four `d7_*` fixtures, as `tool/write_fixtures.dart` writes them:
///   `d7_controls.docx` (each of the seven kinds that have a value, and a
///   control in every place one stands),
///   `d7_built.docx` (the controls the model makes), `d7_template.docx` and
///   `d7_template_filled.docx` (a form whose controls are placeholders, before
///   and after the fill).
/// - `d7_symbol.docx`: one empty check box, `Simgeli kutu`, whose marks are
///   characters of the symbol font Wingdings, as Word writes it; and
///   `d7_symbol_edited.docx`: the same box checked by the model.
/// - `reference/content_controls_reference.docx`: the owner's file opened and
///   saved unchanged, and `reference/content_controls_reference_edited.docx`:
///   every control of its body but the picture set ([editedTexts], the check
///   boxes swapped, `Doğu` selected, the date 1 January 2027), the bound one
///   too.
/// - `owner/`: every other `.docx` of `test/fixtures/owner/docx/` with a
///   checked check box ([addedCheckTitle]) and a text control
///   ([addedTextTitle]) added in a paragraph of their own at the end.
///
/// When the owner's folder lacks the reference file, the tool says so and
/// writes no `reference/`; it still succeeds. The steps are in
/// `docs/word-checks.md`, "D7"; the results go there, from the owner only.
/// Run from the repository root. Exit code 2 on unusable arguments, 1 on any
/// error.
///
/// Not ported from Quds; written for jet_office.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';

import '../test/docx/support/d7_documents.dart' show d7SymbolDocx;
import '../test/fixtures/d7_fixtures.dart';
import '../test/fixtures/docx_fixture.dart';

/// The folder of the owner's Word files.
const String _ownerFolder = 'test/fixtures/owner/docx';

/// The owner's content control reference file (D7).
const String referenceFile = 'content_controls_reference.docx';

/// The texts set in the edited reference file, by the control's title.
const Map<String, String> editedTexts = <String, String>{
  'Düz metin': 'Güney Yapı',
  'Zengin metin': 'Yeni zengin metin',
  'Birleşik kutu': 'Merkez',
  'Kilitli': 'Değişti',
  'İstem': 'Artık dolu',
  'Etiketli': 'Yeni firma',
  'Blok': 'Bloğun yeni metni',
  'Başlık': 'Yeni başlık',
  'Hücre içi': 'yeni',
};

/// The title of the check box added to the owner's files.
const String addedCheckTitle = 'Eklenen kutu';

/// The title of the text control added to the owner's files.
const String addedTextTitle = 'Eklenen metin';

/// The text of the text control added to the owner's files.
const String addedText = 'Eklenen denetim';

void main(List<String> args) {
  exitCode = runD7Check(args, out: stdout, err: stderr);
}

/// Runs the tool with [args], printing each file written to [out] and
/// problems to [err]; returns the exit code. [ownerDir] is where the owner's
/// Word files are looked for.
int runD7Check(
  List<String> args, {
  required StringSink out,
  required StringSink err,
  String ownerDir = _ownerFolder,
}) {
  if (args.length != 1) {
    err.writeln('usage: dart run tool/write_d7_check.dart <outDir>');
    return 2;
  }
  try {
    writeD7Check(args.single, ownerDir: ownerDir).forEach(out.writeln);
    if (!File('$ownerDir/$referenceFile').existsSync()) {
      out.writeln(
        'no owner content control reference: $ownerDir/$referenceFile is not '
        'there',
      );
    }
  } on Object catch (e) {
    err.writeln('write_d7_check failed: $e');
    return 1;
  }
  return 0;
}

/// Writes the D7 check's files to [dir] and returns their paths, in the order
/// of the library comment.
List<String> writeD7Check(String dir, {String ownerDir = _ownerFolder}) {
  final Uint8List symbol = d7SymbolDocx();
  final List<String> paths = <String>[
    for (final DocxFixture f in d7Fixtures())
      _write('$dir/${f.name}.docx', f.build().bytes),
    _write('$dir/d7_symbol.docx', DocxDocument.open(symbol).save().bytes),
    _write('$dir/d7_symbol_edited.docx', _checkSymbol(symbol)),
  ];
  final File reference = File('$ownerDir/$referenceFile');
  if (reference.existsSync()) {
    final Uint8List bytes = reference.readAsBytesSync();
    paths
      ..add(
        _write(
          '$dir/reference/$referenceFile',
          DocxDocument.open(bytes).save().bytes,
        ),
      )
      ..add(
        _write(
          '$dir/reference/content_controls_reference_edited.docx',
          _editReference(bytes),
        ),
      );
  }
  for (final File file in _ownerFiles(ownerDir)) {
    final DocxDocument doc = DocxDocument.open(file.readAsBytesSync());
    doc.body.addParagraph('Eklenen: ')
      ..addContentControl(
        DocxNewContentControl.checkBox(checked: true, title: addedCheckTitle),
      )
      ..addRun(' ')
      ..addContentControl(
        DocxNewContentControl.plainText(addedText, title: addedTextTitle),
      );
    paths.add(
      _write('$dir/owner/${file.uri.pathSegments.last}', doc.save().bytes),
    );
  }
  return paths;
}

/// The symbol font's check box ([bytes]) checked by the model.
Uint8List _checkSymbol(Uint8List bytes) {
  final DocxDocument doc = DocxDocument.open(bytes);
  doc.body.contentControls.single.isChecked = true;
  return doc.save().bytes;
}

/// The owner's reference file ([bytes]) with every control of its body but the
/// picture set.
Uint8List _editReference(Uint8List bytes) {
  final DocxDocument doc = DocxDocument.open(bytes);
  for (final DocxContentControl c in doc.body.contentControls.toList()) {
    switch (c.type) {
      case DocxContentControlType.checkBox:
        c.isChecked = !c.isChecked!;
      case DocxContentControlType.dropDownList:
        c.selectItem('Doğu');
      case DocxContentControlType.date:
        c.setDate(DateTime(2027));
      case DocxContentControlType.picture:
        break;
      default:
        final String? text = editedTexts[c.title];
        if (text == null) {
          throw StateError('$referenceFile: no text for "${c.title}"');
        }
        c.setText(text);
    }
  }
  return doc.save().bytes;
}

/// The owner's `.docx` files of [ownerDir] but [referenceFile], by name; a
/// Word lock file (`~$name`) is not one.
List<File> _ownerFiles(String ownerDir) {
  final Directory dir = Directory(ownerDir);
  if (!dir.existsSync()) return <File>[];
  return <File>[
    for (final FileSystemEntity e in dir.listSync())
      if (e is File &&
          e.path.endsWith('.docx') &&
          !e.uri.pathSegments.last.startsWith(r'~$') &&
          e.uri.pathSegments.last != referenceFile)
        e,
  ]..sort((File a, File b) => a.path.compareTo(b.path));
}

String _write(String path, Uint8List bytes) {
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);
  return path;
}
