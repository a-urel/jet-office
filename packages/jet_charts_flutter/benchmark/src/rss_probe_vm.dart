/// The VM's resident set size probe.
library;

import 'dart:io' show ProcessInfo;

/// The current resident set size of this process, in bytes.
int? currentRss() => ProcessInfo.currentRss;
