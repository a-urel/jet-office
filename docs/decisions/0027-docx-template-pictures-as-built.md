# 0027 — DOCX template pictures as built: where T3 departs from 0026, and the owner's T3 rulings

**Status:** Accepted — 2026-12-10 (the owner accepted the code's behaviour
as recorded; proposed 2026-12-09)

**Review:** `docs/reviews/2026-12-09-decisions-0027-docx-template-pictures-as-built/`
(document-blob `f6fb9916ec10dc77d28445ae30983e3822b182cd`, commit
`fb72f14c24e88f9c276c85d09e72a02ce18febc0`)

Supersedes these sentences of
[`0026`](0026-docx-template-pictures-and-fixed-names.md), which is not
edited:

- Point 1, "`wp:docPr/@descr`, trimmed of white space, is exactly one value
  tag": point 4 below.
- Point 2, "a name that held the tag becomes `Picture <id>`, the `wp:docPr`
  id as read": point 1 below.
- Point 3, "The scan of opaque content also reads `wp:docPr/@descr` and
  `@name` of drawings in text boxes, content controls,
  `mc:AlternateContent` and tracked insertions, and reports a tag there as
  it reports one in text": point 3 below, which widens the list.
- Point 4, "the rest stays opaque and is written as read": point 2 below
  (a drawing sized relative to the page) and point 3 (what an anchor that
  is not one picture warns).
- Point 6, the list of names whose renaming is breaking: point 5 below adds
  the template warning codes.

It also answers, from the owner's T3 Word check of 2026-12-09
(`docs/word-checks.md`, "T3", Results), one question
[`0025`](0025-docx-template-sections-and-fill-rules.md) left open (point 7),
and records the owner's acceptance of a consequence of 0026's crop rule
(point 6). Neither 0024 nor 0025 is edited.

## Context

T3 is built and merged on `main` (`9b676e5`, `c60c0a0`, `849a401`,
`ff6acf2`) and the owner's Word check is recorded (`fb72f14`). The T3 plan
(`docs/superpowers/plans/2026-12-09-t3-docx-template-pictures.md`,
git-ignored) made rulings while building that 0026 does not state, or states
more narrowly than the code behaves. `docs/docx-model.md`, "What T3 does"
and "Pictures", has each rule with its test; a plan does not outlive its
branch, so the rules that differ from 0026 are recorded here, for the owner
to accept the code's behaviour or to ask for the code to change.

Each point below was checked against `lib/src/docx/template/`,
`lib/src/docx/drawing.dart` and their tests on 2026-12-09. Line numbers are
those of `fb72f14`.

## Decision

**The code's behaviour is the rule: a filled placeholder keeps no tag in its
name, a page-relative drawing keeps its size, a placeholder the fill cannot
fill where it stands warns, and the template warning codes are fixed
names.**

1. **The rename of a placeholder's name.** 0026, point 2: "a name that held
   the tag becomes `Picture <id>`, the `wp:docPr` id as read."
   The code renames every `wp:docPr/@name` that holds `{{`, whether or not
   the name decided the alt text (`placeholderNamedByTag` and
   `nameHoldsTag`, `lib/src/docx/template/pictures.dart:109` and `:238`), so
   a picture with `descr="{{logo}}"` and `name="{{imza}}"` is renamed too and
   its name makes no placeholder again. (A value's `description` that is
   itself a tag, such as `{{logo}}`, is written as given and makes the
   filled picture a placeholder of a later fill; the rename does not touch
   it.) A drawing whose
   `wp:docPr` has no `id` is renamed `Picture`, with no number and no
   trailing space (`renamedPictureName`, `lib/src/docx/drawing.dart:499`).
   Tests: `test/docx/template/pictures_test.dart`, "a name holding $name
   beside descr {{logo}} is renamed" (inline and anchored) and "a name that
   held the tag becomes Picture <id>"; `test/docx/drawing_rewrite_test.dart`,
   "a drawing without a docPr id is renamed Picture, no space".
   **Rule:** a read picture's name that holds `{{` becomes `Picture <id>`,
   the `wp:docPr` id as read, or `Picture` when there is none;
   `pic:cNvPr/@name` follows when it equalled it. A placeholder the API
   built in the same document (not yet saved) is built again without a
   name, so the save names it `Picture <id>` with the id the save gives
   (`filledPlaceholder`, `lib/src/docx/template/pictures.dart:154`).
2. **A drawing sized relative to the page keeps its size.** 0026, point 4:
   an anchored picture "may have its image replaced by points 1 and 2, its
   anchor kept at its top-left corner; the rest stays opaque". Point 2's box
   and fit say nothing of page-relative sizes. The code leaves `wp:extent`
   and `a:xfrm/a:ext` as read when the drawing holds `wp14:sizeRelH` or
   `wp14:sizeRelV` (`writeRewrittenDrawing`, `lib/src/docx/drawing.dart:343`,
   the facts read at `:459`), so the image fills the box as `stretch` would,
   whatever `fit` says. The reason is that Word sizes such a picture from
   its percentage, not from `wp:extent`; the owner's T3 check held no
   page-relative placeholder, so that is not checked in Word. Test: `test/docx/template/pictures_test.dart`, group
   "anchored", "wrap polygon and relative size kept".
   **Rule:** a placeholder sized relative to the page keeps its extent and
   its `wp14:sizeRelH` and `wp14:sizeRelV`; the new image fills it exactly.
3. **More placeholders the fill cannot reach are reported.** 0026, point 3
   lists drawings in "text boxes, content controls, `mc:AlternateContent`
   and tracked insertions". The code also reports:
   - a placeholder inside a field's result, with `templateTagMalformed`, as
     a text tag there is (0025, point 7) (`_pictureProblem`,
     `lib/src/docx/template/template_walk.dart:597`); test
     `test/docx/template/pictures_test.dart`, group "a placeholder the fill
     cannot reach", "in a field result is malformed";
   - an anchored drawing that is not one picture as the model reads an
     inline one (two graphics, a chart), with `templateTagNotTyped`
     (`lib/src/docx/template/template_walk.dart:522` to `:536`); test "an
     anchor with two graphics or a chart stays opaque and warns";
   - a drawing's alt text in the footnotes, endnotes and comments parts,
     whose text 0024 already scans, with `templateTagNotTyped` and a `null`
     location (0025, point 15) (`templateNoteParts`,
     `lib/src/docx/template/template_walk.dart:82`; `placeholdersInPart`,
     `lib/src/docx/template/opaque_scan.dart:59`; the listing and the fill
     each loop over those parts in `lib/src/docx/template/fill.dart`); test
     `test/docx/template/opaque_scan_test.dart`, "the alt text of a drawing
     in a footnote is found", which checks the scan only: no test asserts
     the fill's warning code, part and location for it.
   Some drawings are not scanned and so not reported, as for text tags:
   one inside a tracked deletion or a move source (`w:del`, `w:moveFrom`),
   which is gone from the visible text; one in `mc:Fallback`, which repeats
   its `mc:Choice`; one in the result of a `w:fldSimple` `MERGEFIELD`; and
   one in content or a part that cannot be read (`_opaque`,
   `lib/src/docx/template/template_walk.dart:651`; `_scan` and
   `placeholdersIn`, `lib/src/docx/template/opaque_scan.dart`).
   **Rule:** a `wp:docPr` whose `descr` or `name` holds `{{` and that the
   fill cannot fill where it stands is reported, with the code of where it
   stands, and the picture is not changed, except in the places just
   listed. A placeholder whose value is `null` stays silently (0026,
   point 2).
4. **U+FFFC is taken out of the alt text before it is matched.** 0026,
   point 1: the attribute, "trimmed of white space, is exactly one value
   tag". The code removes U+FFFC, the character the tag scan uses for
   content without text, before trimming and matching, so `{{lo￼go}}`
   is `{{logo}}`, and the text a listing shows is the text matched
   (`placeholderAltText`, `lib/src/docx/template/pictures.dart:54`). White
   space is U+0020, U+00A0, tab, carriage return and line feed. Test:
   `test/docx/template/pictures_test.dart`, group "placeholderAltText",
   "U+FFFC is taken out before the scan, as from the listed text".
   **Rule:** as the code does.
5. **The template warning codes are fixed names.** 0026, point 6 lists the
   classes and members whose renaming is breaking after T3; it names no
   warning code, though the template's warnings are public as
   `DocxWarningCode` values. Before T3 shipped, with no release between,
   the owner approved the API review's renaming of three codes that mean
   any tag, since "placeholder" now means a picture placeholder (merged in
   `ff6acf2`): `templatePlaceholderInRevision` is `templateTagInRevision`,
   `templatePlaceholderInContentControl` is `templateTagInContentControl`
   and `templatePlaceholderNotTyped` is `templateTagNotTyped`
   (`lib/src/docx/warnings.dart:113`, `:117`, `:123`). No other public
   name changed: the exports (`lib/jet_office.dart:462`) and the members of
   `lib/src/docx/template/template.dart` are exactly 0026's list. No test
   pins the code names as a list: `test/architecture/warning_messages_test.dart`
   checks that every code has its messages, and the uses in
   `test/docx/template/` fail to compile when a code is renamed.
   **Rule:** besides 0026's list, renaming or removing any of the fourteen
   template codes of `DocxWarningCode` (`templateValueMissing`,
   `templateTagMalformed`, `templateSectionMalformed`,
   `templateValueNotText`, `templateValueNotPicture`,
   `templateFormatWarning`, `templateSwitchUnsupported`,
   `templateFieldNotTyped`, `templateTagInRevision`,
   `templateTagInContentControl`, `templateTagNotTyped`,
   `templateRepeatDroppedAnnotation`, `templateRemovalDroppedAnnotation`,
   `templateLimitExceeded`) is a breaking change.
6. **A new image keeps the template's crop** (owner, 2026-12-09). 0026,
   point 2 keeps the crop (`a:srcRect`) and the T3 check asked whether that
   looks right. The owner accepts it: the crop is applied to the new image,
   though its visible part is stretched to the box when its ratio differs
   (in `t3_pictures.docx`, a visible part of 2.67 to 1 in a 3 to 1 box,
   about 12 % wider). No change to the code.
7. **A comment left with neither range nor reference** (owner, 2026-12-09).
   0025, What this does not decide: "whether Word for Mac accepts it is for
   the owner's T2 check". `t3_removed_comment.docx` opens in Word for Mac
   with no repair prompt and the comment is not shown. The fill keeps
   removing a section's comment range and reference while leaving the
   comment in the comments part, as now.

## Consequences

- The code and its tests change nothing; accepting this record accepts what
  they do. The "Names" row of `docs/docx-model.md`, "What T3 does", lists
  the fourteen codes of point 5.
- No new warning code. The renamed three keep their messages in `en`, `de`
  and `tr`; the native-speaker check of the changed messages stays open.
- `CHANGELOG.md` already records the rename of the three codes.

## What this does not decide

- A JPEG's EXIF orientation, which the fill does not read
  (`docs/docx-model.md`, "What T3 does"); a rotated photo shows as stored.
- Filling placeholders in footnotes, endnotes and comments, which stay
  opaque (0022).
- Everything 0026 leaves open.

## Review findings — 2026-12-09

One `/spec-review` round: Codex and Claude answered; Copilot failed (its
model was not available).

| # | sources | severity | finding | disposition | applied in |
|---|---|---|---|---|---|
| 1 | codex:major, claude:major | major | Point 3's "any placeholder is reported" ignores drawings never scanned: tracked deletions and move sources, `mc:Fallback`, a `fldSimple` `MERGEFIELD`'s result, unreadable content | accepted (`_opaque` in `template_walk.dart`, `_scan` in `opaque_scan.dart`) | Decision, point 3 |
| 2 | claude:major | major | Point 3's rule and the summary forget that a `null` value keeps a placeholder silently | accepted (`_pictureFor` in `fill.dart`) | Decision, summary and point 3 |
| 3 | claude:major | major | Point 4 changes 0026 point 1, which the supersedes list omits | accepted | header |
| 4 | codex:minor | minor | "never a placeholder again" is false when the value's description is itself a tag | accepted (`_pictureFor` writes the description as given; `placeholderAltText` reads it) | Decision, point 1 |
| 5 | claude:minor | minor | No test pins the fourteen code names; the "Names" row of `docs/docx-model.md` lists none | accepted | Decision, point 5; Consequences |
| 6 | claude:minor | minor | The footnote test checks the scan only, not the fill's warning | accepted | Decision, point 3 |
| 7 | claude:minor | minor | The bad `pic:cNvPr` id case has no test | accepted: the case was dropped | Decision, point 3 |
| 8 | claude:minor | minor | A placeholder the API built is named by the save's id, not the id as read | accepted (`filledPlaceholder` in `pictures.dart`) | Decision, point 1 |
| 9 | claude:minor | minor | Word's handling of a page-relative size is not in the owner's check | accepted | Decision, point 2 |
| 10 | claude:hunch | hunch | The commits cited may not be on `main` | accepted in part: `9b676e5`, `c60c0a0`, `849a401`, `ff6acf2` are on `main`; the rename's `54bb896` is not (squashed into `ff6acf2`), now cited as `ff6acf2` | Context; Decision, point 5 |
