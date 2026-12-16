/// Word's date pictures, which a `MERGEFIELD`'s `\@` switch and a date
/// content control's `w:dateFormat` hold, as Excel format codes.
///
/// Not ported from Quds; written for jet_office (decision 0024). The number
/// format engine of `jet_core` shows a date by the code.
library;

/// Word's date picture [p], such as `d MMMM yyyy`, as an Excel code, or `null` when it has a part Excel
/// cannot express (an unknown letter, a 12-hour `h` without `am/pm`).
///
/// Its `/` is quoted in the code: Word shows a slash in every language, while
/// a bare one in an Excel code is the language's own separator, a dot in
/// Turkish and German.
String? wordDatePicture(String p) {
  final StringBuffer out = StringBuffer();
  final String lower = p.toLowerCase();
  final bool ampm = lower.contains('am/pm');
  bool hours24 = false;
  bool hours12 = false;
  int i = 0;
  while (i < p.length) {
    final String ch = p[i];
    if (ch == "'") {
      final int end = p.indexOf("'", i + 1);
      final String text = end < 0
          ? p.substring(i + 1)
          : p.substring(i + 1, end);
      if (text.contains('"')) return null;
      out.write('"$text"');
      i = end < 0 ? p.length : end + 1;
      continue;
    }
    if (lower.startsWith('am/pm', i)) {
      out.write('AM/PM');
      i += 5;
      continue;
    }
    if (ch == '/') {
      out.write('"/"');
      i++;
      continue;
    }
    if ('.,-: '.contains(ch)) {
      out.write(ch);
      i++;
      continue;
    }
    if (!RegExp(r'[A-Za-z]').hasMatch(ch)) return null;
    int j = i;
    while (j < p.length && p[j] == ch) {
      j++;
    }
    final int n = j - i;
    switch (ch) {
      case 'd':
        if (n > 4) return null;
        out.write('d' * n);
      case 'M':
        if (n > 4) return null;
        out.write('m' * n);
      case 'y':
        if (n > 4) return null;
        out.write(n <= 2 ? 'yy' : 'yyyy');
      case 'H':
        if (n > 2) return null;
        hours24 = true;
        out.write('h' * n);
      case 'h':
        if (n > 2) return null;
        hours12 = true;
        out.write('h' * n);
      case 'm' || 's':
        if (n > 2) return null;
        out.write(ch * n);
      default:
        return null;
    }
    i = j;
  }
  if (hours12 && !ampm) return null;
  if (hours24 && ampm) return null;
  return out.toString();
}
