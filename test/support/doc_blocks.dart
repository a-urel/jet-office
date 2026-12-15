/// The marked code blocks of a documentation page, for the tests that
/// mirror a page's code (`docs/migrating.md` of `jet_charts_flutter`).
///
/// A block is marked by an HTML comment `<!-- mirrored: <tag> -->` on the
/// line before its opening fence. The same helper is in
/// `packages/jet_charts_flutter/test/support/doc_blocks.dart` and the root's
/// `test/support/doc_blocks.dart`, as neither test may import the other's
/// package.
library;

/// The text of every `dart` block of [page] marked with one of [tags], in
/// page order.
List<String> markedDartBlocks(String page, Set<String> tags) {
  final RegExp block = RegExp(
    r'<!-- mirrored: (\w+) -->\n```dart\n(.*?)\n```',
    dotAll: true,
  );
  return <String>[
    for (final RegExpMatch m in block.allMatches(page))
      if (tags.contains(m.group(1))) m.group(2)!,
  ];
}

/// [text] with every run of white space made one space, so a block is found
/// in a file at any indentation and line breaking.
String squashed(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();
