/// Images the T3 templates and their data use: [stripedPng], by default a
/// 240 by 80 PNG large enough to see in Word, unlike the 4 by 2 `png4x2` of
/// the M4 fixtures.
///
/// Not ported from Quds; written for jet_office (decision 0024, T3). The PNG
/// is built by hand with `package:archive`'s pure-Dart zlib
/// ([ZLibEncoderWeb]), never the platform's, so its bytes are the same on the
/// VM and in a browser (decision 0006) and the fuzz corpora that hold it pin
/// one set of cases. It uses no `dart:io`. The archive rule covers `lib/`
/// only.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZLibEncoderWeb, getCrc32;

/// A PNG of [width] by [height] pixels (240 by 80 by default) of diagonal
/// stripes 15 pixels wide, of the colour [rgb] (dark blue, `0x1F3A68`, by
/// default) on white, with a solid band of it six pixels high at the top and
/// bottom: a stand-in logo, or a tall picture with the sides swapped.
/// Colour type 3 (a palette of two colours), bit depth 1, no interlace. A
/// new list every call, the same bytes every time for the same arguments.
Uint8List stripedPng([int width = 240, int height = 80, int rgb = 0x1F3A68]) {
  RangeError.checkValueInInterval(width, 1, 0x7FFFFFFF, 'width');
  RangeError.checkValueInInterval(height, 1, 0x7FFFFFFF, 'height');
  final int rowBytes = (width + 7) ~/ 8;
  final Uint8List raw = Uint8List((rowBytes + 1) * height);
  for (int y = 0; y < height; y++) {
    final int row = y * (rowBytes + 1);
    // Filter type 0 (None) for every scanline.
    raw[row] = 0;
    for (int x = 0; x < width; x++) {
      final bool band = y < 6 || y >= height - 6;
      final bool stripe = ((x + y) ~/ 15).isEven;
      if (band || stripe) {
        raw[row + 1 + x ~/ 8] |= 0x80 >> (x % 8);
      }
    }
  }
  final BytesBuilder out = BytesBuilder(copy: false)
    ..add(const <int>[137, 80, 78, 71, 13, 10, 26, 10]);
  void chunk(String type, List<int> data) {
    final List<int> typed = <int>[...ascii.encode(type), ...data];
    out
      ..add(_uint32(data.length))
      ..add(typed)
      ..add(_uint32(getCrc32(typed)));
  }

  chunk('IHDR', <int>[..._uint32(width), ..._uint32(height), 1, 3, 0, 0, 0]);
  // Palette index 1 (a set bit) is the stripe colour, index 0 white.
  chunk('PLTE', <int>[
    0xFF,
    0xFF,
    0xFF,
    (rgb >> 16) & 0xFF,
    (rgb >> 8) & 0xFF,
    rgb & 0xFF,
  ]);
  chunk('IDAT', const ZLibEncoderWeb().encodeBytes(raw, level: 9));
  chunk('IEND', const <int>[]);
  return out.toBytes();
}

/// [value] as four big-endian bytes.
List<int> _uint32(int value) => <int>[
  (value >> 24) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 8) & 0xFF,
  value & 0xFF,
];
