/// The template benchmark: fill T3's invoice template with a 1,000-line
/// invoice, and fill one template 10,000 times, one document per record.
///
/// Not ported from Quds; written for jet_office (decision 0024, T3). It
/// records figures, it does not judge them (docs/benchmark.md, "DOCX template
/// figures"). The template is `t3InvoiceTemplate()`
/// (`test/docx/support/t3_documents.dart`), built in memory, so the VM and
/// Chrome fill the same template; each platform deflates its own output
/// (decision 0006).
///
/// * A 1,000-line invoice: `DocxTemplate(...)` (open the template and list
///   its tags), `fill` with `fillDocxInvoiceLines(1000)` (open a copy, fill,
///   save), then reopen the result and read every cell of the line table.
/// * 10,000 documents from one template: one `DocxTemplate`, 10,000 fills,
///   each a record with its own invoice number, customer and five lines;
///   time per document (mean, p50, p95) and in all, bytes written, memory
///   before and after. A second loop times `DocxDocument.open` of the
///   template alone, and a third the open with the body and the stories a
///   fill reads loaded, so the share of a fill spent opening its copy is
///   known: the design reopens the template for every fill unless this
///   shows the cost (spec §9 and §14).
///
/// Every fill awaits `EventLoopBreather.breathe()`, as Chrome runs every
/// suite on one thread. Run it with `dart test benchmark` and
/// `dart test -p chrome benchmark`; the quality gate does not.
@Tags(<String>['benchmark'])
@Timeout(Duration(minutes: 40))
library;

import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../test/docx/support/t3_documents.dart';
import '../test/support/event_loop.dart';
import '../tool/src/fill_data.dart';
import 'src/memory_probe.dart';

/// The lines of the large invoice.
const int _lines = 1000;

/// The documents filled from one template.
const int _documents = 10000;

/// The lines of each of those documents.
const int _recordLines = 5;

const DocxTemplateOptions _trTR = DocxTemplateOptions(
  locale: FormatLocale.trTR,
);

// A double 0.0 is the integer 0 on JavaScript only.
const bool _isWeb = identical(0, 0.0);

/// The record [i] of the many-documents run: [base] with its own invoice
/// number and customer.
Map<String, Object?> _record(
  Map<String, Object?> base,
  int i,
) => <String, Object?>{
  ...base,
  'fatura': <String, Object?>{'no': 'FTR-2026-${i.toString().padLeft(6, '0')}'},
  'musteri': <String, Object?>{
    'ad': 'Müşteri $i',
    'adres': 'Örnek Sokak No: ${i % 200 + 1}, Konak / İzmir',
    'vergi_no': (1000000000 + i).toString(),
  },
};

/// The value at the fraction [q] of [sorted], by the nearest rank.
int _quantile(List<int> sorted, double q) =>
    sorted[((sorted.length * q).ceil() - 1).clamp(0, sorted.length - 1)];

String _ms(int micros) => (micros / 1000).toStringAsFixed(2);

void main() {
  final MemoryProbe memory = currentProbe();
  final MemoryProbe peakProbe = probe();
  const String platform = _isWeb ? 'chrome' : 'vm';

  void line(String text) {
    // ignore: avoid_print
    print('$platform | $text');
  }

  String memoryNow() =>
      '${memory.unit} ${memory.sample() ?? 'n/a'} | '
      '${peakProbe.unit} ${peakProbe.sample() ?? 'n/a'}';

  /// Runs [body] once, timed, and prints its time and memory.
  T phase<T>(String name, T Function() body) {
    final String before = memoryNow();
    final Stopwatch watch = Stopwatch()..start();
    final T result = body();
    watch.stop();
    line(
      'phase | $name | ${_ms(watch.elapsedMicroseconds)} ms | before '
      '$before | after ${memoryNow()}',
    );
    return result;
  }

  test('a 1,000-line invoice', () {
    final Uint8List bytes = t3InvoiceTemplate();
    final Map<String, Object?> data = fillDocxInvoiceLines(_lines);
    line('input | template ${bytes.length} bytes | $_lines lines');

    final DocxTemplate template = phase(
      'open the template and list its tags',
      () => DocxTemplate(bytes)..tags,
    );
    line('tags | ${template.tags.length}');
    final DocxResult result = phase(
      'fill (open a copy, fill, save)',
      () => template.fill(data, options: _trTR),
    );
    expect(result.warnings, isEmpty);
    line('output | filled file ${result.bytes.length} bytes');

    final (int rows, int characters) = phase(
      'reopen and read every cell of the line table',
      () {
        final DocxDocument doc = DocxDocument.open(result.bytes);
        final DocxTable table = doc.body.blocks.whereType<DocxTable>().single;
        int characters = 0;
        for (final DocxTableRow row in table.rows) {
          for (final DocxTableCell cell in row.cells) {
            characters += cell.text.length;
          }
        }
        return (table.rows.length, characters);
      },
    );
    line('read back | $rows rows | $characters characters');
    // The header row, a row per line, the three totals rows.
    expect(rows, 1 + _lines + 3);
  });

  test('10,000 documents from one template', () async {
    final Uint8List bytes = t3InvoiceTemplate();
    final DocxTemplate template = DocxTemplate(bytes);
    final Map<String, Object?> base = fillDocxInvoiceLines(_recordLines);
    final EventLoopBreather breather = EventLoopBreather();
    line(
      'input | template ${bytes.length} bytes | $_documents documents of '
      '$_recordLines lines',
    );

    final String before = memoryNow();
    final List<int> fills = <int>[];
    int written = 0;
    final Stopwatch all = Stopwatch()..start();
    for (int i = 1; i <= _documents; i++) {
      final Map<String, Object?> record = _record(base, i);
      final Stopwatch watch = Stopwatch()..start();
      final DocxResult result = template.fill(record, options: _trTR);
      watch.stop();
      fills.add(watch.elapsedMicroseconds);
      written += result.bytes.length;
      if (i == 1) expect(result.warnings, isEmpty);
      // Chrome runs every suite on this thread: give the others a turn.
      await breather.breathe();
    }
    all.stop();
    final int total = fills.fold(0, (int a, int b) => a + b);
    final List<int> sorted = List<int>.of(fills)..sort();
    line(
      'fills | $_documents | in all ${_ms(all.elapsedMicroseconds)} ms '
      '(fills alone ${_ms(total)} ms) | mean ${_ms(total ~/ _documents)} ms | '
      'p50 ${_ms(_quantile(sorted, 0.5))} ms | p95 '
      '${_ms(_quantile(sorted, 0.95))} ms | written $written bytes',
    );
    line('memory | before $before | after ${memoryNow()}');

    int opens = 0;
    for (int i = 0; i < _documents; i++) {
      final Stopwatch watch = Stopwatch()..start();
      DocxDocument.open(bytes);
      watch.stop();
      opens += watch.elapsedMicroseconds;
      await breather.breathe();
    }
    int loads = 0;
    for (int i = 0; i < _documents; i++) {
      final Stopwatch watch = Stopwatch()..start();
      final DocxDocument doc = DocxDocument.open(bytes);
      doc.body.blocks.length;
      for (final DocxSection section in doc.sections) {
        section.header.blocks.length;
        section.footer.blocks.length;
      }
      watch.stop();
      loads += watch.elapsedMicroseconds;
      await breather.breathe();
    }
    line(
      'open the copy | open alone mean ${_ms(opens ~/ _documents)} ms, '
      '${(100 * opens / total).toStringAsFixed(1)}% of a fill | open and load '
      'the body and stories mean ${_ms(loads ~/ _documents)} ms, '
      '${(100 * loads / total).toStringAsFixed(1)}% of a fill',
    );
    // The benchmark tag's 10 minutes (dart_test.yaml) wins over the
    // library's annotation; with the pictures the VM's loops can pass it.
  }, timeout: const Timeout(Duration(minutes: 40)));
}
