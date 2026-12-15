# Changelog

## 0.1.0

First release: the number format engine.

- `NumberFormatter` applies a number format code to a number, a date, a
  duration, a text, a boolean or an error value as Excel for Mac does, in
  English, German or Turkish (`FormatLocale.enUS`, `deDE`, `trTR`) and in both
  date systems. It throws for no format code.
- `FormattedValue` holds the text, its parts (`FormatText`, `FormatPadding`,
  `FormatFill`), its `FormatColor` and a `FormatWarning` for what could not be
  shown as Excel does.
- `FormatDecimal`, an exact decimal, and `FormatErrorValue`, an Excel error.
- For file libraries: `classifyFormatCode` with `FormatKind`, and
  `builtinNumberFormatCode`.
