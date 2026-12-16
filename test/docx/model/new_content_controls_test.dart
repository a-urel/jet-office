// Tests for the content controls the library makes (plan D7, Task 2.3, and
// Rulings 5, 9 and 12). The expected elements are what Word for Mac wrote for
// the same control in the owner's reference file, less its ids, its revision
// marks and its w:placeholder. They build documents in memory, so they run on
// the web as well.
import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart' show changeLogOf;
import 'package:jet_office/src/opc/ooxml.dart';
import 'package:test/test.dart';

import '../support/content_control_documents.dart';

const List<DocxContentControlItem> _items = <DocxContentControlItem>[
  DocxContentControlItem('Kuzey', value: 'K'),
  DocxContentControlItem('Güney', value: 'G'),
];

const String _glyphFonts =
    '<w:rFonts w:ascii="MS Gothic" w:eastAsia="MS Gothic" '
    'w:hAnsi="MS Gothic" w:hint="eastAsia"/>';

String _box(String checked) =>
    '<w14:checkbox><w14:checked w14:val="$checked"/>'
    '<w14:checkedState w14:val="2612" w14:font="MS Gothic"/>'
    '<w14:uncheckedState w14:val="2610" w14:font="MS Gothic"/>'
    '</w14:checkbox>';

const String _list =
    '<w:listItem w:displayText="Kuzey" w:value="K"/>'
    '<w:listItem w:displayText="Güney" w:value="G"/>';

DocxDocument _open([String body = '<w:p/>']) =>
    DocxDocument.open(controlDocx(body));

DocxParagraph _first(DocxDocument doc) =>
    doc.body.blocks.first as DocxParagraph;

/// What [control], added to the first paragraph of a document, is written as.
String _written(DocxNewContentControl control) {
  final DocxDocument doc = _open();
  edited(doc, () => _first(doc).addContentControl(control));
  final String body = savedBody(doc);
  return body.substring(5, body.indexOf('</w:sdt>') + 8);
}

/// The ids of the controls of [xml], in order.
List<int> _ids(String xml) => <int>[
  for (final RegExpMatch m in RegExp(
    '<w:id w:val="(-?[0-9]+)"/>',
  ).allMatches(xml))
    int.parse(m.group(1)!),
];

void main() {
  group('is written as Word writes it:', () {
    test('plain text', () {
      expect(
        _written(
          DocxNewContentControl.plainText(
            'Kuzey Yapı',
            title: 'Düz metin',
            tag: 'firma.unvan',
          ),
        ),
        sdt(
          '<w:alias w:val="Düz metin"/><w:tag w:val="firma.unvan"/>'
          '<w:id w:val="1"/><w:text/>',
          run('Kuzey Yapı'),
        ),
      );
    });

    test('plain text of two lines', () {
      expect(
        _written(DocxNewContentControl.plainText('bir\niki')),
        sdt(
          '<w:id w:val="1"/><w:text w:multiLine="1"/>',
          '${run('bir')}<w:r><w:br/><w:t>iki</w:t></w:r>',
        ),
      );
    });

    test('rich text', () {
      expect(
        _written(DocxNewContentControl.richText('metin', title: 'Zengin')),
        sdt('<w:alias w:val="Zengin"/><w:id w:val="1"/>', run('metin')),
      );
    });

    test('a check box', () {
      expect(
        _written(DocxNewContentControl.checkBox(checked: true, tag: 'onay')),
        sdt(
          '<w:tag w:val="onay"/><w:id w:val="1"/>${_box('1')}',
          run('☒', _glyphFonts),
        ),
      );
      expect(
        _written(DocxNewContentControl.checkBox()),
        sdt('<w:id w:val="1"/>${_box('0')}', run('☐', _glyphFonts)),
      );
    });

    test('a drop-down list', () {
      expect(
        _written(DocxNewContentControl.dropDownList(_items, selected: 'G')),
        sdt(
          '<w:id w:val="1"/><w:dropDownList>$_list</w:dropDownList>',
          run('Güney'),
        ),
      );
    });

    test('a combo box', () {
      expect(
        _written(DocxNewContentControl.comboBox(_items, text: 'Batı')),
        sdt('<w:id w:val="1"/><w:comboBox>$_list</w:comboBox>', run('Batı')),
      );
    });

    test('a date', () {
      expect(
        _written(
          DocxNewContentControl.date(
            DateTime(2026, 12, 15, 18, 30),
            format: 'd MMMM yyyy',
            language: 'tr-TR',
          ),
        ),
        sdt(
          '<w:id w:val="1"/><w:date w:fullDate="2026-12-15T00:00:00Z">'
          '<w:dateFormat w:val="d MMMM yyyy"/><w:lid w:val="tr-TR"/>'
          '<w:storeMappedDataAs w:val="dateTime"/>'
          '<w:calendar w:val="gregorian"/></w:date>',
          run('15 Aralık 2026'),
        ),
      );
    });

    test('a rich text control among blocks', () {
      final DocxDocument doc = _open();
      edited(
        doc,
        () => doc.body.addContentControl(text: 'a', title: 'Blok', tag: 'b'),
      );
      expect(
        savedBody(doc),
        contains(
          sdt(
            '<w:alias w:val="Blok"/><w:tag w:val="b"/><w:id w:val="1"/>',
            '<w:p>${run('a')}</w:p>',
          ),
        ),
      );
    });
  });

  test('saved, reopened, every kind reads back typed with its values', () {
    final DocxDocument doc = DocxDocument();
    final DocxParagraph p = doc.body.addParagraph();
    for (final DocxNewContentControl control in <DocxNewContentControl>[
      DocxNewContentControl.plainText('a\nb', title: 'Ad', tag: 't'),
      DocxNewContentControl.richText('zengin'),
      DocxNewContentControl.checkBox(checked: true),
      DocxNewContentControl.dropDownList(_items, selected: 'Güney'),
      DocxNewContentControl.comboBox(_items),
      DocxNewContentControl.date(DateTime(2026, 2, 3), format: 'MM/dd/yyyy'),
    ]) {
      final DocxInlineContentControl added = p.addContentControl(control);
      expect(added.id, isNull);
      expect(p.inlines.last, same(added));
    }
    final List<DocxContentControl> made = doc.body.contentControls.toList();
    final List<DocxContentControl> read = DocxDocument.open(
      doc.save().bytes,
    ).body.contentControls.toList();
    expect(read.map((DocxContentControl c) => c.type), <DocxContentControlType>[
      DocxContentControlType.plainText,
      DocxContentControlType.richText,
      DocxContentControlType.checkBox,
      DocxContentControlType.dropDownList,
      DocxContentControlType.comboBox,
      DocxContentControlType.date,
    ]);
    for (int i = 0; i < made.length; i++) {
      final DocxContentControl m = made[i];
      final DocxContentControl r = read[i];
      expect(
        <Object?>[m.type, m.title, m.tag, m.text, m.isChecked, m.date, m.lock],
        <Object?>[r.type, r.title, r.tag, r.text, r.isChecked, r.date, r.lock],
      );
      expect(m.items, r.items);
      expect(r.isShowingPlaceholder, isFalse);
      expect(r.isBound, isFalse);
    }
    expect(read.map((DocxContentControl c) => c.text), <String>[
      'a\nb',
      'zengin',
      '☒',
      'Güney',
      '',
      '02/03/2026',
    ]);
    expect(read.map((DocxContentControl c) => c.id).toSet(), <int>{
      1,
      2,
      3,
      4,
      5,
      6,
    });
  });

  test('a save gives each an id no control of the file has, and keeps it '
      'nowhere', () {
    final DocxDocument doc = _open(
      '<w:p>${sdt('<w:id w:val="41"/><w:text/>', run('a'))}</w:p>',
    );
    _first(doc).addContentControl(DocxNewContentControl.richText('b'));
    final DocxBlockContentControl block = doc.body.addContentControl();
    (block.blocks.single as DocxParagraph).addContentControl(
      DocxNewContentControl.richText('c'),
    );
    doc.body.addSection().header.addContentControl(text: 'd');
    final String first = savedBody(doc);
    final List<int> ids = _ids(first);
    expect(ids.first, 41);
    expect(ids, hasLength(4));
    expect(ids.toSet(), hasLength(4));
    expect(savedBody(doc), first);
    expect(block.id, isNull);
    final List<int?> all = <int?>[];
    final DocxDocument saved = DocxDocument.open(doc.save().bytes);
    for (final DocxContentControl c in saved.body.contentControls) {
      all.add(c.id);
    }
    for (final DocxContentControl c
        in saved.sections.last.header.contentControls) {
      all.add(c.id);
    }
    expect(all, hasLength(5));
    expect(all.toSet(), hasLength(5));
  });

  test('the id of a new control is none that a control of another document '
      'brought', () {
    final DocxDocument other = _open(
      '<w:p>${sdt('<w:id w:val="1"/><w:text/>', run('a'))}</w:p>',
    );
    final DocxBlock moved = other.body.blocks.first;
    other.body.removeBlockAt(0);
    final DocxDocument doc = _open();
    doc.body.addSection().header.insertBlock(0, moved);
    doc.body.addContentControl(text: 'b');
    final String first = savedBody(doc);
    expect(_ids(first), <int>[2]);
    expect(savedBody(doc), first);
  });

  test('a check box declares w14 itself where the part does not', () {
    final DocxDocument doc = DocxDocument.open(
      controlDocx('<w:p/>', declarations: 'xmlns:w="${Ns.w}"'),
    );
    _first(doc).addContentControl(DocxNewContentControl.checkBox());
    expect(savedBody(doc), contains('<w:sdtPr xmlns:w14="${Ns.w14}">'));
    expect(
      DocxDocument.open(doc.save().bytes).body.contentControls.single.isChecked,
      isFalse,
    );
  });

  test(
    'can be set like one of a file, each use of it a control of its own',
    () {
      final DocxDocument doc = _open();
      final DocxNewContentControl box = DocxNewContentControl.checkBox();
      final DocxInlineContentControl a = _first(doc).addContentControl(box);
      final DocxInlineContentControl b = _first(doc).addContentControl(box);
      edited(doc, () => a.isChecked = true);
      expect(a.text, '☒');
      expect(b.isChecked, isFalse);
      final DocxInlineContentControl list = _first(
        doc,
      ).addContentControl(DocxNewContentControl.dropDownList(_items));
      expect(list.text, '');
      edited(doc, () => list.selectItem('K'));
      expect(list.text, 'Kuzey');
      edited(doc, () => list.title = 'Yön');
      expect(list.title, 'Yön');
    },
  );

  test('goes in a cell and in a header', () {
    final DocxDocument doc = _open(
      '<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="100"/></w:tblGrid>'
      '<w:tr><w:tc><w:p/></w:tc></w:tr></w:tbl>',
    );
    final DocxTableCell cell =
        (doc.body.blocks.first as DocxTable).rows.single.cells.single;
    edited(doc, () => cell.addContentControl(text: 'hücre'));
    expect(cell.text, '\nhücre');
    final DocxHeaderFooter header = doc.sections.single.header;
    final DocxBlockContentControl control = header.addContentControl(
      text: 'üst',
    );
    expect(control.type, DocxContentControlType.richText);
    expect(header.contentControls.single, same(control));
    final DocxDocument saved = DocxDocument.open(doc.save().bytes);
    expect(saved.body.contentControls.single.text, 'hücre');
    expect(saved.sections.single.header.contentControls.single.text, 'üst');
  });

  test('nests at most 80 deep among blocks', () {
    final DocxDocument doc = _open();
    DocxBlockContentControl at = doc.body.addContentControl();
    for (int i = 1; i < 80; i++) {
      final DocxBlockContentControl next = doc.body.addContentControl();
      doc.body.removeBlockAt(doc.body.blocks.length - 1);
      at.insertBlock(0, next);
      at = next;
    }
    final DocxBlockContentControl last = doc.body.addContentControl();
    doc.body.removeBlockAt(doc.body.blocks.length - 1);
    expect(() => at.insertBlock(0, last), throwsArgumentError);
  });

  group('refuses', () {
    final DateTime day = DateTime(2026, 12, 15);

    test('a date format that cannot be expressed', () {
      for (final String format in <String>['', 'QQ yyyy', 'hh:mm', 'd\u0001']) {
        expect(
          () => DocxNewContentControl.date(day, format: format),
          throwsArgumentError,
          reason: format,
        );
      }
    });

    test('a language that is no tag, and a year of five digits', () {
      for (final String language in <String>['', 'tr TR', 'türkçe', 'tr-']) {
        expect(
          () => DocxNewContentControl.date(
            day,
            format: 'yyyy',
            language: language,
          ),
          throwsArgumentError,
          reason: language,
        );
      }
      expect(
        () => DocxNewContentControl.date(DateTime(10000), format: 'yyyy'),
        throwsArgumentError,
      );
    });

    test('a selected that is no item', () {
      expect(
        () => DocxNewContentControl.dropDownList(_items, selected: 'Batı'),
        throwsArgumentError,
      );
    });

    test('two items of one value, and one XML forbids', () {
      for (final List<DocxContentControlItem> items
          in <List<DocxContentControlItem>>[
            const <DocxContentControlItem>[
              DocxContentControlItem('a', value: '1'),
              DocxContentControlItem('b', value: '1'),
            ],
            const <DocxContentControlItem>[DocxContentControlItem('a\u0001')],
            const <DocxContentControlItem>[
              DocxContentControlItem('a', value: '\u0001'),
            ],
          ]) {
        expect(
          () => DocxNewContentControl.dropDownList(items),
          throwsArgumentError,
        );
        expect(
          () => DocxNewContentControl.comboBox(items),
          throwsArgumentError,
        );
      }
    });

    test('a title or tag Word does not take, and changes nothing', () {
      final String long = 'a' * 65;
      expect(
        () => DocxNewContentControl.plainText('a', title: long),
        throwsArgumentError,
      );
      expect(
        () => DocxNewContentControl.checkBox(tag: 'a\u0001'),
        throwsArgumentError,
      );
      final DocxDocument doc = _open();
      expect(() => doc.body.addContentControl(tag: long), throwsArgumentError);
      expect(changeLogOf(doc).hasChanges, isFalse);
    });
  });

  test('keeps the items given, not the list', () {
    final List<DocxContentControlItem> items = <DocxContentControlItem>[
      ..._items,
    ];
    final DocxNewContentControl made = DocxNewContentControl.comboBox(items);
    items.clear();
    final DocxDocument doc = _open();
    expect(_first(doc).addContentControl(made).items, _items);
  });
}
