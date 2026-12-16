// Tests the section fill of the template (T2 plan Rulings 1, 5, 6, 10 to 16,
// 19, 21 and 22): repeated rows and blocks, conditions, scopes, nesting,
// missing and malformed sections, annotations, locations in copies, the
// limits, one change set, merge fields in copies, tags in a loose field's
// result, and the listing. Documents are built in memory, filled, saved and
// reopened, so the tests run on the web as well.
import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart' show changeLogOf;
import 'package:jet_office/src/docx/template/fill.dart';
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';
import '../../support/read_xlsx.dart';
import '../../support/timing.dart';
import '../support/template_documents.dart';

String _p(String text, {String rPr = ''}) =>
    templateParagraph(templateRun(text, rPr: rPr));

String _tc(String inner, {String tcPr = ''}) =>
    '<w:tc>${tcPr.isEmpty ? '' : '<w:tcPr>$tcPr</w:tcPr>'}$inner</w:tc>';

String _tr(List<String> cells, {String trPr = ''}) =>
    '<w:tr>${trPr.isEmpty ? '' : '<w:trPr>$trPr</w:trPr>'}${cells.join()}'
    '</w:tr>';

String _tbl(List<String> rows, {int columns = 1}) =>
    '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/></w:tblPr><w:tblGrid>'
    '${'<w:gridCol w:w="3000"/>' * columns}</w:tblGrid>${rows.join()}</w:tbl>';

Uint8List _bytes(String body, {String header = '', String footer = ''}) =>
    templateWithStories(
      body: body,
      header: header.isEmpty ? _p('') : header,
      footer: footer.isEmpty ? _p('') : footer,
    );

const FillSettings _turkish = FillSettings(locale: FormatLocale.trTR);

/// Fills [body] with [data]; the warnings and the body's lines (a table row
/// as its cells' texts joined by a tab) after a save and a reopen.
({List<DocxWarning> warnings, List<String> lines, DocxDocument doc}) _fill(
  String body,
  Map<String, Object?> data, {
  FillSettings settings = _turkish,
}) {
  final DocxDocument doc = DocxDocument.open(_bytes(body));
  final List<DocxWarning> warnings = fillTemplate(doc, data, settings);
  return (warnings: warnings, lines: _lines(doc), doc: doc);
}

List<String> _lines(DocxDocument doc) {
  final DocxDocument reopened = DocxDocument.open(doc.save().bytes);
  final List<String> out = <String>[];
  void walk(List<DocxBlock> blocks) {
    for (final DocxBlock b in blocks) {
      if (b is DocxParagraph) out.add(b.text);
      if (b is DocxTable) {
        for (final DocxTableRow r in b.rows) {
          out.add(
            r.cells
                .map(
                  (DocxTableCell c) => c.blocks
                      .whereType<DocxParagraph>()
                      .map((DocxParagraph p) => p.text)
                      .join('|'),
                )
                .join('\t'),
          );
        }
      }
    }
  }

  walk(reopened.body.blocks);
  return out;
}

List<DocxWarningCode> _codes(List<DocxWarning> warnings) =>
    warnings.map((DocxWarning w) => w.code).toList();

DocxWarning _one(List<DocxWarning> warnings, DocxWarningCode code) =>
    warnings.singleWhere((DocxWarning w) => w.code == code);

String _documentXml(DocxDocument doc) =>
    utf8.decode(readXlsxBytes(doc.save().bytes)['word/document.xml']!);

/// The invoice lines of the T2 plan.
final List<Object?> _lines3 = <Object?>[
  <String, Object?>{'aciklama': 'Danışmanlık', 'tutar': FormatDecimal('1000')},
  <String, Object?>{
    'aciklama': 'Yazılım lisansı',
    'tutar': FormatDecimal('234.56'),
  },
  <String, Object?>{'aciklama': 'Kurulum', 'tutar': FormatDecimal('0')},
];

String _invoiceTable({String firstCell = '{{#kalemler}}{{aciklama}}'}) =>
    _tbl(<String>[
      _tr(<String>[_tc(_p('Açıklama')), _tc(_p('Tutar'))]),
      _tr(<String>[
        _tc(_p(firstCell)),
        _tc(_p('{{tutar:#,##0.00 ₺}}{{/kalemler}}')),
      ]),
      _tr(<String>[_tc(_p('Toplam')), _tc(_p('{{tutar:#,##0.00 ₺}}'))]),
    ], columns: 2);

void main() {
  test('a repeated row fills each copy from its item', () {
    final r = _fill('${_invoiceTable()}${_p('son')}', <String, Object?>{
      'kalemler': _lines3,
      'tutar': FormatDecimal('1234.56'),
    });
    expect(r.warnings, isEmpty);
    expect(r.lines, <String>[
      'Açıklama\tTutar',
      'Danışmanlık\t1.000,00 ₺',
      'Yazılım lisansı\t234,56 ₺',
      'Kurulum\t0,00 ₺',
      'Toplam\t1.234,56 ₺',
      'son',
    ]);
  });

  test('an empty list removes the row and keeps the header row', () {
    final r = _fill('${_invoiceTable()}${_p('son')}', <String, Object?>{
      'kalemler': <Object?>[],
      'tutar': FormatDecimal('0'),
    });
    expect(r.warnings, isEmpty);
    expect(r.lines, <String>['Açıklama\tTutar', 'Toplam\t0,00 ₺', 'son']);
  });

  test('paid and unpaid', () {
    const String body =
        '<w:p><w:r><w:t xml:space="preserve">Durum: </w:t></w:r>'
        '<w:r><w:t>{{#odendi}}Ödendi{{/odendi}}{{^odendi}}Ödenmedi'
        '{{/odendi}}</w:t></w:r></w:p>';
    expect(_fill(body, <String, Object?>{'odendi': true}).lines, <String>[
      'Durum: Ödendi',
    ]);
    expect(_fill(body, <String, Object?>{'odendi': false}).lines, <String>[
      'Durum: Ödenmedi',
    ]);
  });

  test('a map section is a scope', () {
    final r = _fill(
      _p('{{#musteri}}Sayın {{ad}},{{/musteri}}'),
      <String, Object?>{
        'musteri': <String, Object?>{'ad': 'Ayşe Yılmaz'},
      },
    );
    expect(r.warnings, isEmpty);
    expect(r.lines, <String>['Sayın Ayşe Yılmaz,']);
  });

  test('{{.}} is the current item', () {
    final r = _fill(
      '${_p('{{#notlar}}')}${_p('Not: {{.}}')}${_p('{{/notlar}}')}${_p('son')}',
      <String, Object?>{
        'notlar': <Object?>['a', 'b'],
      },
    );
    expect(r.warnings, isEmpty);
    expect(r.lines, <String>['Not: a', 'Not: b', 'son']);
  });

  test('a value shown once is the current item', () {
    final r = _fill(
      _p('{{#tarih}}Tarih: {{.:dd.mm.yyyy}}{{/tarih}}'),
      <String, Object?>{'tarih': DateTime(2026, 11, 14)},
    );
    expect(r.lines, <String>['Tarih: 14.11.2026']);
  });

  test('names inside a section fall back outward', () {
    final r = _fill(
      _p('{{#kalemler}}{{firma.unvan}}/{{aciklama}};{{/kalemler}}'),
      <String, Object?>{
        'firma': <String, Object?>{'unvan': 'Acme'},
        'kalemler': _lines3.take(2).toList(),
      },
    );
    expect(r.warnings, isEmpty);
    expect(r.lines, <String>['Acme/Danışmanlık;Acme/Yazılım lisansı;']);
  });

  test('a missing section keeps its tags and shows its content once, warned '
      'once', () {
    final DocxDocument doc = DocxDocument.open(
      _bytes(_p('Eksik: {{#yok}}gizli {{a}}{{/yok}}')),
    );
    final Uint8List before = doc.save().bytes;
    final List<DocxWarning> warnings = fillTemplate(doc, <String, Object?>{
      'a': 'A',
    }, _turkish);
    expect(_codes(warnings), <DocxWarningCode>[
      DocxWarningCode.templateValueMissing,
    ]);
    expect(warnings.single.detail, '{{#yok}}');
    expect(warnings.single.locations, <String>['body/p[0]']);
    expect(_lines(doc), <String>['Eksik: {{#yok}}gizli A{{/yok}}']);
    expect(before, isNotEmpty);

    final r = _fill(
      _p('Eksik: {{#yok}}gizli{{/yok}}'),
      <String, Object?>{},
      settings: const FillSettings(removeMissing: true),
    );
    expect(r.lines, <String>['Eksik: gizli']);
    expect(_codes(r.warnings), <DocxWarningCode>[
      DocxWarningCode.templateValueMissing,
    ]);
  });

  test('malformed sections stay as text, their content filled', () {
    final r = _fill(_p('{{#a}}{{#b}}{{v}}{{/a}}{{/b}}'), <String, Object?>{
      'a': true,
      'b': true,
      'v': 'V',
    });
    expect(r.lines, <String>['{{#a}}{{#b}}V{{/a}}{{/b}}']);
    expect(_codes(r.warnings), <DocxWarningCode>[
      DocxWarningCode.templateSectionMalformed,
      DocxWarningCode.templateSectionMalformed,
      DocxWarningCode.templateSectionMalformed,
      DocxWarningCode.templateSectionMalformed,
    ]);
  });

  test(
    'nested: rows inside a block repeat, inline condition inside the rows',
    () {
      final String body =
          '${_p('{{#gruplar}}')}${_p('Grup: {{baslik}}')}'
          '${_tbl(<String>[
            _tr(<String>[_tc(_p('Ürün')), _tc(_p('Tutar'))]),
            _tr(<String>[_tc(_p('{{#kalemler}}{{ad}}')), _tc(_p('{{tutar:#,##0.00 ₺}}{{#acil}} (acil){{/acil}}{{/kalemler}}'))]),
          ], columns: 2)}${_p('{{/gruplar}}')}${_p('Son.')}';
      final r = _fill(body, <String, Object?>{
        'gruplar': <Object?>[
          <String, Object?>{
            'baslik': 'Donanım',
            'acil': true,
            'kalemler': <Object?>[
              <String, Object?>{'ad': 'Klavye', 'tutar': FormatDecimal('450')},
            ],
          },
          <String, Object?>{
            'baslik': 'Hizmet',
            'acil': false,
            'kalemler': <Object?>[
              <String, Object?>{'ad': 'Kurulum', 'tutar': FormatDecimal('300')},
              <String, Object?>{
                'ad': 'Eğitim',
                'tutar': FormatDecimal('1250.5'),
              },
            ],
          },
        ],
      });
      expect(r.warnings, isEmpty);
      expect(r.lines, <String>[
        'Grup: Donanım',
        'Ürün\tTutar',
        'Klavye\t450,00 ₺ (acil)',
        'Grup: Hizmet',
        'Ürün\tTutar',
        'Kurulum\t300,00 ₺',
        'Eğitim\t1.250,50 ₺',
        'Son.',
      ]);
    },
  );

  test('copies of a block section holding a repeating one fill in place', () {
    // Pinned from the template fuzz: filling the first copy changed how many
    // blocks it had, and the next copy was looked for at its old index.
    final r = _fill(
      '${_p('{{#a}}')}${_p('{{#b}}')}${_p('{{.}}')}${_p('{{/b}}')}'
      '${_p('{{/a}}')}${_p('son')}',
      <String, Object?>{
        'a': <Object?>[
          <String, Object?>{
            'b': <Object?>[1, 2],
          },
          <String, Object?>{
            'b': <Object?>[3],
          },
          <String, Object?>{'b': <Object?>[]},
        ],
      },
    );
    expect(r.warnings, isEmpty);
    expect(r.lines, <String>['1', '2', '3', 'son']);
  });

  group('100,000 items repeat in linear time', () {
    // Review of P3: each copy was inserted, and looked for, from the start of
    // its list, so the default copy limit took about 25 s. Each copy adds
    // one unit (a row, a block, an inline), so 100,000 items fit the limit.
    // The time of 100,000 items is compared with that of 12,500, not with a
    // limit in seconds, which a busy machine passes.
    for (final (String form, String body) in <(String, String)>[
      (
        'rows',
        '${_tbl(<String>[
          _tr(<String>[_tc(_p('{{#a}}')), _tc(_p('x{{/a}}'))]),
          _tr(<String>[_tc(_p('total')), _tc(_p(''))]),
        ], columns: 2)}${_p('son')}',
      ),
      ('blocks', '${_p('{{#a}}')}${_p('x')}${_p('{{/a}}')}${_p('son')}'),
      ('inline', '${_p('{{#a}}x{{/a}}')}${_p('son')}'),
    ]) {
      test(form, () {
        Duration fill(int count) {
          final DocxDocument doc = DocxDocument.open(_bytes(body));
          final Map<String, Object?> data = <String, Object?>{
            'a': List<Object?>.filled(count, 1),
          };
          final Stopwatch watch = Stopwatch()..start();
          final List<DocxWarning> warnings = fillTemplate(doc, data, _turkish);
          watch.stop();
          expect(warnings, isEmpty);
          final List<DocxBlock> blocks = doc.body.blocks;
          switch (form) {
            case 'rows':
              expect((blocks.first as DocxTable).rows, hasLength(count + 1));
            case 'blocks':
              expect(blocks, hasLength(count + 1));
            default:
              expect((blocks.first as DocxParagraph).text, 'x' * count);
          }
          return watch.elapsed;
        }

        expect(superlinearGrowth(fill, small: 12500, large: 100000), isNull);
      }, timeout: const Timeout(Duration(minutes: 2)));
    }
  });

  test('16,000 sections list and fill in linear time', () {
    // Review of P3: the listing asked every section about every tag, so
    // opening this small template took about 10 s.
    Duration listAndFill(int count) {
      final Uint8List bytes = _bytes(
        '${List<String>.filled(count, _p('{{#a}}x{{v}}{{/a}}')).join()}'
        '${_p('son')}',
      );
      final Stopwatch watch = Stopwatch()..start();
      final DocxTemplate template = DocxTemplate(bytes);
      expect(template.tags, hasLength(3 * count));
      expect(
        template.tags
            .where((DocxTemplateTag t) => t.text == '{{v}}')
            .first
            .depth,
        1,
      );
      final DocxResult filled = template.fill(<String, Object?>{
        'a': true,
        'v': 'V',
      });
      watch.stop();
      expect(filled.warnings, isEmpty);
      return watch.elapsed;
    }

    expect(superlinearGrowth(listAndFill, small: 2000, large: 16000), isNull);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('copies without a bookmark are filled where they are', () {
    // A copy leaves the bookmark out, so it is shorter than the original:
    // the next copy starts where it ends.
    final r = _fill(
      '${_p('{{#a}}')}<w:bookmarkStart w:id="3" w:name="b"/>${_p('x {{.}}')}'
      '<w:bookmarkEnd w:id="3"/>${_p('{{/a}}')}'
      '${templateParagraph('${templateRun('[{{#a}}')}'
      '<w:bookmarkStart w:id="4" w:name="c"/>${templateRun('{{.}}')}'
      '<w:bookmarkEnd w:id="4"/>${templateRun('{{/a}}]')}')}',
      <String, Object?>{
        'a': <Object?>[1, 2, 3],
      },
    );
    expect(r.lines, <String>['x 1', 'x 2', 'x 3', '[123]']);
    final DocxWarning w = r.warnings.single;
    expect(w.code, DocxWarningCode.templateRepeatDroppedAnnotation);
    expect(w.count, 2);
  });

  test('outer tags and an inline section in one paragraph', () {
    final r = _fill(
      _p('Durum: {{#odendi}}Ödendi{{/odendi}} {{tarih:dd.mm.yyyy}} {{x}}'),
      <String, Object?>{
        'odendi': true,
        'tarih': DateTime(2026, 11, 14),
        'x': '{{tarih}}',
      },
    );
    expect(r.warnings, isEmpty);
    expect(r.lines, <String>['Durum: Ödendi 14.11.2026 {{tarih}}']);
    final r2 = _fill(_p('{{x}} {{#a}}{{x}}{{/a}}'), <String, Object?>{
      'x': '{{#a}}',
      'a': <Object?>[1, 2],
    });
    expect(r2.lines, <String>['{{#a}} {{#a}}{{#a}}']);
  });

  test('a repeated row keeps its bookmark once and warns', () {
    final String table = _tbl(<String>[
      _tr(<String>[
        _tc(
          templateParagraph(
            '${templateRun('{{#kalemler}}')}'
            '<w:bookmarkStart w:id="4" w:name="kalem"/>'
            '${templateRun('{{aciklama}}')}<w:bookmarkEnd w:id="4"/>',
          ),
        ),
        _tc(_p('.{{/kalemler}}')),
      ]),
    ], columns: 2);
    final r = _fill('$table${_p('son')}', <String, Object?>{
      'kalemler': _lines3,
    });
    expect(r.lines, <String>[
      'Danışmanlık\t.',
      'Yazılım lisansı\t.',
      'Kurulum\t.',
      'son',
    ]);
    final DocxWarning w = _one(
      r.warnings,
      DocxWarningCode.templateRepeatDroppedAnnotation,
    );
    expect(w.detail, '{{#kalemler}}');
    expect(w.locations, <String>['body/tbl[0]/tr[0]/tc[0]/p[0]']);
    expect(r.warnings, hasLength(1));
    expect(
      RegExp('w:name="kalem"').allMatches(_documentXml(r.doc)),
      hasLength(1),
    );
  });

  test('removing half a bookmark removes the other half and warns', () {
    final String body =
        '${_p('{{#iskonto}}')}'
        '${templateParagraph('<w:bookmarkStart w:id="5" w:name="aralik"/>'
        '${templateRun('İskonto uygulandı.')}')}'
        '${_p('{{/iskonto}}')}'
        '${templateParagraph('${templateRun('İskonto yok.')}'
        '<w:bookmarkEnd w:id="5"/>')}';
    final r = _fill(body, <String, Object?>{'iskonto': false});
    expect(r.lines, <String>['İskonto yok.']);
    expect(_codes(r.warnings), <DocxWarningCode>[
      DocxWarningCode.templateRemovalDroppedAnnotation,
    ]);
    expect(r.warnings.single.detail, '{{#iskonto}}');
    expect(_documentXml(r.doc), isNot(contains('bookmarkEnd')));
  });

  test('removing half a bookmark removes the other half inside a field', () {
    // Review of P3: the other half was looked for in paragraphs and
    // hyperlinks only, not in fields, which hold marks too.
    final String body =
        '${_p('{{#iskonto}}')}'
        '${templateParagraph('<w:bookmarkStart w:id="6" w:name="alan"/>'
        '${templateRun('İskonto uygulandı.')}')}'
        '${_p('{{/iskonto}}')}'
        '${templateParagraph('<w:r><w:fldChar w:fldCharType="begin"/></w:r>'
        '<w:r><w:instrText xml:space="preserve"> PAGE </w:instrText></w:r>'
        '<w:r><w:fldChar w:fldCharType="separate"/></w:r>'
        '${templateRun('1')}<w:bookmarkEnd w:id="6"/>'
        '<w:r><w:fldChar w:fldCharType="end"/></w:r>')}';
    final r = _fill(body, <String, Object?>{'iskonto': false});
    expect(r.lines, <String>['1']);
    expect(_codes(r.warnings), <DocxWarningCode>[
      DocxWarningCode.templateRemovalDroppedAnnotation,
    ]);
    final String xml = _documentXml(r.doc);
    expect(xml, isNot(contains('bookmarkEnd')));
    expect(xml, contains('PAGE'));
  });

  test('a warning in a copy names the template\'s paragraph', () {
    final String table = _tbl(<String>[
      _tr(<String>[_tc(_p('head')), _tc(_p(''))]),
      _tr(<String>[_tc(_p('{{#kalemler}}{{yok}}')), _tc(_p('{{/kalemler}}'))]),
    ], columns: 2);
    final r = _fill('$table${_p('son')}', <String, Object?>{
      'kalemler': _lines3,
    });
    final DocxWarning w = r.warnings.single;
    expect(w.code, DocxWarningCode.templateValueMissing);
    expect(w.detail, '{{yok}}');
    expect(w.count, 3);
    expect(w.locations.toSet(), <String>{'body/tbl[0]/tr[1]/tc[0]/p[0]'});
  });

  test('a list past maxCopies is refused before copying', () {
    final r = _fill('${_invoiceTable()}${_p('son')}', <String, Object?>{
      'kalemler': _lines3,
      'tutar': 1,
    }, settings: const FillSettings(locale: FormatLocale.trTR, maxCopies: 1));
    expect(_codes(r.warnings), <DocxWarningCode>[
      DocxWarningCode.templateLimitExceeded,
      DocxWarningCode.templateValueMissing,
    ]);
    expect(r.warnings.first.detail, '{{#kalemler}}');
    expect(r.lines, <String>[
      'Açıklama\tTutar',
      '{{#kalemler}}{{aciklama}}\t1,00 ₺{{/kalemler}}',
      'Toplam\t1,00 ₺',
      'son',
    ]);

    final Stopwatch watch = Stopwatch()..start();
    final r2 = _fill(
      '${_p('{{#a}}')}${_p('{{.}}')}${_p('{{/a}}')}${_p('son')}',
      <String, Object?>{'a': List<Object?>.filled(1000000, 'x')},
    );
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    expect(
      _codes(r2.warnings),
      contains(DocxWarningCode.templateLimitExceeded),
    );
    expect(r2.lines.first, '{{#a}}');
    expect(r2.lines, hasLength(4));
  });

  test('a section deeper than maxSectionDepth is not expanded', () {
    final r = _fill(
      _p('{{#a}}A{{#b}}B{{#c}}C{{/c}}{{/b}}{{/a}}'),
      <String, Object?>{'a': true, 'b': true, 'c': true},
      settings: const FillSettings(maxSectionDepth: 2),
    );
    expect(r.lines, <String>['AB{{#c}}C{{/c}}']);
    final DocxWarning w = r.warnings.single;
    expect(w.code, DocxWarningCode.templateLimitExceeded);
    expect(w.detail, '{{#c}}');
  });

  test('maxTags stops filling and warns', () {
    final r = _fill(_p('{{a}} {{b}} {{c}}'), <String, Object?>{
      'a': 'A',
      'b': 'B',
      'c': 'C',
    }, settings: const FillSettings(maxTags: 2));
    expect(r.lines, <String>['A B {{c}}']);
    final DocxWarning w = r.warnings.single;
    expect(w.code, DocxWarningCode.templateLimitExceeded);
    expect(w.detail, '{{c}}');

    final r2 = _fill(_p('{{#a}}{{.}}{{/a}}'), <String, Object?>{
      'a': <Object?>[1, 2, 3],
    }, settings: const FillSettings(maxTags: 2));
    expect(r2.lines, <String>['{{#a}}{{.}}{{/a}}']);
    expect(r2.warnings.first.code, DocxWarningCode.templateLimitExceeded);
  });

  group('limit boundaries', () {
    test('n items with maxCopies n - 1 repeat', () {
      final r = _fill(_p('{{#a}}{{.}}{{/a}}'), <String, Object?>{
        'a': <Object?>[1, 2, 3],
      }, settings: const FillSettings(maxCopies: 2));
      expect(r.warnings, isEmpty);
      expect(r.lines, <String>['123']);
    });

    test('maxCopies counts copied units: blocks, rows or inlines', () {
      // The owner's ruling, 2026-11-17: a list of n items adds (n - 1) times
      // the section's units, two here, so three items need 4.
      final List<(String, String, List<String>)>
      forms = <(String, String, List<String>)>[
        (
          'blocks',
          '${_p('{{#a}}')}${_p('x')}${_p('y')}${_p('{{/a}}')}${_p('son')}',
          <String>['x', 'y', 'x', 'y', 'x', 'y', 'son'],
        ),
        (
          'rows',
          '${_tbl(<String>[
            _tr(<String>[_tc(_p('{{#a}}x'))]),
            _tr(<String>[_tc(_p('y{{/a}}'))]),
          ])}${_p('son')}',
          <String>['x', 'y', 'x', 'y', 'x', 'y', 'son'],
        ),
        (
          'inline',
          templateParagraph(
            '${templateRun('{{#a}}x')}${templateRun('y{{/a}}', rPr: '<w:b/>')}',
          ),
          <String>['xyxyxy'],
        ),
      ];
      for (final (String form, String body, List<String> filled) in forms) {
        final Map<String, Object?> data = <String, Object?>{
          'a': <Object?>[1, 2, 3],
        };
        final r4 = _fill(
          body,
          data,
          settings: const FillSettings(maxCopies: 4),
        );
        expect(r4.warnings, isEmpty, reason: form);
        expect(r4.lines, filled, reason: form);
        final r3 = _fill(
          body,
          data,
          settings: const FillSettings(maxCopies: 3),
        );
        expect(_codes(r3.warnings), <DocxWarningCode>[
          DocxWarningCode.templateLimitExceeded,
        ], reason: form);
        expect(r3.warnings.single.detail, '{{#a}}', reason: form);
        expect(r3.lines.join(), contains('{{#a}}'), reason: form);
      }
    });

    test('nested sections of one name stop at the copy limit, fast', () {
      // The reviewer's probe: each copy's `{{#a}}` falls back to the outer
      // list, so copies of copies grew tenfold per level.
      final String body =
          '${List<String>.filled(5, _p('{{#a}}')).join()}'
          '${List<String>.generate(40, (int i) => _p('p$i')).join()}'
          '${List<String>.filled(5, _p('{{/a}}')).join()}${_p('son')}';
      // The time follows the limit: the work stops there, and is linear in
      // the copies made until then.
      Duration fill(int maxCopies) {
        final Stopwatch watch = Stopwatch()..start();
        final DocxDocument doc = DocxDocument.open(_bytes(body));
        final List<DocxWarning> warnings = fillTemplate(doc, <String, Object?>{
          'a': List<Object?>.generate(10, (int i) => i),
        }, FillSettings(maxCopies: maxCopies));
        watch.stop();
        expect(
          warnings.map((DocxWarning w) => w.code),
          contains(DocxWarningCode.templateLimitExceeded),
        );
        expect(doc.body.blocks.length, lessThanOrEqualTo(maxCopies + 51));
        return watch.elapsed;
      }

      expect(const FillSettings().maxCopies, 100000);
      expect(superlinearGrowth(fill, small: 12500, large: 100000), isNull);
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('a section does not take the tags outside it need', () {
      // Review of P3: the section repeated part-way, `12{{.}}X`.
      final r = _fill(_p('{{#a}}{{.}}{{/a}}{{x}}'), <String, Object?>{
        'a': <Object?>[1, 2, 3],
        'x': 'X',
      }, settings: const FillSettings(maxTags: 3));
      expect(r.lines, <String>['{{#a}}{{.}}{{/a}}X']);
      expect(_codes(r.warnings), <DocxWarningCode>[
        DocxWarningCode.templateLimitExceeded,
        DocxWarningCode.templateValueNotText,
      ]);
      expect(r.warnings.first.detail, '{{#a}}');
      final r4 = _fill(_p('{{#a}}{{.}}{{/a}}{{x}}'), <String, Object?>{
        'a': <Object?>[1, 2, 3],
        'x': 'X',
      }, settings: const FillSettings(maxTags: 4));
      expect(r4.warnings, isEmpty);
      expect(r4.lines, <String>['123X']);
    });

    test('a sibling section counts the tags of the one before it', () {
      final r = _fill(
        _p('{{#a}}{{.}}{{/a}};{{#b}}{{.}}{{/b}}'),
        <String, Object?>{
          'a': <Object?>[1, 2],
          'b': <Object?>[3, 4],
        },
        settings: const FillSettings(maxTags: 3),
      );
      expect(r.lines, <String>['12;{{#b}}{{.}}{{/b}}']);
      expect(r.warnings.first.code, DocxWarningCode.templateLimitExceeded);
      expect(r.warnings.first.detail, '{{#b}}');
    });

    test('a nested repeat counts only its extra copies', () {
      final Map<String, Object?> data = <String, Object?>{
        'a': <Object?>[
          <String, Object?>{
            'b': <Object?>[1, 2],
          },
          <String, Object?>{
            'b': <Object?>[3],
          },
        ],
      };
      const String body =
          '<w:p><w:r><w:t>{{#a}}{{#b}}{{.}}{{/b}}{{/a}}</w:t></w:r></w:p>';
      final r3 = _fill(body, data, settings: const FillSettings(maxTags: 3));
      expect(r3.warnings, isEmpty);
      expect(r3.lines, <String>['123']);
      final r2 = _fill(body, data, settings: const FillSettings(maxTags: 2));
      expect(
        _codes(r2.warnings),
        contains(DocxWarningCode.templateLimitExceeded),
      );
      expect(r2.lines.single, startsWith('{{#b}}'));
    });
  });

  test('a fill with sections is one change set, undone whole', () {
    final Uint8List template = _bytes(
      '${_invoiceTable()}${_p('{{#notlar}}')}${_p('Not: {{.}}')}'
      '${_p('{{/notlar}}')}${_p('Durum: {{#odendi}}Ödendi{{/odendi}}')}',
    );
    final DocxDocument doc = DocxDocument.open(template);
    final fill = fillTemplateWithChanges(doc, <String, Object?>{
      'kalemler': _lines3,
      'tutar': 1,
      'notlar': <Object?>['a', 'b'],
      'odendi': false,
    }, _turkish);
    expect(changeLogOf(doc).hasChanges, isTrue);
    changeLogOf(doc).undo(fill.changes);
    expect(comparePackages(template, doc.save().bytes), isEmpty);
  });

  test('merge fields in a repeated row are filled from the item', () {
    final String table = _tbl(<String>[
      _tr(<String>[
        _tc(
          templateParagraph(
            '${templateRun('{{#kisiler}}')}'
            '${complexMergeField(' MERGEFIELD Ad ', '«Ad»')}',
          ),
        ),
        _tc(_p('{{/kisiler}}')),
      ]),
    ], columns: 2);
    final r = _fill('$table${_p('son')}', <String, Object?>{
      'kisiler': <Object?>[
        <String, Object?>{'Ad': 'Ayşe'},
        <String, Object?>{'Ad': 'Can'},
      ],
    });
    expect(r.warnings, isEmpty);
    expect(r.lines, <String>['Ayşe\t', 'Can\t', 'son']);
  });

  group('a merge field that shows nothing, beside an inline section tag', () {
    const String mark = '<w:r><w:fldChar w:fldCharType=';
    final Map<String, String> fields = <String, String>{
      'an empty result': complexMergeField(' MERGEFIELD Ad ', ''),
      'no result':
          '$mark"begin"/></w:r><w:r><w:instrText xml:space="preserve"> '
          'MERGEFIELD Ad </w:instrText></w:r>$mark"end"/></w:r>',
      'an empty w:fldSimple': '<w:fldSimple w:instr=" MERGEFIELD Ad "/>',
    };
    final Map<String, Object?> data = <String, Object?>{
      'Ad': 'Kök',
      'kisiler': <Object?>[
        <String, Object?>{'Ad': 'Ayşe'},
        <String, Object?>{'Ad': 'Can'},
      ],
      'yok': false,
    };
    for (final MapEntry<String, String> f in fields.entries) {
      test('${f.key}: before the closing tag it is in the section', () {
        final String body = templateParagraph(
          '${templateRun('{{#kisiler}}[')}${f.value}'
          '${templateRun('{{/kisiler}}.')}',
        );
        final r = _fill(body, data);
        expect(r.lines, <String>['[Ayşe[Can.']);
        expect(r.warnings, isEmpty);
        expect(_fill(body.replaceAll('kisiler', 'yok'), data).lines, <String>[
          '.',
        ]);
        expect(
          <String>[
            for (final DocxTemplateTag t in DocxTemplate(_bytes(body)).tags)
              t.kind.name,
          ],
          <String>['section', 'mergeField', 'sectionEnd'],
        );
      });

      test('${f.key}: beside the section it is outside', () {
        final r = _fill(
          templateParagraph(
            '${f.value}${templateRun('{{#kisiler}}x{{/kisiler}}')}${f.value}',
          ),
          data,
        );
        expect(r.lines, <String>['KökxxKök']);
        expect(r.warnings, isEmpty);
      });
    }

    test('between two closing tags it is in the outer section', () {
      final r = _fill(
        templateParagraph(
          '${templateRun('{{#kisiler}}{{#yok}}x{{/yok}}')}'
          '${fields['an empty result']}${templateRun('{{/kisiler}}')}',
        ),
        data,
      );
      expect(r.lines, <String>['AyşeCan']);
      expect(r.warnings, isEmpty);
    });
  });

  group('a repeated inline section whose closing tag is in several runs', () {
    final Map<String, Object?> data = <String, Object?>{
      'kisiler': <Object?>[
        for (final String ad in <String>['Ayşe', 'Can', 'Ece'])
          <String, Object?>{'Ad': ad},
      ],
    };
    final Map<String, String> held = <String, String>{
      'a value tag': templateRun('{{Ad}}'),
      'a merge field': complexMergeField(' MERGEFIELD Ad ', '«Ad»'),
      'an empty merge field': complexMergeField(' MERGEFIELD Ad ', ''),
    };
    for (final MapEntry<String, String> h in held.entries) {
      test('${h.key} is filled in every copy', () {
        final r = _fill(
          templateParagraph(
            '${templateRun('{{#kisiler}}[')}${h.value}'
            '${wordSplitTag('{{/kisiler}}')}${templateRun('.')}',
          ),
          data,
        );
        expect(r.lines, <String>['[Ayşe[Can[Ece.']);
        expect(r.warnings, isEmpty);
      });
    }
  });

  test('a tag in the result of a field across paragraphs stays', () {
    const String run = '<w:r><w:fldChar w:fldCharType="begin"/></w:r>';
    final String body =
        '${templateParagraph('$run<w:r><w:instrText xml:space="preserve"> TOC '
        r'\o </w:instrText></w:r>'
        '<w:r><w:fldChar w:fldCharType="separate"/></w:r>')}'
        '${_p('{{a}} {{#b}}x{{/b}}')}'
        '${templateParagraph('<w:r><w:fldChar w:fldCharType="end"/></w:r>')}'
        '${_p('{{a}}')}';
    final r = _fill(body, <String, Object?>{'a': 'A', 'b': true});
    expect(r.lines, <String>['', '{{a}} {{#b}}x{{/b}}', '', 'A']);
    expect(_codes(r.warnings), <DocxWarningCode>[
      DocxWarningCode.templateTagMalformed,
      DocxWarningCode.templateSectionMalformed,
      DocxWarningCode.templateSectionMalformed,
    ]);
  });

  test('a tag in a contents table that is updated goes with its entry', () {
    // The twin of the test above: a range, and a heading the table lists.
    const String run = '<w:r><w:fldChar w:fldCharType="begin"/></w:r>';
    final String body =
        '${templateParagraph('$run<w:r><w:instrText xml:space="preserve"> TOC '
        r'\o "1-3" \u </w:instrText></w:r>'
        '<w:r><w:fldChar w:fldCharType="separate"/></w:r>')}'
        '${_p('{{a}} {{#b}}x{{/b}}')}'
        '${templateParagraph('<w:r><w:fldChar w:fldCharType="end"/></w:r>')}'
        '<w:p><w:pPr><w:outlineLvl w:val="0"/></w:pPr>'
        '${templateRun('{{a}}')}</w:p>';
    final r = _fill(body, <String, Object?>{'a': 'A', 'b': true});
    // The first entry goes in the paragraph the field begins in, as in Word.
    expect(r.lines, <String>['A\t', '', 'A']);
    expect(r.warnings, isEmpty);
  });

  test(
    'a rows section inside one of the same rows is malformed in the copies',
    () {
      final String table = _tbl(<String>[
        _tr(<String>[
          _tc(_p('{{#a}}')),
          _tc(_p('{{#b}}{{.}}')),
          _tc(_p('{{/b}}')),
          _tc(_p('{{/a}}')),
        ]),
      ], columns: 4);
      final r = _fill('$table${_p('son')}', <String, Object?>{
        'a': <Object?>[1, 2],
        'b': <Object?>[9],
      });
      expect(r.lines, <String>[
        '\t{{#b}}1\t{{/b}}\t',
        '\t{{#b}}2\t{{/b}}\t',
        'son',
      ]);
      expect(_codes(r.warnings).toSet(), <DocxWarningCode>{
        DocxWarningCode.templateSectionMalformed,
      });
    },
  );

  test('a rows section across a vertical merge stays and fills once', () {
    const String restart = '<w:vMerge w:val="restart"/>';
    const String continues = '<w:vMerge/>';
    final r = _fill(
      '${_tbl(<String>[
        _tr(<String>[_tc(_p('top'), tcPr: restart)]),
        _tr(<String>[_tc(_p('{{#a}}{{v}}'), tcPr: continues)]),
        _tr(<String>[_tc(_p('{{/a}}'))]),
      ])}${_p('son')}',
      <String, Object?>{
        'a': <Object?>[1, 2],
        'v': 'V',
      },
    );
    expect(r.lines, <String>['top', '{{#a}}V', '{{/a}}', 'son']);
    expect(_codes(r.warnings), <DocxWarningCode>[
      DocxWarningCode.templateSectionMalformed,
      DocxWarningCode.templateSectionMalformed,
    ]);
  });

  group('content controls (D7)', () {
    String sdt(String content, {String pr = ''}) =>
        '<w:sdt><w:sdtPr>$pr</w:sdtPr><w:sdtContent>$content</w:sdtContent>'
        '</w:sdt>';
    String inline(String text, {String pr = ''}) =>
        templateParagraph(sdt(templateRun(text), pr: pr));
    const Map<String, Object?> data = <String, Object?>{
      'l': <Object?>[
        <String, Object?>{'a': 'a1', 'b': 'b1'},
        <String, Object?>{'a': 'a2', 'b': 'b2'},
        <String, Object?>{'a': 'a3', 'b': 'b3'},
      ],
      'no': false,
      'yes': true,
    };
    List<String> texts(DocxDocument doc) => <String>[
      for (final DocxContentControl c in DocxDocument.open(
        doc.save().bytes,
      ).body.contentControls)
        c.text,
    ];
    List<int?> ids(DocxDocument doc) => <int?>[
      for (final DocxContentControl c in DocxDocument.open(
        doc.save().bytes,
      ).body.contentControls)
        c.id,
    ];

    test('a list of three in a row with two controls', () {
      final r = _fill(
        '${_tbl(<String>[
          _tr(<String>[_tc(inline('{{#l}}{{a}}', pr: '<w:id w:val="5"/><w:showingPlcHdr/>')), _tc('${sdt(_p('{{b}}'), pr: '<w:id w:val="6"/>')}${_p('{{/l}}')}')]),
        ], columns: 2)}${_p('end')}',
        data,
      );
      expect(r.warnings, isEmpty);
      expect(texts(r.doc), <String>['a1', 'b1', 'a2', 'b2', 'a3', 'b3']);
      expect(ids(r.doc).toSet(), hasLength(6));
      expect(ids(r.doc), isNot(contains(null)));
      expect(_documentXml(r.doc), isNot(contains('showingPlcHdr')));
    });

    test('a section around controls copies them with ids of their own', () {
      final r = _fill(
        '${_p('{{#l}}')}${sdt('${_p('{{a}}')}${inline('{{b}}', pr: '<w:id w:val="6"/>')}', pr: '<w:id w:val="5"/>')}'
        '${_p('{{/l}}')}${_p('end')}',
        data,
      );
      expect(r.warnings, isEmpty);
      expect(texts(r.doc), <String>[
        'a1\nb1',
        'b1',
        'a2\nb2',
        'b2',
        'a3\nb3',
        'b3',
      ]);
      expect(ids(r.doc).toSet(), hasLength(6));
    });

    test('a section inside a block control repeats there', () {
      final r = _fill(
        '${sdt('${_p('x')}${_p('{{#l}}')}${_p('{{a}}')}${_p('{{yok}}')}'
        '${_p('{{/l}}')}${_p('y')}')}${_p('end')}',
        data,
      );
      expect(texts(r.doc), <String>[
        'x\na1\n{{yok}}\na2\n{{yok}}\na3\n{{yok}}\ny',
      ]);
      final DocxWarning missing = r.warnings.single;
      expect(missing.code, DocxWarningCode.templateValueMissing);
      expect(missing.count, 3);
      expect(missing.locations.toSet(), <String>{'body/sdt[0]/p[3]'});
    });

    test('a nested section in a control in a repeated block', () {
      final r = _fill(
        '${_p('{{#l}}')}${sdt('${_p('{{#yes}}')}${_p('{{a}}')}'
        '${_p('{{/yes}}')}${_p('{{#no}}')}${_p('{{b}}')}${_p('{{/no}}')}')}'
        '${_p('{{/l}}')}${_p('end')}',
        data,
      );
      expect(r.warnings, isEmpty);
      expect(texts(r.doc), <String>['a1', 'a2', 'a3']);
    });

    test('rows of a table in a block control repeat and go there', () {
      final r = _fill(
        '${sdt(_tbl(<String>[
          _tr(<String>[_tc(_p('{{#l}}{{a}}{{/l}}'))]),
          _tr(<String>[_tc(_p('{{#l}}{{b}}')), _tc(_p('{{/l}}'))]),
        ], columns: 2))}'
        '${sdt(_tbl(<String>[
          _tr(<String>[_tc(_p('{{#no}}x')), _tc(_p('{{/no}}'))]),
        ], columns: 2))}${_p('end')}',
        data,
      );
      expect(r.warnings, isEmpty);
      expect(texts(r.doc), <String>['a1a2a3\nb1\n\nb2\n\nb3\n', '']);
      final DocxBlockContentControl last =
          r.doc.body.blocks[1] as DocxBlockContentControl;
      expect(last.blocks.single, isA<DocxParagraph>());
    });

    for (final (String what, String body) in <(String, String)>[
      (
        'an opener outside and a closer inside',
        '${_p('{{#yes}}')}${sdt('${_p('x')}${_p('{{/yes}}')}')}${_p('end')}',
      ),
      (
        'an opener inside and a closer outside',
        '${sdt('${_p('{{#yes}}')}${_p('x')}')}${_p('{{/yes}}')}${_p('end')}',
      ),
      (
        'an opener in one control and a closer in the next',
        '${sdt(_p('{{#yes}}'))}${sdt(_p('{{/yes}}'))}${_p('end')}',
      ),
    ]) {
      test('$what is malformed', () {
        final r = _fill(body, data);
        expect(_codes(r.warnings), <DocxWarningCode>[
          DocxWarningCode.templateSectionMalformed,
          DocxWarningCode.templateSectionMalformed,
        ]);
        expect(comparePackages(_bytes(body), r.doc.save().bytes), isEmpty);
      });
    }

    test('a removed section that empties a control leaves it a paragraph', () {
      final r = _fill(
        '${sdt('${_p('{{#no}}')}${_p('x')}${_p('{{/no}}')}')}${_p('end')}',
        data,
      );
      expect(r.warnings, isEmpty);
      final DocxBlockContentControl control =
          r.doc.body.blocks.first as DocxBlockContentControl;
      expect((control.blocks.single as DocxParagraph).text, '');
      expect(
        _documentXml(r.doc),
        contains(RegExp(r'<w:sdtContent><w:p\s*/></w:sdtContent>')),
      );
    });

    test('a removed section leaves a control its table alone', () {
      final r = _fill(
        '${sdt('${_p('{{#no}}')}${_p('x')}${_p('{{/no}}')}${_tbl(<String>[
          _tr(<String>[_tc(_p('t'))]),
        ])}')}${_p('end')}',
        data,
      );
      final DocxBlockContentControl control =
          r.doc.body.blocks.first as DocxBlockContentControl;
      expect(control.blocks.single, isA<DocxTable>());
    });

    test('half a bookmark in a control goes with its other half', () {
      const String start = '<w:bookmarkStart w:id="3" w:name="m"/>';
      const String end = '<w:bookmarkEnd w:id="3"/>';
      String marked(String mark) =>
          templateParagraph('${templateRun('x')}$mark');
      for (final String body in <String>[
        // The removed half in a block and in an inline control.
        '${_p('{{#no}}')}${sdt(marked(start))}${_p('{{/no}}')}${marked(end)}',
        '${_p('{{#no}}')}${templateParagraph(sdt(start))}${_p('{{/no}}')}'
            '${marked(end)}',
        // The half that stays in a block and in an inline control.
        '${_p('{{#no}}')}${marked(start)}${_p('{{/no}}')}${sdt(marked(end))}'
            '${_p('end')}',
        '${_p('{{#no}}')}${marked(start)}${_p('{{/no}}')}'
            '${templateParagraph(sdt('${templateRun('x')}$end'))}',
      ]) {
        final r = _fill(body, data);
        expect(_codes(r.warnings), <DocxWarningCode>[
          DocxWarningCode.templateRemovalDroppedAnnotation,
        ], reason: body);
        expect(_documentXml(r.doc), isNot(contains('w:bookmark')));
      }
    });

    test('a repeated control keeps its bookmark once and warns', () {
      final r = _fill(
        '${_p('{{#l}}')}${sdt(templateParagraph(bookmarkAround(templateRun('{{a}}'), id: 3, name: 'm')))}'
        '${_p('{{/l}}')}${_p('end')}',
        data,
      );
      expect(_codes(r.warnings), <DocxWarningCode>[
        DocxWarningCode.templateRepeatDroppedAnnotation,
      ]);
      expect(texts(r.doc), <String>['a1', 'a2', 'a3']);
      expect(
        RegExp('<w:bookmarkStart').allMatches(_documentXml(r.doc)),
        hasLength(1),
      );
    });

    group('a cell keeps a paragraph at its end, past a control', () {
      final String table = _tbl(<String>[
        _tr(<String>[_tc(_p('t'))]),
      ]);
      final String section = '${_p('{{#no}}')}${_p('x')}${_p('{{/no}}')}';
      for (final (String what, String content, int blocks)
          in <(String, String, int)>[
            ('a control left with a table', sdt('$table$section'), 2),
            ('a control in a control', sdt(sdt('$table$section')), 2),
            ('a control left with a paragraph', sdt('${_p('y')}$section'), 1),
          ]) {
        test(what, () {
          final r = _fill(
            '${_tbl(<String>[
              _tr(<String>[_tc(content)]),
            ])}${_p('end')}',
            data,
          );
          final DocxDocument read = DocxDocument.open(r.doc.save().bytes);
          final DocxTableCell cell =
              (read.body.blocks.first as DocxTable).rows[0].cells[0];
          expect(cell.blocks, hasLength(blocks));
          if (blocks == 2) expect(cell.blocks.last, isA<DocxParagraph>());
        });
      }
    });

    test('a control left with marks alone gets a paragraph', () {
      final r = _fill(
        '${sdt('${_p('{{#no}}')}${_p('x')}${_p('{{/no}}')}'
        '<w:bookmarkStart w:id="3" w:name="m"/><w:bookmarkEnd w:id="3"/>')}'
        '${_p('end')}',
        data,
      );
      final DocxBlockContentControl control =
          r.doc.body.blocks.first as DocxBlockContentControl;
      expect(control.blocks.whereType<DocxParagraph>(), hasLength(1));
    });

    test('a header left with a table in a control gets a paragraph', () {
      final DocxDocument doc = DocxDocument.open(
        _bytes(
          _p('end'),
          header: sdt(
            '${_tbl(<String>[
              _tr(<String>[_tc(_p('t'))]),
            ])}${_p('{{#no}}')}${_p('x')}${_p('{{/no}}')}',
          ),
        ),
      );
      fillTemplate(doc, data, _turkish);
      final DocxDocument read = DocxDocument.open(doc.save().bytes);
      expect(read.sections.first.header.blocks.last, isA<DocxParagraph>());
    });

    test('many tags in an inline control fill about as fast as in the '
        'paragraph itself', () {
      // Each edit finds its inline in the list, in a control as in a
      // paragraph, so neither is linear; copying the control's whole list for
      // each edit made the control many times slower.
      final String runs = <String>[
        '{{#n}}',
        '{{',
        '.',
        '}} ',
        '{{/n}}',
      ].map(templateRun).join();
      final Map<String, Object?> data = <String, Object?>{
        'n': List<Object?>.generate(4000, (int i) => i),
      };
      int fill(String content) {
        final DocxDocument doc = DocxDocument.open(
          _bytes(templateParagraph(content)),
        );
        final Stopwatch watch = Stopwatch()..start();
        expect(fillTemplate(doc, data, _turkish), isEmpty);
        return watch.elapsedMicroseconds;
      }

      // A first run compiles the code, which would hide a slow control. Then
      // the shortest run of each counts, as another process may slow one.
      fill(runs);
      int? control;
      int? paragraph;
      double ratio = double.infinity;
      for (int attempt = 0; attempt < 3 && ratio > 5; attempt++) {
        final int p = fill(runs);
        final int c = fill(sdt(runs));
        paragraph = paragraph == null || p < paragraph ? p : paragraph;
        control = control == null || c < control ? c : control;
        ratio = control / paragraph;
      }
      expect(ratio, lessThanOrEqualTo(5));
    }, timeout: const Timeout(Duration(minutes: 3)));
  });

  for (final Object? shown in <Object?>[
    true,
    <Object?>[1, 2],
  ]) {
    test('sections that together remove every row of a table inside a section '
        'over those rows remove the table ($shown)', () {
      final Uint8List bytes = _bytes(
        '${_p('a')}${_tbl(<String>[
          _tr(<String>[_tc(_p('{{#o}}')), _tc(_p('{{#no}}x')), _tc(_p('{{/no}}'))]),
          _tr(<String>[_tc(_p('{{#no2}}y')), _tc(_p('{{/no2}}')), _tc(_p('{{/o}}'))]),
        ], columns: 3)}${_p('end {{v}}')}',
      );
      final DocxDocument doc = DocxDocument.open(bytes);
      final Uint8List before = doc.save().bytes;
      final filled = fillTemplateWithChanges(doc, <String, Object?>{
        'o': shown,
        'no': false,
        'no2': false,
        'v': 'v',
      }, _turkish);
      expect(filled.warnings, isEmpty);
      expect(_lines(doc), <String>['a', 'end v']);
      expect(_documentXml(doc), isNot(contains('<w:tbl>')));
      changeLogOf(doc).revertSet(filled.changes);
      expect(comparePackages(before, doc.save().bytes), isEmpty);
    });
  }

  test('sections that together remove a header table inside a section over its '
      'rows remove it, and the header keeps a paragraph', () {
    final DocxDocument doc = DocxDocument.open(
      _bytes(
        _p('end'),
        header: _tbl(<String>[
          _tr(<String>[
            _tc(_p('{{#o}}')),
            _tc(_p('{{#no}}x')),
            _tc(_p('{{/no}}')),
          ]),
          _tr(<String>[
            _tc(_p('{{#n}}y')),
            _tc(_p('{{/n}}')),
            _tc(_p('{{/o}}')),
          ]),
        ], columns: 3),
      ),
    );
    expect(
      fillTemplate(doc, <String, Object?>{
        'o': true,
        'no': false,
        'n': false,
      }, _turkish),
      isEmpty,
    );
    final DocxDocument read = DocxDocument.open(doc.save().bytes);
    expect(read.sections.first.header.blocks.single, isA<DocxParagraph>());
  });

  group('a removed section that holds every ordinary row of a table', () {
    String kept(String row) =>
        '<w:sdt><w:sdtPr/><w:sdtContent>$row</w:sdtContent></w:sdt>';
    final String row = _tr(<String>[_tc(_p('kept'))]);
    final List<String> section = <String>[
      _tr(<String>[_tc(_p('{{#no}}gone1'))]),
      _tr(<String>[_tc(_p('gone2{{/no}}'))]),
    ];
    const Map<String, Object?> no = <String, Object?>{'no': false};

    for (final (String what, List<String> rows) in <(String, List<String>)>[
      ('after it', <String>[...section, kept(row)]),
      ('before it', <String>[kept(row), ...section]),
      ('between its rows', <String>[section[0], kept(row), section[1]]),
      (
        'in a w:customXml',
        <String>[...section, '<w:customXml w:element="e">$row</w:customXml>'],
      ),
      ('in two controls', <String>[...section, kept(kept(row))]),
    ]) {
      test('leaves a row in a control $what', () {
        final String body = '${_p('a')}${_tbl(rows)}${_p('end')}';
        final r = _fill(body, no);
        expect(r.warnings, isEmpty);
        final String xml = _documentXml(r.doc);
        expect(RegExp('<w:tr>').allMatches(xml), hasLength(1));
        expect(xml, contains('kept'));
        expect(xml, isNot(contains('gone')));
        expect(_lines(r.doc), <String>['a', 'end']);
      });
    }

    test('is undone whole', () {
      final DocxDocument doc = DocxDocument.open(
        _bytes('${_tbl(<String>[...section, kept(row)])}${_p('end')}'),
      );
      final Uint8List before = doc.save().bytes;
      final changes = fillTemplateWithChanges(doc, no, _turkish).changes;
      expect(comparePackages(before, doc.save().bytes), isNotEmpty);
      changeLogOf(doc).revertSet(changes);
      expect(comparePackages(before, doc.save().bytes), isEmpty);
    });

    test('removes the table when what else it holds is no row', () {
      for (final String other in <String>[
        '<w:bookmarkStart w:id="3" w:name="m"/><w:bookmarkEnd w:id="3"/>',
        kept(''),
      ]) {
        final r = _fill(
          '${_p('a')}${_tbl(<String>[...section, other])}${_p('end')}',
          no,
        );
        expect(_documentXml(r.doc), isNot(contains('<w:tbl>')));
      }
    });
  });

  test('listing pairs sections', () {
    const String restart = '<w:vMerge w:val="restart"/>';
    const String continues = '<w:vMerge/>';
    final DocxDocument doc = DocxDocument.open(
      _bytes(
        '${_invoiceTable()}${_p('{{#x}}{{#y}}{{/x}}{{/y}}')}'
        '${_tbl(<String>[
          _tr(<String>[_tc(_p('top'), tcPr: restart)]),
          _tr(<String>[_tc(_p('{{#m}}'), tcPr: continues)]),
          _tr(<String>[_tc(_p('{{/m}}'))]),
        ])}${_p('son')}',
      ),
    );
    final List<DocxTemplateTag> tags = DocxTemplate.tagsOf(doc);
    DocxTemplateTag tag(String text) =>
        tags.firstWhere((DocxTemplateTag t) => t.text == text);
    expect(tag('{{#kalemler}}').problem, isNull);
    expect(tag('{{#kalemler}}').depth, 0);
    expect(tag('{{/kalemler}}').problem, isNull);
    expect(tag('{{aciklama}}').depth, 1);
    expect(tags[2].text, '{{tutar:#,##0.00 ₺}}');
    expect(tags[2].depth, 1);
    expect(tag('{{#x}}').problem, DocxWarningCode.templateSectionMalformed);
    expect(tag('{{/y}}').problem, DocxWarningCode.templateSectionMalformed);
    expect(tag('{{#m}}').problem, DocxWarningCode.templateSectionMalformed);
    expect(tag('{{/m}}').problem, DocxWarningCode.templateSectionMalformed);
  });
}
