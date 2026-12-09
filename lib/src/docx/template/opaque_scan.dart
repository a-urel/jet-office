/// The tags and `MERGEFIELD` instructions in content the model keeps opaque.
///
/// New in jet_office (decision 0024, spec section 6, Ruling 14);
/// quds_office_engine has no template fill, so this is not ported from Quds.
/// The fill cannot edit a text box, an anchored drawing, `mc:AlternateContent`,
/// a block content control, or the footnotes, endnotes and comments parts, but
/// it must say what it left there. Text is joined per `w:p`, so a tag split
/// over two paragraphs is no tag, as it would be none in the body. A
/// drawing's alt text (`wp:docPr/@descr` and `@name`) that asks to be a
/// picture placeholder is found too (T3 plan Ruling 15).
library;

import '../../opc/ooxml.dart' show Ns;
import '../../opc/opaque_xml.dart';
import '../../xml/xml_pull_reader.dart';
import '../docx_package.dart';
import '../story_reader.dart' show readerOfCaptured;
import 'merge_field.dart';
import 'pictures.dart';
import 'tag_scanner.dart';

/// One finding of the scan: a tag or `MERGEFIELD` instruction as written,
/// or a drawing's alt text that asks to be a placeholder (`picture`, whose
/// text is `text`).
typedef OpaqueFind = ({String text, PlaceholderAltText? picture});

/// Every tag text, `MERGEFIELD` instruction and placeholder alt text found
/// in [xml], in document order: the `{{…}}` matches closed by `}}` in the
/// `w:t` text of each `w:p` (joined over its runs; text outside any `w:p`
/// counts as one paragraph), the text of each `w:instrText`, and each
/// `w:fldSimple`'s `w:instr`, that `parseMergeField` reads as a
/// `MERGEFIELD`, and each `wp:docPr` whose `descr` or `name` holds `{{`
/// (`placeholderAltText`), found where it starts.
///
/// Without [outsideParagraphs], text outside any `w:p` is not scanned: for an
/// inline whose visible text the paragraph's own scan reads already, so only
/// what it holds out of sight (a text box's paragraphs) is found here. A
/// `wp:docPr` is read wherever it stands.
///
/// `mc:Fallback` is skipped: it repeats its `mc:Choice`. A `w:instrText` or a
/// `w:p` nested in another, which the schema forbids but a file may hold, is
/// read without failing. [xml] is read again, nested at most [maxDepth] deep;
/// anything that cannot be read gives an empty list.
List<OpaqueFind> placeholdersIn(
  OpaqueXml xml, {
  int maxDepth = 256,
  bool outsideParagraphs = true,
}) {
  try {
    final XmlPullReader r = readerOfCaptured(xml, maxDepth);
    return _scan(r, outsideParagraphs: outsideParagraphs);
  } on Exception {
    return const <OpaqueFind>[];
  }
}

/// [placeholdersIn] for the whole XML part [part] of [package], or an empty
/// list when the package lacks it or it cannot be read.
List<OpaqueFind> placeholdersInPart(DocxPackage package, String part) {
  if (!package.package.hasPart(part)) return const <OpaqueFind>[];
  try {
    final XmlPullReader r = package.openXml(part);
    while (r.next()) {
      if (r.eventType == XmlEventType.startElement) {
        return _scan(r);
      }
    }
    return const <OpaqueFind>[];
  } on Exception {
    return const <OpaqueFind>[];
  }
}

/// What an open element is to the scan.
enum _Open { paragraph, text, instruction, skipped, other }

/// Scans the element [r] is on, from its start tag to its end.
List<OpaqueFind> _scan(XmlPullReader r, {bool outsideParagraphs = true}) {
  final List<OpaqueFind> found = <OpaqueFind>[];
  final List<_Open> open = <_Open>[];
  // The text of the paragraphs open, innermost last; the first is the text
  // outside any paragraph.
  final List<StringBuffer> paragraphs = <StringBuffer>[StringBuffer()];
  // The text of the outermost `w:instrText` open; one nested in it, which a
  // file may hold, adds to it.
  StringBuffer instruction = StringBuffer();
  int instructions = 0;
  int skipping = 0;

  void flush(StringBuffer text) {
    for (final TagMatch m in scanTags(text.toString())) {
      if (m.text.endsWith('}}')) found.add((text: m.text, picture: null));
    }
  }

  void addInstruction(String text) {
    if (parseMergeField(text) != null) {
      found.add((text: text, picture: null));
    }
  }

  while (true) {
    switch (r.eventType) {
      case XmlEventType.startElement:
        final bool w = r.namespaceUri == Ns.w;
        final String name = r.localName;
        _Open kind;
        if (skipping > 0 || (r.namespaceUri == Ns.mc && name == 'Fallback')) {
          kind = _Open.skipped;
          skipping++;
        } else if (w && name == 'p') {
          kind = _Open.paragraph;
          paragraphs.add(StringBuffer());
        } else if (w && name == 't') {
          kind = _Open.text;
        } else if (w && name == 'instrText') {
          kind = _Open.instruction;
          if (instructions++ == 0) instruction = StringBuffer();
        } else {
          kind = _Open.other;
          if (w && name == 'fldSimple') {
            final String? instr = r.getAttribute('instr', namespaceUri: Ns.w);
            if (instr != null) addInstruction(instr);
          } else if (r.namespaceUri == Ns.wp && name == 'docPr') {
            final PlaceholderAltText? alt = placeholderAltText(
              descr: r.getAttribute('descr', namespaceUri: ''),
              name: r.getAttribute('name', namespaceUri: ''),
            );
            if (alt != null) found.add((text: alt.text, picture: alt));
          }
        }
        open.add(kind);
      case XmlEventType.endElement:
        if (open.isEmpty) break;
        switch (open.removeLast()) {
          case _Open.skipped:
            skipping--;
          case _Open.paragraph:
            flush(paragraphs.removeLast());
          case _Open.instruction:
            if (--instructions == 0) addInstruction(instruction.toString());
          case _Open.text || _Open.other:
            break;
        }
      case XmlEventType.characters || XmlEventType.cdata:
        if (open.isEmpty) break;
        switch (open.last) {
          case _Open.text:
            paragraphs.last.write(r.text);
          case _Open.instruction:
            instruction.write(r.text);
          default:
            break;
        }
      default:
        break;
    }
    if (open.isEmpty || !r.next()) break;
  }
  if (outsideParagraphs) flush(paragraphs.first);
  return found;
}
