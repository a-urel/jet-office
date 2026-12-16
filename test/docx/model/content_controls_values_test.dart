// Tests for the values of a content control: its text, its item, its check
// and its date (plan D7, Task 2.2, Rulings 10 to 17). They build documents in
// memory, so they run on the web as well.
import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart' show changeLogOf;
import 'package:jet_office/src/opc/change_log.dart' show ChangeSet;
import 'package:test/test.dart';

import '../support/content_control_documents.dart';

const String _prompt = '<w:rStyle w:val="YerTutucuMetni"/>';
const String _gothic =
    '<w:rFonts w:ascii="MS Gothic" w:eastAsia="MS Gothic" '
    'w:hAnsi="MS Gothic" w:hint="eastAsia"/>';
const String _binding =
    '<w:dataBinding w:xpath="/a/b" w:storeItemID="{1}"/>'
    '<w15:dataBinding w:xpath="/a/b" w:storeItemID="{1}"/>';

/// A document whose first paragraph holds a control of [runs].
DocxDocument _inline(String pr, [String? runs]) => DocxDocument.open(
  controlDocx('<w:p>${sdt(pr, runs ?? run('eski'))}</w:p>'),
);

DocxDocument _block(String pr, String content) =>
    DocxDocument.open(controlDocx(sdt(pr, content)));

DocxContentControl _only(DocxDocument doc) => doc.body.contentControls.first;

/// What the first `w:sdtContent` of [doc] is written with.
String _content(DocxDocument doc) {
  final String body = savedBody(doc);
  return body.substring(
    body.indexOf('<w:sdtContent>') + 14,
    body.lastIndexOf('</w:sdtContent>'),
  );
}

/// What the first `w:sdtPr` of [doc] is written with.
String _pr(DocxDocument doc) {
  final String body = savedBody(doc);
  return body.substring(
    body.indexOf('<w:sdtPr>') + 9,
    body.indexOf('</w:sdtPr>'),
  );
}

List<String?> _bindingWarnings(DocxDocument doc) => <String?>[
  for (final DocxWarning w in doc.save().warnings)
    if (w.code == DocxWarningCode.contentControlBindingRemoved) w.detail,
];

/// Checks that [write] throws [error] and that nothing was recorded.
void _refuses(DocxDocument doc, void Function() write, Matcher error) {
  final String before = mainXml(doc.save().bytes);
  expect(write, error);
  expect(changeLogOf(doc).hasChanges, isFalse);
  expect(mainXml(doc.save().bytes), before);
}

void main() {
  group('setText', () {
    test('keeps the first run\'s bold', () {
      final DocxDocument doc = _inline(
        '<w:text/>',
        '${run('eski', '<w:b/>')}${run(' metin', '<w:i/>')}',
      );
      edited(doc, () => _only(doc).setText('yeni'));
      expect(_only(doc).text, 'yeni');
      expect(_content(doc), run('yeni', '<w:b/>'));
    });

    test('two lines make a plain text control multi-line', () {
      final DocxDocument doc = _inline('<w:text/>', run('a', '<w:b/>'));
      edited(doc, () => _only(doc).setText('bir\r\niki\nüç'));
      expect(_only(doc).text, 'bir\niki\nüç');
      expect(_pr(doc), '<w:text w:multiLine="1"/>');
      expect(
        _content(doc),
        '${run('bir', '<w:b/>')}'
        '<w:r><w:rPr><w:b/></w:rPr><w:br/><w:t>iki</w:t></w:r>'
        '<w:r><w:rPr><w:b/></w:rPr><w:br/><w:t>üç</w:t></w:r>',
      );
      edited(doc, () => _only(doc).setText('tek'));
      expect(_pr(doc), '<w:text w:multiLine="1"/>');
      final DocxDocument rich = _inline('<w:richText/>');
      edited(rich, () => _only(rich).setText('bir\niki'));
      expect(_pr(rich), '<w:richText/>');
    });

    test('on a placeholder takes sdtPr/rPr', () {
      final DocxDocument doc = _inline(
        '<w:rPr><w:b/><w:color w:val="FF0000"/></w:rPr>'
        '<w:placeholder><w:docPart w:val="X"/></w:placeholder>'
        '<w:showingPlcHdr/><w:text/>',
        run('Tıklayın', '$_prompt<w:i/>'),
      );
      edited(doc, () => _only(doc).setText('Deniz'));
      expect(_only(doc).isShowingPlaceholder, isFalse);
      expect(_content(doc), run('Deniz', '<w:b/><w:color w:val="FF0000"/>'));
      expect(_pr(doc), contains('<w:placeholder><w:docPart w:val="X"/>'));
    });

    test('ends the placeholder of a Turkish document, whose style id is not '
        'PlaceholderText', () {
      final DocxDocument doc = _inline(
        '<w:showingPlcHdr/><w:text/>',
        run('Tıklayın', '$_prompt<w:i/>'),
      );
      edited(doc, () => _only(doc).setText('Deniz'));
      expect(_pr(doc), '<w:text/>');
      expect(_content(doc), run('Deniz', '<w:i/>'));
    });

    test('with the prompt\'s own text ends the placeholder too', () {
      final DocxDocument doc = _inline(
        '<w:showingPlcHdr/><w:text/>',
        run('Ad', _prompt),
      );
      edited(doc, () => _only(doc).setText('Ad'));
      expect(_only(doc).isShowingPlaceholder, isFalse);
      expect(_content(doc), contains('<w:t>Ad</w:t>'));
      expect(_content(doc), isNot(contains('rStyle')));
    });

    test('with the text the control shows records nothing', () {
      final DocxDocument doc = _inline('<w:text/>');
      _only(doc).setText('eski');
      expect(changeLogOf(doc).hasChanges, isFalse);
    });

    test('empties a control, whose format the next text takes', () {
      final DocxDocument doc = _inline('<w:text/>', run('a', '<w:b/>'));
      edited(doc, () => _only(doc).setText(''));
      expect(_only(doc).text, '');
      expect(_content(doc), '<w:r><w:rPr><w:b/></w:rPr></w:r>');
      edited(doc, () => _only(doc).setText('b'));
      expect(_content(doc), run('b', '<w:b/>'));
    });

    test('fills a control read without a run', () {
      for (final DocxDocument doc in <DocxDocument>[
        _inline('<w:text/>', ''),
        _block('<w:richText/>', ''),
        _block('<w:richText/>', '<w:p/>'),
      ]) {
        edited(doc, () => _only(doc).setText('a'));
        expect(_only(doc).text, 'a');
        expect(_content(doc), contains(run('a')));
      }
    });

    test('takes the format of text, not of a link', () {
      final DocxDocument doc = _inline(
        '<w:richText/>',
        '<w:hyperlink w:anchor="x">${run('link', '<w:u w:val="single"/>')}'
            '</w:hyperlink>${run('eski', '<w:b/>')}',
      );
      edited(doc, () => _only(doc).setText('yeni'));
      expect(_content(doc), run('yeni', '<w:b/>'));
    });

    test('reports the characters XML forbids', () {
      final DocxDocument doc = _inline('<w:text/>');
      _only(doc).setText('a\u0001\nb\u0002');
      expect(_only(doc).text, 'a\nb');
      expect(
        doc.save().warnings.map((DocxWarning w) => w.code),
        contains(DocxWarningCode.invalidCharactersRemoved),
      );
    });

    test('keeps the first paragraph of a block control and drops the other '
        'blocks', () {
      final DocxDocument doc = _block(
        '<w:alias w:val="A"/>',
        '<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="100"/></w:tblGrid>'
            '<w:tr><w:tc><w:p>${run('hücre', '<w:i/>')}</w:p></w:tc></w:tr>'
            '</w:tbl>'
            '<w:p><w:pPr><w:jc w:val="center"/></w:pPr>${run('a', '<w:b/>')}'
            '${run('b')}</w:p><w:p>${run('c')}</w:p>',
      );
      final DocxBlockContentControl control =
          _only(doc) as DocxBlockContentControl;
      final DocxBlock kept = control.blocks[1];
      edited(doc, () => control.setText('bir\niki'));
      expect(control.blocks, <DocxBlock>[kept]);
      expect(control.text, 'bir\niki');
      expect(
        _content(doc),
        '<w:p><w:pPr><w:jc w:val="center"/></w:pPr>'
        '<w:r><w:rPr><w:i/></w:rPr><w:t>bir</w:t></w:r>'
        '<w:r><w:rPr><w:i/></w:rPr><w:br/><w:t>iki</w:t></w:r></w:p>',
      );
    });

    test('replaces a control inside', () {
      final DocxDocument doc = _inline(
        '<w:richText/>',
        '${run('a', '<w:b/>')}${sdt('<w:text/>', run('b'))}',
      );
      edited(doc, () => _only(doc).setText('c'));
      expect(_content(doc), run('c', '<w:b/>'));
      expect(doc.body.contentControls, hasLength(1));
    });

    test('on a group throws and leaves the log empty', () {
      for (final String kind in <String>[
        '<w:group/>',
        '<w:picture/>',
        '<w:docPartObj/>',
        '<w:docPartList/>',
        '<w14:checkbox/>',
        '<w15:repeatingSection/>',
        '<w15:repeatingSectionItem/>',
        '<w:citation/>',
        '<w:bibliography/>',
        '<w:equation/>',
        '<w14:entityPicker/>',
      ]) {
        final DocxDocument doc = _inline('$_binding$kind');
        _refuses(doc, () => _only(doc).setText('a'), throwsStateError);
      }
    });

    test('on a detached control sets it', () {
      final DocxDocument doc = _inline('<w:text/>');
      final DocxInlineContentControl control =
          _only(doc) as DocxInlineContentControl;
      (doc.body.blocks.first as DocxParagraph).removeInlineAt(0);
      control.setText('bir\niki');
      expect(control.text, 'bir\niki');
      (doc.body.blocks.last as DocxParagraph).insertInline(0, control);
      expect(_content(doc), contains('<w:t>iki</w:t>'));
    });

    test('gives each line\'s tracked formatting an id of its own', () {
      final DocxDocument doc = _inline(
        '<w:text/>',
        run(
          'a',
          '<w:b/><w:rPrChange w:id="7" w:author="Ada" '
              'w:date="2026-12-15T00:00:00Z"><w:rPr/></w:rPrChange>',
        ),
      );
      edited(doc, () => _only(doc).setText('bir\niki'));
      final List<String?> ids = <String?>[
        for (final RegExpMatch m in RegExp(
          'w:rPrChange w:id="([0-9]+)"',
        ).allMatches(savedBody(doc)))
          m.group(1),
      ];
      expect(ids, hasLength(2));
      expect(ids.toSet(), hasLength(2));
    });
  });

  group('isChecked', () {
    const String gothicBox =
        '<w14:checkbox><w14:checked w14:val="0"/>'
        '<w14:checkedState w14:val="2612" w14:font="MS Gothic"/>'
        '<w14:uncheckedState w14:val="2610" w14:font="MS Gothic"/>'
        '</w14:checkbox>';

    test('sets the mark and its glyph', () {
      final DocxDocument doc = _inline(gothicBox, run('☐', _gothic));
      expect(_only(doc).isChecked, isFalse);
      edited(doc, () => _only(doc).isChecked = true);
      expect(_only(doc).isChecked, isTrue);
      expect(_only(doc).text, '☒');
      expect(_pr(doc), contains('<w14:checked w14:val="1"/>'));
      expect(_content(doc), run('☒', _gothic));
      edited(doc, () => _only(doc).isChecked = false);
      expect(_pr(doc), gothicBox);
      expect(_content(doc), run('☐', _gothic));
    });

    test('a checkbox with custom glyphs shows its own', () {
      final DocxDocument doc = _inline(
        '<w14:checkbox><w14:checked w14:val="0"/>'
        '<w14:checkedState w14:val="00FE" w14:font="Wingdings"/>'
        '<w14:uncheckedState w14:val="00A8" w14:font="Wingdings"/>'
        '</w14:checkbox>',
        run('¨', '<w:rFonts w:ascii="Arial"/><w:b/>'),
      );
      edited(doc, () => _only(doc).isChecked = true);
      expect(_only(doc).text, 'þ');
      final DocxRun shown =
          (_only(doc) as DocxInlineContentControl).inlines.single as DocxRun;
      expect(shown.properties.fonts, DocxFonts.all('Wingdings'));
      expect(shown.properties.bold, isTrue);
    });

    test('without glyphs, or with ones that are none, it shows Word\'s', () {
      for (final String box in <String>[
        '<w14:checkbox/>',
        '<w14:checkbox><w14:checkedState w14:val="zz" w14:font="X"/>'
            '</w14:checkbox>',
        '<w14:checkbox><w14:checkedState w14:val="D800" w14:font="X"/>'
            '</w14:checkbox>',
        '<w14:checkbox><w14:checkedState/></w14:checkbox>',
        '<w14:checkbox><w14:checked w14:val="abc"/></w14:checkbox>',
      ]) {
        final DocxDocument doc = _inline(box, run('x'));
        edited(doc, () => _only(doc).isChecked = true);
        expect(_only(doc).text, '☒', reason: box);
        expect(
          ((_only(doc) as DocxInlineContentControl).inlines.single as DocxRun)
              .properties
              .fonts,
          DocxFonts.all('MS Gothic'),
        );
      }
    });

    test('works in a block control', () {
      final DocxDocument doc = _block(
        gothicBox,
        '<w:p><w:pPr><w:jc w:val="right"/></w:pPr>${run('☐', _gothic)}</w:p>',
      );
      edited(doc, () => _only(doc).isChecked = true);
      expect(
        _content(doc),
        '<w:p><w:pPr><w:jc w:val="right"/></w:pPr>${run('☒', _gothic)}</w:p>',
      );
    });

    test('set to what it is records nothing', () {
      final DocxDocument doc = _inline(gothicBox, run('☐', _gothic));
      _only(doc).isChecked = false;
      expect(changeLogOf(doc).hasChanges, isFalse);
    });

    test('set to what it is keeps a w:sym as the file has it', () {
      const String box =
          '<w14:checkbox><w14:checked w14:val="1"/>'
          '<w14:checkedState w14:val="00FE" w14:font="Wingdings"/>'
          '</w14:checkbox>';
      const String sym = '<w:r><w:sym w:font="Wingdings" w:char="F0FE"/></w:r>';
      final DocxDocument doc = _inline(box, sym);
      final String before = savedBody(doc);
      _only(doc).isChecked = true;
      expect(changeLogOf(doc).hasChanges, isFalse);
      expect(savedBody(doc), before);

      // A prompt is no mark, so it is still written over.
      final DocxDocument prompt = _inline(
        '<w:showingPlcHdr/>$box',
        run('Seç', _prompt),
      );
      edited(prompt, () => _only(prompt).isChecked = true);
      expect(_only(prompt).text, 'þ');
    });

    test('of another kind throws, and so does null', () {
      final DocxDocument doc = _inline('<w:text/>');
      _refuses(doc, () => _only(doc).isChecked = true, throwsStateError);
      final DocxDocument box = _inline(gothicBox);
      _refuses(box, () => _only(box).isChecked = null, throwsArgumentError);
    });
  });

  group('selectItem', () {
    const String items =
        '<w:listItem w:displayText="Kuzey" w:value="K"/>'
        '<w:listItem w:displayText="K" w:value="G"/>'
        '<w:listItem w:value="D"/>';
    const String dropDown = '<w:dropDownList>$items</w:dropDownList>';

    test('finds an item by its value first', () {
      final DocxDocument doc = _inline(dropDown, run('Seç', '<w:b/>'));
      edited(doc, () => _only(doc).selectItem('K'));
      expect(_only(doc).text, 'Kuzey');
      expect(_content(doc), run('Kuzey', '<w:b/>'));
      expect(_pr(doc), dropDown);
      edited(doc, () => _only(doc).selectItem('D'));
      expect(_only(doc).text, 'D');
    });

    test('then by its display text', () {
      final DocxDocument doc = _inline(dropDown);
      edited(doc, () => _only(doc).selectItem('Kuzey'));
      expect(_only(doc).text, 'Kuzey');
    });

    test('a drop-down refuses an unknown item', () {
      final DocxDocument doc = _inline('$_binding$dropDown');
      _refuses(doc, () => _only(doc).selectItem('Batı'), throwsArgumentError);
    });

    test('a combo box takes it as text', () {
      final DocxDocument doc = _inline('<w:comboBox>$items</w:comboBox>');
      edited(doc, () => _only(doc).selectItem('G'));
      expect(_only(doc).text, 'K');
      edited(doc, () => _only(doc).selectItem('Batı'));
      expect(_only(doc).text, 'Batı');
    });

    test('keeps w:lastValue true', () {
      final DocxDocument doc = _inline(
        '<w:comboBox w:lastValue="K">$items</w:comboBox>',
      );
      edited(doc, () => _only(doc).selectItem('D'));
      expect(_pr(doc), contains('w:lastValue="D"'));
      edited(doc, () => _only(doc).setText('Batı'));
      expect(_pr(doc), isNot(contains('lastValue')));
    });

    test('of another kind throws', () {
      final DocxDocument doc = _inline('<w:text/>');
      _refuses(doc, () => _only(doc).selectItem('K'), throwsStateError);
    });
  });

  group('setDate', () {
    String date(String? format, [String? language, String full = '']) =>
        '<w:date$full>'
        '${format == null ? '' : '<w:dateFormat w:val="$format"/>'}'
        '${language == null ? '' : '<w:lid w:val="$language"/>'}'
        '<w:storeMappedDataAs w:val="dateTime"/>'
        '<w:calendar w:val="gregorian"/></w:date>';

    test('dd MMMM yyyy with tr-TR shows 15 Aralık 2026', () {
      final DocxDocument doc = _inline(
        date('dd MMMM yyyy', 'tr-TR'),
        run('Tarih', '<w:b/>'),
      );
      edited(doc, () => _only(doc).setDate(DateTime(2026, 12, 15, 23, 59)));
      expect(_only(doc).date, DateTime.utc(2026, 12, 15));
      expect(_content(doc), run('15 Aralık 2026', '<w:b/>'));
      expect(
        _pr(doc),
        date('dd MMMM yyyy', 'tr-TR', ' w:fullDate="2026-12-15T00:00:00Z"'),
      );
    });

    test('shows the date by the picture and the language', () {
      for (final (String? format, String? lid, String shown)
          in <(String?, String?, String)>[
            ('dd.MM.yyyy', 'tr-TR', '05.03.2026'),
            ('d MMMM yyyy', 'de-DE', '5 März 2026'),
            ('d MMMM yyyy', 'en-US', '5 March 2026'),
            ('d MMMM yyyy', 'tr', '5 Mart 2026'),
            ('d MMMM yyyy', null, '5 March 2026'),
            // What no Excel code expresses, and no picture: the short date.
            ('QQ yyyy', 'tr-TR', '05.03.2026'),
            ('', 'tr-TR', '05.03.2026'),
            (null, 'tr-TR', '05.03.2026'),
          ]) {
        final DocxDocument doc = _inline(date(format, lid));
        _only(doc).setDate(DateTime.utc(2026, 3, 5));
        expect(_only(doc).text, shown, reason: '$format $lid');
      }
    });

    test('keeps a slash of the picture in every language', () {
      for (final String language in <String>['tr-TR', 'de-DE', 'en-US']) {
        for (final (String format, String shown) in <(String, String)>[
          ('dd/MM/yyyy', '05/03/2026'),
          ('yyyy/MM/dd', '2026/03/05'),
          ("d 'a/b' M", '5 a/b 3'),
          ('d/M/yy h:mm am/pm', '5/3/26 12:00 AM'),
        ]) {
          final DocxDocument doc = _inline(
            '<w:date><w:dateFormat w:val="$format"/>'
            '<w:lid w:val="$language"/></w:date>',
          );
          _only(doc).setDate(DateTime(2026, 3, 5));
          expect(_only(doc).text, shown, reason: '$format $language');
        }
      }
    });

    test('shows a date Excel\'s calendar lacks', () {
      for (final (DateTime day, String shown) in <(DateTime, String)>[
        (DateTime(1881, 5, 19), '19 Mayıs 1881 Perşembe, yyyy 81'),
        (DateTime(1900, 1, 1), '1 Ocak 1900 Pazartesi, yyyy 00'),
        (DateTime(1900, 2, 28), '28 Şubat 1900 Çarşamba, yyyy 00'),
        (DateTime(9999, 12, 31), '31 Aralık 9999 Cuma, yyyy 99'),
      ]) {
        final DocxDocument doc = _inline(
          date("d MMMM yyyy dddd, 'yyyy' yy", 'tr-TR'),
        );
        _only(doc).setDate(day);
        expect(_only(doc).text, shown);
      }
      final DocxDocument short = _inline(date(null, 'tr-TR'));
      _only(short).setDate(DateTime(1881, 5, 19));
      expect(_only(short).text, '19.05.1881');
      final DocxDocument doc = _inline(date(null));
      _refuses(
        doc,
        () => _only(doc).setDate(DateTime(10000)),
        throwsArgumentError,
      );
    });

    test('setText takes the date away, so the two never disagree', () {
      final DocxDocument doc = _inline(
        date('d.M.yyyy', 'tr-TR', ' w:fullDate="2026-12-15T00:00:00Z"'),
      );
      edited(doc, () => _only(doc).setText('yakında'));
      expect(_only(doc).date, isNull);
      expect(_pr(doc), date('d.M.yyyy', 'tr-TR'));
    });

    test('of another kind throws', () {
      final DocxDocument doc = _inline('<w:text/>');
      _refuses(doc, () => _only(doc).setDate(DateTime(2026)), throwsStateError);
    });
  });

  test('a content-locked control is set and stays locked', () {
    final DocxDocument doc = _inline(
      '<w:lock w:val="sdtContentLocked"/><w:text/>',
    );
    edited(doc, () => _only(doc).setText('yeni'));
    expect(_only(doc).text, 'yeni');
    expect(_only(doc).lock, DocxContentControlLock.controlAndContent);
  });

  group('a bound control', () {
    test('drops its binding and warns, and undo brings it back', () {
      for (final (String kind, void Function(DocxContentControl) write)
          in <(String, void Function(DocxContentControl))>[
            ('<w:text/>', (DocxContentControl c) => c.setText('a')),
            ('<w:text/>', (DocxContentControl c) => c.setText('eski')),
            ('<w14:checkbox/>', (DocxContentControl c) => c.isChecked = false),
            ('<w:comboBox/>', (DocxContentControl c) => c.selectItem('a')),
            ('<w:date/>', (DocxContentControl c) => c.setDate(DateTime(2026))),
          ]) {
        final DocxDocument doc = _inline(
          '<w:tag w:val="adres"/>$_binding$kind',
        );
        final String before = savedBody(doc);
        final ChangeSet set = edited(doc, () => write(_only(doc)));
        expect(_only(doc).isBound, isFalse);
        expect(savedBody(doc), isNot(contains('dataBinding')));
        expect(_bindingWarnings(doc), <String>['adres']);
        changeLogOf(doc).revertSet(set);
        expect(_only(doc).isBound, isTrue);
        expect(_bindingWarnings(doc), isEmpty);
        expect(savedBody(doc), before);
      }
    });
  });
}
