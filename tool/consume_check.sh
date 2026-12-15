#!/usr/bin/env bash
# Proves an app outside the workspace can take the jet packages (decision
# 0031, point 3): jet_core and jet_charts_core from pub.dev by version,
# jet_charts_flutter and jet_office by git at one full 40-character commit
# sha, or, between two releases, all four by git with both cores overridden.
#
#   tool/consume_check.sh <sha>              before or between releases: the
#                                            app with the overrides. Needs no
#                                            core on pub.dev.
#   tool/consume_check.sh --published <sha>  after a release: the app that
#                                            takes the cores from pub.dev.
#                                            For the newest release only: an
#                                            older one locks a later patch.
#   tool/consume_check.sh --pubspec <overrides|hosted|git> <sha>
#                                            print an app's pubspec and exit
#
# The check works in a scratch folder (`mktemp -d`), outside the repository. It
# mirrors this repository there (`git clone --mirror`), so the commit need not
# be pushed, and writes a throwaway Flutter app that takes the packages from
# the mirror by `file://`:
#
# - `<sha>`: the `overrides` app must resolve, and its widget test, which pumps
#   a `JetChart` and exports the same `Chart` with `XlsxWorkbook`, must pass;
# - `--published <sha>`: the `hosted` app must resolve with both cores `hosted`
#   in its lock file, at the versions the commit's pubspecs have, and pass the
#   widget test; and the `git` app, which lists all four by git without an
#   override, must fail with pub's "is forbidden" or "is required", the message
#   that `packages/jet_charts_flutter/docs/migrating.md` explains.
#
# A tag would resolve too. It is refused here because a tag can move and a sha
# cannot.
#
# Not part of the gate: it needs Flutter, git and pub.dev. Exit 0 when every
# case behaves, 1 when one does not, 2 on unusable arguments.
# test/tool/consume_check_script_test.dart checks the arguments and pubspecs.
set -euo pipefail

usage() {
  echo "usage: tool/consume_check.sh <full 40-character sha>" >&2
  echo "       tool/consume_check.sh --published <full 40-character sha>" >&2
  echo "       tool/consume_check.sh --pubspec <overrides|hosted|git>" \
    "<full 40-character sha>" >&2
  exit 2
}

# The git entries of the named packages at [url] and the sha, each at its path.
git_entries() { # <url> <package>...
  local url="$1" name path
  shift
  for name in "$@"; do
    case "$name" in
      jet_office) path=. ;;
      *) path="packages/$name" ;;
    esac
    cat <<EOF
  $name:
    git:
      url: $url
      path: $path
      ref: $sha
EOF
  done
}

# The version of a core: at the commit checked, or in the working tree when
# only a pubspec is printed, as its sha may name no commit here.
core_version() { # <package>
  local pubspec="packages/$1/pubspec.yaml"
  if [[ "$mode" == pubspec ]]; then
    cat "$root/$pubspec"
  else
    git -C "$root" show "$sha:$pubspec"
  fi | sed -nE 's/^version:[[:space:]]*([^[:space:]]+).*/\1/p'
}

# The app's pubspec in a form, with the packages by git from [url].
pubspec() { # <overrides|hosted|git> <url>
  local form="$1" url="$2"
  cat <<EOF
name: jet_consume_check
description: A throwaway app that depends on the jet packages.
publish_to: none

environment:
  sdk: ^3.9.0
  flutter: '>=3.35.0'

dependencies:
  flutter:
    sdk: flutter
EOF
  if [[ "$form" == hosted ]]; then
    git_entries "$url" jet_charts_flutter jet_office
    echo "  jet_charts_core: ^$(core_version jet_charts_core)"
    echo "  jet_core: ^$(core_version jet_core)"
  else
    git_entries "$url" jet_charts_flutter jet_charts_core jet_core jet_office
  fi
  cat <<EOF

dev_dependencies:
  flutter_test:
    sdk: flutter
EOF
  if [[ "$form" == overrides ]]; then
    echo
    echo "dependency_overrides:"
    git_entries "$url" jet_charts_core jet_core
  fi
}

mode=overrides
form=
case "${1-}" in
  --pubspec)
    [[ $# -eq 3 && "$2" =~ ^(overrides|hosted|git)$ ]] || usage
    mode=pubspec form="$2"
    shift 2
    ;;
  --published)
    mode=published
    shift
    ;;
esac
[[ $# -eq 1 ]] || usage
sha="$1"
[[ "$sha" =~ ^[0-9a-f]{40}$ ]] || {
  echo "not a full 40-character sha: $sha" >&2
  usage
}

root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
if [[ "$mode" == pubspec ]]; then
  pubspec "$form" "file:///path/to/jet-office.git"
  exit 0
fi
git -C "$root" cat-file -e "$sha^{commit}" 2>/dev/null || {
  echo "no such commit in $root: $sha" >&2
  exit 2
}

scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
mirror="$scratch/jet-office.git"

echo "mirroring $root to $mirror"
git clone --quiet --mirror "$root" "$mirror"
url="file://$mirror"

# Writes an app of a form into a folder of its own.
write_app() { # <form>
  local app="$scratch/$1"
  mkdir -p "$app/lib" "$app/test"
  pubspec "$1" "$url" >"$app/pubspec.yaml"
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
}

# Whether an app of a form resolves and passes the widget test.
app_works() { # <form>
  local app="$scratch/$1"
  write_app "$1"
  if (cd "$app" && flutter pub get >"$app/get.log" 2>&1 &&
    flutter test >"$app/test.log" 2>&1); then
    echo "$1: OK (pub get and the widget test pass)"
  else
    echo "$1: FAILED" >&2
    cat "$app/get.log" "$app/test.log" >&2 2>/dev/null || true
    return 1
  fi
}

# Whether the lock file of the hosted app has a core from pub.dev, at the
# version of the commit's pubspec.
is_hosted() { # <package>
  local entry
  entry="$(awk -v name="  $1:" '
    $0 == name { inside = 1; next }
    /^  [^ ]/ || /^[^ ]/ { inside = 0 }
    inside
  ' "$scratch/hosted/pubspec.lock")"
  if grep -qx '    source: hosted' <<<"$entry" &&
    grep -qxF "    version: \"$(core_version "$1")\"" <<<"$entry"; then
    echo "hosted: OK ($1 $(core_version "$1") is hosted)"
  else
    echo "hosted: FAILED: the lock file has $1 as:" >&2
    echo "$entry" >&2
    return 1
  fi
}

# Whether pub refuses the four packages by git without an override.
git_is_refused() {
  local app="$scratch/git"
  write_app git
  if (cd "$app" && flutter pub get >"$app/get.log" 2>&1); then
    echo "git: FAILED: pub get passed with the cores by git and no override" >&2
    return 1
  elif grep -Eq "is forbidden|is required" "$app/get.log"; then
    echo "git: OK (pub refused it):"
    grep -E "is forbidden|is required" "$app/get.log" | head -1 | cut -c1-300
  else
    echo "git: FAILED: pub get failed for another reason" >&2
    cat "$app/get.log" >&2
    return 1
  fi
}

failed=0
if [[ "$mode" == published ]]; then
  if app_works hosted; then
    is_hosted jet_core || failed=1
    is_hosted jet_charts_core || failed=1
  else
    failed=1
  fi
  git_is_refused || failed=1
else
  app_works overrides || failed=1
fi
exit "$failed"
