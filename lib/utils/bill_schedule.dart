import '../models/bill_template.dart';

/// The first time [bill] falls due strictly after [after].
///
/// Monthly bills set to a day the month does not have use its last day, and
/// go back to the chosen day the month after.
DateTime nextBillDate(BillTemplate bill, {required DateTime after}) {
  final hour = bill.payMinute ~/ 60;
  final minute = bill.payMinute % 60;

  if (bill.cadence == BillCadence.weekly) {
    final weekday = bill.payDay ?? DateTime.monday;
    final ahead = (weekday - after.weekday) % 7;
    final date = DateTime(
      after.year,
      after.month,
      after.day + ahead,
      hour,
      minute,
    );
    return date.isAfter(after)
        ? date
        : DateTime(date.year, date.month, date.day + 7, hour, minute);
  }

  DateTime inMonth(int month) {
    final lastDay = DateTime(after.year, month + 1, 0).day;
    final day = (bill.payDay ?? 1).clamp(1, lastDay);
    return DateTime(after.year, month, day, hour, minute);
  }

  final thisMonth = inMonth(after.month);
  return thisMonth.isAfter(after) ? thisMonth : inMonth(after.month + 1);
}
