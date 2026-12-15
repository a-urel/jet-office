#!/usr/bin/env bash
# Compares what jet_core and jet_charts_core give at HEAD with what they gave
# at the last release, and ties a change to the version numbers (decision
# 0031, points 4 and 5).
#
#   tool/release_compare.sh <ref>    <ref>: the last release's tag or commit
#
# It works in a scratch folder (`mktemp -d`), removed at the end, and writes
# nothing into the repository:
#
# 1. `old/` is the release; `new/` is the release too, but with the `lib/` of
#    both cores as HEAD has them. The cases, goldens and tests are therefore
#    the release's own, whatever the branch did to them, but for the built-in
#    format codes, which the fuzz reads from `lib/`: a changed one gives other
#    cases, and so another output. Only commits count: uncommitted changes are
#    not compared, and it says so.
# 2. In both it runs `flutter pub get` and each core's tool/dump_output.dart,
#    which prints the output for about 20,000 number formats and 10,000
#    charts.
# 3. Each core is then
#    - `broken` when the dump no longer compiles, a name the old barrel showed
#      is missing, or the analyzer finds an error in an old test of the public
#      API that it did not find before. A test that imports a `src/` library
#      may break with a refactor: its new errors are printed as a note to read
#      and change no verdict;
#    - `changed` when the dumps differ; the first lines that do are printed;
#    - `same` otherwise.
# 4. tool/release_rule.dart says whether the versions allow that.
#
# What it cannot see, and the release checklist must ask for by eye:
# - a new enum member or sealed subtype that no old test switches over;
# - a new member of an interface others implement, such as `TextMeasurer`;
# - a changed member or parameter that no old test uses, and one that only
#   tests with a `src/` import use, as most of `FormatLocale`'s and
#   `ValueScale`'s: the note above names it;
# - other words in a tooltip or in a summary;
# - a theme value or a default that moves none of the charts;
# - a raised lower SDK bound;
# - any case outside the charts and formats above.
#
# One <ref> serves both cores. When their last releases are two commits, run it
# for each and read the verdict of that core.
#
# Not part of the gate: it takes some minutes. Exit 0 when the versions allow
# what changed, 1 when they do not or a step failed, 2 on unusable arguments.
# test/tool/release_compare_script_test.dart checks the arguments.
set -euo pipefail
export LC_ALL=C

usage() {
  echo "usage: tool/release_compare.sh <ref>" >&2
  exit 2
}

[[ $# -eq 1 ]] || usage
root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
was="$(git -C "$root" rev-parse --verify --quiet --end-of-options \
  "$1^{commit}")" || {
  echo "no such commit in $root: $1" >&2
  usage
}
now="$(git -C "$root" rev-parse --verify HEAD)"

packages="jet_core jet_charts_core"
for package in $packages; do
  git -C "$root" cat-file -e "$was:packages/$package/tool/dump_output.dart" \
    2>/dev/null || {
    echo "$1 has no packages/$package/tool/dump_output.dart to compare with" >&2
    usage
  }
done

scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
# The analyzer and the compiler print resolved paths; macOS's is a link.
scratch="$(cd "$scratch" && pwd -P)"

fail() {
  echo "release_compare: $*" >&2
  exit 1
}

# Runs a command with its output in a log, which is shown when it fails.
step() {
  local name="$1"
  shift
  "$@" >"$scratch/step.log" 2>&1 || {
    cat "$scratch/step.log" >&2
    fail "$name failed"
  }
}

version() { # <commit> <package>
  git -C "$root" show "$1:packages/$2/pubspec.yaml" |
    sed -nE 's/^version:[[:space:]]*([^[:space:]]+).*/\1/p'
}

# The names the `show` lists of a barrel export, one per line.
shown_names() { # <dart file>
  grep -v '^[[:space:]]*//' "$1" | tr '\n' ' ' | tr ';' '\n' |
    sed -nE 's/.*[[:space:]]show[[:space:]](.*)/\1/p' |
    tr ',' '\n' | tr -d '[:blank:]' | sed '/^$/d' | sort -u
}

# The analyzer's errors in the tests of a package, one per line, without the
# name of the tree: those of the tests that import no `src/` library in
# <out>.public, the others' in <out>.private.
test_errors() { # <old or new> <package> <out>
  local tree="$1" package="$2" out="$3" status=0 file rest
  (cd "$scratch/$tree" && dart analyze --format=machine \
    "packages/$package/test") >"$scratch/analyze.log" 2>&1 || status=$?
  # 1 to 3: infos, warnings or errors were found.
  ((status <= 3)) || {
    cat "$scratch/analyze.log" >&2
    fail "dart analyze of $package in $tree failed"
  }
  # SEVERITY|TYPE|CODE|FILE|LINE|COLUMN|LENGTH|MESSAGE
  : >"$out.public"
  : >"$out.private"
  sed -n "s#$scratch/$tree/##g; s/^ERROR|//p" "$scratch/analyze.log" |
    awk -F'|' -v OFS='|' '{ print $3, $2, $4, $5, $7 }' | sort -u |
    while IFS='|' read -r file rest; do
      if grep -Eq "['\"]package:jet_[a-z_]+/src/" "$scratch/old/$file"; then
        echo "$file|$rest" >>"$out.private"
      else
        echo "$file|$rest" >>"$out.public"
      fi
    done
}

# The first 20 lines in which two files differ, line by line.
first_differences() { # <old> <new>
  awk -v new="$2" '
    function show(mark, line) { if (shown++ < 20) print "  " mark " " line }
    {
      more = (getline other < new) > 0
      if (more && $0 "" == other "") next
      show("-", $0)
      if (more) show("+", other)
      if (shown >= 20) exit
    }
    END { while (shown < 20 && (getline other < new) > 0) show("+", other) }
  ' "$1"
}

for package in $packages; do
  [[ -z "$(git -C "$root" --no-optional-locks status --porcelain -- \
    "packages/$package/lib" "packages/$package/pubspec.yaml")" ]] ||
    echo "note: the uncommitted changes of $package are not compared"
done
echo "comparing $now with $1 ($was)"

for tree in old new; do
  mkdir "$scratch/$tree"
  git -C "$root" archive "$was" | tar -x -C "$scratch/$tree" ||
    fail "unpacking $was failed"
done
for package in $packages; do
  rm -rf "$scratch/new/packages/$package/lib"
  git -C "$root" archive "$now" "packages/$package/lib" |
    tar -x -C "$scratch/new" || fail "HEAD has no packages/$package/lib"
done
resolve() { (cd "$scratch/$1" && flutter pub get); }
for tree in old new; do
  step "flutter pub get in $tree" resolve "$tree"
done

compile_dump() { # <old or new> <package>
  (cd "$scratch/$1" && dart compile kernel \
    "packages/$2/tool/dump_output.dart" -o "$scratch/$2.$1.dill")
}

# Sets `verdict` to what changed in a package.
compare() { # <package>
  local package="$1" out="$scratch/$1" missing errors
  verdict=same

  step "compiling the release's dump of $package" compile_dump old "$package"
  if compile_dump new "$package" >"$out.compile.log" 2>&1; then
    for tree in old new; do
      dart "$out.$tree.dill" >"$out.$tree.txt" ||
        fail "the dump of $package failed in $tree"
    done
    [[ -s "$out.old.txt" ]] || fail "the dump of $package is empty"
    if ! cmp -s "$out.old.txt" "$out.new.txt"; then
      verdict=changed
      echo "$package: the output differs, first at:"
      first_differences "$out.old.txt" "$out.new.txt"
    fi
  else
    # A compiler that was killed found no error and says nothing about the API.
    grep -q ': Error: ' "$out.compile.log" || {
      cat "$out.compile.log" >&2
      fail "compiling the dump of $package with HEAD's lib/ failed"
    }
    verdict=broken
    echo "$package: the release's dump no longer compiles:"
    head -20 "$out.compile.log" | sed 's/^/  /'
  fi

  shown_names "$scratch/old/packages/$package/lib/$package.dart" >"$out.was" ||
    fail "the release's barrel of $package cannot be read"
  shown_names "$scratch/new/packages/$package/lib/$package.dart" >"$out.now" ||
    fail "HEAD's barrel of $package cannot be read"
  [[ -s "$out.was" ]] || fail "no exported name found in $package"
  missing="$(comm -23 "$out.was" "$out.now")"
  if [[ -n "$missing" ]]; then
    verdict=broken
    echo "$package: no longer exported:"
    sed 's/^/  /' <<<"$missing"
  fi

  test_errors old "$package" "$out.errors.old"
  test_errors new "$package" "$out.errors.new"
  errors="$(comm -13 "$out.errors.old.public" "$out.errors.new.public")"
  if [[ -n "$errors" ]]; then
    verdict=broken
    echo "$package: the release's public tests no longer compile:"
    sed -n '1,20s/^/  /p' <<<"$errors"
  fi
  errors="$(comm -13 "$out.errors.old.private" "$out.errors.new.private")"
  if [[ -n "$errors" ]]; then
    echo "$package: note: tests that also import src/ no longer compile; if a" \
      "public name is among these, raise the minor:"
    sed -n '1,40s/^/  /p' <<<"$errors"
  fi
  rm -f "$out".*.txt
  echo "$package: $verdict"
}

compare jet_core
core="$verdict"
compare jet_charts_core
charts="$verdict"

core_was="$(version "$was" jet_core)" || fail "a pubspec cannot be read"
core_now="$(version "$now" jet_core)" || fail "a pubspec cannot be read"
charts_was="$(version "$was" jet_charts_core)" || fail "a pubspec cannot be read"
charts_now="$(version "$now" jet_charts_core)" || fail "a pubspec cannot be read"
echo "jet_core $core_was -> $core_now," \
  "jet_charts_core $charts_was -> $charts_now"
dart "$root/tool/release_rule.dart" "$core_was" "$core_now" \
  "$charts_was" "$charts_now" "$core" "$charts" || exit 1
echo "the versions allow it"
