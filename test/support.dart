import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kovira/data/database_helper.dart';
import 'package:kovira/data/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Starts every test with an empty in-memory ledger and default settings.
Future<void> openTestLedger() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({'welcome_seen': true});
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        (_) async => null,
      );
  sqfliteFfiInit();
  DatabaseHelper.testFactory = databaseFactoryFfiNoIsolate;
  await DatabaseHelper.instance.close();
  await SettingsService.instance.init();
}

/// The placeholder test font is far wider than the real one.
Future<void> loadRealFont() async {
  final root = Platform.environment['FLUTTER_ROOT']!;
  final fonts = '$root/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final weight in ['Regular', 'Medium', 'Bold']) {
    final bytes = File('$fonts/Roboto-$weight.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

Future<int> addAccount(String name, int balance) =>
    DatabaseHelper.instance.addIncomeSource(name, '💵', 0xFF4CAF50, balance);
