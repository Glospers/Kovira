import 'ledger_entry.dart';

typedef DueKey = ({int categoryId, String normalizedName});

class DueGroup {
  final List<LedgerEntry> entries;

  DueGroup(Iterable<LedgerEntry> entries)
    : entries = List.unmodifiable(
        entries.toList()..sort((a, b) {
          final byDate = a.date.compareTo(b.date);
          return byDate != 0 ? byDate : (a.id ?? 0).compareTo(b.id ?? 0);
        }),
      );

  static DueKey keyFor(LedgerEntry entry) => (
    categoryId: entry.categoryId,
    normalizedName: entry.name.trim().toLowerCase(),
  );

  static List<DueGroup> fromEntries(Iterable<LedgerEntry> entries) {
    final byKey = <DueKey, List<LedgerEntry>>{};
    for (final entry in entries) {
      if (entry.isDueExpense) {
        byKey.putIfAbsent(keyFor(entry), () => []).add(entry);
      }
    }
    return byKey.values.map(DueGroup.new).toList();
  }

  DueKey get key => keyFor(entries.first);
  String get name => entries.first.name;
  int get amount => entries.fold(0, (total, entry) => total + entry.amount);
  int get paidAmount =>
      entries.fold(0, (total, entry) => total + entry.paidAmount);
  int get remainingDue => entries.fold(0, (total, entry) {
    if (entry.status != 'due' || entry.remainingDue <= 0) return total;
    return total + entry.remainingDue;
  });

  Iterable<({LedgerEntry entry, int amount})> allocatePayment(
    int amount,
  ) sync* {
    var unallocated = amount;
    for (final entry in entries) {
      if (unallocated <= 0) break;
      if (entry.status != 'due' || entry.remainingDue <= 0) continue;
      final portion = unallocated.clamp(0, entry.remainingDue);
      yield (entry: entry, amount: portion);
      unallocated -= portion;
    }
  }
}

class DueMonthSummary {
  final DueGroup group;
  final int recorded;
  final int carriedOver;
  final int paid;

  DueMonthSummary._({
    required this.group,
    required this.recorded,
    required this.carriedOver,
    required this.paid,
  });

  factory DueMonthSummary.forPeriod(
    DueGroup group, {
    required DateTime start,
    required DateTime end,
    required Map<int, int> paidByEntry,
  }) {
    var recorded = 0;
    var carry = 0;
    var cleared = 0;
    for (final entry in group.entries) {
      if (entry.date.isBefore(start)) {
        if (entry.status == 'due' && entry.remainingDue > 0) {
          carry += entry.remainingDue;
        }
      } else if (entry.date.isBefore(end)) {
        recorded += entry.amount;
      }
      cleared += paidByEntry[entry.id] ?? 0;
    }
    return DueMonthSummary._(
      group: group,
      recorded: recorded,
      carriedOver: carry,
      paid: cleared,
    );
  }
}

class DuePayment {
  final int dueId;
  final int sourceId;
  final int amount;
  final DateTime date;

  DuePayment.fromMap(Map<String, Object?> row)
    : dueId = row['dueId'] as int,
      sourceId = row['sourceId'] as int,
      amount = row['amount'] as int,
      date = DateTime.parse(row['date'] as String);
}
