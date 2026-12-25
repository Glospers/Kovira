import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kovira/app.dart';
import 'package:kovira/data/settings_service.dart';
import 'package:kovira/screens/backup_screen.dart';
import 'package:kovira/theme/palettes.dart';
import 'package:kovira/widgets/main_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(loadRealFont);
  tearDown(() async {
    themeModeNotifier.value = ThemeMode.system;
    paletteNotifier.value = AppPalette.kovira;
    entryStyleNotifier.value = EntryStyle.stepByStep;
    bottomBarModeNotifier.value = BottomBarMode.tabs;
    await SettingsService.instance.setCurrencyOverride(null);
  });

  Future<void> start(WidgetTester tester, Size size, double textScale) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await openTestLedger();
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const KoviraApp());
    await settle(tester);
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await settle(tester);
    expect(find.text('Make it yours'), findsOneWidget);
  }

  Future<void> tap(WidgetTester tester, String text) async {
    if (find.text(text).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.text(text),
        120,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(find.text(text));
    await tester.pump();
    await tester.tap(find.text(text));
    await settle(tester);
  }

  for (final (size, scale) in const [
    (Size(360, 780), 1.0),
    (Size(320, 568), 1.5),
  ]) {
    testWidgets('first settings apply and are kept at $size x$scale', (
      tester,
    ) async {
      await start(tester, size, scale);
      await tap(tester, 'Dark');
      expect(
        Theme.of(tester.element(find.text('Make it yours'))).brightness,
        Brightness.dark,
      );
      final theme = AppPalette.all[1];
      await tap(tester, theme.name);
      expect(paletteNotifier.value.id, theme.id);

      await tap(tester, 'Change');
      await tester.enterText(find.byType(TextField), 'GB');
      await settle(tester);
      await tester.tap(find.widgetWithText(ListTile, 'GB'));
      await settle(tester);
      expect(find.textContaining('£'), findsOneWidget);

      await tap(tester, 'Dedicated');
      expect(bottomBarModeNotifier.value, BottomBarMode.dedicated);
      await tap(tester, 'All on one page');
      // Long enough for the previews to show every question.
      for (var i = 0; i < 90; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tap(tester, 'Restore a backup');
      expect(find.byType(BackupScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);

      final saved = SettingsService.instance;
      expect(await saved.getThemeMode(), ThemeMode.dark);
      expect(await saved.getPaletteId(), theme.id);
      expect(await saved.getEntryStyle(), EntryStyle.onePage);
      expect(await saved.getBottomBarMode(), BottomBarMode.dedicated);
      expect(saved.currencyOverride, '£');
      expect(await saved.hasSeenWelcome(), isFalse);

      if (scale == 1) {
        await tester.tap(find.text('Start using Kovira'));
        await settle(tester);
        expect(await saved.hasSeenWelcome(), isTrue);
        expect(find.byType(MainShell), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    });
  }

  testWidgets('back returns to the greeting', (tester) async {
    await start(tester, const Size(360, 780), 1);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Welcome to Kovira'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
