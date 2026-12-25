import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kovira/app.dart';
import 'package:kovira/data/settings_service.dart';
import 'package:kovira/tutorial/learn_service.dart';
import 'package:kovira/tutorial/tutorial_ids.dart';
import 'package:kovira/tutorial/tutorial_messages.dart';
import 'package:kovira/tutorial/tutorial_nav_observer.dart';
import 'package:kovira/tutorial/tutorial_service.dart';
import 'package:kovira/tutorial/tutorial_targets.dart';
import 'package:kovira/widgets/main_menu_sheet.dart';
import 'package:kovira/widgets/main_shell.dart';
import 'package:kovira/widgets/main_tab_bar.dart';

import 'support.dart';

Future<void> settle(WidgetTester tester, [int frames = 26]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The tour step on screen, or null. The older one-off hints and the steps for
/// the other bottom bar share some texts.
TutorialMessage? shownStep() => TutorialMessages.all.values
    .where((m) => !m.id.startsWith('entry_'))
    .where(
      (m) => !m.id.contains(
        bottomBarModeNotifier.value == BottomBarMode.tabs ? '_ded_' : '_tabs_',
      ),
    )
    .where((m) => find.text(m.body).evaluate().isNotEmpty)
    .firstOrNull;

const screen = Rect.fromLTWH(0, 0, 360, 780);

void main() {
  setUpAll(loadRealFont);
  tearDown(() {
    entryStyleNotifier.value = EntryStyle.stepByStep;
    bottomBarModeNotifier.value = BottomBarMode.tabs;
  });

  /// Checks that a step points at something the user can see.
  void expectVisibleTarget(TutorialMessage step) {
    if (step.targetId.isEmpty) return;
    final target = TutorialTargets.rectOf(step.targetId);
    expect(target, isNotNull, reason: '${step.id} points at nothing');
    final seen = target!.intersect(screen);
    expect(
      seen.width > 20 && seen.height > 20,
      isTrue,
      reason: '${step.id} points off screen: $target',
    );
  }

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await openTestLedger();
    await addAccount('Cash', 50000);
    await addAccount('Bank', 30000);
    await TutorialService.instance.init();
    await LearnService.instance.init();
    await TutorialService.instance.resetAll();
    await LearnService.instance.resetAll();
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [TutorialNavObserver.instance],
        home: const MainShell(),
      ),
    );
    await settle(tester);
  }

  for (final mode in BottomBarMode.values) {
    for (final style in EntryStyle.values) {
      for (final page in MainScreen.values) {
        testWidgets('${page.name} tour, ${style.name}, ${mode.name}', (
          tester,
        ) async {
          entryStyleNotifier.value = style;
          bottomBarModeNotifier.value = mode;
          await open(tester);
          final shell = tester.state<MainShellState>(find.byType(MainShell));
          if (page != MainScreen.dashboard) {
            shell.gotoPage(page);
            await settle(tester);
          }
          expect(shell.currentPage, page);
          await tester.tap(
            find.byTooltip('Tap to learn this page').hitTestable(),
          );
          await settle(tester);

          final seen = <String>[];
          final answers = switch ((page, style)) {
            (MainScreen.dashboard, EntryStyle.stepByStep) => [
              'Paid',
              'Cash',
              'General',
            ],
            (MainScreen.bills, EntryStyle.stepByStep) => ['Next'],
            _ => <String>[],
          };
          final homeDepth = TutorialNavObserver.instance.depth;
          for (var i = 0; i < 24; i++) {
            final step = shownStep();
            if (step == null) {
              // The form explained by the tour is open: go through its steps,
              // then leave it.
              if (TutorialNavObserver.instance.depth <= homeDepth) break;
              if (answers.isNotEmpty) {
                if (answers.first == 'Next') {
                  await tester.enterText(
                    find.widgetWithText(TextField, 'Name'),
                    'Rent',
                  );
                  await tester.enterText(
                    find.widgetWithText(TextField, 'Amount'),
                    '250',
                  );
                }
                await tester.tap(
                  find.text(answers.removeAt(0)).hitTestable().first,
                );
                await settle(tester);
                continue;
              }
              tester.state<NavigatorState>(find.byType(Navigator).first).pop();
              await settle(tester);
              continue;
            }
            expect(seen, isNot(contains(step.id)));
            seen.add(step.id);
            var extra = 0;
            expectVisibleTarget(step);

            final target = TutorialTargets.rectOf(step.targetId);
            final atHome = TutorialNavObserver.instance.depth <= homeDepth;
            if (atHome && step.id != TutorialIds.learnGlobalSwipePage) {
              // Sliding must not carry the page away from under a step.
              final before = shell.currentPage;
              for (final from in [
                if (target != null) target.center,
                const Offset(180, 750),
                const Offset(180, 400),
              ]) {
                if (step.gesture == TutorialGesture.swipeLeft ||
                    step.gesture == TutorialGesture.swipeRight) {
                  break;
                }
                for (final dx in [-140.0, 140.0]) {
                  // A slide may close a step that can be tapped away.
                  if (shownStep()?.id != step.id) break;
                  final finger = await tester.startGesture(from);
                  for (var n = 0; n < 7; n++) {
                    await finger.moveBy(Offset(dx / 7, 0));
                    await tester.pump(const Duration(milliseconds: 16));
                  }
                  await finger.up();
                  await settle(tester, 8);
                  expect(shell.currentPage, before, reason: step.id);
                  final pages = tester.widget<PageView>(find.byType(PageView));
                  expect(
                    pages.controller!.page,
                    MainShellState.indexOf(before),
                    reason: step.id,
                  );
                }
              }
              // Steps that may be tapped away can close; the others stay.
              if (shownStep()?.id != step.id) {
                await settle(tester);
                continue;
              }
            }
            if (step.id == TutorialIds.learnGlobalSwipePage) {
              extra = 20;
              // The tour has to follow a slide on the bar as well as a swipe.
              if (mode == BottomBarMode.tabs) {
                final bar = tester.getRect(find.byType(MainTabBar));
                final from = MainShellState.indexOf(shell.currentPage);
                final to = from == 0 ? 1 : from - 1;
                Offset at(int i) =>
                    Offset((i + 0.5) * bar.width / 7, bar.bottom - 20);
                final finger = await tester.startGesture(at(from));
                await finger.moveTo(at(to));
                await settle(tester, 6);
                await finger.up();
              } else {
                await tester.flingFrom(
                  const Offset(180, 400),
                  Offset(shell.currentPage == MainScreen.goals ? 150 : -150, 0),
                  1500,
                );
              }
            } else if (step.gesture == TutorialGesture.swipeLeft ||
                step.gesture == TutorialGesture.swipeRight) {
              await tester.flingFrom(
                target!.center,
                Offset(
                  step.gesture == TutorialGesture.swipeLeft ? -150 : 150,
                  0,
                ),
                1200,
              );
              await settle(tester);
              if (shownStep()?.id == step.id) {
                TutorialNavObserver.instance.notifyDismiss();
              }
            } else if (step.gesture == TutorialGesture.longPress) {
              await tester.longPressAt(target!.center);
            } else if (step.id.startsWith('learn_expense_dialog') ||
                step.id.endsWith('_dialog_fields') ||
                step.id == TutorialIds.learnBillDialogAutoPay ||
                step.id == TutorialIds.learnSourceDialogIncome ||
                step.id == TutorialIds.learnDashSettings ||
                target == null) {
              await tester.tap(find.text(step.body));
            } else {
              await tester.tapAt(target.center);
            }
            await settle(tester, 26 + extra);
          }

          expect(shownStep(), isNull, reason: 'the tour never ended: $seen');
          expect(
            TutorialService.instance.isActive.value,
            isFalse,
            reason: "$seen",
          );
          expect(seen, contains(TutorialIds.learnGlobalSwipePage));
          expect(seen, contains(TutorialIds.learnGlobalBackArrow));
          final dialogSteps = seen.where((id) => id.contains('dialog'));
          final expected = switch (page) {
            MainScreen.dashboard => 6,
            MainScreen.records => 0,
            MainScreen.budget => null,
            MainScreen.bills => 2,
            MainScreen.accounts => style == EntryStyle.onePage ? 2 : 1,
            _ => 1,
          };
          if (expected != null) expect(dialogSteps, hasLength(expected));
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 2));
        });
      }
    }
  }
}
