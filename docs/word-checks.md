# Word checks

CI validates every DOCX fixture with the Open XML SDK and compares
LibreOffice's reading of it with the expected text (AGENTS.md, "Validation").
Neither is Word, so the owner opens each D milestone's documents in Word for
Mac as well. A milestone is done only when no document shows a repair prompt
or wrong text (decision
[`0010`](decisions/0010-phase-4-docx-document-model.md)). The format of this
page follows [`excel-checks.md`](excel-checks.md); the model's rules are in
[`docx-model.md`](docx-model.md).

The reference reader is Word for Mac (Microsoft 365). A document Word repairs
is a bug in the library.

Write the documents with:

```bash
dart run tool/write_fixtures.dart build/fixtures
dart run tool/round_trip_docx.dart build/fixtures build/model-docx
dart run tool/round_trip_docx.dart test/fixtures/owner/docx build/model-docx-owner
dart run tool/edit_docx.dart test/fixtures/owner/docx build/edited-docx-owner
```

(The D2 and D3 sections below use the same commands; their folders hold the
`d2_*` and `d3_*` documents as well. The D3 section adds one command, for a
document that ends in a table. The D4, D5 and D6 sections have commands of
their own, which write to `build/d4/`, `build/d5/` and `build/d6/`.)

`build/fixtures` also holds the workbooks of the Excel checks; open the
`d1_*.docx` files (D1), the `d2_*.docx` files (D2) and the `d3_*.docx` files
(D3); the `d4_*.docx` (D4), `d5_*.docx` (D5) and `d6_*.docx` (D6) files are
under `build/d4/`, `build/d5/` and `build/d6/`.
`tool/round_trip_docx.dart` prints each difference between an input and the
model's output and exits 1 on any, so run it first and expect none;
`tool/edit_docx.dart` likewise prints each problem with an edited document
and exits 1 on any. (CI uses other folder names: its
`build/model-docx` is the round trip of LibreOffice's re-save of the
fixtures, and its `build/edited-docx` the edit of that re-save.)

For every file, first check that Word opens it without a repair prompt ("Word
found unreadable content", "Word experienced an error trying to open the
file"). The lists below say what to see. The owner's own Word files are the
four in `test/fixtures/owner/docx/` (`blank.docx`, `features.docx`,
`long.docx` and, from D2, `builtins.docx`); their expected texts are
`<name>.expected.txt`.

## D1

### Fixtures: `build/fixtures/d1_*.docx`

Open each file in Word for Mac. No repair prompt; the text as listed.

- `d1_blank`: one empty paragraph. It looks like a new blank document: the
  font is Aptos at 12 pt (Home shows `Aptos (Body)` and `12`), the page is A4
  portrait (Layout > Size), and the Styles gallery lists Normal, Heading 1 and
  the other built-in styles in English. File > Properties shows no title,
  author or company.
- `d1_paragraphs`: five paragraphs (compare with
  `build/fixtures/d1_paragraphs.expected.txt`): `The first paragraph.` (style
  Normal), `A second paragraph, with a comma and a full stop.`, an empty
  paragraph, `The fourth paragraph follows an empty one.` and `Last.`.
- `d1_text_rules`: `Tab separated columns` with real tabs, a line starting
  with a tab, `Line one` and `Line two` on two lines of one paragraph (a line
  break, not a paragraph break), `Carriage return and line feed` and `are one
  break` on two lines, two lines with their leading and trailing or double
  spaces kept (turn on Show/Hide to count them), a paragraph of one space,
  `A control character was here: [].` with nothing inside the brackets, and
  `Two runs, one paragraph.` as one paragraph.
- `d1_unicode`: the Turkish line `Türkçe: İıĞğŞşÇçÖöÜü — Işık, iğne, şeker,
  çiçek.`, the German line with `ẞ`, the emoji line (an emoji, a thumbs up with
  a skin tone, a flag), the two supplementary-plane CJK characters, and
  `Toplam: 1.234,50 ₺ · Summe: 1.234,50 €`, none shown as a box or a question
  mark.
- `d1_large`: 2,000 paragraphs, `Paragraph 1 of 2000` to `Paragraph 2000 of
  2000`; it opens in a few seconds and the status bar counts the words.

### Round trips: `build/model-docx/*.docx` and `build/model-docx-owner/*.docx`

The model opened each document, read the body and saved it, changing nothing.
Open every file of both folders. No repair prompt, and each looks and reads as
the file it came from:

- `build/model-docx/d1_*.docx` as the list above.
- `build/model-docx-owner/blank.docx`, `features.docx` and `long.docx` as the
  owner's originals (`builtins.docx` is checked in D2): `features.docx`
  keeps its heading, bullet list, table, header, footer and comment;
  `long.docx` keeps its table of contents, two tables and lists, and its 15
  pages.

### Edited owner files: `build/edited-docx-owner/*.docx`

The model opened each of the owner's Word files and edited the body
(`tool/edit_docx.dart`, which lists the rules):

- it set the text of the first run that has text to `Edited by the model`,
  and made that run bold, in the theme colour accent 1;
- it replaced the last paragraph that holds plain runs only (no bookmark,
  field, hyperlink or drawing) with `Replaced by the model`;
- it added a paragraph `Added by the model` at the end, in the document's own
  Heading 1 style (the owner's files define it as `Balk1`, shown as
  `Başlık 1` in Turkish Word);
- it added a bullet list of two items after it: `First item`, and `Second
  item` at level 2.

Open `blank.docx`, `features.docx`, `long.docx` and `builtins.docx`. No repair
prompt, the edits visible, and everything else as in the original:

- `blank.docx`: it has no text, so no run is edited; its one empty
  paragraph reads `Replaced by the model`, then `Added by the model` as a
  Heading 1 and the two list items.
- `features.docx`: the heading `Quarterly report` reads `Edited by the model`,
  bold and in accent 1, and is still a Heading 1 (`Başlık 1`); `End of
  report.` reads `Replaced by the model`; the added heading and the list
  follow. The bullet list, table, header, footer and comment are as in the
  original.
- `long.docx`: the title `DENEME BELGESİ` reads `Edited by the model`, bold
  and in accent 1, in its Title style; the empty last paragraph reads
  `Replaced by the model`; the added heading and the list follow. The table
  of contents, the two tables, the lists and the 15 pages are as in the
  original (the added lines may start a sixteenth page).
- `builtins.docx`: `Bulleted one` reads `Edited by the model`, bold and in
  accent 1, still the first item of its list. `No spacing text` reads
  `Replaced by the model` (in the Normal style; `Example link` holds a
  hyperlink, so it is left alone); the table and `Example link` are as they
  were, and the added heading and the list follow.

### Save in Word

For `d1_blank`, `d1_text_rules` and one round-tripped owner file, change one
word, save in Word, close and reopen: no repair prompt, and the edit is there.

## D2

D2 types formatting, styles and lists. Open the D2 documents, their round
trips and the edited owner files in Word for Mac. Write them with the
commands at the top of this page. No repair prompt; then, per document, as
below. This section says what to look for; the result of the check is
recorded under "Results", and none is recorded here before the owner has
looked.

### Fixtures: `build/fixtures/d2_*.docx`

- `d2_run_formatting`: one paragraph per property, each run formatted as its
  text says: `Bold`, `Italic`, `Underline double red` (a double red line),
  `Underline words` (words underlined, spaces not), `Strike`, `Double
  strike`, `Caps`, `Small caps`, `Color 2E7D32` (green), `Color theme accent1
  shade` (a darker shade of the theme's accent 1, **not black or automatic**:
  the colour is written with `w:val="auto"` beside its theme attributes, see
  [`docx-model.md`](docx-model.md), "Properties"), `Color auto`, `Fonts
  Arial`, `Size 18`, `Size 9.5`, `Spacing expanded 2`, `Spacing condensed 1`,
  `Highlight yellow`, `Shading fill` (a pale green fill behind the text),
  `Subscript`, `Superscript` and `Language de-DE` (Review > Language shows
  German for that run).
- `d2_paragraph_formatting`: `Page break before` is first, so the break has
  no visible effect at the top of the page (Paragraph > Line and Page Breaks
  shows the box ticked); then each paragraph as its text says:
  alignment centre, right and justify; the indentations (the first-line
  indent and the hanging indent shown in the ruler); the three spacings
  (before 12 and after 6 at 1.5 lines, exactly 20, at least 16); `Keep with
  next`, `Keep lines together` and `Widow control off` (Paragraph > Line and
  Page Breaks show each box ticked or cleared); `Outline level 2` (Outline
  view shows it at level 2); `Borders: a red box and a rule between` (red
  top, left and right lines, a double bottom line in the automatic colour,
  and a dashed line between paragraphs); `Shading: a pale
  yellow fill`; and `Tab stops:` with a left stop at 1 in, a centre stop at
  3 in and a right stop at 6 in with a dot leader, so that `left`, `center`
  and `right` sit on them with dots before `right`.
- `d2_styles`: the Styles pane (Home > Styles Pane, "All styles") shows each
  built-in style once, under its Turkish name (`Başlık 1`, `Liste
  Paragrafı` and so on), and `Note` and `Code` besides them, with no style
  listed twice. The paragraphs read as their text says: `A title`
  in Title, `A subtitle` in Subtitle, three headings in Heading 1 to 3,
  `A quotation` in Quote, `A note in the custom style` in `Note` (indented,
  italic, grey, with a left border), `Code` in `Code` (Courier New 10 on grey)
  followed by plain text, and `Strong and emphasis` with the words in
  Strong and Emphasis. The default size is 11 pt.
- `d2_lists`: `Bullets:` and a bulleted list: a bullet (•) at level 1, a
  hollow bullet (◦) at level 2 for `Bullet one, nested`; `Numbers:` and a
  numbered list: `1.`, `a.` at level 2, `2.`; `Restarted numbers:` and a list
  that starts at `1.` again, not at 3.

### Round trips of the D2 documents

The model opened each document, read the body, loaded the styles and the
numbering and saved it, changing nothing. Open every file of both folders. No
repair prompt, and each looks and reads as the file it came from: the D2
fixtures as above, and `builtins.docx` as the original (two lists with two
levels, `Strong text`, `Emphasis text`, `No spacing text`, the table, the
header and footer, the link).

### Edited owner files

As under D1, "Edited owner files" (the edited run bold in accent 1, the added
heading, the two-item bullet list). Two more things to look at:

- the added heading shows as `Başlık 1` in the Styles pane, and the Styles
  pane of `features.docx` lists no second Heading 1 (the model reused
  `Balk1` and added no `Heading1`);
- the bullet list at the end uses the document's List Paragraph style
  (`Liste Paragrafı` in Turkish Word), bullets at level 1 and 2, and does
  not join an earlier list: Word may show them as the same list when two
  lists were pasted together; if it does, say so under Notes.

### Save in Word

For `d2_lists`, `d2_styles` and one edited owner file: change one word, save
in Word, close and reopen. No repair prompt, the edit is there, and the
lists and styles are as before.

## Own parts (decision 0011)

A new document's theme, styles, font table and settings are now written by
this library, so what a new document writes is checked again. The owner's
round trips and the edits keep the owner's own parts, but `styles.ensure`
and the list helpers add the rewritten definitions. Write the documents with
the commands at the top of this page and open:

- `d1_blank`: no repair prompt, Aptos at 12 pt (Home shows `Aptos (Body)`),
  the gallery offers Normal, Heading 1, Title, Subtitle, Strong, Emphasis and
  the other styles as before; Design > Colors shows the theme's colours.
- `d2_run_formatting`, `d2_styles` and `d2_lists`: as under D2.
- `build/edited-docx-owner/blank.docx` and `features.docx`: as under D2,
  "Edited owner files".
- Save `d1_blank` in Word, close and reopen: no repair prompt.

## D3

D3 types tables. Open the D3 fixtures, their round trips, the edited owner
files and the document that ends in a table in Word for Mac. Write them with
the commands at the top of this page, and with this one:

```bash
dart run tool/write_table_last.dart build/table-last
```

No repair prompt in any of them; then, per document, as below. This section
says what to look for: what each document should show comes from the code that
wrote it and from the SDK, not from Word, so read every statement here as what
to expect until the owner has looked. The result of the check is recorded under
"Results", and none is recorded here before then. Word repairs a table
with no row, a row with no cell and a cell with no paragraph, and the model
writes none of them; if a prompt appears anyway, read its recovery log and
name the part in "Notes".

A new document's root changed after the D1 check and the check of its own
parts: it now declares the real `w14` namespace, where it held a literal
placeholder. Open `build/fixtures/d1_blank.docx` again: no repair prompt, and
as under "Own parts (decision 0011)".

### Fixtures: `build/fixtures/d3_*.docx`

- `d3_basic`: `Before the table.`, a table of three columns and three rows,
  and `After the table.`. The table has the `Table Grid` style (thin black
  borders on every cell; the Table Design tab shows `Table Grid`, and the
  Styles pane lists it once, by its Turkish name in a Turkish Word), the
  look of Insert Table (Table Design > Header Row, First Column and Banded
  Rows are ticked, Banded Columns and the other two are not), the first row
  repeating as a header (Table Layout > Repeat Header Rows), the three
  columns of equal width that together fill the text width, and the cells
  `Name`, `Quantity`, `Price` / `Tea`, `2`, `3.50` / `Coffee`, `1`, `4.25`.
- `d3_header_row`: `A long table.`, then a table of 121 rows over several
  pages and `The end.`. The first row (`Number`, `Square`, `Text`) repeats at
  the top of every page (Table Layout > Repeat Header Rows is on for it, and
  for no other row); no row is split across a page break; the row `3`, `9`,
  `Row 3 of 120` is exactly 36 pt tall (Table Properties > Row shows
  `Exactly` and `36 pt`).
- `d3_merges`: a table of four columns and six rows, each cell reading
  `r<row>c<column>`, with five merges, so that the cells read as follows.
  Across: `r0c0` spans two columns in the first row (it holds `r0c0` and
  `r0c1`, one above the other). Down: `r1c0` spans the second and third rows
  (it holds `r1c0` and `r2c0`). A block: `r1c1`'s neighbours `r1c2`, `r1c3`,
  `r2c2`, `r2c3` are one cell, two columns wide and two rows tall, holding the
  four texts as four lines. Across three: in the fourth row `r3c1` spans three
  columns (`r3c1`, `r3c2`, `r3c3` as three lines) beside `r3c0`. A block at the
  edge: `r4c0`, `r4c1`, `r5c0`, `r5c1` are one cell two columns wide and two
  rows tall. Cells that were not merged (`r1c1`, `r2c1`, `r4c2`, `r4c3`,
  `r3c0`, `r5c2`, `r5c3`) are as they were. `After the merges.` follows.
- `d3_formatting`: a table of three columns whose widths are 100, 150 and 200 pt
  (Table Properties > Column shows them), with a fixed layout (Options >
  Automatically resize to fit contents is off), 450 pt wide, centred on the
  page (Table Properties > Table > Alignment is Center) with an indent of 12 pt
  set. The outer borders are dark blue lines 1 pt thick, the lines between rows are
  dashed and the lines between columns dotted; the cells have margins of 2 pt
  above and below and 6 pt at the sides. The header row reads `Top`, `Center`,
  `Bottom`, with the words at the top, in the middle and at the bottom of
  their cells (Table Properties > Cell > Vertical Alignment). The second row:
  `Shaded` on a pale yellow fill, `Vertical text` **rotated, reading from
  bottom to top** (Table Layout > Text Direction), and `Bordered` with a
  double line above it and a thick dark red line below. The third row
  (`High`, three times) is at least 48 pt tall (Table Properties > Row), with
  its text in the middle of each cell. The fourth row (`Splits`, three times)
  looks like any other: **Allow row to break across pages** is on and **Repeat
  as header row** is off (Table Properties > Row). `After the formatted table.`
  follows.
- `d3_nested`: `Tables in tables.`, then a table of two columns. Its second
  row holds, at the left, `Holds a table` followed by a table of two
  columns and two rows (`Inner a`, `Inner b` / `Inner c`, `Inner d`), and, at
  the right, `Holds a list` followed by a bulleted list of `First item` and
  `Second item`, with bullets. Its third row holds `Ends in a table` and
  then a one-cell table `Last in the cell`, at the left, and `Plain` at the
  right: Word shows a paragraph mark after the nested table (Show/Hide), as
  every cell must end in one. `After the tables.` follows.

### Round trips: `build/model-docx/d3_*.docx` and `build/model-docx-owner/*.docx`

The model opened each document, read the body and every property (the tables'
too), loaded the styles and the numbering and saved it, changing nothing;
`tool/round_trip_docx.dart` prints any difference from the input. Open the
`d3_*` documents of `build/model-docx` and every file of
`build/model-docx-owner`: no repair prompt, and each looks and reads as the
original. In the owner's files the tables are the ones to compare:
`features.docx` keeps its table, `long.docx` its two tables and
`builtins.docx` its table, with their borders, widths and text.

### Edited owner files: `build/edited-docx-owner/*.docx`

`tool/edit_docx.dart` edits tables as well as paragraphs now (its
rules are under D1, "Edited owner files", and in AGENTS.md). Besides the run,
the replaced paragraph, the heading and the list, it:

- set the text of the first paragraph of the first cell of the first table to
  `Edited cell`;
- appended a row to that table whose first cell reads `New row` and whose other
  cells are empty (left out when the table has no grid);
- appended a table of two columns before the added heading: a header row
  `Head one`, `Head two`, a row `Body one`, `Body two`, and a last row whose
  one cell, `Merged`, spans both columns.

Open `features.docx`, `long.docx` and `builtins.docx` (`blank.docx` has no
table to edit, but gets the appended one). No repair prompt, and:

- the first cell of the first table reads `Edited cell` and the table has a
  `New row` row at its end, in the table's own style and with the width of its
  columns; nothing else in the table changed;
- the appended table follows the original body, in the document's own `Table
  Grid` style if it has one, else in Word's definition, which the model adds
  (the Styles pane lists one `Table Grid`, by its Turkish name in a Turkish
  Word, never two), with `Head one` and `Head two` as a
  header row that repeats on a page break, and `Merged` across both columns of
  the last row (clicking in it selects one cell);
- the heading `Added by the model` and the two-item list follow the table, as
  under D2;
- `long.docx` may now run to a sixteenth page; its table of contents, two
  tables and lists are as in the original.

### A body that ends in a table: `build/table-last/d3_table_last.docx`

LibreOffice's text export never ends on a document whose body ends in a table,
so no fixture is one and CI cannot check this case; the owner is the check. The
body is an empty paragraph, `The table is the last block of the body.` and a
table of two columns that is the last block of the body: a header row `Name`,
`Value` and a row `Last`, `row`. Word writes a paragraph after every table it saves, so Word
cannot have made this file: it is the case where the model saves the table
last, before the document's final section properties.

Open it. No repair prompt, and the text and the table as above. Then add a
word to a cell, save in Word, close and reopen: no prompt appears, and Show/Hide
shows a paragraph mark after the table.

### Save in Word

For `d3_basic`, `d3_merges` and `d3_nested`, and one edited owner file: change
one word in a cell, save in Word, close and reopen. No repair prompt, the edit
is there, and the merges, the header and the nested table are as before. For
`d3_header_row`, also scroll to the third page: the header row is still there.

## D4

D4 types sections, headers, footers and complex fields. Open the D4 fixtures,
their round trips, the round trips and edits of the owner's files and the
document whose last block carries a section break in Word for Mac. All of them
are under `build/d4/`, the folder to open. Write them with:

```bash
dart run tool/write_fixtures.dart build/d4/fixtures
dart run tool/round_trip_docx.dart build/d4/fixtures build/d4/model
dart run tool/round_trip_docx.dart test/fixtures/owner/docx build/d4/model-owner
dart run tool/edit_docx.dart test/fixtures/owner/docx build/d4/edited-owner
dart run tool/write_table_last.dart build/d4/table-last
```

`tool/round_trip_docx.dart` and `tool/edit_docx.dart` print each problem and
exit 1 on any, so expect none. Never run `soffice` on `build/d4/table-last`.

No repair prompt in any of them; then, per document, as below. As under D3, this
section says what to look for: what each document should show comes from the
code that wrote it and from the SDK, not from Word, so read every statement here
as what to expect until the owner has looked. The result is recorded under
"Results", and none is recorded here before then. In the views below,
Show/Hide is the ¶ button on the Home tab; a section's values are read with the
cursor in that section. The menus are Word for Mac's: Layout > Margins > Custom
Margins (with its Margins and Layout tabs), Layout > Columns > More Columns,
Layout > Line Numbers, and Insert > Page Number > Format Page Numbers.

### Fixtures: `build/d4/fixtures/d4_*.docx`

- `d4_sections`: three pages and four sections; Show/Hide shows a section break
  at the end of each of the first three.
  - Section 1, page 1: A4 portrait (21 × 29.7 cm), margins of 3.81 cm on the
    four sides and a gutter of 0.64 cm, so the text sits a little further right
    than the margin alone. The text is in the middle of the page, top to bottom
    (Layout tab, Vertical alignment: Center). Its two paragraphs read
    `Portrait, with wide margins, its pages numbered from 5.` and `Its lines are
    numbered and it sits in the middle of the page.`. The lines carry numbers
    in the left margin, from 1 (Line Numbers: Restart Each Section). The pages
    have no visible number, so read it in Format Page Numbers: Start at 5.
  - Section 2, page 2: A4 landscape (Orientation: Landscape), margins of 2.54 cm
    and no gutter, two columns of equal width with a line between them (More
    Columns: Two, Line between ticked), no line numbers, the text at the top of
    the page, and Format Page Numbers on Continue from previous section. It
    holds `Landscape, in two columns with a line between them.` and `The second
    paragraph of the columns.`. Word balances columns before a continuous
    break, so each paragraph may sit in a column of its own.
  - Section 3, the same page: the break before it is continuous (Layout tab,
    Section start: Continuous). One column across the landscape page, below
    the two: `Continuous: this section starts on the same page, in one column.`.
  - Section 4, page 3: Letter portrait (21.59 × 27.94 cm, Size shows Letter) on
    a page of its own (Section start: New page), margins of 2.54 cm. It holds
    `Letter, on a page of its own.`, a table and `After the table.`. The table
    is the check of the 10 twips (`docx-model.md`, "Known gaps of D3"): `Name`,
    `Value` / `Width`, `The text width less 10 twips`, in `Table Grid`, with a
    repeating header row and two columns of equal width (Table Properties >
    Column: 8.25 cm each). **The table reaches both margins:** with the ruler
    on, its right edge sits on the right margin, as a table inserted by hand on
    that page does. A gap or an overhang that can be seen is the finding to
    report, with the widths Table Properties shows.
- `d4_headers`: five pages, three sections, and in Header & Footer (double click
  a header) Different Odd & Even Pages ticked everywhere. Each page shows:

  | Page | Section | Body | Header | Footer |
  |---|---|---|---|---|
  | 1 | 1 | `Page one of section one: the first page stories.` | `First header one` | `First footer one` |
  | 2 | 1 | `Page two of section one: the even stories.` | `Even header one` | `Even footer one` |
  | 3 | 1 | `Page three of section one: the default stories.` | `Header one` | `Footer one` |
  | 4 | 2 | `Section two inherits the stories of section one.` | `Even header one` | `Even footer one` |
  | 5 | 3 | `Section three has its own header and footer.` | `Header three` | `Footer three` |

  Different First Page is ticked in section 1 only, so pages 4 and 5 show no
  first story. In section 2 every header and footer has Link to Previous on
  (Word labels them `Same as Previous`). In section 3 the odd header and footer
  have it off, and the even ones on: type nothing, only look.
- `d4_fields`: one page. The body reads `This is page 1.` and `A field the model
  has no helper for: Custom text.`. The footer has two lines:
  `Page 1 of 1, section pages: 1` and `Printed on <date> at <time>`, the date
  as `dd.MM.yyyy` and the time as `HH:mm`, those of the moment Word opened the
  file. Each of the five, and `Custom text`, is a field: it turns grey when
  clicked, and Option-F9 (Fn as well on a Mac keyboard) shows its code: ` PAGE
  `, ` NUMPAGES `, ` SECTIONPAGES `, ` DATE \@ "dd.MM.yyyy" `, ` TIME \@ "HH:mm"
  ` and ` QUOTE "Custom text" `. Option-F9 again hides them.
  - **`DATE` and `TIME` have an empty result in the file**, so what shows is what
    Word computed. If the second line stays `Printed on  at `, that is the
    finding to report, with what Update Field (Control-click the place, or F9)
    does there: the model's rule for these two rests on this check.
  - **Page numbers move.** Click at the end of the body and press Cmd-Return
    for a page break. The footer on page 1 and on page 2 now read `Page 1 of 2, section pages: 2` and
    `Page 2 of 2, section pages: 2`. Undo the break, or close without saving.

### Round trips: `build/d4/model/d4_*.docx` and `build/d4/model-owner/*.docx`

The model opened each document, read the body, every property, every section
value and every header and footer, and saved it, changing nothing;
`tool/round_trip_docx.dart` prints any difference from the input. The three
`d4_*` documents of `build/d4/model` are byte for byte the fixtures, which
`cmp` shows, so opening the fixtures covers them. Open every file of
`build/d4/model-owner`: no repair prompt, and each looks and reads as the
original. In the owner's files the headers and footers are the ones to compare:
`features.docx` keeps `Jet Office test footer` and its header, `long.docx` its
`Sayfa <n>` footers on odd and even pages and its table of contents, and
`builtins.docx` its `Footer text`.

### Edited owner files: `build/d4/edited-owner/*.docx`

`tool/edit_docx.dart` adds a footer and a section to what it did under D1, D2
and D3 (AGENTS.md has its rules). The table, the heading and the list it appends
are now in a section of their own, on a landscape page. Open all four files.
No repair prompt, and:

- **Footer page numbers.** The last paragraph of the default footer reads
  `Page <n> of <m>`, with `<n>` the page and `<m>` the pages, both moving from
  page to page. In `blank.docx` it is the only text of a footer the file did not
  have. In `features.docx` it follows `Jet Office test footer`, and in
  `builtins.docx` `Footer text`. `long.docx` has even pages of their own and
  only its default footer changed, so `Page <n> of <m>` follows `Sayfa <n>` on odd
  pages, and even pages show `Sayfa <n>` alone.
- **The last section landscape.** The original body keeps its pages, and the
  document ends with one new landscape A4 page (Orientation: Landscape, Size: A4,
  Section start: New page; Show/Hide shows a `Section Break (Next Page)` after the
  original body). When the original body ended in a table or a break, an empty
  paragraph carries the break. The margins are those of the page before.
- That page holds the table of D3's list (`Head one`, `Head two`, `Body one`,
  `Body two`, `Merged`), whose two equal columns reach the margins of the wider
  page, then `Added by the model` and the two-item list, as under D2.
- The new section's header and footer have Link to Previous on, so its footer
  shows the same `Page <n> of <m>`.
- The edits to the original body (the first run, the replaced paragraph, the
  first cell and its `New row`) are as under D1 and D3; the headers and footers
  not named here are as in the original.

### A section break last: `build/d4/table-last/d4_break_last.docx`

The model adds no block after a section break, so the body's last block carries
the break and the last section holds nothing: Word cannot have made this file,
no fixture may be one, and CI does not open it in Word. The owner is the check.
The body is an empty paragraph and `This paragraph carries the last section
break.`.

Open it. No repair prompt, and the two paragraphs as above; Show/Hide shows a
`Section Break (Next Page)` after the second. Word may show a second, empty page
with a paragraph of its own: that is Word's to add, and is no problem. A repair
prompt here is the finding to report: the model's rule that it adds no block
after a break rests on this check. Then add a word to the second paragraph,
save in Word, close and reopen: no prompt, and the break and the word are there.

`build/d4/table-last/d3_table_last.docx` is the D3 document, written again by
the same command; its check is under D3.

### Save in Word

For `d4_sections`, `d4_headers`, `d4_fields` and one edited owner file: change
one word in the body and one in a footer, save in Word, close and reopen. No
repair prompt, the edits are there, and the sections, the stories on their
pages and the fields are as before: `d4_sections` still has its four sections,
`d4_headers` its five pages with the table above, `d4_fields` its five fields
(`DATE` and `TIME` now hold a result in the file), and the edited owner file its
last page landscape.

## D5

D5 types pictures, hyperlinks, bookmarks and the document properties. Open the
D5 fixtures, their round trips and the round trips and edits of the owner's
files in Word for Mac. All of them are under `build/d5/`, the folder to open.
Write them with:

```bash
dart run tool/write_fixtures.dart build/d5/fixtures
dart run tool/round_trip_docx.dart build/d5/fixtures build/d5/model
dart run tool/round_trip_docx.dart test/fixtures/owner/docx build/d5/model-owner
dart run tool/edit_docx.dart test/fixtures/owner/docx build/d5/edited-owner
```

`tool/round_trip_docx.dart` and `tool/edit_docx.dart` print each problem and
exit 1 on any, so expect none.

No repair prompt in any of them; then, per document, as below. As under D3 and
D4, this section says what to look for: what each document should show comes
from the code that wrote it and from the SDK, not from Word, so read every
statement here as what to expect until the owner has looked. The result is
recorded under "Results", and none is recorded here before then. A picture's
size is read in Picture Format > Size (or Format Picture > Size and Position),
its name in the Selection Pane (Picture Format > Selection Pane) and its
description with Control-click > View Alt Text. A link's address shows when
the pointer rests on it; Cmd-click follows it. File > Properties shows the
document properties (its Summary, Statistics and Custom tabs).

### Fixtures: `build/d5/fixtures/d5_*.docx`

- `d5_pictures`: one page.
  - The body reads `A PNG at its pixel size, 4 by 2 pixels, follows.`, then a
    paragraph holding only a picture, so small that it shows as a dot:
    0.11 cm wide and 0.05 cm high (3 × 1.5 pt, its 4 × 2 pixels at 96 dpi),
    named `PNG`, alt text `A PNG of 4 by 2 pixels`, inline with the text (Wrap
    Text: In Line with Text) and with its aspect locked.
  - A table in `Table Grid`, its first row a repeating header: `Kind`,
    `Picture` / `JPEG, 144 points wide` and, in the second cell, a picture
    5.08 cm wide and 8.47 cm high (144 × 240 pt, its 3 × 5 pixels scaled with
    their ratio), named `JPEG`, followed in the same paragraph by `The JPEG, 3
    by 5 pixels`.
  - Then `After the pictures.`.
  - **The header logo on every page.** The header holds the same 4 × 2 PNG, as
    small, named `Logo`, then `Logo beside the header text`. Click at the end
    of the body and press Cmd-Return: page 2 shows the logo and the text in
    its header too. Undo the break, or close without saving.
- `d5_links`: one page. The body reads:
  - `Overview` in Heading 1, inside the bookmark `Overview` (Insert >
    Bookmark lists it; Go To there selects the heading).
  - `Visit the project page for more.`: `the project page` is a link in the
    Hyperlink style (blue, underlined); resting on it shows the tooltip `The
    project page`, and Cmd-click opens `https://example.com/jet-office` in the
    browser.
  - `Back to the overview.`: `the overview` is a link in the same style;
    Cmd-click jumps to the heading `Overview`, and Edit Hyperlink shows it as a
    place in this document, the bookmark `Overview`.
  - `After the links.`.
  - **The footer link.** The footer reads `Footer link: example.com`;
    `example.com` is a link, and Cmd-click (or double click into the footer
    first) opens `https://example.com/`.
- `d5_properties`: one page, `This document has its properties set.`. File >
  Properties:
  - Summary: Title `The D5 properties`, Subject `Document properties`, Author
    `jet_office`, Company `Jet Office`, Category `Fixtures`, Keywords `docx;
    properties; d5`, Comments `Every core property, the company and the
    application.`; Manager empty.
  - Statistics: Created 8 November 2026 at 09:30 UTC and Modified 8 November
    2026 at 10:45 UTC (Word shows the local time: 12:30 and 13:45 in Türkiye),
    Last saved by `The fixture list`, Revision number `3`.
  - The content status `Final` and the application `jet_office` are in the
    file too; Word for Mac may not show them. Report where they show, if
    anywhere.

### Round trips: `build/d5/model/d5_*.docx` and `build/d5/model-owner/*.docx`

The model opened each document, read the body, every property, every picture,
link and bookmark, every section value and story and the document properties,
and saved it, changing nothing; `tool/round_trip_docx.dart` prints any
difference from the input. `build/d5/model/d5_properties.docx` is byte for
byte the fixture, which `cmp` shows. `d5_pictures` and `d5_links` hold the same
parts with the same bytes, but in another ZIP order: loading the body parses
the main part's relationships, and a parsed relationships part is written after
those never parsed, here the header's or footer's (as since D1; the D4 fixtures
had no such part). Open those two as well: they must look as the fixtures do.
Open every file of `build/d5/model-owner`: no repair prompt, and each
looks and reads as the original, with File > Properties as the original's. In
the owner's files the links are the ones to compare: `long.docx` keeps its
table of contents, whose entries jump to their headings, and `builtins.docx`
its external link.

### Edited owner files: `build/d5/edited-owner/*.docx`

`tool/edit_docx.dart` adds a picture, two links, a bookmark and a title to what
it did under D1 to D4 (AGENTS.md has its rules). Open all four files. No repair
prompt, and:

- **The new page.** The last, landscape page holds, after the table, the
  paragraph `A picture, links to jet_office and the added heading.`: after `A
  picture` sits the 4 × 2 PNG as a dot (0.11 × 0.05 cm), `jet_office` is a
  link to `https://example.com/jet-office` (Cmd-click opens it), and `the
  added heading` is a link that jumps to `Added by the model`, the heading
  below it.
- **The bookmark.** Insert > Bookmark lists `Model_edit`, and Go To selects the
  text of `Added by the model`. In `long.docx` it sits among the file's own
  `_Toc` bookmarks (tick Hidden bookmarks to see those).
- **The title.** File > Properties > Summary shows the title `Edited by the
  model`; every other property is the original's.
- The links take the document's own Hyperlink style: `long.docx` and
  `builtins.docx` have it under the id `Kpr`, as Turkish Word writes it, and in
  `blank.docx` and `features.docx`, which have none, Word's definition is
  added (blue, underlined).
- The rest is as under D4: the footer's `Page <n> of <m>`, the table, the
  heading and the list, and the edits of the original body.

### Save in Word

For `d5_pictures`, `d5_links`, `d5_properties` and one edited owner file:
change one word in the body, save in Word, close and reopen. No repair
prompt, the edit is there, and the pictures (sizes, names, the header logo),
the links (addresses, the jump to the bookmark, the footer link) and the
properties (Word now updates Modified, Last saved by and Revision number, the
rest stays) are as before.

## D6

D6 adds `DocxListExport`, a list as a Word document: a header with a logo, a
name and a date, a table whose header row repeats, a footer with the page
number and the number of pages. Open the two D6 fixtures, their round trips,
the round trips and edits of the owner's files and the benchmark's large
document in Word for Mac. All of them are under `build/d6/`, the folder to
open. Write them with:

```bash
dart run tool/write_fixtures.dart build/d6/fixtures
dart run tool/round_trip_docx.dart build/d6/fixtures build/d6/model
dart run tool/round_trip_docx.dart test/fixtures/owner/docx build/d6/model-owner
dart run tool/edit_docx.dart test/fixtures/owner/docx build/d6/edited-owner
dart run tool/write_list_into.dart test/fixtures/owner/docx \
  build/d6/list-into-owner
```

`tool/round_trip_docx.dart` and `tool/edit_docx.dart` print each problem and
exit 1 on any, so expect none. The benchmark's document is written by
`dart run tool/write_large_docx.dart build/d6/benchmark` to
`build/d6/benchmark/large.docx` (the Chrome benchmark cannot write files);
if that file is not there, skip its check and leave its row `not checked`.

No repair prompt in any of them; then, per document, as below. As under D3 to
D5, this section says what to look for: what each document should show comes
from the code that wrote it and from the SDK, not from Word, so read every
statement here as what to expect until the owner has looked. The result is
recorded under "Results", and none is recorded here before then. A page's
size and margins are in Layout > Size and Margins; a header or footer opens by
double clicking it; Option-F9 shows a field's code (Option-F9 again hides it).

### Fixtures: `build/d6/fixtures/d6_*.docx`

- `d6_list`: three A4 portrait pages (Layout > Size: A4) with margins of
  2.5 cm (Layout > Margins: Normal is 2.54 cm; here the top, bottom, left and
  right read 2.5 cm) and a header and footer of 1.25 cm from the edge.
  - **The header, on every page.** One line: a small picture at the left (a 4 ×
    2 pixel PNG scaled to 20 pt high, so a thin stripe: 0.71 cm high, 1.41 cm
    wide), `Müşteri listesi` in bold in the middle of the line and the date
    `08.11.2026` at the right edge. Click into the header and look at the ruler:
    a centre tab stop at the middle of the text and a right tab stop at its
    right edge. The date is plain text, not a field: it does not turn grey when
    clicked and Option-F9 shows no code. Scroll to page 2 and page 3: the same
    header.
  - **The footer, on every page.** `Sayfa 1 / 3`, `Sayfa 2 / 3` and
    `Sayfa 3 / 3`, centred. `1`, `2` and `3` are `PAGE` fields and `3` is a
    `NUMPAGES` field: each turns grey when clicked, and Option-F9 shows ` PAGE `
    and ` NUMPAGES `. If the total reads another number than the pages there
    are, press Cmd-A then F9 to update the fields and report both.
  - **The caption.** The first line of the body, `Kasım 2026 müşteri
    bakiyeleri`, is bold and 14 pt, above the table.
  - **The table.** Five columns, `Kod`, `Müşteri`, `Tarih`, `Tutar` and `Pay`,
    in `Table Grid` (thin black borders on every cell). Table Properties >
    Column shows `Kod` 2.12 cm, `Tarih` 2.47 cm, `Tutar` 3.17 cm and `Pay` 1.76
    cm (60, 70, 90 and 50 pt), and `Müşteri` taking what is left of the text
    width. The header row is bold on light grey (Table Properties, Borders and
    Shading: Fill `D9D9D9`, or Table Design > Shading: White, Background 1,
    Darker 15%).
  - **The header row repeats.** On page 2 and page 3 the first row of the table
    is the grey header `Kod`, `Müşteri`, `Tarih`, `Tutar`, `Pay` again (Table
    Properties > Row: Repeat as header row at the top of each page is ticked
    on the first row, and Allow row to break across pages is off). No row is
    split between two pages.
  - **The data.** 120 rows, `M-1001` to `M-1120`. The first reads `M-1001`,
    `Çağlar Işık`, `01.01.2026`, `1.234,50 ₺`, `0%`; the second `M-1002`,
    `İpek Özdemir`, `02.02.2026`, `1.251,75 ₺`, `5%`; the last `M-1120`,
    `Şükrü Doğan`, `08.12.2026`, `3.287,25 ₺`, `95%`. The Turkish letters ç ğ ı
    İ ö ş ü read right (names cycle through six, among them `Gülşen Şahin`,
    `Ümit Yıldız` and `Ömer Çelik`). The `Tarih`, `Tutar` and `Pay` columns, and
    their headers, are aligned to the right edge of their cells (Home >
    Align Right is highlighted in them), `Kod` and `Müşteri` to the left.
  - **The totals, on the last page.** The last row reads `Toplam` in the first
    cell, nothing in the next two and `271.305,00 ₺` in the `Tutar` column,
    in bold, right-aligned, not shaded. It is a value written by the caller, not
    a formula: a number written in a cell is not a field and Option-F9 shows
    nothing there.
  - **After the table.** Click at the end of the document: below the table is
    one empty paragraph, as Word needs after a table. It does not start a page
    of its own; if the last page holds only that paragraph, report it.
  - **Fonts.** The text is in the document's own font (Aptos, 12 pt), not a
    font of the helper's.
- `d6_list_landscape`: A4 landscape (Layout > Orientation: Landscape) with
  margins of 1.27 cm on all four sides and no gutter; the header and footer
  still 1.25 cm from the edge.
  - **The header, on every page.** No picture: a tab, `Monthly figures` in bold
    in the middle and `11/8/26` (the English short date of 8 November 2026) at
    the right edge. The footer reads `Page 1 of <n>`, centred, and `<n>` should
    be 2 (41 rows on landscape A4); report the count Word makes if it is not.
  - **The table.** Twelve columns, `Code`, `Name`, `Started`, `Amount` and
    `Month 1` to `Month 8`, in `Table Grid`, the header row bold on light grey
    and repeated at the top of every page. `Code`, `Name`, `Started` and
    `Amount` are 1.76, 3.18, 2.12 and 2.47 cm wide (50, 90, 60 and 70 pt); the
    eight month columns share the rest of the 27.16 cm text width equally, and
    the table reaches both margins (with the ruler on, its right edge sits on
    the right margin). **No column is cut off or wraps a number:** every month
    cell fits on one line.
  - **The data.** 40 rows, `C100` to `C139`. The first reads `C100`, `Item 1`,
    `2026-01-01`, `10.50`, then `0.3`, `0.5`, `0.8`, `1.0`, `1.3`, `1.5`, `1.8`,
    `2.0`; the second `C101`, `Item 2`, `2026-02-02`, `1,010.75`, `0.5`, `1.0`,
    and so on. The `Started`, `Amount` and month columns are right-aligned.
  - **No totals row:** the last row is `C139`.
  - **After the table.** One empty paragraph, as in `d6_list`.

### Round trips: `build/d6/model/d6_*.docx` and `build/d6/model-owner/*.docx`

The model opened each document, read the body, every property, every picture,
link and bookmark, every section value and story and the document properties,
and saved it, changing nothing; `tool/round_trip_docx.dart` prints any
difference from the input. `build/d6/model/d6_*.docx` should be byte for byte
the fixtures, or hold the same parts with the same bytes in another ZIP order
as D5's did (`cmp` says which): open both and compare them with the fixtures
above. Open every file of `build/d6/model-owner`: no repair prompt, and each
looks and reads as the original, with File > Properties as the original's.

### Edited owner files: `build/d6/edited-owner/*.docx`

`tool/edit_docx.dart` makes the same edits as under D5 (AGENTS.md has its
rules); since D6 it sets the title with `OfficeProperties.copyWith`, so every
other property is the original's. Open all four files. No repair prompt, and
as under D5: the footer's `Page <n> of <m>`, the landscape page with the
table, the picture, the two links, the heading `Added by the model` in the
bookmark `Model_edit`, the list, the title `Edited by the model` in File >
Properties > Summary, and in the other fields of File > Properties the
original's (author, company, dates, revision), none lost.

### A list in the owner's files: `build/d6/list-into-owner/*.docx`

`tool/write_list_into.dart` wrote the same Turkish list (`Müşteri listesi`,
three rows and the totals row `Toplam`) into the last section of each of the
four owner files, with `DocxListExport.writeTo`. Open all four: no repair
prompt, and in each:

- **The file's own content is as before**, from its first page to its last
  paragraph, and the list comes after it: the caption `Kasım 2026 müşteri
  bakiyeleri`, the table of four rows below the grey header row (`Kod`,
  `Müşteri`, `Tarih`, `Tutar`, `Pay`; the last row `Toplam`), one empty
  paragraph.
- **The header and footer, on every page of the last section.** The header
  shows the small logo at the left, `Müşteri listesi` in bold in the middle and
  `08.11.2026` at the right edge; the footer reads `Sayfa <n> / <m>`, centred.
  In a section before the last, the file's own header and footer are as they
  were. If the list's section had a different first page, that page now shows
  the list's header too: the list turns the title page off.
- **Even pages too, in `long.docx`**, which has different odd and even pages:
  scroll to an even page of the list's section and see the same header and
  footer as on an odd page. In `blank.docx`, `builtins.docx` and `features.docx`
  there is no even setting and nothing to see.
- The list sets A4 portrait and Word's blank margins (and one text column) on
  the last section, so its pages may differ in size or margins from the
  file's own.
- Save in Word and reopen one of them: the same.

### The benchmark's document: `build/d6/benchmark/large.docx`

About 40,000 paragraphs: the owner's `long.docx` repeated 385 times, the first
paragraph with text after the middle changed to `Edited by the model`, saved by
the model (`tool/write_large_docx.dart`). It is a stress test and not a design:
nobody reads it.

- Word opens it without a repair prompt. It is long (15 pages repeated 385
  times, so some 5,800 pages; the exact number is Word's): report how long it
  took to open and the page count the status bar gives.
- The table of contents of each copy jumps to its own copy's headings (Cmd-click
  a few entries): the bookmark ids and `_Toc` names were made unique per copy.
- Search for `Edited by the model` (Cmd-F): exactly one hit, near the
  middle of the document.
- Close without saving, or save in Word and reopen (see below).

### Save in Word

For `d6_list`, `d6_list_landscape` and one edited owner file: change one word
in the body, save in Word, close and reopen. No repair prompt, the edit is
there, and the header (logo, name, date), the footer (`Sayfa 2 / 3`), the
repeating header row, the right-aligned columns, the totals row and the page
sizes are as before. For `d6_list` also add a line to the
caption and see that the table moves down and its header row still repeats on
the next page.

## T1

T1 adds `DocxTemplate`, the fill of a template's values (decision
[`0024`](decisions/0024-docx-template-fill.md)). Open the filled and unfilled
T1 fixtures, and the owner's templates filled, in Word for Mac. All of them
are under `build/t1/`, the folder to open. Write them with:

```bash
dart run tool/write_t1_check.dart build/t1
dotnet run --project tool/ooxml_validate -- build/t1
```

`tool/write_t1_check.dart` writes `t1_values.docx`, `t1_merge_fields.docx`,
`t1_template.docx` and `t1_merge_fields_template.docx` (the last two are the
templates unfilled, to compare with) and `owner/`, each `template_*.docx` of
`test/fixtures/owner/docx/` filled with the fixed Turkish data
(`fillDocxData()`). It prints a problem and exits 1 on any, so expect none.

**The owner's templates.** The owner authors two templates in Word for Mac
(spec section 13) and puts them in `test/fixtures/owner/docx/` with manifest
entries and confirmed expected texts: `template_invoice.docx` (a company, a
customer, a date, amounts, a table, a header and a footer with page numbers, a
comment on a tag, a tracked change next to a field) and `template_letter.docx`
(merge fields, `{{}}` tags mixed with them, a header and a footer). Only the
owner edits those files and their expected texts. `template_invoice.docx` is
there (made in Word for Mac 16.114.4, fictional data), and the owner checked it
filled on 2026-11-18; `template_letter.docx` is there too (Word for Mac
16.114.4, fictional data), and the owner checked it filled on 2026-12-08.

No repair prompt in any of them, and each saves in Word without a prompt; then,
per document, as below. As under D3 to D6, this section says what to look for:
what each document should show comes from the code that wrote it and from the
SDK, not from Word, so read every statement here as what to expect until the
owner has looked. The result is recorded in the table below, and none is
recorded before then. Option-F9 shows a field's code (Option-F9 again hides
it).

### Fixtures and owner templates: `build/t1/*.docx` and `build/t1/owner/*.docx`
- Every value is in place and in the formatting of its tag: where the tag's
  first brace was bold the value is bold; the red `{{musteri.ad}}` gives a red
  `Ayşe Yılmaz`. The text around a tag is unchanged.
- The amount reads `1.234,56 ₺`, the date `14.11.2026`, the quantity `2,5`.
- `t1_values.docx`: the missing value is visibly `{{yok}}`, and only that
  tag is left. The header and the footer show the company and the date.
- Section tags (`{{#x}}`, `{{/x}}`), if a template has them, are visible as
  written: T1 does not fill them.
- Page numbers in a header or footer still update (the field is untouched).
- `t1_merge_fields.docx`: no field is left (Option-F9 shows no code, and
  Cmd-A then F9 changes nothing), the date is in the switch's form
  (`14.11.2026`), the amount in Turkish separators (`Tutar: 1.234,56`), the
  name in capitals, and the text of `\b` and `\f` stands around a value.
- `owner/template_invoice.docx`: the comment on a tag is still anchored (it
  shows beside the same text); the tracked change next to a field is still in
  the Review pane's list.
- `t1_template.docx` and `t1_merge_fields_template.docx` are the unfilled
  templates: they must look as written and have no repair prompt either.

### Save in Word

For `t1_values`, `t1_merge_fields` and every owner file: change one word, save
in Word, close and reopen. No repair prompt, the edit is there, and every
filled value and field is as before.

### Results

One row per file or check. `Result` is `ok`, `sorun` (a problem) or `not
checked`; `Notes` says what was seen.

| Date | Word | File | Result | Notes |
|---|---|---|---|---|
| 2026-12-09 | Word for Mac 16.114.4 | `build/t1/t1_values.docx` | ok | Header `Teklif: Acme A.Ş.`, footer `Tarih: 14.11.2026`; `Acme A.Ş.` bold; red `Ayşe Yılmaz`; `14.11.2026`, `1.234,56 ₺`, `2,5`; the table's three rows filled; only `{{yok}}` left, visible. |
| 2026-12-09 | Word for Mac 16.114.4 | `build/t1/t1_merge_fields.docx` | ok | No field left (Option-F9 shows no code; Cmd-A, F9 changes nothing); `Sayın Ayşe,`; `AYŞE YILMAZ`; `14.11.2026`; `Tutar: 1.234,56`; the `w:fldSimple` and the field in a sentence filled. |
| 2026-12-09 | Word for Mac 16.114.4 | `build/t1/t1_template.docx` | ok | Tags as written, in the body, header and footer; no repair prompt. |
| 2026-12-09 | Word for Mac 16.114.4 | `build/t1/t1_merge_fields_template.docx` | ok | Fields as written (Option-F9 shows their codes); no repair prompt. |
| 2026-11-18 | Word for Mac 16.114.4 | `build/t1/owner/template_invoice.docx` | ok | Values in place (Ayşe Yılmaz, 14.11.2026, 1.234,56 ₺); the comment on {{musteri.ad}} still anchored; the tracked change next to the page number in the Review list; page numbers update. |
| 2026-12-08 | Word for Mac 16.114.4 | `build/t1/owner/template_letter.docx` | ok | No field left; header `Acme A.Ş. – Atatürk Bulvarı No: 1, Çankaya / Ankara`; `Sayın Ayşe,` from `\b` and `\f`; `AYŞE YILMAZ`; field and tag dates `14.11.2026`; `1.234,56 ₺`; the field and the tag in one paragraph both filled; footer `Sayfa 1`; no repair prompt. |
| 2026-12-09 | Word for Mac 16.114.4 | Save in Word: `build/t1/t1_values.docx`, `build/t1/t1_merge_fields.docx` | ok | Edited, saved, closed and reopened; no repair prompt, values as before. |
| 2026-11-18 | Word for Mac 16.114.4 | Save in Word: `build/t1/owner/template_invoice.docx` | ok | Edited, saved, reopened, no repair prompt. |
| 2026-12-08 | Word for Mac 16.114.4 | Save in Word: `build/t1/owner/template_letter.docx` | ok | Saved in Word, no prompt. |

## T2

T2 fills sections of a template: repeated table rows and blocks, conditions
and scopes (decision [`0024`](decisions/0024-docx-template-fill.md)). Write
the files with:

```bash
dart run tool/write_t2_check.dart build/t2
dotnet run --project tool/ooxml_validate -- build/t2
```

No repair prompt in any of them, and each saves in Word without a prompt. Read
every statement here as what to expect until the owner has looked. The owner
looked on 2026-11-18, and every statement about the fixtures and the owner's
`template_invoice.docx` filled held. No fixture removes a section that holds
a comment, so whether Word for Mac accepts a comment left with neither range
nor reference (decision [`0025`](decisions/0025-docx-template-sections-and-fill-rules.md))
was not checked and stays open.

### Fixtures: `build/t2/*.docx`
- `t2_values.docx`: three lines, `Durum: Ödendi`, two notes, `İskonto yok.`,
  the header `Acme A.Ş. – ÖDENDİ`; `Eksik: {{#yok}}gizli{{/yok}}` is visible
  as written. Insert > Bookmark lists `kalem` once.
- `t2_empty.docx`: the line table keeps its header row and totals row only;
  `Durum: Ödenmedi`; no notes; `İskonto uygulandı.`.
- `t2_lines_1.docx` and `t2_lines_40.docx`: 1 and 40 lines; in the 40-line one
  the table runs over two pages and the header row repeats on page 2.
- `t2_nested.docx`: two groups, each with its picture, its content control
  `Kontrol`, its tracked insertion ` (yeni)` and its table; the Review pane
  lists two insertions, each accepted or rejected on its own; the comment
  `Kontrol edildi` shows once, beside the first group.
- `t2_template.docx` and `t2_nested_template.docx` look as written.

### Owner templates: `build/t2/owner/*.docx`
- `template_invoice_1`, `_40`, `_0`: 1, 40 and 0 lines (the row gone, the
  header row left), the paid and unpaid variants, the comment still anchored,
  the header and footer filled on every page, page numbers updating.

### Save in Word
For `t2_values`, `t2_nested`, `t2_lines_40` and every owner file: change one
word, save, close, reopen: no repair prompt, the edit there.

### Results

| Date | Word | File | Result | Notes |
|---|---|---|---|---|
| 2026-11-18 | Word for Mac | `build/t2/t2_values.docx` | ok |  |
| 2026-11-18 | Word for Mac | `build/t2/t2_empty.docx` | ok |  |
| 2026-11-18 | Word for Mac | `build/t2/t2_lines_1.docx` | ok |  |
| 2026-11-18 | Word for Mac | `build/t2/t2_lines_40.docx` | ok |  |
| 2026-11-18 | Word for Mac | `build/t2/t2_nested.docx` | ok | Two groups, two Kontrol controls, two insertions accepted and rejected one by one; the comment once beside the first group, as 0025 point 7 says; both pictures keep the template's name Picture 7 with new ids 7 and 8, valid. |
| 2026-11-18 | Word for Mac | `build/t2/t2_template.docx` | ok |  |
| 2026-11-18 | Word for Mac | `build/t2/t2_nested_template.docx` | ok |  |
| 2026-11-18 | Word for Mac 16.114.4 | `build/t2/owner/template_invoice_1.docx` | ok |  |
| 2026-11-18 | Word for Mac 16.114.4 | `build/t2/owner/template_invoice_40.docx` | ok | 40 lines over several pages in landscape; the header row repeats. |
| 2026-11-18 | Word for Mac 16.114.4 | `build/t2/owner/template_invoice_0.docx` | ok |  |
| 2026-11-18 | Word for Mac | Save in Word | ok | t2_values, t2_nested and t2_lines_40: edited, saved, reopened, no repair prompt. The owner files (`template_invoice_1`, `_40`, `_0`) saved too, Word for Mac 16.114.4, no repair prompt. |

## T3

T3 fills pictures and proves the template fill on an invoice and a contract
(decision [`0026`](decisions/0026-docx-template-pictures-and-fixed-names.md)):
a picture whose alt text is a tag (`{{logo}}`) shows the data's image in its
box, inline or floating, and a picture given to a text tag becomes an inline
picture. Write the files with:

```bash
dart run tool/write_t3_check.dart build/t3
dotnet run --project tool/ooxml_validate -- build/t3
```

`tool/write_t3_check.dart` writes the ten `t3_*` fixtures (each template
beside itself filled), `t3_invoice_1.docx`, `t3_invoice_40.docx` and
`t3_invoice_1000.docx`, `t3_invoice_no_logo.docx` (`logo` `null`),
`t3_contract_no_secrecy.docx` (`gizlilik` `false`) and `owner/`, each
`template_*.docx` of `test/fixtures/owner/docx/` filled with
`fillDocxData()`. Among them is the owner's `template_pictures.docx`, made in
Word for Mac: a header logo set to "In Front of Text" with the alt text
`{{logo}}` typed in the Alt Text pane, an inline logo with the alt text
`{{logo}}`, a signature picture with the alt text `{{imza}}`, `{{imza_metin}}`
typed as text, and `{{firma.unvan}}`. The tool would print "no owner picture
template" without it. The other owner templates hold no picture, so they show
the T2 result.

The data's logo is a red striped PNG of 240 by 80 pixels (3 to 1); the
templates' placeholder image is a blue striped one of the same size, so a
picture still blue was not filled. No repair prompt in any file, and each
saves in Word without a prompt. Read every statement here as what to expect
until the owner has looked; none is recorded before then. Right-click a
picture > Format Picture > Size shows its size; View Alt Text shows its alt
text.

### Fixtures: `build/t3/*.docx`
- `t3_invoice.docx`: the header logo red, 4 cm wide and about 1.33 cm high
  in its 4 by 1.5 cm box (its ratio kept, not distorted), at the box's left;
  `Acme A.Ş.` below it (the template keeps them in two paragraphs), its first brace's bold kept; the invoice number
  `FTR-2026-000123` with its comment still anchored; 12 lines, the totals
  `8.675,00 ₺`, `1.735,00 ₺` and `10.410,00 ₺`; `Durum: Ödenmedi, son ödeme
  14.12.2026`; two notes; the bank details; the signature picture filling
  its 3 by 1.2 cm box exactly (`stretch`: the 3 by 5 pixel JPEG pulled to the
  box); the footer's address and `Sayfa <page> / <pages>`, updating.
- `t3_invoice_1.docx`, `t3_invoice_40.docx`, `t3_invoice_1000.docx`: 1, 40 and
  1,000 lines; from 40 lines the table runs over pages and the header row
  repeats on each; the 1,000-line one opens in a few seconds, pages to the end
  (scroll to the last page: the three totals rows, then the signature), and
  every page has the red logo in its header.
- `t3_invoice_no_logo.docx`: the header shows the template's blue picture,
  its alt text still `{{logo}}`; nothing else differs from `t3_invoice`.
- `t3_contract.docx`: both parties' blocks filled; five clauses, each a
  `Heading2` heading (`Madde 1 – Konu` to `Madde 5 – Uyuşmazlık`) and its
  paragraph; the confidentiality
  block (`Gizlilik`) with its tracked insertion in the Review pane, which can
  be accepted or rejected, and the bookmark `gizlilik` in Insert > Bookmark;
  the payment table's three rows; the merge field's date `1 Aralık 2026`
  (Option-F9 shows no code); the signature table's two pictures: the left one
  filling its box exactly, the right one (160 by 60 pixels) keeping its
  ratio. Their names were `{{imza.veren}}` and `{{imza.alan}}`; now each is
  `Picture <n>` (Picture Format > Selection Pane). The right one is striped
  in the placeholder's blue too, so tell it by its name and its ratio of
  about 2.7 to 1 (the placeholder's is 3 to 1), not by its colour.
- `t3_contract_no_secrecy.docx`: as `t3_contract` without the
  confidentiality heading and clause; the Review pane lists no insertion and
  Insert > Bookmark has no `gizlilik`.
- `t3_pictures.docx`, each picture after its label:
  - the header logo and the logo named by `name`: red, 4 cm wide, ratio kept;
  - `{{genis}}` (300 by 100) in a 3 cm square: 3 cm wide, 1 cm high, at the
    box's top-left; `{{uzun}}` (100 by 300): 3 cm high, 1 cm wide, narrower
    than its box and starting at the box's left edge;
  - the cropped logo: the template's crop (`a:srcRect`) applied to the new
    image; whether that looks right is the question of this check (decision
    0026: the crop stays);
  - the logo whose blip also named an SVG: shows the red PNG, not the SVG's
    dark blue rectangle (the SVG extension was removed);
  - the signature in the table cell: stretched to its 4 by 1 cm box;
  - the product table: three rows, `Masa`, `Sandalye`, `Lamba`, each with its
    own picture in a 2 cm square, the wide one shorter, the tall one
    narrower;
  - `{{imza_metin}}`: a small picture 60 points wide after its label;
    `{{simge}}`: the 48 by 16 picture at its own size (36 by 12 points);
  - the placeholder `{{firma.unvan}}` (a text value), `{{yok_resim}}` (no
    value) and the one in the tracked insertion: still the blue template
    picture with their alt text; the insertion still in the Review pane;
  - keep ratio against stretch: compare the logo (ratio kept, one side short
    of the box) with the signature (the box exactly, distorted on purpose).
- `t3_anchored.docx`: the header logo floats "In Front of Text" 12 cm right
  of the column, red, 4 cm wide and about 1.33 cm high, its top-left corner
  where the template's was; the body's `{{genis}}` picture wrapped "Square",
  3 cm wide and 1 cm high at the box's top-left, the paragraph's text
  flowing around it; Layout Options still show "In Front of Text" and
  "Square".
- `t3_removed_comment.docx`: `Ana metin.` and `Son.`; the section went with
  its comment's range and reference, and the comment itself stays in the
  comments part with neither. The question of this check (decision 0025):
  Word for Mac opens it without a repair prompt, and the comment is either
  not shown or shown without an anchor; any repair prompt is a problem.
- The five `*_template.docx` files look as written: tags and blue
  placeholder pictures, no repair prompt.

### Owner templates: `build/t3/owner/*.docx`
- `template_pictures.docx`: `Firma: Acme A.Ş.`; the floating header logo
  and the inline logo red, each in the box Word gave it with its ratio kept,
  the floating one still "In Front of Text" at its top-left corner; the
  signature stretched to its box (`imza` is a stretched picture in
  `fillDocxData()`); after `İmza metni: ` a picture 60 points wide in place of
  `{{imza_metin}}`; no tag left (View Alt Text of each picture shows no
  `{{`).
- `template_invoice.docx` and `template_letter.docx`: as in T2 and T1.

### Save in Word
For `t3_invoice`, `t3_invoice_1000`, `t3_contract`, `t3_pictures`,
`t3_anchored`, `t3_removed_comment` and every owner file: change one word,
save, close, reopen: no repair prompt, the edit there, the pictures as
before.

### Results

| Date | Word | File | Result | Notes |
|---|---|---|---|---|
| 2026-12-09 | Word for Mac | `build/t3/t3_invoice.docx` | ok | Header logo 4 by 1.33 cm, ratio kept; `Acme A.Ş.` below it, in its own paragraph as in the template (this page said "beside it" until this check); the comment on the invoice number anchored; 12 lines and the three totals; `Durum: Ödenmedi, son ödeme 14.12.2026`; notes, bank details, the signature stretched to its box; `Sayfa 1 / 2`. |
| 2026-12-09 | Word for Mac | `build/t3/t3_invoice_1.docx`, `t3_invoice_40.docx`, `t3_invoice_1000.docx` | ok | Totals right; from 40 lines the header row repeats on each page; the 1,000-line one opens in a few seconds, its last page holds the totals and the signature; the logo in every page's header. |
| 2026-12-09 | Word for Mac | `build/t3/t3_invoice_no_logo.docx` | ok | The header keeps the template's picture, its alt text `{{logo}}`. |
| 2026-12-09 | Word for Mac | `build/t3/t3_contract.docx` | ok | Both parties filled; five `Heading2` clauses; the tracked insertion in `Gizlilik` accepted and rejected (each undone); the bookmark `gizlilik` listed; three payment rows; the merge field's `1 Aralık 2026` with no code under Option-F9, the tag's `Tarih: 01.12.2026`; both signatures named `Picture <n>`, the right one's ratio 2.7. |
| 2026-12-09 | Word for Mac | `build/t3/t3_contract_no_secrecy.docx` | ok | No `Gizlilik` heading or clause, no insertion, no `gizlilik` bookmark. |
| 2026-12-09 | Word for Mac | `build/t3/t3_pictures.docx` | ok | Every size and alt text as listed (checked by Format Picture > Size and View Alt Text, not by colour): the filled pictures' alt text empty, `Unvan`, `Yok` and `Değişiklik` keep theirs, the last still in its tracked insertion; the SVG one shows the striped PNG. The crop (10 % left and right, 5 % top and bottom, kept from the template, decision 0026) looks right on the striped image; the owner accepts that a new image takes the template's crop, though its visible part (2.67 to 1) is stretched about 12 % wider in the 3 to 1 box. |
| 2026-12-09 | Word for Mac | `build/t3/t3_anchored.docx` | ok | The header logo "In Front of Text" 12 cm right of the column, ratio 3 to 1; the body picture "Square", its paragraph's text flowing beside it. |
| 2026-12-09 | Word for Mac | `build/t3/t3_removed_comment.docx` | ok | Opens with no repair prompt; `Ana metin.` and `Son.`; the comment left without range or reference is not shown (decision 0025's question answered). |
| 2026-12-09 | Word for Mac | `build/t3/*_template.docx` (five) | ok | Tags and placeholder alt text as written; no repair prompt. |
| 2026-12-09 | Word for Mac | `build/t3/owner/template_pictures.docx` | ok | `Firma: Acme A.Ş.`; the floating header logo still "In Front of Text", the inline logo and the signature filled, no alt text left; a picture after `İmza metni: `. |
| 2026-12-09 | Word for Mac | `build/t3/owner/template_invoice.docx`, `template_letter.docx` | ok | As in T2 and T1. |
| 2026-12-09 | Word for Mac | Save in Word | ok | `t3_invoice`, `t3_invoice_1000`, `t3_contract`, `t3_pictures`, `t3_anchored`, `t3_removed_comment` and the three owner files: edited, saved, closed, reopened; no repair prompt, the pictures as before. |

## C3 reference file

C3 makes a chart in a Word document an object of the model (decision
[`0028`](decisions/0028-docx-chart-host.md)). No Word-made chart document is
in the repository, so what Word writes for a chart (its frame, its chart
part, its embedded workbook) is an estimate until the owner makes one in Word
for Mac by the steps below (decision 0028, point 11; Q1 of the C3 plan). It
is the template of the typed form, as Excel's own files were for C1 and C2.
No session writes under `test/fixtures/owner/`: the owner saves the file
there and adds its manifest entry.

Every chart here is told apart by its kind, its title, its alt text, its
name in the Selection Pane and its size, never by its colour. Keep Word's
defaults otherwise: no chart style, colour, layout or data change beyond the
steps. Use Word for Mac in the language it is set to (Turkish Word names a
chart `Grafik 1` where English Word names it `Chart 1`; either is what the
file should show), and write down the version from Word > About Word.

### Make `chart_reference.docx`
1. File > New Document (a blank document). Save it at once as
   `chart_reference.docx` (File > Save As, format "Word Document (.docx)").
2. Type `Grafik referans belgesi.` and press Return.
3. **Chart 1, a column chart, inline.** Insert > Chart > Column > Clustered
   Column. Word opens a small Excel window with its sample data; close that
   window without changing anything (Word keeps the data in the document).
   The chart sits in its own paragraph, in line with the text (Layout
   Options: "In Line with Text", Word's default). Right-click the chart >
   View Alt Text and type `Sütun grafiği`. Click after the chart and press
   Return.
4. Type `İkinci grafik:` and press Return.
5. **Chart 2, a pie, inline.** Insert > Chart > Pie > Pie. Close the Excel
   window unchanged. Alt text `Pasta grafiği`. Click after the chart and
   press Return.
6. Type `Üçüncü grafik, metin kaydırmalı:` and press Return.
7. **Chart 3, a line chart, Square wrapping.** Insert > Chart > Line > Line
   with Markers. Close the Excel window unchanged. Layout Options (the
   button beside the chart, or Format > Wrap Text) > Square. Alt text
   `Çizgi grafiği`. Leave it where Word put it; do not drag it. Click after
   it in the text and press Return.
8. Type `Son.` (the body ends in this paragraph, not in a chart).
9. **Chart 4, in the header.** View > Header and Footer (or double-click the
   top margin). In the header, Insert > Chart > Bar > Clustered Bar. Close
   the Excel window unchanged. Alt text `Başlık grafiği`. Format Chart Area
   (right-click the chart) > Size: height 3 cm, width 8 cm, so this chart is
   told apart by its size as well as by its kind and alt text. Close the
   header (Header & Footer > Close Header and Footer, or double-click the
   body).
10. File > Save, then close Word. Do not open Edit Data on any chart before
    saving: the file must hold Word's own first workbook.

### Record what Word shows
Reopen the file and write down, for each chart, in this order (charts 1 to
3 in the body, chart 4 in the header):
- its kind (column, pie, line with markers, bar) and its title as shown
  (Word's default title is `Chart Title` or `Grafik Başlığı`, or the series
  name);
- its name in the Selection Pane (Home > Arrange > Selection Pane, or
  Shape Format > Selection Pane), such as `Chart 1` or `Grafik 1`;
- its alt text (View Alt Text) and its size (Format Chart Area > Size,
  height and width in cm);
- its wrapping (Layout Options: "In Line with Text" or "Square");
- for chart 1 only: Chart Design > Edit Data > Edit Data in Excel, and note
  the sheet's name (the tab at the bottom), whether `A1` looks empty, the
  first row's and first column's texts, and whether the data is a table
  (Table Design appears on the ribbon when a cell of it is selected; note the
  table's name there). Close Excel without saving and close the document
  without saving.

### Put it in the repository
1. Copy `chart_reference.docx` to `test/fixtures/owner/docx/`.
2. Draft its text:

   ```bash
   dart run tool/draft_expected_docx.dart test/fixtures/owner/docx/chart_reference.docx
   ```

   Check every line of the review list against Word: the four text
   paragraphs, and an empty line for each paragraph that holds only a chart
   (a chart has no text). Charts and the header are not in the body's text.
3. Add its entry to `test/fixtures/owner/docx/manifest.json`, with
   `"producer"` the Word version written down above and `"confirmedBy":
   "owner"` once the text is checked, and commit the file unmodified with
   its `.expected.txt`.

### What it settles
Each is an estimate in the code until this file (the C3 plan, Part 2c):
- the frame: `wp:docPr name` (`Chart 1` or `Grafik 1`), `wp14:anchorId` and
  `editId`, `a:graphicFrameLocks`, the `dist*` margins and Word's default
  size (assumed 432 by 252 points, 15.24 by 8.89 cm);
- the chart part: `c:externalData` (assumed `r:id="rId3"` with
  `c:autoUpdate val="0"`, after `c:txPr`), whether Word writes
  `c:printSettings` (Excel does; Word may not), `c:roundedCorners`, the
  `c14:style` alternate content, `c:clrMapOvr`, the `c16r3` extension, and
  any other difference from Excel's default chart
  (`test/drawingml/chart/support/word_charts.dart` holds the estimates);
- the embedded workbook: its part name and numbering
  (`word/embeddings/Microsoft_Excel_Worksheet.xlsx`, then `...1.xlsx`?), the
  sheet's name per language (`Sheet1` or `Sayfa1`), whether a table covers
  the block and its name (assumed `Table1`), what `A1` holds (assumed a
  space, the table's first column name) and the names of other unnamed
  columns (`lib/src/office_charts/embedded_workbook.dart`);
- the chart's style and colour parts beside it (`word/charts/styleN.xml`,
  `colorsN.xml`), which the model does not write for a new chart.

### Results

2026-12-11, Word for Mac 16.114.4, Turkish: the owner made
`chart_reference.docx` by the steps above and confirmed its text. The
Claude Word add-in's `word/webextensions/` parts were removed from the
package with the owner's approval; every other part is as Word wrote it.
What the file shows (read from the package):

- the frames: `Grafik 1` and `Grafik 2` inline, `Grafik 3` anchored with
  `wp:wrapSquare`, each 5,486,400 by 3,200,400 EMU (432 by 252 points, the
  estimate); the header chart `Grafik 5` (Word skipped 4) inline, 2,880,000
  by 1,080,000 EMU (8 by 3 cm); each alt text as typed;
- the chart parts: `word/charts/chart1.xml` to `chart4.xml`, each with
  `styleN.xml` and `colorsN.xml` beside it (`rId1` and `rId2`) and
  `c:externalData r:id="rId3"` with `c:autoUpdate val="0"` (the estimate);
- the embedded workbooks: `word/embeddings/Microsoft_Excel__al__ma_Sayfas_.xlsx`,
  then `..._1.xlsx` to `..._3.xlsx` (Turkish Word's "Çalışma Sayfası" with
  its non-ASCII letters replaced by `_`; the estimate was
  `Microsoft_Excel_Worksheet.xlsx`); sheet `Sayfa1`; a table over the
  block (`xl/tables/table1.xml`).

P4 compares the rest of the estimates with the file and corrects them.

What P4 settled (`docs/drawingml-charts.md`, "Word's parts", and
`docs/docx-model.md`, "Charts"):

- the frame: Word's matches the writer's but for three things the writer
  leaves out: the `wp14:anchorId` and `editId` ids, an effect extent of
  12,700 EMU right and bottom (15,875 on the header chart) and `w:noProof`
  in the run. The default size, 432 by 252 points, is Word's. Word names a
  chart `Grafik <n>` (`Chart <n>` in English Word) by its own counter; the
  model names an added chart without a name `Chart <id>`.
- the chart part: `c:externalData r:id="rId3"` with `c:autoUpdate val="0"`
  is Word's; Word writes no `c:printSettings`, so a chart the model adds to a
  document has none either (`DrawingChartSpace.printSettings`), and a
  replaced one keeps what it had; `c:roundedCorners`, the `c14:style`
  alternate content, the `c16r3` extension and the automatic title are as
  the writer writes them. The model writes no style or colour part, so its
  workbook relationship is `rId1` where Word's is `rId3`.
- the embedded workbook: the name stays English Word's,
  `Microsoft_Excel_Worksheet.xlsx` then `...1.xlsx`, whatever the language
  (Word names it after its own name of the object type and finds it by its
  relationship, never by the name; the numbering is Word's); the sheet and
  table stay `Sheet1` and `Table1` (English Word's; Turkish Word's are
  `Sayfa1` and `Tablo1`); `A1` holds a space, as Word's; the table has no
  filter and no style, as Word's (the estimate had both); Word's thin cell
  borders are not written.
- the typed form: none of the four charts reads typed as Word wrote it,
  because Word spells two sample numbers with 17 digits
  (`4.4000000000000004`, `8.1999999999999993`), which the writer writes in
  their shortest form. With those two respelled, charts 1, 3 and 4 (column,
  line, bar) read typed; chart 2, the pie, stays a view, for Word writes a
  `c16:uniqueId` on each slice's `c:dPt`, which the typed form has no field
  for. The tests hold the four parts byte for byte
  (`test/drawingml/chart/support/word_charts.dart`).

## C3

C3 makes a chart in a Word document an object of the model (decision
[`0028`](decisions/0028-docx-chart-host.md)): charts are read typed, added
inline, replaced, resized and removed, each with an embedded workbook Word's
Edit Data opens, and a template's repeated block copies its chart. Write the
files with:

```bash
dart run tool/write_c3_check.dart build/c3
dotnet run --project tool/ooxml_validate -- build/c3
dotnet run --project tool/ooxml_validate -- build/c3/reference
dotnet run --project tool/ooxml_validate -- build/c3/owner
```

`tool/write_c3_check.dart` writes the five `c3_*` fixtures,
`c3_edit_data.docx` (`c3_charts` with its first chart's data changed),
`reference/`, the owner's `chart_reference.docx` saved unchanged and edited,
and `owner/`, every other owner Word file with a chart added at its end.

Tell each chart apart by its kind, its title, its alt text (right-click >
View Alt Text), its name in the Selection Pane (Home > Arrange > Selection
Pane) and its size (right-click > Format Chart Area > Size), never by its
colour. No repair prompt in any file. Read every statement here as what to
expect until the owner has looked; none is recorded before then.

### Fixtures: `build/c3/*.docx`
- `c3_charts.docx`: `Grafik belgesi.`, then in the body, each inline in its
  own paragraph:
  - a column chart titled `Satışlar`, name `Satışlar`, alt text
    `Sütun grafiği`, 15.24 by 8.89 cm, two series `Kuzey` and `Güney` over
    `1. Çeyrek` to `3. Çeyrek`;
  - after `Pasta grafiği:`, a pie titled `Giderler`, name `Giderler`, alt
    text `Pasta grafiği`, 10.16 by 7.62 cm, four slices `Kira`, `Maaş`,
    `Vergi`, `Diğer` with percentage labels;
  - a two-column table: `Çizgi` in its first cell, a line chart titled
    `Eğilim`, name `Eğilim`, alt text `Hücrede çizgi grafiği`, 7.62 by
    5.08 cm, in its second;
  - after `Birleşik ve dağılım grafikleri:`, a combination titled `Gelir ve marj`, name `Gelir ve marj`, alt text
    `İkincil eksenli birleşik grafik`, 15.24 by 8.89 cm: columns on the
    left axis, a line on a second axis at the right;
  - a scatter chart titled `Ölçümler`, name `Ölçümler`, alt text
    `Dağılım grafiği`, 15.24 by 8.89 cm;
  - `Son.`;

  and in the header `Rapor başlığı` and a bar chart, name `Başlık grafiği`,
  alt text `Başlıkta çubuk grafiği`, 8 by 3 cm. Every number in Turkish form
  (`135,25`).
- For each of those six charts: Chart Design > Edit Data > Edit Data in
  Excel opens a workbook whose sheet holds the chart's numbers, the series
  names in the first row, the categories in the first column; change one
  number there, close Excel: the chart shows the new value. Close the
  document without saving.
- `c3_options.docx`: `Options.`, a line chart titled
  `Eight series`, name `Eight series`, alt text `Line chart of eight
  series`, 15.24 by 8.89 cm, eight series with the legend at the right and
  dates as categories, then `End.`.
- `c3_floating.docx`: `Kayan grafik:`, then a chart Word floats with Square
  wrapping (Layout Options: "Square") beside `Metin grafiğin yanından
  akar.`, then `Son.`. The chart is a line chart titled `Kayan çizgi`, name `Grafik 3`, alt text `Kayan grafik`, 10.58 by 7.06 cm
  (300 by 200 points; Word for Mac shows the width as 10.59 cm)
  (replaced from a column chart and resized; its one series reads 2,4, 4,4
  and 1,8 in Edit Data).
- `c3_template.docx`: `Kalemler:`, `{{#kalemler}}`, `{{aciklama}}`, a column
  chart titled `Kalem`, name `Kalem grafiği`, alt text `Tekrarlanan sütun
  grafiği`, 10.16 by 5.08 cm, `{{/kalemler}}`, `Son.`.
- `c3_template_filled.docx`: `Kalemler:`, then for each of `Danışmanlık`,
  `Yazılım lisansı` and `Kurulum` the line and a copy of that chart (each
  named `Kalem grafiği`, 10.16 by 5.08 cm), then `Son.`; Edit Data on the
  second copy, change a number, close Excel: only that copy changes.
- `c3_edit_data.docx`: as `c3_charts`, but the first chart titled
  `Satışlar (düzeltildi)`, its `Kuzey` values 200, 210,5 and 220 and its
  `Güney` values 180, 190 and 170,25; Edit Data shows them in the same
  cells as `c3_charts`'s.

### The reference file: `build/c3/reference/*.docx`
- `chart_reference.docx`: the owner's file saved by the model unchanged:
  the four charts as the owner made them.
- `chart_reference_edited.docx`: chart 1 (`Grafik 1`) now a pie titled
  `Pasta` of three slices `A`, `B`, `C`, its alt text still `Sütun
  grafiği`; chart 2 (`Grafik 2`, the pie) 10.58 by 7.06 cm (Word shows 10.59); chart 3
  (`Grafik 3`, the line) gone, its paragraph's text kept; a column chart
  titled `Model chart`, name `Model chart`, after `Son.`; the header chart
  as made. Edit Data on the new pie shows its three values.

### Owner files: `build/c3/owner/*.docx`
Each owner Word file but `chart_reference.docx`, unchanged but for a
paragraph at the end holding a column chart titled `Model chart`, name
`Model chart`, 15.24 by 8.89 cm, two series `North` and `South` over `a`,
`b`, `c`.

### Save in Word
For `c3_charts`, `c3_floating`, `c3_template_filled`, `c3_edit_data`,
`chart_reference_edited` and one owner file: change one word, save, close,
reopen: no repair prompt, the charts as before, Edit Data still opening
each one's workbook.

### Results

| Date | Word | File | Result | Notes |
|---|---|---|---|---|
| 2026-12-14 | Word for Mac 16.114.4 | `build/c3/c3_charts.docx` | ok | No repair prompt, no warning; the six charts by kind, title, name, alt text and size as listed (Format ribbon height and width, Selection Pane, View Alt Text; not by colour), the header chart included. Edit Data in Excel opened each chart's workbook, series names in the first row, categories in the first column; a changed number showed in the chart. |
| 2026-12-14 | Word for Mac 16.114.4 | `build/c3/c3_options.docx` | ok | Eight series, the legend at the right, dates `01.01.2026` to `01.04.2026` as categories; name, alt text and 15.24 by 8.89 cm as listed. |
| 2026-12-14 | Word for Mac 16.114.4 | `build/c3/c3_floating.docx` | ok | Square wrapping, the text flowing beside the chart, also after a drag; line chart `Kayan çizgi`, `Grafik 3`, `Kayan grafik`; Word shows 10.59 by 7.06 cm for the file's 300 by 200 points (3,810,000 by 2,540,000 EMU, 10.583 cm: Word's rounding); Edit Data 2,4, 4,4 and 1,8. |
| 2026-12-14 | Word for Mac 16.114.4 | `build/c3/c3_template.docx` | ok | Tags and the chart as listed. |
| 2026-12-14 | Word for Mac 16.114.4 | `build/c3/c3_template_filled.docx` | ok | Three copies under `Danışmanlık`, `Yazılım lisansı` and `Kurulum`, no tag left; Edit Data on the second copy changed only that copy. |
| 2026-12-14 | Word for Mac 16.114.4 | `build/c3/c3_edit_data.docx` | ok | First chart `Satışlar (düzeltildi)`, `Kuzey` 200, 210,5, 220 and `Güney` 180, 190, 170,25 in the same cells; the other five charts as in `c3_charts`. |
| 2026-12-14 | Word for Mac 16.114.4 | `build/c3/reference/chart_reference.docx` | ok | As the owner made it. |
| 2026-12-14 | Word for Mac 16.114.4 | `build/c3/reference/chart_reference_edited.docx` | ok | Chart 1 a pie `Pasta` of `A`, `B`, `C` with its alt text kept and its three values in Edit Data; chart 2 resized; chart 3 gone, its text kept; `Model chart` after `Son.`; the header chart as made. |
| 2026-12-14 | Word for Mac 16.114.4 | `build/c3/owner/*.docx` (seven) | ok | Each as before, with `Model chart` at its end (`North` and `South` over `a`, `b`, `c`, 15.24 by 8.89 cm); no repair prompt. |
| 2026-12-14 | Word for Mac 16.114.4 | Save in Word | ok | `c3_charts`, `c3_floating`, `c3_template_filled`, `c3_edit_data`, `chart_reference_edited` and one owner file: a word changed, saved to a copy, closed, reopened; no repair prompt, the charts as before, Edit Data opening the workbook, the header chart's too. |

## D7 reference file

D7 makes content controls typed (decision
[`0030`](decisions/0030-docx-content-controls.md), point 8). The only control
in an owner file is Word's page number gallery, so what Word writes for every
other kind is an estimate until the owner makes
`content_controls_reference.docx` by the steps below. D7's reading part is
built meanwhile; the part that writes and creates controls waits for the file.

The steps are in Turkish, for Word for Mac with a Turkish interface, with the
English names in brackets. The Turkish menu names were written without the
owner's Word at hand: where one differs, the English name decides. Every
control is told apart by its kind, its title and its text, never by its colour.

### Adımlar: `content_controls_reference.docx`

Genel kurallar:

- Belgeye gerçek kişi, müşteri ya da firma bilgisi yazmayın; yalnızca
  aşağıdaki metinleri kullanın.
- Adımlarda yazmayan hiçbir ayarı (renk, stil, yazı tipi) değiştirmeyin.
- Bir denetimin başlığını vermek için: denetimin içine tıklayın, Geliştirici >
  Özellikler (Developer > Properties), "Başlık" (Title) kutusuna adı yazın.
  "Etiket" (Tag) kutusunu 12. adım dışında boş bırakın.
- Bir denetimden çıkmak için sağ ok tuşuna, metnin sonundan sonra bir kez daha
  basın; sonra Return ile yeni paragrafa geçin. Her denetim kendi
  paragrafında, önüne yazılan etiketten sonra durur.

1. **Önce Word'ünüzün ne sunduğunu yazın.** Word > Hakkında (About Word)
   penceresindeki sürümü not edin. Word > Tercihler > Şerit ve Araç Çubuğu
   (Preferences > Ribbon & Toolbar) içinde "Geliştirici" (Developer) sekmesini
   açın. Bu sekmede şu denetimlerden hangileri var, hangileri yok, tek tek
   yazın: zengin metin (Rich Text), düz metin (Plain Text), resim (Picture),
   onay kutusu (Check Box), birleşik giriş kutusu (Combo Box), açılan liste
   (Drop-Down List), tarih seçici (Date Picker), yinelenen bölüm (Repeating
   Section). "Eski" (Legacy) form alanları sayılmaz, onları kullanmayın.

   **Eksik varsa:** tüm dosyayı Windows için Word'de aynı adımlarla yapın,
   kaydedin, sonra Mac'teki Word'de açıp bir boşluk yazıp silerek yeniden
   kaydedin. Windows yoksa web için Word'ü deneyin. O da yoksa Mac'in
   sunduklarıyla devam edin ve olmayan her denetimin adımını atlayın; atlanan
   adımları not edin. Hangi yolu kullandığınızı yazın.
2. Dosya > Yeni Belge (File > New Document). Hemen masaüstüne
   `content_controls_reference.docx` adıyla kaydedin (Dosya > Farklı Kaydet,
   biçim "Word Belgesi (.docx)"). `İçerik denetimleri referans belgesi.` yazıp
   Return'e basın.
3. **Düz metin.** `Düz metin: ` yazın, bir düz metin denetimi ekleyin, başlığı
   `Düz metin`, içine `Kuzey Yapı` yazın.
4. **Zengin metin.** `Zengin metin: ` yazın, bir zengin metin denetimi ekleyin,
   başlığı `Zengin metin`, içine `Bu kelime kalın` yazın ve yalnızca `kalın`
   kelimesini kalın yapın.
5. **İşaretli onay kutusu.** `İşaretli kutu: ` yazın, bir onay kutusu ekleyin,
   başlığı `İşaretli kutu`, kutuyu tıklayıp işaretleyin.
6. **Boş onay kutusu.** `Boş kutu: ` yazın, bir onay kutusu ekleyin, başlığı
   `Boş kutu`, işaretlemeyin.
7. **Açılan liste.** `Açılır liste: ` yazın, bir açılan liste ekleyin, başlığı
   `Açılır liste`. Özellikler'de üç öğe ekleyin; görünen ad ve değer (Display
   Name, Value) sırasıyla: `Kuzey` ve `K`, `Güney` ve `G`, `Doğu` ve `D`. Word'ün
   kendi koyduğu ilk öğeyi ("Bir öğe seçin" gibi) silmeyin. Listeden `Güney`
   öğesini seçin.
8. **Birleşik giriş kutusu.** `Birleşik kutu: ` yazın, bir birleşik giriş kutusu
   ekleyin, başlığı `Birleşik kutu`, 7. adımdaki üç öğeyi ekleyin. Listeden
   seçmeyin, içine `Batı` yazın.
9. **Tarih.** `Tarih: ` yazın, bir tarih seçici ekleyin, başlığı `Tarih`.
   Özellikler'de dili Türkçe, biçimi `15 Aralık 2026` gibi görünen biçim seçin
   (`d MMMM yyyy`). Takvimden 15 Aralık 2026 gününü seçin.
10. **Resim.** `Resim: ` yazın, bir resim denetimi ekleyin, başlığı `Resim`,
    içine kişisel olmayan küçük bir PNG koyun.
11. **Kilitli ve boş bırakılan.** `Kilitli: ` yazın, bir düz metin denetimi
    ekleyin, başlığı `Kilitli`, içine `Değişmez` yazın, sonra Özellikler'de iki
    kilit kutusunu da işaretleyin: "İçerik denetimi silinemez" (Content control
    cannot be deleted) ve "İçerik düzenlenemez" (Contents cannot be edited).
    Yeni paragrafta `İstem: ` yazın, bir düz metin denetimi ekleyin, başlığı
    `İstem`, içine hiçbir şey yazmayın: Word'ün kendi istem metni görünsün.
12. **Etiketli.** `Etiketli: ` yazın, bir düz metin denetimi ekleyin, başlığı
    `Etiketli`, "Etiket" (Tag) kutusuna `{{firma.unvan}}`, içine `Firma adı`
    yazın.
13. **Blok.** İki paragraf yazın: `Blok birinci paragraf.` ve `Blok ikinci
    paragraf.` İkisini birlikte, ikincinin paragraf işareti de içinde olacak
    biçimde seçin ve bir zengin metin denetimi ekleyin; başlığı `Blok`.
14. **Belge özelliğine bağlı denetim.** `Belge başlığı: ` yazın. Ekle > Hızlı
    Bölümler > Belge Özelliği > Başlık (Insert > Quick Parts > Document Property
    > Title) varsa ekleyin ve içine `Referans başlığı` yazın. Mac'te bu menü
    yoksa: `Belge başlığı: ` satırını silin, Ekle > Kapak Sayfası (Insert >
    Cover Page) ile bir kapak ekleyin, başlık alanına `Referans başlığı` yazın,
    yazar ve şirket alanlarını silin. Hangisini yaptığınızı not edin.
15. **Tablo.** Üç satır, iki sütunluk bir tablo ekleyin.
    - 1. satır: ilk hücreye `Hücre içinde`, ikinci hücreye önce `Önce ` yazın,
      ardından bir düz metin denetimi ekleyin; başlığı `Hücre içi`, metni `bir`.
    - 2. satır: ilk hücreye `Bütün hücre`, ikinci hücreye `iki` yazın. İkinci
      hücreyi bütünüyle seçin (hücrenin sol iç kenarına tıklayarak) ve bir düz
      metin denetimi ekleyin; başlığı `Bütün hücre`.
    - 3. satır: hücrelere `Satır` ve `üç` yazın. Yinelenen bölüm denetimi varsa
      bütün satırı seçip ekleyin; başlığı `Yinelenen satır`. Yoksa satırı böyle
      bırakın ve not edin.
16. Tablodan sonraki paragrafa `Son.` yazın. Belge tabloyla bitmemeli.
17. **Üst bilgi.** Üst kenar boşluğuna çift tıklayın, `Üst bilgi: ` yazın, bir
    düz metin denetimi ekleyin; başlığı `Üst bilgi`, metni `Üst metin`. Üst
    bilgiyi kapatın.
18. Kaydedin ve Word'ü kapatın.

### Gördüklerinizi yazın

Dosyayı masaüstünden yeniden açın, hiçbir şeyi değiştirmeden şunları yazın:

- Word sürümü, dosyanın yapıldığı yol (Mac, Windows ya da web) ve 1. adımdaki
  denetim listesi;
- belgedeki sırayla her denetim için: başlığı, türü ve görünen metni (`İstem`
  için Word'ün istem metni; kutular için işaretli ya da boş);
- `Açılır liste` açılınca görünen öğeler, ilk öğe de içinde;
- `Kilitli` denetimine yazmayı deneyince ne olduğu;
- atlanan adımlar.

Belgeyi kaydetmeden kapatın.

### Dosyayı yerine koyun

1. Masaüstündeki `content_controls_reference.docx` dosyasını
   `test/fixtures/owner/docx/` klasörüne kopyalayın.
2. Commit yapmayın. Kopyaladığınızı ve yukarıdaki notları oturuma yazın.

The text draft (`tool/draft_expected_docx.dart`), its confirmation by the owner,
the manifest entry and the commit follow then, with the owner's approval.

### What it settles

- the `w:sdtPr` Word writes for each kind and the order of its children;
- a checkbox's glyph run (its fonts and `w:hint`), for both states;
- the placeholder style's id in a Turkish Word, and `w:placeholder`;
- whether a list keeps `w:lastValue`, and what its first item is;
- the form of a date's `w:fullDate`, `w:dateFormat` and `w:lid`;
- whether a plain text control writes `w:text/@w:multiLine`;
- how a bound control names its store;
- whether a control over a whole cell stands around the cell (`w:tc`) or inside
  it, which decides how often an ordinary user meets the controls D7 leaves
  opaque (decision 0030, point 5).

### Results

2026-12-16: the owner compared the 14 lines of
`content_controls_reference.expected.txt` with `content_controls_reference.docx`
open in Word and answered "aynı" (the same), which approves committing the file,
its expected text and its manifest entry. `confirmedBy` is set.

This covers the body text in those lines only, not the header.

What happens when one types into a control with the lock of `Kilitli` was
checked on `d7_controls.docx`: Word refuses it ("D7", step 11).

## D7 P2

The two files D7's P2 wrote with the model: `d7_p2_new.docx`, a new document
with content controls of the kinds P2 creates, and `d7_p2_edited.docx`,
`content_controls_reference.docx` with its body's controls edited and locked
and new ones added. The owner opened them and clicked and typed in them; the
owner's screenshots were compared with each file's `word/document.xml` by
Claude.

### Results

2026-12-16, Word for Mac (its version not read again that day; the reference
file was made with 16.115.2), by the owner:

`d7_p2_new.docx`:

- it opened with no repair prompt; the text, the two check boxes, the list
  values, the date, the blocks, the empty block control, the table and the
  header match the file;
- clicking each check box toggled it;
- the drop-down showing `Güney` opened and `Kuzey` could be chosen;
- the empty drop-down could be reached and `Güney` chosen;
- the date picker opened, and choosing 20 December gave `20 Aralık 2026`.

`d7_p2_edited.docx`:

- it opened with no repair prompt; the whole document, its picture and its
  header included, matches the file;
- the former prompt of `İstem` shows its new value as normal text, not greyed;
- typing `x` inside the value of `Düz metin`, whose lock is `contentLocked`,
  was refused.

A date picture's slash: in a new blank document the field
`DATE \@ "dd/MM/yyyy"` showed `16/12/2026`, so Word kept the slash. This is a
`DATE` field, not a content control's `w:dateFormat` and not a `MERGEFIELD`.

Not checked then, and answered by "D7" below, on its files (2026-12-16):

- typing a value of one's own into the combo box: Word takes it (step 10);
- typing into a control locked as the reference file's `Kilitli` is (`Değişmez`,
  lock `sdtContentLocked`): Word refuses it, in `d7_controls.docx` (step 11);
- a check box in a symbol font: Word shows both marks and toggles it (steps 14
  to 16);
- saving from Word: not these two files, but `d7_template_filled.docx` and
  `d7_controls.docx`, which were saved and reopened (steps 7, 8, 12 and 13).

## D7

D7's proof set (decision [`0030`](decisions/0030-docx-content-controls.md)):
content controls read, made, edited and filled. Write the files with:

```bash
dart run tool/write_d7_check.dart build/d7
dotnet run --project tool/ooxml_validate -- build/d7
dotnet run --project tool/ooxml_validate -- build/d7/reference
dotnet run --project tool/ooxml_validate -- build/d7/owner
```

`tool/write_d7_check.dart` writes the four `d7_*` fixtures, `d7_symbol.docx`
(a check box whose marks are Wingdings characters) and `d7_symbol_edited.docx`
(the model checked it), `reference/`, the owner's
`content_controls_reference.docx` saved unchanged and with every control but
the picture set, and `owner/`, every other owner Word file with a check box and
a text control added at its end.

The steps leave out what "D7 P2" records as passed: toggling a check box in
Word's own font, choosing from a list and from the date picker, and typing in a
`contentLocked` control. None needs the Developer tab, which has no content
control in Word for Mac. The owner did the steps on 2026-12-16 ("Results"
below), all but the table's last row in step 9.

### Adımlar: `build/d7`

Her adımda tek iş var. Beklenen sonuç `→` işaretinden sonra yazar. Farklı bir
şey görürseniz durun ve ne gördüğünüzü yazın. Hiçbir dosya açılırken onarım
(repair) sorusu çıkmamalı.

**Doldurulmuş form**

1. `d7_template_filled.docx` dosyasını açın. → Onarım sorusu yok. `Müşteri:`
   satırında `Ayşe Yılmaz` yazar.
2. `Birleştirme alanı:` satırına bakın. → `14/11/2026` yazar, gün, ay ve yıl
   arasında eğik çizgi vardır.
3. `Ayşe Yılmaz` metninin ortasına bir kez tıklayın. → İmleç tıkladığınız yerde
   durur, metnin tümü seçilmez. Çerçevede `Müşteri` başlığı görünür.
4. Tabloda `Teslimat` satırındaki boş onay kutusuna tıklayın. → Yalnızca o kutu
   işaretlenir, `Keşif` satırı değişmez.
5. `İndirim:` yazısının hemen sağına tıklayın. → Boş denetimin çerçevesi ve
   `İndirim` başlığı görünür. Görünmezse durun ve yazın.
6. `x` yazın. → `x`, çerçevenin içinde görünür.
7. Dosya > Farklı Kaydet ile masaüstüne `form_kopya.docx` adıyla kaydedip
   kapatın. → Uyarı çıkmaz.
8. `form_kopya.docx` dosyasını açın. → Onarım sorusu yok. 4 ve 6. adımdaki
   değişiklikler yerindedir.

**Her türden denetim**

9. `d7_controls.docx` dosyasını açın. → Onarım sorusu yok. Tablonun son satırında
   `Satır`, `üç`, `dört` yazar.
10. `Birleşik kutu:` satırında `Batı` metnini silip `Ankara` yazın. → Word
    listede olmayan bu metni kabul eder.
11. `Kilitli:` satırında `Değişmez` metninin içine `x` yazmayı deneyin. → Word
    izin vermez, metin değişmez.
12. Masaüstüne `denetim_kopya.docx` adıyla kaydedip kapatın. → Uyarı çıkmaz.
13. `denetim_kopya.docx` dosyasını açın. → Onarım sorusu yok. `Ankara` yerindedir.

**Simge yazı tipiyle onay kutusu**

14. `d7_symbol.docx` dosyasını açın, `Simgeli kutu:` yanındaki boş kareye bir kez
    tıklayın. → Karenin içinde onay işareti (tik) görünür.
15. `d7_symbol_edited.docx` dosyasını açın. → 14. adımın sonundaki gibi, içinde
    tik olan bir kare görünür; `þ` gibi bir harf görünmez.
16. O kareye bir kez tıklayın. → Kare boşalır.

**Belge başlığına bağlı denetim**

17. `reference` klasöründeki `content_controls_reference_edited.docx` dosyasını
    açın. → Onarım sorusu yok. `Belge başlığı:` satırında `Yeni başlık` yazar,
    eski `Referans başlığı` geri gelmez.

**Boşaltılan denetim**

18. Aynı dosyada `Düz metin` başlıklı denetimin içindeki metnin tümünü seçip
    silin, sonra denetimin dışında bir yere tıklayın. → Denetim, siz dışına
    tıklayana kadar boş durur; sonra yerine Word'ün istem metni gelir ("Metin
    girmek için tıklayın" gibi).

**Kalan dosyalar**

19. Şu üç dosyayı sırayla açıp kapatın: `d7_built.docx`, `d7_template.docx` ve
    `reference` klasöründeki `content_controls_reference.docx`. → Hiçbirinde
    onarım sorusu yok.
20. `owner` klasöründeki sekiz dosyayı sırayla açıp sonuna bakın. → Hiçbirinde
    onarım sorusu yok. Her birinin sonunda `Eklenen:`, işaretli bir kutu ve
    `Eklenen denetim` yazar.

### Results

By the owner, 2026-12-16, step by step, on the files
`tool/write_d7_check.dart` wrote at commit `3d077f2`. Every row is ok. The Word
version was not read again that day (the reference file was made with 16.115.2).
Claude compared two of the owner's screenshots with the filled form and read the
two files the owner saved in Word.

| Date | Word | File | Result | Notes |
|---|---|---|---|---|
| 2026-12-16 | Word for Mac | `build/d7/d7_template_filled.docx` (1 to 6) | ok | No repair prompt; the screenshots match the file, `14/11/2026` in the merge field included. A click in `Ayşe Yılmaz` did not select the value; the box of `Teslimat` toggled alone; the empty control `İndirim` was found and took `x`. |
| 2026-12-16 | Word for Mac | Saved in Word: `form_kopya.docx` (7, 8) | ok | Reopened. The saved file holds `x`, the checked box and the bare tag names, and the missing `{{yok}}` still has its tag. |
| 2026-12-16 | Word for Mac | `build/d7/d7_controls.docx` (9 to 11) | ok | The combo box took `Ankara`; the locked `Değişmez` refused `x`. The owner was not asked about the table's last row (step 9). |
| 2026-12-16 | Word for Mac | Saved in Word: `denetim_kopya.docx` (12, 13) | ok | Reopened. The saved file holds `Ankara` and keeps all 22 controls. |
| 2026-12-16 | Word for Mac | `build/d7/d7_symbol.docx` (14) | ok | The tick shows after the click. |
| 2026-12-16 | Word for Mac | `build/d7/d7_symbol_edited.docx` (15, 16) | ok | The tick the model set shows, and the box empties on a click. |
| 2026-12-16 | Word for Mac | `build/d7/reference/content_controls_reference_edited.docx` (17, 18) | ok | `Yeni başlık` stays. After its text was deleted, `Düz metin` stood empty until the owner clicked outside it; then Word showed its prompt. Step 18 names that click since. |
| 2026-12-16 | Word for Mac | `build/d7/d7_built.docx`, `d7_template.docx`, `reference/content_controls_reference.docx` (19) | ok | No repair prompt. |
| 2026-12-16 | Word for Mac | `build/d7/owner/*.docx` (eight) (20) | ok | No repair prompt; `Eklenen:` with the checked box and `Eklenen denetim` at the end of each. |

## Results

One row per file or check. `Result` is `ok`, `sorun` (a problem) or `not
checked`; `Notes` says what was seen, and a repair prompt names the part from
its recovery log.

| Date | Word | File | Result | Notes |
|---|---|---|---|---|
| 2026-11-06 | Word for Mac 16.114.4 | `build/fixtures/d1_blank.docx` | ok |  |
| 2026-11-06 | Word for Mac 16.114.4 | `build/fixtures/d1_paragraphs.docx` | ok |  |
| 2026-11-06 | Word for Mac 16.114.4 | `build/fixtures/d1_text_rules.docx` | ok |  |
| 2026-11-06 | Word for Mac 16.114.4 | `build/fixtures/d1_unicode.docx` | ok |  |
| 2026-11-06 | Word for Mac 16.114.4 | `build/fixtures/d1_large.docx` | ok |  |
| 2026-11-06 | Word for Mac 16.114.4 | `build/fixtures/d2_run_formatting.docx` | ok |  |
| 2026-11-06 | Word for Mac 16.114.4 | `build/fixtures/d2_paragraph_formatting.docx` | ok |  |
| 2026-11-06 | Word for Mac 16.114.4 | `build/fixtures/d2_styles.docx` | ok |  |
| 2026-11-06 | Word for Mac 16.114.4 | `build/fixtures/d2_lists.docx` | ok |  |
| 2026-11-06 | Word for Mac 16.114.4 | `build/model-docx/d1_*.docx`, `d2_*.docx` | ok | Not opened: all nine are byte for byte the fixtures above. |
| 2026-11-06 | Word for Mac 16.114.4 | `build/model-docx-owner/blank.docx` | ok | Compared with the original. |
| 2026-11-06 | Word for Mac 16.114.4 | `build/model-docx-owner/features.docx` | ok | Compared with the original. |
| 2026-11-06 | Word for Mac 16.114.4 | `build/model-docx-owner/long.docx` | ok | Compared with the original. |
| 2026-11-06 | Word for Mac 16.114.4 | `build/model-docx-owner/builtins.docx` | ok | Compared with the original. |
| 2026-11-06 | Word for Mac 16.114.4 | `build/edited-docx-owner/blank.docx` | ok |  |
| 2026-11-06 | Word for Mac 16.114.4 | `build/edited-docx-owner/features.docx` | ok |  |
| 2026-11-06 | Word for Mac 16.114.4 | `build/edited-docx-owner/long.docx` | ok |  |
| 2026-11-06 | Word for Mac 16.114.4 | `build/edited-docx-owner/builtins.docx` | ok |  |
| 2026-11-06 | Word for Mac 16.114.4 | Save in Word | ok | `d1_blank`, `d1_text_rules`, `d2_lists`, `d2_styles`, round-tripped and edited `features.docx`. |
| 2026-11-06 | Word for Mac 16.114.4 | Expected texts | ok | `features`, `builtins` and `long` compared with Word; `blank` has one empty paragraph. `confirmedBy` set. |
| 2026-11-06 | Word for Mac 16.114.4 | `build/fixtures/d1_blank.docx` | ok | Own parts (decision 0011): Aptos at 12 pt, gallery as before. |
| 2026-11-06 | Word for Mac 16.114.4 | `build/fixtures/d2_run_formatting.docx` | ok | Own parts (decision 0011). |
| 2026-11-06 | Word for Mac 16.114.4 | `build/fixtures/d2_styles.docx` | ok | Own parts (decision 0011). |
| 2026-11-06 | Word for Mac 16.114.4 | `build/fixtures/d2_lists.docx` | ok | Own parts (decision 0011). |
| 2026-11-06 | Word for Mac 16.114.4 | `build/edited-docx-owner/blank.docx` | ok | Own parts (decision 0011). |
| 2026-11-06 | Word for Mac 16.114.4 | `build/edited-docx-owner/features.docx` | ok | Own parts (decision 0011). |
| 2026-11-06 | Word for Mac 16.114.4 | Save in Word | ok | Own parts (decision 0011): `d1_blank` saved, closed and reopened. |
| 2026-11-07 | Word for Mac 16.114.4 | `build/fixtures/d1_blank.docx` | ok | Reopened after the `w14` fix: new root declares the real namespace. |
| 2026-11-07 | Word for Mac 16.114.4 | `build/fixtures/d3_basic.docx` | ok |  |
| 2026-11-07 | Word for Mac 16.114.4 | `build/fixtures/d3_header_row.docx` | ok |  |
| 2026-11-07 | Word for Mac 16.114.4 | `build/fixtures/d3_merges.docx` | ok |  |
| 2026-11-07 | Word for Mac 16.114.4 | `build/fixtures/d3_formatting.docx` | ok |  |
| 2026-11-07 | Word for Mac 16.114.4 | `build/fixtures/d3_nested.docx` | ok |  |
| 2026-11-07 | Word for Mac 16.114.4 | `build/model-docx/d3_*.docx` | ok | Compared with the fixtures. |
| 2026-11-07 | Word for Mac 16.114.4 | `build/model-docx-owner/blank.docx` | ok | Compared with the original. |
| 2026-11-07 | Word for Mac 16.114.4 | `build/model-docx-owner/features.docx` | ok | Compared with the original. |
| 2026-11-07 | Word for Mac 16.114.4 | `build/model-docx-owner/long.docx` | ok | Compared with the original. |
| 2026-11-07 | Word for Mac 16.114.4 | `build/model-docx-owner/builtins.docx` | ok | Compared with the original. |
| 2026-11-07 | Word for Mac 16.114.4 | `build/edited-docx-owner/blank.docx` | ok |  |
| 2026-11-07 | Word for Mac 16.114.4 | `build/edited-docx-owner/features.docx` | ok |  |
| 2026-11-07 | Word for Mac 16.114.4 | `build/edited-docx-owner/long.docx` | ok |  |
| 2026-11-07 | Word for Mac 16.114.4 | `build/edited-docx-owner/builtins.docx` | ok |  |
| 2026-11-07 | Word for Mac 16.114.4 | `build/table-last/d3_table_last.docx` | ok | Saved in Word, closed and reopened. |
| 2026-11-07 | Word for Mac 16.114.4 | Save in Word | ok | D3: `d3_basic`, `d3_merges`, `d3_nested`, `d3_header_row` and one edited owner file. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d4/fixtures/d4_sections.docx` | ok | Four sections, sizes, margins, columns, numbering as listed; the Letter table 10 twips short of the text width. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d4/fixtures/d4_headers.docx` | ok | Stories on pages 1 to 5 as the table says; links as listed. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d4/fixtures/d4_fields.docx` | ok | Six fields; DATE and TIME empty in the file, filled by Word at open; a page break gives Page 1 of 2 and Page 2 of 2. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d4/table-last/d4_break_last.docx` | ok | No repair prompt; Word adds an empty paragraph to the last section. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d4/model/d4_*.docx` | ok | Not opened: byte for byte the fixtures above. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d4/model-owner/blank.docx` | ok | Compared with the original, headers and footers included. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d4/model-owner/features.docx` | ok | Compared with the original, headers and footers included. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d4/model-owner/long.docx` | ok | Compared with the original, headers and footers included. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d4/model-owner/builtins.docx` | ok | Compared with the original, headers and footers included. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d4/edited-owner/blank.docx` | ok | Footer page numbers, last section landscape A4 with the table, heading and list. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d4/edited-owner/features.docx` | ok | Footer page numbers, last section landscape A4 with the table, heading and list. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d4/edited-owner/long.docx` | ok | Footer page numbers, last section landscape A4 with the table, heading and list. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d4/edited-owner/builtins.docx` | ok | Footer page numbers, last section landscape A4 with the table, heading and list. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | Save in Word | ok | D4: `d4_sections`, `d4_headers`, `d4_fields`, `d4_break_last` and an edited owner file. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d5/fixtures/d5_pictures.docx` | ok | Body, cell and header pictures at 3 × 1.5, 144 × 240 and 3 × 1.5 pt with their names and alt text; repeating header row; the logo header on every page. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d5/fixtures/d5_links.docx` | ok | Bookmark `Overview` over the heading; external link with its ScreenTip, internal link to the bookmark and the footer link, all in the Hyperlink style; links followed. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d5/fixtures/d5_properties.docx` | ok | Every core property, company, revision 3 and both times as listed. Word shows its own application name and no content status; the file holds `jet_office` and `Final`. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d5/model/d5_*.docx` | ok | All three opened: as the fixtures. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d5/model-owner/blank.docx` | ok | As the original, properties included. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d5/model-owner/features.docx` | ok | As the original, its comment and properties included. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d5/model-owner/long.docx` | ok | As the original; the 13 table of contents links each reach a `_Toc` bookmark. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d5/model-owner/builtins.docx` | ok | As the original; its external link to `https://example.com/`. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d5/edited-owner/blank.docx` | ok | Picture, external link, internal link to `Model_edit`, title `Edited by the model`; Word's Hyperlink style added (Word shows it under its Turkish id `Kpr`). Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d5/edited-owner/features.docx` | ok | Picture, external link, internal link to `Model_edit`, title `Edited by the model`; Word's Hyperlink style added (Word shows it under its Turkish id `Kpr`). Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d5/edited-owner/long.docx` | ok | Picture, external link, internal link to `Model_edit`, title `Edited by the model`; links in the file's own `Kpr` style. Values read by Claude in Word as well. |
| 2026-11-08 | Word for Mac 16.114.4 | `build/d5/edited-owner/builtins.docx` | ok | Picture, external link, internal link to `Model_edit`, title `Edited by the model`; links in the file's own `Kpr` style. |
| 2026-11-08 | Word for Mac 16.114.4 | Save in Word | ok | D5: no repair prompt in any file, nor on reopening one changed and saved in Word. |
| 2026-11-08 | Word for Mac | `build/d6/fixtures/d6_list.docx` | ok | D6. Owner: "Hepsi sorunsuz" (all fine). |
| 2026-11-08 | Word for Mac | `build/d6/fixtures/d6_list_landscape.docx` | ok | D6. Owner: "Hepsi sorunsuz" (all fine). |
| 2026-11-08 | Word for Mac | `build/d6/model/d6_*.docx` | ok | D6. Owner: "Hepsi sorunsuz" (all fine). |
| 2026-11-08 | Word for Mac | `build/d6/model-owner/*.docx` | ok | D6. Owner: "Hepsi sorunsuz" (all fine). |
| 2026-11-08 | Word for Mac | `build/d6/edited-owner/*.docx` | ok | D6. Owner: "Hepsi sorunsuz" (all fine). |
| 2026-11-08 | Word for Mac | `build/d6/list-into-owner/*.docx` | ok | D6. Owner: "Hepsi sorunsuz" (all fine). |
| 2026-11-08 | Word for Mac | `build/d6/benchmark/large.docx` | ok | D6. Owner: "Hepsi sorunsuz" (all fine). |
| 2026-11-08 | Word for Mac | Save in Word | ok | D6. Owner: "Hepsi sorunsuz" (all fine). |

## Final checklist

One line per milestone: what the owner opened in Word for Mac, where the
result is recorded (the rows of "Results" above name each file) and whether
it is done. A milestone is done only when every file shows no repair prompt
and the text the section lists (decision
[`0010`](decisions/0010-phase-4-docx-document-model.md)).

| Milestone | What was opened | Recorded under "Results" | Result |
|---|---|---|---|
| D1 | the five `d1_*` fixtures, the round trips and edits of the owner's four files, save in Word, the expected texts | rows of 2026-11-06 (`d1_*`, `model-docx-owner`, `edited-docx-owner`, Save in Word, Expected texts) | ok |
| Own parts (decision 0011) | `d1_blank`, `d2_*` and the edited `blank` and `features` again, with the new document's own parts | rows of 2026-11-06 marked "Own parts", and 2026-11-07 (`d1_blank` after the `w14` fix) | ok |
| D2 | the four `d2_*` fixtures, their round trip, the edited owner files, save in Word | rows of 2026-11-06 (`d2_*`, `model-docx`, Save in Word) | ok |
| D3 | the five `d3_*` fixtures, their round trips, the edited owner files, `d3_table_last`, save in Word | rows of 2026-11-07 | ok |
| D4 | `d4_sections`, `d4_headers`, `d4_fields`, `d4_break_last`, the round trips and edited owner files, save in Word | rows of 2026-11-08 under `build/d4/` | ok |
| D5 | `d5_pictures`, `d5_links`, `d5_properties`, the round trips and edited owner files, save in Word | rows of 2026-11-08 under `build/d5/` | ok |
| D6 | `d6_list`, `d6_list_landscape`, their round trips, the round trips and edited owner files, the list written into the owner files, the benchmark's `large.docx`, save in Word | rows of 2026-11-08 under `build/d6/` | ok |

## Messages

`docs/warning-messages.md` lists every warning message in English, German and
Turkish, built for one sample warning and generated by
`tool/warning_messages.dart`. The table below is its DOCX section, the
messages of `DocxWarningCode` (see that file for the sample warning each row
is built for), with a column for each reader's verdict. The Turkish reader is
the owner; the German reader is a native speaker the owner names. Read the
column of your language only: write `ok`, or the correction you want, in your
verdict column, and fill the reviewers in the table after it. The XLSX
messages are checked in
[`excel-checks.md`](excel-checks.md), "Native-speaker check". After a message
changes, regenerate `docs/warning-messages.md` and copy its DOCX rows here;
the verdicts of a changed row are void.

| Code | en | de | tr | Verdict tr (owner) | Verdict de (reader) |
|---|---|---|---|---|---|
| `docx: invalidCharactersRemoved` | 2 characters that XML does not allow were removed from text in /word/document.xml (body/p[0], body/p[1]). | 2 Zeichen, die XML nicht erlaubt, wurden aus dem Text in /word/document.xml entfernt (body/p[0], body/p[1]). | /word/document.xml içindeki metinden XML'in izin vermediği 2 karakter çıkarıldı (body/p[0], body/p[1]). |  |  |
| `docx: invalidCharactersRemoved` (one) | 1 character that XML does not allow was removed from text in /word/document.xml (body/p[0]). | 1 Zeichen, das XML nicht erlaubt, wurde aus dem Text in /word/document.xml entfernt (body/p[0]). | /word/document.xml içindeki metinden XML'in izin vermediği 1 karakter çıkarıldı (body/p[0]). |  |  |
| `docx: contentTypeMissing` | /word/document.xml had no content type; it was read as application/xml. | Für /word/document.xml fehlte der Inhaltstyp; der Teil wurde als application/xml gelesen. | /word/document.xml için içerik türü yoktu; application/xml olarak okundu. |  |  |
| `docx: mainPartContentTypeUnexpected` | The main document /word/document.xml has the content type text/plain, which is not a Word document type; it was read as one. | Das Hauptdokument /word/document.xml hat den Inhaltstyp text/plain, der kein Word-Dokumenttyp ist; es wurde als Word-Dokument gelesen. | Ana belge /word/document.xml, Word belge türü olmayan text/plain içerik türüne sahip; Word belgesi olarak okundu. |  |  |
| `docx: numberingNotFound` | 2 paragraphs in /word/document.xml (body/p[0], body/p[1]) belong to the list 7, which the document does not define; Word shows them without a number. | 2 Absätze in /word/document.xml (body/p[0], body/p[1]) gehören zur Liste 7, die das Dokument nicht definiert; Word zeigt sie ohne Nummer. | /word/document.xml (body/p[0], body/p[1]) içindeki 2 paragraf, belgenin tanımlamadığı 7 listesine ait; Word bunları numarasız gösterir. |  |  |
| `docx: numberingNotFound` (one) | 1 paragraph in /word/document.xml (body/p[0]) belongs to the list 7, which the document does not define; Word shows it without a number. | 1 Absatz in /word/document.xml (body/p[0]) gehört zur Liste 7, die das Dokument nicht definiert; Word zeigt ihn ohne Nummer. | /word/document.xml (body/p[0]) içindeki 1 paragraf, belgenin tanımlamadığı 7 listesine ait; Word onu numarasız gösterir. |  |  |
| `docx: styleNotFound` | 2 references in /word/document.xml (body/p[0], body/p[1]) name the style Foo, which the document does not define; Word shows them in the default style. | 2 Verweise in /word/document.xml (body/p[0], body/p[1]) nennen die Formatvorlage Foo, die das Dokument nicht definiert; Word zeigt sie in der Standardformatvorlage. | /word/document.xml (body/p[0], body/p[1]) içindeki 2 başvuru, belgenin tanımlamadığı Foo stilini adlandırıyor; Word bunları varsayılan stilde gösterir. |  |  |
| `docx: styleNotFound` (one) | 1 reference in /word/document.xml (body/p[0]) names the style Foo, which the document does not define; Word shows it in the default style. | 1 Verweis in /word/document.xml (body/p[0]) nennt die Formatvorlage Foo, die das Dokument nicht definiert; Word zeigt ihn in der Standardformatvorlage. | /word/document.xml (body/p[0]) içindeki 1 başvuru, belgenin tanımlamadığı Foo stilini adlandırıyor; Word onu varsayılan stilde gösterir. |  |  |
| `docx: propertyValueInvalid` | Document property cp:revision in /docProps/core.xml could not be read; it was kept as it is. | Die Dokumenteigenschaft cp:revision in /docProps/core.xml konnte nicht gelesen werden; sie wurde unverändert beibehalten. | /docProps/core.xml içindeki cp:revision belge özelliği okunamadı; olduğu gibi korundu. |  |  |
| `docx: bookmarkNameRepaired` | 2 bookmark names in /word/document.xml did not follow Word's rules and were repaired: 2 Totals!. | 2 Textmarkennamen in /word/document.xml entsprachen nicht den Regeln von Word und wurden korrigiert: 2 Totals!. | /word/document.xml içindeki 2 yer işareti adı Word kurallarına uymuyordu ve düzeltildi: 2 Totals!. |  |  |
| `docx: bookmarkNameRepaired` (one) | A bookmark name in /word/document.xml did not follow Word's rules and was repaired: 2 Totals!. | Ein Textmarkenname in /word/document.xml entsprach nicht den Regeln von Word und wurde korrigiert: 2 Totals!. | /word/document.xml içindeki bir yer işareti adı Word kurallarına uymuyordu ve düzeltildi: 2 Totals!. |  |  |
| `docx: templateValueMissing` | The data had no value for {{musteri.unvan}} in /word/document.xml (body/p[0]). | Die Daten enthielten keinen Wert für {{musteri.unvan}} in /word/document.xml (body/p[0]). | /word/document.xml (body/p[0]) içindeki {{musteri.unvan}} için veride değer yoktu. |  |  |
| `docx: templateTagMalformed` | {{musteri.unvan}} in /word/document.xml (body/p[0]) is not a valid tag; it was left as text. | {{musteri.unvan}} in /word/document.xml (body/p[0]) ist kein gültiges Tag; es blieb als Text stehen. | /word/document.xml (body/p[0]) içindeki {{musteri.unvan}} geçerli bir etiket değil; metin olarak bırakıldı. |  |  |
| `docx: templateSectionMalformed` | A section tag in /word/document.xml (body/p[0]) was left as written: it does not pair, nest or stand where a section can ({{musteri.unvan}}). | Ein Abschnitts-Tag in /word/document.xml (body/p[0]) blieb unverändert: Es bildet kein Paar, ist falsch verschachtelt oder steht an einer Stelle, an der kein Abschnitt stehen kann ({{musteri.unvan}}). | /word/document.xml (body/p[0]) içindeki bir bölüm etiketi olduğu gibi bırakıldı: eşi yok, yanlış iç içe geçmiş ya da bölüm olamayacak bir yerde ({{musteri.unvan}}). |  |  |
| `docx: templateValueNotText` | The value for {{musteri.unvan}} in /word/document.xml (body/p[0]) is a list or a map, or a picture given to a merge field, not text; the tag or the field was left as written. | Der Wert für {{musteri.unvan}} in /word/document.xml (body/p[0]) ist eine Liste oder eine Zuordnung oder ein Bild für ein Seriendruckfeld, kein Text; das Tag oder das Feld blieb unverändert. | /word/document.xml (body/p[0]) içindeki {{musteri.unvan}} için değer metin değil; bir liste, bir eşleme veya bir birleştirme alanına verilmiş bir resim; etiket ya da alan olduğu gibi bırakıldı. | ok (2026-12-10, after "harita" → "eşleme") |  |
| `docx: templateValueNotPicture` | The value for {{musteri.unvan}} in /word/document.xml (body/p[0]) is not a usable picture (not a picture, not a PNG or a JPEG, or of a size that cannot be read or is too large); the placeholder picture or the tag was kept. | Der Wert für {{musteri.unvan}} in /word/document.xml (body/p[0]) ist kein verwendbares Bild (kein Bild, kein PNG oder JPEG oder mit einer Größe, die nicht lesbar oder zu groß ist); das Platzhalterbild oder das Tag blieb erhalten. | /word/document.xml (body/p[0]) içindeki {{musteri.unvan}} için değer kullanılabilir bir resim değil (resim değil, PNG veya JPEG değil ya da boyutu okunamıyor veya çok büyük); yer tutucu resim veya etiket korundu. | ok (2026-12-10) |  |
| `docx: templateFormatWarning` | The format code of {{musteri.unvan}} in /word/document.xml (body/p[0]) raised a warning from the number format engine. | Der Formatcode von {{musteri.unvan}} in /word/document.xml (body/p[0]) löste eine Warnung der Zahlenformat-Engine aus. | /word/document.xml (body/p[0]) içindeki {{musteri.unvan}} biçim kodu, sayı biçimi motorundan bir uyarı verdi. |  |  |
| `docx: templateSwitchUnsupported` | A switch of {{musteri.unvan}} in /word/document.xml (body/p[0]) is not supported and was not applied. | Ein Schalter von {{musteri.unvan}} in /word/document.xml (body/p[0]) wird nicht unterstützt und wurde nicht angewendet. | /word/document.xml (body/p[0]) içindeki {{musteri.unvan}} alanının bir anahtarı desteklenmiyor ve uygulanmadı. |  |  |
| `docx: templateFieldNotTyped` | The merge field {{musteri.unvan}} in /word/document.xml (body/p[0]) could not be filled where it stands (it is not kept as a field, or it is inside another field) and was left as it is. | Das Seriendruckfeld {{musteri.unvan}} in /word/document.xml (body/p[0]) kann an seiner Stelle nicht gefüllt werden (es liegt nicht als Feld vor oder steht in einem anderen Feld) und blieb unverändert. | /word/document.xml (body/p[0]) içindeki {{musteri.unvan}} birleştirme alanı bulunduğu yerde doldurulamadı (alan olarak tutulmuyor ya da başka bir alanın içinde) ve olduğu gibi bırakıldı. |  |  |
| `docx: templateTagInRevision` | {{musteri.unvan}} in /word/document.xml (body/p[0]) lies inside a tracked change; it was left as written. | {{musteri.unvan}} in /word/document.xml (body/p[0]) liegt in einer Änderungsnachverfolgung; es blieb unverändert. | /word/document.xml (body/p[0]) içindeki {{musteri.unvan}} izlenen bir değişikliğin içinde; olduğu gibi bırakıldı. |  |  |
| `docx: templateTagInContentControl` | {{musteri.unvan}} in /word/document.xml (body/p[0]) lies inside a content control; it was left as written. | {{musteri.unvan}} in /word/document.xml (body/p[0]) liegt in einem Inhaltssteuerelement; es blieb unverändert. | /word/document.xml (body/p[0]) içindeki {{musteri.unvan}} bir içerik denetiminin içinde; olduğu gibi bırakıldı. |  |  |
| `docx: templateTagNotTyped` | {{musteri.unvan}} in /word/document.xml (body/p[0]) lies where the model keeps content opaque; it was left as written. | {{musteri.unvan}} in /word/document.xml (body/p[0]) liegt in einem Bereich, den das Modell nicht auswertet; es blieb unverändert. | /word/document.xml (body/p[0]) içindeki {{musteri.unvan}}, modelin içeriği opak tuttuğu bir yerde; olduğu gibi bırakıldı. |  |  |
| `docx: templateRepeatDroppedAnnotation` | A comment, note reference or bookmark in the section {{musteri.unvan}} of /word/document.xml (body/p[0]) was kept in the first copy only. | Ein Kommentar, Notizverweis oder eine Textmarke im Abschnitt {{musteri.unvan}} von /word/document.xml (body/p[0]) blieb nur in der ersten Kopie erhalten. | /word/document.xml (body/p[0]) içindeki {{musteri.unvan}} bölümündeki bir açıklama, not başvurusu veya yer işareti yalnızca ilk kopyada korundu. |  |  |
| `docx: templateRemovalDroppedAnnotation` | Half of a comment, note reference or bookmark was removed with the section {{musteri.unvan}} in /word/document.xml (body/p[0]). | Die Hälfte eines Kommentars, Notizverweises oder einer Textmarke wurde mit dem Abschnitt {{musteri.unvan}} in /word/document.xml (body/p[0]) entfernt. | /word/document.xml (body/p[0]) içindeki {{musteri.unvan}} bölümüyle birlikte bir açıklamanın, not başvurusunun veya yer işaretinin yarısı kaldırıldı. |  |  |
| `docx: templateLimitExceeded` | A limit of the fill was reached at {{musteri.unvan}} in /word/document.xml (body/p[0]); the tag or section was left as written, a section's content shown once. | Ein Grenzwert der Befüllung wurde bei {{musteri.unvan}} in /word/document.xml (body/p[0]) erreicht; das Tag oder der Abschnitt blieb unverändert, der Inhalt eines Abschnitts wurde einmal gezeigt. | /word/document.xml (body/p[0]) içindeki {{musteri.unvan}} için doldurmanın bir sınırına ulaşıldı; etiket ya da bölüm olduğu gibi bırakıldı, bölümün içeriği bir kez gösterildi. |  |  |

| Language | Reviewer | Date | Corrections |
|---|---|---|---|
| tr | Ahmet Urel (owner) | not checked |  |
| de | not named yet | not checked |  |

2026-12-10: the owner checked the Turkish of `templateValueNotText` and
`templateValueNotPicture` (T3); `templateValueNotText` was corrected from
"harita" to "eşleme".

## D8 probe

D8 plans a table of contents the library writes. It computes no page number,
so Word must fill them in, and two marks ask Word to do that when it opens a
document: `w:updateFields` in the settings part, for every field, and
`w:dirty` on one field. The first round (files 1 to 4, results below) showed
what Word for Mac does with each; files 5 and 6 look for a way with fewer
questions. The answer decided how the library asks: decision 0032, point 4.

```bash
dart run tool/write_d8_check.dart --probe build/d8-probe
dotnet run --project tool/ooxml_validate -- build/d8-probe
```

The files differ only in the marks and in their first line:

| File | First line | `w:updateFields` | `w:dirty` | `w:fldLock` |
|---|---|---|---|---|
| `deneme_1.docx` | `Deneme 1` | no | no | no |
| `deneme_2.docx` | `Deneme 2` | yes | no | no |
| `deneme_3.docx` | `Deneme 3` | no | on the `TOC` field | no |
| `deneme_4.docx` | `Deneme 4` | yes | on the `TOC` field | no |
| `deneme_5.docx` | `Deneme 5` | no | on each `PAGEREF` field | no |
| `deneme_6.docx` | `Deneme 6` | yes | no | on the `TOC` field |

`deneme_5.docx` asks for the page numbers alone, to see whether Word then leaves
out the question about the table. `deneme_6.docx` asks for every field but locks
the table, to see whether Word fills in the page numbers inside it. A locked
table must be unlocked before a reader can update it by hand.

Each has three entries without a page number; the headings stand on pages 2, 3
and 4. The third heading has an automatic number, `Madde 1.`, which its entry
lacks. If it appears in the table, Word has rebuilt the entries and not only
the page numbers.

### Results

2026-12-16, Word for Mac (its version not read again that day), by the owner,
on copies of the files. Each saved file was read from disk after the save, by
Claude.

`deneme_2.docx` (`w:updateFields`):

- At open Word asked "Bu belge, başka dosyalara başvurabilen alanlar içeriyor.
  Alanları bu belgede güncelleştirmek istiyor musunuz?", with "Evet" and
  "Hayır"; "Hayır" is the highlighted button.
- After "Evet" a second window came, "İçindekiler Tablosunu Güncelleştir":
  "Yalnızca sayfa numaralarını güncelleştir", selected, or "Tüm tabloyu
  güncelleştir".
- Page numbers only: 2, 3 and 4 came, without `Madde 1.`. The whole table: 2, 3
  and 4 and `Madde 1.` came.
- Cmd+S after either choice left the file byte for byte as it was (the same
  SHA-256), and the next open asked again: Word does not count the update as a
  change.
- After typing one letter, Cmd+S wrote the file. It holds the numbers and
  `Madde 1.`, has no `w:updateFields` any more, and Word renamed the `_Toc`
  bookmarks, in the headings and the entries alike. A numbered heading's entry
  is the label, a tab, the text, a tab and the page number. The file was not
  reopened after that.

`deneme_3.docx` (`w:dirty` on the `TOC` field): the same two windows; the
numbers came with page numbers only; Cmd+S left the file byte for byte as it
was, `w:dirty` included. The whole table was not tried.

`deneme_5.docx` (`w:dirty` on each `PAGEREF` field): the same question at open
and the same second window after "Evet", so it spares neither. The owner went no
further with it.

The owner was told that a reader sees two windows at every open until the
document is changed and saved, and keeps the decision that Word asks ("a, yine
sorsun"), with a note to improve it later.

Not checked:

- `deneme_1.docx` (updating by hand) and `deneme_4.docx` (both marks);
- `deneme_6.docx` (the locked table): not opened, as a reader cannot update a
  locked table and it never gets automatic heading numbers, so it would not be
  chosen;
- `deneme_5.docx` past the second window.

How to spare the reader the two windows is tracked in the public issue
a-urel/jet-office#13.

## D8 reference file

P2 of D8 writes a table of contents as Word does, so it needs one that Word
wrote: its title, its entries of levels 1 to 3 and their styles, and which of
some unusual headings it lists. The tool writes the headings (levels 1 to 3, one
with a line break, an empty one, one in a table cell, one in a custom style
based on `heading 2`) and no contents table or style of one; the owner has Word
add the table.

```bash
dart run tool/write_d8_check.dart --start build/d8-start
dotnet run --project tool/ooxml_validate -- build/d8-start
```

Adımlar:

1. `contents_start.docx` dosyasına çift tıkla.
2. `Giriş` başlığının üstündeki boş satıra tıkla.
3. `Başvurular` sekmesine tıkla.
4. `İçindekiler Tablosu` düğmesine tıkla.
5. `Otomatik İçindekiler Tablosu` altındaki `Klasik` seçeneğine tıkla. Dikkat:
   `Manuel İçindekiler Tablosu` altında da bir `Klasik` var, onu seçme.
6. Menüden `Dosya` > `Farklı Kaydet` seç.
7. Dosya adına `contents_reference.docx` yaz.
8. Yer olarak Masaüstü'nü seç.
9. `Kaydet` düğmesine tıkla.

Bir düğmenin adı farklıysa en yakınını seç ve gördüğün adı sohbete yaz. Dosyayı
depoya sen koyma; yanına gereken iki dosyayı oturum hazırlar.

### Results

Done on 2026-12-16 in Word for Mac 16.115.2, by the owner, who at first picked
the manual `Klasik`, undid it and then inserted the automatic one. What the
saved file shows:

- The table and its title stand in a content control (`w:docPartObj`, gallery
  `Table of Contents`, `w:docPartUnique`), in a Turkish Word too (decision
  0033).
- Word lists the heading with a line break (the break as a space), the one in
  the table cell, and the one in the custom style at level 2. It does not list
  the empty heading.
- The entry styles are bold, italic and smaller by level. `long.docx`, where no
  design was chosen, has a plain `toc 1`, so the library does not take that look
  for its built-in styles.

The file is `test/fixtures/owner/docx/contents_reference.docx`, unchanged. The
owner confirmed its expected text on 2026-12-16, with a screenshot of the open
document that shows the same lines. The contents table and the one-cell table are
left out of that text, which holds the body's own paragraphs.

## D8

D8's proof set (decisions [`0032`](decisions/0032-docx-table-of-contents.md) and
[`0033`](decisions/0033-contents-table-in-the-gallery-control.md)):
tables of contents made by the library, updated by it and filled in a template.
Write the files with:

```bash
dart run tool/write_d8_check.dart build/d8
dotnet run --project tool/ooxml_validate -- build/d8
dotnet run --project tool/ooxml_validate -- build/d8/owner
```

It writes the four `d8_*` fixtures and, in `owner/`, `contents_reference.docx`
and `long.docx`, each saved unchanged and,
as `<name>_updated.docx`, with its first heading renamed, a heading added on a
page of its own at the end and the table updated.

The steps leave out what "D8 probe" records: that Word asks at every open, and
that the page numbers alone can be updated. The statements after `→` are what to
expect; what the owner saw is under "Results".

### Adımlar: `build/d8`

Her adımda tek iş var. Beklenen sonuç `→` işaretinden sonra yazar. Farklı bir
şey görürseniz durun ve ne gördüğünüzü yazın. Hiçbir dosya açılırken onarım
(repair) sorusu çıkmamalı. Dosyaları kaydetmeyin.

**Kitaplığın yaptığı tablo**

1. `d8_contents.docx` dosyasını açın. → Onarım sorusu yok. Word alanları
   güncelleştirmek isteyip istemediğinizi sorar.
2. "Evet" düğmesine tıklayın. → "İçindekiler Tablosunu Güncelleştir" penceresi
   çıkar.
3. "Tüm tabloyu güncelleştir" seçip "Tamam" deyin. Belgede iki tablo var; pencere
   yeniden çıkarsa aynısını yapın. → İlk sayfadaki tabloda şunlar yazar: `Giriş`
   2, `Amaç` 2, `Ayrıntı` 2, `Kapsam` 3, `Sorumluluklar` 3, `Ekler` 4. Tablonun
   kendi başlığı olan `İçindekiler` bu satırların arasında yoktur.
4. İlk sayfadaki `İçindekiler` başlığına bir kez tıklayın. → Tablonun çevresinde
   Word'ün çerçevesi ve üstünde tabloyu güncelleştirme düğmesi görünür.
5. Tabloda `Kapsam` satırına tıklayın (gitmezse Cmd tuşuna basarak). → İmleç
   3. sayfadaki `Kapsam` başlığına gider.
6. Son sayfaya inin. → Sayfa yataydır. Tabloda `Giriş` 2, `Kapsam` 3, `Ekler` 4
   yazar ve numaralar yatay sayfanın sağ kenarında durur.

**Doldurulmuş sözleşme**

7. `d8_template_filled.docx` dosyasını açıp soruya "Hayır" deyin. → Tabloda
   numarasız yedi satır vardır: `Taraflar: Ayşe Yılmaz`, `Donanım`, `Klavye`,
   `Hizmet`, `Kurulum`, `Eğitim`, `Ek: Ödeme belgesi`. `{{` işareti ve
   `Ek: İskonto koşulları` satırı yoktur.
8. `İçindekiler Tablosu` başlığına, sonra çerçevedeki güncelleştirme düğmesine
   tıklayın. → 2. adımdaki pencere çıkar.
9. "Tüm tabloyu güncelleştir" seçip "Tamam" deyin. → Aynı yedi satır kalır;
   numaraları sırayla 2, 3, 3, 4, 4, 4, 5 olur.

**Word'de yazılmış uzun belge**

10. `owner` klasöründeki `long_updated.docx` dosyasını açıp 2 ve 3. adımdaki gibi
    güncelleştirin. → İlk satır `1. Genel Bakış (yeni ad)`, son satır
    `Eklenen başlık` olur. Her satırda numara vardır ve satırların görünüşü
    birbirinin aynıdır.
11. Tabloda `Eklenen başlık` satırına tıklayın. → İmleç belgenin son sayfasındaki
    `Eklenen başlık` başlığına gider.

### Results

By the owner, 2026-12-17, step by step, in Word for Mac in Turkish, on the files
`tool/write_d8_check.dart` wrote on 2026-12-16 (into `build/d8-check`). Every
row is ok. The Word version was not read that day. The owner sent screenshots of
steps 1, 3, 4, 6, 7, 9 and 10.

| Date | Word | File | Result | Notes |
|---|---|---|---|---|
| 2026-12-17 | Word for Mac | `build/d8/d8_contents.docx` (1 to 6) | ok | No repair prompt; Word asked about the fields. After "Evet" and "Tüm tabloyu güncelleştir": `Giriş` 2, `Amaç` 2, `Ayrıntı` 2, `Kapsam` 3, `Sorumluluklar` 3, `Ekler` 4, the title not among them. A click on the title showed Word's frame with the update button, and `Kapsam` went to its heading on page 3. The last page is landscape: `Giriş` 2, `Kapsam` 3, `Ekler` 4, the numbers at the right edge. |
| 2026-12-17 | Word for Mac | `build/d8/d8_template_filled.docx` (7 to 9) | ok | After "Hayır" the seven expected rows without numbers; after the update from the frame the same rows with 2, 3, 3, 4, 4, 4, 5. The screenshots show pages 1, 2 and 5. |
| 2026-12-17 | Word for Mac | `build/d8/owner/long_updated.docx` (10, 11) | ok | 14 rows, every one numbered and alike, from `1. Genel Bakış (yeni ad)` 3 to `Eklenen başlık` 16; a click on the last went to its heading on page 16. |

Not the owner's, but Claude's check of the file: no part under `word/` of
`d8_template_filled.docx` holds `{{`, `}}` or `skonto`, so pages 3 and 4, which
no screenshot shows, hold no leftover tag and no discount heading either.

Not in the steps, only validated: `d8_contents_word.docx`, `d8_template.docx`,
`long.docx` saved unchanged, and the reference file saved and updated.
