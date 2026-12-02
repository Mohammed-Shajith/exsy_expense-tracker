import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:exsy/data/account/google_account.dart';
import 'package:exsy/data/backup/backup_service.dart';
import 'package:exsy/data/backup/backup_snapshot.dart';
import 'package:exsy/data/backup/drive_backup_store.dart';
import 'package:exsy/data/backup/key_safe.dart';
import 'package:exsy/data/local/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

/// Drive's app folder, in memory.
class FakeDrive implements BackupStore {
  Uint8List? file;
  String? id;
  int uploads = 0;
  bool lostFile = false;
  Object? failWith;

  @override
  Future<RemoteBackup?> find() async =>
      file == null ? null : RemoteBackup(id: id!, modifiedAt: DateTime(2026, 11, 1, 22), sizeBytes: file!.length);

  @override
  Future<Uint8List> download(String id) async => file!;

  @override
  Future<RemoteBackup> upload(Uint8List bytes, {String? replacing}) async {
    if (failWith != null) throw failWith!;
    if (replacing != null && (lostFile || replacing != id)) {
      throw const BackupStoreException('Google Drive answered 404: File not found', statusCode: 404);
    }
    lostFile = false;
    uploads++;
    file = bytes;
    id = replacing ?? 'file-${uploads + 1}';
    return RemoteBackup(id: id!, modifiedAt: DateTime.now(), sizeBytes: bytes.length);
  }
}

/// Android's Block Store for one phone, in memory.
class FakeKeySafe implements KeySafe {
  final entries = <String, List<int>>{};
  bool endToEnd = true;

  @override
  Future<bool> isEndToEndEncrypted() async => endToEnd;

  @override
  Future<StoredKey?> read(String account) => StoredKey.fromBytes(entries[account]);

  @override
  Future<void> write(String account, StoredKey key) async => entries[account] = await key.toBytes();
}

class FakeAccount implements AccountGateway {
  bool accessGranted = true;

  @override
  Future<String> accessToken({bool interactive = false, bool refresh = false}) async {
    if (!accessGranted && !interactive) throw const DriveAccessNeeded();
    accessGranted = true;
    return 'token';
  }

  @override
  void useAccount(String email) {}

  @override
  Future<SignedInUser> signIn() async => const SignedInUser(email: 'shajith@example.com');

  @override
  Future<void> signOut() async {}
}

void main() {
  late AppDatabase db;
  late FakeDrive drive;
  late FakeAccount account;
  late BackupService backup;
  late FakeKeySafe keys;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    drive = FakeDrive();
    account = FakeAccount();
    keys = FakeKeySafe();
    backup = BackupService(db: db, store: drive, account: account, keys: keys, delay: const Duration(milliseconds: 20));
  });
  tearDown(() async {
    backup.dispose();
    await db.close();
  });

  final at = DateTime(2026, 10, 30, 21, 16);

  Future<void> addPayment(AppDatabase target, String id, int paise, {String? merchant, String? note}) {
    return target.upsertTransaction(
      LocalTransactionsCompanion.insert(
        clientId: id,
        amountPaise: paise,
        direction: 'debit',
        merchant: Value(merchant),
        source: 'upi_screen',
        occurredAt: at,
        createdAt: at,
        note: Value(note),
        appPackage: const Value('com.google.android.apps.nbu.paisa.user'),
      ),
    );
  }

  /// Shajith's phone, roughly: a space, his SBI account, payments, a
  /// nickname, settings - and this phone's own sign-in bookkeeping.
  Future<void> fillPhone(AppDatabase target) async {
    await target.ensureDefaultCategories();
    await target.upsertSpace(SpacesCompanion.insert(id: 'personal', name: 'Personal', createdAt: at));
    await target.upsertBankAccount(
      BankAccountsCompanion.insert(id: 'sbi-4321', bank: 'SBI', digits: '4321', spaceId: const Value('personal'), createdAt: at),
    );
    await addPayment(target, 'cornerstore', 6000, merchant: 'Corner store', note: 'Soap and shampoo for Anil');
    await addPayment(target, 'srm', 4500, merchant: 'SRM IST 5');
    await target.setMerchantAlias(rawMerchant: 'SRM IST 5', nickname: 'Canteen');
    await target.setSetting('setup_done', '1');
    await target.setSetting(BackupService.accountKey, 'old@example.com');
  }

  group('the backup file', () {
    test('carries every record - and none of the phone\'s own bookkeeping', () async {
      await fillPhone(db);
      final snapshot = BackupSnapshot.decode((await BackupSnapshot.read(db)).encode());

      expect(snapshot.transactionCount, 2);
      final fresh = AppDatabase.forTesting(NativeDatabase.memory());
      await snapshot.writeTo(fresh, replace: true);
      final rows = {for (final t in await fresh.allTransactionsOnce()) t.clientId: t};
      expect(rows['cornerstore']!.note, 'Soap and shampoo for Anil');
      expect(rows['cornerstore']!.appPackage, 'com.google.android.apps.nbu.paisa.user');
      expect(rows['cornerstore']!.occurredAt, at);
      expect((await fresh.allSpacesOnce()).single.name, 'Personal');
      expect((await fresh.allBankAccountsOnce()).single.digits, '4321');
      expect(await fresh.setting('setup_done'), '1');
      expect(await fresh.setting(BackupService.accountKey), isNull);
      expect((await fresh.allCategoriesOnce()), hasLength(9));
      await fresh.close();
    });

    test('is small', () async {
      await fillPhone(db);
      for (var i = 0; i < 1000; i++) {
        await addPayment(db, 'p$i', 1000 + i, merchant: 'Payee number ${i % 40}');
      }
      final bytes = (await BackupSnapshot.read(db)).encode();
      // A thousand payments - most people's year - under 100 KB.
      expect(bytes.length, lessThan(100 * 1024));
    });

    test("anything but an exsy backup, or one from a newer exsy, isn't read", () {
      expect(() => BackupSnapshot.decode(utf8.encode('hello')), throwsFormatException);
      final newer = gzip.encode(utf8.encode(jsonEncode({'app': 'exsy', 'format': 99, 'exportedAt': '2027-01-01T00:00:00Z', 'tables': {}})));
      expect(() => BackupSnapshot.decode(newer), throwsFormatException);
    });

    test('added to a phone with records of its own, keeps both sides', () async {
      await fillPhone(db);
      final snapshot = BackupSnapshot.decode((await BackupSnapshot.read(db)).encode());
      final other = AppDatabase.forTesting(NativeDatabase.memory());
      await addPayment(other, 'cornerstore', 6000, merchant: 'Corner store', note: 'Edited on this phone');
      await addPayment(other, 'tea', 1000, merchant: 'Tea stall');
      await snapshot.writeTo(other, replace: false);
      final rows = {for (final t in await other.allTransactionsOnce()) t.clientId: t};
      expect(rows.keys, containsAll(['cornerstore', 'srm', 'tea']));
      expect(rows['cornerstore']!.note, 'Edited on this phone');
      await other.close();
    });
  });

  group('signing in', () {
    test("a phone with records from before 2.0 makes the account's first backup", () async {
      await fillPhone(db);
      final result = await backup.restoreOrStart('shajith@example.com');
      expect(result, RestoreResult.firstBackup);
      expect(drive.uploads, 1);
      expect(BackupSnapshot.decode(drive.file!).transactionCount, 2);
      expect(await db.setting(BackupService.accountKey), 'shajith@example.com');
      expect(backup.status.lastBackupAt, isNotNull);
    });

    test('a new phone gets everything back', () async {
      await fillPhone(db);
      await backup.restoreOrStart('shajith@example.com');

      final newPhone = AppDatabase.forTesting(NativeDatabase.memory());
      await newPhone.ensureDefaultCategories();
      final there = BackupService(db: newPhone, store: drive, account: account, keys: FakeKeySafe());
      expect(await there.restoreOrStart('shajith@example.com'), RestoreResult.restored);
      expect((await newPhone.allTransactionsOnce()).map((t) => t.clientId), containsAll(['cornerstore', 'srm']));
      expect(await newPhone.setting('setup_done'), '1');
      expect(there.status.lastBackupAt, DateTime(2026, 11, 1, 22));
      expect(drive.uploads, 1, reason: 'restoring uploads nothing');
      there.dispose();
      await newPhone.close();
    });

    test('a brand-new user starts with setup, and nothing is uploaded yet', () async {
      await db.ensureDefaultCategories();
      expect(await backup.restoreOrStart('new@example.com'), RestoreResult.fresh);
      expect(drive.uploads, 0);
    });

    test('a phone with records, signing in to an account with a backup, keeps both', () async {
      await fillPhone(db);
      await backup.restoreOrStart('shajith@example.com');
      final other = AppDatabase.forTesting(NativeDatabase.memory());
      await addPayment(other, 'tea', 1000, merchant: 'Tea stall');
      final there = BackupService(db: other, store: drive, account: account, keys: FakeKeySafe());
      expect(await there.restoreOrStart('shajith@example.com'), RestoreResult.merged);
      expect(BackupSnapshot.decode(drive.file!).transactionCount, 3);
      there.dispose();
      await other.close();
    });
  });

  group('backing up', () {
    test('a change goes up shortly after, as one backup for a burst of them', () async {
      await fillPhone(db);
      await backup.restoreOrStart('shajith@example.com');
      backup.watch();
      await addPayment(db, 'a', 100);
      await addPayment(db, 'b', 200);
      await addPayment(db, 'c', 300);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(drive.uploads, 2);
      expect(BackupSnapshot.decode(drive.file!).transactionCount, 5);
    });

    test("an empty phone never replaces a backup that has payments", () async {
      await fillPhone(db);
      await backup.restoreOrStart('shajith@example.com');
      await db.delete(db.localTransactions).go();
      expect(await backup.backUpNow(), isFalse);
      expect(backup.status.problem, contains('has 2'));
      expect(BackupSnapshot.decode(drive.file!).transactionCount, 2);
    });

    test('a backup file deleted from Drive is made again', () async {
      await fillPhone(db);
      await backup.restoreOrStart('shajith@example.com');
      drive.lostFile = true;
      expect(await backup.backUpNow(), isTrue);
      expect(drive.uploads, 2);
    });

    test('when Drive access needs the user again, it says so, and asking fixes it', () async {
      await fillPhone(db);
      await backup.restoreOrStart('shajith@example.com');
      account.accessGranted = false;
      drive.failWith = const DriveAccessNeeded();
      expect(await backup.backUpNow(), isFalse);
      expect(backup.status.needsAccess, isTrue);
      drive.failWith = null;
      expect(await backup.reconnect(), isTrue);
      expect(backup.status.needsAccess, isFalse);
      expect(backup.status.problem, isNull);
    });

    test('offline, it waits and says so', () async {
      await fillPhone(db);
      await backup.restoreOrStart('shajith@example.com');
      drive.failWith = const SocketExceptionLike();
      expect(await backup.backUpNow(), isFalse);
      expect(backup.status.problem, isNotNull);
    });
  });

  test('signing out clears the account from the phone, categories stay', () async {
    await fillPhone(db);
    await db.clearAccountRecords();
    expect(await db.allTransactionsOnce(), isEmpty);
    expect(await db.allSpacesOnce(), isEmpty);
    expect(await db.setting('setup_done'), isNull);
    expect(await db.allCategoriesOnce(), hasLength(9));
  });
}

/// Something that fails like no network does, without needing one.
class SocketExceptionLike implements Exception {
  const SocketExceptionLike();
}
