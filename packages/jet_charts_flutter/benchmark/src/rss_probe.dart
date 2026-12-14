/// The resident set size of this process, where the platform gives one.
///
/// A Flutter copy of the root benchmark's VM memory probe
/// (`benchmark/src/memory_probe_vm.dart` at the repository root): this
/// package cannot import that file. The VM reads `ProcessInfo.currentRss`
/// from `dart:io`, behind a conditional export that the Chrome compile never
/// follows, where the stub reads `null`.
library;

export 'rss_probe_vm.dart' if (dart.library.js_interop) 'rss_probe_web.dart';
