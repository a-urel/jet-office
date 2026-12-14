#!/usr/bin/env bash
# Proves an app outside the workspace can depend on the jet packages by git
# (decision 0029, point 8): every listed package names the same repository
# and the same full 40-character commit sha as `ref:`, each with its own
# `path:`.
#
#   tool/consume_check.sh <sha>            run the check
#   tool/consume_check.sh --pubspec <ref>  print the app's pubspec and exit
#
# The check works in a scratch folder (`mktemp -d`), outside the repository:
#
# 1. it mirrors this repository there (`git clone --mirror`), so the commit
#    need not be pushed;
# 2. it writes a throwaway Flutter app that lists jet_charts_flutter,
#    jet_charts_core, jet_core and jet_office at the sha, by `file://`, runs
#    `flutter pub get`, and runs a widget test that pumps a `JetChart` and
#    exports the same `Chart` with `XlsxWorkbook`;
# 3. it tags the sha in the mirror (never in this repository) and requires
#    `flutter pub get` at that tag to fail with pub's "is forbidden" or "is
#    required", so a pub change that lifts the full-sha rule is noticed.
#
# Not part of the gate: it needs Flutter, git and the packages pub.dev
# serves. Exit 0 when both cases behave, 1 when one does not, 2 on unusable
# arguments. test/tool/consume_check_script_test.dart checks the pubspec.
set -euo pipefail

usage() {
  echo "usage: tool/consume_check.sh <full 40-character sha>" >&2
  echo "       tool/consume_check.sh --pubspec <ref>" >&2
  exit 2
}

# The app's pubspec: every jet package at [url] and [ref], each at its path.
pubspec() {
  local url="$1" ref="$2" name path
  cat <<EOF
name: jet_consume_check
description: A throwaway app that depends on the jet packages by git.
publish_to: none

environment:
  sdk: ^3.9.0
  flutter: '>=3.35.0'

dependencies:
  flutter:
    sdk: flutter
EOF
  for name in jet_charts_flutter jet_charts_core jet_core jet_office; do
    case "$name" in
      jet_office) path=. ;;
      *) path="packages/$name" ;;
    esac
    cat <<EOF
  $name:
    git:
      url: $url
      path: $path
      ref: $ref
EOF
  done
  cat <<EOF

dev_dependencies:
  flutter_test:
    sdk: flutter
EOF
}

if [[ $# -eq 2 && "$1" == "--pubspec" ]]; then
  pubspec "file:///path/to/jet-office.git" "$2"
  exit 0
fi
[[ $# -eq 1 ]] || usage
sha="$1"
[[ "$sha" =~ ^[0-9a-f]{40}$ ]] || {
  echo "not a full 40-character sha: $sha" >&2
  usage
}

root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
git -C "$root" cat-file -e "$sha^{commit}" 2>/dev/null || {
  echo "no such commit in $root: $sha" >&2
  exit 2
}

scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
mirror="$scratch/jet-office.git"
app="$scratch/app"

echo "mirroring $root to $mirror"
git clone --quiet --mirror "$root" "$mirror"
url="file://$mirror"

mkdir -p "$app/lib" "$app/test"
pubspec "$url" "$sha" >"$app/pubspec.yaml"
cat >"$app/test/consume_test.dart" <<'EOF'
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jet_charts_core/jet_charts_core.dart';
import 'package:jet_charts_flutter/jet_charts_flutter.dart';
import 'package:jet_core/jet_core.dart';
import 'package:jet_office/jet_office.dart'
    show XlsxAnchorPoint, XlsxChart, XlsxSheet, XlsxTwoCellAnchor, XlsxWorkbook;

final Chart chart = Chart(
  kind: ChartKind.column,
  title: const ChartTitle(text: 'Satışlar'),
  series: <ChartSeries>[
    ChartSeries(
      name: ChartData<String>(values: <String?>['Mağaza']),
      categories: ChartData<Object>(values: <Object?>['Ç1', 'Ç2']),
      values: ChartData<double>(values: <double?>[1250.5, 1800]),
    ),
  ],
);

void main() {
  testWidgets('a JetChart pumps and its Chart exports', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 360,
            height: 216,
            child: JetChart(chart: chart, locale: FormatLocale.trTR),
          ),
        ),
      ),
    );
    expect(find.byType(JetChart), findsOneWidget);
    expect(tester.takeException(), isNull);

    final XlsxWorkbook book = XlsxWorkbook();
    final XlsxSheet sheet = book.addSheet('Satış');
    sheet.addChart(
      XlsxChart(
        chart,
        const XlsxTwoCellAnchor(XlsxAnchorPoint(1, 1), XlsxAnchorPoint(9, 16)),
      ),
    );
    final List<int> bytes = book.save().bytes;
    expect(bytes.sublist(0, 2), <int>[0x50, 0x4B]);
  });
}
EOF

failed=0
echo "case 1: every package at the full sha $sha"
if (cd "$app" && flutter pub get >"$scratch/get.log" 2>&1 &&
  flutter test >"$scratch/test.log" 2>&1); then
  echo "case 1: OK (pub get and the widget test pass)"
else
  echo "case 1: FAILED" >&2
  cat "$scratch/get.log" "$scratch/test.log" 2>/dev/null >&2 || true
  failed=1
fi

tag="consume-check-tag"
git -C "$mirror" tag "$tag" "$sha"
pubspec "$url" "$tag" >"$app/pubspec.yaml"
rm -f "$app/pubspec.lock"
echo "case 2: every package at the tag $tag (in the mirror only)"
if (cd "$app" && flutter pub get >"$scratch/tag.log" 2>&1); then
  echo "case 2: FAILED: pub get at a tag passed; the full-sha rule may be" \
    "lifted (decision 0029, point 8)" >&2
  failed=1
elif grep -Eq "is forbidden|is required" "$scratch/tag.log"; then
  echo "case 2: OK (pub refused the tag):"
  grep -E "is forbidden|is required" "$scratch/tag.log" | head -1 | cut -c1-300
else
  echo "case 2: FAILED: pub get failed for another reason" >&2
  cat "$scratch/tag.log" >&2
  failed=1
fi

exit "$failed"
