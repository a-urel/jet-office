# 0029 — J5, jet side: what an app needs to move onto jet_charts

**Status:** Accepted — 2026-12-14 (the owner accepted it with the recommended answers to Q1 to Q12; proposed 2026-12-14)

Adds to [`0013`](0013-one-repository-workspace.md) (the workspace whose
packages an app now depends on from outside),
[`0015`](0015-drawingml-layer-imports.md) (the DrawingML layer reads the
layout's shares through the core's barrel),
[`0016`](0016-jet-charts-flutter-in-the-workspace.md) and
[`0023`](0023-chart-zoom-and-scroll-covered-in-the-end.md). It supersedes
three sentences:

- in [`0014`](0014-chart-phase-and-drawingml-layer.md), "Milestones", "J5
  Monépro's charts moved": J5 is the two halves of this record's decision;
- in `0014`, "The theme's export rule", that an app's theme opens "as the
  chart looks on screen": true except for rounded bar ends (point 5), the
  first look of an app's theme a file cannot carry;
- in [`0017`](0017-every-excel-chart-kind-eventually.md), "Milestones J4 and
  J5 keep their scope and order": J5's scope is this record's, and Excel's
  other scatter styles and a bar chart's secondary axis, which
  `packages/jet_charts_core/AGENTS.md` listed as open for J5, move to a later
  milestone, J6 (point 10).

`packages/jet_charts_core/docs/parity.md`, which is a page and not a record,
says a pie's label threshold is screen only; point 4 changes that.

## Context

J4 and its Excel checks (E1, E2, E3) are done, and C3 (the DOCX chart host)
is built. `0014` names J5 as the consumer moving its charts onto `JetChart`.
That move happens in the consumer's own repository, which has its own lead
and is not this repository's scope. This repository is public; from J5 on it
takes no new consumer data, colours, fonts or code. The chart packages' own
files that name the consumer today (11, among them the gallery's app theme
page and `parity.md`) are renamed; accepted records, owner files, the root
`AGENTS.md` and history stay as they are. What this repository owes the move
is the jet side: the open items an app needs, what an app hits when it
replaces another chart library, and a guide.

The evidence (the plan's Part 1, 2026-12-14):

- No theme value rounds a bar's end, a look many app chart libraries have and
  Excel has not.
- `ChartDataLabels.minShare` hides small slices' labels on screen; a written
  file shows them all, so an exported dashboard differs from the screen.
- `JetChart` does not lay out again when a font loads after its first frame,
  passes no font fallback to its measurer, and gives every chart its own text
  cache.
- All packages are `publish_to: none`. A probe (a bare clone, a tag, and
  throwaway apps resolving by `git: url: file://…`) showed that
  `resolution: workspace` and the path dependencies between the packages
  resolve from outside the workspace: pub resolves a path dependency inside a
  git dependency at the full commit sha. A package the app lists that another
  listed package also depends on must therefore name that same full sha; at a
  tag, a branch or a short sha pub refuses it ("… is forbidden", "… is
  required").
- No guide maps another chart library's ideas to this one.
- The consumer's needs, as far as the owner knows them, hold no scatter chart
  with lines and no bar chart with a second axis; the consumer's lead is
  asked for the full list, and the jet side does not wait for it.

## Decision

**J5 has two halves. The jet side, in this repository, closes the gaps below
and ends with the owner's E4 Excel check; the consumer's move is the
consumer's, planned and run by its own lead, and starts from the commit the
jet side's tag names.**

1. **What the jet side holds.** Four packages: rounded bar ends on screen
   (P1), the label threshold in files (P2), the app surface of points 6 to 8
   (P3), and a migration guide
   (`packages/jet_charts_flutter/docs/migrating.md`), a dashboard page in
   the gallery, a dashboard benchmark, the renames above and the owner's E4
   check of the gallery and of `jet_office`'s own files (P4).
2. **Scatter styles** are not in J5 (point 10).
3. **A bar chart's secondary axis** is not in J5 (point 10).
4. **The label threshold in files.** The labels a pie or donut leaves out
   on screen because their slices are under `minShare` are written as
   deleted point labels, in the form Excel writes for a label deleted by
   hand (read from the owner's `chart_reference_j5.xlsx`), so the file leaves
   out the same ones; labels hidden on screen only because they collide stay
   in the file, as Excel shows them. The shares are the layout's own
   (`sliceShares`, exported for this), and writer and layout skip the same
   slices. Read back, no delete gives `minShare` 0; otherwise the threshold
   is the smallest labelled share over all series, typed when every deleted
   share is below it and writing it gives the same deletes; with every label
   deleted, 1 is tried; any other set is kept as read. `minShare` thus
   round-trips as its deletes, not always as its value.
5. **Rounded bar ends, screen only.** `ChartTheme.barCornerRadius`, 0 in
   the Office theme. A file has square bars: Excel's bars have no corners.
   This is a deliberate difference of an app's theme, recorded in
   `parity.md`, and allowed by `0014`'s second anti-goal because the Office
   theme, the one that promises Excel's look, keeps it off.
6. **Fonts.** `JetChart` lays out again, with a new text measurer, when the
   system's fonts change, and takes a font fallback list.
7. **Defaults.** `JetChartDefaults`, a widget with a theme, a locale,
   strings and a fallback list, which a chart's own values override; for
   that, `JetChart.locale` and `JetChart.strings` become nullable (a breaking
   change of an unpublished package). Whether the charts under one scope
   share a text measurer is decided by measurement before it is built: the
   median RSS growth of a 12-tile page over an empty page, and the live
   painter count, over five runs; sharing is built if it cuts both by at
   least 20 %, and otherwise the scope carries values only. Either outcome
   is this decision; the figures are recorded in
   `packages/jet_charts_flutter/docs/benchmark.md`.
8. **Consumption.** An app depends on the jet packages by git. Every jet
   package it lists names the same repository and the same full 40-character
   commit sha as `ref:`. A git tag, one per repository state
   (`jet-YYYY-MM-DD`, its message listing the packages' versions), names that
   commit for people; it is not the `ref:`. The master cuts it on `main`
   after the owner's E4 is recorded. A script outside the gate proves the
   four packages resolve together at the sha. Publishing to pub.dev, which
   the design spec called "release 0.1", is deferred and needs its own
   record.
9. **Names.** Fixed by this record: `ChartTheme.barCornerRadius`;
   `ChartCorners` with `topLeft`, `topRight`, `bottomRight`, `bottomLeft`;
   `RectPrimitive.cornerRadius` and `RectPrimitive.corners`; `sliceShares`;
   `JetChart.fontFamilyFallback`; `JetChartDefaults`. `jet_office` re-exports
   none of them: `ChartCorners` is a drawing primitive's type, and the root
   re-exports the model.
10. **What J5 leaves.** Excel's other scatter styles (lines with or without
    markers, smooth) and a bar chart's secondary axis go to J6, which gets
    its own record and its own owner reference file; the plan keeps their
    worked-out rules as notes for it. Gradient fills, zoom and scroll
    (`0023`), a time-scale date axis and the kinds of `0017` are not in J5
    either; each gets its own record when the owner names a screen that
    needs one.

## Consequences

- A consumer's needs reach this repository only as the owner's answers, never
  from a session reading the consumer's code.
- `parity.md` loses the threshold's "screen only" and gains "Rounded
  corners, screen only"; "Scatter lines are not drawn" and "A bar chart has
  no secondary axis" stay until J6.
- The migration guide names scatter lines and a bar chart's secondary axis
  as not there yet, with a workaround.
- Until the owner's reference file and E4, the deleted-label form is an
  estimate; Excel wins where it differs.
- An app's lock file pins a commit, not a version; it reads no version
  constraint until the packages are published. The full-sha rule is proven,
  not assumed: the consumption script also checks that a tag still fails, so
  a pub change that lifts the need is noticed.
- No PR runs CI before a merge while GitHub billing is locked; each package
  of the plan that writes files runs the full validation chain locally
  instead.
