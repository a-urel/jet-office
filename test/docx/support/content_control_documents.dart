/// Test helper: documents with content controls for the edit tests (plan D7,
/// P2), and the check every edit passes: undone it gives the input back, and
/// redone the edit. Nothing touches the file system, so it runs in Chrome.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart'
    show changeLogOf, editsOf;
import 'package:jet_office/src/opc/change_log.dart';
import 'package:jet_office/src/opc/ooxml.dart';
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';
import '../../support/read_xlsx.dart';
import 'localized_document.dart' show styleXml, stylesXmlOf;
import 'styles_documents.dart' show docxWithStyles;

/// The namespaces the main part of [controlDocx] declares: `w14` is bound as
/// Word binds it.
const String controlDeclarations =
    'xmlns:w="${Ns.w}" xmlns:w14="${Ns.w14}" '
    'xmlns:w15="http://schemas.microsoft.com/office/word/2012/wordml"';

/// A document of [body] with a paragraph after it. Its style
/// `YerTutucuMetni` has the name Word gives the prompt's style, as a Turkish
/// Word writes it, and `PlaceholderText` another.
Uint8List controlDocx(
  String body, {
  String declarations = controlDeclarations,
}) => docxWithStyles(
  styles: stylesXmlOf(<String>[
    styleXml('character', 'YerTutucuMetni', 'Placeholder Text'),
    styleXml('character', 'PlaceholderText', 'Mine'),
  ]),
  document:
      '<w:document $declarations><w:body>$body<w:p/><w:sectPr/></w:body>'
      '</w:document>',
);

/// A `w:sdt` with the properties [pr] around [content].
String sdt(String pr, String content) =>
    '<w:sdt><w:sdtPr>$pr</w:sdtPr><w:sdtContent>$content</w:sdtContent>'
    '</w:sdt>';

/// A run of [text] with the `w:rPr` children [rPr].
String run(String text, [String rPr = '']) =>
    '<w:r>${rPr.isEmpty ? '' : '<w:rPr>$rPr</w:rPr>'}<w:t>$text</w:t></w:r>';

/// The main part of the package [bytes].
String mainXml(Uint8List bytes) =>
    utf8.decode(readXlsxBytes(bytes)['word/document.xml']!);

/// The `w:body` of what [doc] saves, without its declarations.
String savedBody(DocxDocument doc) {
  final String xml = mainXml(doc.save().bytes);
  return xml.substring(xml.indexOf('<w:body>') + 8, xml.indexOf('</w:body>'));
}

/// Runs [edit] on [doc] as one change set, checks that undoing it gives the
/// package from before and redoing it the edited one, and leaves it done.
ChangeSet edited(DocxDocument doc, void Function() edit) {
  final Uint8List before = doc.save().bytes;
  final ChangeSet set = editsOf(doc).transaction(edit);
  final Uint8List after = doc.save().bytes;
  changeLogOf(doc).revertSet(set);
  expect(comparePackages(before, doc.save().bytes), isEmpty, reason: 'undo');
  changeLogOf(doc).reapplySet(set);
  expect(comparePackages(after, doc.save().bytes), isEmpty, reason: 'redo');
  return set;
}
