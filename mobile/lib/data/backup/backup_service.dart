import 'dart:async';
import 'dart:io' show SocketException;

import 'dart:convert';

import 'package:cryptography/cryptography.dart' show SecretKey;
import 'package:drift/drift.dart';
import 'package:http/http.dart' show ClientException;

import '../account/google_account.dart';
import '../local/app_database.dart';
import 'backup_lock.dart';
import 'backup_snapshot.dart';
import 'drive_backup_store.dart';
import 'key_safe.dart';

/// Where the backup stands, for Settings and the transaction details.
class BackupStatus {
  const BackupStatus({
    this.lastBackupAt,
    this.sizeBytes,
    this.busy = false,
    this.problem,
    this.needsAccess = false,
  });

  final DateTime? lastBackupAt;
  final int? sizeBytes;
  final bool busy;

  /// Why the last backup didn't happen, in plain words; null when it did.
  final String? problem;

  /// Drive access has to be granted again, by the user, while exsy is open.
  final bool needsAccess;

  BackupStatus copyWith({bool? busy, String? problem, bool? needsAccess}) =>
      BackupStatus(
        lastBackupAt: lastBackupAt,
        sizeBytes: sizeBytes,
        busy: busy ?? this.busy,
        problem: problem,
        needsAccess: needsAccess ?? false,
      );
}

/// How the backup is locked: Google's lock (Drive's own protection) or
/// exsy's own (sealed with a key only the phone and the spare code have).
enum BackupLockMode { google, exsy }

/// The account's backup is under exsy's own lock, and this phone doesn't
/// have its key: the spare code is needed ([BackupService.unlockWithCode]).
class SpareCodeNeeded implements Exception {
  const SpareCodeNeeded(this.kind);

  /// Whether the code was made by exsy or by the user - for the hint.
  final CodeKind kind;
}

/// What signing in found.
enum RestoreResult {
  /// No backup and nothing on the phone: a new user - setup comes next.
  fresh,

  /// No backup yet, but records on the phone (from before 2.0): they
  /// became the first backup.
  firstBackup,

  /// A backup, and an empty phone: the backup's records were put back.
  restored,

  /// A backup and records on the phone: both kept, the backup now holds
  /// them all.
  merged,
}

/// Keeps the user's records backed up in their own Google Drive, and
/// brings them back on sign-in.
///
/// Once watching, a change to the records is backed up [delay] later - a
/// burst of captures goes up as one backup. The file is only ever replaced
/// by a complete copy of the phone's records, and never by an empty phone
/// over a backup that has payments.
class BackupService {
  BackupService({
    required this.db,
    required this.store,
    required this.account,
    required this.keys,
    this.delay = const Duration(seconds: 45),
    this.retryAfter = const Duration(minutes: 5),
  });

  final AppDatabase db;
  final BackupStore store;
  final AccountGateway account;
  final KeySafe keys;
  final Duration delay;
  final Duration retryAfter;

  /// The Google account this phone's records belong to; set once its
  /// backup was checked at sign-in.
  static const accountKey = 'account_email';
  static const _atKey = 'backup_at';
  static const _sizeKey = 'backup_size';
  static const _countKey = 'backup_count';
  static const _fileKey = 'backup_file_id';

  /// "google" or "exsy" - unset until the user picks (a new user), and set
  /// from the backup's own lock on a restore.
  static const lockKey = 'backup_lock';
  static const _envelopeKey = 'backup_lock_envelope';

  final _changes = StreamController<BackupStatus>.broadcast();
  BackupStatus _status = const BackupStatus();
  Timer? _timer;
  StreamSubscription<void>? _watching;
  Future<bool>? _running;
  bool _dirty = false;

  /// A locked backup found at sign-in, waiting for its spare code.
  ({String email, RemoteBackup remote, LockedBackup file})? _waiting;

  BackupStatus get status => _status;

  Stream<BackupStatus> get changes => _changes.stream;

  set _state(BackupStatus value) {
    _status = value;
    if (!_changes.isClosed) _changes.add(value);
  }

  /// Picks up when the last backup was, after a restart.
  Future<void> load() async {
    final at = int.tryParse(await db.setting(_atKey) ?? '');
    _state = BackupStatus(
      lastBackupAt: at == null ? null : DateTime.fromMillisecondsSinceEpoch(at),
      sizeBytes: int.tryParse(await db.setting(_sizeKey) ?? ''),
    );
  }

  /// At sign-in as [email]: brings the account's backup to this phone, or
  /// makes the phone's records its first backup. A backup under exsy's own
  /// lock opens with the key the phone keeps; without it, this throws
  /// [SpareCodeNeeded] and [unlockWithCode] carries on.
  Future<RestoreResult> restoreOrStart(String email) async {
    _waiting = null;
    final remote = await store.find();
    if (remote == null) {
      final hasRecords = await _hasRecords();
      await db.setSetting(accountKey, email);
      if (!hasRecords) return RestoreResult.fresh;
      await backUpNow();
      return RestoreResult.firstBackup;
    }
    final file = BackupFile.read(await store.download(remote.id));
    switch (file) {
      case OpenBackup(:final snapshot):
        return _restore(email, remote, snapshot, BackupLockMode.google);
      case LockedBackup():
        final stored = await keys.read(email);
        if (stored != null) {
          try {
            return await _restore(
              email,
              remote,
              await file.unlock(stored.dataKey),
              BackupLockMode.exsy,
              file.envelope,
            );
          } on WrongSpareCode {
            // The phone's key is an older one - the code was changed elsewhere.
          }
        }
        _waiting = (email: email, remote: remote, file: file);
        throw SpareCodeNeeded(file.envelope.kind);
    }
  }

  /// Opens the locked backup [restoreOrStart] found with the spare code,
  /// keeps its key on the phone, and restores it. Throws [WrongSpareCode].
  Future<RestoreResult> unlockWithCode(String code) async {
    final waiting = _waiting;
    if (waiting == null) throw StateError('No locked backup is waiting');
    final envelope = waiting.file.envelope;
    final dataKey = await BackupCrypto.unlockKey(envelope, code);
    final snapshot = await waiting.file.unlock(dataKey);
    await keys.write(
      waiting.email,
      StoredKey(dataKey: dataKey, code: code.trim(), kind: envelope.kind),
    );
    _waiting = null;
    return _restore(
      waiting.email,
      waiting.remote,
      snapshot,
      BackupLockMode.exsy,
      envelope,
    );
  }

  /// No spare code: start this phone fresh. The locked backup is replaced by
  /// this phone's records at their first backup - it can't be opened anyway.
  Future<RestoreResult> startOverWithoutCode() async {
    final waiting = _waiting;
    if (waiting == null) throw StateError('No locked backup is waiting');
    _waiting = null;
    await db.setSetting(_fileKey, waiting.remote.id);
    await db.setSetting(accountKey, waiting.email);
    return RestoreResult.fresh;
  }

  Future<RestoreResult> _restore(
    String email,
    RemoteBackup remote,
    BackupSnapshot snapshot,
    BackupLockMode lock, [
    LockEnvelope? envelope,
  ]) async {
    final hasRecords = await _hasRecords();
    await snapshot.writeTo(db, replace: !hasRecords);
    await db.setSetting(_fileKey, remote.id);
    await db.setSetting(_countKey, '${snapshot.transactionCount}');
    await db.setSetting(_atKey, '${remote.modifiedAt.millisecondsSinceEpoch}');
    await db.setSetting(_sizeKey, '${remote.sizeBytes}');
    await db.setSetting(lockKey, lock.name);
    if (envelope != null)
      await db.setSetting(_envelopeKey, jsonEncode(envelope.toJson()));
    await db.setSetting(accountKey, email);
    await load();
    if (!hasRecords) return RestoreResult.restored;
    await backUpNow();
    return RestoreResult.merged;
  }

  /// How the backup is locked; null until a new user picks.
  Future<BackupLockMode?> lockMode() async {
    final mode = await db.setting(lockKey);
    return mode == null ? null : BackupLockMode.values.asNameMap()[mode];
  }

  /// Google's lock from now on. The phone keeps exsy's key, so switching
  /// back keeps the same spare code.
  Future<bool> useGoogleLock() async {
    await db.setSetting(lockKey, BackupLockMode.google.name);
    return _hasRecords().then((has) => has ? backUpNow() : true);
  }

  /// exsy's own lock from now on, opened by [code] - a new one, or the
  /// user's new choice. The data key stays the same when there's one
  /// already, so only the code changes.
  Future<bool> useExsyLock(String code, CodeKind kind) async {
    final email = await db.setting(accountKey);
    if (email == null) throw StateError('Not signed in');
    final dataKey =
        (await keys.read(email))?.dataKey ?? await BackupCrypto.newDataKey();
    final envelope = await BackupCrypto.lockKey(dataKey, code, kind);
    await keys.write(
      email,
      StoredKey(dataKey: dataKey, code: code.trim(), kind: kind),
    );
    await db.setSetting(_envelopeKey, jsonEncode(envelope.toJson()));
    await db.setSetting(lockKey, BackupLockMode.exsy.name);
    return _hasRecords().then((has) => has ? backUpNow() : true);
  }

  /// Back to exsy's own lock with the spare code the phone still keeps - the
  /// same code as before. False when the phone has none (a new one is
  /// needed: [useExsyLock]).
  Future<bool> useExsyLockAgain() async {
    final email = await db.setting(accountKey);
    final stored = email == null ? null : await keys.read(email);
    if (stored == null) return false;
    if (await db.setting(_envelopeKey) == null) {
      final envelope = await BackupCrypto.lockKey(
        stored.dataKey,
        stored.code,
        stored.kind,
      );
      await db.setSetting(_envelopeKey, jsonEncode(envelope.toJson()));
    }
    await db.setSetting(lockKey, BackupLockMode.exsy.name);
    if (await _hasRecords()) await backUpNow();
    return true;
  }

  /// The spare code the phone keeps for the signed-in account, for Settings.
  Future<StoredKey?> spareCode() async {
    final email = await db.setting(accountKey);
    return email == null ? null : keys.read(email);
  }

  /// Whether the phone's key will come back after a reinstall or on a
  /// restored new phone (a screen lock is set).
  Future<bool> keyTravels() => keys.isEndToEndEncrypted();

  /// From now on, every change to the records is backed up [delay] later.
  void watch() {
    _watching ??= db
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            db.localTransactions,
            db.spaces,
            db.bankAccounts,
            db.merchantAliases,
            db.upiAppAccounts,
          ]),
        )
        .listen((_) => schedule());
  }

  void schedule() {
    _dirty = true;
    _timer?.cancel();
    _timer = Timer(delay, backUpNow);
  }

  /// Backs up now if a change is waiting - exsy is going to the background.
  Future<void> flush() async {
    if (!_dirty) return;
    _timer?.cancel();
    await backUpNow();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _watching?.cancel();
    _watching = null;
    _dirty = false;
  }

  /// Asks the user to allow Drive access again (exsy is open), then backs up.
  Future<bool> reconnect() async {
    try {
      await account.accessToken(interactive: true);
    } on SignInCancelled {
      return false;
    }
    return backUpNow();
  }

  /// Backs up the phone's records now. Returns whether it worked; why not
  /// is in [status].
  Future<bool> backUpNow() =>
      _running ??= _backUp().whenComplete(() => _running = null);

  Future<bool> _backUp() async {
    _timer?.cancel();
    _state = _status.copyWith(busy: true);
    try {
      final snapshot = await BackupSnapshot.read(db);
      final previous = int.tryParse(await db.setting(_countKey) ?? '') ?? 0;
      if (snapshot.transactionCount == 0 && previous > 0) {
        _state = _status.copyWith(
          busy: false,
          problem:
              "Not backed up: this phone has no payments, and your backup has $previous - it's kept as it is",
        );
        return false;
      }
      final Uint8List bytes;
      if (await lockMode() == BackupLockMode.exsy) {
        final lock = await _exsyLock();
        if (lock == null) {
          _state = _status.copyWith(
            busy: false,
            problem: "Not backed up: exsy's lock is on, but this phone has no key for it",
          );
          return false;
        }
        bytes = await BackupFile.write(
          snapshot,
          key: lock.key,
          envelope: lock.envelope,
        );
      } else {
        bytes = snapshot.encode();
      }
      final fileId = await db.setting(_fileKey);
      RemoteBackup saved;
      try {
        saved = await store.upload(bytes, replacing: fileId);
      } on BackupStoreException catch (e) {
        // The file was deleted from Drive (its app data cleared): start a new one.
        if (fileId == null || e.statusCode != 404) rethrow;
        saved = await store.upload(bytes);
      }
      final now = DateTime.now();
      await db.setSetting(_fileKey, saved.id);
      await db.setSetting(_countKey, '${snapshot.transactionCount}');
      await db.setSetting(_atKey, '${now.millisecondsSinceEpoch}');
      await db.setSetting(_sizeKey, '${bytes.length}');
      _dirty = false;
      _state = BackupStatus(lastBackupAt: now, sizeBytes: bytes.length);
      return true;
    } on DriveAccessNeeded {
      _state = _status.copyWith(
        busy: false,
        problem: 'Google Drive access needs your OK again',
        needsAccess: true,
      );
      return false;
    } on SocketException {
      _offline();
      return false;
    } on ClientException {
      _offline();
      return false;
    } catch (e) {
      _state = _status.copyWith(busy: false, problem: "Couldn't back up: $e");
      _retryLater();
      return false;
    }
  }

  void _offline() {
    _state = _status.copyWith(
      busy: false,
      problem: "Offline - it'll back up when you're online",
    );
    _retryLater();
  }

  void _retryLater() {
    _dirty = true;
    _timer?.cancel();
    _timer = Timer(retryAfter, backUpNow);
  }

  Future<({SecretKey key, LockEnvelope envelope})?> _exsyLock() async {
    final email = await db.setting(accountKey);
    final saved = await db.setting(_envelopeKey);
    if (email == null || saved == null) return null;
    final stored = await keys.read(email);
    if (stored == null) return null;
    return (
      key: stored.dataKey,
      envelope: LockEnvelope.fromJson(
        jsonDecode(saved) as Map<String, dynamic>,
      ),
    );
  }

  Future<bool> _hasRecords() async {
    final transactions = await (db.select(
      db.localTransactions,
    )..limit(1)).get();
    if (transactions.isNotEmpty) return true;
    return (await db.allSpacesOnce()).isNotEmpty;
  }

  void dispose() {
    stop();
    _changes.close();
  }
}
