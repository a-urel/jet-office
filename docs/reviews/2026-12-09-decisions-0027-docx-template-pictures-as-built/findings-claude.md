F1 [major] Decision, point 3 (and the bold summary sentence)
claim: "any `wp:docPr` whose `descr` or `name` holds `{{` and that the fill does not fill is reported"; "every placeholder the fill cannot reach warns".
evidence: `_pictureFor` in `lib/src/docx/template/fill.dart` returns without a warning for a `null` value, as 0026 point 2 rules and the `docs/docx-model.md` row "A bad value" tests ("null keeps it silently").
fix: Narrow the rule to placeholders that cannot be filled where they stand, and except the `null` value.

F2 [major] Decision, point 3
claim: The same "any … is reported" rule, with no exception for where the drawing stands.
evidence: `_InlineWalk._opaque` in `template_walk.dart` returns before scanning `w:del` and `w:moveFrom`; `_scan` in `opaque_scan.dart` skips `mc:Fallback`; `placeholdersIn` and `placeholdersInPart` return an empty list for content that cannot be read.
fix: List these unreported cases as exceptions in the rule, or ask for the code to change.

F3 [major] Header ("Supersedes these sentences of 0026")
claim: The superseded sentences are in 0026 points 2, 3, 4 and 6 only.
evidence: Decision point 4 changes 0026 point 1 ("trimmed of white space, is exactly one value tag"): `placeholderAltText` removes U+FFFC first, so `{{lo￼go}}` matches, and `_isSpace` fixes the white-space set.
fix: Add 0026 point 1's sentence to the supersedes list, pointing to point 4.

F4 [minor] Decision, point 5 and Consequences
claim: Renaming any of the fourteen template codes is breaking, tested by the two `warning_messages_test.dart` files; "`docs/docx-model.md` change[s] nothing".
evidence: The fourteen codes match `DocxWarningCode` in `warnings.dart`, but `AGENTS.md` describes those tests as checking that messages exist and that the generated page is fresh (test bodies not read). The "Names" row of `docs/docx-model.md`, "What T3 does", lists six classes and no warning code.
fix: Name a test that pins the fourteen code names and say the "Names" row gains them, or state that the rule has no test.

F5 [minor] Decision, point 3, third bullet
claim: A drawing's alt text in a notes part is reported with `templateTagNotTyped` and a `null` location, tested by "the alt text of a drawing in a footnote is found".
evidence: That test in `opaque_scan_test.dart` asserts only what `placeholdersInPart` returns. The cited `fill.dart` site is `listTemplateTags`; the fill's own warning is raised in a separate loop of `_Fill`, and neither the code nor the location is asserted there.
fix: Cite a test that asserts the warning code, part and `null` location for a drawing in a notes part, or add one.

F6 [minor] Decision, point 3, second bullet
claim: An anchor whose `pic:cNvPr` has no whole-number `id` warns `templateTagNotTyped`, under the test "an anchor with two graphics or a chart stays opaque and warns".
evidence: `readDrawingPic` in `lib/src/drawingml/picture.dart` does return `null` for such an id, but the cited test has only the "two graphics" and "a chart" cases; `pictures_test.dart` has no bad-`cNvPr`-id case.
fix: Drop the `cNvPr` case from the bullet or name a test that covers it.

F7 [minor] Decision, point 1 (Rule)
claim: A name holding `{{` becomes `Picture <id>`, "the `wp:docPr` id as read, or `Picture` when there is none".
evidence: For a placeholder the API built, `filledPlaceholder` in `pictures.dart` passes `name: null` to `checkedPicture`, so the save names it `Picture <id>` with the id the save gives; that is neither the id as read nor a bare `Picture`.
fix: State the built-picture case in the rule.

F8 [minor] Decision, point 2
claim: "Word sizes such a picture from its percentage, not from `wp:extent`", so keeping the extent and ignoring `fit` is right.
evidence: `docs/word-checks.md`, "T3", has no page-relative file: `t3_anchored` is described only as "In Front of Text" and "Square". `sizeRel` was found only in unit tests (`pictures_test.dart`, `drawing_rewrite_test.dart`), in a search limited to the template tests and fixture sources.
fix: Mark the Word behaviour as unchecked by the owner, or add a page-relative placeholder to the T3 check before acceptance.

F9 [hunch] Context
claim: T3 is merged in `9b676e5`, `c60c0a0`, `849a401`, `ff6acf2`, and the rename was approved in `54bb896`.
evidence: not checked (read-only tools could not reach git objects; only `849a401`, `ff6acf2` and `fb72f14` appear in the session's recent commits).
fix: Confirm the three other hashes exist on the main branch before acceptance.

VERDICT: revise — Point 3's rule overstates what is reported; supersedes list omits 0026 point 1; several cited tests do not cover claims.
