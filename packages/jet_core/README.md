# jet_core

The number format engine of the jet packages, in pure Dart. It shows a value as
Excel for Mac does: it applies a number format code, in the region's separators,
names and words, and gives back the text with its parts and its colour. It has
no dependencies, knows no file format and runs on the web, desktop, mobile and
server alike.

```
dart pub add jet_core
```

```dart
final NumberFormatter formatter = NumberFormatter();
final FormattedValue shown = formatter.format(
  FormatDecimal('-1234.5'),
  numberFormat: '#,##0.00;(#,##0.00)',
);
print(shown.text); // (1,234.50)

final NumberFormatter german = NumberFormatter(locale: FormatLocale.deDE);
print(german.format(46323, numberFormat: 'dddd, d. mmmm yyyy').text);
// Mittwoch, 28. Oktober 2026
```

`format` takes a `FormatDecimal`, a `num`, a `DateTime`, a `Duration`, a
`String`, a `bool`, a `FormatErrorValue` or `null`. It never throws for any
format code; a code it cannot read shows the value as `General` and says so in
`FormattedValue.warning`.

Three locales are built in: `FormatLocale.enUS`, `deDE` and `trTR`. The engine
is checked against Excel's own output in each; the rules, and what differs on
purpose, are in
[number-format.md](https://github.com/a-urel/jet-office/blob/main/packages/jet_core/docs/number-format.md).

## Versions

Below 1.0.0 the second number is the one that may break: it goes up when the
same value, code, locale and date system give another text, part, colour or
warning (a fix of a wrong text too), when the public API breaks and when the
lowest Dart SDK goes up. A patch does none of that, so with `^0.1.0` no
formatted text changes.

## More

`jet_core` holds what two families of packages share, and today that is this
engine; [decision 0001](https://github.com/a-urel/jet-office/blob/main/packages/jet_core/docs/decisions/0001-jet-core-holds-what-the-families-share.md)
says why. `jet_charts_core` writes its axis and data labels with it.

Apache License 2.0, see [LICENSE](LICENSE).
