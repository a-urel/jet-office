/// Checks that the versions of `jet_core` and `jet_charts_core` allow what
/// changed since the last release (decision 0031, point 4).
///
/// ```bash
/// dart tool/release_rule.dart <core was> <core now> <charts was> <charts now> <core change> <charts change>
/// ```
///
/// The first four are versions, such as `0.1.0` or `0.2.0-dev.1`; a change is
/// `same`, `changed` or `broken`. Each problem is printed on a line of its
/// own. Exit 0 when the versions allow the changes, 1 when they do not, 2 on
/// unusable arguments. `tool/release_compare.sh` finds the six values and
/// runs this.
library;

import 'dart:io';

import 'src/release_rule.dart';

void main(List<String> args) {
  final Map<String, ReleaseChange> changes = ReleaseChange.values.asNameMap();
  if (args.length != 6 ||
      !changes.containsKey(args[4]) ||
      !changes.containsKey(args[5])) {
    _usage();
    return;
  }
  final List<String> problems;
  try {
    problems = releaseProblems(
      coreWas: args[0],
      coreNow: args[1],
      chartsWas: args[2],
      chartsNow: args[3],
      core: changes[args[4]]!,
      charts: changes[args[5]]!,
    );
  } on FormatException catch (e) {
    stderr.writeln('${e.message}: "${e.source}"');
    _usage();
    return;
  }
  problems.forEach(stdout.writeln);
  if (problems.isNotEmpty) exitCode = 1;
}

void _usage() {
  stderr.writeln(
    'usage: dart tool/release_rule.dart <core was> <core now> <charts was> '
    '<charts now> <same|changed|broken> <same|changed|broken>',
  );
  exitCode = 2;
}
