/// Test helper: builds ZIP archives in memory and patches their headers, to
/// feed the reader well-formed, lying and broken packages.
library;

import 'dart:typed_data';

import 'package:archive/archive.dart';

/// The local file header signature, `PK\x03\x04`.
const int _localSignature = 0x04034b50;

/// The central directory file header signature, `PK\x01\x02`.
const int _centralSignature = 0x02014b50;

/// The end of central directory record signature, `PK\x05\x06`.
const int _endSignature = 0x06054b50;

/// A ZIP archive holding [entries], in map order.
///
/// Entries are deflated, or stored uncompressed when [store] is true (so a
/// test can find and change an entry's bytes in the archive). Every entry
/// is stamped 1980-01-01 00:00, so equal input gives equal bytes.
Uint8List buildZip(Map<String, List<int>> entries, {bool store = false}) =>
    buildZipOrdered(<(String, List<int>)>[
      for (final MapEntry<String, List<int>> entry in entries.entries)
        (entry.key, entry.value),
    ], store: store);

/// A ZIP archive holding [entries], each a name and its bytes, in list
/// order, as a producer that writes `[Content_Types].xml` last does.
///
/// Entries are deflated, or stored uncompressed when [store] is true. Every
/// entry is stamped 1980-01-01 00:00, so equal input gives equal bytes.
Uint8List buildZipOrdered(
  List<(String, List<int>)> entries, {
  bool store = false,
}) {
  final Archive archive = Archive();
  for (final (String name, List<int> bytes) in entries) {
    final ArchiveFile file = ArchiveFile.bytes(name, bytes);
    if (store) file.compression = CompressionType.none;
    archive.addFile(file);
  }
  return _fixUnixTimes(ZipEncoder().encodeBytes(archive, modified: _fixedTime));
}

/// The modification time of every entry [buildZipOrdered] writes, so equal
/// input gives equal bytes. Local wall-clock fields are what a DOS
/// timestamp stores, so its fields do not depend on the time zone.
final DateTime _fixedTime = DateTime(1980);

/// [zip] with the Unix time of every extended timestamp field (`0x5455`) in
/// its central directory set to 1980-01-01 00:00 UTC.
///
/// archive 4.6 adds that field to each central header, from the same local
/// `DateTime` as the DOS fields, so its seconds depend on the time zone.
/// Fixed, the bytes are equal on every machine, which the fuzz corpus's
/// pinned checksums need. Only the headers of the central directory the end
/// record names are patched, one after another, so a stored entry that is
/// itself a ZIP (a DOCX chart's embedded workbook) is left as it is.
Uint8List _fixUnixTimes(Uint8List zip) {
  final ByteData d = ByteData.sublistView(zip);
  int endAt = -1;
  for (int i = zip.length - 22; i >= 0; i--) {
    if (d.getUint32(i, Endian.little) == _endSignature) {
      endAt = i;
      break;
    }
  }
  if (endAt < 0) return zip;
  final int count = d.getUint16(endAt + 10, Endian.little);
  int i = d.getUint32(endAt + 16, Endian.little);
  for (int n = 0; n < count && i + 46 <= zip.length; n++) {
    if (d.getUint32(i, Endian.little) != _centralSignature) break;
    final int nameLength = d.getUint16(i + 28, Endian.little);
    final int extraLength = d.getUint16(i + 30, Endian.little);
    final int commentLength = d.getUint16(i + 32, Endian.little);
    int at = i + 46 + nameLength;
    final int end = at + extraLength;
    while (at + 4 <= end) {
      final int id = d.getUint16(at, Endian.little);
      final int size = d.getUint16(at + 2, Endian.little);
      // Flags byte, then the modification time.
      if (id == 0x5455 && size >= 5 && d.getUint8(at + 4) & 1 != 0) {
        d.setUint32(at + 5, _unix1980, Endian.little);
      }
      at += 4 + size;
    }
    i = end + commentLength;
  }
  return zip;
}

/// 1980-01-01 00:00 UTC in Unix seconds.
const int _unix1980 = 315532800;

/// A copy of [zip] in which [entry] declares an uncompressed size of [size],
/// in both its local header and its central directory header.
///
/// Throws a [StateError] when [entry] is not in [zip].
Uint8List patchDeclaredSize(Uint8List zip, String entry, int size) {
  final Uint8List out = Uint8List.fromList(zip);
  final ByteData data = ByteData.sublistView(out);
  int patched = 0;
  for (final ({int offset, bool central}) header in _headersOf(out, entry)) {
    // Local header: size at 22. Central header: size at 24.
    final int field = header.offset + (header.central ? 24 : 22);
    data.setUint32(field, size, Endian.little);
    patched++;
  }
  if (patched == 0) throw StateError('No entry "$entry" in the archive.');
  return out;
}

/// A copy of [zip] in which [entry] has the general purpose flag bits
/// [flags] set, in both its local header and its central directory header.
///
/// Bit 0 marks an encrypted entry. Throws a [StateError] when [entry] is not
/// in [zip].
Uint8List patchFlags(Uint8List zip, String entry, int flags) {
  final Uint8List out = Uint8List.fromList(zip);
  final ByteData data = ByteData.sublistView(out);
  int patched = 0;
  for (final ({int offset, bool central}) header in _headersOf(out, entry)) {
    // Local header: flags at 6. Central header: flags at 8.
    final int field = header.offset + (header.central ? 8 : 6);
    data.setUint16(
      field,
      data.getUint16(field, Endian.little) | flags,
      Endian.little,
    );
    patched++;
  }
  if (patched == 0) throw StateError('No entry "$entry" in the archive.');
  return out;
}

/// A copy of [zip] in which the central directory header of [entry] takes
/// its uncompressed size from a Zip64 extended information field.
///
/// The 32-bit size becomes `0xFFFFFFFF` and a Zip64 field (id 1) holding
/// the 64-bit size `high << 32 | low` is appended to the header's extra
/// field. [low] and [high] are unsigned 32-bit halves, so the helper stays
/// exact on the web; a [high] of `0x80000000` or more is what a reader
/// building a 64-bit int sees as negative. Throws a [StateError] when
/// [entry] is not in [zip].
Uint8List patchZip64Size(
  Uint8List zip,
  String entry, {
  required int low,
  required int high,
}) {
  final ({int offset, bool central}) header = _headersOf(zip, entry).firstWhere(
    (({int offset, bool central}) h) => h.central,
    orElse: () => throw StateError('No entry "$entry" in the archive.'),
  );
  final ByteData data = ByteData.sublistView(zip);
  final int nameLength = data.getUint16(header.offset + 28, Endian.little);
  final int extraLength = data.getUint16(header.offset + 30, Endian.little);
  final int insertAt = header.offset + 46 + nameLength + extraLength;
  final Uint8List field = Uint8List(12);
  final ByteData fieldData = ByteData.sublistView(field)
    ..setUint16(0, 1, Endian.little)
    ..setUint16(2, 8, Endian.little)
    ..setUint32(4, low, Endian.little)
    ..setUint32(8, high, Endian.little);
  assert(fieldData.lengthInBytes == 12);
  final Uint8List out = Uint8List(zip.length + field.length)
    ..setRange(0, insertAt, zip)
    ..setRange(insertAt, insertAt + field.length, field)
    ..setRange(
      insertAt + field.length,
      zip.length + field.length,
      zip,
      insertAt,
    );
  final ByteData outData = ByteData.sublistView(out)
    ..setUint32(header.offset + 24, 0xFFFFFFFF, Endian.little)
    ..setUint16(header.offset + 30, extraLength + field.length, Endian.little);
  // The end of central directory record: its directory size grows too.
  for (int i = out.length - 22; i >= 0; i--) {
    if (outData.getUint32(i, Endian.little) == _endSignature) {
      final int size = outData.getUint32(i + 12, Endian.little);
      outData.setUint32(i + 12, size + field.length, Endian.little);
      return out;
    }
  }
  throw StateError('The archive has no end of central directory record.');
}

/// The local and central directory headers of [zip] that name [entry].
///
/// Scans for header signatures and checks the name at each, which is enough
/// for archives this file builds.
Iterable<({int offset, bool central})> _headersOf(
  Uint8List zip,
  String entry,
) sync* {
  final ByteData data = ByteData.sublistView(zip);
  final List<int> name = entry.codeUnits;
  for (int i = 0; i + 46 <= zip.length; i++) {
    final int signature = data.getUint32(i, Endian.little);
    final bool central = signature == _centralSignature;
    if (!central && signature != _localSignature) continue;
    final int nameLength = data.getUint16(
      i + (central ? 28 : 26),
      Endian.little,
    );
    final int nameStart = i + (central ? 46 : 30);
    if (nameLength != name.length || nameStart + nameLength > zip.length) {
      continue;
    }
    bool same = true;
    for (int k = 0; k < nameLength; k++) {
      if (zip[nameStart + k] != name[k]) {
        same = false;
        break;
      }
    }
    if (same) yield (offset: i, central: central);
  }
}
