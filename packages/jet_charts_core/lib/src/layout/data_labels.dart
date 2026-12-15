/// Data labels: the value of each point, placed without overlap.
///
/// A label takes the first of its candidate places that lies where that place
/// allows (see [placeDataLabels]), keeps the minimum text gap from every text
/// already drawn (axis labels, titles, the legend) and every label already
/// placed, stays off the legend's rectangle and shares no area with a bar,
/// marker or line other than its own bar (`findOverlaps`'s rule; area fills
/// do not count, and a label on an area fill is drawn to read on it). Labels
/// are placed in series order, then category order, so an earlier one wins a
/// place. A label with no such place is hidden.
library;

import 'dart:math' as math;

import 'package:jet_core/jet_core.dart';

import '../model/chart.dart';
import '../model/chart_kind.dart';
import '../scale/value_scale.dart';
import '../theme/chart_color.dart';
import '../theme/chart_theme.dart';
import 'axis_layout.dart';
import 'chart_ids.dart' as ids;
import 'geometry.dart';
import 'marks.dart';
import 'overlap.dart';
import 'primitives.dart';
import 'resolve.dart';
import 'scatter_layout.dart' show ScatterAxis;
import 'text_measurer.dart';

/// The data labels that were placed, and the texts that were not.
final class DataLabelPlacement {
  /// Creates a placement of [primitives] and [hidden].
  const DataLabelPlacement(this.primitives, this.hidden);

  /// The placed labels, in series then category order.
  final List<TextPrimitive> primitives;

  /// The id and full text of each label that found no place.
  final List<(String, String)> hidden;
}

/// The id and text of every data label [chart] asks for, in series then
/// category order: one per value that is not missing.
///
/// A label's number format code is the data labels' code, else its series',
/// else `General`.
List<(String, String)> dataLabelTexts(
  Chart chart,
  ResolvedChart resolved,
  NumberFormatter formatter,
) {
  if (!chart.dataLabels.visible) {
    return const <(String, String)>[];
  }
  return <(String, String)>[
    for (int s = 0; s < resolved.values.length; s++)
      for (int c = 0; c < resolved.values[s].length; c++)
        if (resolved.values[s][c] != null)
          (
            ids.dataLabelId(s, c),
            formatTick(
              resolved.values[s][c]!,
              chart.dataLabels.formatCode ??
                  (s < chart.series.length
                      ? chart.series[s].formatCode
                      : null) ??
                  'General',
              formatter,
            ),
          ),
  ];
}

/// Places the data labels of [chart] on [plot], clear of the texts, the
/// legend and the marks of [existing].
///
/// A clustered column or bar label tries outside end, then inside end; a
/// stacked one only the centre of its bar. Outside end may leave the plot
/// but not [area] (the chart's area inside its padding), as Excel's label of
/// a bar that reaches the axis' maximum sits above the plot; a label inside a
/// bar must lie wholly inside the bar's visible part, and its colour reads
/// against the bar's (`insideLabelStyle`): white on a dark bar in the Office
/// theme, else the theme's data label colour. A line label tries above, below,
/// right, then left of its point; a scatter label (its anchor needs the
/// [scatterAxis]) right of its marker, where Excel draws it, then above, left
/// and below; an area label is centred
/// on the column under its point, halfway between the point and the area's
/// base, and moved inward, no further than needed, where that leaves the plot
/// (the first and last points of an area sit on the plot's edges); all three
/// must lie inside the plot. An area label is drawn by the rule of a label inside
/// a bar, on the colour of the fill under it: its own series' when the chart
/// is stacked, else the topmost area painted under the label's centre (the
/// last series whose area holds it), its own when none does. Nothing is
/// placed unless the chart asks for data labels.
///
/// Each label follows the kind its series is drawn as
/// (`ResolvedChart.seriesKinds`) and its series' grouping, so in a
/// combination chart a column's label goes as a column chart's and a line's
/// as a line chart's; a series on the secondary value axis is placed on
/// [secondaryScale].
DataLabelPlacement placeDataLabels({
  required Chart chart,
  required ResolvedChart resolved,
  required ChartTheme theme,
  required TextMeasurer measurer,
  required NumberFormatter formatter,
  required ChartRect plot,
  required ChartRect area,
  required ValueScale scale,
  required List<ChartPrimitive> existing,
  ScatterAxis? scatterAxis,
  ValueScale? secondaryScale,
}) {
  final List<(String, String)> texts = dataLabelTexts(
    chart,
    resolved,
    formatter,
  );
  if (texts.isEmpty) {
    return const DataLabelPlacement(<TextPrimitive>[], <(String, String)>[]);
  }
  final Map<String, String> textById = <String, String>{
    for (final (String, String) t in texts) t.$1: t.$2,
  };
  final Map<String, MarkAnchor> anchors = <String, MarkAnchor>{
    for (final MarkAnchor a in layoutAnchors(
      chart,
      resolved,
      theme,
      plot,
      scale,
      scatterAxis: scatterAxis,
      secondaryScale: secondaryScale,
    ))
      ids.dataLabelId(a.series, a.category): a,
  };
  // The texts already drawn, the legend's rectangle (as a text no label may
  // enter) and, as they are placed, the labels.
  final BoxGrid<TextPrimitive> taken = BoxGrid<TextPrimitive>();
  for (final ChartPrimitive p in _flat(existing)) {
    if (p is TextPrimitive) {
      taken.add(p, p.bounds);
    } else if (p is RectPrimitive && p.id == ids.legend) {
      taken.add(TextPrimitive(p.id, '', p.rect, theme.dataLabels), p.rect);
    }
  }
  // The areas, in paint order, for the colour under an area label.
  final List<PathPrimitive> areas = <PathPrimitive>[
    for (final ChartPrimitive p in _flat(existing))
      if (p is PathPrimitive &&
          p.fill != null &&
          p.id.startsWith(ids.seriesPrefix) &&
          p.id.endsWith('/area'))
        p,
  ];
  final BoxGrid<LaidMark> marks = BoxGrid<LaidMark>();
  for (final LaidMark m in laidMarks(existing)) {
    if (m.box != null) {
      marks.add(m, m.box!);
    }
  }
  final bool bar = chart.kind == ChartKind.bar;
  final double crossing = crossingValue(scale);
  final double secondaryCrossing = crossingValue(secondaryScale ?? scale);
  final double gap = theme.spacing.labelGap;
  final double apart = theme.spacing.minTextGap;
  final List<TextPrimitive> placed = <TextPrimitive>[];
  final List<(String, String)> hidden = <(String, String)>[];
  for (final (String, String) t in texts) {
    final MarkAnchor? anchor = anchors[t.$1];
    final ChartSize size = measurer.measure(t.$2, theme.dataLabels);
    TextPrimitive? chosen;
    if (anchor != null) {
      final double value = _valueOf(resolved, anchor);
      final ChartKind kind = resolved.kindOf(anchor.series);
      final bool stacked =
          resolved.groupingOf(anchor.series) != ChartGrouping.clustered;
      for (final _Candidate place in _candidates(
        kind,
        anchor,
        size,
        plot,
        stacked: stacked,
        bar: bar,
        negative:
            value <
            (resolved.isSecondary(anchor.series)
                ? secondaryCrossing
                : crossing),
        gap: gap,
        markerGap: gap + theme.markerSize / 2,
        sideGap: kind == ChartKind.scatter
            ? theme.spacing.scatterLabelGap + theme.markerSize / 2
            : gap + theme.markerSize / 2 + apart,
      )) {
        final ChartRect candidate = place.rect;
        final ChartRect bounds = switch (place.where) {
          _Where.outside => area,
          _Where.inside => _visible(_square(anchor), plot),
          _Where.plot => plot,
        };
        if (!bounds.contains(candidate)) {
          continue;
        }
        final ChartTextStyle style = switch (place.where) {
          _Where.inside => insideLabelStyle(
            theme.dataLabels,
            theme.background,
            resolved.colorAt(anchor.series, anchor.category),
          ),
          _ when kind == ChartKind.area => insideLabelStyle(
            theme.dataLabels,
            theme.background,
            stacked
                ? resolved.colors[anchor.series]
                : _fillUnder(candidate, areas) ??
                      resolved.colors[anchor.series],
          ),
          _ => theme.dataLabels,
        };
        final TextPrimitive label = TextPrimitive(t.$1, t.$2, candidate, style);
        if (marks.any(label.bounds, (LaidMark m) {
          layoutCheckCounter?.checks++;
          return !isOwnMark(t.$1, m.mark.id) && textOverlapsMark(label, m);
        })) {
          continue;
        }
        final TextPrimitive probe = TextPrimitive(
          t.$1,
          t.$2,
          ChartRect(
            candidate.left - apart,
            candidate.top - apart,
            candidate.width + 2 * apart,
            candidate.height + 2 * apart,
          ),
          theme.dataLabels,
        );
        if (taken.any(probe.bounds, (TextPrimitive o) {
          layoutCheckCounter?.checks++;
          return textsOverlap(probe, o);
        })) {
          continue;
        }
        chosen = label;
        break;
      }
    }
    if (chosen == null) {
      hidden.add((t.$1, textById[t.$1]!));
    } else {
      placed.add(chosen);
      taken.add(chosen, chosen.bounds);
    }
  }
  return DataLabelPlacement(placed, hidden);
}

/// The part of [a]'s bar a label inside it may take: the bar less its
/// rounded end, so the label never reaches into a rounded corner.
ChartRect _square(MarkAnchor a) {
  final ChartRect r = a.bar!;
  final double k = a.cornerRadius;
  final ChartCorners c = a.corners;
  if (!(k > 0)) {
    return r;
  }
  final double top = c.topLeft || c.topRight ? k : 0;
  final double bottom = c.bottomLeft || c.bottomRight ? k : 0;
  final double left = c.topLeft && c.bottomLeft ? k : 0;
  final double right = c.topRight && c.bottomRight ? k : 0;
  // A bar rounded at its top or bottom end is cut there; one rounded at its
  // left or right end there.
  final bool vertical = left == 0 && right == 0;
  return vertical
      ? ChartRect(
          r.left,
          r.top + top,
          r.width,
          math.max(0, r.height - top - bottom),
        )
      : ChartRect(
          r.left + left,
          r.top,
          math.max(0, r.width - left - right),
          r.height,
        );
}

double _valueOf(ResolvedChart resolved, MarkAnchor a) =>
    resolved.values[a.series][a.category] ?? 0;

Iterable<ChartPrimitive> _flat(List<ChartPrimitive> list) sync* {
  for (final ChartPrimitive p in list) {
    yield p;
    if (p is ClipPrimitive) {
      yield* _flat(p.children);
    }
  }
}

/// The fill of the last of [areas] (in paint order) that holds the centre of
/// [label], or `null` when none does.
ChartColor? _fillUnder(ChartRect label, List<PathPrimitive> areas) {
  final ChartPoint c = ChartPoint(
    label.left + label.width / 2,
    label.top + label.height / 2,
  );
  for (int i = areas.length - 1; i >= 0; i--) {
    if (_holds(areas[i].points, c)) {
      return areas[i].fill;
    }
  }
  return null;
}

/// Whether [p] lies inside [polygon], by the even-odd rule.
bool _holds(List<ChartPoint> polygon, ChartPoint p) {
  bool inside = false;
  for (int i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    final ChartPoint a = polygon[i];
    final ChartPoint b = polygon[j];
    if ((a.y > p.y) != (b.y > p.y) &&
        p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x) {
      inside = !inside;
    }
  }
  return inside;
}

/// [rect] moved, no further than needed, to lie inside [bounds] on each axis
/// where it is no longer than [bounds] there; unmoved on an axis where it is.
ChartRect _shiftInto(ChartRect rect, ChartRect bounds) {
  double into(double start, double length, double from, double span) =>
      length > span ? start : start.clamp(from, from + span - length);
  return ChartRect(
    into(rect.left, rect.width, bounds.left, bounds.width),
    into(rect.top, rect.height, bounds.top, bounds.height),
    rect.width,
    rect.height,
  );
}

/// The style of a label drawn inside a bar, a slice or an area of the colour
/// [fill], in a chart of the background [background].
///
/// The label takes one of two colours, [style]'s own and [background]: the
/// lighter of the two on a fill whose relative luminance is below 0.5, else
/// the darker, unless that one reads below 3:1 against [fill] (WCAG 2's
/// contrast ratio) and the other reads better, which then wins. In the Office
/// theme that is white on a dark fill and the theme's dark grey on a light
/// one; in a dark theme the background colour on a light fill. [style] is
/// returned as it is when its own colour wins; the background is taken by its
/// RGB value.
ChartTextStyle insideLabelStyle(
  ChartTextStyle style,
  ChartColor background,
  ChartColor fill,
) {
  final double f = relativeLuminance(fill.rgb);
  final double own = relativeLuminance(style.color.rgb);
  final double back = relativeLuminance(background.rgb);
  final bool ownIsLighter = own >= back;
  bool useOwn = (f < 0.5) == ownIsLighter;
  final double preferred = contrastRatio(f, useOwn ? own : back);
  final double other = contrastRatio(f, useOwn ? back : own);
  if (preferred < 3 && other > preferred) {
    useOwn = !useOwn;
  }
  return useOwn ? style : style.copyWith(color: ChartColor.rgb(background.rgb));
}

/// WCAG 2's contrast ratio of two relative luminances [a] and [b], from 1 to
/// 21.
double contrastRatio(double a, double b) =>
    a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05);

/// The relative luminance of the colour [rgb] (`0xRRGGBB`), from 0 (black)
/// to 1 (white), as WCAG 2 defines it for sRGB.
double relativeLuminance(int rgb) {
  double channel(int shift) {
    final double c = ((rgb >> shift) & 0xFF) / 255;
    return c <= 0.04045
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0);
}

/// Where a candidate place must lie.
enum _Where {
  /// Inside the chart's area: a column or bar label outside its bar's end.
  outside,

  /// Inside the visible part of its bar.
  inside,

  /// Inside the plot: a line, scatter or area label.
  plot,
}

/// A place to try for a label, and where it must lie.
typedef _Candidate = ({ChartRect rect, _Where where});

/// The places to try for a label of [size], in order.
///
/// A line or scatter label is [markerGap] from its point above or below it
/// and [sideGap] beside it. A line's [sideGap] is a minimum text gap more, so
/// that a label beside a point is not a hair's breadth from one above or
/// below it; a scatter chart's is Excel's (`ChartSpacing.scatterLabelGap`).
List<_Candidate> _candidates(
  ChartKind kind,
  MarkAnchor anchor,
  ChartSize size,
  ChartRect plot, {
  required bool stacked,
  required bool bar,
  required bool negative,
  required double gap,
  required double markerGap,
  required double sideGap,
}) {
  final double w = size.width;
  final double h = size.height;
  ChartRect around(double cx, double cy) =>
      ChartRect(cx - w / 2, cy - h / 2, w, h);
  _Candidate outside(ChartRect rect) => (rect: rect, where: _Where.outside);
  _Candidate inside(ChartRect rect) => (rect: rect, where: _Where.inside);
  _Candidate inPlot(ChartRect rect) => (rect: rect, where: _Where.plot);
  switch (kind) {
    case ChartKind.column:
    case ChartKind.bar:
      final ChartRect r = _visible(anchor.bar!, plot);
      final double cx = r.left + r.width / 2;
      final double cy = r.top + r.height / 2;
      if (stacked) {
        return <_Candidate>[inside(around(cx, cy))];
      }
      if (bar) {
        return negative
            ? <_Candidate>[
                outside(ChartRect(r.left - gap - w, cy - h / 2, w, h)),
                inside(ChartRect(r.left + gap, cy - h / 2, w, h)),
              ]
            : <_Candidate>[
                outside(ChartRect(r.right + gap, cy - h / 2, w, h)),
                inside(ChartRect(r.right - gap - w, cy - h / 2, w, h)),
              ];
      }
      return negative
          ? <_Candidate>[
              outside(ChartRect(cx - w / 2, r.bottom + gap, w, h)),
              inside(ChartRect(cx - w / 2, r.bottom - gap - h, w, h)),
            ]
          : <_Candidate>[
              outside(ChartRect(cx - w / 2, r.top - gap - h, w, h)),
              inside(ChartRect(cx - w / 2, r.top + gap, w, h)),
            ];
    case ChartKind.scatter:
      final ChartPoint p = anchor.point!;
      return <_Candidate>[
        inPlot(ChartRect(p.x + sideGap, p.y - h / 2, w, h)),
        inPlot(ChartRect(p.x - w / 2, p.y - markerGap - h, w, h)),
        inPlot(ChartRect(p.x - sideGap - w, p.y - h / 2, w, h)),
        inPlot(ChartRect(p.x - w / 2, p.y + markerGap, w, h)),
      ];
    case ChartKind.line:
      final ChartPoint p = anchor.point!;
      return <_Candidate>[
        inPlot(ChartRect(p.x - w / 2, p.y - markerGap - h, w, h)),
        inPlot(ChartRect(p.x - w / 2, p.y + markerGap, w, h)),
        inPlot(ChartRect(p.x + sideGap, p.y - h / 2, w, h)),
        inPlot(ChartRect(p.x - sideGap - w, p.y - h / 2, w, h)),
      ];
    case ChartKind.area:
      final ChartPoint p = anchor.point!;
      final ChartPoint b = anchor.base!;
      return <_Candidate>[
        inPlot(_shiftInto(around((p.x + b.x) / 2, (p.y + b.y) / 2), plot)),
      ];
    default:
      return const <_Candidate>[];
  }
}

/// The part of [bar] inside [plot]; where they share nothing, a rectangle
/// with no area on [bar]'s nearest edge (which no label fits in).
ChartRect _visible(ChartRect bar, ChartRect plot) {
  final double left = math.min(math.max(bar.left, plot.left), plot.right);
  final double top = math.min(math.max(bar.top, plot.top), plot.bottom);
  final double right = math.max(math.min(bar.right, plot.right), left);
  final double bottom = math.max(math.min(bar.bottom, plot.bottom), top);
  return ChartRect(left, top, right - left, bottom - top);
}
