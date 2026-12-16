/// Content controls as placeholders of a template: a control whose `w:tag` is
/// one value tag, which the fill fills by the control's kind.
///
/// New in jet_office (decision 0030, point 7; D7 plan Rulings 19 to 21);
/// quds_office_engine has no template fill, so this is not ported from Quds.
/// The tag grammar is `tag_scanner.dart`'s, the writes of a control's value
/// `content_control_edits.dart`'s.
library;

import '../model/blocks.dart';
import '../model/content_control_edits.dart';
import '../model/content_controls.dart';
import '../model/inlines.dart';
import '../model/property_set.dart';
import '../model/run_content.dart';
import '../warnings.dart';
import 'paragraph_text.dart' show nonText;
import 'pictures.dart';
import 'tag_scanner.dart';

/// The `w:tag` of a control that asks to be a placeholder: it holds `{{`.
final class ControlTag {
  /// Creates a tag of [text] that is [tag], with what stops it being filled.
  const ControlTag(this.text, this.tag, this.problem);

  /// The attribute trimmed of U+0020, U+00A0, tab, CR and LF, without
  /// U+FFFC: what a listing shows and a warning names.
  final String text;

  /// The tag the whole of [text] is, a section tag too; `null` when [text]
  /// is anything else with `{{`.
  final ParsedTag? tag;

  /// What stops a fill for the form of the tag or the control's kind, or
  /// `null`: `templateTagMalformed` for what is not one tag and for a format
  /// on a picture control's, `templateSectionMalformed` for a section tag,
  /// `templateTagNotTyped` for a kind a fill does not fill.
  final DocxWarningCode? problem;
}

/// The tag of [control], when it asks to be a placeholder, else `null`: a
/// `w:tag` without `{{` is an ordinary control's.
ControlTag? controlTagOf(DocxContentControl control) {
  final String? written = control.tag;
  if (written == null || !written.contains('{{')) return null;
  final String text = trimAltText(written.replaceAll(nonText, ''));
  final List<TagMatch> matches = scanTags(text);
  final ParsedTag? tag =
      matches.length == 1 &&
          matches.single.start == 0 &&
          matches.single.end == text.length
      ? matches.single.tag
      : null;
  final DocxWarningCode? problem;
  if (tag == null) {
    problem = DocxWarningCode.templateTagMalformed;
  } else if (tag.kind != TagKind.value && tag.kind != TagKind.current) {
    problem = DocxWarningCode.templateSectionMalformed;
  } else if (control.type == DocxContentControlType.picture) {
    // As a picture placeholder's alt text (decision 0026).
    problem = tag.format == null ? null : DocxWarningCode.templateTagMalformed;
  } else {
    problem = _isFilled(control.type)
        ? null
        : DocxWarningCode.templateTagNotTyped;
  }
  return ControlTag(text, tag, problem);
}

bool _isFilled(DocxContentControlType type) => switch (type) {
  DocxContentControlType.plainText ||
  DocxContentControlType.richText ||
  DocxContentControlType.comboBox ||
  DocxContentControlType.dropDownList ||
  DocxContentControlType.date ||
  DocxContentControlType.checkBox ||
  DocxContentControlType.picture => true,
  DocxContentControlType.docPart ||
  DocxContentControlType.repeatingSection ||
  DocxContentControlType.repeatingSectionItem ||
  DocxContentControlType.group ||
  DocxContentControlType.citation ||
  DocxContentControlType.bibliography ||
  DocxContentControlType.equation ||
  DocxContentControlType.other => false,
};

/// A picture a control shows: the run holding it, and the typed picture or
/// the anchored one.
typedef ControlPicture = ({
  DocxRun run,
  DocxPicture? picture,
  AnchoredPlaceholder? anchored,
});

/// The one picture [control] shows, typed or anchored, or `null` when it
/// shows none or several: those of its paragraphs, tables, hyperlinks and the
/// controls in it, not one in a field or in opaque content.
ControlPicture? controlPictureOf(DocxContentControl control, int maxDepth) {
  final List<ControlPicture> found = <ControlPicture>[];
  void inlines(List<DocxInline> list) {
    for (final DocxInline inline in list) {
      switch (inline) {
        case DocxRun():
          for (final DocxRunContent c in inline.content) {
            if (c is DocxPicture) {
              found.add((run: inline, picture: c, anchored: null));
            } else if (c is DocxOpaqueRunContent) {
              final drawing = anchoredPictureOf(c, maxDepth);
              if (drawing == null) continue;
              found.add((
                run: inline,
                picture: null,
                anchored: (content: c, drawing: drawing),
              ));
            }
          }
        case DocxHyperlink():
          inlines(inline.inlines);
        case DocxInlineContentControl():
          inlines(inline.inlines);
        case DocxField() ||
            DocxBookmarkStart() ||
            DocxBookmarkEnd() ||
            DocxOpaqueInline():
          break;
      }
    }
  }

  void blocks(List<DocxBlock> list) {
    for (final DocxBlock block in list) {
      switch (block) {
        case DocxParagraph():
          inlines(block.inlines);
        case DocxTable():
          for (final DocxTableRow row in block.rows) {
            for (final DocxTableCell cell in row.cells) {
              blocks(cell.blocks);
            }
          }
        case DocxBlockContentControl():
          blocks(block.blocks);
        case DocxOpaqueBlock():
          break;
      }
    }
  }

  switch (control) {
    case DocxInlineContentControl():
      inlines(control.inlines);
    case DocxBlockContentControl():
      blocks(control.blocks);
  }
  return found.length == 1 ? found.single : null;
}

/// The content controls around [control], the innermost first.
List<DocxContentControl> controlsAroundControl(DocxContentControl control) =>
    switch (control) {
      DocxInlineContentControl() => controlsAroundInline(control),
      DocxBlockContentControl() => <DocxContentControl>[
        ...blockControlsAround(control),
      ],
      _ => const <DocxContentControl>[],
    };

/// The content controls around [inline], the innermost first: those of its
/// paragraph, then those of the blocks around it.
List<DocxContentControl> controlsAroundInline(DocxInline inline) {
  final DocxParagraph? paragraph = paragraphOf(inline);
  return <DocxContentControl>[
    ...inlineControlsAround(inline),
    if (paragraph != null) ...blockControlsAround(paragraph),
  ];
}

/// Fills the placeholder [control], whose tag is [tag], with [write], which
/// writes its value: its `w:tag` becomes the tag's bare name, or goes for
/// `{{.}}`, which has none, and the controls around it are readied for
/// content of their own.
void fillControl(
  DocxContentControl control,
  ParsedTag tag,
  void Function() write,
) {
  write();
  final PropertySet properties = contentControlDataOf(control).properties;
  // Not the setter of the tag, which refuses a name longer than Word writes.
  if (tag.path.isEmpty) {
    properties.clearChild('tag');
  } else {
    properties.setValue('tag', tag.path.join('.'));
  }
  controlsAroundControl(control).forEach(beginContentControlWrite);
}

/// The write that shows [text] in [control], one of a text, list or date
/// kind, or `null` when it is a drop-down that does not list [text]. An empty
/// text empties any of them.
void Function()? controlTextWrite(DocxContentControl control, String text) {
  if (control.type == DocxContentControlType.dropDownList && text.isNotEmpty) {
    if (findContentControlItem(control.items, text) == null) return null;
    return () => selectContentControlItem(control, text);
  }
  return () => setContentControlText(control, text);
}
