import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Small secrets kept behind the Android Keystore.
///
/// `resetOnError` must stay false: the default deletes every value after a
/// failed read, which would throw away the database key.
class SecureStore {
  SecureStore._();
  static final SecureStore instance = SecureStore._();

  static const _databaseKey = 'database_key_v1';
  static const _backupPassword = 'backup_password_v1';

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      resetOnError: false,
      storageNamespace: 'kovira_vault',
    ),
  );

  Future<String?> readDatabaseKey() => _storage.read(key: _databaseKey);

  /// Creates a 256-bit key and confirms it can be read back before use.
  Future<String> createDatabaseKey() async {
    final random = Random.secure();
    final key = List.generate(
      32,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await _storage.write(key: _databaseKey, value: key);
    if (await _storage.read(key: _databaseKey) != key) {
      throw StateError('The database key could not be stored');
    }
    return key;
  }

  Future<String?> readBackupPassword() => _storage.read(key: _backupPassword);

  Future<void> writeBackupPassword(String value) =>
      _storage.write(key: _backupPassword, value: value);

  Future<void> deleteBackupPassword() => _storage.delete(key: _backupPassword);
}
