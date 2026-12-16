// Tests the parser of a `TOC` instruction (decision 0032): the forms Word and
// its gallery write, level ranges, quotes, case, the switches it knows and
// those it does not, and that no text makes it throw. Web-safe.
import 'dart:math';

import 'package:jet_office/src/docx/toc_instruction.dart';
import 'package:test/test.dart';

/// What [instruction] parses to, as one comparable record.
({bool known, int first, int last, bool styles, bool outline, bool links})
_parsed(String instruction) {
  final TocInstruction toc = parseTocInstruction(instruction)!;
  return (
    known: toc.isKnown,
    first: toc.firstLevel,
    last: toc.lastLevel,
    styles: toc.headingStyles,
    outline: toc.outlineLevels,
    links: toc.links,
  );
}

void main() {
  test('the forms Word writes give levels 1 to 3 from both sources', () {
    for (final String text in <String>[
      r' TOC \o "1-3" \h \z \u ',
      r'TOC \o "1-3" \h \z \u',
      r'TOC \o "1-3" \h \z \u  \* MERGEFORMAT',
      ' TOC \\o "1-3"\t\\h \\z\n\\u\u00A0',
    ]) {
      expect(_parsed(text), (
        known: true,
        first: 1,
        last: 3,
        styles: true,
        outline: true,
        links: true,
      ), reason: text);
    }
  });

  test('case, missing spaces and a range without quotes are read', () {
    for (final String text in <String>[
      r'toc \O "2-4" \H',
      r'TOC\o"2-4"\h',
      r'TOC \o 2-4 \h',
      r'TOC \o " 2 - 4 " \h',
    ]) {
      expect(_parsed(text), (
        known: true,
        first: 2,
        last: 4,
        styles: true,
        outline: false,
        links: true,
      ), reason: text);
    }
  });

  test('no range means levels 1 to 9', () {
    for (final String text in <String>[r'TOC \o', r'TOC \u', r'TOC \o \u']) {
      final TocInstruction toc = parseTocInstruction(text)!;
      expect(
        (toc.isKnown, toc.firstLevel, toc.lastLevel),
        (true, 1, 9),
        reason: text,
      );
    }
    expect(parseTocInstruction(r'TOC \u')!.headingStyles, isFalse);
    expect(parseTocInstruction(r'TOC \o')!.links, isFalse);
  });

  test('another switch is not known', () {
    for (final String rest in <String>[
      r'\a Figure',
      r'\b Part',
      r'\c "Figure"',
      r'\d "-"',
      r'\f',
      r'\l 1-2',
      r'\n',
      r'\n 2-2',
      r'\p "."',
      r'\s Table',
      r'\t "My style;1"',
      r'\w',
      r'\x',
      r'\* CHARFORMAT',
      r'\*',
      r'\',
      'word',
      r'\o "1-3"',
    ]) {
      expect(
        parseTocInstruction('TOC \\o "1-3" \\h $rest')!.isKnown,
        isFalse,
        reason: rest,
      );
    }
  });

  test('a range that cannot be read is not known', () {
    for (final String range in <String>[
      '""',
      '"3"',
      '"0-3"',
      '"3-1"',
      '"1-10"',
      '"1-99999999999999999999"',
      '"a-b"',
      '"1-3',
      '"-"',
    ]) {
      expect(
        parseTocInstruction('TOC \\o $range')!.isKnown,
        range == '"1-3',
        reason: range,
      );
    }
  });

  test('neither source of headings is not known', () {
    for (final String text in <String>['TOC', r'TOC \h \z', ' toc ']) {
      expect(parseTocInstruction(text)!.isKnown, isFalse, reason: text);
    }
  });

  test('another field gives null', () {
    for (final String text in <String>[
      '',
      '  ',
      ' PAGE ',
      r'TOCX \o "1-3"',
      r'"TOC" \o "1-3"',
      r'\o TOC',
      ' TC "x" ',
    ]) {
      expect(parseTocInstruction(text), isNull, reason: text);
    }
  });

  test('no text makes it throw', () {
    const String alphabet = 'TOC \\"-13ouhzt*\t\u00A0\uD800é';
    final Random random = Random(1);
    for (int i = 0; i < 5000; i++) {
      final String tail = <String>[
        for (int n = random.nextInt(24); n > 0; n--)
          alphabet[random.nextInt(alphabet.length)],
      ].join();
      final TocInstruction? toc = parseTocInstruction('TOC $tail');
      expect(toc, isNotNull, reason: tail);
      expect(toc!.firstLevel, inInclusiveRange(1, toc.lastLevel));
      expect(toc.lastLevel, inInclusiveRange(1, 9));
      parseTocInstruction(tail);
    }
  });

  test(r'\n says that entries have no page number', () {
    expect(parseTocInstruction(r'TOC \o "1-3" \n 1-1')!.omitsPages, isTrue);
    expect(parseTocInstruction(r'TOC \o "1-3"')!.omitsPages, isFalse);
  });
}
