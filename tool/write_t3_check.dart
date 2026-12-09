/// Writes the documents the owner opens in the T3 Word check (DOCX template
/// pictures, the invoice and contract proof set, decision 0026), to a
/// directory that is created.
///
/// ```bash
/// dart run tool/write_t3_check.dart build/t3
/// ```
///
/// - The ten `t3_*` fixtures, as `tool/write_fixtures.dart` writes them: the
///   invoice, contract, pictures, anchored and removed comment templates,
///   each beside itself filled (`<name>_template.docx` and `<name>.docx`).
/// - `t3_invoice_1.docx`, `t3_invoice_40.docx` and `t3_invoice_1000.docx`:
///   the invoice template filled with [fillDocxInvoiceLines] of 1, 40 and
///   1,000 lines, whose table runs over one, two and many pages.
/// - `t3_invoice_no_logo.docx`: the 12-line invoice with `logo` `null`, so
///   its header keeps the template's placeholder picture.
/// - `t3_contract_no_secrecy.docx`: the contract with `gizlilik` `false`, so
///   its confidentiality block goes.
/// - `owner/`: each `template_*.docx` of `test/fixtures/owner/docx/` (the
///   owner's templates, made in Word for Mac) filled with [fillDocxData],
///   whose pictures `logo`, `imza` and `imza_metin` fill the owner's
///   `template_pictures.docx` (a floating header `{{logo}}`, an inline
///   `{{logo}}`, an inline `{{imza}}` and `{{imza_metin}}`). When the folder
///   holds no `template_*.docx`, the tool says so; when it lacks
///   `template_pictures.docx`, it says "no owner picture template"; either
///   way it still succeeds.
///
/// All fills are in the locale `FormatLocale.trTR`. The steps are in
/// `docs/word-checks.md`, "T3"; the results go there, from the owner only.
/// Run from the repository root. Exit code 2 on unusable arguments, 1 on any
/// error.
///
/// Not ported from Quds; written for jet_office.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';

import '../test/docx/support/t3_documents.dart';
import '../test/fixtures/docx_fixtures.dart';
import 'src/fill_data.dart';

/// The folder of the owner's Word files.
const String _ownerFolder = 'test/fixtures/owner/docx';

/// The owner's picture template (decision 0026; the owner makes it).
const String _pictureTemplate = 'template_pictures.docx';

/// The fixtures written as built, in order.
const List<String> _fixtureNames = <String>[
  't3_invoice_template',
  't3_invoice',
  't3_contract_template',
  't3_contract',
  't3_pictures_template',
  't3_pictures',
  't3_anchored_template',
  't3_anchored',
  't3_removed_comment_template',
  't3_removed_comment',
];

/// The options of every fill: Turkish values.
const DocxTemplateOptions _options = DocxTemplateOptions(
  locale: FormatLocale.trTR,
);

void main(List<String> args) {
  exitCode = runT3Check(args, out: stdout, err: stderr);
}

/// Runs the tool with [args], printing each file written to [out] and
/// problems to [err]; returns the exit code. [ownerDir] is where the owner's
/// templates are looked for.
int runT3Check(
  List<String> args, {
  required StringSink out,
  required StringSink err,
  String ownerDir = _ownerFolder,
}) {
  if (args.length != 1) {
    err.writeln('usage: dart run tool/write_t3_check.dart <outDir>');
    return 2;
  }
  try {
    writeT3Check(args.single, ownerDir: ownerDir).forEach(out.writeln);
    final List<File> owner = _ownerTemplates(ownerDir);
    if (owner.isEmpty) {
      out.writeln('$ownerDir has no template_*.docx: owner/ is not written');
    }
    if (!owner.any((File f) => f.uri.pathSegments.last == _pictureTemplate)) {
      out.writeln(
        'no owner picture template: $ownerDir/$_pictureTemplate is not there',
      );
    }
  } on Object catch (e) {
    err.writeln('write_t3_check failed: $e');
    return 1;
  }
  return 0;
}

/// Writes the T3 check's files to [dir] and returns their paths, in the order
/// of the library comment.
List<String> writeT3Check(String dir, {String ownerDir = _ownerFolder}) {
  final Map<String, DocxFixture> fixtures = <String, DocxFixture>{
    for (final DocxFixture f in docxFixtures()) f.name: f,
  };
  final DocxTemplate invoice = DocxTemplate(t3InvoiceTemplate());
  final DocxTemplate contract = DocxTemplate(t3ContractTemplate());
  Uint8List fill(DocxTemplate template, Map<String, Object?> data) {
    final DocxResult result = template.fill(data, options: _options);
    return result.bytes;
  }

  final List<String> paths = <String>[
    for (final String name in _fixtureNames)
      _write('$dir/$name.docx', fixtures[name]!.build().bytes),
    for (final int lines in <int>[1, 40, 1000])
      _write(
        '$dir/t3_invoice_$lines.docx',
        fill(invoice, fillDocxInvoiceLines(lines)),
      ),
    _write(
      '$dir/t3_invoice_no_logo.docx',
      fill(invoice, <String, Object?>{...fillDocxInvoiceData(), 'logo': null}),
    ),
    _write(
      '$dir/t3_contract_no_secrecy.docx',
      fill(contract, <String, Object?>{
        ...fillDocxContractData(),
        'gizlilik': false,
      }),
    ),
  ];
  for (final File file in _ownerTemplates(ownerDir)) {
    final String name = file.uri.pathSegments.last;
    paths.add(
      _write(
        '$dir/owner/$name',
        fill(DocxTemplate(file.readAsBytesSync()), fillDocxData()),
      ),
    );
  }
  return paths;
}

/// The owner's `template_*.docx` files of [ownerDir], by name; a Word lock
/// file (`~$name`) is not one.
List<File> _ownerTemplates(String ownerDir) {
  final Directory dir = Directory(ownerDir);
  if (!dir.existsSync()) return <File>[];
  final List<File> files = <File>[
    for (final FileSystemEntity e in dir.listSync())
      if (e is File &&
          e.uri.pathSegments.last.startsWith('template_') &&
          e.path.endsWith('.docx'))
        e,
  ]..sort((File a, File b) => a.path.compareTo(b.path));
  return files;
}

String _write(String path, Uint8List bytes) {
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);
  return path;
}
