/// The id check of the template fill's tools: a filled document writes no
/// drawing, revision or content control id twice (T2 plan Ruling 9), and no
/// two chart drawings name one chart part (C3 plan P3, Task 3.3).
///
/// Not ported from Quds; written for jet_office (decision 0024, T2). It uses
/// no `dart:io`, so the fuzz tests that import it run in a browser too.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// The revision elements whose `w:id` a copy renews (Ruling 9).
const List<String> _revisions = <String>[
  'ins',
  'del',
  'moveFrom',
  'moveTo',
  'rPrChange',
  'pPrChange',
  'sectPrChange',
  'tblPrChange',
  'tblGridChange',
  'trPrChange',
  'tcPrChange',
  'cellIns',
  'cellDel',
  'cellMerge',
  'numberingChange',
];

final RegExp _storyPart = RegExp(
  r'^word/(document|header\d*|footer\d*|footnotes|endnotes|comments)\.xml$',
);
final RegExp _drawing = RegExp(r'<wp:docPr\b[^>]*?\sid="([^"]*)"');
final RegExp _revision = RegExp(
  '<w:(?:${_revisions.join('|')})\\b[^>]*?\\sw:id="([^"]*)"',
);
final RegExp _contentControl = RegExp(r'<w:id\b[^>]*?\sw:val="([^"]*)"');
final RegExp _chart = RegExp(r'<c:chart\b[^>]*?\sr:id="([^"]*)"');
final RegExp _relationship = RegExp(r'<Relationship\b[^>]*>');
final RegExp _relationshipId = RegExp(r'\sId="([^"]*)"');
final RegExp _relationshipTarget = RegExp(r'\sTarget="([^"]*)"');
final RegExp _relationshipType = RegExp(r'\sType="([^"]*)"');
final RegExp _relationshipMode = RegExp(r'\sTargetMode="External"');

/// The relationship type of a chart part.
const String _chartType =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships/chart';

/// A relationships part as Word and the model write it: a declaration, then
/// `Relationships` holding empty `Relationship` elements only.
final RegExp _wellFormedRels = RegExp(
  r'^\uFEFF?\s*(<\?xml[^<>]*\?>\s*)?<Relationships\b[^<>]*>\s*'
  r'(<Relationship\b[^<>]*/>\s*)*</Relationships>\s*$',
);

/// The chart parts the `c:chart` elements of the story part [name] name,
/// through its relationships part in [files]: the target as an absolute
/// part name. Only a chart the model reads as one counts: its id names an
/// internal relationship of the chart type to a part of [files], in a
/// relationships part of the form [_wellFormedRels]. Any other is opaque
/// content to the model, which a fill's copies repeat as read.
List<String> _chartParts(
  String name,
  String text,
  Map<String, ArchiveFile> files,
) {
  final int slash = name.lastIndexOf('/');
  final String folder = name.substring(0, slash + 1);
  final ArchiveFile? rels =
      files['${folder}_rels/${name.substring(slash + 1)}.rels'];
  final Map<String, String> targets = <String, String>{};
  if (rels != null) {
    final String relsText = utf8.decode(
      rels.content as List<int>,
      allowMalformed: true,
    );
    if (!_wellFormedRels.hasMatch(relsText)) return const <String>[];
    for (final Match m in _relationship.allMatches(relsText)) {
      final String rel = m[0]!;
      final String? id = _relationshipId.firstMatch(rel)?[1];
      final String? target = _relationshipTarget.firstMatch(rel)?[1];
      if (id == null || target == null) continue;
      if (_relationshipType.firstMatch(rel)?[1] != _chartType) continue;
      if (_relationshipMode.hasMatch(rel)) continue;
      targets[id] = target;
    }
  }
  return <String>[
    for (final Match m in _chart.allMatches(text))
      if (targets[m[1]!] case final String t
          when files.containsKey(_absolute(folder, t).substring(1)))
        _absolute(folder, t),
  ];
}

/// [target] of a relationship of a part in [folder], as an absolute part
/// name (`/word/charts/chart1.xml`).
String _absolute(String folder, String target) {
  if (target.startsWith('/')) return target;
  final List<String> parts = folder.split('/')
    ..removeWhere((String p) => p.isEmpty);
  for (final String segment in target.split('/')) {
    if (segment == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else if (segment != '.' && segment.isNotEmpty) {
      parts.add(segment);
    }
  }
  return '/${parts.join('/')}';
}

/// The ids of each kind in the story parts of [docx] (the body, headers,
/// footers, notes and comments), each id as often as it is written; empty
/// for bytes that are no ZIP.
Map<String, List<String>> _ids(Uint8List docx) {
  final Map<String, List<String>> out = <String, List<String>>{
    'drawing': <String>[],
    'revision': <String>[],
    'content control': <String>[],
    'chart part': <String>[],
  };
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(docx);
  } on Object {
    return out;
  }
  final Map<String, ArchiveFile> files = <String, ArchiveFile>{
    for (final ArchiveFile f in archive.files)
      if (f.isFile) f.name: f,
  };
  for (final ArchiveFile file in archive.files) {
    if (!file.isFile || !_storyPart.hasMatch(file.name)) continue;
    final String text;
    try {
      text = utf8.decode(file.content as List<int>, allowMalformed: true);
    } on Object {
      continue;
    }
    for (final (String kind, RegExp pattern) in <(String, RegExp)>[
      ('drawing', _drawing),
      ('revision', _revision),
      ('content control', _contentControl),
    ]) {
      for (final Match m in pattern.allMatches(text)) {
        out[kind]!.add(m[1]!);
      }
    }
    out['chart part']!.addAll(_chartParts(file.name, text, files));
  }
  return out;
}

/// The ids [docx] writes more often than [template] did (at most once when
/// [template] is `null` or wrote it once or not at all), one line each, as
/// `<kind> id <id> written <n> times`: a fill's copies must get ids of their
/// own (`wp:docPr/@id`, the `w:id` of a revision, `w:sdtPr/w:id/@w:val`) and
/// chart parts of their own (`chart part id /word/charts/chart1.xml`: the
/// part a `c:chart` names through its story's relationships).
/// Ids the template itself repeats may stay repeated as often.
///
/// The parts are read as text: a `wp:` or `w:` prefix other than Word's is
/// not seen.
List<String> duplicateIds(Uint8List docx, {Uint8List? template}) {
  final Map<String, List<String>> after = _ids(docx);
  final Map<String, List<String>> before = template == null
      ? const <String, List<String>>{}
      : _ids(template);
  final List<String> out = <String>[];
  for (final MapEntry<String, List<String>> kind in after.entries) {
    final Map<String, int> counts = <String, int>{};
    for (final String id in kind.value) {
      counts[id] = (counts[id] ?? 0) + 1;
    }
    final Map<String, int> was = <String, int>{};
    for (final String id in before[kind.key] ?? const <String>[]) {
      was[id] = (was[id] ?? 0) + 1;
    }
    counts.forEach((String id, int n) {
      final int allowed = (was[id] ?? 0) > 1 ? was[id]! : 1;
      if (n > allowed) out.add('${kind.key} id $id written $n times');
    });
  }
  return out;
}
