import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kovira/app.dart';
import 'package:kovira/data/database_helper.dart';
import 'package:kovira/data/settings_service.dart';
import 'package:kovira/models/goal.dart';
import 'package:kovira/models/ledger_entry.dart';
import 'package:kovira/screens/add_entry_screen.dart';
import 'package:kovira/screens/goals_screen.dart';
import 'package:kovira/screens/home_screen.dart';
import 'package:kovira/screens/income_sources_screen.dart';
import 'package:kovira/screens/records_screen.dart';
import 'package:kovira/theme/palettes.dart';
import 'package:kovira/widgets/app_message.dart';
import 'package:kovira/widgets/currency_picker.dart';

import 'support.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(loadRealFont);
  tearDown(() {
    themeModeNotifier.value = ThemeMode.system;
    paletteNotifier.value = AppPalette.all.first;
  });

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  test('every message uses the shared pill', () {
    final others = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => !f.path.endsWith('app_message.dart'))
        .where((f) => f.readAsStringSync().contains('SnackBar('))
        .map((f) => f.path);
    expect(others, isEmpty);
  });

  testWidgets('messages, dialogs and sheets keep the theme colours', (
    tester,
  ) async {
    phone(tester);
    await openTestLedger();
    await tester.pumpWidget(const KoviraApp());
    await settle(tester);
    for (final palette in AppPalette.all) {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        paletteNotifier.value = palette;
        themeModeNotifier.value = mode;
        await settle(tester);
        final context = tester.element(find.byType(HomeScreen));
        final colors = Theme.of(context).colorScheme;
        final where = '${palette.id} ${mode.name}';

        void expectThemed(Finder box) {
          final color = tester
              .widgetList<Material>(
                find.descendant(of: box, matching: find.byType(Material)),
              )
              .first
              .color!;
          expect(color, isNot(colors.inverseSurface), reason: where);
          expect(color, isNot(Colors.white), reason: where);
          final a = color.computeLuminance();
          final b = colors.onSurface.computeLuminance();
          final contrast = a > b
              ? (a + 0.05) / (b + 0.05)
              : (b + 0.05) / (a + 0.05);
          expect(contrast, greaterThan(4.5), reason: where);
        }

        showMessage(context, 'Pick a tag');
        await settle(tester);
        final pill = tester.widget<Container>(
          find.descendant(
            of: find.byType(MessagePill),
            matching: find.byType(Container),
          ),
        );
        final box = pill.decoration! as BoxDecoration;
        expect(box.color, colors.surface, reason: where);
        final ink = (box.border! as Border).top.color.computeLuminance();
        final page = colors.surface.computeLuminance();
        expect(
          ink > page
              ? (ink + 0.05) / (page + 0.05)
              : (page + 0.05) / (ink + 0.05),
          greaterThan(3),
          reason: where,
        );
        expect(
          tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor,
          Colors.transparent,
        );
        ScaffoldMessenger.of(context).removeCurrentSnackBar();

        showDialog<void>(
          context: context,
          builder: (_) => const AlertDialog(content: Text('Dialog')),
        );
        await settle(tester);
        expectThemed(find.byType(AlertDialog));
        Navigator.of(context, rootNavigator: true).pop();
        await settle(tester);

        showModalBottomSheet<void>(
          context: context,
          builder: (_) => const Text('Sheet'),
        );
        await settle(tester);
        expectThemed(find.byType(BottomSheet));
        Navigator.of(context, rootNavigator: true).pop();
        await settle(tester);

        showDatePicker(
          context: context,
          firstDate: DateTime(2020),
          lastDate: DateTime(2030),
        );
        await settle(tester);
        expectThemed(find.byType(DatePickerDialog));
        Navigator.of(context, rootNavigator: true).pop();
        await settle(tester);
      }
    }
  });

  Future<void> spend() async {
    final cash = await addAccount('Cash', 500000);
    final db = DatabaseHelper.instance;
    final tag = (await db.getCategories()).first.id!;
    final now = DateTime.now();
    LedgerEntry entry(int amount, DateTime date) => LedgerEntry(
      type: 'expense',
      categoryId: tag,
      sourceId: cash,
      amount: amount,
      name: 'Lunch',
      date: date,
      status: 'cleared',
      note: '',
    );
    await db.savePurchase([entry(1200, now)]);
    await db.savePurchase([entry(3050, now)]);
    await db.savePurchase([
      entry(9900, DateTime(now.year, now.month, now.day - 1)),
    ]);
  }

  testWidgets('today is shown beside the month without taking more room', (
    tester,
  ) async {
    phone(tester);
    await openTestLedger();
    await spend();
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await settle(tester);
    final today = find.text('Today: 42.5');
    expect(today, findsOneWidget);
    final heading = tester.getRect(find.textContaining('Expenses for'));
    expect(tester.getRect(today).center.dy, closeTo(heading.center.dy, 1));
  });

  testWidgets('each day in the records shows what was spent', (tester) async {
    phone(tester);
    await openTestLedger();
    await spend();
    await tester.pumpWidget(const MaterialApp(home: RecordsScreen()));
    await settle(tester);
    expect(find.text('Spent 42.5'), findsOneWidget);
  });

  testWidgets('a restored backup keeps the start of the month', (tester) async {
    await openTestLedger();
    final cash = await addAccount('Cash', 500000);
    final db = DatabaseHelper.instance;
    await db.snapshotMonthlyStart();
    await db.updateSourceBalance(cash, 380000);
    final now = DateTime.now();
    final data = <String, dynamic>{...await db.getLedgerBackupData()};

    Future<int> startAfterRestore(DateTime made) async {
      await openTestLedger();
      await db.restoreFromBackup({
        ...data,
        'exportedAt': made.toIso8601String(),
      });
      await db.snapshotMonthlyStart();
      return (await db.getAllSources()).single.monthlyStart;
    }

    expect(await startAfterRestore(now), 500000);
    // An older backup's start belongs to its own month.
    expect(
      await startAfterRestore(DateTime(now.year, now.month - 1, 15)),
      380000,
    );
  });

  testWidgets('a small phone with large text fits everything', (tester) async {
    tester.view.physicalSize = const Size(960, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openTestLedger();
    await spend();
    await addAccount('Bank', 123456789);
    entryStyleNotifier.value = EntryStyle.onePage;
    addTearDown(() => entryStyleNotifier.value = EntryStyle.stepByStep);
    for (final screen in const [
      HomeScreen(),
      RecordsScreen(),
      AddEntryScreen(),
      GoalsScreen(),
      IncomeSourcesScreen(),
      HomeScreen(key: ValueKey('with goals')),
    ]) {
      if (screen.key != null) {
        final db = DatabaseHelper.instance;
        for (final name in ['Trip', 'Laptop']) {
          await db.addGoal(
            Goal(name: name, targetAmount: 98765400, savedAmount: 1234500),
          );
        }
      }
      await tester.pumpWidget(MaterialApp(key: ValueKey(screen), home: screen));
      await settle(tester);
      expect(tester.takeException(), isNull, reason: '$screen');
    }
  });

  testWidgets('the currency list stays below the status bar', (tester) async {
    phone(tester);
    tester.view.padding = const FakeViewPadding(top: 120);
    tester.view.viewPadding = const FakeViewPadding(top: 120);
    await openTestLedger();
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    showCurrencyPicker(tester.element(find.byType(Scaffold)));
    await settle(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 1000);
    await settle(tester);
    expect(
      tester.getRect(find.byType(BottomSheet)).top,
      greaterThanOrEqualTo(40),
    );
  });
}
