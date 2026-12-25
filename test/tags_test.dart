import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kovira/app.dart';
import 'package:kovira/data/database_helper.dart';
import 'package:kovira/data/settings_service.dart';
import 'package:kovira/models/category.dart';
import 'package:kovira/screens/add_entry_screen.dart';
import 'package:kovira/screens/category_editor_screen.dart';

import 'support.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  final db = DatabaseHelper.instance;
  setUpAll(loadRealFont);
  tearDown(() => entryStyleNotifier.value = EntryStyle.stepByStep);

  Future<List<String>> names() async => [
    for (final tag in await db.getCategories()) tag.name,
  ];

  Future<void> addTags(List<String> tags) async {
    await openTestLedger();
    await addAccount('Cash', 50000);
    for (final name in tags) {
      await db.insertCategory(Category(name: name, icon: '🍔'));
    }
  }

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: screen));
    await settle(tester);
  }

  Future<TestGesture> hold(WidgetTester tester, String tag) async {
    final finger = await tester.startGesture(tester.getCenter(find.text(tag)));
    await tester.pump(const Duration(milliseconds: 600));
    return finger;
  }

  Future<void> dragTo(
    WidgetTester tester,
    TestGesture finger,
    Offset from,
    Offset to,
  ) async {
    for (var i = 1; i <= 10; i++) {
      await finger.moveTo(Offset.lerp(from, to, i / 10)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<void> move(WidgetTester tester, String tag, String onto) async {
    final from = tester.getCenter(find.text(tag));
    final to = tester.getCenter(find.text(onto));
    final finger = await hold(tester, tag);
    await dragTo(tester, finger, from, to);
    await finger.up();
    await settle(tester);
  }

  test('new tags go after the arranged ones, and backups keep it', () async {
    await addTags(['Food', 'Bus']);
    expect(await names(), ['General', 'Bills', 'Food', 'Bus']);
    final tags = await db.getCategories();
    await db.saveCategoryOrder(tags.reversed.toList());
    await db.insertCategory(Category(name: 'Gym', icon: '💪'));
    final arranged = ['Bus', 'Food', 'Bills', 'General', 'Gym'];
    expect(await names(), arranged);
    expect([
      for (final tag in await db.getCategoriesForPicker()) tag.name,
    ], arranged);

    final saved = [for (final tag in await db.getCategories()) tag.toMap()];
    await db.saveCategoryOrder(
      await db.getCategories()
        ..shuffle(),
    );
    await db.restoreFromBackup({'categories': saved});
    expect(await names(), arranged);
  });

  test('unarranged tags are offered with the most used one last', () async {
    await addTags(['Food', 'Bus']);
    final bills = (await db.getCategories())[1];
    await db.incrementCategoryUse(bills.id!);
    final offered = await db.getCategoriesForPicker();
    expect(
      [for (final tag in offered) tag.name],
      ['Bus', 'Food', 'General', 'Bills'],
    );
  });

  testWidgets('tags page: hold and drag moves a tag for good', (tester) async {
    await addTags(['Food', 'Bus', 'Gym']);
    await show(tester, const CategoryEditorScreen());
    await move(tester, 'Gym', 'General');
    expect(await names(), ['Gym', 'General', 'Bills', 'Food', 'Bus']);
    await move(tester, 'Gym', 'Food');
    expect(await names(), ['General', 'Bills', 'Food', 'Gym', 'Bus']);
    expect(find.text('Set monthly budget'), findsNothing);

    // Holding without moving still opens the options.
    final finger = await hold(tester, 'Food');
    await finger.up();
    await settle(tester);
    expect(find.text('Set monthly budget'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final style in EntryStyle.values) {
    testWidgets('adding an expense: tags can be moved, ${style.name}', (
      tester,
    ) async {
      entryStyleNotifier.value = style;
      await addTags(['Food', 'Bus', 'Gym']);
      await show(tester, const AddEntryScreen());
      if (style == EntryStyle.stepByStep) {
        await tester.tap(find.text('Paid'));
        await settle(tester);
        if (find.text('Which tag?').evaluate().isEmpty) {
          await tester.tap(find.text('Cash'));
          await settle(tester);
        }
      }
      await tester.ensureVisible(find.text('General'));
      await settle(tester);
      final before = [
        for (final tag in await db.getCategoriesForPicker()) tag.name,
      ];
      await move(tester, before.first, before[2]);
      final after = [...before]..insert(2, before.first);
      after.removeAt(0);
      expect(await names(), hasLength(5));
      expect((await names()).indexOf(before.first), 2);
      expect((await names())[0], before[1]);

      // A tap still picks the tag.
      expect(find.text('Which tag?'), findsOneWidget);
      await tester.tap(find.text(before.first));
      await settle(tester);
      expect(
        find.text('Which tag?'),
        style == EntryStyle.stepByStep ? findsNothing : findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('dragging to the edge scrolls a long list', (tester) async {
    entryStyleNotifier.value = EntryStyle.onePage;
    await addTags([for (var i = 0; i < 30; i++) 'Tag $i']);
    await show(tester, const AddEntryScreen());
    final first = (await db.getCategoriesForPicker()).first.name;
    await tester.ensureVisible(find.text(first));
    await settle(tester);
    final from = tester.getCenter(find.text(first));
    final finger = await hold(tester, first);
    await dragTo(tester, finger, from, Offset(from.dx, 700));
    for (var i = 0; i < 60; i++) {
      await finger.moveBy(Offset(0, i.isEven ? 1 : -1));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await finger.up();
    await settle(tester);
    expect((await names()).indexOf(first), greaterThan(18));
    expect(tester.takeException(), isNull);
  });
}
