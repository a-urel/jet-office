/// Prints what `NumberFormatter` gives for a fixed set of cases, one line each,
/// so two versions of the package can be compared.
///
/// ```bash
/// dart run tool/dump_output.dart
/// ```
///
/// The cases are `formatFuzzCases` (`test/format/support/fuzz.dart`), seeds 1
/// to 10 with 2,000 each, and every number format id from 0 to 170, given
/// without a code, for a few values in each locale and date system. A line
/// holds the case with its code and value, then the text, parts, colour,
/// overflow and warning of the result, or the type of the error thrown.
///
/// The fuzz corpus takes the built-in codes from the library, so a changed one
/// gives other cases from there on: the code in each line shows it.
///
/// `tool/release_compare.sh` at the repository's root runs the last release's
/// copy of this file with the old and the new `lib/` (decision 0031, point
/// 5). It imports the public library and test support only, so a refactor of
/// `lib/src/` does not stop it, and it reads every field itself: a changed
/// `toString` is no changed output.
library;

import 'dart:convert';
import 'dart:io';

import 'package:jet_core/jet_core.dart';

import '../test/format/support/fuzz.dart';

Future<void> main() async {
  final StringBuffer out = StringBuffer();
  for (int seed = 1; seed <= 10; seed++) {
    final FormatFuzzFormatters formatters = FormatFuzzFormatters();
    for (final FormatFuzzCase c in formatFuzzCases(seed, 2000)) {
      final String result = _result(
        () => formatters
            .of(c)
            .format(
              c.value,
              numberFormat: c.code,
              generalWidth: c.generalWidth,
            ),
      );
      out.writeln(
        'seed $seed case ${c.index} ${jsonEncode(c.code)} '
        '${jsonEncode(describeFuzzValue(c.value))} width ${c.generalWidth} '
        '${describeFuzzSettings(c)}: $result',
      );
    }
  }
  for (final (int l, FormatLocale locale) in formatFuzzLocales.indexed) {
    for (final bool date1904 in <bool>[false, true]) {
      final NumberFormatter formatter = NumberFormatter(
        locale: locale,
        date1904: date1904,
      );
      for (int id = 0; id <= 170; id++) {
        for (final Object? value in _idValues) {
          out.writeln(
            'id $id ${describeFuzzValue(value)} locale $l '
            '${date1904 ? 1904 : 1900}: '
            '${_result(() => formatter.format(value, numberFormatId: id))}',
          );
        }
      }
    }
  }
  stdout.write(out);
  await stdout.flush();
}

/// The values shown with each number format id.
final List<Object?> _idValues = <Object?>[
  0,
  1234.567,
  -1234.567,
  0.256,
  45000.75,
  true,
  'text',
  DateTime.utc(2026, 3, 9, 14, 5, 7),
  const Duration(hours: 30, minutes: 5, seconds: 7),
];

/// What [format] gives, on one line.
String _result(FormattedValue Function() format) {
  final FormattedValue v;
  try {
    v = format();
  } on Object catch (e) {
    return 'threw ${e.runtimeType}';
  }
  final FormatColor? color = v.color;
  return 'text=${jsonEncode(v.text)} parts=${v.parts.map(_part).join('+')} '
      'color=${color == null ? '-' : 'rgb ${color.rgb} index ${color.index}'} '
      'overflow=${v.overflow} warning=${v.warning?.name ?? '-'}';
}

String _part(FormatPart part) => switch (part) {
  FormatText(:final String text) => 'text${jsonEncode(text)}',
  FormatPadding(:final String char) => 'padding${jsonEncode(char)}',
  FormatFill(:final String char) => 'fill${jsonEncode(char)}',
};
