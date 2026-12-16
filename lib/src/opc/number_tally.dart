/// The numbers held by the members of a group, with the highest of them at
/// hand.
///
/// Not ported from Quds; written for jet_office.
///
/// New parts and drawing objects take one above the highest number in use.
/// A [NumberTally] follows the members as they come and go, so the next
/// number does not walk them all.
library;

import 'visit_count.dart';

/// How many members hold each number.
final class NumberTally {
  final Map<int, int> _counts = <int, int>{};

  /// The highest number held; `null` when there is none or when the last
  /// member of the highest number left and nobody asked since.
  int? _highest;

  /// Counts a member that holds [number].
  void add(int number) {
    final int? highest = _highest;
    if (highest == null ? _counts.isEmpty : number > highest) {
      _highest = number;
    }
    _counts[number] = (_counts[number] ?? 0) + 1;
  }

  /// Takes back one [add] of [number].
  void remove(int number) {
    final int left = _counts[number]! - 1;
    if (left > 0) {
      _counts[number] = left;
      return;
    }
    _counts.remove(number);
    if (number == _highest) _highest = null;
  }

  /// The highest number held, or `null` for none. It walks the numbers only
  /// after the highest one left.
  int? get highest {
    if (_highest != null || _counts.isEmpty) return _highest;
    visits += _counts.length;
    return _highest = _counts.keys.reduce((int a, int b) => a > b ? a : b);
  }
}
