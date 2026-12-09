// Tests the rewrite of a read picture's drawing for a new image (T3, plan
// P1, Rulings 7 and 8): `fitImageInBox` fits an image in the template's box,
// and `writeRewrittenDrawing` writes the drawing with the new relationship,
// extents and alternative text and nothing else changed, for a `wp:inline`
// and a `wp:anchor`. They write strings, so they run on the web as well.
import 'package:jet_office/src/docx/drawing.dart';
import 'package:jet_office/src/docx/model/run_content.dart' show fitImageInBox;
import 'package:jet_office/src/opc/ooxml.dart';
import 'package:jet_office/src/opc/opaque_xml.dart';
import 'package:jet_office/src/xml/xml_pull_reader.dart';
import 'package:jet_office/src/xml/xml_writer.dart';
import 'package:test/test.dart';

import '../../tool/src/part_compare.dart';

const String _a = 'http://schemas.openxmlformats.org/drawingml/2006/main';
const String _pic = 'http://schemas.openxmlformats.org/drawingml/2006/picture';
const String _a14 = 'http://schemas.microsoft.com/office/drawing/2010/main';
const String _asvg =
    'http://schemas.microsoft.com/office/drawing/2016/SVG/main';
const String _wp14 =
    'http://schemas.microsoft.com/office/word/2010/wordprocessingDrawing';

/// The bindings of the part the drawings stand in.
const Map<String, String> _scope = <String, String>{
  'w': Ns.w,
  'r': Ns.rel,
  'wp': Ns.wp,
  'a': _a,
  'pic': _pic,
  'a14': _a14,
  'asvg': _asvg,
  'wp14': _wp14,
};

String get _decls => <String>[
  for (final MapEntry<String, String> e in _scope.entries)
    'xmlns:${e.key}="${e.value}"',
].join(' ');

/// A `w:drawing` as Word for Mac writes an inline picture with a crop, a
/// brightness effect, a rotation and a border.
const String _wordInline =
    '<w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0" '
    'wp14:anchorId="1A2B3C4D" wp14:editId="5E6F7A8B">'
    '<wp:extent cx="2000000" cy="1000000"/>'
    '<wp:effectExtent l="12700" t="0" r="6350" b="0"/>'
    '<wp:docPr id="2" name="Picture 2" descr="{{logo}}"/>'
    '<wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/>'
    '</wp:cNvGraphicFramePr>'
    '<a:graphic><a:graphicData uri="$_pic"><pic:pic>'
    '<pic:nvPicPr><pic:cNvPr id="2" name="Picture 2" descr="{{logo}}"/>'
    '<pic:cNvPicPr/></pic:nvPicPr>'
    '<pic:blipFill><a:blip r:embed="rId4"><a:lum bright="20000"/></a:blip>'
    '<a:srcRect l="1000" t="2000"/><a:stretch><a:fillRect/></a:stretch>'
    '</pic:blipFill>'
    '<pic:spPr><a:xfrm rot="5400000"><a:off x="0" y="0"/>'
    '<a:ext cx="2000000" cy="1000000"/></a:xfrm>'
    '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>'
    '<a:ln w="12700"><a:solidFill><a:srgbClr val="FF0000"/></a:solidFill>'
    '</a:ln></pic:spPr>'
    '</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing>';

/// [xml], a `w:drawing`, captured as the story reader keeps it.
OpaqueXml _capture(String xml) {
  final XmlPullReader r = XmlPullReader('<w:p $_decls>$xml</w:p>');
  while (r.next()) {
    if (r.eventType == XmlEventType.startElement && r.localName == 'drawing') {
      return OpaqueXml.capture(r);
    }
  }
  throw StateError('no drawing');
}

/// [xml] rewritten by [rewrite] with the relationship [embedId], written
/// where [above] is in scope.
String _rewrite(
  String xml,
  DrawingImageRewrite rewrite, {
  String? embedId = 'rId9',
  Map<String, String> above = _scope,
}) {
  final StringBuffer out = StringBuffer();
  writeRewrittenDrawing(
    XmlWriter(out),
    _capture(xml),
    rewrite,
    embedId: embedId,
    declaredAbove: above,
  );
  return out.toString();
}

/// The differences between two drawings, compared inside a root declaring
/// [_scope].
List<String> _diff(String expected, String actual) => compareXml(
  'word/document.xml',
  '<w:p $_decls>$expected</w:p>',
  '<w:p $_decls>$actual</w:p>',
);

void main() {
  group('fitImageInBox', () {
    test('keeps the ratio inside the box', () {
      ({int cx, int cy}) fit(int w, int h, {bool stretch = false}) =>
          fitImageInBox(
            cx: 2000000,
            cy: 1000000,
            pixelWidth: w,
            pixelHeight: h,
            stretch: stretch,
          );
      expect(fit(400, 100), (cx: 2000000, cy: 500000));
      expect(fit(100, 400), (cx: 250000, cy: 1000000));
      expect(fit(2, 1), (cx: 2000000, cy: 1000000));
      for (final (int, int) size in <(int, int)>[(400, 100), (100, 400)]) {
        expect(fit(size.$1, size.$2, stretch: true), (
          cx: 2000000,
          cy: 1000000,
        ));
      }
    });

    test('never exceeds the box and rounds to whole EMU', () {
      for (final (int, int, int, int) c in <(int, int, int, int)>[
        (1000000, 1000000, 3, 7),
        (1000000, 1000000, 7, 3),
        (1000000, 1000000, 1, 1000),
        (1000000, 1000000, 1000, 1),
        (333333, 777777, 3, 7),
        (5, 3, 1, 1000),
        (1, 1, 1000, 1),
      ]) {
        final ({int cx, int cy}) got = fitImageInBox(
          cx: c.$1,
          cy: c.$2,
          pixelWidth: c.$3,
          pixelHeight: c.$4,
        );
        expect(got.cx, inInclusiveRange(1, c.$1), reason: '$c');
        expect(got.cy, inInclusiveRange(1, c.$2), reason: '$c');
      }
      expect(
        fitImageInBox(cx: 1000000, cy: 1000000, pixelWidth: 3, pixelHeight: 7),
        (cx: 428571, cy: 1000000),
      );
    });

    test('the largest box and image give the same fit on every platform', () {
      // 15-digit sides by uint32 pixel sides: products past int64 and 2^53.
      const int box = 999999999999999;
      const int pixels = 4294967295;
      expect(
        fitImageInBox(cx: box, cy: box, pixelWidth: 1, pixelHeight: pixels),
        (cx: 232831, cy: box),
      );
      expect(
        fitImageInBox(cx: box, cy: box, pixelWidth: pixels, pixelHeight: 1),
        (cx: box, cy: 232831),
      );
    });

    test("a zero-sided box takes the image's own size", () {
      // 4 by 2 pixels at 96 dpi: 3 by 1.5 points, as addPicture sizes it.
      for (final (int?, int?) box in <(int?, int?)>[
        (0, 1000000),
        (1000000, 0),
        (null, 1000000),
        (1000000, null),
      ]) {
        expect(
          fitImageInBox(cx: box.$1, cy: box.$2, pixelWidth: 4, pixelHeight: 2),
          (cx: 38100, cy: 19050),
          reason: '$box',
        );
        expect(
          fitImageInBox(
            cx: box.$1,
            cy: box.$2,
            pixelWidth: 4,
            pixelHeight: 2,
            stretch: true,
          ),
          (cx: 38100, cy: 19050),
        );
      }
      // Scaled down to 1584 points on the longest side.
      expect(fitImageInBox(cx: 0, cy: 0, pixelWidth: 3000, pixelHeight: 1500), (
        cx: 1584 * 12700,
        cy: 792 * 12700,
      ));
    });
  });

  group('writeRewrittenDrawing', () {
    test('rewrite changes embed, extents and alt text only', () {
      final String out = _rewrite(
        _wordInline,
        const DrawingImageRewrite(cx: 100, cy: 50, description: 'Logo'),
      );
      final String expected = _wordInline
          .replaceAll('r:embed="rId4"', 'r:embed="rId9"')
          .replaceAll('cx="2000000" cy="1000000"', 'cx="100" cy="50"')
          .replaceAll('descr="{{logo}}"', 'descr="Logo"');
      expect(_diff(_wordInline, out), isNotEmpty);
      expect(_diff(expected, out), isEmpty);
      // Written as read where nothing changes.
      expect(out, contains('<a:lum bright="20000"/>'));
      expect(out, contains('<a:srcRect l="1000" t="2000"/>'));
      expect(
        out,
        contains('<wp:effectExtent l="12700" t="0" r="6350" b="0"/>'),
      );
    });

    test('rewrite removes svgBlip, imgProps and r:link, keeps other blip '
        'extensions', () {
      const String blip =
          '<a:blip r:embed="rId4" r:link="rId5"><a:extLst>'
          '<a:ext uri="{28A0092B-C50C-407E-A947-70E740481C1C}">'
          '<a14:useLocalDpi val="0"/></a:ext>'
          '<a:ext uri="{96DAC541-7B7A-43D3-8B79-37D633B846F1}">'
          '<asvg:svgBlip r:embed="rId6"/></a:ext>'
          '<a:ext uri="{BEBA8EAE-BF5A-486C-A8C5-ECC9F3942E4B}">'
          '<a14:imgProps><a14:imgLayer r:embed="rId7"/></a14:imgProps>'
          '</a:ext></a:extLst></a:blip>';
      final String drawing = _wordInline.replaceAll(
        '<a:blip r:embed="rId4"><a:lum bright="20000"/></a:blip>',
        blip,
      );
      final String out = _rewrite(
        drawing,
        const DrawingImageRewrite(
          cx: 2000000,
          cy: 1000000,
          description: '{{logo}}',
        ),
      );
      final String expected = _wordInline.replaceAll(
        '<a:blip r:embed="rId4"><a:lum bright="20000"/></a:blip>',
        '<a:blip r:embed="rId9"><a:extLst>'
            '<a:ext uri="{28A0092B-C50C-407E-A947-70E740481C1C}">'
            '<a14:useLocalDpi val="0"/></a:ext></a:extLst></a:blip>',
      );
      expect(_diff(expected, out), isEmpty);
      expect(out, isNot(contains('svgBlip')));
      expect(out, isNot(contains('imgProps')));
      expect(out, isNot(contains('r:link')));
    });

    test('rewrite renames a name that held the tag', () {
      final String drawing = _wordInline
          .replaceAll(
            '<wp:docPr id="2" name="Picture 2" descr="{{logo}}"/>',
            '<wp:docPr id="12" name="{{logo}}"/>',
          )
          .replaceAll(
            '<pic:cNvPr id="2" name="Picture 2" descr="{{logo}}"/>',
            '<pic:cNvPr id="0" name="{{logo}}"/>',
          );
      final String out = _rewrite(
        drawing,
        const DrawingImageRewrite(
          cx: 2000000,
          cy: 1000000,
          renameFromTag: true,
        ),
      );
      expect(
        _diff(
          drawing
              .replaceAll('name="{{logo}}"', 'name="Picture 12"')
              .replaceAll('r:embed="rId4"', 'r:embed="rId9"'),
          out,
        ),
        isEmpty,
      );

      // A different name of the picture stays.
      final String other = drawing.replaceAll(
        '<pic:cNvPr id="0" name="{{logo}}"/>',
        '<pic:cNvPr id="0" name="logo.png"/>',
      );
      final String kept = _rewrite(
        other,
        const DrawingImageRewrite(
          cx: 2000000,
          cy: 1000000,
          renameFromTag: true,
        ),
      );
      expect(
        _diff(
          other
              .replaceAll(
                '<wp:docPr id="12" name="{{logo}}"/>',
                '<wp:docPr id="12" name="Picture 12"/>',
              )
              .replaceAll('r:embed="rId4"', 'r:embed="rId9"'),
          kept,
        ),
        isEmpty,
      );
    });

    test('a drawing without a docPr id is renamed Picture, no space', () {
      final String drawing = _wordInline
          .replaceAll(
            '<wp:docPr id="2" name="Picture 2" descr="{{logo}}"/>',
            '<wp:docPr name="{{logo}}"/>',
          )
          .replaceAll(
            '<pic:cNvPr id="2" name="Picture 2" descr="{{logo}}"/>',
            '<pic:cNvPr id="0" name="{{logo}}"/>',
          );
      final String out = _rewrite(
        drawing,
        const DrawingImageRewrite(
          cx: 2000000,
          cy: 1000000,
          renameFromTag: true,
        ),
      );
      expect(out, contains('<wp:docPr name="Picture"/>'));
      expect(out, contains('<pic:cNvPr id="0" name="Picture"/>'));
      expect(renamedPictureName(null), 'Picture');
      expect(renamedPictureName('7'), 'Picture 7');
    });

    test('rewrite removes descr when the value has none', () {
      final String out = _rewrite(
        _wordInline,
        const DrawingImageRewrite(cx: 2000000, cy: 1000000),
      );
      expect(
        _diff(
          _wordInline
              .replaceAll(' descr="{{logo}}"', '')
              .replaceAll('r:embed="rId4"', 'r:embed="rId9"'),
          out,
        ),
        isEmpty,
      );
    });

    test('rewrite adds descr when the value has one and the drawing none', () {
      final String drawing = _wordInline.replaceAll(' descr="{{logo}}"', '');
      final String out = _rewrite(
        drawing,
        const DrawingImageRewrite(
          cx: 2000000,
          cy: 1000000,
          description: 'A & "b"',
        ),
      );
      expect(out, contains('name="Picture 2" descr="A &amp; &quot;b&quot;"'));
      // The picture's own descr was not the docPr's: it was absent and stays.
      expect(RegExp('descr=').allMatches(out), hasLength(1));
    });

    const String anchorPosition =
        '<wp:simplePos x="0" y="0"/>'
        '<wp:positionH relativeFrom="margin"><wp:posOffset>914400'
        '</wp:posOffset></wp:positionH>'
        '<wp:positionV relativeFrom="page"><wp:align>top</wp:align>'
        '</wp:positionV>';
    const String wrap =
        '<wp:wrapTight wrapText="bothSides"><wp:wrapPolygon edited="0">'
        '<wp:start x="0" y="0"/><wp:lineTo x="0" y="21600"/>'
        '<wp:lineTo x="21600" y="21600"/><wp:lineTo x="21600" y="0"/>'
        '<wp:lineTo x="0" y="0"/></wp:wrapPolygon></wp:wrapTight>';

    String anchor({String extra = ''}) => _wordInline
        .replaceAll(
          '<wp:inline distT="0" distB="0" distL="0" distR="0" ',
          '<wp:anchor distT="0" distB="0" distL="114300" distR="114300" '
              'simplePos="0" relativeHeight="251659264" behindDoc="0" '
              'locked="0" layoutInCell="1" allowOverlap="1" ',
        )
        .replaceAll('</wp:inline>', '$extra</wp:anchor>')
        .replaceAll(
          '<wp:extent cx="2000000" cy="1000000"/>',
          '$anchorPosition<wp:extent cx="2000000" cy="1000000"/>',
        )
        .replaceAll('<wp:docPr id="2"', '$wrap<wp:docPr id="2"');

    test('rewrite works on a wp:anchor and keeps its position and wrap '
        'polygon', () {
      final String drawing = anchor();
      final String out = _rewrite(
        drawing,
        const DrawingImageRewrite(cx: 100, cy: 50, description: 'Logo'),
      );
      expect(out, contains(anchorPosition));
      expect(out, contains(wrap));
      expect(
        _diff(
          drawing
              .replaceAll('r:embed="rId4"', 'r:embed="rId9"')
              .replaceAll('cx="2000000" cy="1000000"', 'cx="100" cy="50"')
              .replaceAll('descr="{{logo}}"', 'descr="Logo"'),
          out,
        ),
        isEmpty,
      );
    });

    test('rewrite keeps the size of a drawing sized relative to the page', () {
      const String relative =
          '<wp14:sizeRelH relativeFrom="page"><wp14:pctWidth>50000'
          '</wp14:pctWidth></wp14:sizeRelH>';
      final String drawing = anchor(extra: relative);
      final String out = _rewrite(
        drawing,
        const DrawingImageRewrite(cx: 100, cy: 50, description: '{{logo}}'),
      );
      expect(out, contains(relative));
      expect(
        _diff(drawing.replaceAll('r:embed="rId4"', 'r:embed="rId9"'), out),
        isEmpty,
      );
    });

    test('the rewritten drawing reads back as a picture of the new size', () {
      final String out = _rewrite(
        _wordInline,
        const DrawingImageRewrite(cx: 127000, cy: 63500, description: 'Logo'),
      );
      final XmlPullReader r = XmlPullReader('<w:p $_decls>$out</w:p>')
        ..next()
        ..next();
      final InlineDrawing? read = readInlineDrawing(r);
      expect(read, isNotNull);
      expect(read!.widthPt, 10);
      expect(read.heightPt, 5);
      expect(read.description, 'Logo');
      expect(read.name, 'Picture 2');
      expect(read.embedId, 'rId9');
    });

    test('a linked picture or a blip with no id takes the embed', () {
      for (final String blip in <String>[
        '<a:blip r:link="rId5"><a:lum bright="20000"/></a:blip>',
        '<a:blip><a:lum bright="20000"/></a:blip>',
      ]) {
        final String drawing = _wordInline.replaceAll(
          '<a:blip r:embed="rId4"><a:lum bright="20000"/></a:blip>',
          blip,
        );
        final String out = _rewrite(
          drawing,
          const DrawingImageRewrite(
            cx: 2000000,
            cy: 1000000,
            description: '{{logo}}',
          ),
        );
        expect(
          _diff(_wordInline.replaceAll('rId4', 'rId9'), out),
          isEmpty,
          reason: blip,
        );
      }
    });

    test('declares what the bindings above lack, and no embed for none', () {
      final String out = _rewrite(
        _wordInline,
        const DrawingImageRewrite(cx: 100, cy: 50),
        embedId: null,
        above: const <String, String>{'w': Ns.w},
      );
      expect(out, startsWith('<w:drawing xmlns:'));
      expect(out, isNot(contains('r:embed')));
      // Well formed and namespaced on its own.
      final XmlPullReader r = XmlPullReader('<w:p xmlns:w="${Ns.w}">$out</w:p>')
        ..next()
        ..next();
      expect(readInlineDrawing(r)?.widthPt, closeTo(100 / 12700, 1e-12));
    });
  });
}
