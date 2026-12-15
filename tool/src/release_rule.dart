/// The rule that ties what `jet_core` and `jet_charts_core` give to their
/// version numbers (decision 0031, point 4).
///
/// `tool/release_compare.sh` finds out what changed since a release;
/// [releaseProblems] says whether the new versions allow it. Pure Dart, no
/// `dart:io` and no package import, so `dart tool/release_rule.dart` runs
/// without a resolved workspace.
library;

/// What a comparison with the last release found in a package.
enum ReleaseChange {
  /// The same output for the release's own cases.
  same,

  /// Another output for at least one of them.
  changed,

  /// Code that used the release's public API no longer compiles.
  broken,
}

/// Why the versions [coreNow] of `jet_core` and [chartsNow] of
/// `jet_charts_core` may not follow [coreWas] and [chartsWas], one line each,
/// the package's name first; empty when they may.
///
/// [core] and [charts] are what changed in each package. A change needs the
/// next minor, or from 1.0.0 on the next major, which a caret range of the old
/// version leaves out. A change of `jet_core` needs it of
/// `jet_charts_core` too, whose labels are `jet_core`'s text; when `jet_core`
/// is [ReleaseChange.broken] its texts may not have been compared, so it
/// counts alike. No version may go backwards.
///
/// Throws a [FormatException] for a version that is not `x.y.z` or
/// `x.y.z-pre`.
List<String> releaseProblems({
  required String coreWas,
  required String coreNow,
  required String chartsWas,
  required String chartsNow,
  required ReleaseChange core,
  required ReleaseChange charts,
}) {
  final String? chartsReason = _reason(charts);
  return <String>[
    ?_problem('jet_core', coreWas, coreNow, _reason(core)),
    ?_problem(
      'jet_charts_core',
      chartsWas,
      chartsNow,
      chartsReason ??
          switch (core) {
            ReleaseChange.same => null,
            ReleaseChange.changed =>
              'its labels are the text of jet_core, whose output changed',
            ReleaseChange.broken =>
              'its labels are the text of jet_core, whose public API broke',
          },
    ),
  ];
}

String? _reason(ReleaseChange change) => switch (change) {
  ReleaseChange.same => null,
  ReleaseChange.changed => 'its output changed',
  ReleaseChange.broken => 'its public API broke',
};

/// The problem of [package] going from [was] to [now], or null. [reason] says
/// why the version must leave the old one's caret range, or is null when it
/// need not.
String? _problem(String package, String was, String now, String? reason) {
  final _Version from = _Version.parse(was);
  final _Version to = _Version.parse(now);
  if (to.compareTo(from) < 0) {
    return '$package went backwards, from $was to $now';
  }
  if (reason == null) return null;
  final bool stable = from.major > 0;
  final bool raised =
      to.major > from.major || (!stable && to.minor > from.minor);
  if (raised) return null;
  final String next = stable
      ? '${from.major + 1}.0.0'
      : '0.${from.minor + 1}.0';
  return '$package must be at least $next, not $now: $reason since $was '
      '(decision 0031, point 4)';
}

/// A version `major.minor.patch`, with the parts of its pre-release.
final class _Version implements Comparable<_Version> {
  const _Version(this.major, this.minor, this.patch, this.pre);

  factory _Version.parse(String text) {
    final RegExpMatch? m = RegExp(
      r'^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$',
    ).firstMatch(text);
    if (m == null) throw FormatException('not a version x.y.z', text);
    return _Version(
      int.parse(m[1]!),
      int.parse(m[2]!),
      int.parse(m[3]!),
      m[4]?.split('.') ?? const <String>[],
    );
  }

  final int major;
  final int minor;
  final int patch;

  /// `dev` and `1` of `-dev.1`; empty for a release.
  final List<String> pre;

  /// The order of semantic versioning: a pre-release comes before its
  /// release, and numbers compare as numbers and come before words.
  @override
  int compareTo(_Version other) {
    for (final (int a, int b) in <(int, int)>[
      (major, other.major),
      (minor, other.minor),
      (patch, other.patch),
    ]) {
      if (a != b) return a.compareTo(b);
    }
    if (pre.isEmpty || other.pre.isEmpty) {
      return (pre.isEmpty ? 1 : 0) - (other.pre.isEmpty ? 1 : 0);
    }
    for (int i = 0; i < pre.length && i < other.pre.length; i++) {
      final int? a = int.tryParse(pre[i]);
      final int? b = int.tryParse(other.pre[i]);
      final int order = switch ((a, b)) {
        (final int a, final int b) => a.compareTo(b),
        (int(), null) => -1,
        (null, int()) => 1,
        (null, null) => pre[i].compareTo(other.pre[i]),
      };
      if (order != 0) return order;
    }
    return pre.length.compareTo(other.pre.length);
  }
}
