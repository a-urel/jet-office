/// Picture placeholders of a template: a picture whose alternative text is
/// one value tag, which the fill gives a new image in the picture's box.
///
/// New in jet_office (decision 0026, T3 plan Rulings 6 to 11, 15 and 16);
/// quds_office_engine has no template fill, so this is not ported from Quds.
/// The alt text is `wp:docPr/@descr`, else `@name` (Word for Mac's Alt Text
/// pane writes `descr`); `@title` is not read. The tag grammar is
/// `tag_scanner.dart`'s.
library;

import '../../common/image.dart' show checkImage;
import '../../opc/ooxml.dart' show Ns;
import '../drawing.dart' show InlineDrawing, emuPerPoint, readAnchoredDrawing;
import '../model/inlines.dart' show DocxRun, setRunContent;
import '../model/run_content.dart';
import '../story_reader.dart' show readerOfCaptured;
import 'paragraph_text.dart' show nonText;
import 'tag_scanner.dart';
import 'template.dart' show DocxTemplatePicture, DocxTemplatePictureFit;

/// The alt text of a picture that asks to be a placeholder: it holds `{{`.
final class PlaceholderAltText {
  /// Creates an alt text of [text] whose tag is [tag].
  const PlaceholderAltText(this.text, this.tag);

  /// The attribute that decides, trimmed of U+0020, U+00A0, tab, CR and LF,
  /// without U+FFFC: what a listing shows and a warning names.
  final String text;

  /// The tag the whole of [text] is: a value tag without a format, or
  /// `{{.}}`; `null` when [text] is anything else with `{{` (text around
  /// the tag, a format, a section tag, two tags), which is malformed.
  final ParsedTag? tag;
}

/// The alt text of a picture whose `wp:docPr` has [descr] and [name], when
/// it asks to be a placeholder (Ruling 6), else `null`.
///
/// When [descr] holds `{{` at all, it alone decides: exactly one value tag
/// without a format, or `{{.}}`, after trimming makes a placeholder;
/// anything else is malformed and [name] is not read. [name] decides only
/// when [descr] is absent or holds no `{{`. Neither holding `{{` gives
/// `null`. U+FFFC is taken out before the scan.
PlaceholderAltText? placeholderAltText({
  required String? descr,
  required String? name,
}) {
  final String? decides = _descriptionDecides(descr)
      ? descr
      : nameHoldsTag(name)
      ? name
      : null;
  if (decides == null) return null;
  // U+FFFC, the scan's stand-in for content without text, goes before the
  // scan, so the text listed is the text scanned.
  final String text = trimAltText(decides.replaceAll(nonText, ''));
  final List<TagMatch> matches = scanTags(text);
  ParsedTag? tag;
  if (matches.length == 1) {
    final TagMatch m = matches.single;
    final ParsedTag? parsed = m.tag;
    if (m.start == 0 &&
        m.end == text.length &&
        parsed != null &&
        parsed.format == null &&
        (parsed.kind == TagKind.value || parsed.kind == TagKind.current)) {
      tag = parsed;
    }
  }
  return PlaceholderAltText(text, tag);
}

/// The alt text of the typed picture [picture], as [placeholderAltText]
/// reads it.
PlaceholderAltText? pictureAltText(DocxPicture picture) =>
    placeholderAltText(descr: picture.description, name: picture.name);

/// What the anchored picture [content] states, when it is a `w:drawing`
/// holding one `wp:anchor` that shows one `pic:pic` (Ruling 16), else
/// `null`. Content that cannot be read is no anchored picture. Content whose
/// image was replaced states its new box, name and description, as a
/// replaced inline picture reads them, so a filled placeholder is none.
InlineDrawing? anchoredPictureOf(DocxOpaqueRunContent content, int maxDepth) {
  if (content.namespaceUri != Ns.w || content.localName != 'drawing') {
    return null;
  }
  final InlineDrawing? read;
  try {
    read = readAnchoredDrawing(
      readerOfCaptured(opaqueRunContentXml(content), maxDepth),
    );
  } on Exception {
    return null;
  }
  final PictureReplacement? replacement = anchoredPictureReplacement(content);
  if (read == null || replacement == null) return read;
  return (
    widthPt: replacement.cx / emuPerPoint,
    heightPt: replacement.cy / emuPerPoint,
    name: replacement.name,
    description: replacement.description,
    embedId: null,
  );
}

/// Whether a fill renames the placeholder [picture] `Picture <id>`: its
/// name holds `{{`, whether or not the name decided its alt text, so the
/// filled picture is never a placeholder again.
bool placeholderNamedByTag(DocxPicture picture) => nameHoldsTag(picture.name);

/// Whether a picture's name [name] holds `{{`, so a fill renames it.
bool nameHoldsTag(String? name) => name != null && name.contains('{{');

/// Whether a picture's description [descr] decides its alt text (Ruling 6):
/// it holds `{{` at all. When it does not, the name is read instead.
bool _descriptionDecides(String? descr) =>
    descr != null && descr.contains('{{');

/// The picture that shows [value]'s image where the placeholder [read]
/// stood, or `null`, changing nothing, when the image is not a PNG or JPEG
/// whose size reads (Ruling 11).
///
/// The image fills [read]'s box as [value]'s fit says (Ruling 7): a box
/// that does not read or has a zero side takes the image's own size. The
/// new picture describes itself with [description], already scrubbed of
/// characters XML forbids (`null` removes the alt text), and is named
/// `Picture <id>` when [renameFromTag] (Ruling 8). A picture read keeps its
/// element, which each save rewrites; one the API built is built again at
/// the new size.
DocxPicture? filledPlaceholder(
  DocxPicture read,
  DocxTemplatePicture value, {
  required String? description,
  required bool renameFromTag,
}) {
  final ({int width, int height}) pixels;
  try {
    pixels = checkImage(value.image);
  } on ArgumentError {
    // RangeError included: bytes are data, never a programmer error here.
    return null;
  }
  final ({int? cx, int? cy}) box = pictureExtentEmu(read);
  final ({int cx, int cy}) size = fitImageInBox(
    cx: box.cx,
    cy: box.cy,
    pixelWidth: pixels.width,
    pixelHeight: pixels.height,
    stretch: value.fit == DocxTemplatePictureFit.stretch,
  );
  if (pictureXml(read) == null) {
    // A built picture's box is at most the largest side a built picture
    // takes, so the fitted size passes checkedPicture's check.
    return checkedPicture(
      value.image,
      widthPt: size.cx / emuPerPoint,
      heightPt: size.cy / emuPerPoint,
      name: renameFromTag ? null : builtPictureName(read),
      description: description,
    );
  }
  return replacedPicture(
    read,
    value.image,
    cx: size.cx,
    cy: size.cy,
    description: description,
    renameFromTag: renameFromTag,
  );
}

/// The picture a text tag whose value is [value] becomes, or `null`,
/// changing nothing, when it cannot be built (Ruling 11): the image is not a
/// PNG or JPEG whose size reads, or a side computed from the one given
/// passes `maxPictureSidePt`.
///
/// It is built as `DocxParagraph.addPicture` builds one (Ruling 12): sized
/// by [value]'s `widthPt` and `heightPt`, else by the image's pixels at 96
/// dpi, scaled down to the largest side; without a name, so the save names
/// it `Picture <id>`; described by [description], already scrubbed of
/// characters XML forbids (`null` for none).
DocxPicture? taggedPicture(
  DocxTemplatePicture value, {
  required String? description,
}) {
  try {
    return checkedPicture(
      value.image,
      widthPt: value.widthPt,
      heightPt: value.heightPt,
      description: description,
    );
  } on ArgumentError {
    // RangeError included: the image's bytes and a side computed from its
    // ratio are data. The sides given, the name and the description were
    // checked before, so nothing else throws here.
    return null;
  }
}

/// The opaque content that shows [value]'s image where the anchored
/// placeholder [site] stood (Ruling 16), or `null`, changing nothing, when
/// the image is not a PNG or JPEG whose size reads (Ruling 11).
///
/// The image fills the drawing's box as [filledPlaceholder] fills an inline
/// one's, except that a drawing sized relative to the page keeps its box, as
/// with `stretch`; the position and the wrapping stay. [description] and
/// the renaming are as there: the name becomes `Picture <id>` when it holds
/// `{{`.
DocxOpaqueRunContent? filledAnchoredPlaceholder(
  AnchoredPlaceholder site,
  DocxTemplatePicture value, {
  required String? description,
}) {
  final ({int width, int height}) pixels;
  try {
    pixels = checkImage(value.image);
  } on ArgumentError {
    // RangeError included: bytes are data, never a programmer error here.
    return null;
  }
  final ({int? cx, int? cy}) box = anchoredExtentEmu(site.content);
  final ({int cx, int cy}) size = fitImageInBox(
    cx: box.cx,
    cy: box.cy,
    pixelWidth: pixels.width,
    pixelHeight: pixels.height,
    stretch:
        value.fit == DocxTemplatePictureFit.stretch ||
        anchoredSizedToPage(site.content),
  );
  return replacedAnchoredPicture(
    site.content,
    value.image,
    cx: size.cx,
    cy: size.cy,
    description: description,
    renameFromTag: nameHoldsTag(site.drawing.name),
  );
}

/// An anchored picture placeholder: its opaque `content` and what its
/// drawing states, as the walk found them.
typedef AnchoredPlaceholder = ({
  DocxOpaqueRunContent content,
  InlineDrawing drawing,
});

/// Puts [next] in the place of [old] in [run]'s content as one recorded
/// edit of the run (`setRunContent`), so an undo shows [old] again. [old]
/// is found by identity when the edit is applied; that [run] still holds it
/// is asserted, and without assertions nothing happens when it does not.
void swapRunContent(DocxRun run, DocxRunContent old, DocxRunContent next) {
  final List<DocxRunContent> content = run.content;
  final int i = content.indexWhere((DocxRunContent c) => identical(c, old));
  // The walk found [old] in [run] and no edit of the fill removes it.
  assert(i >= 0, 'the run no longer holds the content to swap');
  if (i < 0) return;
  setRunContent(
    run,
    <DocxRunContent>[...content.sublist(0, i), next],
    '',
    content.sublist(i + 1),
    addRemoved: true,
  );
}

bool _isSpace(int unit) =>
    unit == 0x20 ||
    unit == 0xA0 ||
    unit == 0x09 ||
    unit == 0x0D ||
    unit == 0x0A;

/// [s] without the U+0020, U+00A0, tab, CR and LF around it, as a tag held by
/// an attribute is read.
String trimAltText(String s) {
  int a = 0;
  int b = s.length;
  while (a < b && _isSpace(s.codeUnitAt(a))) {
    a++;
  }
  while (b > a && _isSpace(s.codeUnitAt(b - 1))) {
    b--;
  }
  return s.substring(a, b);
}
