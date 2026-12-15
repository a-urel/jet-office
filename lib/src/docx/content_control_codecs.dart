/// The codecs of the properties of a content control, and the schema that
/// types them.
///
/// Not ported from Quds; written for jet_office.
///
/// [contentControlPropertiesSchema] types the children of a `w:sdtPr` the
/// model knows: the title, the tag, the id, the lock, the placeholder state,
/// the data binding and the element that names the control's kind, which is in
/// `w:` or an extension of Word 2010 (`w14:checkbox`) or 2013
/// (`w15:repeatingSection`). Every other child (`w:rPr`, `w:placeholder`,
/// `w15:color`, `w15:appearance`) is kept as read. A child is typed under the
/// rules of `property_codec.dart`: one the codec cannot read has no view and
/// is written as read, and still names the control's kind.
library;

import '../opc/ooxml.dart' show Ns;
import '../opc/opaque_xml.dart' show OpaqueXml;
import '../xml/xml_escape.dart';
import '../xml/xml_writer.dart';
import 'model/content_controls.dart';
import 'properties.dart';
import 'property_codec.dart';
import 'run_property_codecs.dart' show OnOffCodec, ValEnumCodec;
import 'schema_order.dart';

bool _plain(PropertyElement e) => e.children.isEmpty && !e.hasText;

/// The codec of a child whose `w:val` is any text: `w:alias` and `w:tag`.
final class TextValCodec extends PropertyCodec<String> {
  /// The codec of `w:<localName>`.
  const TextValCodec(super.localName);

  @override
  Set<String> get attributes => const <String>{'val'};

  @override
  String? parse(PropertyElement e) => _plain(e) ? e.w('val') : null;

  @override
  void write(
    XmlWriter w,
    String prefix,
    String value,
    PropertyElement? asRead,
  ) => writeValElement(w, '$prefix:$localName', value, prefix: prefix);
}

/// The codec of a control's `w:id`, a whole number of 32 bits with a sign:
/// Word gives every control a random one, up to ten digits.
final class ContentControlIdCodec extends PropertyCodec<int> {
  /// The codec of `w:id`.
  const ContentControlIdCodec() : super('id');

  static final RegExp _form = RegExp(r'^-?[0-9]{1,10}$');

  @override
  Set<String> get attributes => const <String>{'val'};

  @override
  int? parse(PropertyElement e) {
    final String? value = e.w('val');
    if (value == null || !_plain(e) || !_form.hasMatch(value)) return null;
    final int id = int.parse(value);
    return id < -2147483648 || id > 2147483647 ? null : id;
  }

  @override
  void write(XmlWriter w, String prefix, int value, PropertyElement? asRead) =>
      writeValElement(w, '$prefix:$localName', '$value', prefix: prefix);
}

const Map<String, DocxContentControlLock> _locks =
    <String, DocxContentControlLock>{
      'unlocked': DocxContentControlLock.unlocked,
      'sdtLocked': DocxContentControlLock.control,
      'contentLocked': DocxContentControlLock.content,
      'sdtContentLocked': DocxContentControlLock.controlAndContent,
    };

/// The codec of `w:lock`.
final class ContentControlLockCodec
    extends ValEnumCodec<DocxContentControlLock> {
  /// The codec of `w:lock`.
  const ContentControlLockCodec() : super('lock');

  @override
  Map<String, DocxContentControlLock> get byXml => _locks;

  @override
  void write(
    XmlWriter w,
    String prefix,
    DocxContentControlLock value,
    PropertyElement? asRead,
  ) => writeValElement(
    w,
    '$prefix:$localName',
    _locks.entries
        .firstWhere(
          (MapEntry<String, DocxContentControlLock> e) => e.value == value,
        )
        .key,
    prefix: prefix,
  );
}

/// The codec of a child the model knows only by its presence, whose value is
/// `true`: an element that names a kind and holds nothing, such as
/// `w:picture`, or a data binding, which is only ever removed. What the child
/// holds stays as read until it is set or cleared; set, it is written empty.
final class PresenceCodec extends PropertyCodec<bool> {
  /// The codec of the child named [localName].
  const PresenceCodec(super.localName);

  @override
  Set<String> get attributes => const <String>{};

  @override
  bool? parse(PropertyElement e) => true;

  @override
  bool accepts(Object value) => value == true;

  @override
  void write(XmlWriter w, String prefix, bool value, PropertyElement? asRead) {
    w.start('$prefix:$localName');
    w.end();
  }
}

/// The codec of `w:text`, a plain text control; its value is `w:multiLine`,
/// whether it takes line breaks.
final class PlainTextKindCodec extends PropertyCodec<bool> {
  /// The codec of `w:text`.
  const PlainTextKindCodec() : super('text');

  @override
  Set<String> get attributes => const <String>{'multiLine'};

  @override
  bool? parse(PropertyElement e) {
    if (!_plain(e)) return null;
    final String? multiLine = e.w('multiLine');
    return multiLine == null ? false : parseOnOff(multiLine);
  }

  @override
  void write(XmlWriter w, String prefix, bool value, PropertyElement? asRead) {
    w.start('$prefix:$localName');
    if (value) w.attribute('$prefix:multiLine', '1');
    w.end();
  }
}

/// What a `w:comboBox` or a `w:dropDownList` holds.
final class ContentControlList {
  /// A list of [items], the last chosen one's value [lastValue].
  ContentControlList(List<DocxContentControlItem> items, {this.lastValue})
    : items = List<DocxContentControlItem>.unmodifiable(items);

  /// The items, in order.
  final List<DocxContentControlItem> items;

  /// `w:lastValue`, or `null`.
  final String? lastValue;

  @override
  bool operator ==(Object other) {
    if (other is! ContentControlList ||
        other.lastValue != lastValue ||
        other.items.length != items.length) {
      return false;
    }
    for (int i = 0; i < items.length; i++) {
      if (other.items[i] != items[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(lastValue, Object.hashAll(items));
}

/// The codec of `w:comboBox` and `w:dropDownList`.
///
/// Each child must be a `w:listItem` of a `w:displayText`, a `w:value` or
/// both; the one that is missing is the other. Anything else has no view.
final class ContentControlListCodec extends PropertyCodec<ContentControlList> {
  /// The codec of `w:<localName>`.
  const ContentControlListCodec(super.localName);

  @override
  Set<String> get attributes => const <String>{'lastValue'};

  @override
  ContentControlList? parse(PropertyElement e) {
    if (e.hasText) return null;
    final List<DocxContentControlItem> items = <DocxContentControlItem>[];
    for (final PropertyElement item in e.children) {
      final String? text = item.w('displayText');
      final String? value = item.w('value');
      if (item.namespaceUri != Ns.w ||
          item.localName != 'listItem' ||
          !_plain(item) ||
          (text ?? value) == null ||
          !const <String>{
            'displayText',
            'value',
          }.containsAll(item.wAttributeNames)) {
        return null;
      }
      items.add(DocxContentControlItem(text ?? value!, value: value));
    }
    return ContentControlList(items, lastValue: e.w('lastValue'));
  }

  @override
  void write(
    XmlWriter w,
    String prefix,
    ContentControlList value,
    PropertyElement? asRead,
  ) {
    w.start('$prefix:$localName');
    final String? lastValue = value.lastValue;
    if (lastValue != null) {
      w.attribute('$prefix:lastValue', scrubXmlText(lastValue).text);
    }
    for (final DocxContentControlItem item in value.items) {
      w.start('$prefix:listItem');
      w.attribute('$prefix:displayText', scrubXmlText(item.text).text);
      w.attribute('$prefix:value', scrubXmlText(item.value).text);
      w.end();
    }
    w.end();
  }
}

/// What a `w:date` holds.
final class ContentControlDate {
  /// A date control showing [fullDate] by [format] in [language].
  const ContentControlDate({
    this.fullDate,
    this.format,
    this.language,
    this.storeAs,
    this.calendar,
  });

  /// `w:fullDate`, its fields in a UTC [DateTime], or `null` for none.
  final DateTime? fullDate;

  /// `w:dateFormat`, a Word date picture such as `dd.MM.yyyy`, or `null`.
  final String? format;

  /// `w:lid`, a language tag such as `tr-TR`, or `null`.
  final String? language;

  /// `w:storeMappedDataAs` as spelled, or `null`.
  final String? storeAs;

  /// `w:calendar` as spelled, or `null`.
  final String? calendar;

  @override
  bool operator ==(Object other) =>
      other is ContentControlDate &&
      other.fullDate == fullDate &&
      other.format == format &&
      other.language == language &&
      other.storeAs == storeAs &&
      other.calendar == calendar;

  @override
  int get hashCode =>
      Object.hash(fullDate, format, language, storeAs, calendar);
}

/// The codec of `w:date`.
///
/// `w:fullDate` is read as `yyyy-MM-ddTHH:mm:ss`, with or without a fraction
/// and a time zone, which are not read: Word writes a `Z` after the user's
/// own date. One that is no such date gives no view, nor does a child the
/// schema does not allow or one that occurs twice.
final class ContentControlDateCodec extends PropertyCodec<ContentControlDate> {
  /// The codec of `w:date`.
  const ContentControlDateCodec() : super('date');

  static final RegExp _form = RegExp(
    r'^([0-9]{4})-([0-9]{2})-([0-9]{2})'
    r'(?:T([0-9]{2}):([0-9]{2}):([0-9]{2})(?:\.[0-9]+)?)?'
    r'(?:Z|[+-][0-9]{2}:[0-9]{2})?$',
  );

  static const List<String> _children = <String>[
    'dateFormat',
    'lid',
    'storeMappedDataAs',
    'calendar',
  ];

  @override
  Set<String> get attributes => const <String>{'fullDate'};

  static DateTime? _parsed(String value) {
    final RegExpMatch? m = _form.firstMatch(value);
    if (m == null) return null;
    int field(int group) => int.parse(m.group(group) ?? '0');
    final DateTime date = DateTime.utc(
      field(1),
      field(2),
      field(3),
      field(4),
      field(5),
      field(6),
    );
    // DateTime carries a field out of range over to the next one.
    return date.month == field(2) &&
            date.day == field(3) &&
            date.hour == field(4) &&
            date.minute == field(5) &&
            date.second == field(6)
        ? date
        : null;
  }

  @override
  ContentControlDate? parse(PropertyElement e) {
    if (e.hasText) return null;
    final String? full = e.w('fullDate');
    final DateTime? date = full == null ? null : _parsed(full);
    if (full != null && date == null) return null;
    final Map<String, String> values = <String, String>{};
    for (final PropertyElement child in e.children) {
      final String? value = child.w('val');
      if (child.namespaceUri != Ns.w ||
          !_children.contains(child.localName) ||
          values.containsKey(child.localName) ||
          value == null ||
          !_plain(child)) {
        return null;
      }
      values[child.localName] = value;
    }
    return ContentControlDate(
      fullDate: date,
      format: values['dateFormat'],
      language: values['lid'],
      storeAs: values['storeMappedDataAs'],
      calendar: values['calendar'],
    );
  }

  @override
  void write(
    XmlWriter w,
    String prefix,
    ContentControlDate value,
    PropertyElement? asRead,
  ) {
    w.start('$prefix:$localName');
    final DateTime? d = value.fullDate;
    if (d != null) {
      String two(int n) => '$n'.padLeft(2, '0');
      w.attribute(
        '$prefix:fullDate',
        '${'${d.year}'.padLeft(4, '0')}-${two(d.month)}-${two(d.day)}'
            'T${two(d.hour)}:${two(d.minute)}:${two(d.second)}Z',
      );
    }
    final List<String?> values = <String?>[
      value.format,
      value.language,
      value.storeAs,
      value.calendar,
    ];
    for (int i = 0; i < _children.length; i++) {
      final String? v = values[i];
      if (v != null) {
        writeValElement(w, '$prefix:${_children[i]}', v, prefix: prefix);
      }
    }
    w.end();
  }
}

/// The character a check box shows in one of its states: `character`, a code
/// point in four hex digits as the file spells it, in `font`.
typedef ContentControlGlyph = ({String? character, String? font});

/// What a `w14:checkbox` holds.
final class ContentControlCheckBox {
  /// A check box that is [checked] or not, with its characters.
  const ContentControlCheckBox({
    required this.checked,
    this.checkedState,
    this.uncheckedState,
  });

  /// Whether the box is checked.
  final bool checked;

  /// `w14:checkedState`, or `null`.
  final ContentControlGlyph? checkedState;

  /// `w14:uncheckedState`, or `null`.
  final ContentControlGlyph? uncheckedState;

  @override
  bool operator ==(Object other) =>
      other is ContentControlCheckBox &&
      other.checked == checked &&
      other.checkedState == checkedState &&
      other.uncheckedState == uncheckedState;

  @override
  int get hashCode => Object.hash(checked, checkedState, uncheckedState);
}

/// The codec of `w14:checkbox`, whose children and attributes are in `w14:`
/// as well. Without a `w14:checked` the box is not checked.
final class ContentControlCheckBoxCodec
    extends PropertyCodec<ContentControlCheckBox> {
  /// The codec of `w14:checkbox`.
  const ContentControlCheckBoxCodec() : super('checkbox');

  @override
  Set<String> get attributes => const <String>{};

  @override
  ContentControlCheckBox? parse(PropertyElement e) {
    if (e.hasText) return null;
    final Map<String, PropertyElement> children = <String, PropertyElement>{};
    for (final PropertyElement child in e.children) {
      if (child.namespaceUri != Ns.w14 ||
          !const <String>{
            'checked',
            'checkedState',
            'uncheckedState',
          }.contains(child.localName) ||
          children.containsKey(child.localName) ||
          !_plain(child)) {
        return null;
      }
      children[child.localName] = child;
    }
    final PropertyElement? mark = children['checked'];
    final bool? checked = mark == null
        ? false
        : parseOnOff(mark.attributeIn(Ns.w14, 'val'));
    if (checked == null) return null;
    return ContentControlCheckBox(
      checked: checked,
      checkedState: _glyph(children['checkedState']),
      uncheckedState: _glyph(children['uncheckedState']),
    );
  }

  static ContentControlGlyph? _glyph(PropertyElement? e) => e == null
      ? null
      : (
          character: e.attributeIn(Ns.w14, 'val'),
          font: e.attributeIn(Ns.w14, 'font'),
        );

  @override
  void write(
    XmlWriter w,
    String prefix,
    ContentControlCheckBox value,
    PropertyElement? asRead,
  ) {
    void glyph(String name, ContentControlGlyph? glyph) {
      if (glyph == null) return;
      w.start('$prefix:$name');
      final (:String? character, :String? font) = glyph;
      if (character != null) {
        w.attribute('$prefix:val', scrubXmlText(character).text);
      }
      if (font != null) w.attribute('$prefix:font', scrubXmlText(font).text);
      w.end();
    }

    w.start('$prefix:$localName');
    writeValElement(
      w,
      '$prefix:checked',
      value.checked ? '1' : '0',
      prefix: prefix,
    );
    glyph('checkedState', value.checkedState);
    glyph('uncheckedState', value.uncheckedState);
    w.end();
  }
}

/// The schema of a content control's `w:sdtPr`.
const ContainerSchema contentControlPropertiesSchema = ContainerSchema(
  sdtPrOrder,
  codecs: <String, PropertyCodec<Object>>{
    'alias': TextValCodec('alias'),
    'tag': TextValCodec('tag'),
    'id': ContentControlIdCodec(),
    'lock': ContentControlLockCodec(),
    'showingPlcHdr': OnOffCodec('showingPlcHdr'),
    'dataBinding': PresenceCodec('dataBinding'),
    'equation': PresenceCodec('equation'),
    'comboBox': ContentControlListCodec('comboBox'),
    'date': ContentControlDateCodec(),
    'dropDownList': ContentControlListCodec('dropDownList'),
    'picture': PresenceCodec('picture'),
    'richText': PresenceCodec('richText'),
    'text': PlainTextKindCodec(),
    'citation': PresenceCodec('citation'),
    'group': PresenceCodec('group'),
    'bibliography': PresenceCodec('bibliography'),
  },
  extensions: <String, ExtensionChild>{
    'w15:dataBinding': ExtensionChild(
      Ns.w15,
      PresenceCodec('dataBinding'),
      place: 'dataBinding',
    ),
    'w14:checkbox': ExtensionChild(
      Ns.w14,
      ContentControlCheckBoxCodec(),
      place: 'bibliography',
    ),
    'w15:repeatingSection': ExtensionChild(
      Ns.w15,
      PresenceCodec('repeatingSection'),
      place: 'bibliography',
    ),
    'w15:repeatingSectionItem': ExtensionChild(
      Ns.w15,
      PresenceCodec('repeatingSectionItem'),
      place: 'bibliography',
    ),
  },
);

/// The kind each kind element of [contentControlPropertiesSchema] names, by
/// the element's name there.
const Map<String, DocxContentControlType> contentControlKinds =
    <String, DocxContentControlType>{
      'equation': DocxContentControlType.equation,
      'comboBox': DocxContentControlType.comboBox,
      'date': DocxContentControlType.date,
      'docPartObj': DocxContentControlType.docPart,
      'docPartList': DocxContentControlType.docPart,
      'dropDownList': DocxContentControlType.dropDownList,
      'picture': DocxContentControlType.picture,
      'richText': DocxContentControlType.richText,
      'text': DocxContentControlType.plainText,
      'citation': DocxContentControlType.citation,
      'group': DocxContentControlType.group,
      'bibliography': DocxContentControlType.bibliography,
      'w14:checkbox': DocxContentControlType.checkBox,
      'w15:repeatingSection': DocxContentControlType.repeatingSection,
      'w15:repeatingSectionItem': DocxContentControlType.repeatingSectionItem,
    };

/// Whether [properties], a `w:sdtPr` as read, holds an element that may name
/// a kind this library does not know: one in `w:` the schema lacks, or
/// `w14:entityPicker`. A child of another namespace says nothing of the kind
/// (`w15:color`, `w15:appearance`).
bool holdsUnknownKind(PropertyContainer properties) => properties.kept.any(
  (OpaqueXml xml) =>
      (xml.namespaceUri == Ns.w && !sdtPrOrder.contains(xml.localName)) ||
      (xml.namespaceUri == Ns.w14 && xml.localName == 'entityPicker'),
);
