# 0031 — `jet_core` and `jet_charts_core` are published on pub.dev

**Status:** Accepted — 2026-12-15 (the owner accepted it with the recommended
answers to the six questions; proposed 2026-12-15)

Answers [`0012`](0012-jet-core-and-new-dependencies.md), "Publishing to
pub.dev is decided later and needs its own record", and the same sentence of
[`0029`](0029-j5-jet-side.md), point 8, and of `jet_core`'s own
[`0001`](../../packages/jet_core/docs/decisions/0001-jet-core-holds-what-the-families-share.md).
It supersedes these sentences, whose records are not edited:

- [`0013`](0013-one-repository-workspace.md), "Dependency form.
  `jet_core: {path: packages/jet_core}`. Nothing pins a commit, and a change
  and its consumers land together." A member of the workspace names a core by
  version. That a change and its consumers land together stays. Point 2.
- `0013`, "Outside users take one package with a git dependency and
  `path: packages/jet_core`. Publishing is still undecided." Points 1 and 3.
- `0029`, point 8: "An app depends on the jet packages by git. Every jet
  package it lists names the same repository and the same full 40-character
  commit sha as `ref:`", for the two cores. It stands for
  `jet_charts_flutter` and `jet_office`. Point 3.
- `0029`, point 8: "A script outside the gate proves the four packages
  resolve together at the sha." The script proves the forms of point 3.
- `0029`, Consequences: "An app's lock file pins a commit, not a version; it
  reads no version constraint until the packages are published", for the two
  cores.
- `0029`, Consequences: "the consumption script also checks that a tag still
  fails". Once no pubspec here names a package by `path:`, a tag resolves. The
  full-sha rule stays for another reason: a tag can move, a sha cannot.

## Context

`jet_print` is on pub.dev, and its decision 0007 lays charts out with
`jet_charts_core`. pub.dev rejects a package with a git dependency, so
`jet_print` cannot release that work until both cores are there as stable
versions. The owner decided on 2026-12-15 that they will be, as `0.1.0`.

Today all four packages are `publish_to: none` and depend on each other by
`path:`. pub treats one package from two sources as two packages that cannot
meet in one app. Every form was therefore tried with Flutter 3.50.1 in
throwaway copies, against a local package server that held both cores at
`0.1.0` and a stand-in for `jet_print` that needs them:

| The repository's pubspecs | The app lists | Result |
|---|---|---|
| `path:`, as today | all four by git at one sha | resolves |
| `path:` | all four by git, and the `jet_print` stand-in | fails: "jet_core from hosted … jet_core from git … is forbidden" |
| `path:` | flutter and office by git, cores from pub.dev | fails: "jet_core from git is required" |
| `^0.1.0` | all four by git at one sha | fails: "jet_office from git is forbidden" |
| `^0.1.0` | flutter and office by git, cores from pub.dev | resolves |
| `^0.1.0` | the same, and the `jet_print` stand-in | resolves |
| `^0.1.0` | all four by git, both cores overridden to that sha | resolves, before anything is published too |
| `^0.2.0-dev.1`, not published | flutter and office by git, cores overridden to that sha | resolves; without the overrides it fails and names the missing version |

Inside the workspace `jet_core: ^0.1.0` resolves to the member beside it, with
nothing on pub.dev. A member whose version is outside the constraint (a
`0.1.0-dev.1` against `^0.1.0`) fails at once.

## Decision

1. **Two packages are published.** `jet_core`, then `jet_charts_core`, each as
   stable `0.1.0`, from one tagged commit of `main`. If `jet_charts_core` is
   refused after `jet_core` is up, its fix is a later commit with a tag of its
   own. `jet_charts_flutter` and
   `jet_office` stay `publish_to: none`.

2. **Every pubspec here names a core by version.** `jet_core: ^0.1.0` and
   `jet_charts_core: ^0.1.0` replace `path:` in `jet_charts_core`,
   `jet_charts_flutter`, its example and `jet_office`. Nothing is rewritten at
   publish time: what is uploaded is what the commit holds. The versions and
   the constraints change in one commit, and a test keeps them in step.

3. **An app takes the cores from pub.dev and the other two by git.**
   `jet_core` and `jet_charts_core` are listed by version;
   `jet_charts_flutter` and `jet_office` by git, both at one full
   40-character sha. An app that needs a core change before it is published
   adds `dependency_overrides` for **both** cores, by git at that same sha,
   and takes them out at the next release.

4. **A version number promises the output.** Below 1.0.0 the second number is
   the one that may break:

   | Change | Version |
   |---|---|
   | `layoutChart` gives another layout for the same chart, theme, size, measurer and locale: a primitive, its id, order, place, size, colour or text, a hidden label, a scale | minor |
   | `jet_core` formats the same value, code, locale and date system as another text, part, colour or warning | minor of `jet_core`, and of `jet_charts_core`, whose labels it writes |
   | A built-in theme's value or a default changes | minor |
   | `summarizeChart` or a tooltip says the same data in other words | minor |
   | A public name, member or signature goes or changes; a parameter becomes required; an enum or a sealed class gains a member, or an interface others implement (`TextMeasurer`) does | minor |
   | The lower SDK bound goes up | minor |
   | A new name, a faster path, a doc change or a fix, none of the above | patch |

   A wrong layout that gets fixed is a minor too: a printed page moves either
   way. The CHANGELOG entry says what moved. So `0.1.x` never moves a label,
   and `^0.1.0` is the range a package that prints should use.

5. **The promise is checked against the last release, not against itself.**
   Goldens and fuzz fingerprints can be rewritten in the change that breaks
   them. A release script therefore takes the last release's own corpus
   (goldens, fuzz cases and number format cases), runs it with the old and the
   new `lib/`, and fails when the output differs, or the old corpus or the old
   tests of the public API no longer compile, and the minor was not raised. In
   the gate, a pin ties the goldens' digest to the minor, so the person who
   rewrites a golden is told then. What neither sees, such as a new member of
   an interface, is on the release checklist.

6. **The first core change after a release raises the version.** The commit
   that first changes the `lib/` of a published core gives it its next `-dev.1`
   version, and every dependent here gets that version as its constraint in
   the same commit. An app at that commit then gets pub's "doesn't match any
   versions", which names the cause, and not a compile error. The gate holds
   both: a core at a released version has the `lib/` that was released, and a
   core at a `-dev` version is named by exactly that version.

7. **The archive holds what a user needs.** `lib/`, `example/`, README,
   CHANGELOG, LICENSE, `analysis_options.yaml` and the pubspec. A `.pubignore` in each package leaves
   out agent notes, `docs/`, tests, tools, benchmarks and the owner's Excel
   data. Links in the README and dartdoc to those pages are URLs of the
   repository.

8. **The order.** The owner's check E4 is recorded, and what it changes in a
   layout is followed, before `0.1.0`: after it, each such change is `0.2.0`.
   Then one commit carries the versions and constraints; the gate and the
   release script pass on it; the master tags it `jet-YYYY-MM-DD`; the owner
   publishes `jet_core`, checks it, publishes `jet_charts_core`, and checks
   that. An app that waits for E4 and not for pub.dev can have an earlier tag,
   in the form of `0029`.

9. **Only the owner publishes.** No session, script or CI job holds a
   credential or runs `dart pub publish` without `--dry-run`. Accepting this
   record is not the permission to publish a given version.

## Consequences

- A version cannot be taken back. pub.dev lets the owner retract one within
  seven days, which hides it from new resolutions and deletes nothing. The
  names are held for good.
- An app pinned to an older sha keeps working. One that moves its sha past
  point 2's commit must change to the form of point 3 in the same edit;
  listing all four by git then fails with "is forbidden". The migration guide
  shows both.
- Between that commit and the upload, an app can take `main` only with the
  overrides of point 3. The time between them is kept to the release itself.
- `jet_charts_flutter` and `jet_office` can use a core change on `main` at
  once, but from the first core change after a release an app takes a newer
  `main` only with the next core release or the overrides. This is
  the price of an app that can also use `jet_print`.
- After a minor of a core, an app that uses `jet_print` and the newest
  `jet_office` waits for a `jet_print` release with the wider range, or
  overrides.
- The two lower SDK bounds stay `^3.9.0`. A package with a lower one, as
  `jet_print`'s `^3.6.0`, still resolves, on Dart 3.9 and later. The bound was
  not run on 3.9 when this was proposed; the release needs that run.

## Options not taken

- **Keep `path:` and rewrite the pubspec at publish time.** Today's app form
  would stay, but an app could not use `jet_print` beside it without
  overrides, for good, and the published pubspec would be in no commit.
- **Ask every app for `dependency_overrides` always.** It works in every row
  of the table, but it silences the version constraints that point 4 is for.
- **Publish all four.** It gives every app one source and ends the git form.
  It also puts the whole `jet_office` and widget API under a version promise
  now, for which nobody has asked. It stays open.

## Questions for the owner

Each has its options in the plan. What this record takes as the answer:

1. The app's form is point 3.
2. E4 comes before `0.1.0` (point 8).
3. The versions promise the output as in point 4.
4. The archive leaves out tests, docs and the Excel data (point 7).
5. The packages go up from the account that publishes `jet_print`; a verified
   publisher can take them over later.
6. This record is accepted.

## What this does not decide

- When `1.0.0` comes, and publishing `jet_charts_flutter` and `jet_office`.
- How far back fixes go: until a record says otherwise, only the newest minor
  gets them.
- Publishing from CI.
