import 'dart:math';

/// Shares [total] across accounts in order, taking all each one has before
/// moving to the next. The last account covers whatever is left, even when
/// that is more than it holds.
List<int> splitPayment(int total, List<int> available) {
  final parts = <int>[];
  var left = total;
  for (var i = 0; i < available.length; i++) {
    final last = i == available.length - 1;
    final part = last ? left : min(left, max(available[i], 0));
    parts.add(part);
    left -= part;
  }
  return parts;
}
