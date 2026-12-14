/// The browser's stub of the resident set size probe: a browser gives none.
library;

/// Always `null`: a browser does not report a resident set size.
int? currentRss() => null;
