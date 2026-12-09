/// [DocxPicture]: an inline picture, `w:drawing` holding one `wp:inline`.
///
/// Not ported from Quds; written for jet_office. It is a part of the run
/// content's library because [DocxRunContent] is sealed.
///
/// A picture read from a file keeps its element and is written as read, so
/// nothing of it changes in the part (plan D5, Ruling 5); the model reads its
/// size, name, description and image and does not edit them. It is removed
/// with its run. Internally its image can be replaced ([replacedPicture], T3
/// plan P1): the new picture shares the read element, and each save rewrites
/// that drawing for the new image and gives the image its media part and
/// relationship as for a built picture.
///
/// A picture the API builds (`DocxParagraph.addPicture`, Ruling 6) holds its
/// image, its size and what it was given; [checkedPicture] checks them before
/// anything changes. What a file needs beyond that (the media part, the image
/// relationship of the part the picture is in, the `wp:docPr` id and the
/// default name) is not in the model: each save gives it and takes it back
/// once the file is written (Rulings 7 and A), so a built picture works in
/// any part of any document.
part of 'run_content.dart';

/// An inline picture: a `w:drawing` that holds one `wp:inline` showing one
/// `pic:pic`. An anchored (floating) picture, a chart, a shape and a group
/// are [DocxOpaqueRunContent].
///
/// Its text is empty. A picture read from a file is written as read; one
/// built with `DocxParagraph.addPicture` is written by each save, with the
/// media part, relationship and id that save gives it.
final class DocxPicture extends DocxRunContent {
  DocxPicture._read(
    OpaqueXml this._xml,
    this.widthPt,
    this.heightPt,
    this.name,
    this.description,
    this._embedId,
    this._resolveImage,
  ) : _built = null,
      _givenName = null,
      _replacement = null,
      super(const <KeptAttribute>[]);

  DocxPicture._replaced(OpaqueXml this._xml, PictureReplacement replacement)
    : _replacement = replacement,
      widthPt = replacement.cx / emuPerPoint,
      heightPt = replacement.cy / emuPerPoint,
      name = replacement.name,
      description = replacement.description,
      _embedId = null,
      _resolveImage = null,
      _built = null,
      _givenName = null,
      super(const <KeptAttribute>[]);

  DocxPicture._built(
    OfficeImage this._built,
    double this.widthPt,
    double this.heightPt,
    String? name,
    this.description,
  ) : _xml = null,
      _embedId = null,
      _resolveImage = null,
      _givenName = name,
      _replacement = null,
      name = name ?? '',
      super(const <KeptAttribute>[]);

  /// The element read; `null` for a built picture.
  final OpaqueXml? _xml;
  final String? _embedId;
  final OfficeImage? Function(String id)? _resolveImage;

  /// The image a built picture shows; `null` for one read.
  final OfficeImage? _built;

  /// The name the API gave a built picture, `null` for none.
  final String? _givenName;

  /// What replaced the image of a read picture; `null` for one as read and
  /// for one built.
  final PictureReplacement? _replacement;

  /// The width in points (`wp:extent`'s `cx`, 12,700 EMU to the point), or
  /// `null` when it is missing or not a non-negative whole number.
  final double? widthPt;

  /// The height in points (`wp:extent`'s `cy`), or `null` as [widthPt].
  final double? heightPt;

  /// The picture's name (`wp:docPr`'s `name`), empty when it has none. A
  /// picture built without a name reads empty, and each save names it
  /// `Picture <id>` after the `wp:docPr` id that save gives it.
  final String name;

  /// The picture's description, its alternative text (`wp:docPr`'s `descr`),
  /// or `null`.
  final String? description;

  /// The image the picture shows: the media part its `r:embed` names in the
  /// relationships of the part the picture was read from, found on the first
  /// read and kept; `null` when it has no `r:embed` (a linked picture has an
  /// `r:link`), when the relationship is missing, external or not of the
  /// image type, when its target is no part of the file or cannot be read,
  /// and when the part's relationships cannot be read.
  ///
  /// The format is the signature's ([OfficeImage.format]): `null` for a GIF
  /// or EMF, which are given all the same. Pictures that show one media part
  /// share one [OfficeImage]. A story's relationships are peeked, never
  /// marked for rewriting, so reading this changes no part's bytes at save.
  ///
  /// A built picture gives the image it was built with.
  late final OfficeImage? image = _findImage();

  OfficeImage? _findImage() {
    final OfficeImage? built = _built ?? _replacement?.image;
    if (built != null) return built;
    final String? id = _embedId;
    final OfficeImage? Function(String)? resolve = _resolveImage;
    if (id == null || resolve == null) return null;
    return resolve(id);
  }

  @override
  String toString() => 'DocxPicture($name)';
}

/// A picture read from the `w:drawing` [xml] captured: [widthPt], [heightPt],
/// [name] and [description] as `readInlineDrawing` found them, [embedId] the
/// `r:embed` of its blip and [resolveImage] the image a relationship id of
/// its part names, or `null` when the part has no relationships to ask.
DocxPicture readPicture(
  OpaqueXml xml, {
  required double? widthPt,
  required double? heightPt,
  required String name,
  required String? description,
  required String? embedId,
  required OfficeImage? Function(String id)? resolveImage,
}) => DocxPicture._read(
  xml,
  widthPt,
  heightPt,
  name,
  description,
  embedId,
  resolveImage,
);

/// A new picture that shows what [picture] shows, for a copy of its run: one
/// read keeps its element, its size, name and description and finds its
/// image as [picture] does; one the API built keeps its image, size, name and
/// description. A save gives each its own drawing id.
DocxPicture copyOfPicture(DocxPicture picture) {
  final OpaqueXml? xml = picture._xml;
  final PictureReplacement? replacement = picture._replacement;
  if (xml != null && replacement != null) {
    return DocxPicture._replaced(xml, replacement);
  }
  if (xml != null) {
    return DocxPicture._read(
      xml,
      picture.widthPt,
      picture.heightPt,
      picture.name,
      picture.description,
      picture._embedId,
      picture._resolveImage,
    );
  }
  return DocxPicture._built(
    picture._built!,
    picture.widthPt!,
    picture.heightPt!,
    picture._givenName,
    picture.description,
  );
}

/// The element [picture] keeps, for the writer; `null` for a built picture.
/// A picture whose image was replaced keeps the element it was read with,
/// which the writer rewrites by [pictureReplacement].
OpaqueXml? pictureXml(DocxPicture picture) => picture._xml;

/// The image a built [picture] shows, or `null` for one read.
OfficeImage? builtPictureImage(DocxPicture picture) => picture._built;

/// The name the API gave a built [picture], `null` for none (each save gives
/// it `Picture <id>`) and for one read.
String? builtPictureName(DocxPicture picture) => picture._givenName;

/// The largest side of a built picture, in points: 22 inches, Word's bound.
/// A picture sized from its pixels is scaled down to it; a side given, or
/// computed from the one given, that passes it is refused.
const double maxPictureSidePt = 1584;

/// A new picture of [image], as `DocxParagraph.addPicture` builds it, sized
/// and checked as that says: [checkImage] first ([ArgumentError] for an
/// image that is not PNG or JPEG), then the size ([RangeError]), then [name]
/// and [description]. It throws before anything is built.
DocxPicture checkedPicture(
  OfficeImage image, {
  double? widthPt,
  double? heightPt,
  String? name,
  String? description,
}) {
  final ({int width, int height}) pixels = checkImage(image);
  final double width;
  final double height;
  if (widthPt != null && heightPt != null) {
    width = _checkSide(widthPt, 'widthPt');
    height = _checkSide(heightPt, 'heightPt');
  } else if (widthPt != null) {
    width = _checkSide(widthPt, 'widthPt');
    height = _checkSide(width * pixels.height / pixels.width, 'heightPt');
  } else if (heightPt != null) {
    height = _checkSide(heightPt, 'heightPt');
    width = _checkSide(height * pixels.width / pixels.height, 'widthPt');
  } else {
    // 96 pixels to the inch: 0.75 pt each, scaled down by the image's ratio
    // when a side would pass the bound (Ruling L).
    final double w = pixels.width * 0.75;
    final double h = pixels.height * 0.75;
    final double longest = w > h ? w : h;
    final double scale = longest > maxPictureSidePt
        ? maxPictureSidePt / longest
        : 1;
    width = _checkSide(w * scale, 'widthPt');
    height = _checkSide(h * scale, 'heightPt');
  }
  _checkText(name, 'name');
  _checkText(description, 'description');
  return DocxPicture._built(image, width, height, name, description);
}

/// [side], when it is finite, above 0 and at most [maxPictureSidePt]; a
/// [RangeError] naming [which] otherwise. The size rule of [checkedPicture],
/// for a value that holds a side before any picture is built.
double checkPictureSide(double side, String which) => _checkSide(side, which);

/// [side], when it is finite, above 0 and at most [maxPictureSidePt]; a
/// [RangeError] naming [which] otherwise.
double _checkSide(double side, String which) {
  if (!side.isFinite || side <= 0 || side > maxPictureSidePt) {
    throw RangeError.value(
      side,
      which,
      'must be finite, above 0 and at most $maxPictureSidePt points',
    );
  }
  return side;
}

/// Throws [ArgumentError] naming [which] when [text] holds a character XML
/// forbids.
void _checkText(String? text, String which) {
  if (text != null && scrubXmlText(text).removed > 0) {
    throw ArgumentError.value(
      text,
      which,
      'must not hold a character XML forbids',
    );
  }
}

/// The size, in EMU, of an image of [pixelWidth] by [pixelHeight] pixels
/// shown in a template's box of [cx] by [cy] EMU (T3, plan P1, Ruling 7).
///
/// Unless [stretch], the image keeps its ratio r = width / height: when the
/// box is wider than r its height stays [cy] and its width is
/// round([cy] × r), else its width stays [cx] and its height round([cx] /
/// r); never larger than the box, at least 1 EMU each side. With [stretch]
/// the box is the size. A box with a side `null` (it did not read) or 0
/// gives the image's own size, as `DocxParagraph.addPicture` computes it: 96
/// pixels to the inch, scaled down so no side passes [maxPictureSidePt].
/// The pixel sides must be above 0, as [checkImage] gives them.
({int cx, int cy}) fitImageInBox({
  required int? cx,
  required int? cy,
  required int pixelWidth,
  required int pixelHeight,
  bool stretch = false,
}) {
  if (cx == null || cy == null || cx <= 0 || cy <= 0) {
    final double w = pixelWidth * 0.75;
    final double h = pixelHeight * 0.75;
    final double longest = w > h ? w : h;
    final double scale = longest > maxPictureSidePt
        ? maxPictureSidePt / longest
        : 1;
    return (cx: _emuOf(w * scale), cy: _emuOf(h * scale));
  }
  if (stretch) return (cx: cx, cy: cy);
  int clamp(int value, int box) => value < 1 ? 1 : (value > box ? box : value);
  // cx / cy > w / h, compared without dividing. In doubles: 15-digit sides
  // by uint32 pixel sides pass int64, where the VM would wrap and the web
  // would not; IEEE doubles give both the same answer, exact below 2^53.
  final double w = pixelWidth.toDouble();
  final double h = pixelHeight.toDouble();
  if (cx * h > cy * w) {
    return (cx: clamp((cy * w / h).round(), cx), cy: cy);
  }
  return (cx: cx, cy: clamp((cx * h / w).round(), cy));
}

/// [points] in EMU, [emuPerPoint] to the point, rounded, at least 1.
int _emuOf(double points) {
  final int emu = (points * emuPerPoint).round();
  return emu < 1 ? 1 : emu;
}

/// What replaced the image of a read picture (T3, plan P1): the new `image`;
/// the box it shows in, `cx` by `cy` EMU; its alternative text
/// (`description`, `null` for none); whether the drawing's name held the
/// template's tag (`renameFromTag`); and the `name` the picture reads, the
/// read one or `Picture <id>`.
typedef PictureReplacement = ({
  OfficeImage image,
  int cx,
  int cy,
  String? description,
  bool renameFromTag,
  String name,
});

/// A picture that shows [image] where the read picture [read] stood: it
/// shares [read]'s element, and reads [image], a size of [cx] by [cy] EMU,
/// [description] and its name: [read]'s, or `Picture <id>` after the
/// drawing's `wp:docPr/@id` as read when [renameFromTag] (plan P1, Ruling
/// 8). Each save rewrites the drawing (`writeRewrittenDrawing`) and gives
/// [image] a media part and a relationship of the part as for a built
/// picture (Ruling 10); the template's image stays (Ruling 9).
///
/// [read] is left as it is: the caller puts the new picture in its place
/// with a recorded run content edit, so undo shows [read] again. [read] may
/// itself be a replaced picture, whose element is used. The caller checks
/// [image] ([checkImage]) and fits it ([fitImageInBox]) first, and scrubs
/// [description]. Throws [ArgumentError] for a built [read], which has no
/// element, and [RangeError] for a side below 1 EMU.
DocxPicture replacedPicture(
  DocxPicture read,
  OfficeImage image, {
  required int cx,
  required int cy,
  String? description,
  bool renameFromTag = false,
}) {
  final OpaqueXml? xml = read._xml;
  if (xml == null) {
    throw ArgumentError.value(read, 'read', 'must be a picture read');
  }
  RangeError.checkValueInInterval(cx, 1, _maxEmu, 'cx');
  RangeError.checkValueInInterval(cy, 1, _maxEmu, 'cy');
  // A picture renamed by an earlier replacement stays renamed.
  final bool rename =
      renameFromTag || (read._replacement?.renameFromTag ?? false);
  final String name = rename
      ? renamedPictureName(readDrawingBox(xml).docPrId)
      : read.name;
  return DocxPicture._replaced(xml, (
    image: image,
    cx: cx,
    cy: cy,
    description: description,
    renameFromTag: rename,
    name: name,
  ));
}

/// The largest side [replacedPicture] takes, in EMU: the largest whole number
/// of EMU `readInlineDrawing` reads, 15 digits.
const int _maxEmu = 999999999999999;

/// What replaced the image of [picture], for the save and the writer; `null`
/// for a picture as read or built.
PictureReplacement? pictureReplacement(DocxPicture picture) =>
    picture._replacement;

/// The box of [picture] in exact EMU (plan P1, Ruling 7): a read picture's
/// `wp:extent` as written (each side `null` when it does not read, `0` for a
/// zero side), a replaced picture's new box, and a built picture's size,
/// rounded to EMU.
({int? cx, int? cy}) pictureExtentEmu(DocxPicture picture) {
  final PictureReplacement? replacement = picture._replacement;
  if (replacement != null) return (cx: replacement.cx, cy: replacement.cy);
  final OpaqueXml? xml = picture._xml;
  if (xml != null) {
    final ({int? cx, int? cy, String? docPrId}) box = readDrawingBox(xml);
    return (cx: box.cx, cy: box.cy);
  }
  return (cx: _emuOf(picture.widthPt!), cy: _emuOf(picture.heightPt!));
}

/// Opaque content that shows [image] where the anchored picture [read]
/// stood (T3, plan Ruling 16): a `w:drawing` holding one `wp:anchor` that
/// shows one `pic:pic`, which the model keeps opaque. The new content shares
/// [read]'s element, and each save rewrites it (`writeRewrittenDrawing`) to
/// a box of [cx] by [cy] EMU, with [description] and, when [renameFromTag],
/// the name `Picture <id>`, and gives [image] a media part and a
/// relationship of the part as for a built picture. The position, the
/// wrapping and its polygon stay as read; a drawing sized relative to the
/// page keeps its size.
///
/// [read] is left as it is: the caller puts the new content in its place
/// with a recorded run content edit, so undo shows [read] again. [read] may
/// itself be replaced content, whose element is used. The caller checks that
/// [read] is such a picture, checks [image] ([checkImage]) and fits it
/// ([fitImageInBox], with `stretch` when [anchoredSizedToPage]) first, and
/// scrubs [description]. Throws [RangeError] for a side below 1 EMU.
DocxOpaqueRunContent replacedAnchoredPicture(
  DocxOpaqueRunContent read,
  OfficeImage image, {
  required int cx,
  required int cy,
  String? description,
  bool renameFromTag = false,
}) {
  RangeError.checkValueInInterval(cx, 1, _maxEmu, 'cx');
  RangeError.checkValueInInterval(cy, 1, _maxEmu, 'cy');
  final OpaqueXml xml = read._xml;
  final PictureReplacement? before = read._replacement;
  final bool rename = renameFromTag || (before?.renameFromTag ?? false);
  final String name = rename
      ? renamedPictureName(readDrawingBox(xml).docPrId)
      : before?.name ?? drawingName(xml);
  return DocxOpaqueRunContent._replaced(xml, (
    image: image,
    cx: cx,
    cy: cy,
    description: description,
    renameFromTag: rename,
    name: name,
  ));
}

/// What replaced the image of the anchored picture [content], for the save
/// and the writer; `null` for content as read.
PictureReplacement? anchoredPictureReplacement(DocxOpaqueRunContent content) =>
    content._replacement;

/// The box of the anchored picture [content] in exact EMU, as
/// [pictureExtentEmu] gives a read picture's: its `wp:extent` as written, or
/// the new box when its image was replaced.
({int? cx, int? cy}) anchoredExtentEmu(DocxOpaqueRunContent content) {
  final PictureReplacement? replacement = content._replacement;
  if (replacement != null) return (cx: replacement.cx, cy: replacement.cy);
  final ({int? cx, int? cy, String? docPrId}) box = readDrawingBox(
    content._xml,
  );
  return (cx: box.cx, cy: box.cy);
}

/// Whether the anchored picture [content] is sized relative to the page
/// (`wp14:sizeRelH` or `wp14:sizeRelV`), so a new image keeps its size.
bool anchoredSizedToPage(DocxOpaqueRunContent content) =>
    drawingSizedToPage(content._xml);
