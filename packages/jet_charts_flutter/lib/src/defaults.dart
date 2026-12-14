/// `JetChartDefaults`: the theme, locale, strings and font fallback the
/// charts under it take unless they set their own.
library;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';
import 'package:jet_charts_core/jet_charts_core.dart';
import 'package:jet_core/jet_core.dart';

import 'strings.dart';

/// The values every `JetChart` under it takes when it does not set its own:
/// an app's chart theme, locale, strings and font fallback, set once for a
/// page or the whole app.
///
/// A chart's own value wins, then the nearest scope's, then the chart's
/// default (`ChartTheme.office`, `FormatLocale.enUS`, `JetChartStrings.en`
/// and Flutter's own fallback). A value a scope leaves `null` is the
/// enclosing scope's, so an inner scope can change the theme alone:
///
/// ```dart
/// JetChartDefaults(
///   theme: appChartTheme,
///   locale: FormatLocale.trTR,
///   strings: JetChartStrings.tr,
///   child: Dashboard(),
/// )
/// ```
///
/// When a scope's values change (dark mode, another language), the charts
/// under it lay out again at once, without animation, as when their own
/// values change. The scope carries values only: each chart keeps its own
/// text measurer, as sharing one saved no memory on a page of charts
/// (decision 0029, point 7).
final class JetChartDefaults extends StatelessWidget {
  /// Creates a scope of chart defaults over [child].
  const JetChartDefaults({
    super.key,
    this.theme,
    this.locale,
    this.strings,
    this.fontFamilyFallback,
    required this.child,
  });

  /// The look of the charts that set none, or `null` for the enclosing
  /// scope's.
  final ChartTheme? theme;

  /// The locale of the charts that set none, or `null` for the enclosing
  /// scope's.
  final FormatLocale? locale;

  /// The texts of the charts that set none, or `null` for the enclosing
  /// scope's.
  final JetChartStrings? strings;

  /// The font fallback of the charts that set none, or `null` for the
  /// enclosing scope's.
  final List<String>? fontFamilyFallback;

  /// The subtree whose charts take these defaults.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ChartDefaultValues? outer = chartDefaultsOf(context);
    return _DefaultsScope(
      values: ChartDefaultValues(
        theme: theme ?? outer?.theme,
        locale: locale ?? outer?.locale,
        strings: strings ?? outer?.strings,
        fontFamilyFallback: fontFamilyFallback ?? outer?.fontFamilyFallback,
      ),
      child: child,
    );
  }
}

/// The defaults in force at a place in the tree: a scope's values merged
/// with its enclosing scopes'. Not exported.
@immutable
final class ChartDefaultValues {
  /// Creates the merged values.
  const ChartDefaultValues({
    this.theme,
    this.locale,
    this.strings,
    this.fontFamilyFallback,
  });

  /// See [JetChartDefaults.theme].
  final ChartTheme? theme;

  /// See [JetChartDefaults.locale].
  final FormatLocale? locale;

  /// See [JetChartDefaults.strings].
  final JetChartStrings? strings;

  /// See [JetChartDefaults.fontFamilyFallback].
  final List<String>? fontFamilyFallback;

  @override
  bool operator ==(Object other) =>
      other is ChartDefaultValues &&
      theme == other.theme &&
      locale == other.locale &&
      strings == other.strings &&
      listEquals(fontFamilyFallback, other.fontFamilyFallback);

  @override
  int get hashCode => Object.hash(
    theme,
    locale,
    strings,
    fontFamilyFallback == null ? null : Object.hashAll(fontFamilyFallback!),
  );
}

/// The defaults of the nearest [JetChartDefaults] above [context], or `null`
/// when there is none; [context] rebuilds when they change. Not exported.
ChartDefaultValues? chartDefaultsOf(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<_DefaultsScope>()?.values;

final class _DefaultsScope extends InheritedWidget {
  const _DefaultsScope({required this.values, required super.child});

  final ChartDefaultValues values;

  @override
  bool updateShouldNotify(_DefaultsScope oldWidget) =>
      values != oldWidget.values;
}
