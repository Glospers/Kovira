import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kovira/app.dart';
import 'package:kovira/data/database_helper.dart';
import 'package:kovira/data/settings_service.dart';
import 'package:kovira/models/bill_template.dart';
import 'package:kovira/screens/add_entry_screen.dart';
import 'package:kovira/screens/bill_editor_screen.dart';
import 'package:kovira/widgets/main_menu_sheet.dart';
import 'package:kovira/widgets/main_shell.dart';
import 'package:kovira/widgets/main_tab_bar.dart';

import 'support.dart';

/// The app has icons that never stop glowing, so frames are counted instead
/// of waiting for everything to come to rest.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  late int cash, bank;

  setUpAll(loadRealFont);

  Future<void> open(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await openTestLedger();
    cash = await addAccount('Cash', 50000);
    bank = await addAccount('Bank', 30000);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => screen),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  void keyboard(WidgetTester tester, {required bool up}) =>
      tester.view.viewInsets = up
      ? const FakeViewPadding(bottom: 900)
      : FakeViewPadding.zero;

  Future<int> balance(int id) async =>
      (await DatabaseHelper.instance.getAllSources())
          .firstWhere((s) => s.id == id)
          .balance;

  Finder field(String label) => find.widgetWithText(TextField, label);

  tearDown(() => entryStyleNotifier.value = EntryStyle.stepByStep);

  Future<void> splitAndSave(WidgetTester tester) async {
    expect(find.text('500 available'), findsOneWidget);
    await tester.enterText(field('Amount'), '600');
    await settle(tester);
    expect(find.textContaining('100 more than Cash has'), findsOneWidget);
    await tester.tap(find.text('Pay the rest from another account'));
    await settle(tester);
    await tester.tap(find.text('Bank').last);
    await settle(tester);
    expect(find.text('pays 500'), findsOneWidget);
    expect(find.text('pays 100'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('open'), findsOneWidget);
    expect(await balance(cash), 0);
    expect(await balance(bank), 20000);
  }

  testWidgets('step by step: balance shows and the rest can be split', (
    tester,
  ) async {
    await open(tester, const AddEntryScreen());
    await tester.tap(find.text('Paid'));
    await settle(tester);
    await tester.tap(find.text('Cash'));
    await settle(tester);
    await tester.tap(find.text('General').first);
    await settle(tester);
    keyboard(tester, up: true);
    await settle(tester);
    await splitAndSave(tester);
  });

  testWidgets('one page: everything fits around the keyboard', (tester) async {
    entryStyleNotifier.value = EntryStyle.onePage;
    await open(tester, const AddEntryScreen());
    await tester.tap(find.text('Cash'));
    await settle(tester);
    await tester.ensureVisible(find.text('General').first);
    await tester.tap(find.text('General').first);
    await settle(tester);
    await tester.ensureVisible(field('Amount'));
    await tester.tap(field('Amount'));
    keyboard(tester, up: true);
    await settle(tester);

    final keyboardTop = (2340 - 900) / 3;
    expect(tester.getRect(field('Amount')).bottom, lessThan(keyboardTop));
    expect(tester.getRect(find.text('Save')).bottom, lessThan(keyboardTop));
    await splitAndSave(tester);
  });

  for (final style in EntryStyle.values) {
    testWidgets('bill editor (${style.name}) saves an automatic bill', (
      tester,
    ) async {
      entryStyleNotifier.value = style;
      final steps = style == EntryStyle.stepByStep;
      await open(tester, BillEditorScreen(onCreateTag: () async => null));
      await tester.enterText(field('Name'), 'Rent');
      await tester.enterText(field('Amount'), '250');
      await settle(tester);

      if (steps) {
        await tester.tap(find.text('Next'));
        await settle(tester);
        expect(find.text('Pay automatically'), findsOneWidget);
        // Back goes one step, keeps what was typed, and does not close.
        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(find.text('Rent'), findsOneWidget);
        expect(find.text('250'), findsOneWidget);
        await tester.tap(find.text('Next'));
        await settle(tester);
      }
      await tester.ensureVisible(find.text('Pay automatically'));
      await tester.tap(find.text('Pay automatically'));
      await settle(tester);
      expect(find.textContaining('Next payment:'), findsOneWidget);
      if (steps) {
        await tester.tap(find.text('Next'));
        await settle(tester);
      }
      await tester.tap(find.text('Save bill'));
      await settle(tester);
      await tester.tap(find.text('Not now'));
      await settle(tester);

      final saved = (await DatabaseHelper.instance.getBillTemplates()).single;
      expect(saved.name, 'Rent');
      expect(saved.amount, 25000);
      expect(saved.autoPay, isTrue);
      expect(saved.cadence, BillCadence.monthly);
      expect(saved.nextDue!.isAfter(DateTime.now()), isTrue);
    });
  }

  testWidgets('an unpaid bill is brought up each time the app is opened', (
    tester,
  ) async {
    await open(tester, const SizedBox());
    final now = DateTime.now();
    final due = DateTime(now.year, now.month, now.day - 1, 9);
    await DatabaseHelper.instance.addBillTemplate(
      BillTemplate(
        name: 'Rent',
        icon: '🏠',
        categoryId: 1,
        sourceId: cash,
        amount: 60000,
        isFixed: true,
        cadence: BillCadence.monthly,
        autoPay: true,
        payDay: due.day,
        nextDue: due,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(key: UniqueKey(), home: const MainShell()),
    );
    await settle(tester);
    expect(find.text('Bills that need you'), findsOneWidget);
    await tester.tapAt(const Offset(180, 40));
    await settle(tester);
    expect(find.text('Bills that need you'), findsNothing);
    expect(find.text('Rent could not be paid'), findsWidgets);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(tester);
    expect(find.text('Bills that need you'), findsOneWidget);
    await tester.tap(find.text('Skip this time'));
    await settle(tester);
    expect(find.text('Bills that need you'), findsNothing);
    expect(await balance(cash), 50000);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  group('swiping', () {
    Future<PageController> shell(WidgetTester tester) async {
      await open(tester, const MainShell());
      return tester.widget<PageView>(find.byType(PageView)).controller!;
    }

    testWidgets('sliding along the bottom bar moves the pages with it', (
      tester,
    ) async {
      final pages = await shell(tester);
      expect(pages.page, 3);
      final tab = tester.getSize(find.byType(MainTabBar)).width / 7;
      final y = tester.getRect(find.byType(MainTabBar)).bottom - 20;
      Offset at(double page) => Offset((page + 0.5) * tab, y);

      final finger = await tester.startGesture(at(3));
      for (var page = 3.0; page <= 5; page += 0.1) {
        await finger.moveTo(at(page));
        await tester.pump(const Duration(milliseconds: 16));
        // A touch counts as a slide after the first few pixels. From then on
        // the pages are never more than a third of a page behind.
        if (page > 3.6) expect(pages.page, closeTo(page, 0.35));
      }
      // Resting between two pages shows both, and nothing opens yet.
      await finger.moveTo(at(4.4));
      await settle(tester);
      expect(pages.page, closeTo(4.4, 0.01));
      expect(MainShell.currentScreen, MainScreen.dashboard);
      await finger.up();
      await settle(tester);
      expect(pages.page, 4);
      expect(MainShell.currentScreen, MainScreen.bills);

      // Pages passed on the way are not steps for the back button.
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(pages.page, 3);

      // Sliding away and returning stays on the same page.
      final again = await tester.startGesture(at(3));
      await again.moveTo(at(1));
      await settle(tester);
      expect(pages.page, closeTo(1, 0.01));
      await again.moveTo(at(3));
      await tester.pump(const Duration(milliseconds: 16));
      await again.up();
      await settle(tester);
      expect(pages.page, 3);

      // A swipe on the page still works straight after.
      await tester.flingFrom(
        const Offset(180, 400),
        const Offset(-150, 0),
        1500,
      );
      await settle(tester);
      expect(pages.page, 4);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('the dots of the dedicated bar move with the pages', (
      tester,
    ) async {
      final pages = await shell(tester);
      bottomBarModeNotifier.value = BottomBarMode.dedicated;
      addTearDown(() => bottomBarModeNotifier.value = BottomBarMode.tabs);
      await settle(tester);
      double width(MainScreen page) => tester
          .getSize(
            find.descendant(
              of: find.byKey(ValueKey(page)),
              matching: find.byType(DecoratedBox),
            ),
          )
          .width;
      expect(width(MainScreen.dashboard), 14);
      expect(width(MainScreen.bills), 8);

      final finger = await tester.startGesture(const Offset(300, 400));
      for (var i = 0; i < 12; i++) {
        await finger.moveBy(const Offset(-20, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      final moved = pages.page! - 3;
      expect(moved, greaterThan(0.3));
      expect(width(MainScreen.dashboard), closeTo(14 - 6 * moved, 0.01));
      expect(width(MainScreen.bills), closeTo(8 + 6 * moved, 0.01));

      await finger.up();
      await settle(tester);
      expect(width(MainScreen.bills), 14);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('quick swipes each move one page without waiting', (
      tester,
    ) async {
      final pages = await shell(tester);
      final start = pages.page!.round();
      Future<void> flick(double dx) async {
        await tester.flingFrom(
          const Offset(180, 400),
          Offset(dx, 0),
          1500,
          frameInterval: const Duration(milliseconds: 8),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }

      await flick(-150);
      await flick(-150);
      await settle(tester);
      expect(pages.page, start + 2);

      for (var i = 0; i < 4; i++) {
        await flick(150);
      }
      await settle(tester);
      expect(pages.page, start - 2);

      for (var i = 0; i < 12; i++) {
        await flick(i.isEven ? -150 : 150);
      }
      await settle(tester);
      expect(pages.page! % 1, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
