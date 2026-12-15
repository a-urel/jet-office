import 'package:test/test.dart';

import 'timing.dart';

/// Holds the thread for [duration], so a run takes at least that long.
void _busy(Duration duration) {
  final Stopwatch watch = Stopwatch()..start();
  while (watch.elapsed < duration) {}
}

void main() {
  group('confirmedHang', () {
    const Duration bound = Duration(milliseconds: 20);

    test('is null when the first run is within the bound', () {
      int reruns = 0;
      expect(
        confirmedHang(Duration.zero, () => reruns++, bound: bound),
        isNull,
      );
      expect(reruns, 0);
    });

    test('is null when a rerun is within the bound', () {
      int reruns = 0;
      expect(
        confirmedHang(const Duration(seconds: 1), () => reruns++, bound: bound),
        isNull,
      );
      expect(reruns, 1);
    });

    test('is the shortest run when every run is over the bound', () {
      int reruns = 0;
      final Duration? hang = confirmedHang(const Duration(seconds: 1), () {
        reruns++;
        _busy(const Duration(milliseconds: 30));
      }, bound: bound);
      expect(reruns, 2);
      expect(hang, isNotNull);
      expect(hang! > bound, isTrue);
      expect(hang < const Duration(seconds: 1), isTrue);
    });
  });

  group('superlinearGrowth', () {
    // Runs that take what [cost] says on a machine whose slowdown changes
    // with every run, as another process takes and gives back the cores.
    ({double? growth, List<int> sizes}) measure(
      double Function(int size) cost, {
      List<double> slowdowns = const <double>[1],
    }) {
      final List<int> sizes = <int>[];
      final double? growth = superlinearGrowth(
        (int size) {
          final double slow = slowdowns[sizes.length % slowdowns.length];
          sizes.add(size);
          return Duration(microseconds: (cost(size) * slow).round());
        },
        small: 1000,
        large: 8000,
      );
      return (growth: growth, sizes: sizes);
    }

    test('is null for linear work, after one large run', () {
      final r = measure((int n) => 10.0 * n);
      expect(r.growth, isNull);
      expect(r.sizes, <int>[1000, 1000, 1000, 8000]);
    });

    test('is null for linear work however slow the machine is', () {
      expect(
        measure((int n) => 10.0 * n, slowdowns: <double>[50]).growth,
        isNull,
      );
    });

    test('is null when only some large runs are slowed', () {
      final r = measure(
        (int n) => 10.0 * n,
        slowdowns: <double>[1, 1, 1, 9, 1, 1],
      );
      expect(r.growth, isNull);
      expect(r.sizes, <int>[1000, 1000, 1000, 8000, 1000, 8000]);
    });

    test('is the growth of quadratic work', () {
      final r = measure((int n) => n * n / 100);
      expect(r.growth, closeTo(64, 0.1));
      expect(r.sizes.where((int n) => n == 8000), hasLength(3));
    });

    test('a slow first small run does not hide quadratic work', () {
      expect(
        measure(
          (int n) => n * n / 100,
          slowdowns: <double>[10, 1, 1, 1, 1, 1, 1, 1],
        ).growth,
        closeTo(64, 0.1),
      );
    });

    test('reports work a quadratic part makes four times slower', () {
      // Linear work of 1 per item, and a quadratic part that is three times
      // the linear one at the large size.
      expect(measure((int n) => n + 3 * n * n / 8000).growth, greaterThan(20));
    });
  });
}
