// Tests for `wordDatePicture`: the date pictures of merge fields and date
// controls as Excel format codes. Pure Dart, so it runs on the web too.
import 'package:jet_office/src/docx/date_picture.dart';
import 'package:test/test.dart';

void main() {
  test('a picture becomes the Excel code that shows the same', () {
    for (final (String picture, String code) in <(String, String)>[
      ('dd.MM.yyyy', 'dd.mm.yyyy'),
      ('d MMMM yyyy dddd', 'd mmmm yyyy dddd'),
      ('d/M/yy', 'd/m/yy'),
      ('y', 'yy'),
      ('yyy', 'yyyy'),
      ('HH:mm:ss', 'hh:mm:ss'),
      ('h:mm am/pm', 'h:mm AM/PM'),
      ('h:mm AM/PM', 'h:mm AM/PM'),
      ("d 'of' MMMM", 'd "of" mmmm'),
      ("d 'open", 'd "open"'),
      ('', ''),
    ]) {
      expect(wordDatePicture(picture), code, reason: picture);
    }
  });

  test('a picture Excel cannot express gives null', () {
    for (final String picture in <String>[
      'dd w',
      'ddddd',
      'MMMMM',
      'yyyyy',
      'HHH',
      'hhh am/pm',
      'mmm',
      'h:mm',
      'HH:mm am/pm',
      'd_M',
      'd ç',
      "d 'a\"b'",
    ]) {
      expect(wordDatePicture(picture), isNull, reason: picture);
    }
  });
}
