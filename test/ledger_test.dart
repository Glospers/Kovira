import 'package:flutter_test/flutter_test.dart';
import 'package:kovira/data/auto_bill_service.dart';
import 'package:kovira/data/database_helper.dart';
import 'package:kovira/models/bill_template.dart';
import 'package:kovira/models/ledger_entry.dart';

import 'support.dart';

void main() {
  final db = DatabaseHelper.instance;
  late int cash, bank;

  setUp(() async {
    await openTestLedger();
    cash = await addAccount('Cash', 50000);
    bank = await addAccount('Bank', 30000);
  });

  Future<int> balance(int id) async =>
      (await db.getAllSources()).firstWhere((s) => s.id == id).balance;

  LedgerEntry spend(int source, int amount, {String note = ''}) => LedgerEntry(
    type: 'expense',
    categoryId: 1,
    sourceId: source,
    amount: amount,
    name: 'Phone',
    date: DateTime(2026, 1, 5),
    note: note,
  );

  test('a split purchase takes each share from its own account', () async {
    await db.savePurchase([spend(cash, 50000), spend(bank, 10000)]);
    expect(await balance(cash), 0);
    expect(await balance(bank), 20000);
  });

  test('editing gives the old amount back first', () async {
    await db.savePurchase([spend(cash, 20000)]);
    final entries = (await db.getLedgerBackupData())['entries'] as List;
    final id = entries.last['id'] as int;
    await db.savePurchase([spend(bank, 5000)], replacing: id);
    expect(await balance(cash), 50000);
    expect(await balance(bank), 25000);
  });

  group('automatic bills', () {
    BillTemplate rent(DateTime due, {int amount = 20000}) => BillTemplate(
      name: 'Rent',
      icon: '🏠',
      categoryId: 1,
      sourceId: cash,
      amount: amount,
      isFixed: true,
      cadence: BillCadence.monthly,
      autoPay: true,
      payDay: due.day,
      payMinute: due.hour * 60 + due.minute,
      nextDue: due,
    );
    final now = DateTime.now();

    test('missed months are caught up, dated when due, until money runs '
        'out; then nothing is taken', () async {
      final due = DateTime(now.year, now.month - 3, 1, 9);
      await db.addBillTemplate(rent(due));
      await AutoBillService.instance.run();

      expect(await balance(cash), 10000);
      final paid = ((await db.getLedgerBackupData())['entries'] as List)
          .where((e) => e['name'] == 'Rent')
          .map((e) => DateTime.parse(e['date'] as String))
          .toList();
      expect(paid, [due, DateTime(now.year, now.month - 2, 1, 9)]);
      final stuck = AutoBillService.instance.needsAttention.value;
      expect(stuck.single.nextDue, DateTime(now.year, now.month - 1, 1, 9));

      // Running again must not charge twice.
      await AutoBillService.instance.run();
      expect(await balance(cash), 10000);
    });

    test('a stuck bill can be paid from another account or skipped', () async {
      final due = DateTime(now.year, now.month, now.day - 1, 9);
      await db.addBillTemplate(rent(due, amount: 30000));
      await db.savePurchase([spend(cash, 40000)]);
      await AutoBillService.instance.run();
      final stuck = AutoBillService.instance.needsAttention.value.single;

      expect(await db.payAutoBill(stuck), isFalse);
      expect(await db.payAutoBill(stuck, fromSourceId: bank), isTrue);
      expect(await balance(bank), 0);
      await AutoBillService.instance.run();
      expect(AutoBillService.instance.needsAttention.value, isEmpty);
      final next = (await db.getBillTemplates()).single;
      expect(next.nextDue!.isAfter(now), isTrue);
      expect(next.sourceId, cash);
    });

    test('money arriving lets the waiting bill through', () async {
      final due = DateTime(now.year, now.month, now.day - 1, 9);
      await db.addBillTemplate(rent(due, amount: 60000));
      await AutoBillService.instance.run();
      expect(AutoBillService.instance.needsAttention.value, hasLength(1));
      await db.addIncome(
        LedgerEntry(
          type: 'income',
          categoryId: 0,
          sourceId: cash,
          amount: 20000,
          name: 'Pay',
          date: now,
          note: 'December',
        ),
      );
      await AutoBillService.instance.run();
      expect(AutoBillService.instance.needsAttention.value, isEmpty);
      expect(await balance(cash), 10000);
    });
  });

  test('a restore brings back notes and bill schedules', () async {
    final due = DateTime(2030, 5, 31, 18, 30);
    await db.addBillTemplate(
      BillTemplate(
        name: 'Gym',
        icon: '🏋️',
        categoryId: 1,
        sourceId: bank,
        amount: 100,
        isFixed: true,
        cadence: BillCadence.monthly,
        autoPay: true,
        payDay: 31,
        payMinute: 1110,
        nextDue: due,
      ),
    );
    await db.savePurchase([spend(cash, 100, note: 'hello')]);
    final data = <String, dynamic>{
      ...await db.getLedgerBackupData(),
      'categories': (await db.getCategories()).map((c) => c.toMap()).toList(),
      'bills': (await db.getBillTemplates()).map((b) => b.toMap()).toList(),
    };
    await openTestLedger();
    await db.restoreFromBackup(data);
    final gym = (await db.getBillTemplates()).single;
    expect((gym.autoPay, gym.payDay, gym.nextDue), (true, 31, due));
    final entry = ((await db.getLedgerBackupData())['entries'] as List).single;
    expect(entry['note'], 'hello');
  });
}
