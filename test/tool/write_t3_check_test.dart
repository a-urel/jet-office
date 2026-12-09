// Tests tool/write_t3_check.dart: the files of the owner's T3 Word check.
// It writes files and reads the owner's folder, so it runs on the VM only.
@TestOn('vm')
library;

import 'dart:io';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../../tool/write_t3_check.dart';
import '../docx/support/t3_documents.dart';
import '../fixtures/docx_fixtures.dart';

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('t3_check'));
  tearDown(() => temp.deleteSync(recursive: true));

  DocxDocument open(String path) =>
      DocxDocument.open(File(path).readAsBytesSync());

  List<String> relative(Iterable<String> written) => <String>[
    for (final String p in written) p.split('/t3/').last,
  ];

  /// The pictures of [document]'s body, its tables' cells included.
  int bodyPictures(DocxDocument document) {
    int count = 0;
    void blocks(List<DocxBlock> list) {
      for (final DocxBlock b in list) {
        if (b is DocxParagraph) {
          for (final DocxInline i in b.inlines) {
            if (i is DocxRun) {
              count += i.content.whereType<DocxPicture>().length;
            }
          }
        } else if (b is DocxTable) {
          for (final DocxTableRow r in b.rows) {
            for (final DocxTableCell c in r.cells) {
              blocks(c.blocks);
            }
          }
        }
      }
    }

    blocks(document.body.blocks);
    return count;
  }

  test('writes the fifteen files, each opening with DocxDocument', () {
    final Directory owner = Directory('${temp.path}/none')..createSync();
    final List<String> written = writeT3Check(
      '${temp.path}/t3',
      ownerDir: owner.path,
    );
    expect(relative(written), <String>[
      't3_invoice_template.docx',
      't3_invoice.docx',
      't3_contract_template.docx',
      't3_contract.docx',
      't3_pictures_template.docx',
      't3_pictures.docx',
      't3_anchored_template.docx',
      't3_anchored.docx',
      't3_removed_comment_template.docx',
      't3_removed_comment.docx',
      't3_invoice_1.docx',
      't3_invoice_40.docx',
      't3_invoice_1000.docx',
      't3_invoice_no_logo.docx',
      't3_contract_no_secrecy.docx',
    ]);
    for (final String p in written) {
      expect(open(p).body.blocks, isNotEmpty, reason: p);
    }
  });

  test('the invoices hold 1, 40 and 1,000 lines', () {
    final Directory owner = Directory('${temp.path}/none')..createSync();
    writeT3Check('${temp.path}/t3', ownerDir: owner.path);
    for (final (String name, int lines) in <(String, int)>[
      ('t3_invoice_1', 1),
      ('t3_invoice_40', 40),
      ('t3_invoice_1000', 1000),
    ]) {
      final DocxTable table = open(
        '${temp.path}/t3/$name.docx',
      ).body.blocks.whereType<DocxTable>().first;
      // The header row, the lines and three totals rows.
      expect(table.rows, hasLength(lines + 4), reason: name);
      expect(table.rows.first.properties.repeatAsHeader, isTrue, reason: name);
    }
  });

  test('the invoice without a logo keeps the header placeholder', () {
    final Directory owner = Directory('${temp.path}/none')..createSync();
    writeT3Check('${temp.path}/t3', ownerDir: owner.path);
    final List<DocxTemplateTag> left =
        DocxTemplate(
              File('${temp.path}/t3/t3_invoice_no_logo.docx').readAsBytesSync(),
            ).tags
            .where((DocxTemplateTag t) => t.kind == DocxTemplateTagKind.picture)
            .toList();
    expect(
      <String?>[for (final DocxTemplateTag t in left) t.name],
      <String?>['logo'],
    );
    expect(
      DocxTemplate(File('${temp.path}/t3/t3_invoice.docx').readAsBytesSync())
          .tags
          .where((DocxTemplateTag t) => t.kind == DocxTemplateTagKind.picture),
      isEmpty,
    );
  });

  test('the contract without the confidentiality block lacks it', () {
    final Directory owner = Directory('${temp.path}/none')..createSync();
    writeT3Check('${temp.path}/t3', ownerDir: owner.path);
    String text(String name) => open('${temp.path}/t3/$name.docx').body.blocks
        .whereType<DocxParagraph>()
        .map((DocxParagraph p) => p.text)
        .join('\n');
    final String full = text('t3_contract');
    final String short = text('t3_contract_no_secrecy');
    expect(full, contains('Gizlilik'));
    expect(short, isNot(contains('Gizlilik')));
    expect(short.length, lessThan(full.length));
  });

  test('fills every owner template_*.docx with fillDocxData', () {
    final Directory owner = Directory('${temp.path}/in')..createSync();
    File(
      '${owner.path}/template_invoice.docx',
    ).writeAsBytesSync(t2ValuesTemplate());
    File(
      '${owner.path}/template_pictures.docx',
    ).writeAsBytesSync(t3PicturesTemplate());
    File('${owner.path}/blank.docx').writeAsBytesSync(t1ValuesTemplate());
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    expect(
      runT3Check(
        <String>['${temp.path}/t3'],
        out: out,
        err: err,
        ownerDir: owner.path,
      ),
      0,
    );
    expect(err.toString(), isEmpty);
    expect(out.toString(), isNot(contains('no owner picture template')));
    expect(
      Directory('${temp.path}/t3/owner')
          .listSync()
          .map((FileSystemEntity e) => e.uri.pathSegments.last)
          .toList()
        ..sort(),
      <String>['template_invoice.docx', 'template_pictures.docx'],
    );
    final DocxDocument pictures = open(
      '${temp.path}/t3/owner/template_pictures.docx',
    );
    expect(bodyPictures(pictures), greaterThan(0));
    expect(
      DocxTemplate(
        File('${temp.path}/t3/owner/template_invoice.docx').readAsBytesSync(),
      ).tags.where((DocxTemplateTag t) => t.name == 'tutar'),
      isEmpty,
    );
  });

  test("fills the owner's template_pictures.docx, no tag left", () {
    final List<String> written = writeT3Check('${temp.path}/t3');
    final String path = written.singleWhere(
      (String p) => p.endsWith('/owner/template_pictures.docx'),
    );
    final DocxDocument filled = open(path);
    // The inline logo, the signature and the picture of {{imza_metin}}.
    expect(bodyPictures(filled), 3);
    expect(DocxTemplate(File(path).readAsBytesSync()).tags, isEmpty);
    expect(
      filled.body.blocks.whereType<DocxParagraph>().first.text,
      'Firma: Acme A.Ş.',
    );
  });

  test('says when the owner picture template is missing and succeeds', () {
    final Directory owner = Directory('${temp.path}/in')..createSync();
    File(
      '${owner.path}/template_invoice.docx',
    ).writeAsBytesSync(t2ValuesTemplate());
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    final int code = runT3Check(
      <String>['${temp.path}/t3'],
      out: out,
      err: err,
      ownerDir: owner.path,
    );
    expect(code, 0);
    expect(out.toString(), contains('no owner picture template'));
    expect(
      File('${temp.path}/t3/owner/template_invoice.docx').existsSync(),
      isTrue,
    );
    expect(err.toString(), isEmpty);
  });

  test('says when the owner folder has no template and still succeeds', () {
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    final Directory owner = Directory('${temp.path}/in')..createSync();
    final int code = runT3Check(
      <String>['${temp.path}/t3'],
      out: out,
      err: err,
      ownerDir: owner.path,
    );
    expect(code, 0);
    expect(out.toString(), contains('no template_*.docx'));
    expect(out.toString(), contains('no owner picture template'));
    expect(Directory('${temp.path}/t3/owner').existsSync(), isFalse);
    expect(err.toString(), isEmpty);
  });

  test('exit 2 on bad arguments, 1 on an error', () {
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    expect(runT3Check(<String>[], out: out, err: err), 2);
    expect(runT3Check(<String>['a', 'b'], out: out, err: err), 2);
    expect(err.toString(), contains('usage'));
    final File blocker = File('${temp.path}/file')..writeAsStringSync('x');
    expect(runT3Check(<String>['${blocker.path}/sub'], out: out, err: err), 1);
  });
}
