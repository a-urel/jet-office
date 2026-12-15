// ignore_for_file: avoid_print
// Shows a number and a date as Excel does.
import 'package:jet_core/jet_core.dart';

void main() {
  final NumberFormatter formatter = NumberFormatter();
  final FormattedValue shown = formatter.format(
    FormatDecimal('-1234.5'),
    numberFormat: '#,##0.00;(#,##0.00)',
  );
  print(shown.text); // (1,234.50)

  final NumberFormatter german = NumberFormatter(locale: FormatLocale.deDE);
  print(german.format(46323, numberFormat: 'dddd, d. mmmm yyyy').text);
  // Mittwoch, 28. Oktober 2026
}
