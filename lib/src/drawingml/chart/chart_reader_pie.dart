/// The pie and doughnut groups of a chart part read back: the slice colours,
/// the hole size and the labels.
///
/// Not ported from Quds; written for jet_office.
///
/// A part of `chart_reader.dart`, kept apart only to keep that file readable:
/// these are members of its reader, through a private extension.
///
/// A pie has no axes, so its typed form carries `DrawingChartIds`' default
/// axis ids, which the writer checks but does not write: a pie written with
/// other axis ids reads back with the defaults.
///
/// The data labels' `minShare` is read from the deleted point labels
/// (decision 0029, point 4): no delete gives 0; otherwise the smallest
/// labelled share over all series, when every deleted share is below it,
/// or 1 when every label is deleted. The typed check then proves that
/// writing it gives the same deletes; a part where it does not is a view.
/// `minShare` thus round-trips as its deletes, not always as its value.
part of 'chart_reader.dart';

/// The hole size a doughnut reads with when its `c:holeSize` is missing, not
/// a number or outside the 10 to 90 `Chart` holds: `Chart`'s default.
const double _defaultHoleSize = 75;

extension _PieReading on _ChartReader {
  /// The [Chart] and typed form of a pie or doughnut [group] of [kind].
  DrawingChartRead _readPie(
    Uint8List bytes,
    ChartKind kind,
    _Node group,
    List<ChartSeries> series,
    List<_Node> seriesNodes,
    _Node? titleNode,
    String? titleText,
  ) {
    final ChartDataLabels labels = _pieDataLabels(group, seriesNodes);
    final Chart chart = Chart(
      kind: kind,
      series: series,
      title: titleText == null ? null : ChartTitle(text: titleText),
      legend: _ChartReader._legend(chartNode.child('legend')),
      dataLabels: labels.visible
          ? labels.copyWith(minShare: _minShare(series, seriesNodes))
          : labels,
      holeSizePercent: kind == ChartKind.donut
          ? _holeSize(group.child('holeSize'))
          : _defaultHoleSize,
    );
    final DrawingChartSpace? typed = _slicesWritten(series, seriesNodes)
        ? _typed(
            bytes,
            chart,
            seriesNodes,
            autoTitle: titleNode != null && titleText == null,
          )
        : null;
    return DrawingChartRead(
      chart,
      typed,
      List<DrawingChartIssue>.unmodifiable(issues),
    );
  }

  /// Whether each of [seriesNodes] holds a `c:dPt` for every value of its
  /// series in [series], as the writer writes one per slice. A part that
  /// does not cannot be its typed form's, so the typed check, which would
  /// write a slice for each of up to a million points a `c:ptCount` gives,
  /// is skipped.
  static bool _slicesWritten(
    List<ChartSeries> series,
    List<_Node> seriesNodes,
  ) {
    for (int i = 0; i < series.length && i < seriesNodes.length; i++) {
      if (seriesNodes[i].all('dPt').length < series[i].values.values.length) {
        return false;
      }
    }
    return true;
  }

  /// A series of a pie or doughnut: as any series, but its point colours are
  /// the slices', and a slice in the theme's colour of its index (the one the
  /// writer derives) reads as automatic. The list ends at the last slice with
  /// a colour of its own.
  ChartSeries _readPieSeries(_Node node, int index) {
    final ChartSeries series = _readSeries(node, index, lines: false);
    final List<ChartColor?> colors = <ChartColor?>[
      for (int i = 0; i < series.pointColors.length; i++)
        switch (series.pointColors[i]) {
          final ChartColor color
              when !_writtenAlike(color, theme.seriesColor(i)) =>
            color,
          _ => null,
        },
    ];
    int length = colors.length;
    while (length > 0 && colors[length - 1] == null) {
      length--;
    }
    return series.copyWith(pointColors: colors.sublist(0, length));
  }

  /// The hole size of the `c:holeSize` [node]: its `val` when it is a number
  /// within 10 and 90, else [_defaultHoleSize] (and
  /// [DrawingChartIssue.badNumber] when it is not a number).
  double _holeSize(_Node? node) {
    final double? size = _numberOf(node);
    if (size == null || size < 10 || size > 90) {
      return _defaultHoleSize;
    }
    return size;
  }

  /// The labels' threshold the deleted point labels of [seriesNodes] give,
  /// over the shares (`sliceShares`) of [series]: 0 when no label is
  /// deleted; else the smallest share that is above 0 and labelled, when
  /// every deleted share is below it (a deleted slice without a share above
  /// 0 counts as below); 1 when no such share is labelled; 0 for any other
  /// set, which the typed check then refuses.
  static double _minShare(List<ChartSeries> series, List<_Node> seriesNodes) {
    bool anyDeleted = false;
    double? smallestLabelled;
    double? largestDeleted;
    for (int s = 0; s < series.length && s < seriesNodes.length; s++) {
      final Set<int> deleted = <int>{};
      final _Node? labels = seriesNodes[s].child('dLbls');
      if (labels != null) {
        for (final _Node label in labels.all('dLbl')) {
          final int? index = int.tryParse(label.child('idx')?.val ?? '');
          if (index != null && _flag(label.child('delete'), absent: false)) {
            deleted.add(index);
          }
        }
      }
      anyDeleted = anyDeleted || deleted.isNotEmpty;
      final List<double?> shares = sliceShares(series[s].values.values);
      for (int i = 0; i < shares.length; i++) {
        final double? share = shares[i];
        if (share == null || !(share > 0)) {
          continue;
        }
        if (deleted.contains(i)) {
          if (largestDeleted == null || share > largestDeleted) {
            largestDeleted = share;
          }
        } else if (smallestLabelled == null || share < smallestLabelled) {
          smallestLabelled = share;
        }
      }
    }
    if (!anyDeleted) {
      return 0;
    }
    if (smallestLabelled == null) {
      return 1;
    }
    if (largestDeleted != null && !(largestDeleted < smallestLabelled)) {
      return 0;
    }
    return smallestLabelled;
  }

  /// The first series' data labels that has its own, else the group's: shown
  /// when they are not deleted and show the value or the percent.
  static ChartDataLabels _pieDataLabels(_Node group, List<_Node> seriesNodes) {
    _Node? labels;
    for (final _Node node in seriesNodes) {
      labels = node.child('dLbls');
      if (labels != null) {
        break;
      }
    }
    labels ??= group.child('dLbls');
    if (labels == null) {
      return const ChartDataLabels();
    }
    final bool value = _flag(labels.child('showVal'), absent: false);
    final bool percent = _flag(labels.child('showPercent'), absent: false);
    if (_flag(labels.child('delete'), absent: false) || !(value || percent)) {
      return const ChartDataLabels();
    }
    return ChartDataLabels(
      visible: true,
      formatCode: _ChartReader._formatCode(labels.child('numFmt')),
      showValue: value,
      showPercent: percent,
    );
  }
}
