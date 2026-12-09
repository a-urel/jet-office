F1 [major] Decision
claim: Point 3 guarantees that any unfilled wp:docPr whose descr or name holds {{ is reported.
evidence: lib/src/docx/template/opaque_scan.dart skips mc:Fallback; _InlineWalk._opaque in template_walk.dart skips w:del and w:moveFrom and returns without scanning a recognized fldSimple MERGEFIELD's result.
fix: State these exclusions explicitly and distinguish the scanned cases from the universal reporting guarantee.
F2 [minor] Decision
claim: Point 1 says a filled picture is never a placeholder again.
evidence: DocxTemplatePicture.description accepts {{logo}}; _pictureFor in fill.dart preserves those braces, and placeholderAltText in pictures.dart recognizes the resulting description as a placeholder on a subsequent listing or fill.
fix: Limit the guarantee to removing the original placeholder name and acknowledge that the supplied description can introduce another placeholder.
VERDICT: revise — Reporting and repeat-fill guarantees exceed the implemented behavior.
