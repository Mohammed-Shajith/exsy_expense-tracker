import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../accounts/account_matching.dart';
import '../categories/category_suggester.dart';
import '../local/app_database.dart';
import '../notifications/upi_credit_parser.dart';
import '../sms/bank_sms_parser.dart';
import '../sms/sms_capture.dart';
import '../transactions/transaction_repository.dart';
import 'capture_inbox.dart';
import 'capture_journal.dart';
import 'payment_screen.dart';

/// Turns what the phone caught into transactions: UPI apps' "money
/// received" notifications become credits, filed under the account that
/// app receives into; payments seen starting on GPay's PIN screen are
/// recorded once something shows they went through; bank alerts - shown by
/// the Messages app or Truecaller, or caught as SMS on arrival - go through
/// the same two checks as SMS read from the inbox.
///
/// Items stay on the phone's capture inbox until they're handled here, so
/// nothing caught is lost if the app dies midway. Each is handled on its
/// own - one that fails is retried next time, up to three tries, without
/// holding up the rest - and every outcome goes in the capture log.
class CaptureProcessor {
  CaptureProcessor({
    required this.inbox,
    required this.sms,
    required this.transactions,
    required this.db,
    required this.journal,
  });

  final CaptureInboxBridge inbox;
  final SmsCapture sms;
  final TransactionRepository transactions;
  final AppDatabase db;
  final CaptureJournal journal;

  static const _maxAttempts = 3;
  static const _uuid = Uuid();

  /// How far apart a payment's PIN screen and what confirms it can be.
  static const confirmWindow = Duration(minutes: 30);

  /// How long after a payment's PIN screen what the app shows next is
  /// taken as that payment's outcome. The reader watches for two minutes
  /// after the latest PIN screen; a payment's PIN screen may be shown for
  /// a while, or again, after it started.
  static const afterPinWindow = Duration(minutes: 10);

  /// How long a success screen waits before the payment is recorded, in
  /// case the app's failure screen follows it.
  static const _successSettle = Duration(seconds: 15);

  bool _running = false;

  /// Set once records saved under no space - before 2.2, when no account
  /// was tracked - have been filed into the space on screen.
  static const _straysFiledKey = 'strays_filed';

  /// Handles everything waiting; returns how many transactions were saved.
  /// Leaves the inbox alone until setup is done, so nothing caught before
  /// then is lost.
  Future<int> processPending() async {
    if (_running) return 0;
    if (await db.setting(setupDoneKey) != '1') return 0;
    _running = true;
    try {
      await _fileStrays();
      final items = await inbox.pending();
      if (items.isEmpty) {
        await _settleByBankAlerts();
        await _settleByScreens();
        await _catchUpCategories();
        return 0;
      }
      final accounts = [...await db.allBankAccountsOnce()];
      final appAccounts = await db.upiAppAccountsOnce();
      final categories = await db.allCategoriesOnce();
      final handled = <String>[];
      var saved = 0;
      for (final item in items) {
        CaptureOutcome outcome;
        String? detail;
        try {
          outcome = item.isPaymentScreen
              ? await _screen(item, accounts, appAccounts, categories)
              : item.isBankAlert
              ? await _bankAlert(item, accounts, categories)
              : await _upiCredit(item, accounts, appAccounts);
        } catch (e, stack) {
          outcome = CaptureOutcome.error;
          detail = '$e';
          debugPrint('capture failed for ${item.id}: $e\n$stack');
        }
        final attempts = await journal.record(
          id: item.id,
          source: item.source,
          packageName: item.packageName,
          sender: item.sender,
          body: item.body,
          at: item.at,
          outcome: outcome.name,
          detail: detail ?? item.meta,
        );
        if (outcome == CaptureOutcome.saved) saved++;
        if (outcome != CaptureOutcome.error || attempts >= _maxAttempts)
          handled.add(item.id);
      }
      await inbox.acknowledge(handled);
      // An alert saved just now - here, or by the inbox scan before this -
      // may be what confirms a payment seen starting.
      await _settleByBankAlerts();
      await _settleByScreens();
      await _catchUpCategories();
      unawaited(journal.prune());
      return saved;
    } finally {
      _running = false;
    }
  }

  Future<CaptureOutcome> _bankAlert(
    CapturedItem item,
    List<BankAccount> accounts,
    List<LocalCategory> categories,
  ) async {
    if (!BankSmsParser.isSenderId(item.sender))
      return CaptureOutcome.notBankSender;
    final outcome = await sms.captureAlert(
      sender: item.sender,
      body: item.body,
      at: item.at,
      accounts: accounts,
      categories: categories,
    );
    return outcome ?? CaptureOutcome.untracked;
  }

  /// Money received, from a UPI app's alert: filed under the account the
  /// alert names, else the one that app receives into - or, with neither,
  /// in the space on screen. Never dropped: unlike a bank SMS, a
  /// notification can't be read again later.
  Future<CaptureOutcome> _upiCredit(
    CapturedItem item,
    List<BankAccount> accounts,
    Map<String, String> appAccounts,
  ) async {
    final credit = UpiCreditParser.parse(item.sender, item.body);
    if (credit == null) return CaptureOutcome.notPayment;
    final account =
        await _namedAccount(credit, accounts) ??
        await receivingAccount(item.packageName ?? '', accounts, appAccounts);
    final isNew = await transactions.addUpiCreditIfNew(
      amountPaise: credit.amountPaise,
      payer: credit.payer,
      // When it was posted, not when the app got round to it.
      occurredAt: item.at,
      rawText: '${item.sender}\n${item.body}'.trim(),
      spaceId: await _spaceFor(account),
      bankAccountId: account?.id,
      appPackage: item.packageName,
    );
    return isNew ? CaptureOutcome.saved : CaptureOutcome.duplicate;
  }

  /// The account a UPI app's alert says the money went into. BHIM names the
  /// bank and four digits ("INDIAN OVERSEAS BANK account(XX7742)"): an
  /// account exsy doesn't know yet is noted, and the user asked whether to
  /// track it; a known one gets the fuller digits (IOB's texts show only
  /// "54"). Navi names only the bank: that's enough when the user tracks
  /// one account there.
  Future<BankAccount?> _namedAccount(
    ParsedUpiCredit credit,
    List<BankAccount> accounts,
  ) async {
    final bank = credit.bank;
    if (bank == null) return null;
    final digits = credit.accountDigits;
    if (digits == null) {
      final tracked = accounts
          .where((a) => a.bank == bank && a.spaceId != null)
          .toList();
      return tracked.length == 1 ? tracked.single : null;
    }
    final known = matchAccount(
      accounts,
      AccountRef(bank: bank, digits: digits),
    );
    if (known == null) {
      final noted = await sms.notePending(
        AccountRef(bank: bank, digits: digits),
      );
      accounts.add(noted);
      return noted;
    }
    if (digits.length <= known.digits.length) return known;
    await db.updateBankAccount(
      known.id,
      BankAccountsCompanion(digits: Value(digits)),
    );
    final fuller = known.copyWith(digits: digits);
    accounts[accounts.indexOf(known)] = fuller;
    return fuller;
  }

  /// Where a record goes: its account's space - none, if the user chose not
  /// to track that account - or the space on screen when exsy can't tell
  /// the account, or is still asking about it.
  Future<String?> _spaceFor(BankAccount? account) async {
    if (account != null && !account.pending) return account.spaceId;
    return homeSpace();
  }

  /// The space on screen, or the first one if that's gone.
  Future<String?> homeSpace() async {
    final spaces = await db.allSpacesOnce();
    final current = await db.setting(currentSpaceKey);
    return (spaces.where((s) => s.id == current).firstOrNull ??
            spaces.firstOrNull)
        ?.id;
  }

  Future<void> _fileStrays() async {
    if (await db.setting(_straysFiledKey) == '1') return;
    final home = await homeSpace();
    if (home == null) return;
    await db.fileStrayAppRecords(home);
    await db.setSetting(_straysFiledKey, '1');
  }

  Future<CaptureOutcome> _screen(
    CapturedItem item,
    List<BankAccount> accounts,
    Map<String, String> appAccounts,
    List<LocalCategory> categories,
  ) async {
    if (item.body == AfterPinMarker.hidden)
      return _seenAfterPin(item, 'success');
    if (item.body == AfterPinMarker.other) return _seenAfterPin(item, 'other');
    if (PaymentScreen.parse(item.body) != null)
      return _paymentScreen(item, accounts, appAccounts, categories);
    final pin = PinScreen.parse(item.body);
    if (pin != null) return _paymentStarted(pin, item);
    final failed = FailedPaymentScreen.parse(item.body);
    if (failed != null) return _paymentFailed(failed, item);
    final chat = ChatPayment.parseAll(item.body, seenAt: item.at);
    if (chat.isNotEmpty)
      return _fromChat(chat, item, accounts, appAccounts, categories);
    final details = PaymentDetails.parse(item.body);
    if (details != null)
      return _fromDetails(details, item, accounts, appAccounts, categories);
    final history = HistoryEntry.parseAll(item.body, seenAt: item.at);
    if (history.isNotEmpty)
      return _fromHistory(history, item, accounts, appAccounts, categories);
    return CaptureOutcome.notPayment;
  }

  Future<void> _catchUpCategories() async {
    await transactions.categorizeUncategorized(await db.allCategoriesOnce());
  }

  /// Marks a record whose time the history list didn't give.
  static const _noTime = '(no time shown)';

  /// GPay's transaction history: every payment it lists, to people and
  /// shops, in and out. An entry counts as already recorded when a
  /// transaction of the same amount and direction exists that day - names
  /// can't be relied on ("I csk SHAWARMA" in SBI's SMS is "l csk SHAWARMA"
  /// in GPay) - and the same day's same amount listed twice is two
  /// payments. So reading the list again, or a part of it, adds nothing.
  Future<CaptureOutcome> _fromHistory(
    List<HistoryEntry> entries,
    CapturedItem item,
    List<BankAccount> accounts,
    Map<String, String> appAccounts,
    List<LocalCategory> categories,
  ) async {
    final groups = <String, List<HistoryEntry>>{};
    for (final entry in entries) {
      groups
          .putIfAbsent(
            '${entry.direction}|${entry.amountPaise}|${entry.date}',
            () => [],
          )
          .add(entry);
    }
    final account = await receivingAccount(
      item.packageName ?? '',
      accounts,
      appAccounts,
    );
    var saved = 0;
    for (final group in groups.values) {
      final first = group.first;
      final day = await db.transactionsBetween(
        first.date,
        first.date.add(const Duration(days: 1)),
      );
      final recorded = day
          .where(
            (t) =>
                t.direction == first.direction &&
                t.amountPaise == first.amountPaise,
          )
          .length;
      for (var n = recorded; n < group.length; n++) {
        final entry = group[n];
        final debit = entry.direction == 'debit';
        final added = await transactions.addAppRecord(
          identity:
              'history:${entry.direction}|${entry.amountPaise}|${entry.date.toIso8601String()}|$n',
          direction: entry.direction,
          amountPaise: entry.amountPaise,
          payee: entry.payee,
          occurredAt: DateTime(
            entry.date.year,
            entry.date.month,
            entry.date.day,
            12,
          ),
          rawText:
              '${debit ? 'Paid to' : 'Received from'} ${entry.payee ?? 'someone'} - '
              "read from ${_appName(item.packageName)}'s transaction history $_noTime",
          categoryId: debit
              ? CategorySuggester.suggest(entry.payee, categories)?.id
              : null,
          spaceId: await _spaceFor(account),
          bankAccountId: account?.id,
          appPackage: item.packageName,
        );
        if (added) saved++;
      }
    }
    return saved > 0 ? CaptureOutcome.saved : CaptureOutcome.duplicate;
  }

  /// A payment's details in GPay: its exact time, its account and its UPI
  /// reference - the same number as the bank's SMS. Added to the record
  /// already made of it (from the history list, the chat, the PIN screen or
  /// the bank's alert), or recorded if there's none.
  Future<CaptureOutcome> _fromDetails(
    PaymentDetails details,
    CapturedItem item,
    List<BankAccount> accounts,
    Map<String, String> appAccounts,
    List<LocalCategory> categories,
  ) async {
    final dayStart = DateTime(
      details.at.year,
      details.at.month,
      details.at.day,
    );
    final sameDay =
        (await db.transactionsBetween(
              dayStart,
              dayStart.add(const Duration(days: 1)),
            ))
            .where(
              (t) =>
                  t.direction == details.direction &&
                  t.amountPaise == details.amountPaise,
            )
            .toList();
    final reference = details.reference;
    if (reference != null &&
        sameDay.any((t) => (t.rawText ?? '').contains(reference)))
      return CaptureOutcome.duplicate;

    final note =
        '— ${_appName(item.packageName)} details: ${DateFormat('d MMM y, h:mm a').format(details.at)}'
        '${reference == null ? '' : ', UPI transaction ID $reference'} —';
    final unreferenced = sameDay
        .where((t) => !(t.rawText ?? '').contains('UPI transaction ID'))
        .toList();
    final near =
        unreferenced
            .where(
              (t) =>
                  t.occurredAt.difference(details.at).abs() <
                  const Duration(minutes: 15),
            )
            .toList()
          ..sort(
            (a, b) => a.occurredAt
                .difference(details.at)
                .abs()
                .compareTo(b.occurredAt.difference(details.at).abs()),
          );
    final untimed = unreferenced
        .where((t) => (t.rawText ?? '').contains(_noTime))
        .toList();
    final match = near.firstOrNull ?? untimed.firstOrNull;
    if (match != null) {
      await transactions.enrich(
        match,
        note: note,
        exactTime: (match.rawText ?? '').contains(_noTime) ? details.at : null,
        payee: details.payee,
      );
      return CaptureOutcome.enriched;
    }

    final bank = BankSmsParser.bankFromFullName(details.bank);
    final named = bank == null || details.accountDigits == null
        ? null
        : matchAccount(
            accounts,
            AccountRef(bank: bank, digits: details.accountDigits!),
          );
    final account = named?.spaceId != null
        ? named
        : await receivingAccount(item.packageName ?? '', accounts, appAccounts);
    final debit = details.direction == 'debit';
    final added = await transactions.addAppRecord(
      identity:
          'details:${reference ?? '${details.direction}|${details.amountPaise}|${details.at.toIso8601String()}'}',
      direction: details.direction,
      amountPaise: details.amountPaise,
      payee: details.payee,
      occurredAt: details.at,
      rawText:
          '${debit ? 'Paid to' : 'Received from'} ${details.payee ?? 'someone'}\n$note',
      categoryId: debit
          ? CategorySuggester.suggest(details.payee, categories)?.id
          : null,
      spaceId: await _spaceFor(account),
      bankAccountId: account?.id,
      appPackage: item.packageName,
    );
    return added ? CaptureOutcome.saved : CaptureOutcome.duplicate;
  }

  /// A PIN screen: the payment is about to be made. Seen again within
  /// minutes (the PIN entered wrong, or backed out of and tried again), it's
  /// the same payment - unless that one's success screen already showed:
  /// then it's a second payment, even to the same person for the same
  /// amount.
  Future<CaptureOutcome> _paymentStarted(
    PinScreen pin,
    CapturedItem item,
  ) async {
    final pending = await db.pendingAttemptsOnce();
    final same = pending.any(
      (a) =>
          a.seenAfterPin != 'success' &&
          a.amountPaise == pin.amountPaise &&
          samePayee(a.payee, pin.payee) &&
          a.startedAt.difference(item.at).abs() < const Duration(minutes: 10),
    );
    if (same) return CaptureOutcome.duplicate;
    await db.insertAttempt(
      PaymentAttemptsCompanion.insert(
        id: _uuid.v4(),
        amountPaise: pin.amountPaise,
        payee: Value(pin.payee),
        bank: Value(pin.bank),
        packageName: item.packageName ?? '',
        startedAt: item.at,
        status: 'pending',
      ),
    );
    return CaptureOutcome.paymentStarted;
  }

  Future<CaptureOutcome> _paymentFailed(
    FailedPaymentScreen failed,
    CapturedItem item,
  ) async {
    final attempt = _closest(
      (await db.pendingAttemptsOnce()).where(
        (a) =>
            a.amountPaise == failed.amountPaise &&
            samePayee(a.payee, failed.payee) &&
            !a.startedAt.isAfter(item.at) &&
            item.at.difference(a.startedAt) < confirmWindow,
      ),
      item.at,
    );
    if (attempt == null) return CaptureOutcome.notPayment;
    await db.settleAttempt(attempt.id, status: 'failed', by: 'failure_screen');
    return CaptureOutcome.paymentFailed;
  }

  /// What the app showed after a payment's PIN screen, noted on the latest
  /// payment started there. Its success screen outranks anything else seen
  /// (a step on the way there, say); [_settleByScreens] acts on it.
  Future<CaptureOutcome> _seenAfterPin(CapturedItem item, String seen) async {
    final started = (await db.pendingAttemptsOnce()).where(
      (a) =>
          a.packageName == item.packageName &&
          !a.startedAt.isAfter(item.at) &&
          item.at.difference(a.startedAt) < afterPinWindow,
    );
    PaymentAttempt? latest;
    for (final a in started) {
      if (latest == null || a.startedAt.isAfter(latest.startedAt)) latest = a;
    }
    if (latest == null) return CaptureOutcome.notPayment;
    if (seen == 'success') {
      await db.markAttemptSeen(latest.id, seen: 'success', at: item.at);
      return CaptureOutcome.successSeen;
    }
    if (latest.seenAfterPin == null)
      await db.markAttemptSeen(latest.id, seen: 'other', at: item.at);
    return CaptureOutcome.pinLeft;
  }

  /// Settles payments by what showed after their PIN screen: one whose
  /// success screen showed is recorded - unless its failure screen came
  /// after, which settles it first. One that only went back to another
  /// screen was left; it stays open in case the bank's alert or the app's
  /// chat says otherwise, then is closed without asking. One after which
  /// nothing was seen waits for the user.
  Future<void> _settleByScreens() async {
    final now = DateTime.now();
    Duration? recheck;
    for (final attempt in await db.pendingAttemptsOnce()) {
      final seenAt = attempt.seenAt;
      if (attempt.seenAfterPin == 'success' && seenAt != null) {
        final wait = _successSettle - now.difference(seenAt);
        if (wait <= Duration.zero) {
          await confirmAttempt(attempt, by: 'success_screen');
        } else if (recheck == null || wait < recheck) {
          recheck = wait;
        }
      } else if (attempt.seenAfterPin == 'other' &&
          now.difference(attempt.startedAt) >= confirmWindow) {
        await db.settleAttempt(
          attempt.id,
          status: 'cancelled',
          by: 'left_pin_screen',
        );
      }
    }
    // Opened straight after paying: record it moments later rather than on
    // the next visit.
    if (recheck != null) {
      unawaited(
        Future<void>.delayed(
          recheck + const Duration(seconds: 1),
          processPending,
        ),
      );
    }
  }

  /// GPay's chat lists today's payments to that person, each with its
  /// amount and time. One matching a payment seen starting confirms it.
  /// One with nothing to match - its PIN screen missed, say because the
  /// phone had killed exsy just then - is recorded from the chat itself,
  /// unless it's already recorded some other way.
  Future<CaptureOutcome> _fromChat(
    List<ChatPayment> chat,
    CapturedItem item,
    List<BankAccount> accounts,
    Map<String, String> appAccounts,
    List<LocalCategory> categories,
  ) async {
    var confirmed = 0;
    var saved = 0;
    for (final line in chat.where((c) => c.status == 'paid' && c.at != null)) {
      final at = line.at!;
      final attempt = _closest(
        (await db.pendingAttemptsOnce()).where(
          (a) =>
              a.amountPaise == line.amountPaise &&
              samePayee(a.payee, line.payee) &&
              a.startedAt.difference(at).abs() < const Duration(minutes: 15),
        ),
        at,
      );
      if (attempt != null) {
        await confirmAttempt(attempt, by: 'chat');
        confirmed++;
        continue;
      }
      final recorded = await db.debitsNear(
        amountPaise: line.amountPaise,
        at: at,
        window: const Duration(minutes: 10),
      );
      if (recorded.any((t) => samePayee(t.merchant, line.payee))) continue;
      final account = await receivingAccount(
        item.packageName ?? '',
        accounts,
        appAccounts,
      );
      final result = await transactions.addScreenPaymentIfNew(
        amountPaise: line.amountPaise,
        payee: line.payee,
        occurredAt: at,
        identity:
            'chat:${line.payee.toLowerCase()}|${line.amountPaise}|${at.toIso8601String()}',
        rawText:
            "Paid to ${line.payee} - read from ${_appName(item.packageName)}'s chat",
        categoryId: CategorySuggester.suggest(line.payee, categories)?.id,
        spaceId: await _spaceFor(account),
        bankAccountId: account?.id,
        appPackage: item.packageName,
      );
      if (result.isNew) saved++;
    }
    return saved > 0
        ? CaptureOutcome.saved
        : confirmed > 0
        ? CaptureOutcome.paymentConfirmed
        : CaptureOutcome.duplicate;
  }

  /// A started payment the bank has since alerted - however the alert
  /// came in - is confirmed by it, and merged with it.
  Future<void> _settleByBankAlerts() async {
    for (final attempt in await db.pendingAttemptsOnce()) {
      final alerts = await db.bankDebitsNear(
        amountPaise: attempt.amountPaise,
        at: attempt.startedAt.add(confirmWindow ~/ 2),
        window: confirmWindow ~/ 2 + const Duration(minutes: 2),
      );
      if (alerts.isNotEmpty) await confirmAttempt(attempt, by: 'bank_alert');
    }
  }

  /// Records a started payment as made: confirmed by the app's chat, the
  /// bank's alert, or the user. Merges with the bank's alert if there is one.
  Future<void> confirmAttempt(
    PaymentAttempt attempt, {
    required String by,
  }) async {
    final accounts = await db.allBankAccountsOnce();
    final account = await _payingAccount(attempt, accounts);
    final categories = await db.allCategoriesOnce();
    final saved = await transactions.addScreenPaymentIfNew(
      amountPaise: attempt.amountPaise,
      payee: attempt.payee,
      occurredAt: attempt.startedAt,
      identity: 'attempt:${attempt.id}',
      rawText:
          'Paid to ${attempt.payee ?? 'someone'} in ${_appName(attempt.packageName)}'
          '${attempt.bank == null ? '' : ' from ${attempt.bank}'} - confirmed by ${_settledByLabel(by)}',
      categoryId: CategorySuggester.suggest(attempt.payee, categories)?.id,
      spaceId: await _spaceFor(account),
      bankAccountId: account?.id,
      appPackage: attempt.packageName,
    );
    await db.settleAttempt(
      attempt.id,
      status: 'confirmed',
      by: by,
      transactionId: saved.clientId,
    );
  }

  /// The user says a started payment didn't go through.
  Future<void> dismissAttempt(PaymentAttempt attempt) =>
      db.settleAttempt(attempt.id, status: 'failed', by: 'user');

  static String _settledByLabel(String by) => switch (by) {
    'success_screen' => "the app's success screen",
    'chat' => "the app's chat",
    'bank_alert' => "the bank's alert",
    _ => 'you',
  };

  /// The account a started payment came out of: the one at the bank its
  /// PIN screen named, if the user tracks exactly one there; else the
  /// account that app uses.
  Future<BankAccount?> _payingAccount(
    PaymentAttempt attempt,
    List<BankAccount> accounts,
  ) async {
    final bank = BankSmsParser.bankFromFullName(attempt.bank);
    final atBank = accounts
        .where((a) => a.spaceId != null && a.bank == bank)
        .toList();
    if (atBank.length == 1) return atBank.single;
    return receivingAccount(
      attempt.packageName,
      accounts,
      await db.upiAppAccountsOnce(),
    );
  }

  static PaymentAttempt? _closest(
    Iterable<PaymentAttempt> attempts,
    DateTime at,
  ) {
    PaymentAttempt? best;
    for (final a in attempts) {
      if (best == null ||
          a.startedAt.difference(at).abs() <
              best.startedAt.difference(at).abs())
        best = a;
    }
    return best;
  }

  /// A payment read off the paying app's success screen - GPay neither
  /// notifies about payments made nor always gets a bank alert. Filed under
  /// the account that app uses (the space on screen when there's none); the
  /// bank's alert, if one comes, corrects it.
  Future<CaptureOutcome> _paymentScreen(
    CapturedItem item,
    List<BankAccount> accounts,
    Map<String, String> appAccounts,
    List<LocalCategory> categories,
  ) async {
    final screen = PaymentScreen.parse(item.body);
    if (screen == null) return CaptureOutcome.notPayment;
    final account = await receivingAccount(
      item.packageName ?? '',
      accounts,
      appAccounts,
    );
    final saved = await transactions.addScreenPaymentIfNew(
      amountPaise: screen.amountPaise,
      payee: screen.payee,
      // The time on the screen, so reopening an old payment dates it right;
      // the moment it was read when the screen doesn't say.
      occurredAt: screen.paidAt ?? item.at,
      identity: screen.identity,
      rawText:
          'Paid to ${screen.payee ?? 'someone'} - read from ${_appName(item.packageName)}\n${item.body}',
      categoryId: CategorySuggester.suggest(screen.payee, categories)?.id,
      spaceId: await _spaceFor(account),
      bankAccountId: account?.id,
      appPackage: item.packageName,
    );
    // The payment seen starting on its PIN screen, if it was.
    final paidAt = screen.paidAt ?? item.at;
    final attempt = _closest(
      (await db.pendingAttemptsOnce()).where(
        (a) =>
            a.amountPaise == screen.amountPaise &&
            samePayee(a.payee, screen.payee) &&
            paidAt.difference(a.startedAt).abs() < afterPinWindow,
      ),
      paidAt,
    );
    if (attempt != null) {
      await db.settleAttempt(
        attempt.id,
        status: 'confirmed',
        by: 'success_screen',
        transactionId: saved.clientId,
      );
    }
    return saved.isNew ? CaptureOutcome.saved : CaptureOutcome.duplicate;
  }

  static String _appName(String? packageName) =>
      packageName == 'com.google.android.apps.nbu.paisa.user'
      ? 'GPay'
      : (packageName ?? 'a UPI app');

  /// The account a UPI app's received money lands in: the one the user set
  /// for it, else the tracked account with the most transactions -
  /// remembered for the app so the user can change it once.
  Future<BankAccount?> receivingAccount(
    String packageName,
    List<BankAccount> accounts,
    Map<String, String> appAccounts,
  ) async {
    final tracked = accounts.where((a) => a.spaceId != null).toList();
    final set = tracked
        .where((a) => a.id == appAccounts[packageName])
        .firstOrNull;
    if (set != null) return set;
    if (tracked.isEmpty) return null;
    final counts = await db.transactionCountsByAccount();
    tracked.sort((a, b) => (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0));
    await db.setUpiAppAccount(packageName, tracked.first.id);
    appAccounts[packageName] = tracked.first.id;
    return tracked.first;
  }
}
