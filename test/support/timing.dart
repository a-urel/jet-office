/// Test helpers: a hang bound and a check of linear time that a slow or busy
/// machine does not trip, as a single timed run would.
library;

/// The shortest run of a case that took [first], over [bound], when every
/// rerun of [body] is over [bound] too, or null when one stays within it.
///
/// [body] runs up to `attempts - 1` more times, and only after a first run
/// over [bound]; it must catch what the case may throw. A busy machine can
/// slow one run several times over, while a case that is truly slow is slow
/// in every run, so a hang is reported only when no run is within [bound].
Duration? confirmedHang(
  Duration first,
  void Function() body, {
  Duration bound = const Duration(seconds: 5),
  int attempts = 3,
}) {
  Duration shortest = first;
  for (int attempt = 1; shortest > bound; attempt++) {
    if (attempt == attempts) return shortest;
    final Stopwatch watch = Stopwatch()..start();
    body();
    watch.stop();
    if (watch.elapsed < shortest) shortest = watch.elapsed;
  }
  return null;
}

/// How many times longer [run] takes at size [large] than at size [small],
/// when that is more than [slack] times what linear work would take, or null
/// when it is not.
///
/// [run] does the work at a size and returns the time of the part to check.
/// Both sizes run on the same machine in the same minute, so a machine that
/// is slow or busy slows both and the growth stays what the work makes it,
/// where a limit in seconds would fail. At eight times the size linear work
/// grows about 8 times and quadratic work 64 times; the default [slack] puts
/// the bound at 20, so it reports a quadratic part once it makes the large
/// run about three times slower than linear work.
///
/// The shortest run of each size counts. The small size runs three times
/// first, as a first run that still compiles the code would hide a growth;
/// while the growth is over the bound, both sizes run again, up to [attempts]
/// large runs, as another process may have slowed only the large one.
double? superlinearGrowth(
  Duration Function(int size) run, {
  required int small,
  required int large,
  double slack = 2.5,
  int attempts = 3,
}) {
  int shortest(int size, int? before) {
    final int time = run(size).inMicroseconds;
    return before == null || time < before ? time : before;
  }

  int smallTime = shortest(small, shortest(small, null));
  int? largeTime;
  for (int attempt = 1; ; attempt++) {
    smallTime = shortest(small, smallTime);
    largeTime = shortest(large, largeTime);
    final double growth = largeTime / smallTime;
    if (growth <= slack * large / small) return null;
    if (attempt == attempts) return growth;
  }
}
