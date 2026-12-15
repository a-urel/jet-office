// Tests the properties of a content control, `w:sdtPr` (plan D7, Task 1.2):
// every kind by its element, the typed properties, what cannot be read kept,
// and the order they are written in. They build the XML in memory, so they run
// on the web as well.
import 'package:jet_office/src/docx/content_control_codecs.dart';
import 'package:jet_office/src/docx/model/content_controls.dart';
import 'package:jet_office/src/docx/model/edit_sink.dart';
import 'package:jet_office/src/docx/properties.dart';
import 'package:jet_office/src/opc/ooxml.dart' show Ns;
import 'package:jet_office/src/opc/opaque_xml.dart';
import 'package:jet_office/src/xml/xml_pull_reader.dart';
import 'package:jet_office/src/xml/xml_writer.dart';
import 'package:test/test.dart';

const Map<String, String> _above = <String, String>{
  'w': Ns.w,
  'w14': Ns.w14,
  'w15': Ns.w15,
};

/// The data of a control whose `w:sdtPr` holds [inner].
ContentControlData _data(String inner) {
  final XmlPullReader r = XmlPullReader(
    '<w:sdtPr xmlns:w="${Ns.w}" xmlns:w14="${Ns.w14}" xmlns:w15="${Ns.w15}">'
    '$inner</w:sdtPr>',
  );
  r.nextTag();
  return ContentControlData(
    properties: PropertyContainer.read(
      r,
      contentControlPropertiesSchema,
    ).withoutDeclarations(),
    endProperties: null,
    attributes: const <KeptAttribute>[],
    namespaces: const <String, String>{},
    contentAttributes: const <KeptAttribute>[],
    contentNamespaces: const <String, String>{},
    sink: () => DocxEditSink.none,
  );
}

/// What [data]'s properties are written as, without the `w:sdtPr` tags.
String _written(ContentControlData data) {
  final StringBuffer b = StringBuffer();
  data.properties.writeTo(XmlWriter(b), 'w:sdtPr', declaredAbove: _above);
  return b.toString().replaceAll(RegExp('^<w:sdtPr/?>|</w:sdtPr>\$'), '');
}

void main() {
  test('the kind is named by its element', () {
    const Map<String, DocxContentControlType> kinds =
        <String, DocxContentControlType>{
          '': DocxContentControlType.richText,
          '<w:richText/>': DocxContentControlType.richText,
          '<w:text/>': DocxContentControlType.plainText,
          '<w:text w:multiLine="1"/>': DocxContentControlType.plainText,
          '<w14:checkbox/>': DocxContentControlType.checkBox,
          '<w:comboBox/>': DocxContentControlType.comboBox,
          '<w:dropDownList/>': DocxContentControlType.dropDownList,
          '<w:date/>': DocxContentControlType.date,
          '<w:picture/>': DocxContentControlType.picture,
          '<w:docPartObj><w:docPartGallery w:val="x"/></w:docPartObj>':
              DocxContentControlType.docPart,
          '<w:docPartList/>': DocxContentControlType.docPart,
          '<w15:repeatingSection/>': DocxContentControlType.repeatingSection,
          '<w15:repeatingSectionItem/>':
              DocxContentControlType.repeatingSectionItem,
          '<w:group/>': DocxContentControlType.group,
          '<w:citation/>': DocxContentControlType.citation,
          '<w:bibliography/>': DocxContentControlType.bibliography,
          '<w:equation/>': DocxContentControlType.equation,
          '<w:unknownKind/>': DocxContentControlType.other,
          '<w14:entityPicker/>': DocxContentControlType.other,
          '<w:date/><w:text/>': DocxContentControlType.other,
          // Not kinds: properties of Word 2013 and later.
          '<w15:color w:val="FF0000"/>': DocxContentControlType.richText,
          '<w15:appearance w15:val="hidden"/><w:text/>':
              DocxContentControlType.plainText,
          // An element its codec cannot read names the kind all the same.
          '<w:date w:fullDate="soon"/>': DocxContentControlType.date,
          '<w14:checkbox><w14:checked w14:val="maybe"/></w14:checkbox>':
              DocxContentControlType.checkBox,
        };
    kinds.forEach((String inner, DocxContentControlType type) {
      expect(_data(inner).type, type, reason: inner);
      expect(_written(_data(inner)), inner);
    });
  });

  test('the title, the tag and the locks are read', () {
    final ContentControlData data = _data(
      '<w:alias w:val="Ünvan &amp; ad"/><w:tag w:val="firma.unvan"/>',
    );
    expect(data.title, 'Ünvan & ad');
    expect(data.tag, 'firma.unvan');
    expect(data.lock, DocxContentControlLock.unlocked);
    const Map<String, DocxContentControlLock> locks =
        <String, DocxContentControlLock>{
          'unlocked': DocxContentControlLock.unlocked,
          'sdtLocked': DocxContentControlLock.control,
          'contentLocked': DocxContentControlLock.content,
          'sdtContentLocked': DocxContentControlLock.controlAndContent,
        };
    locks.forEach((String value, DocxContentControlLock lock) {
      expect(_data('<w:lock w:val="$value"/>').lock, lock);
      final ContentControlData set = _data('');
      set.properties.setValue('lock', lock);
      expect(_written(set), '<w:lock w:val="$value"/>');
    });
  });

  test('an id of 32 bits is read, with its sign; another is null and kept', () {
    expect(_data('<w:id w:val="-460735357"/>').id, -460735357);
    expect(_data('<w:id w:val="499939265"/>').id, 499939265);
    expect(_data('<w:id w:val="-2147483648"/>').id, -2147483648);
    expect(_data('<w:id w:val="2147483647"/>').id, 2147483647);
    for (final String bad in <String>['2147483648', 'abc', '', '+1', '1.5']) {
      final ContentControlData data = _data('<w:id w:val="$bad"/>');
      expect(data.id, isNull, reason: bad);
      expect(_written(data), '<w:id w:val="$bad"/>');
    }
    expect(_data('').id, isNull);
  });

  test('a copy keeps the id to write and reads null', () {
    final ContentControlData copy = ContentControlData.copyOf(
      _data('<w:tag w:val="t"/><w:id w:val="7"/>'),
      endProperties: null,
      sink: () => DocxEditSink.none,
    );
    expect(copy.id, isNull);
    expect(copy.tag, 't');
    expect(_written(copy), '<w:tag w:val="t"/><w:id w:val="7"/>');
  });

  test('the placeholder state and a binding are read and cleared', () {
    const String placeholder =
        '<w:placeholder><w:docPart w:val="X"/></w:placeholder>';
    final ContentControlData data = _data(
      '$placeholder<w:showingPlcHdr/>'
      '<w:dataBinding w:xpath="/a" w:storeItemID="{1}"/>'
      '<w15:dataBinding w:xpath="/a" w:storeItemID="{1}"/><w:text/>',
    );
    expect(data.isShowingPlaceholder, isTrue);
    expect(data.isBound, isTrue);
    data.properties.clearChild('showingPlcHdr');
    data.properties.clearChild('dataBinding');
    expect(data.isBound, isTrue, reason: 'w15:dataBinding is there');
    data.properties.clearChild('w15:dataBinding');
    expect(data.isShowingPlaceholder, isFalse);
    expect(data.isBound, isFalse);
    expect(_written(data), '$placeholder<w:text/>');
    expect(_data('<w:showingPlcHdr w:val="0"/>').isShowingPlaceholder, isFalse);
  });

  test('the items of a list are read; one without a value stands for its '
      'text', () {
    const String items =
        '<w:listItem w:displayText="Nakit" w:value="cash"/>'
        '<w:listItem w:displayText="Kart"/><w:listItem w:value="other"/>';
    const List<DocxContentControlItem> expected = <DocxContentControlItem>[
      DocxContentControlItem('Nakit', value: 'cash'),
      DocxContentControlItem('Kart'),
      DocxContentControlItem('other'),
    ];
    expect(
      _data('<w:comboBox>$items</w:comboBox>').items,
      orderedEquals(expected),
    );
    expect(
      _data('<w:dropDownList w:lastValue="cash">$items</w:dropDownList>').items,
      orderedEquals(expected),
    );
    expect(_data('<w:text/>').items, isEmpty);
    // A child the schema does not allow: no items, and kept.
    const String bad = '<w:comboBox><w:foo/></w:comboBox>';
    expect(_data(bad).items, isEmpty);
    expect(_written(_data(bad)), bad);
    expect(() => _data('<w:comboBox/>').items.clear(), throwsUnsupportedError);
  });

  test('a check box is read, checked or not', () {
    String box(String inner) => '<w14:checkbox>$inner</w14:checkbox>';
    expect(_data(box('<w14:checked w14:val="1"/>')).isChecked, isTrue);
    expect(_data(box('<w14:checked w14:val="0"/>')).isChecked, isFalse);
    expect(_data(box('')).isChecked, isFalse);
    expect(_data(box('<w14:checked w14:val="x"/>')).isChecked, isNull);
    expect(_data('<w:text/>').isChecked, isNull);
    const ContentControlCheckBox value = ContentControlCheckBox(
      checked: true,
      checkedState: (character: '2612', font: 'MS Gothic'),
      uncheckedState: (character: '2610', font: 'MS Gothic'),
    );
    final ContentControlData set = _data('')
      ..properties.setValue('w14:checkbox', value);
    expect(
      _written(set),
      '<w14:checkbox><w14:checked w14:val="1"/>'
      '<w14:checkedState w14:val="2612" w14:font="MS Gothic"/>'
      '<w14:uncheckedState w14:val="2610" w14:font="MS Gothic"/>'
      '</w14:checkbox>',
    );
    expect(_data(_written(set)).properties.valueOf('w14:checkbox'), value);
  });

  test('a date is read by the fields it is written with', () {
    const String date =
        '<w:date w:fullDate="2026-12-15T00:00:00Z">'
        '<w:dateFormat w:val="dd.MM.yyyy"/><w:lid w:val="tr-TR"/>'
        '<w:storeMappedDataAs w:val="dateTime"/>'
        '<w:calendar w:val="gregorian"/></w:date>';
    expect(_data(date).date, DateTime.utc(2026, 12, 15));
    final ContentControlDate value =
        _data(date).properties.valueOf('date')! as ContentControlDate;
    expect(value.format, 'dd.MM.yyyy');
    expect(value.language, 'tr-TR');
    final ContentControlData set = _data('')
      ..properties.setValue('date', value);
    expect(_written(set), date);
    expect(
      _data('<w:date w:fullDate="2026-12-15T13:05:09.5+03:00"/>').date,
      DateTime.utc(2026, 12, 15, 13, 5, 9),
    );
    expect(_data('<w:date/>').date, isNull);
    for (final String bad in <String>['2026-02-30T00:00:00Z', 'soon', '']) {
      final String xml = '<w:date w:fullDate="$bad"/>';
      expect(_data(xml).date, isNull, reason: bad);
      expect(_written(_data(xml)), xml);
    }
  });

  test('an unknown child keeps its place when the title is set', () {
    final ContentControlData data = _data(
      '<w:rPr><w:b/></w:rPr><w:alias w:val="Old"/><w15:color w:val="FF0000"/>'
      '<w:id w:val="1"/><w15:appearance w15:val="hidden"/><w:text/>',
    );
    data.properties.setValue('alias', 'New');
    expect(
      _written(data),
      '<w:rPr><w:b/></w:rPr><w:alias w:val="New"/><w15:color w:val="FF0000"/>'
      '<w:id w:val="1"/><w15:appearance w15:val="hidden"/><w:text/>',
    );
  });

  test('values set are written in the order of the schema, an extension in '
      'the place of a kind', () {
    final ContentControlData data = _data('');
    data.properties
      ..setValue('w15:repeatingSection', true)
      ..setValue('lock', DocxContentControlLock.content)
      ..setValue('id', 5)
      ..setValue('tag', 't')
      ..setValue('alias', 'a');
    expect(
      _written(data),
      '<w:alias w:val="a"/><w:tag w:val="t"/><w:id w:val="5"/>'
      '<w:lock w:val="contentLocked"/><w15:repeatingSection/>',
    );
    expect(data.type, DocxContentControlType.repeatingSection);
  });
}
