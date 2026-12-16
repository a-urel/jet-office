/// How much a package, its media and its drawings are walked: a count the
/// tests read to prove that adding the next object does not walk all the
/// others.
///
/// Not ported from Quds; written for jet_office.
///
/// No test may fail on time, so the tests of adding many pictures count the
/// entries visited instead. Every walk over the parts of a package, over a
/// media index, over the relationships of a part or over the entries of a
/// drawing that an addition could cause adds to [visits].
library;

/// The entries visited by walks since the program started, or since a test
/// set it back to 0. Nothing in the library reads it.
int visits = 0;
