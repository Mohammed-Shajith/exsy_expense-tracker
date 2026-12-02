import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:uuid/uuid.dart';

import '../accounts/account_matching.dart';
import '../capture/capture_journal.dart';
import '../categories/category_suggester.dart';
import '../local/app_database.dart';
import '../transactions/transaction_repository.dart';
import 'bank_sms_parser.dart';
import 'sms_bridge.dart';

/// Turns bank alert SMS into transactions. Runs when the app opens or
/// resumes, so captures appear the moment the user looks - no background
/// service for the OS to kill.
///
/// An alert only counts when it names one of the user's own accounts - the
/// bank's sender plus the account's digits - and it's filed into that
/// account's space. Alerts for an account exsy hasn't seen are held back
/// until the user says whether to track it; accounts they chose not to
/// track are ignored.
class SmsCapture {
  SmsCapture({
    required this.bridge,
    required this.transactions,
    required this.db,
    required this.journal,
  });

  final SmsBridge bridge;
  final TransactionRepository transactions;
  final AppDatabase db;
  final CaptureJournal journal;

  static const _uuid = Uuid();

  /// How far back the first read goes: from the start of last month, so the
  /// current month is complete from day one and there's a whole month to
  /// compare it with.
  static DateTime backfillStart(DateTime now) =>
      DateTime(now.year, now.month - 1);

  /// Reads run one at a time: a history read asked for while a scan is
  /// under way waits for it instead of being dropped.
  Future<void> _queue = Future.value();

  /// Set once the inbox has been read again for the accounts exsy couldn't
  /// recognise before 2.2 - IOB's, whose texts show two digits.
  static const _accountsRescanKey = 'accounts_rescan_2_2';

  /// How far back that one read goes.
  static const rescanDays = 30;

  /// Saves transactions from bank SMS received since the newest one already
  /// stored; returns how many were new. The first time after 2.2 it reads
  /// the last [rescanDays] days, so an account whose texts went unrecognised
  /// is found and asked about. Does nothing until setup is done - setup's
  /// own read files the history.
  Future<int> scanNew() async {
    if (await db.setting(setupDoneKey) != '1') return 0;
    return _serially(() async {
      final latest = await db.latestOccurredAt('bank_sms');
      var since =
          latest?.subtract(const Duration(minutes: 1)) ??
          backfillStart(DateTime.now());
      final rescan =
          await db.setting(_accountsRescanKey) != '1' &&
          await bridge.hasPermission();
      if (rescan) {
        final lookBack = DateTime.now().subtract(
          const Duration(days: rescanDays),
        );
        if (lookBack.isBefore(since)) since = lookBack;
      }
      final saved = await _capture(since: since, noteNewAccounts: true);
      if (rescan) await db.setSetting(_accountsRescanKey, '1');
      return saved;
    });
  }

  /// Re-reads SMS since [since], for [accountIds] only when given - when
  /// the user starts tracking an account, its history comes in too.
  Future<int> backfill({required DateTime since, Set<String>? accountIds}) {
    return _serially(() => _capture(since: since, onlyAccountIds: accountIds));
  }

  Future<int> _serially(Future<int> Function() read) {
    final run = _queue.then((_) => read());
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<int> _capture({
    required DateTime since,
    Set<String>? onlyAccountIds,
    bool noteNewAccounts = false,
  }) async {
    if (!await bridge.hasPermission()) return 0;
    final messages = await bridge.readSince(since);
    if (messages.isEmpty) return 0;

    final accounts = [...await db.allBankAccountsOnce()];
    final categories = await db.allCategoriesOnce();
    var saved = 0;
    for (final sms in messages) {
      // One message that fails mustn't stop the rest - before, a single
      // bad alert could block every later one, on every scan.
      CaptureOutcome? outcome;
      String? detail;
      try {
        outcome = await captureAlert(
          sender: sms.sender,
          body: sms.body,
          at: sms.receivedAt,
          accounts: accounts,
          categories: categories,
          noteNewAccounts: noteNewAccounts,
          onlyAccountIds: onlyAccountIds,
        );
      } catch (e) {
        outcome = CaptureOutcome.error;
        detail = '$e';
      }
      if (outcome == CaptureOutcome.saved) saved++;
      if (outcome != null && _worthLogging(outcome, sms.body)) {
        await journal.record(
          id: CaptureJournal.inboxId(
            sender: sms.sender,
            body: sms.body,
            at: sms.receivedAt,
          ),
          source: 'sms_inbox',
          sender: sms.sender,
          body: sms.body,
          at: sms.receivedAt,
          outcome: outcome.name,
          detail: detail,
        );
      }
    }
    return saved;
  }

  /// Every inbox read sees old messages again, and most business SMS are
  /// OTPs and notices: only what says something about capture is logged.
  static bool _worthLogging(CaptureOutcome outcome, String body) =>
      switch (outcome) {
        CaptureOutcome.duplicate => false,
        CaptureOutcome.notPayment => _moneyWords.hasMatch(body),
        _ => true,
      };

  static final _moneyWords = RegExp(
    r'\b(debited|credited|spent|withdrawn|deposited|received|paid|sent)\b',
    caseSensitive: false,
  );

  /// Saves one bank alert if it passes both checks - a bank sender and one
  /// of the user's tracked accounts - and says what happened to it. An
  /// account seen for the first time is added to [accounts] as pending
  /// when [noteNewAccounts]; with [onlyAccountIds], alerts for other
  /// accounts are passed over (returns null).
  Future<CaptureOutcome?> captureAlert({
    required String sender,
    required String body,
    required DateTime at,
    required List<BankAccount> accounts,
    required List<LocalCategory> categories,
    bool noteNewAccounts = true,
    Set<String>? onlyAccountIds,
  }) async {
    final parsed = BankSmsParser.parse(sender, body);
    if (parsed == null) return CaptureOutcome.notPayment;
    final ref = AccountRef.fromSms(sender, body);
    if (ref == null) return CaptureOutcome.noAccount;
    final account = matchAccount(accounts, ref);
    if (account == null) {
      if (noteNewAccounts) accounts.add(await notePending(ref));
      return CaptureOutcome.newAccount;
    }
    if (account.spaceId == null)
      return account.pending
          ? CaptureOutcome.newAccount
          : CaptureOutcome.untracked;
    if (onlyAccountIds != null && !onlyAccountIds.contains(account.id))
      return null;
    final isNew = await transactions.addBankSmsTransactionIfNew(
      amountPaise: parsed.amountPaise,
      direction: parsed.direction,
      dedupeKey: dedupeKey(parsed, body),
      merchant: parsed.payee,
      categoryId: CategorySuggester.suggest(parsed.payee, categories)?.id,
      occurredAt: at,
      rawText: '$sender\n$body',
      spaceId: account.spaceId,
      bankAccountId: account.id,
    );
    return isNew ? CaptureOutcome.saved : CaptureOutcome.duplicate;
  }

  /// Remembers an account seen for the first time after setup - in a bank
  /// text, or named by a UPI app's alert - so the user is asked whether to
  /// track it.
  Future<BankAccount> notePending(AccountRef ref) async {
    final account = BankAccountsCompanion.insert(
      id: _uuid.v4(),
      bank: ref.bank,
      digits: ref.digits,
      pending: const Value(true),
      createdAt: DateTime.now(),
    );
    await db.upsertBankAccount(account);
    return BankAccount(
      id: account.id.value,
      bank: ref.bank,
      digits: ref.digits,
      pending: true,
      createdAt: account.createdAt.value,
    );
  }

  /// Identifies one real-world transaction across duplicate alerts. The
  /// bank's reference number when there is one; otherwise the message text
  /// itself, since duplicate alerts are word-for-word identical. Direction is
  /// included so a transfer between the user's own accounts - one debit and
  /// one credit sharing a reference - keeps both sides.
  static String dedupeKey(ParsedBankSms parsed, String body) {
    final identity =
        parsed.reference ??
        body.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    return '${parsed.direction}:$identity';
  }
}

/// Set once first-run setup has filed the user's accounts into spaces.
const setupDoneKey = 'setup_done';

/// The space on screen.
const currentSpaceKey = 'current_space';
