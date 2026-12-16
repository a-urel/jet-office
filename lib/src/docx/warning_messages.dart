/// Message copy for [DocxWarning]s in English, German and Turkish.
///
/// New in jet_office; not ported from Quds. [formatDocxWarning] switches
/// exhaustively over the warning code and the locale, so adding a code or a
/// locale does not compile until every combination has text.
library;

import '../common/locale.dart';
import 'warnings.dart';

/// The location list of [w] as a message suffix: its paths joined with `, `
/// in parentheses, with a leading space, followed by `, …` when [w] was
/// given more locations than it keeps. Empty when [w] names no location.
String _locationList(DocxWarning w) {
  if (w.locations.isEmpty) return '';
  final String joined = w.locations.join(', ');
  return locationsTruncated(w) ? ' ($joined, …)' : ' ($joined)';
}

/// The message for [w] in [locale].
///
/// Placeholders: the count, the part name (absolute, such as
/// `/word/document.xml`), the location list (up to ten paths, then `, …`,
/// left out when the warning names none) and the detail.
String formatDocxWarning(DocxWarning w, OfficeLocale locale) {
  final int count = w.count;
  final String part = w.part;
  final String locations = _locationList(w);
  final String detail = w.detail ?? '';
  // A repaired bookmark name's detail, after a colon; none when the
  // warning aggregated more names than it keeps.
  final String named = w.detail == null ? '' : ': $detail';
  return switch ((w.code, locale)) {
    (DocxWarningCode.invalidCharactersRemoved, OfficeLocale.en) =>
      count == 1
          ? '1 character that XML does not allow was removed from text in '
                '$part$locations.'
          : '$count characters that XML does not allow were removed from '
                'text in $part$locations.',
    (DocxWarningCode.invalidCharactersRemoved, OfficeLocale.de) =>
      count == 1
          ? '1 Zeichen, das XML nicht erlaubt, wurde aus dem Text in $part '
                'entfernt$locations.'
          : '$count Zeichen, die XML nicht erlaubt, wurden aus dem Text in '
                '$part entfernt$locations.',
    // Turkish keeps the noun singular after a numeral: "1 karakter",
    // "2 karakter".
    (DocxWarningCode.invalidCharactersRemoved, OfficeLocale.tr) =>
      "$part içindeki metinden XML'in izin vermediği $count karakter "
          'çıkarıldı$locations.',
    (DocxWarningCode.contentTypeMissing, OfficeLocale.en) =>
      '$part had no content type; it was read as $detail.',
    (DocxWarningCode.contentTypeMissing, OfficeLocale.de) =>
      'Für $part fehlte der Inhaltstyp; der Teil wurde als $detail gelesen.',
    (DocxWarningCode.contentTypeMissing, OfficeLocale.tr) =>
      '$part için içerik türü yoktu; $detail olarak okundu.',
    (DocxWarningCode.mainPartContentTypeUnexpected, OfficeLocale.en) =>
      'The main document $part has the content type $detail, which is not a '
          'Word document type; it was read as one.',
    (DocxWarningCode.mainPartContentTypeUnexpected, OfficeLocale.de) =>
      'Das Hauptdokument $part hat den Inhaltstyp $detail, der kein '
          'Word-Dokumenttyp ist; es wurde als Word-Dokument gelesen.',
    (DocxWarningCode.mainPartContentTypeUnexpected, OfficeLocale.tr) =>
      'Ana belge $part, Word belge türü olmayan $detail içerik türüne '
          'sahip; Word belgesi olarak okundu.',
    (DocxWarningCode.numberingNotFound, OfficeLocale.en) =>
      count == 1
          ? '1 paragraph in $part$locations belongs to the list $detail, '
                'which the document does not define; Word shows it without a '
                'number.'
          : '$count paragraphs in $part$locations belong to the list '
                '$detail, which the document does not define; Word shows them '
                'without a number.',
    (DocxWarningCode.numberingNotFound, OfficeLocale.de) =>
      count == 1
          ? '1 Absatz in $part$locations gehört zur Liste $detail, die das '
                'Dokument nicht definiert; Word zeigt ihn ohne Nummer.'
          : '$count Absätze in $part$locations gehören zur Liste $detail, '
                'die das Dokument nicht definiert; Word zeigt sie ohne Nummer.',
    // Turkish keeps the noun singular after a numeral: "2 paragraf".
    (DocxWarningCode.numberingNotFound, OfficeLocale.tr) =>
      count == 1
          ? '$part$locations içindeki 1 paragraf, belgenin tanımlamadığı '
                '$detail listesine ait; Word onu numarasız gösterir.'
          : '$part$locations içindeki $count paragraf, belgenin '
                'tanımlamadığı $detail listesine ait; Word bunları numarasız '
                'gösterir.',
    (DocxWarningCode.styleNotFound, OfficeLocale.en) =>
      count == 1
          ? '1 reference in $part$locations names the style $detail, which '
                'the document does not define; Word shows it in the default '
                'style.'
          : '$count references in $part$locations name the style $detail, '
                'which the document does not define; Word shows them in the '
                'default style.',
    (DocxWarningCode.styleNotFound, OfficeLocale.de) =>
      count == 1
          ? '1 Verweis in $part$locations nennt die Formatvorlage $detail, '
                'die das Dokument nicht definiert; Word zeigt ihn in der '
                'Standardformatvorlage.'
          : '$count Verweise in $part$locations nennen die Formatvorlage '
                '$detail, die das Dokument nicht definiert; Word zeigt sie in '
                'der Standardformatvorlage.',
    // Turkish keeps the noun singular after a numeral: "2 başvuru".
    (DocxWarningCode.styleNotFound, OfficeLocale.tr) =>
      count == 1
          ? '$part$locations içindeki 1 başvuru, belgenin tanımlamadığı '
                '$detail stilini adlandırıyor; Word onu varsayılan stilde '
                'gösterir.'
          : '$part$locations içindeki $count başvuru, belgenin '
                'tanımlamadığı $detail stilini adlandırıyor; Word bunları '
                'varsayılan stilde gösterir.',
    (DocxWarningCode.propertyValueInvalid, OfficeLocale.en) =>
      'Document property $detail in $part could not be read; it was kept as '
          'it is.',
    (DocxWarningCode.propertyValueInvalid, OfficeLocale.de) =>
      'Die Dokumenteigenschaft $detail in $part konnte nicht gelesen '
          'werden; sie wurde unverändert beibehalten.',
    (DocxWarningCode.propertyValueInvalid, OfficeLocale.tr) =>
      '$part içindeki $detail belge özelliği okunamadı; olduğu gibi '
          'korundu.',
    (DocxWarningCode.bookmarkNameRepaired, OfficeLocale.en) =>
      count == 1
          ? "A bookmark name in $part did not follow Word's rules and was "
                'repaired$named.'
          : "$count bookmark names in $part did not follow Word's rules and "
                'were repaired$named.',
    (DocxWarningCode.bookmarkNameRepaired, OfficeLocale.de) =>
      count == 1
          ? 'Ein Textmarkenname in $part entsprach nicht den Regeln von Word '
                'und wurde korrigiert$named.'
          : '$count Textmarkennamen in $part entsprachen nicht den Regeln '
                'von Word und wurden korrigiert$named.',
    // Turkish keeps the noun singular after a numeral: "2 yer işareti adı".
    (DocxWarningCode.bookmarkNameRepaired, OfficeLocale.tr) =>
      count == 1
          ? '$part içindeki bir yer işareti adı Word kurallarına uymuyordu ve '
                'düzeltildi$named.'
          : '$part içindeki $count yer işareti adı Word kurallarına '
                'uymuyordu ve düzeltildi$named.',
    (DocxWarningCode.templateValueMissing, OfficeLocale.en) =>
      'The data had no value for $detail in $part$locations.',
    (DocxWarningCode.templateValueMissing, OfficeLocale.de) =>
      'Die Daten enthielten keinen Wert für $detail in $part$locations.',
    (DocxWarningCode.templateValueMissing, OfficeLocale.tr) =>
      '$part$locations içindeki $detail için veride değer yoktu.',
    (DocxWarningCode.templateTagMalformed, OfficeLocale.en) =>
      '$detail in $part$locations is not a valid tag; it was left as text.',
    (DocxWarningCode.templateTagMalformed, OfficeLocale.de) =>
      '$detail in $part$locations ist kein gültiges Tag; es blieb als Text stehen.',
    (DocxWarningCode.templateTagMalformed, OfficeLocale.tr) =>
      '$part$locations içindeki $detail geçerli bir etiket değil; metin olarak bırakıldı.',
    (DocxWarningCode.templateSectionMalformed, OfficeLocale.en) =>
      'A section tag in $part$locations was left as written: it does not pair, nest or stand where a section can ($detail).',
    (DocxWarningCode.templateSectionMalformed, OfficeLocale.de) =>
      'Ein Abschnitts-Tag in $part$locations blieb unverändert: Es bildet kein Paar, ist falsch verschachtelt oder steht an einer Stelle, an der kein Abschnitt stehen kann ($detail).',
    (DocxWarningCode.templateSectionMalformed, OfficeLocale.tr) =>
      '$part$locations içindeki bir bölüm etiketi olduğu gibi bırakıldı: eşi yok, yanlış iç içe geçmiş ya da bölüm olamayacak bir yerde ($detail).',
    (DocxWarningCode.templateValueNotText, OfficeLocale.en) =>
      'The value for $detail in $part$locations is a list or a map, or a picture given to a merge field, not text; the tag or the field was left as written.',
    (DocxWarningCode.templateValueNotText, OfficeLocale.de) =>
      'Der Wert für $detail in $part$locations ist eine Liste oder eine Zuordnung oder ein Bild für ein Seriendruckfeld, kein Text; das Tag oder das Feld blieb unverändert.',
    (DocxWarningCode.templateValueNotText, OfficeLocale.tr) =>
      '$part$locations içindeki $detail için değer metin değil; bir liste, bir eşleme veya bir birleştirme alanına verilmiş bir resim; etiket ya da alan olduğu gibi bırakıldı.',
    (DocxWarningCode.templateValueNotPicture, OfficeLocale.en) =>
      'The value for $detail in $part$locations is not a usable picture (not a picture, not a PNG or a JPEG, or of a size that cannot be read or is too large); the placeholder picture or the tag was kept.',
    (DocxWarningCode.templateValueNotPicture, OfficeLocale.de) =>
      'Der Wert für $detail in $part$locations ist kein verwendbares Bild (kein Bild, kein PNG oder JPEG oder mit einer Größe, die nicht lesbar oder zu groß ist); das Platzhalterbild oder das Tag blieb erhalten.',
    (DocxWarningCode.templateValueNotPicture, OfficeLocale.tr) =>
      '$part$locations içindeki $detail için değer kullanılabilir bir resim değil (resim değil, PNG veya JPEG değil ya da boyutu okunamıyor veya çok büyük); yer tutucu resim veya etiket korundu.',
    (DocxWarningCode.templateFormatWarning, OfficeLocale.en) =>
      'The format code of $detail in $part$locations raised a warning from the number format engine.',
    (DocxWarningCode.templateFormatWarning, OfficeLocale.de) =>
      'Der Formatcode von $detail in $part$locations löste eine Warnung der Zahlenformat-Engine aus.',
    (DocxWarningCode.templateFormatWarning, OfficeLocale.tr) =>
      '$part$locations içindeki $detail biçim kodu, sayı biçimi motorundan bir uyarı verdi.',
    (DocxWarningCode.templateSwitchUnsupported, OfficeLocale.en) =>
      'A switch of $detail in $part$locations is not supported and was not applied.',
    (DocxWarningCode.templateSwitchUnsupported, OfficeLocale.de) =>
      'Ein Schalter von $detail in $part$locations wird nicht unterstützt und wurde nicht angewendet.',
    (DocxWarningCode.templateSwitchUnsupported, OfficeLocale.tr) =>
      '$part$locations içindeki $detail alanının bir anahtarı desteklenmiyor ve uygulanmadı.',
    (DocxWarningCode.templateFieldNotTyped, OfficeLocale.en) =>
      'The merge field $detail in $part$locations could not be filled where it stands (it is not kept as a field, or it is inside another field) and was left as it is.',
    (DocxWarningCode.templateFieldNotTyped, OfficeLocale.de) =>
      'Das Seriendruckfeld $detail in $part$locations kann an seiner Stelle nicht gefüllt werden (es liegt nicht als Feld vor oder steht in einem anderen Feld) und blieb unverändert.',
    (DocxWarningCode.templateFieldNotTyped, OfficeLocale.tr) =>
      '$part$locations içindeki $detail birleştirme alanı bulunduğu yerde doldurulamadı (alan olarak tutulmuyor ya da başka bir alanın içinde) ve olduğu gibi bırakıldı.',
    (DocxWarningCode.templateTagInRevision, OfficeLocale.en) =>
      '$detail in $part$locations lies inside a tracked change; it was left as written.',
    (DocxWarningCode.templateTagInRevision, OfficeLocale.de) =>
      '$detail in $part$locations liegt in einer Änderungsnachverfolgung; es blieb unverändert.',
    (DocxWarningCode.templateTagInRevision, OfficeLocale.tr) =>
      '$part$locations içindeki $detail izlenen bir değişikliğin içinde; olduğu gibi bırakıldı.',
    (DocxWarningCode.templateTagInContentControl, OfficeLocale.en) =>
      '$detail in $part$locations lies inside a content control; it was left as written.',
    (DocxWarningCode.templateTagInContentControl, OfficeLocale.de) =>
      '$detail in $part$locations liegt in einem Inhaltssteuerelement; es blieb unverändert.',
    (DocxWarningCode.templateTagInContentControl, OfficeLocale.tr) =>
      '$part$locations içindeki $detail bir içerik denetiminin içinde; olduğu gibi bırakıldı.',
    (DocxWarningCode.templateTagNotTyped, OfficeLocale.en) =>
      '$detail in $part$locations lies where the model keeps content opaque; it was left as written.',
    (DocxWarningCode.templateTagNotTyped, OfficeLocale.de) =>
      '$detail in $part$locations liegt in einem Bereich, den das Modell nicht auswertet; es blieb unverändert.',
    (DocxWarningCode.templateTagNotTyped, OfficeLocale.tr) =>
      '$part$locations içindeki $detail, modelin içeriği opak tuttuğu bir yerde; olduğu gibi bırakıldı.',
    (DocxWarningCode.templateRepeatDroppedAnnotation, OfficeLocale.en) =>
      'A comment, note reference or bookmark in the section $detail of $part$locations was kept in the first copy only.',
    (DocxWarningCode.templateRepeatDroppedAnnotation, OfficeLocale.de) =>
      'Ein Kommentar, Notizverweis oder eine Textmarke im Abschnitt $detail von $part$locations blieb nur in der ersten Kopie erhalten.',
    (DocxWarningCode.templateRepeatDroppedAnnotation, OfficeLocale.tr) =>
      '$part$locations içindeki $detail bölümündeki bir açıklama, not başvurusu veya yer işareti yalnızca ilk kopyada korundu.',
    (DocxWarningCode.templateRemovalDroppedAnnotation, OfficeLocale.en) =>
      'Half of a comment, note reference or bookmark was removed with the section $detail in $part$locations.',
    (DocxWarningCode.templateRemovalDroppedAnnotation, OfficeLocale.de) =>
      'Die Hälfte eines Kommentars, Notizverweises oder einer Textmarke wurde mit dem Abschnitt $detail in $part$locations entfernt.',
    (DocxWarningCode.templateRemovalDroppedAnnotation, OfficeLocale.tr) =>
      '$part$locations içindeki $detail bölümüyle birlikte bir açıklamanın, not başvurusunun veya yer işaretinin yarısı kaldırıldı.',
    (DocxWarningCode.templateLimitExceeded, OfficeLocale.en) =>
      "A limit of the fill was reached at $detail in $part$locations; the tag or section was left as written, a section's content shown once.",
    (DocxWarningCode.templateLimitExceeded, OfficeLocale.de) =>
      'Ein Grenzwert der Befüllung wurde bei $detail in $part$locations erreicht; das Tag oder der Abschnitt blieb unverändert, der Inhalt eines Abschnitts wurde einmal gezeigt.',
    (DocxWarningCode.templateLimitExceeded, OfficeLocale.tr) =>
      '$part$locations içindeki $detail için doldurmanın bir sınırına ulaşıldı; etiket ya da bölüm olduğu gibi bırakıldı, bölümün içeriği bir kez gösterildi.',
    (DocxWarningCode.chartInvalid, OfficeLocale.en) =>
      count == 1
          ? "A chart${w.detail == null ? '' : " named '$detail'"} in $part "
                'cannot be read; it is kept as written.'
          : "$count charts${w.detail == null ? '' : " named '$detail'"} in "
                '$part cannot be read; they are kept as written.',
    (DocxWarningCode.chartInvalid, OfficeLocale.de) =>
      count == 1
          ? 'Ein Diagramm${w.detail == null ? '' : ' namens „$detail“'} in '
                '$part kann nicht gelesen werden; es bleibt unverändert.'
          : '$count Diagramme${w.detail == null ? '' : ' namens „$detail“'} '
                'in $part können nicht gelesen werden; sie bleiben '
                'unverändert.',
    // Turkish keeps the noun singular after a numeral: "2 grafik".
    (DocxWarningCode.chartInvalid, OfficeLocale.tr) =>
      count == 1
          ? '$part içindeki '
                "${w.detail == null ? 'bir grafik' : '“$detail” adlı grafik'} "
                'okunamıyor; olduğu gibi korunuyor.'
          : '$part içindeki '
                "${w.detail == null ? '' : '“$detail” adlı '}$count grafik "
                'okunamıyor; olduğu gibi korunuyor.',
    (DocxWarningCode.chartValueOmitted, OfficeLocale.en) =>
      count == 1
          ? 'A value that is not a finite number was left out of the chart '
                "${w.detail == null ? '' : "'$detail' "}in $part$locations; "
                'the chart shows a gap there.'
          : '$count charts${w.detail == null ? '' : " named '$detail'"} in '
                '$part$locations hold values that are not finite numbers; '
                'they were left out, and the charts show gaps there.',
    (DocxWarningCode.chartValueOmitted, OfficeLocale.de) =>
      count == 1
          ? 'Ein Wert, der keine endliche Zahl ist, wurde im Diagramm '
                "${w.detail == null ? '' : '„$detail“ '}in $part$locations "
                'ausgelassen; das Diagramm zeigt dort eine Lücke.'
          : '$count Diagramme${w.detail == null ? '' : ' namens „$detail“'} '
                'in $part$locations enthalten Werte, die keine endlichen '
                'Zahlen sind; sie wurden ausgelassen, und die Diagramme '
                'zeigen dort Lücken.',
    // Turkish keeps the noun singular after a numeral: "2 grafik".
    (DocxWarningCode.chartValueOmitted, OfficeLocale.tr) =>
      count == 1
          ? '$part$locations içindeki '
                "${w.detail == null ? 'bir grafikte' : '“$detail” grafiğinde'} "
                'sonlu sayı olmayan bir değer dışarıda bırakıldı; grafik '
                'orada boşluk gösteriyor.'
          : '$part$locations içindeki '
                "${w.detail == null ? '' : '“$detail” adlı '}$count grafikte "
                'sonlu sayı olmayan değerler dışarıda bırakıldı; grafikler '
                'orada boşluk gösteriyor.',
    (DocxWarningCode.chartDataReplaced, OfficeLocale.en) =>
      count == 1
          ? "The embedded workbook of the chart${w.detail == null ? '' : " '$detail'"} "
                'in $part$locations could not be updated; a new one holding '
                "the chart's data was written, and the old one is kept."
          : 'The embedded workbooks of $count charts'
                "${w.detail == null ? '' : " named '$detail'"} in "
                '$part$locations could not be updated; new ones holding the '
                "charts' data were written, and the old ones are kept.",
    (DocxWarningCode.chartDataReplaced, OfficeLocale.de) =>
      count == 1
          ? 'Die eingebettete Arbeitsmappe des Diagramms'
                "${w.detail == null ? '' : ' „$detail“'} in $part$locations "
                'konnte nicht aktualisiert werden; eine neue mit den Daten '
                'des Diagramms wurde geschrieben, die alte bleibt erhalten.'
          : 'Die eingebetteten Arbeitsmappen von $count Diagrammen'
                "${w.detail == null ? '' : ' namens „$detail“'} in "
                '$part$locations konnten nicht aktualisiert werden; neue mit '
                'den Daten der Diagramme wurden geschrieben, die alten '
                'bleiben erhalten.',
    (DocxWarningCode.chartDataReplaced, OfficeLocale.tr) =>
      count == 1
          ? '$part$locations içindeki '
                "${w.detail == null ? 'bir grafiğin' : '“$detail” grafiğinin'} "
                'gömülü çalışma kitabı güncellenemedi; grafiğin verilerini '
                'tutan yeni bir çalışma kitabı yazıldı, eskisi korunuyor.'
          : '$part$locations içindeki '
                "${w.detail == null ? '' : '“$detail” adlı '}$count grafiğin "
                'gömülü çalışma kitapları güncellenemedi; grafiklerin '
                'verilerini tutan yenileri yazıldı, eskileri korunuyor.',
    (DocxWarningCode.contentControlBindingRemoved, OfficeLocale.en) =>
      count == 1
          ? "The content control${w.detail == null ? '' : " '$detail'"} in "
                '$part$locations was given content, so its binding to the '
                "document's custom XML was removed."
          : '$count content controls'
                "${w.detail == null ? '' : " named '$detail'"} in "
                '$part$locations were given content, so their bindings to '
                "the document's custom XML were removed.",
    (DocxWarningCode.contentControlBindingRemoved, OfficeLocale.de) =>
      count == 1
          ? "Das Inhaltssteuerelement${w.detail == null ? '' : ' „$detail“'} "
                'in $part$locations hat einen neuen Inhalt; seine Bindung an '
                'das benutzerdefinierte XML des Dokuments wurde entfernt.'
          : '$count Inhaltssteuerelemente'
                "${w.detail == null ? '' : ' namens „$detail“'} in "
                '$part$locations haben einen neuen Inhalt; ihre Bindungen an '
                'das benutzerdefinierte XML des Dokuments wurden entfernt.',
    // Turkish keeps the noun singular after a numeral: "2 içerik denetimi".
    (DocxWarningCode.contentControlBindingRemoved, OfficeLocale.tr) =>
      count == 1
          ? '$part$locations içindeki '
                "${w.detail == null ? 'bir' : '“$detail” adlı'} içerik "
                'denetimine yeni içerik verildi; belgenin özel XML verisine '
                'olan bağlantısı kaldırıldı.'
          : '$part$locations içindeki '
                "${w.detail == null ? '' : '“$detail” adlı '}$count içerik "
                'denetimine yeni içerik verildi; belgenin özel XML verisine '
                'olan bağlantıları kaldırıldı.',
    (DocxWarningCode.templateValueNotInList, OfficeLocale.en) =>
      'The value given for the template tag $detail in $part$locations is '
          "not an item of the content control's list; the control was left "
          'as it is.',
    (DocxWarningCode.templateValueNotInList, OfficeLocale.de) =>
      'Der Wert für das Vorlagen-Tag $detail in $part$locations ist kein '
          'Eintrag der Liste des Inhaltssteuerelements; das Steuerelement '
          'blieb unverändert.',
    (DocxWarningCode.templateValueNotInList, OfficeLocale.tr) =>
      '$part$locations içindeki $detail şablon etiketi için verilen değer '
          'içerik denetiminin listesinde yok; denetim olduğu gibi bırakıldı.',
    (DocxWarningCode.templateContentsNotUpdated, OfficeLocale.en) =>
      'The headings changed, but the entries of the table of contents '
          '$detail in $part could not be updated; they were left as they '
          'were. Update the table in Word.',
    (DocxWarningCode.templateContentsNotUpdated, OfficeLocale.de) =>
      'Die Überschriften wurden geändert, aber die Einträge des '
          'Inhaltsverzeichnisses $detail in $part konnten nicht aktualisiert '
          'werden; sie blieben unverändert. Aktualisieren Sie das '
          'Verzeichnis in Word.',
    (DocxWarningCode.templateContentsNotUpdated, OfficeLocale.tr) =>
      'Başlıklar değişti, ancak $part içindeki $detail içindekiler '
          'tablosunun girişleri güncellenemedi; olduğu gibi bırakıldı. '
          "Tabloyu Word'de güncelleştirin.",
  };
}
