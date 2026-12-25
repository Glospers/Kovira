import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kovira/data/auto_bill_service.dart';
import 'package:kovira/data/backup_service.dart';
import 'package:kovira/data/encryption_service.dart';
import 'package:kovira/models/bill_template.dart';
import 'package:kovira/models/income_source.dart';
import 'package:kovira/theme/accents.dart';
import 'package:kovira/theme/app_colors.dart';
import 'package:kovira/theme/palettes.dart';
import 'package:kovira/utils/app_info.dart';
import 'package:kovira/utils/bill_schedule.dart';
import 'package:kovira/utils/split_payment.dart';

BillTemplate bill({
  int id = 1,
  int amount = 1000,
  int sourceId = 1,
  BillCadence cadence = BillCadence.monthly,
  int payDay = 1,
  int payMinute = 540,
  DateTime? nextDue,
}) => BillTemplate(
  id: id,
  name: 'Bill $id',
  icon: '🧾',
  categoryId: 1,
  sourceId: sourceId,
  amount: amount,
  isFixed: true,
  cadence: cadence,
  autoPay: true,
  payDay: payDay,
  payMinute: payMinute,
  nextDue: nextDue,
);

double contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

void main() {
  test('the version shown in the app matches pubspec', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('version: $appVersion+'));
  });

  group('split payment', () {
    test('uses each account up before the next', () {
      expect(splitPayment(1000, [600, 300, 500]), [600, 300, 100]);
      expect(splitPayment(500, [600, 300]), [500, 0]);
    });
    test('leaves any shortfall on the last account', () {
      expect(splitPayment(1000, [600, 300]), [600, 400]);
      expect(splitPayment(1000, [600]), [1000]);
    });
    test('never takes from an overdrawn account', () {
      expect(splitPayment(1000, [-50, 2000]), [0, 1000]);
    });
  });

  group('bill schedule', () {
    test('today counts until the time has passed', () {
      final b = bill(payDay: 10);
      expect(
        nextBillDate(b, after: DateTime(2026, 3, 10, 8)),
        DateTime(2026, 3, 10, 9),
      );
      expect(
        nextBillDate(b, after: DateTime(2026, 3, 10, 9)),
        DateTime(2026, 4, 10, 9),
      );
    });
    test('the 31st falls back to the last day and then recovers', () {
      final b = bill(payDay: 31);
      final feb = nextBillDate(b, after: DateTime(2026, 1, 31, 10));
      expect(feb, DateTime(2026, 2, 28, 9));
      expect(nextBillDate(b, after: feb), DateTime(2026, 3, 31, 9));
      expect(
        nextBillDate(b, after: DateTime(2026, 12, 31, 9)),
        DateTime(2027, 1, 31, 9),
      );
    });
    test('weekly lands on the chosen weekday', () {
      final b = bill(cadence: BillCadence.weekly, payDay: DateTime.friday);
      final next = nextBillDate(b, after: DateTime(2026, 12, 25, 9));
      expect(next, DateTime(2027, 1, 1, 9));
      expect(next.weekday, DateTime.friday);
    });
  });

  group('planned bill notices', () {
    final now = DateTime(2026, 1, 1);
    IncomeSource source(int balance) => IncomeSource(
      id: 1,
      name: 'Main',
      icon: '💵',
      color: 0,
      balance: balance,
    );

    test('warns for the first payment the balance cannot cover', () {
      final notices = planAutoBills(
        [bill(nextDue: DateTime(2026, 2, 1, 9))],
        [source(1500)],
        now,
      );
      expect(notices.map((n) => n.urgent), [false, true]);
    });
    test('shares one balance between bills in date order', () {
      final notices = planAutoBills(
        [
          bill(id: 1, payDay: 5, nextDue: DateTime(2026, 1, 5, 9)),
          bill(id: 2, payDay: 3, nextDue: DateTime(2026, 1, 3, 9)),
        ],
        [source(1000)],
        now,
      );
      expect(notices.first.title, contains('Bill 2'));
      expect(notices.first.urgent, isFalse);
      expect(notices[1].title, contains('Bill 1'));
      expect(notices[1].urgent, isTrue);
      expect(notices.map((n) => n.id).toSet().length, notices.length);
    });
  });

  group('backup files', () {
    const good = '{"version":2,"sources":[],"entries":[]}';
    test('are recognised by content', () {
      expect(BackupService.readBackup(good.codeUnits), good);
      final locked = EncryptionService.instance.encryptWithPassphrase(
        good,
        'pass',
      );
      expect(BackupService.readBackup(locked.codeUnits), locked);
      expect(
        EncryptionService.instance.decryptWithPassphrase(locked, 'pass'),
        good,
      );
    });
    test('turn away anything else', () {
      expect(BackupService.readBackup('{"a":1}'.codeUnits), isNull);
      expect(BackupService.readBackup('shopping list'.codeUnits), isNull);
      expect(BackupService.readBackup(<int>[]), isNull);
      expect(BackupService.readBackup([0xFF, 0xD8, 0xFF, 0xE0]), isNull);
    });
  });

  group('themes', () {
    test('have unique ids', () {
      expect(AppPalette.all.map((p) => p.id).toSet().length, 11);
      expect(AppPalette.byId('gone').id, 'kovira');
    });
    test('give every page a colour of its own', () {
      for (final palette in AppPalette.all) {
        for (final brightness in Brightness.values) {
          Accents.use(palette, brightness);
          final pages = {
            'records': PageColors.records,
            'budget': PageColors.budget,
            'sources': PageColors.accounts,
            'expenses': PageColors.dashboard,
            'bills': PageColors.bills,
            'tags': PageColors.categories,
            'goals': PageColors.goals,
          };
          for (final a in pages.entries) {
            for (final b in pages.entries.where((b) => b.key != a.key)) {
              final gap =
                  (a.value.r - b.value.r).abs() +
                  (a.value.g - b.value.g).abs() +
                  (a.value.b - b.value.b).abs();
              expect(
                gap,
                greaterThan(0.13),
                reason: '${palette.id} ${brightness.name}: ${a.key} ${b.key}',
              );
            }
          }
        }
      }
      Accents.use(AppPalette.kovira, Brightness.light);
    });
    for (final palette in AppPalette.all) {
      for (final s in [palette.light, palette.dark]) {
        test('${palette.name} ${s.brightness.name} is readable', () {
          for (final bg in [s.background, s.surface, s.raised]) {
            expect(contrast(s.text, bg), greaterThan(4.5), reason: 'text');
            expect(contrast(s.muted, bg), greaterThan(3), reason: 'muted');
          }
          if (palette.isKovira) return;
          expect(contrast(s.onPrimary, s.primary), greaterThan(3.4));
          for (final (name, c) in [
            ('red', s.red),
            ('green', s.green),
            ('blue', s.blue),
            ('primary', s.primary),
          ]) {
            expect(contrast(c, s.raised), greaterThan(2.8), reason: name);
          }
        });
      }
    }
  });
}
