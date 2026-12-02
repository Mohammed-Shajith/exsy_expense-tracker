import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

class LocalTransactions extends Table {
  TextColumn get clientId => text()();
  TextColumn get serverId => text().nullable()();
  IntColumn get amountPaise => integer()();
  TextColumn get direction => text()();
  TextColumn get merchant => text().nullable()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get source => text()();
  TextColumn get rawText => text().nullable()();
  DateTimeColumn get occurredAt => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  /// The space it belongs to; null only for rows from before spaces existed,
  /// until setup files them.
  TextColumn get spaceId => text().nullable()();

  /// The bank account it went through, when known (bank SMS say; manual
  /// entries and most UPI notifications don't).
  TextColumn get bankAccountId => text().nullable()();

  /// The UPI app it was read from (its notification or screens), as its
  /// Android package - its icon shows on the record. Null for bank SMS and
  /// manual entries.
  TextColumn get appPackage => text().nullable()();

  /// The user's own note on it - what was actually bought, who for. The
  /// payee as captured stays in [merchant].
  TextColumn get note => text().nullable()();

  @override
  Set<Column> get primaryKey => {clientId};
}

/// A separate set of records - "Personal", "Shop" - so one person can keep
/// some bank accounts' money apart from others' under the same sign-in.
class Spaces extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A bank account seen in the user's bank SMS, known by its bank and the
/// digits its alerts show ("SBI", "4321"). Tracked in exactly one space, or
/// in none - left out on purpose, or still [pending] the user's decision.
class BankAccounts extends Table {
  TextColumn get id => text()();
  TextColumn get bank => text()();
  TextColumn get digits => text()();
  TextColumn get spaceId => text().nullable()();

  /// Found after setup; waiting for the user to say whether to track it.
  BoolColumn get pending => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Which bank account a UPI app's "money received" notifications are for -
/// they almost never say, so the user tells exsy once per app.
class UpiAppAccounts extends Table {
  TextColumn get packageName => text()();
  TextColumn get bankAccountId => text()();

  @override
  Set<Column> get primaryKey => {packageName};
}

/// Small app-wide values: the space on screen, whether setup is done.
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Every candidate payment message exsy has seen - a bank SMS, a UPI app's
/// notification, a payment screen in a UPI app - and what became of it,
/// so a missed payment can be traced to where it was lost. Kept on this
/// phone only, and only for messages that passed the capture filters.
class CaptureLogs extends Table {
  TextColumn get id => text()();

  /// "sms_inbox", "sms" (caught on arrival), "notification" or "screen".
  TextColumn get source => text()();
  TextColumn get packageName => text().nullable()();
  TextColumn get sender => text()();
  TextColumn get body => text()();
  DateTimeColumn get at => dateTime()();
  TextColumn get outcome => text()();
  TextColumn get detail => text().nullable()();
  IntColumn get attempts => integer().withDefault(const Constant(1))();
  DateTimeColumn get loggedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A payment seen starting in a UPI app (its PIN screen), until something
/// shows whether it went through: the app's success screen, the "Paid"
/// line in its chat, the bank's alert, its failure screen, the user going
/// back from the PIN screen, or - when exsy saw none of these - the user.
class PaymentAttempts extends Table {
  TextColumn get id => text()();
  IntColumn get amountPaise => integer()();
  TextColumn get payee => text().nullable()();

  /// The paying bank as the app named it ("State Bank of India").
  TextColumn get bank => text().nullable()();
  TextColumn get packageName => text()();
  DateTimeColumn get startedAt => dateTime()();

  /// "pending", "confirmed", "failed" or "cancelled" (left at the PIN
  /// screen).
  TextColumn get status => text()();

  /// What settled it: "success_screen", "chat", "bank_alert",
  /// "failure_screen", "left_pin_screen" or "user".
  TextColumn get settledBy => text().nullable()();
  TextColumn get transactionId => text().nullable()();

  /// What the app showed after the PIN screen, while still pending:
  /// "success" (its success screen) or "other" (any other screen - the user
  /// went back, unless the success screen follows). Null when exsy saw
  /// nothing after it; only then is the user asked.
  TextColumn get seenAfterPin => text().nullable()();
  DateTimeColumn get seenAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class LocalCategories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get icon => text().nullable()();
  TextColumn get color => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Maps a raw payee string as captured from a notification (e.g. a UPI
/// account name like "ARJUN KUMAR R") to a friendly name the user prefers
/// to see instead - set once, applied to every past and future transaction
/// that shares the same raw payee. Device-local only for now (not synced to
/// the backend), same as the rest of this on-device-only UI preference
/// layer.
class MerchantAliases extends Table {
  TextColumn get rawMerchant => text()();
  TextColumn get nickname => text()();

  @override
  Set<Column> get primaryKey => {rawMerchant};
}

@DriftDatabase(
  tables: [
    LocalTransactions,
    LocalCategories,
    MerchantAliases,
    Spaces,
    BankAccounts,
    UpiAppAccounts,
    AppSettings,
    CaptureLogs,
    PaymentAttempts,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(driftDatabase(name: 'exsy_db'));

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 8;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(localCategories);
      }
      if (from < 3) {
        await m.createTable(merchantAliases);
      }
      if (from < 4) {
        await m.createTable(spaces);
        await m.createTable(bankAccounts);
        await m.createTable(upiAppAccounts);
        await m.createTable(appSettings);
        await m.addColumn(localTransactions, localTransactions.spaceId);
        await m.addColumn(localTransactions, localTransactions.bankAccountId);
      }
      if (from < 5) {
        await m.createTable(captureLogs);
      }
      if (from < 6) {
        await m.createTable(paymentAttempts);
      }
      if (from >= 6 && from < 7) {
        await m.addColumn(paymentAttempts, paymentAttempts.seenAfterPin);
        await m.addColumn(paymentAttempts, paymentAttempts.seenAt);
      }
      if (from < 8) {
        await m.addColumn(localTransactions, localTransactions.appPackage);
        await m.addColumn(localTransactions, localTransactions.note);
        // Until 1.2 only GPay's screens were read; a notification's app
        // is in the capture log, and GPay's "X paid you ₹Y" says it
        // for ones from before the log existed.
        await customStatement(
          "UPDATE local_transactions SET app_package = 'com.google.android.apps.nbu.paisa.user' "
          "WHERE source = 'upi_screen'",
        );
        if (from >= 5) {
          await customStatement(
            'UPDATE local_transactions SET app_package = ('
            'SELECT l.package_name FROM capture_logs l WHERE l.package_name IS NOT NULL '
            "AND trim(l.sender || char(10) || l.body) = local_transactions.raw_text LIMIT 1) "
            "WHERE source = 'android_notification'",
          );
        }
        await customStatement(
          "UPDATE local_transactions SET app_package = 'com.google.android.apps.nbu.paisa.user' "
          "WHERE source = 'android_notification' AND app_package IS NULL AND raw_text LIKE '% paid you ₹%'",
        );
      }
    },
  );

  // --- Capture log ---

  /// Writes what became of a captured message; returns how many times it
  /// has now been tried (only failures are retried).
  Future<int> recordCapture(CaptureLogsCompanion entry) async {
    final previous = await (select(
      captureLogs,
    )..where((l) => l.id.equals(entry.id.value))).getSingleOrNull();
    final attempts = (previous?.attempts ?? 0) + 1;
    await into(captureLogs)
        .insertOnConflictUpdate(entry.copyWith(attempts: Value(attempts)));
    return attempts;
  }

  Stream<List<CaptureLog>> watchCaptureLog() =>
      (select(captureLogs)..orderBy([(l) => OrderingTerm.desc(l.at)])).watch();

  Future<List<CaptureLog>> captureLogOnce() =>
      (select(captureLogs)..orderBy([(l) => OrderingTerm.desc(l.at)])).get();

  Future<void> pruneCaptureLog(DateTime before) {
    return (delete(
      captureLogs,
    )..where((l) => l.loggedAt.isSmallerThanValue(before))).go();
  }

  // --- Payment attempts ---

  Future<void> insertAttempt(PaymentAttemptsCompanion attempt) =>
      into(paymentAttempts).insert(attempt);

  Future<List<PaymentAttempt>> pendingAttemptsOnce() =>
      (select(paymentAttempts)..where((a) => a.status.equals('pending'))).get();

  Stream<List<PaymentAttempt>> watchPendingAttempts() =>
      (select(paymentAttempts)
            ..where((a) => a.status.equals('pending'))
            ..orderBy([(a) => OrderingTerm.asc(a.startedAt)]))
          .watch();

  Future<void> markAttemptSeen(
    String id, {
    required String seen,
    required DateTime at,
  }) {
    return (update(paymentAttempts)..where((a) => a.id.equals(id))).write(
      PaymentAttemptsCompanion(seenAfterPin: Value(seen), seenAt: Value(at)),
    );
  }

  Future<void> settleAttempt(
    String id, {
    required String status,
    required String by,
    String? transactionId,
  }) {
    return (update(paymentAttempts)..where((a) => a.id.equals(id))).write(
      PaymentAttemptsCompanion(
        status: Value(status),
        settledBy: Value(by),
        transactionId: Value(transactionId),
      ),
    );
  }

  // --- Spaces, bank accounts, settings ---

  Stream<List<Space>> watchSpaces() =>
      (select(spaces)..orderBy([(s) => OrderingTerm.asc(s.createdAt)])).watch();

  Future<List<Space>> allSpacesOnce() =>
      (select(spaces)..orderBy([(s) => OrderingTerm.asc(s.createdAt)])).get();

  Future<void> upsertSpace(SpacesCompanion space) =>
      into(spaces).insertOnConflictUpdate(space);

  Stream<List<BankAccount>> watchBankAccounts() => (select(
    bankAccounts,
  )..orderBy([(a) => OrderingTerm.asc(a.createdAt)])).watch();

  Future<List<BankAccount>> allBankAccountsOnce() => select(bankAccounts).get();

  Future<void> upsertBankAccount(BankAccountsCompanion account) =>
      into(bankAccounts).insertOnConflictUpdate(account);

  Future<void> updateBankAccount(String id, BankAccountsCompanion changes) {
    return (update(bankAccounts)..where((a) => a.id.equals(id))).write(changes);
  }

  Stream<Map<String, String>> watchUpiAppAccounts() => select(upiAppAccounts)
      .watch()
      .map((rows) => {for (final r in rows) r.packageName: r.bankAccountId});

  Future<Map<String, String>> upiAppAccountsOnce() async => {
    for (final r in await select(upiAppAccounts).get())
      r.packageName: r.bankAccountId,
  };

  Future<void> setUpiAppAccount(String packageName, String bankAccountId) {
    return into(upiAppAccounts).insertOnConflictUpdate(
      UpiAppAccountsCompanion.insert(
        packageName: packageName,
        bankAccountId: bankAccountId,
      ),
    );
  }

  Stream<String?> watchSetting(String key) =>
      (select(appSettings)..where((s) => s.key.equals(key)))
          .watchSingleOrNull()
          .map((row) => row?.value);

  Future<String?> setting(String key) async => (await (select(
    appSettings,
  )..where((s) => s.key.equals(key))).getSingleOrNull())?.value;

  Future<void> setSetting(String key, String value) {
    return into(appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: key, value: value),
    );
  }

  /// How many transactions each bank account has.
  Future<Map<String, int>> transactionCountsByAccount() async {
    final count = localTransactions.clientId.count();
    final query = selectOnly(localTransactions)
      ..addColumns([localTransactions.bankAccountId, count])
      ..where(localTransactions.bankAccountId.isNotNull())
      ..groupBy([localTransactions.bankAccountId]);
    return {
      for (final row in await query.get())
        row.read(localTransactions.bankAccountId)!: row.read(count)!,
    };
  }

  /// Moves an account's transactions to [spaceId] (null: out of every
  /// space).
  Future<void> moveAccountTransactions(String accountId, String? spaceId) {
    return (update(localTransactions)
          ..where((t) => t.bankAccountId.equals(accountId)))
        .write(LocalTransactionsCompanion(spaceId: Value(spaceId)));
  }

  /// Files records read from UPI apps that were saved under no space and no
  /// account - before 2.2, when no account was tracked - into [spaceId].
  /// Bank texts under no space stay there: they're an untracked account's.
  Future<int> fileStrayAppRecords(String spaceId) {
    return (update(localTransactions)..where(
          (t) =>
              t.spaceId.isNull() &
              t.bankAccountId.isNull() &
              t.source.isIn(const ['upi_screen', 'android_notification']),
        ))
        .write(LocalTransactionsCompanion(spaceId: Value(spaceId)));
  }

  /// Files rows from before spaces existed into [spaceId] - setup's last step.
  Future<void> assignUnfiledTransactions(String spaceId) {
    return (update(localTransactions)..where((t) => t.spaceId.isNull())).write(
      LocalTransactionsCompanion(spaceId: Value(spaceId)),
    );
  }

  Stream<List<LocalTransaction>> watchAllTransactions() {
    return (select(
      localTransactions,
    )..orderBy([(t) => OrderingTerm.desc(t.occurredAt)])).watch();
  }

  Future<List<LocalTransaction>> allTransactionsOnce() =>
      select(localTransactions).get();

  Future<DateTime?> latestOccurredAt(String source) {
    final latest = localTransactions.occurredAt.max();
    final query = selectOnly(localTransactions)
      ..addColumns([latest])
      ..where(localTransactions.source.equals(source));
    return query.map((row) => row.read(latest)).getSingle();
  }

  Future<List<LocalTransaction>> creditsNear({
    required int amountPaise,
    required DateTime at,
    required Duration window,
  }) {
    return (select(localTransactions)..where(
          (t) =>
              t.direction.equals('credit') &
              t.amountPaise.equals(amountPaise) &
              t.occurredAt.isBetweenValues(at.subtract(window), at.add(window)),
        ))
        .get();
  }

  /// Payments of exactly this amount near [at] recorded from the paying
  /// app's own screens - the candidates a bank SMS for the same payment
  /// would belong to.
  Future<List<LocalTransaction>> appPaymentsNear({
    required int amountPaise,
    required DateTime at,
    required Duration window,
  }) {
    return (select(localTransactions)..where(
          (t) =>
              t.source.equals('upi_screen') &
              t.direction.equals('debit') &
              t.amountPaise.equals(amountPaise) &
              t.occurredAt.isBetweenValues(at.subtract(window), at.add(window)),
        ))
        .get();
  }

  /// Transactions from [start] up to (not including) [end].
  Future<List<LocalTransaction>> transactionsBetween(
    DateTime start,
    DateTime end,
  ) {
    return (select(localTransactions)..where(
          (t) =>
              t.occurredAt.isBiggerOrEqualValue(start) &
              t.occurredAt.isSmallerThanValue(end),
        ))
        .get();
  }

  /// Every debit of [amountPaise] within [window] of [at], however it was
  /// recorded.
  Future<List<LocalTransaction>> debitsNear({
    required int amountPaise,
    required DateTime at,
    required Duration window,
  }) {
    return (select(localTransactions)..where(
          (t) =>
              t.direction.equals('debit') &
              t.amountPaise.equals(amountPaise) &
              t.occurredAt.isBetweenValues(at.subtract(window), at.add(window)),
        ))
        .get();
  }

  /// Bank SMS debits of [amountPaise] within [window] of [at].
  Future<List<LocalTransaction>> bankDebitsNear({
    required int amountPaise,
    required DateTime at,
    required Duration window,
  }) {
    return (select(localTransactions)..where(
          (t) =>
              t.source.equals('bank_sms') &
              t.direction.equals('debit') &
              t.amountPaise.equals(amountPaise) &
              t.occurredAt.isBetweenValues(at.subtract(window), at.add(window)),
        ))
        .get();
  }

  Future<bool> transactionExists(String clientId) async {
    final row = await (select(
      localTransactions,
    )..where((t) => t.clientId.equals(clientId))).getSingleOrNull();
    return row != null;
  }

  Stream<List<LocalCategory>> watchCategories() =>
      select(localCategories).watch();

  Future<List<LocalCategory>> allCategoriesOnce() =>
      select(localCategories).get();

  Future<void> replaceCategories(List<LocalCategoriesCompanion> categories) {
    return batch(
      (b) => b.insertAllOnConflictUpdate(localCategories, categories),
    );
  }

  Future<void> upsertTransaction(LocalTransactionsCompanion entry) {
    return into(localTransactions).insertOnConflictUpdate(entry);
  }

  /// Changes some fields of an existing row. Not an upsert: that would need
  /// every required column present, even though only the update half runs.
  Future<void> updateTransaction(
    String clientId,
    LocalTransactionsCompanion changes,
  ) {
    return (update(
      localTransactions,
    )..where((t) => t.clientId.equals(clientId))).write(changes);
  }

  /// The categories every exsy starts with - the same ids the Mac server
  /// seeded before 2.0, so records from then keep theirs. Adds whichever
  /// are missing; never changes one that's there.
  Future<void> ensureDefaultCategories() {
    return batch(
      (b) => b.insertAll(localCategories, [
        for (final (i, (name, icon, color)) in const [
          ('Food & Dining', '🍔', '#F59E0B'),
          ('Groceries', '🛒', '#10B981'),
          ('Transport', '🚕', '#3B82F6'),
          ('Shopping', '🛍️', '#EC4899'),
          ('Bills & Utilities', '🧾', '#EF4444'),
          ('Entertainment', '🎬', '#8B5CF6'),
          ('Health', '💊', '#14B8A6'),
          ('Transfers', '🔁', '#6B7280'),
          ('Other', '📦', '#9CA3AF'),
        ].indexed)
          LocalCategoriesCompanion.insert(
            id: '00000000-0000-0000-0000-${(i + 1).toString().padLeft(12, '0')}',
            name: name,
            icon: Value(icon),
            color: Value(color),
          ),
      ], mode: InsertMode.insertOrIgnore),
    );
  }

  /// Empties the phone of one account's records, at sign-out - after
  /// they've been backed up. Categories stay: every account has the same.
  Future<void> clearAccountRecords() {
    return transaction(() async {
      for (final TableInfo<Table, Object?> table in [
        localTransactions,
        spaces,
        bankAccounts,
        upiAppAccounts,
        appSettings,
        captureLogs,
        paymentAttempts,
        merchantAliases,
      ]) {
        await delete(table).go();
      }
    });
  }

  /// Keyed by raw merchant string, so any tile showing that same raw payee
  /// can look up its nickname without a join.
  Stream<Map<String, String>> watchMerchantAliases() {
    return select(merchantAliases)
        .watch()
        .map((rows) => {for (final row in rows) row.rawMerchant: row.nickname});
  }

  Future<void> setMerchantAlias({
    required String rawMerchant,
    required String nickname,
  }) {
    return into(merchantAliases).insertOnConflictUpdate(
      MerchantAliasesCompanion.insert(
        rawMerchant: rawMerchant,
        nickname: nickname,
      ),
    );
  }

  Future<void> removeMerchantAlias(String rawMerchant) {
    return (delete(
      merchantAliases,
    )..where((a) => a.rawMerchant.equals(rawMerchant))).go();
  }
}
