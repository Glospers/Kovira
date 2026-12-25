import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import 'secure_store.dart';

/// Keeps the ledger file encrypted on the device.
///
/// Older versions stored it as plain SQLite. [prepare] converts such a file
/// once: it writes an encrypted copy, checks it against the original, swaps
/// the two, and only then removes the original.
class DatabaseVault {
  DatabaseVault._();

  static const _plainHeader = 'SQLite format 3';
  static const _lostKeyFlag = 'ledger_key_lost';

  /// SQLCipher reads this form as the key itself rather than a passphrase.
  static String passwordFor(String key) => "x'$key'";

  /// Returns the password that opens the ledger at [path], or null when an
  /// old ledger could not be converted and has to stay as it is for now.
  static Future<String?> prepare(String path) async {
    final file = File(path);
    final original = File('$path.plain');
    final converted = File('$path.new');

    // The app stopped between the two renames: go back to the original.
    if (!await file.exists() && await original.exists()) {
      await original.rename(path);
    }

    final store = SecureStore.instance;
    var key = await store.readDatabaseKey();

    if (!await file.exists()) {
      return passwordFor(key ?? await store.createDatabaseKey());
    }

    if (await isPlain(file)) {
      key ??= await store.createDatabaseKey();
      final password = passwordFor(key);
      try {
        await _convert(path, converted.path, password);
      } catch (e) {
        debugPrint('Ledger encryption will be retried on next launch: $e');
        await _removeWithSidecars(converted.path);
        return null;
      }
      await file.rename(original.path);
      await converted.rename(path);
      await _checkOpens(path, password);
      await _removeWithSidecars(original.path);
      await _removePlainCopies();
      return password;
    }

    if (key == null) {
      // The file came from another phone or install, so nothing can open it.
      final stamp = DateTime.now().millisecondsSinceEpoch;
      await file.rename('$path.locked_$stamp');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_lostKeyFlag, true);
      return passwordFor(await store.createDatabaseKey());
    }

    final password = passwordFor(key);
    if (await original.exists()) {
      await _checkOpens(path, password);
      await _removeWithSidecars(original.path);
      await _removePlainCopies();
    }
    return password;
  }

  static Future<bool> isPlain(File file) async {
    final reader = await file.open();
    try {
      final head = await reader.read(_plainHeader.length);
      return latin1.decode(head) == _plainHeader;
    } finally {
      await reader.close();
    }
  }

  /// True once after a ledger had to be set aside because its key was gone.
  static Future<bool> takeLostKeyNotice() async {
    final prefs = await SharedPreferences.getInstance();
    final lost = prefs.getBool(_lostKeyFlag) ?? false;
    if (lost) await prefs.remove(_lostKeyFlag);
    return lost;
  }

  static Future<void> _convert(
    String from,
    String to,
    String password,
  ) async {
    await _removeWithSidecars(to);
    final plain = await openDatabase(from, singleInstance: false);
    final Map<String, int> expected;
    final int version;
    try {
      version = await plain.getVersion();
      expected = await _rowCounts(plain);
      final target = to.replaceAll("'", "''");
      await plain.execute(
        "ATTACH DATABASE '$target' AS vault KEY \"$password\"",
      );
      await plain.rawQuery("SELECT sqlcipher_export('vault')");
      await plain.execute('PRAGMA vault.user_version = $version');
      await plain.execute('DETACH DATABASE vault');
    } finally {
      await plain.close();
    }

    if (await isPlain(File(to))) {
      throw StateError('The converted ledger is not encrypted');
    }
    final copy = await openDatabase(
      to,
      password: password,
      singleInstance: false,
    );
    try {
      final counts = await _rowCounts(copy);
      final check = await copy.rawQuery('PRAGMA integrity_check');
      final healthy = check.length == 1 && check.first.values.first == 'ok';
      final complete =
          counts.length == expected.length &&
          expected.entries.every((e) => counts[e.key] == e.value);
      if (!healthy || !complete || await copy.getVersion() != version) {
        throw StateError('The converted ledger does not match the original');
      }
    } finally {
      await copy.close();
    }
  }

  static Future<Map<String, int>> _rowCounts(Database db) async {
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name NOT LIKE 'sqlite_%'",
    );
    final counts = <String, int>{};
    for (final row in tables) {
      final name = row['name'] as String;
      counts[name] =
          Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM "$name"'),
          ) ??
          0;
    }
    return counts;
  }

  static Future<void> _checkOpens(String path, String password) async {
    final db = await openDatabase(
      path,
      password: password,
      singleInstance: false,
    );
    try {
      await db.rawQuery('SELECT COUNT(*) FROM sqlite_master');
    } finally {
      await db.close();
    }
  }

  static Future<void> _removeWithSidecars(String path) async {
    for (final suffix in const ['', '-journal', '-wal', '-shm']) {
      final file = File('$path$suffix');
      if (await file.exists()) await file.delete();
    }
  }

  /// Upgrades used to leave readable copies of the ledger behind.
  static Future<void> _removePlainCopies() async {
    final docs = await getApplicationDocumentsDirectory();
    await for (final item in docs.list()) {
      if (item is! File) continue;
      final name = basename(item.path);
      if (!name.startsWith('kovira_backup_pre_v') &&
          !name.startsWith('keeper_backup_pre_v')) {
        continue;
      }
      if (await isPlain(item)) await item.delete();
    }
  }
}
