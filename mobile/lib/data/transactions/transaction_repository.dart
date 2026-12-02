import 'dart:async';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../local/app_database.dart';
import '../categories/category_suggester.dart';
import '../sms/bank_sms_parser.dart';
import 'credit_dedupe.dart';

class TransactionRepository {
  TransactionRepository({required this.db});

  final AppDatabase db;

  static const _uuid = Uuid();

  Stream<List<LocalTransaction>> watchAll() => db.watchAllTransactions();

  Future<String> addManualTransaction({
    required int amountPaise,
    required String direction,
    String? merchant,
    String? categoryId,
    required DateTime occurredAt,
    String? spaceId,
    String? note,
  }) async {
    final clientId = await addTransaction(
      amountPaise: amountPaise,
      direction: direction,
      merchant: merchant,
      categoryId: categoryId,
      occurredAt: occurredAt,
      source: 'manual',
      spaceId: spaceId,
    );
    if (note != null && note.trim().isNotEmpty)
      await setNote(clientId: clientId, note: note);
    return clientId;
  }

  /// Saves a parsed bank SMS unless the same transaction is already stored,
  /// returning whether it was new. Doesn't sync on its own - a backfill can
  /// save dozens at once, so the caller syncs once afterwards.
  ///
  /// The row id is derived from the transaction, not random: banks send the
  /// same alert from more than one sender ID (SBI's JD-SBIUPI-S and
  /// TL-SBIUPI-S), and inbox rescans see old messages again, so the same
  /// payment always maps to the same id and is only ever stored once - here
  /// and, via the backend's idempotent create, on the server too.
  Future<bool> addBankSmsTransactionIfNew({
    required int amountPaise,
    required String direction,
    required String dedupeKey,
    String? merchant,
    String? categoryId,
    required DateTime occurredAt,
    required String rawText,
    String? spaceId,
    String? bankAccountId,
  }) async {
    final clientId = _uuid.v5(Namespace.url.value, 'exsy:bank_sms:$dedupeKey');
    if (await db.transactionExists(clientId)) return false;
    if (direction == 'debit' &&
        await _confirmsAppPayment(
          amountPaise: amountPaise,
          occurredAt: occurredAt,
          dedupeKey: dedupeKey,
          rawText: rawText,
          spaceId: spaceId,
          bankAccountId: bankAccountId,
        )) {
      return false;
    }
    if (direction == 'credit' &&
        await _isKnownCredit(
          source: 'bank_sms',
          amountPaise: amountPaise,
          occurredAt: occurredAt,
          payer: merchant,
          spaceId: spaceId,
          bankAccountId: bankAccountId,
        )) {
      return false;
    }
    await db.upsertTransaction(
      LocalTransactionsCompanion.insert(
        clientId: clientId,
        amountPaise: amountPaise,
        direction: direction,
        merchant: Value(merchant),
        categoryId: Value(categoryId),
        source: 'bank_sms',
        rawText: Value(rawText),
        occurredAt: occurredAt,
        createdAt: DateTime.now().toUtc(),
        spaceId: Value(spaceId),
        bankAccountId: Value(bankAccountId),
      ),
    );
    return true;
  }

  /// How far apart a payment recorded from the paying app and its bank SMS
  /// can be.
  static const appPaymentWindow = Duration(minutes: 30);

  /// Starts the note added to a payment's record when its bank SMS turns up.
  static const smsConfirmationMarker = '— Bank SMS';

  /// Whether this bank SMS is the alert for a payment already recorded from
  /// the paying app (GPay's screens). The closest unconfirmed payment of the
  /// same amount takes the SMS into its record instead of the SMS becoming a
  /// second row. The SMS's key is noted with it, so rescans - and the twin
  /// alert SBI sends from a second sender ID - are recognised as already
  /// merged. The SMS's account replaces the one guessed for the app: it's
  /// the account the bank actually debited.
  Future<bool> _confirmsAppPayment({
    required int amountPaise,
    required DateTime occurredAt,
    required String dedupeKey,
    required String rawText,
    String? spaceId,
    String? bankAccountId,
  }) async {
    final nearby = await db.appPaymentsNear(
      amountPaise: amountPaise,
      at: occurredAt,
      window: appPaymentWindow,
    );
    final marker = '$smsConfirmationMarker $dedupeKey —';
    if (nearby.any((t) => (t.rawText ?? '').contains(marker))) return true;
    final unconfirmed =
        nearby
            .where((t) => !(t.rawText ?? '').contains(smsConfirmationMarker))
            .toList()
          ..sort(
            (a, b) => a.occurredAt
                .difference(occurredAt)
                .abs()
                .compareTo(b.occurredAt.difference(occurredAt).abs()),
          );
    if (unconfirmed.isEmpty) return false;
    final payment = unconfirmed.first;
    await db.updateTransaction(
      payment.clientId,
      LocalTransactionsCompanion(
        rawText: Value('${payment.rawText ?? ''}\n\n$marker\n$rawText'),
        spaceId: spaceId == null ? const Value.absent() : Value(spaceId),
        bankAccountId: bankAccountId == null
            ? const Value.absent()
            : Value(bankAccountId),
      ),
    );
    return true;
  }

  /// Starts the note added to a bank alert's record when the paying app's
  /// success screen turns up after it.
  static const screenConfirmationMarker = '— Payment screen';

  /// Saves a payment read off a UPI app's success screen, unless it's
  /// already recorded: the same screen read again, or the bank's alert for
  /// it - which then gets the payee's name if it had none. A bank alert
  /// arriving later merges into it the way it does with exsy payments.
  Future<({bool isNew, String clientId})> addScreenPaymentIfNew({
    required int amountPaise,
    String? payee,
    required DateTime occurredAt,
    required String identity,
    required String rawText,
    String? categoryId,
    String? spaceId,
    String? bankAccountId,
    String? appPackage,
  }) async {
    final clientId = _uuid.v5(Namespace.url.value, 'exsy:upi_screen:$identity');
    if (await db.transactionExists(clientId))
      return (isNew: false, clientId: clientId);
    final marker = '$screenConfirmationMarker $identity —';
    final alerts = await db.bankDebitsNear(
      amountPaise: amountPaise,
      at: occurredAt,
      window: appPaymentWindow,
    );
    final merged = alerts
        .where((t) => (t.rawText ?? '').contains(marker))
        .firstOrNull;
    if (merged != null) return (isNew: false, clientId: merged.clientId);
    final unlinked =
        alerts
            .where((t) => !(t.rawText ?? '').contains(screenConfirmationMarker))
            .toList()
          ..sort(
            (a, b) => a.occurredAt
                .difference(occurredAt)
                .abs()
                .compareTo(b.occurredAt.difference(occurredAt).abs()),
          );
    if (unlinked.isNotEmpty) {
      final alert = unlinked.first;
      await db.updateTransaction(
        alert.clientId,
        LocalTransactionsCompanion(
          merchant: payee != null && _merchantUnedited(alert)
              ? Value(payee)
              : const Value.absent(),
          rawText: Value('${alert.rawText ?? ''}\n\n$marker\n$rawText'),
        ),
      );
      return (isNew: false, clientId: alert.clientId);
    }
    await db.upsertTransaction(
      LocalTransactionsCompanion.insert(
        clientId: clientId,
        amountPaise: amountPaise,
        direction: 'debit',
        merchant: Value(payee),
        categoryId: Value(categoryId),
        source: 'upi_screen',
        rawText: Value(rawText),
        occurredAt: occurredAt,
        createdAt: DateTime.now().toUtc(),
        spaceId: Value(spaceId),
        bankAccountId: Value(bankAccountId),
        appPackage: Value(appPackage),
      ),
    );
    return (isNew: true, clientId: clientId);
  }

  /// Saves a payment seen in a UPI app's own records - its transaction
  /// history or a payment's details - unless one with the same [identity]
  /// is already saved, so reading the screen again changes nothing. The
  /// caller checks it isn't recorded some other way first.
  Future<bool> addAppRecord({
    required String identity,
    required String direction,
    required int amountPaise,
    String? payee,
    required DateTime occurredAt,
    required String rawText,
    String? categoryId,
    String? spaceId,
    String? bankAccountId,
    String? appPackage,
  }) async {
    final clientId = _uuid.v5(
      Namespace.url.value,
      'exsy:upi_history:$identity',
    );
    if (await db.transactionExists(clientId)) return false;
    await db.upsertTransaction(
      LocalTransactionsCompanion.insert(
        clientId: clientId,
        amountPaise: amountPaise,
        direction: direction,
        merchant: Value(payee),
        categoryId: Value(categoryId),
        source: 'upi_screen',
        rawText: Value(rawText),
        occurredAt: occurredAt,
        createdAt: DateTime.now().toUtc(),
        spaceId: Value(spaceId),
        bankAccountId: Value(bankAccountId),
        appPackage: Value(appPackage),
      ),
    );
    return true;
  }

  /// Gives uncategorised spending a category when its payee now matches
  /// one, so records saved before the guesser knew a word ("shawarma")
  /// catch up. A category the user chose is never changed. Returns how many
  /// records changed.
  Future<int> categorizeUncategorized(List<LocalCategory> categories) async {
    if (categories.isEmpty) return 0;
    var changed = 0;
    for (final t in await db.allTransactionsOnce()) {
      if (t.categoryId != null || t.direction != 'debit') continue;
      final category = CategorySuggester.suggest(t.merchant, categories);
      if (category == null) continue;
      await db.updateTransaction(
        t.clientId,
        LocalTransactionsCompanion(categoryId: Value(category.id)),
      );
      changed++;
    }
    return changed;
  }

  /// Adds what a payment's details screen says to a record of it: [note]
  /// (its UPI reference), its exact time when the record had none, and the
  /// payee's name when it had none.
  Future<void> enrich(
    LocalTransaction t, {
    required String note,
    DateTime? exactTime,
    String? payee,
  }) {
    return db.updateTransaction(
      t.clientId,
      LocalTransactionsCompanion(
        rawText: Value('${t.rawText ?? ''}\n\n$note'),
        occurredAt: exactTime == null ? const Value.absent() : Value(exactTime),
        merchant: (t.merchant?.trim().isEmpty ?? true) && payee != null
            ? Value(payee)
            : const Value.absent(),
      ),
    );
  }

  /// Whether a bank alert's payee is still what exsy read from the SMS -
  /// banks cut names short and shout them ("HANUMANTHU KALYA"), so the
  /// paying app's name is better, unless the user has named it themselves.
  static bool _merchantUnedited(LocalTransaction alert) {
    final merchant = alert.merchant?.trim();
    if (merchant == null || merchant.isEmpty) return true;
    final raw = alert.rawText ?? '';
    final newline = raw.indexOf('\n');
    if (newline < 0) return false;
    final end = raw.indexOf('\n\n', newline + 1);
    final body = raw.substring(newline + 1, end < 0 ? raw.length : end);
    return BankSmsParser.parse(raw.substring(0, newline), body)?.payee ==
        merchant;
  }

  /// Saves money received as reported by a UPI app notification, unless it's
  /// already recorded (see [CreditDedupe]). Doesn't sync on its own, like
  /// [addBankSmsTransactionIfNew].
  Future<bool> addUpiCreditIfNew({
    required int amountPaise,
    String? payer,
    String? categoryId,
    required DateTime occurredAt,
    required String rawText,
    String? spaceId,
    String? bankAccountId,
    String? appPackage,
  }) async {
    if (await _isKnownCredit(
      source: 'android_notification',
      amountPaise: amountPaise,
      occurredAt: occurredAt,
      payer: payer,
      spaceId: spaceId,
      bankAccountId: bankAccountId,
    )) {
      return false;
    }
    await db.upsertTransaction(
      LocalTransactionsCompanion.insert(
        clientId: _uuid.v4(),
        amountPaise: amountPaise,
        direction: 'credit',
        merchant: Value(payer),
        categoryId: Value(categoryId),
        source: 'android_notification',
        rawText: Value(rawText),
        occurredAt: occurredAt,
        createdAt: DateTime.now().toUtc(),
        spaceId: Value(spaceId),
        bankAccountId: Value(bankAccountId),
        appPackage: Value(appPackage),
      ),
    );
    return true;
  }

  /// Whether this credit is already stored under another capture. When the
  /// stored copy has no payer name but this one does, the name is kept -
  /// a bank SMS saying only "credited by Rs250" gets "Mr Dinesh" from GPay.
  /// Likewise its account: a UPI alert saved before exsy knew the account
  /// moves under it when the bank's text comes.
  Future<bool> _isKnownCredit({
    required String source,
    required int amountPaise,
    required DateTime occurredAt,
    String? payer,
    String? spaceId,
    String? bankAccountId,
  }) async {
    final nearby = await db.creditsNear(
      amountPaise: amountPaise,
      at: occurredAt,
      window: CreditDedupe.window,
    );
    for (final existing in nearby) {
      if (!CreditDedupe.isSameCredit(
        existing: existing,
        candidateSource: source,
        payer: payer,
      ))
        continue;
      if ((existing.merchant?.trim().isEmpty ?? true) && payer != null) {
        await updateMerchant(clientId: existing.clientId, merchant: payer);
      }
      if (existing.bankAccountId == null && bankAccountId != null) {
        await db.updateTransaction(
          existing.clientId,
          LocalTransactionsCompanion(
            spaceId: Value(spaceId),
            bankAccountId: Value(bankAccountId),
          ),
        );
      }
      return true;
    }
    return false;
  }

  Future<String> addTransaction({
    required int amountPaise,
    required String direction,
    String? merchant,
    String? categoryId,
    required DateTime occurredAt,
    required String source,
    String? rawText,
    String? spaceId,
    String? bankAccountId,
  }) async {
    final clientId = _uuid.v4();
    final now = DateTime.now().toUtc();
    await db.upsertTransaction(
      LocalTransactionsCompanion.insert(
        clientId: clientId,
        amountPaise: amountPaise,
        direction: direction,
        merchant: Value(merchant),
        categoryId: Value(categoryId),
        source: source,
        rawText: Value(rawText),
        occurredAt: occurredAt,
        createdAt: now,
        spaceId: Value(spaceId),
        bankAccountId: Value(bankAccountId),
      ),
    );
    return clientId;
  }

  /// Fills in a merchant name on an already-saved row (e.g. a captured bank
  /// SMS that named no payee).
  Future<void> updateMerchant({
    required String clientId,
    required String merchant,
  }) async {
    await db.updateTransaction(
      clientId,
      LocalTransactionsCompanion(merchant: Value(merchant)),
    );
  }

  /// Sets (or, given null or blank, clears) the user's note on a
  /// transaction.
  Future<void> setNote({required String clientId, String? note}) async {
    final text = note?.trim();
    await db.updateTransaction(
      clientId,
      LocalTransactionsCompanion(
        note: Value(text == null || text.isEmpty ? null : text),
      ),
    );
  }

  /// Saves the user's edits to a row's merchant and category.
  Future<void> updateDetails({
    required String clientId,
    String? merchant,
    String? categoryId,
  }) async {
    await db.updateTransaction(
      clientId,
      LocalTransactionsCompanion(
        merchant: Value(merchant),
        categoryId: Value(categoryId),
      ),
    );
  }
}
