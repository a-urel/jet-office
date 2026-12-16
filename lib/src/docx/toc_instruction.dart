/// The instruction of a Word `TOC` field: which headings it lists and whether
/// the library knows every switch of it (decision 0032).
///
/// New in jet_office; quds_office_engine has no table of contents, so this is
/// not ported from Quds. Parsing is pure and never throws.
library;

/// A parsed `TOC` instruction.
final class TocInstruction {
  const TocInstruction._({
    required this.isKnown,
    required this.firstLevel,
    required this.lastLevel,
    required this.headingStyles,
    required this.outlineLevels,
    required this.links,
    required this.omitsPages,
  });

  /// Whether the entries can be made from the headings: every switch is one of
  /// `\o`, `\u`, `\h`, `\z` and `\* MERGEFORMAT`, at least one of `\o` and
  /// `\u` is there, `\o` stands at most once, and its range reads.
  final bool isKnown;

  /// The first heading level listed, from 1: the start of the range of `\o`,
  /// or 1 without one.
  final int firstLevel;

  /// The last heading level listed, to 9: the end of the range of `\o`, or 9
  /// without one.
  ///
  /// That `\o` without a range lists every level is an estimate, until a file
  /// Word saved settles it (plan D8, O3).
  final int lastLevel;

  /// Whether paragraphs of the heading styles are listed (`\o`).
  final bool headingStyles;

  /// Whether paragraphs with an outline level are listed (`\u`).
  final bool outlineLevels;

  /// Whether the entries are links to their headings (`\h`).
  final bool links;

  /// Whether some or all entries have no page number (`\n`), a switch that
  /// makes [isKnown] false.
  final bool omitsPages;
}

/// A quoted text (its closing quote may be missing), a switch, or a word.
final RegExp _token = RegExp(r'"([^"]*)"?|\\\S?|[^\s"\\]+');

final RegExp _range = RegExp(r'^\s*([1-9])\s*-\s*([1-9])\s*$');

/// Parses [instruction], the text of a field's instruction, as a `TOC`; `null`
/// when it is another field.
TocInstruction? parseTocInstruction(String instruction) {
  final List<RegExpMatch> tokens = _token.allMatches(instruction).toList();
  if (tokens.isEmpty || tokens.first[0]!.toUpperCase() != 'TOC') return null;

  // The argument after the switch at [i], without its quotes, or `null`.
  String? argumentAfter(int i) {
    if (i + 1 >= tokens.length) return null;
    final RegExpMatch next = tokens[i + 1];
    return next[0]!.startsWith(r'\') ? null : next[1] ?? next[0];
  }

  bool known = true;
  bool headingStyles = false;
  bool outlineLevels = false;
  bool links = false;
  bool omitsPages = false;
  int first = 1;
  int last = 9;
  for (int i = 1; i < tokens.length; i++) {
    switch (tokens[i][0]!.toLowerCase()) {
      case r'\o':
        if (headingStyles) known = false;
        headingStyles = true;
        final String? argument = argumentAfter(i);
        if (argument == null) break;
        i++;
        final RegExpMatch? range = _range.firstMatch(argument);
        final int from = range == null ? 1 : int.parse(range[1]!);
        final int to = range == null ? 0 : int.parse(range[2]!);
        if (from > to) {
          known = false;
        } else {
          first = from;
          last = to;
        }
      case r'\u':
        outlineLevels = true;
      case r'\h':
        links = true;
      case r'\z':
        break;
      case r'\*' when argumentAfter(i)?.toLowerCase() == 'mergeformat':
        i++;
      case r'\n':
        omitsPages = true;
        known = false;
      default:
        known = false;
    }
  }
  return TocInstruction._(
    isKnown: known && (headingStyles || outlineLevels),
    firstLevel: first,
    lastLevel: last,
    headingStyles: headingStyles,
    outlineLevels: outlineLevels,
    links: links,
    omitsPages: omitsPages,
  );
}
