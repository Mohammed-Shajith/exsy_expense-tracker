import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:exsy/data/backup/backup_lock.dart';
import 'package:exsy/data/backup/backup_service.dart';
import 'package:exsy/data/local/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backup_test.dart' show FakeAccount, FakeDrive, FakeKeySafe;

void main() {
  group('spare codes', () {
    test("exsy's are 25 characters in fives, nothing that reads as something else", () {
      final code = SpareCode.generate(Random(7));
      expect(code, matches(RegExp(r'^[0-9A-HJKMNP-TV-Z]{5}(-[0-9A-HJKMNP-TV-Z]{5}){4}$')));
      expect(SpareCode.generate(), isNot(SpareCode.generate()));
    });

    test("exsy's are matched however they're typed back", () {
      expect(SpareCode.normalize('k7q2m-4xd9p lb3tf', CodeKind.exsy), SpareCode.normalize('K7Q2M4XD9P1B3TF', CodeKind.exsy));
      expect(SpareCode.normalize('O0', CodeKind.exsy), '00');
      expect(SpareCode.normalize('  Mango-River  ', CodeKind.own), 'Mango-River');
    });

    test("a user's own must be hard to guess", () {
      expect(SpareCode.strengthOf('shajith26'), CodeStrength.tooShort);
      expect(SpareCode.strengthOf('aaaaaaaaaaaaaa'), CodeStrength.weak);
      expect(SpareCode.strengthOf('password12345'), CodeStrength.weak);
      expect(SpareCode.strengthOf('abcdef123456'), CodeStrength.weak);
      expect(SpareCode.strengthOf('shajithsrm26'), CodeStrength.okay);
      expect(SpareCode.strengthOf('mango-river-blue-2026'), CodeStrength.strong);
      expect(SpareCode.strengthOf('Chennai#Srm2026'), CodeStrength.okay);
      expect(SpareCode.strengthOf('Chennai#Srm2026!'), CodeStrength.strong);
      expect(SpareCode.isStrongEnough('shajithsrm26'), isTrue);
      expect(SpareCode.isStrongEnough('shajithsrm'), isFalse);
    });
  });

  group('the key', () {
    test('opens with its code, typed any way for an exsy code', () async {
      final key = await BackupCrypto.newDataKey();
      final envelope = await BackupCrypto.lockKey(key, 'K7Q2M-4XD9P-LB3TF-8WNVR-Q2JHC', CodeKind.exsy);
      final opened = await BackupCrypto.unlockKey(envelope, 'k7q2m4xd9plb3tf8wnvrq2jhc');
      expect(await opened.extractBytes(), await key.extractBytes());
    });

    test('a wrong code is told apart', () async {
      final key = await BackupCrypto.newDataKey();
      final envelope = await BackupCrypto.lockKey(key, 'mango-river-blue-2026', CodeKind.own);
      expect(() => BackupCrypto.unlockKey(envelope, 'Mango-river-blue-2026'), throwsA(isA<WrongSpareCode>()));
    });
  });

  group("exsy's own lock", () {
    late AppDatabase db;
    late FakeDrive drive;
    late FakeKeySafe keys;
    late BackupService backup;
    const email = 'shajith@example.com';
    final at = DateTime(2026, 10, 30, 21, 16);

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      drive = FakeDrive();
      keys = FakeKeySafe();
      backup = BackupService(db: db, store: drive, account: FakeAccount(), keys: keys);
      await db.ensureDefaultCategories();
      await db.upsertTransaction(
        LocalTransactionsCompanion.insert(
          clientId: 'cornerstore',
          amountPaise: 6000,
          direction: 'debit',
          merchant: const Value('Corner store'),
          source: 'upi_screen',
          occurredAt: at,
          createdAt: at,
          note: const Value('Soap and shampoo for Anil'),
        ),
      );
      await db.setSetting('setup_done', '1');
      await backup.restoreOrStart(email);
    });
    tearDown(() async {
      backup.dispose();
      await db.close();
    });

    String readable(List<int> file) => utf8.decode(gzip.decode(file));

    test("puts nothing readable in Drive - not a name, not a note", () async {
      expect(readable(drive.file!), contains('Corner'), reason: "Google's lock, to begin with");
      await backup.useExsyLock('mango-river-blue-2026', CodeKind.own);
      expect(BackupFile.read(drive.file!), isA<LockedBackup>());
      expect(readable(drive.file!), isNot(contains('Corner')));
      expect(readable(drive.file!), isNot(contains('Soap')));
      expect(await backup.lockMode(), BackupLockMode.exsy);
    });

    test('a reinstall on the same phone opens it with no code', () async {
      await backup.useExsyLock('mango-river-blue-2026', CodeKind.own);
      final reinstalled = AppDatabase.forTesting(NativeDatabase.memory());
      final there = BackupService(db: reinstalled, store: drive, account: FakeAccount(), keys: keys);
      expect(await there.restoreOrStart(email), RestoreResult.restored);
      expect((await reinstalled.allTransactionsOnce()).single.note, 'Soap and shampoo for Anil');
      expect(await there.lockMode(), BackupLockMode.exsy);
      there.dispose();
      await reinstalled.close();
    });

    test('a new phone without the key needs the spare code - and only the right one', () async {
      final code = SpareCode.generate();
      await backup.useExsyLock(code, CodeKind.exsy);

      final newPhone = AppDatabase.forTesting(NativeDatabase.memory());
      final newKeys = FakeKeySafe();
      final there = BackupService(db: newPhone, store: drive, account: FakeAccount(), keys: newKeys);
      await expectLater(there.restoreOrStart(email), throwsA(isA<SpareCodeNeeded>()));
      expect(await newPhone.allTransactionsOnce(), isEmpty);
      await expectLater(there.unlockWithCode('AAAAA-BBBBB-CCCCC-DDDDD-EEEEE'), throwsA(isA<WrongSpareCode>()));
      expect(await there.unlockWithCode(code.toLowerCase()), RestoreResult.restored);
      expect((await newPhone.allTransactionsOnce()).single.merchant, 'Corner store');
      expect(await newKeys.read(email), isNotNull, reason: 'the new phone keeps the key from now on');
      there.dispose();
      await newPhone.close();
    });

    test('no code: starting fresh replaces the locked backup at its first backup', () async {
      await backup.useExsyLock(SpareCode.generate(), CodeKind.exsy);
      final newPhone = AppDatabase.forTesting(NativeDatabase.memory());
      final there = BackupService(db: newPhone, store: drive, account: FakeAccount(), keys: FakeKeySafe());
      await expectLater(there.restoreOrStart(email), throwsA(isA<SpareCodeNeeded>()));
      expect(await there.startOverWithoutCode(), RestoreResult.fresh);
      expect(await there.lockMode(), isNull, reason: 'the new user picks a lock');
      there.dispose();
      await newPhone.close();
    });

    test("switching to Google's lock and back keeps the same code", () async {
      await backup.useExsyLock('mango-river-blue-2026', CodeKind.own);
      await backup.useGoogleLock();
      expect(BackupFile.read(drive.file!), isA<OpenBackup>());
      expect(await backup.useExsyLockAgain(), isTrue);
      final file = BackupFile.read(drive.file!) as LockedBackup;
      final key = await BackupCrypto.unlockKey(file.envelope, 'mango-river-blue-2026');
      expect((await file.unlock(key)).transactionCount, 1);
    });

    test('a new code retires the old one', () async {
      await backup.useExsyLock('mango-river-blue-2026', CodeKind.own);
      final fresh = SpareCode.generate();
      await backup.useExsyLock(fresh, CodeKind.exsy);
      final file = BackupFile.read(drive.file!) as LockedBackup;
      expect(() => BackupCrypto.unlockKey(file.envelope, 'mango-river-blue-2026'), throwsA(anything));
      expect((await backup.spareCode())!.code, fresh);
      expect((await file.unlock(await BackupCrypto.unlockKey(file.envelope, fresh))).transactionCount, 1);
    });
  });
}
