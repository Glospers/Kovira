import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kovira/app.dart';
import 'package:kovira/data/database_helper.dart';
import 'package:kovira/data/settings_service.dart';
import 'package:kovira/screens/goals_screen.dart';
import 'package:kovira/screens/income_sources_screen.dart';

import 'support.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

const keyboardTop = (2340 - 900) / 3;

void main() {
  setUpAll(loadRealFont);
  tearDown(() => entryStyleNotifier.value = EntryStyle.stepByStep);

  Future<void> open(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await openTestLedger();
    await addAccount('Cash', 50000);
    await addAccount('Bank', 30000);
    await tester.pumpWidget(MaterialApp(home: screen));
    await settle(tester);
  }

  void keyboardUp(WidgetTester tester) =>
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);

  Finder field(String label) => find.widgetWithText(TextField, label);

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.ensureVisible(field(label));
    await tester.enterText(field(label), text);
    await settle(tester);
    expect(tester.getRect(field(label)).bottom, lessThan(keyboardTop));
    expect(tester.getRect(find.text('Save')).bottom, lessThan(keyboardTop));
  }

  testWidgets('one page: a source and its income button are saved together', (
    tester,
  ) async {
    entryStyleNotifier.value = EntryStyle.onePage;
    await open(tester, const IncomeSourcesScreen());
    (tester.state(find.byType(IncomeSourcesScreen)) as dynamic)
        .firePrimaryAction();
    await settle(tester);
    keyboardUp(tester);
    await settle(tester);
    await type(tester, 'Name', 'Wallet');
    await type(tester, 'Current balance', '120');

    await tester.tap(find.text('Recurring income'));
    await settle(tester);
    await tester.tap(find.text('Add recurring income'));
    await settle(tester);
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('Name the recurring income'), findsOneWidget);

    await type(tester, 'Button name', 'Salary');
    await type(tester, 'Amount', '900');
    await tester.tap(find.text('Save'));
    await settle(tester);

    final source = (await DatabaseHelper.instance.getAllSources()).firstWhere(
      (s) => s.name == 'Wallet',
    );
    expect(source.balance, 12000);
    final income = (await DatabaseHelper.instance.getIncomeTemplates()).single;
    expect(income.name, 'Salary');
    expect(income.amount, 90000);
    expect(income.sourceId, source.id);
  });

  testWidgets('step by step: income is asked for after the source', (
    tester,
  ) async {
    await open(tester, const IncomeSourcesScreen());
    (tester.state(find.byType(IncomeSourcesScreen)) as dynamic)
        .firePrimaryAction();
    await settle(tester);
    expect(find.text('Add recurring income'), findsNothing);
    await tester.enterText(field('Name'), 'Wallet');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('Recurring income?'), findsOneWidget);
    await tester.enterText(field('Button name'), 'Salary');
    await tester.enterText(field('Amount'), '900');
    await tester.tap(find.text('Create'));
    await settle(tester);
    final income = (await DatabaseHelper.instance.getIncomeTemplates()).single;
    expect(income.name, 'Salary');
    expect(income.amount, 90000);
  });

  testWidgets('one page: a goal fits around the keyboard', (tester) async {
    entryStyleNotifier.value = EntryStyle.onePage;
    await open(tester, const GoalsScreen());
    (tester.state(find.byType(GoalsScreen)) as dynamic).firePrimaryAction();
    await settle(tester);
    keyboardUp(tester);
    await settle(tester);
    await type(tester, 'Name', 'Trip');
    await type(tester, 'Target', '5000');
    await tester.tap(find.text('Save'));
    await settle(tester);
    final goal = (await DatabaseHelper.instance.getGoals()).single;
    expect(goal.name, 'Trip');
    expect(goal.targetAmount, 500000);
  });
}
