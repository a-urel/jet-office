// Tests for `wordDatePicture`: the date pictures of merge fields and date
// controls as Excel format codes. Pure Dart, so it runs on the web too.
import 'package:jet_core/jet_core.dart';
import 'package:jet_office/src/docx/date_picture.dart';
import 'package:test/test.dart';

void main() {
  test('a picture becomes the Excel code that shows the same', () {
    for (final (String picture, String code) in <(String, String)>[
      ('dd.MM.yyyy', 'dd.mm.yyyy'),
      ('d MMMM yyyy dddd', 'd mmmm yyyy dddd'),
      ('d/M/yy', 'd"/"m"/"yy'),
      ("d'/'M", 'd"/"m'),
      ("d 'a/b' M/yy", 'd "a/b" m"/"yy'),
      ('d/M/yy h:mm am/pm', 'd"/"m"/"yy h:mm AM/PM'),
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

  test('a slash and a colon stay in every language', () {
    for (final FormatLocale locale in <FormatLocale>[
      FormatLocale.enUS,
      FormatLocale.deDE,
      FormatLocale.trTR,
    ]) {
      for (final (String picture, String shown) in <(String, String)>[
        ('dd/MM/yyyy', '05/03/2026'),
        ('dd.MM.yyyy', '05.03.2026'),
        ('yyyy-MM-dd', '2026-03-05'),
        ("dd'/'MM", '05/03'),
        ('HH:mm:ss', '14:07:09'),
        // Minutes beside a slash stay minutes.
        ('HH/mm/ss', '14/07/09'),
        ('dd/MM/yyyy HH:mm', '05/03/2026 14:07'),
      ]) {
        expect(
          NumberFormatter(locale: locale)
              .format(
                DateTime(2026, 3, 5, 14, 7, 9),
                numberFormat: wordDatePicture(picture),
              )
              .text,
          shown,
          reason: '$picture ${locale.lcid}',
        );
      }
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
