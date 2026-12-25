import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/bill_template.dart';
import '../models/income_source.dart';
import '../utils/bill_schedule.dart';
import '../utils/currency_symbol.dart';
import '../utils/money_input.dart';
import 'database_helper.dart';
import 'notification_service.dart';

/// Records automatic bills when they fall due.
///
/// Bills that came due while the app was closed are caught up on the next
/// launch and dated when they were due. A bill the account cannot cover is
/// never charged; it waits in [needsAttention] until someone sorts it out.
class AutoBillService {
  AutoBillService._();
  static final AutoBillService instance = AutoBillService._();

  final ValueNotifier<List<BillTemplate>> needsAttention =
      ValueNotifier<List<BillTemplate>>(const []);

  /// Called with the bills that were just recorded.
  void Function(List<BillTemplate> paid)? onPaid;

  Timer? _next;
  Timer? _debounce;
  Future<void>? _running;
  bool _again = false;
  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;
    DatabaseHelper.revision.addListener(_onLedgerChanged);
    run();
  }

  void stop() {
    _started = false;
    DatabaseHelper.revision.removeListener(_onLedgerChanged);
    _next?.cancel();
    _debounce?.cancel();
  }

  void _onLedgerChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), run);
  }

  /// Safe to call at any time; overlapping calls share one pass.
  Future<void> run() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = _runAll().whenComplete(() => _running = null);
  }

  Future<void> _runAll() async {
    do {
      _again = false;
      await _runOnce();
    } while (_again);
  }

  Future<void> _runOnce() async {
    final db = DatabaseHelper.instance;
    final now = DateTime.now();
    final paid = <BillTemplate>[];

    // Oldest first, so a shared account is spent in the order bills fell due.
    final stuck = <int>{};
    while (true) {
      final due =
          (await db.getBillTemplates())
              .where((b) => _isDue(b, now) && !stuck.contains(b.id))
              .toList()
            ..sort((a, b) => a.nextDue!.compareTo(b.nextDue!));
      if (due.isEmpty) break;
      if (await db.payAutoBill(due.first)) {
        paid.add(due.first);
      } else {
        stuck.add(due.first.id!);
      }
    }

    final bills = await db.getBillTemplates();
    needsAttention.value = bills.where((b) => _isDue(b, now)).toList();
    final sources = await db.getActiveSources();
    _wakeForNext(bills, now);
    await _planNotifications(bills, sources, now);
    if (paid.isNotEmpty) onPaid?.call(paid);
  }

  static bool _isDue(BillTemplate b, DateTime now) =>
      b.autoPay && b.nextDue != null && !b.nextDue!.isAfter(now);

  void _wakeForNext(List<BillTemplate> bills, DateTime now) {
    _next?.cancel();
    final upcoming =
        bills
            .where((b) => b.autoPay && b.nextDue != null)
            .map((b) => b.nextDue!)
            .where((d) => d.isAfter(now))
            .toList()
          ..sort();
    if (upcoming.isEmpty || !_started) return;
    final wait = upcoming.first.difference(now) + const Duration(seconds: 1);
    const longest = Duration(hours: 12);
    _next = Timer(wait > longest ? longest : wait, run);
  }

  /// Balances only change inside the app, so the outcome of upcoming bills is
  /// known in advance and the right message can be scheduled for each.
  Future<void> _planNotifications(
    List<BillTemplate> bills,
    List<IncomeSource> sources,
    DateTime now,
  ) async {
    final planned = planAutoBills(bills, sources, now);
    try {
      await NotificationService.instance.replaceBillNotifications(planned);
    } catch (e) {
      debugPrint('Bill notifications were not scheduled: $e');
    }
  }
}

class PlannedBillNotice {
  final int id;
  final DateTime when;
  final String title;
  final String body;
  final bool urgent;

  const PlannedBillNotice({
    required this.id,
    required this.when,
    required this.title,
    required this.body,
    required this.urgent,
  });
}

const _occurrencesAhead = 3;

@visibleForTesting
int billNoticeId(int billId, int occurrence) =>
    NotificationService.billIdOffset + billId * _occurrencesAhead + occurrence;

/// Works through the coming occurrences in date order, spending from a copy
/// of the balances to tell which ones will not be covered.
List<PlannedBillNotice> planAutoBills(
  List<BillTemplate> bills,
  List<IncomeSource> sources,
  DateTime now,
) {
  final balances = {for (final s in sources) s.id!: s.balance};
  final names = {for (final s in sources) s.id!: s.name};
  final blocked = <int>{};
  final queue = <({BillTemplate bill, DateTime when, int index})>[];

  for (final bill in bills) {
    if (!bill.autoPay || bill.id == null || bill.nextDue == null) continue;
    if (!bill.nextDue!.isAfter(now)) {
      blocked.add(bill.id!);
      continue;
    }
    var when = bill.nextDue!;
    for (var i = 0; i < _occurrencesAhead; i++) {
      queue.add((bill: bill, when: when, index: i));
      when = nextBillDate(bill, after: when);
    }
  }
  queue.sort((a, b) => a.when.compareTo(b.when));

  final notices = <PlannedBillNotice>[];
  for (final item in queue) {
    final bill = item.bill;
    if (blocked.contains(bill.id)) continue;
    final amount = '${deviceCurrencySymbolStatic()}${formatMoney(bill.amount)}';
    final balance = balances[bill.sourceId];
    final covered = balance != null && balance >= bill.amount;
    if (covered) {
      balances[bill.sourceId] = balance - bill.amount;
    } else {
      blocked.add(bill.id!);
    }
    notices.add(
      PlannedBillNotice(
        id: billNoticeId(bill.id!, item.index),
        when: item.when,
        title: covered
            ? '${bill.icon} ${bill.name} paid automatically'
            : '⚠️ ${bill.name} could not be paid',
        body: covered
            ? '$amount from ${names[bill.sourceId]}'
            : balance == null
            ? 'Its account is gone. Open Kovira to choose another one.'
            : '${names[bill.sourceId]} does not have $amount. '
                  'Open Kovira to sort it out.',
        urgent: !covered,
      ),
    );
  }
  return notices;
}
