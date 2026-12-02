import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart' show PlatformException;
import 'package:uuid/uuid.dart';

import '../local/app_database.dart';
import '../sms/sms_bridge.dart';
import '../sms/sms_capture.dart';
import 'account_matching.dart';

/// One account's place in the setup plan: tracked in the space at
/// [spaceIndex], or left out when that's null.
typedef AccountChoice = ({AccountRef ref, int? spaceIndex});

/// The user's spaces and bank accounts: first-run setup, and changes after.
class AccountsService {
  AccountsService({required this.db, required this.sms, required this.bridge});

  final AppDatabase db;
  final SmsCapture sms;
  final SmsBridge bridge;

  static const _uuid = Uuid();

  /// The accounts named in the user's bank SMS since the start of last
  /// month, busiest first. Saves nothing.
  Future<List<DiscoveredAccount>> discover() async {
    final messages = await bridge.readSince(
      SmsCapture.backfillStart(DateTime.now()),
    );
    return discoverAccounts([
      for (final m in messages)
        (sender: m.sender, body: m.body, at: m.receivedAt),
    ]);
  }

  /// Finishes setup: creates [spaceNames], files each account into its
  /// space (or leaves it untracked), files transactions saved before spaces
  /// existed, then reads the tracked accounts' SMS history in. The filing
  /// happens all at once or not at all, so a failed setup can be retried.
  Future<void> completeSetup({
    required List<String> spaceNames,
    required List<AccountChoice> accounts,
  }) async {
    final now = DateTime.now();
    final spaceIds = [for (final _ in spaceNames) _uuid.v4()];
    await db.transaction(() async {
      for (final (i, name) in spaceNames.indexed) {
        await db.upsertSpace(
          SpacesCompanion.insert(
            id: spaceIds[i],
            name: name.trim(),
            createdAt: now.add(Duration(milliseconds: i)),
          ),
        );
      }
      for (final choice in accounts) {
        await db.upsertBankAccount(
          BankAccountsCompanion.insert(
            id: _uuid.v4(),
            bank: choice.ref.bank,
            digits: choice.ref.digits,
            spaceId: Value(
              choice.spaceIndex == null ? null : spaceIds[choice.spaceIndex!],
            ),
            createdAt: now,
          ),
        );
      }

      // Earlier bank SMS rows go with their account (and stay out of sight
      // if it isn't tracked); everything else joins the first space.
      final saved = await db.allBankAccountsOnce();
      for (final t in await db.allTransactionsOnce()) {
        if (t.spaceId != null) continue;
        final ref = t.source == 'bank_sms'
            ? AccountRef.fromRawText(t.rawText)
            : null;
        final account = ref == null ? null : matchAccount(saved, ref);
        if (ref != null && account?.spaceId == null) continue;
        await db.updateTransaction(
          t.clientId,
          LocalTransactionsCompanion(
            spaceId: Value(account?.spaceId ?? spaceIds.first),
            bankAccountId: Value(account?.id),
          ),
        );
      }
      await db.setSetting(currentSpaceKey, spaceIds.first);
    });

    // A failed read isn't worth holding setup up for: the next scan reads
    // from the newest bank SMS on record, or the start of last month.
    try {
      await sms.backfill(since: SmsCapture.backfillStart(now));
    } on PlatformException catch (_) {}
    await db.setSetting(setupDoneKey, '1');
  }

  Future<String> createSpace(String name) async {
    final id = _uuid.v4();
    await db.upsertSpace(
      SpacesCompanion.insert(
        id: id,
        name: name.trim(),
        createdAt: DateTime.now(),
      ),
    );
    return id;
  }

  Future<void> renameSpace(String id, String name) async {
    final space = (await db.allSpacesOnce()).firstWhere((s) => s.id == id);
    await db.upsertSpace(
      space.toCompanion(true).copyWith(name: Value(name.trim())),
    );
  }

  Future<void> setCurrentSpace(String id) => db.setSetting(currentSpaceKey, id);

  /// Tracks an account in [spaceId] - a newly found one, or one moved from
  /// another space: its transactions move with it, and its SMS history since
  /// the start of last month comes in.
  Future<void> trackAccount(String accountId, String spaceId) async {
    await db.updateBankAccount(
      accountId,
      BankAccountsCompanion(
        spaceId: Value(spaceId),
        pending: const Value(false),
      ),
    );
    await db.moveAccountTransactions(accountId, spaceId);
    await sms.backfill(
      since: SmsCapture.backfillStart(DateTime.now()),
      accountIds: {accountId},
    );
  }

  /// Stops tracking an account: its alerts are ignored from now on, and its
  /// transactions leave every space (they stay stored, out of sight).
  Future<void> ignoreAccount(String accountId) async {
    await db.updateBankAccount(
      accountId,
      const BankAccountsCompanion(spaceId: Value(null), pending: Value(false)),
    );
    await db.moveAccountTransactions(accountId, null);
  }

  /// Adds an account by hand (no SMS access, or no alert from it yet) to
  /// [spaceId] and reads in any SMS history it has. One exsy already knows
  /// - left out, or waiting to be asked about - is tracked there instead.
  Future<void> addAccount(AccountRef account, {required String spaceId}) async {
    final known = matchAccount(await db.allBankAccountsOnce(), account);
    if (known != null) return trackAccount(known.id, spaceId);
    final id = _uuid.v4();
    await db.upsertBankAccount(
      BankAccountsCompanion.insert(
        id: id,
        bank: account.bank,
        digits: account.digits,
        spaceId: Value(spaceId),
        createdAt: DateTime.now(),
      ),
    );
    await sms.backfill(
      since: SmsCapture.backfillStart(DateTime.now()),
      accountIds: {id},
    );
  }

  /// Files [packageName]'s "money received" notifications under
  /// [accountId] from now on.
  Future<void> setReceivingAccount(String packageName, String accountId) {
    return db.setUpiAppAccount(packageName, accountId);
  }
}
