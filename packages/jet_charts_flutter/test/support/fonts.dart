/// Loads the Roboto fonts the golden and font tests draw with.
///
/// It reads `test/fonts/` with `dart:io`, so only VM tests (`@TestOn('vm')`)
/// import it. The tests run from the package root.
library;

import 'dart:io';

import 'package:flutter/services.dart';

/// The families loaded so far in this test isolate.
final Set<String> _loaded = <String>{};

/// Registers `test/fonts/Roboto-Regular.ttf` and `Roboto-Bold.ttf` as the
/// family `Roboto`, once per test isolate.
Future<void> loadTestFonts() => loadTestFontAs('Roboto');

/// Registers `test/fonts/Roboto-Regular.ttf` and `Roboto-Bold.ttf` as the
/// family [family], once per test isolate and family.
///
/// A test that needs a font to arrive after a chart's first frame names a
/// family no other test loads, lays the chart out, then calls this: the
/// engine reports the change through `PaintingBinding.instance.systemFonts`,
/// as it does for a font an app loads at run time.
Future<void> loadTestFontAs(String family) async {
  if (_loaded.contains(family)) return;
  final FontLoader loader = FontLoader(family);
  for (final String name in <String>['Roboto-Regular.ttf', 'Roboto-Bold.ttf']) {
    final Uint8List bytes = File('test/fonts/$name').readAsBytesSync();
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
  _loaded.add(family);
}
