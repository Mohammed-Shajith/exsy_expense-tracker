import 'dart:convert';
import 'dart:io' show gzip;

import 'package:drift/drift.dart';

import '../local/app_database.dart';

/// Everything that puts a user's records back on a phone - transactions,
/// spaces, bank accounts, categories, nicknames, which account each UPI app
/// receives into, and settings - as gzipped JSON, the backup file kept in
/// the user's own Google Drive.
///
/// Left out: what belongs to one phone only - the capture log, payments
/// seen starting but not yet settled, and the phone's sign-in and backup
/// bookkeeping ([isDeviceSetting]).
class BackupSnapshot {
  BackupSnapshot({required this.exportedAt, required this.tables});

  /// Bumped when the layout changes in a way an older exsy can't read.
  static const format = 1;

  /// Settings about this phone's sign-in and backups, not the user's
  /// records: never backed up, never overwritten by a restore.
  static bool isDeviceSetting(String key) =>
      key.startsWith('account_') || key.startsWith('backup_');

  final DateTime exportedAt;
  final Map<String, List<Map<String, dynamic>>> tables;

  int get transactionCount => tables['transactions']?.length ?? 0;

  static Future<BackupSnapshot> read(AppDatabase db) async {
    final settings = await db.select(db.appSettings).get();
    return BackupSnapshot(
      exportedAt: DateTime.now(),
      tables: {
        'transactions': [
          for (final r in await db.select(db.localTransactions).get())
            r.toJson(),
        ],
        'spaces': [
          for (final r in await db.select(db.spaces).get()) r.toJson(),
        ],
        'bankAccounts': [
          for (final r in await db.select(db.bankAccounts).get()) r.toJson(),
        ],
        'categories': [
          for (final r in await db.select(db.localCategories).get()) r.toJson(),
        ],
        'merchantAliases': [
          for (final r in await db.select(db.merchantAliases).get()) r.toJson(),
        ],
        'upiAppAccounts': [
          for (final r in await db.select(db.upiAppAccounts).get()) r.toJson(),
        ],
        'settings': [
          for (final r in settings)
            if (!isDeviceSetting(r.key)) r.toJson(),
        ],
      },
    );
  }

  Uint8List encode() {
    final json = jsonEncode({
      'app': 'exsy',
      'format': format,
      'exportedAt': exportedAt.toUtc().toIso8601String(),
      'tables': tables,
    });
    return Uint8List.fromList(gzip.encode(utf8.encode(json)));
  }

  /// Reads a backup file made under Google's lock. Throws [FormatException]
  /// for anything that isn't one, or was made by a newer exsy.
  static BackupSnapshot decode(List<int> bytes) => fromMap(parse(bytes));

  /// A backup file's JSON. Throws [FormatException] for anything else.
  static Map<String, dynamic> parse(List<int> bytes) {
    final Object? parsed;
    try {
      parsed = jsonDecode(utf8.decode(gzip.decode(bytes)));
    } catch (e) {
      throw FormatException('Not an exsy backup: $e');
    }
    if (parsed is! Map<String, dynamic> || parsed['app'] != 'exsy') {
      throw const FormatException('Not an exsy backup');
    }
    return parsed;
  }

  static BackupSnapshot fromMap(Map<String, dynamic> map) {
    final version = map['format'];
    if (version is! int || version > format) {
      throw FormatException(
        'Made by a newer exsy (format $version) - update exsy to restore it',
      );
    }
    final tables = (map['tables'] as Map<String, dynamic>).map(
      (name, rows) => MapEntry(name, [
        for (final row in rows as List<dynamic>)
          (row as Map).cast<String, dynamic>(),
      ]),
    );
    return BackupSnapshot(
      exportedAt: DateTime.parse(map['exportedAt'] as String),
      tables: tables,
    );
  }

  /// Puts these records on the phone. With [replace] (a phone with nothing
  /// of its own yet) the phone's records are swapped for the backup's;
  /// otherwise only what the phone doesn't have is added, and what it has
  /// is kept as it is - so nothing on either side is lost.
  Future<void> writeTo(AppDatabase db, {required bool replace}) {
    final mode = replace
        ? InsertMode.insertOrReplace
        : InsertMode.insertOrIgnore;
    List<Map<String, dynamic>> rows(String name) => tables[name] ?? const [];
    return db.transaction(() async {
      if (replace) {
        await db.delete(db.localTransactions).go();
        await db.delete(db.spaces).go();
        await db.delete(db.bankAccounts).go();
        await db.delete(db.merchantAliases).go();
        await db.delete(db.upiAppAccounts).go();
        await (db.delete(db.appSettings)..where(
              (s) =>
                  s.key.like('account_%').not() & s.key.like('backup_%').not(),
            ))
            .go();
      }
      await db.batch((b) {
        b.insertAll(db.localTransactions, [
          for (final r in rows('transactions')) LocalTransaction.fromJson(r),
        ], mode: mode);
        b.insertAll(db.spaces, [
          for (final r in rows('spaces')) Space.fromJson(r),
        ], mode: mode);
        b.insertAll(db.bankAccounts, [
          for (final r in rows('bankAccounts')) BankAccount.fromJson(r),
        ], mode: mode);
        // Categories are the same nine on every phone; a backup's only add.
        b.insertAll(db.localCategories, [
          for (final r in rows('categories')) LocalCategory.fromJson(r),
        ], mode: InsertMode.insertOrIgnore);
        b.insertAll(db.merchantAliases, [
          for (final r in rows('merchantAliases')) MerchantAliase.fromJson(r),
        ], mode: mode);
        b.insertAll(db.upiAppAccounts, [
          for (final r in rows('upiAppAccounts')) UpiAppAccount.fromJson(r),
        ], mode: mode);
        b.insertAll(db.appSettings, [
          for (final r in rows('settings'))
            if (!isDeviceSetting(r['key'] as String)) AppSetting.fromJson(r),
        ], mode: mode);
      });
    });
  }
}
