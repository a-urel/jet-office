/// The image an anchored (floating) picture shows, read from a package's
/// parts: the model keeps an anchored drawing opaque, so the tools and tests
/// that check a filled placeholder follow its blip to the media part.
///
/// Not ported from Quds; written for jet_office.
library;

import 'dart:convert';
import 'dart:typed_data';

/// The image bytes each `wp:anchor` of [part] (a part name, with or without
/// a leading `/`, such as `word/header1.xml`) of the package [parts] shows,
/// in document order: the media part its blip's `r:embed` names in the
/// part's relationships. An anchor whose image is not found shows none, and
/// a part or relationships part that is not there gives an empty list.
List<Uint8List> anchoredImages(Map<String, Uint8List> parts, String part) {
  final String entry = part.startsWith('/') ? part.substring(1) : part;
  final Uint8List? xml = parts[entry];
  final int slash = entry.lastIndexOf('/');
  final Uint8List? rels =
      parts['${entry.substring(0, slash + 1)}_rels/'
          '${entry.substring(slash + 1)}.rels'];
  if (xml == null || rels == null) return const <Uint8List>[];
  final Map<String, String> targets = <String, String>{};
  for (final RegExpMatch m in RegExp(
    r'<Relationship\b([^>]*?)/?>',
  ).allMatches(utf8.decode(rels))) {
    final Map<String, String> a = <String, String>{
      for (final RegExpMatch at in RegExp(
        r'([\w:]+)="([^"]*)"',
      ).allMatches(m[1]!))
        at[1]!: at[2]!,
    };
    if (a['Id'] != null && a['Target'] != null && a['TargetMode'] == null) {
      targets[a['Id']!] = a['Target']!;
    }
  }
  final List<Uint8List> out = <Uint8List>[];
  for (final RegExpMatch anchor in RegExp(
    r'<wp:anchor\b[\s\S]*?</wp:anchor>',
  ).allMatches(utf8.decode(xml))) {
    final String? id = RegExp(
      r'r:embed="([^"]+)"',
    ).firstMatch(anchor.group(0)!)?.group(1);
    final String? target = id == null ? null : targets[id];
    if (target == null) continue;
    final String media = Uri.parse('/$entry').resolve(target).path.substring(1);
    final Uint8List? bytes = parts[media];
    if (bytes != null) out.add(bytes);
  }
  return out;
}
