import 'package:drift/native.dart';
import 'package:exsy/data/accounts/account_matching.dart';
import 'package:exsy/data/accounts/accounts_service.dart';
import 'package:exsy/data/capture/capture_inbox.dart';
import 'package:exsy/data/capture/capture_journal.dart';
import 'package:exsy/data/capture/capture_processor.dart';
import 'package:exsy/data/capture/payment_screen.dart';
import 'package:exsy/data/local/app_database.dart';
import 'package:exsy/data/sms/sms_bridge.dart';
import 'package:exsy/data/sms/sms_capture.dart';
import 'package:exsy/data/transactions/transaction_repository.dart';
import 'package:exsy/features/capture/pending_payment_banner.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/capture_fakes.dart';

/// Fails to save one particular credit, to see the rest go through.
class FlakyRepository extends TransactionRepository {
  FlakyRepository({required super.db});

  @override
  Future<bool> addUpiCreditIfNew({
    required int amountPaise,
    String? payer,
    String? categoryId,
    required DateTime occurredAt,
    required String rawText,
    String? spaceId,
    String? bankAccountId,
    String? appPackage,
  }) {
    if (amountPaise == 999) throw StateError('database is locked');
    return super.addUpiCreditIfNew(
      amountPaise: amountPaise,
      payer: payer,
      categoryId: categoryId,
      occurredAt: occurredAt,
      rawText: rawText,
      spaceId: spaceId,
      bankAccountId: bankAccountId,
      appPackage: appPackage,
    );
  }
}

const gpay = 'com.google.android.apps.nbu.paisa.user';
const realmeMessages = 'com.android.mms';

// Verbatim from Shajith's phone, 25 Oct 2026: shown by realme's Messages
// app, never stored in the SMS inbox.
const shawarmaSender = 'CP-SBIUPI-S';
const shawarmaAlert = 'Dear UPI user A/C X4321 debited by 130.00 on date 25Oct26 trf to I csk SHAWARMA '
    'Refno 250427875867 If not u? call-1800111109 for other services-18001234-SBI';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late FakeSms sms;
  late FakeCaptureInbox inbox;
  late SmsCapture capture;
  late CaptureProcessor processor;

  final now = DateTime.now();
  DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    sms = FakeSms();
    inbox = FakeCaptureInbox();
    final repository = FlakyRepository(db: db);
    final journal = CaptureJournal(db: db);
    capture = SmsCapture(bridge: sms, transactions: repository, db: db, journal: journal);
    processor = CaptureProcessor(inbox: inbox, sms: capture, transactions: repository, db: db, journal: journal);
    // Shajith's setup: SBI ending 4321, tracked in Personal.
    await AccountsService(db: db, sms: capture, bridge: sms).completeSetup(
      spaceNames: ['Personal'],
      accounts: [(ref: const AccountRef(bank: 'SBI', digits: '4321'), spaceIndex: 0)],
    );
  });
  tearDown(() => db.close());

  Future<Map<String, String>> outcomes() async =>
      {for (final entry in await db.captureLogOnce()) entry.id: entry.outcome};

  test("an SBI alert the Messages app showed but never stored is saved from its notification", () async {
    inbox.notification(realmeMessages, shawarmaSender, shawarmaAlert, ago(39));

    expect(await processor.processPending(), 1);
    final saved = (await db.allTransactionsOnce()).single;
    expect(saved.amountPaise, 13000);
    expect(saved.direction, 'debit');
    expect(saved.merchant, 'I csk SHAWARMA');
    expect(saved.spaceId, isNotNull);
    expect(inbox.items, isEmpty);

    // The same alert caught again as an SMS, and read from the inbox later,
    // is still one payment.
    inbox.smsArrived(shawarmaSender, shawarmaAlert, ago(39));
    await processor.processPending();
    sms.inbox.add(BusinessSms(sender: shawarmaSender, body: shawarmaAlert, receivedAt: ago(39)));
    await capture.scanNew();
    expect(await db.allTransactionsOnce(), hasLength(1));
  });

  test("GPay's 'paid you' notifications of 2 and 5 Oct are all saved", () async {
    inbox
      ..notification(gpay, 'Master K RAVI VARMA TEST paid you ₹70.00', 'Tap to view.', ago(13))
      ..notification(gpay, 'Mr Rahul Verma paid you ₹40.00', 'Tap to view.', ago(14))
      ..notification(gpay, 'Ms ANITA S paid you ₹10,000.00', 'Tap to view.', ago(60));

    expect(await processor.processPending(), 3);
    final credits = {for (final t in await db.allTransactionsOnce()) t.merchant: t.amountPaise};
    expect(credits, {
      'Master K RAVI VARMA TEST': 7000,
      'Mr Rahul Verma': 4000,
      'Ms ANITA S': 1000000,
    });
  });

  test('a notification handled twice is one payment', () async {
    inbox.notification(gpay, 'Mr Rahul Verma paid you ₹40.00', 'Tap to view.', ago(14));
    await processor.processPending();
    // Swept up again while still on screen, after the inbox forgot it.
    inbox.notification(gpay, 'Mr Rahul Verma paid you ₹40.00', 'Tap to view.', ago(14));
    await processor.processPending();

    expect(await db.allTransactionsOnce(), hasLength(1));
  });

  test('a message from a person in the Messages app is never saved', () async {
    inbox.notification(realmeMessages, 'Ravi', 'Sent you 500, A/C X4321 debited by 500.00 Refno 250427875800', ago(5));

    expect(await processor.processPending(), 0);
    expect(await db.allTransactionsOnce(), isEmpty);
    expect((await outcomes()).values.single, CaptureOutcome.notBankSender.name);
  });

  test('one item that fails is retried three times without holding up the rest', () async {
    inbox
      ..notification(gpay, 'Mr Flaky paid you ₹9.99', 'Tap to view.', ago(5))
      ..notification(gpay, 'Mr Rahul Verma paid you ₹40.00', 'Tap to view.', ago(4));

    expect(await processor.processPending(), 1);
    expect(inbox.items.map((i) => i.body + i.sender), [contains('Flaky')]);

    await processor.processPending();
    await processor.processPending();
    expect(inbox.items, isEmpty);
    final failed = (await db.captureLogOnce()).singleWhere((e) => e.sender.contains('Flaky'));
    expect(failed.outcome, CaptureOutcome.error.name);
    expect(failed.attempts, 3);
    expect(failed.detail, contains('database is locked'));
  });

  test('every outcome is logged', () async {
    inbox
      ..notification(gpay, 'Mr Rahul Verma paid you ₹40.00', 'Tap to view.', ago(4))
      ..notification(gpay, 'Cashback of ₹40 is waiting', 'Scratch your card', ago(3))
      ..notification(realmeMessages, 'JD-HDFCBK-S', 'Rs.80.00 debited from a/c **7788 (UPI Ref No 250427875233).', ago(2));

    await processor.processPending();
    expect((await outcomes()).values.toList()..sort(), [
      CaptureOutcome.newAccount.name,
      CaptureOutcome.notPayment.name,
      CaptureOutcome.saved.name,
    ]);
  });

  group("GPay's payment screen", () {
    const vikramScreen = '₹2\nPaid to\nVikram S\nBanking name: Vikram S\n25 October 2026, 11:01 pm';

    test('is saved as a payment, dated as the screen says', () async {
      inbox.screen(gpay, vikramScreen, ago(1));

      expect(await processor.processPending(), 1);
      final paid = (await db.allTransactionsOnce()).single;
      expect(paid.direction, 'debit');
      expect(paid.amountPaise, 200);
      expect(paid.merchant, 'Vikram S');
      expect(paid.source, 'upi_screen');
      expect(paid.occurredAt.toLocal(), DateTime(2026, 10, 25, 23, 1));
      expect(paid.spaceId, isNotNull);
    });

    test('read again is still one payment', () async {
      inbox.screen(gpay, vikramScreen, ago(2));
      await processor.processPending();
      inbox.screen(gpay, vikramScreen, ago(1));
      await processor.processPending();
      expect(await db.allTransactionsOnce(), hasLength(1));
    });

    test("and the bank's alert for the same payment are one payment, whichever comes first", () async {
      const shawarmaScreen = '₹130\nPaid to\nI csk SHAWARMA\n25 October 2026, 9:32 pm';
      final paidAt = DateTime(2026, 10, 25, 21, 32);

      // Screen first, then the alert.
      inbox.screen(gpay, shawarmaScreen, paidAt);
      await processor.processPending();
      inbox.smsArrived(shawarmaSender, shawarmaAlert, paidAt.add(const Duration(seconds: 20)));
      await processor.processPending();
      expect(await db.allTransactionsOnce(), hasLength(1));

      // Alert first, then the screen: the alert keeps the payee's name.
      const otherAlert = 'Dear UPI user A/C X4321 debited by 45.00 on date 25Oct26 trf to Refno 250427875843';
      final teaAt = DateTime(2026, 10, 25, 22, 10);
      inbox.smsArrived(shawarmaSender, otherAlert, teaAt);
      await processor.processPending();
      inbox.screen(gpay, '₹45\nPaid to\nKumar Tea\n25 October 2026, 10:10 pm', teaAt.add(const Duration(seconds: 5)));
      await processor.processPending();
      final tea = (await db.allTransactionsOnce()).where((t) => t.amountPaise == 4500).toList();
      expect(tea, hasLength(1));
      expect(tea.single.merchant, 'Kumar Tea');
    });
  });

  group('a GPay payment seen on its PIN screen', () {
    const pin2 = 'Logo\nState Bank of India\nBank Name\nMasked Account Number\nClose\nPay ₹2.00\nTo Vikram  S\n'
        'Enter your PIN\nNever enter your UPI PIN to receive money\nPay';
    final startedAt = DateTime(2026, 10, 25, 23, 1);

    Future<List<PaymentAttempt>> attempts() => db.select(db.paymentAttempts).get();

    test("waits for confirmation, then GPay's chat confirms it", () async {
      inbox.screen(gpay, pin2, startedAt);
      expect(await processor.processPending(), 0);
      expect(await db.allTransactionsOnce(), isEmpty);
      expect((await attempts()).single.status, 'pending');

      // The PIN screen redrawn is the same payment.
      inbox.screen(gpay, pin2, startedAt.add(const Duration(seconds: 30)));
      await processor.processPending();
      expect(await attempts(), hasLength(1));

      inbox.screen(gpay, 'Payment to Vikram\n₹2\nPaid • 11:01 pm', startedAt.add(const Duration(minutes: 1)));
      await processor.processPending();
      final paid = (await db.allTransactionsOnce()).single;
      expect(paid.amountPaise, 200);
      expect(paid.direction, 'debit');
      expect(paid.merchant, 'Vikram S');
      expect(paid.spaceId, isNotNull);
      final attempt = (await attempts()).single;
      expect(attempt.status, 'confirmed');
      expect(attempt.settledBy, 'chat');
      expect(attempt.transactionId, paid.clientId);
    });

    test("is confirmed by the bank's alert - and is the same payment as it", () async {
      const shopPin = 'State Bank of India\nBank Name\nPay ₹130.00\nTo I CSK SHAWARMA\nEnter your PIN';
      // Recent, so the inbox read (from the start of last month) still sees the alert.
      final at = DateTime.now().subtract(const Duration(hours: 2));
      inbox.screen(gpay, shopPin, at);
      await processor.processPending();
      sms.inbox.add(BusinessSms(sender: shawarmaSender, body: shawarmaAlert, receivedAt: at.add(const Duration(seconds: 40))));
      await capture.scanNew();
      await processor.processPending();

      final rows = await db.allTransactionsOnce();
      expect(rows, hasLength(1));
      expect(rows.single.source, 'bank_sms');
      expect(rows.single.merchant, 'I CSK SHAWARMA');
      expect((await attempts()).single.settledBy, 'bank_alert');
    });

    test("GPay's failure screen means it didn't happen", () async {
      inbox.screen(gpay, pin2, startedAt);
      await processor.processPending();
      inbox.screen(
        gpay,
        'Paying Vikram S\n₹2.00\nYour money has not been debited\nRetry\nDismiss',
        startedAt.add(const Duration(seconds: 20)),
      );
      await processor.processPending();
      expect(await db.allTransactionsOnce(), isEmpty);
      expect((await attempts()).single.status, 'failed');
    });

    test('with nothing seen after it, the user decides', () async {
      inbox.screen(gpay, pin2, startedAt);
      await processor.processPending();
      final attempt = (await attempts()).single;
      expect(PendingPaymentBanner.needsAnswer(attempt, DateTime.now()), isTrue);

      await processor.confirmAttempt(attempt, by: 'user');
      expect((await db.allTransactionsOnce()).single.amountPaise, 200);
      expect((await attempts()).single.settledBy, 'user');
    });

    // GPay's success screen reads blank to exsy (25 Oct, ₹2 to Vikram).
    test("GPay's hidden success screen right after it records it, without asking", () async {
      inbox.screen(gpay, pin2, startedAt);
      inbox.screen(gpay, AfterPinMarker.hidden, startedAt.add(const Duration(seconds: 5)));
      await processor.processPending();

      final paid = (await db.allTransactionsOnce()).single;
      expect(paid.amountPaise, 200);
      expect(paid.merchant, 'Vikram S');
      expect(paid.rawText, contains("confirmed by the app's success screen"));
      final attempt = (await attempts()).single;
      expect(attempt.status, 'confirmed');
      expect(attempt.settledBy, 'success_screen');
      expect(attempt.transactionId, paid.clientId);
    });

    test('a screen on the way to the success screen still ends in a payment', () async {
      inbox.screen(gpay, pin2, startedAt);
      inbox.screen(gpay, AfterPinMarker.other, startedAt.add(const Duration(seconds: 3)));
      inbox.screen(gpay, AfterPinMarker.hidden, startedAt.add(const Duration(seconds: 6)));
      await processor.processPending();
      expect(await db.allTransactionsOnce(), hasLength(1));
      expect((await attempts()).single.settledBy, 'success_screen');
    });

    test('a failure screen after a blank one means it failed', () async {
      inbox.screen(gpay, pin2, startedAt);
      inbox.screen(gpay, AfterPinMarker.hidden, startedAt.add(const Duration(seconds: 4)));
      inbox.screen(
        gpay,
        'Paying Vikram S\n₹2.00\nYour money has not been debited\nRetry\nDismiss',
        startedAt.add(const Duration(seconds: 8)),
      );
      await processor.processPending();
      expect(await db.allTransactionsOnce(), isEmpty);
      expect((await attempts()).single.status, 'failed');
    });

    test('going back from the PIN screen closes it without asking', () async {
      inbox.screen(gpay, pin2, startedAt);
      inbox.screen(gpay, AfterPinMarker.other, startedAt.add(const Duration(seconds: 7)));
      await processor.processPending();
      expect(await db.allTransactionsOnce(), isEmpty);
      final attempt = (await attempts()).single;
      expect(attempt.status, 'cancelled');
      expect(attempt.settledBy, 'left_pin_screen');
      expect(PendingPaymentBanner.needsAnswer(attempt, DateTime.now()), isFalse);
    });

    test("left at the PIN screen, but the bank's alert says it went through", () async {
      const shopPin = 'State Bank of India\nBank Name\nPay ₹130.00\nTo I CSK SHAWARMA\nEnter your PIN';
      // Recent, so the inbox read (from the start of last month) still sees the alert.
      final at = DateTime.now().subtract(const Duration(hours: 2));
      inbox.screen(gpay, shopPin, at);
      inbox.screen(gpay, AfterPinMarker.other, at.add(const Duration(seconds: 5)));
      inbox.notification(realmeMessages, shawarmaSender, shawarmaAlert, at.add(const Duration(seconds: 40)));
      await processor.processPending();
      final rows = await db.allTransactionsOnce();
      expect(rows, hasLength(1));
      expect(rows.single.merchant, 'I CSK SHAWARMA');
      expect((await attempts()).single.settledBy, 'bank_alert');
    });

    test('a pending success waits to settle until a failure screen could have shown', () async {
      final justNow = DateTime.now().subtract(const Duration(seconds: 2));
      inbox.screen(gpay, pin2, justNow);
      inbox.screen(gpay, AfterPinMarker.hidden, justNow);
      await processor.processPending();
      expect(await db.allTransactionsOnce(), isEmpty);
      final attempt = (await attempts()).single;
      expect(attempt.seenAfterPin, 'success');
      expect(PendingPaymentBanner.needsAnswer(attempt, DateTime.now().add(const Duration(minutes: 5))), isFalse);
      // The recheck it schedules records it about 15 seconds on.
      await Future<void>.delayed(const Duration(seconds: 15));
      expect(await db.allTransactionsOnce(), hasLength(1));
    }, timeout: const Timeout(Duration(seconds: 40)));

    // testing 07 and 08, 1 Nov 2026: backed out of ₹1 to Arjun, then paid
    // it - one payment.
    test('backed out, then paid the same - one payment', () async {
      const arjun = 'State Bank of India\nBank Name\nPay ₹1.00\nTo ARJUNKUMAR  R\nEnter your PIN';
      final at = DateTime(2026, 11, 1, 0, 27, 41);
      inbox.screen(gpay, arjun, at);
      inbox.screen(gpay, AfterPinMarker.other, at.add(const Duration(seconds: 9)));
      inbox.screen(gpay, arjun, at.add(const Duration(seconds: 28)));
      inbox.screen(gpay, AfterPinMarker.hidden, at.add(const Duration(seconds: 34)));
      await processor.processPending();
      expect(await db.allTransactionsOnce(), hasLength(1));
      expect((await attempts()).single.settledBy, 'success_screen');
    });

    test('two payments of the same to the same person minutes apart are two', () async {
      const arjun = 'State Bank of India\nBank Name\nPay ₹1.00\nTo ARJUNKUMAR  R\nEnter your PIN';
      final at = DateTime(2026, 11, 1, 0, 20, 32);
      inbox.screen(gpay, arjun, at);
      inbox.screen(gpay, AfterPinMarker.hidden, at.add(const Duration(seconds: 5)));
      inbox.screen(gpay, arjun, at.add(const Duration(minutes: 2)));
      inbox.screen(gpay, AfterPinMarker.hidden, at.add(const Duration(minutes: 2, seconds: 5)));
      await processor.processPending();
      expect(await db.allTransactionsOnce(), hasLength(2));
      expect([for (final a in await attempts()) a.status], ['confirmed', 'confirmed']);
    });

    test('a blank screen with no payment started is nothing', () async {
      inbox.screen(gpay, AfterPinMarker.hidden, startedAt);
      await processor.processPending();
      expect(await db.allTransactionsOnce(), isEmpty);
      expect((await outcomes()).values.single, 'notPayment');
    });

    test('a readable success screen settles the payment it started, once', () async {
      inbox.screen(gpay, pin2, startedAt);
      inbox.screen(gpay, '₹2\nPaid to\nVikram S\nBanking name: Vikram S\n25 October 2026, 11:01 pm', startedAt.add(const Duration(seconds: 6)));
      await processor.processPending();
      expect(await db.allTransactionsOnce(), hasLength(1));
      expect((await attempts()).single.settledBy, 'success_screen');
    });
  });

  test("a notification's own key and times go in the capture log", () async {
    inbox.items.add(
      CapturedItem(
        id: 'gc1',
        source: 'notification',
        packageName: gpay,
        sender: 'Google Cloud paid you ₹2.00',
        body: 'Tap to view.',
        at: DateTime(2026, 10, 30, 17, 0, 53),
        meta: '{"key":"0|gpay|12|null|10238","when":1793367653000,"postTime":1793367653000}',
      ),
    );
    await processor.processPending();
    final entry = (await db.captureLogOnce()).single;
    expect(entry.outcome, 'saved');
    expect(entry.detail, contains('"when"'));
  });

  // 30 Oct: GPay posted "Google Cloud paid you ₹2.00" twice, half an hour
  // apart; GPay's history lists one. With nothing but the text and the post
  // time to go on they read as two payments - the phone now times each
  // alert by the app's own stamp, so a re-post arrives as the same item.
  test('the same GPay alert, posted again later with its own time, is one payment', () async {
    final sent = DateTime(2026, 10, 30, 17, 0, 53);
    inbox.notification(gpay, 'Google Cloud paid you ₹2.00', 'Tap to view.', sent);
    await processor.processPending();
    inbox.notification(gpay, 'Google Cloud paid you ₹2.00', 'Tap to view.', sent);
    await processor.processPending();
    expect(await db.allTransactionsOnce(), hasLength(1));
  });

  group("GPay's chat on its own", () {
    final seenAt = DateTime(2026, 10, 25, 23, 37);
    const chat = 'Payment to you\n₹2\nPaid • 11:03 pm\nPayment to Vikram\n₹2\nPaid • 11:16 pm\n'
        'Payment to Vikram\n₹1\nPaid • 11:19 pm\nPayment to Vikram\n₹1\nPaid • 11:36 pm\nPayment to Vikram\n₹300\nPaid • 27 Sept';

    test("records today's payments when no PIN screen was seen, once however often it's read", () async {
      inbox.screen(gpay, chat, seenAt);
      expect(await processor.processPending(), 1);
      expect(
        [for (final t in await db.allTransactionsOnce()) '${t.amountPaise} ${t.merchant} ${t.occurredAt.toLocal()}']..sort(),
        [
          '100 Vikram ${DateTime(2026, 10, 25, 23, 19)}',
          '100 Vikram ${DateTime(2026, 10, 25, 23, 36)}',
          '200 Vikram ${DateTime(2026, 10, 25, 23, 16)}',
        ],
      );
      expect((await db.captureLogOnce()).single.outcome, CaptureOutcome.saved.name);

      // Opened again later, with one more payment in it.
      inbox.screen(gpay, '$chat\nPayment to Vikram\n₹5\nPaid • 11:45 pm', seenAt.add(const Duration(minutes: 9)));
      await processor.processPending();
      expect(await db.allTransactionsOnce(), hasLength(4));
    });

    test("doesn't repeat a payment already recorded from its PIN screen or the bank's alert", () async {
      // The 11:36 payment's PIN screen was seen and the user confirmed it.
      inbox.screen(gpay, 'State Bank of India\nBank Name\nPay ₹1.00\nTo Vikram  S\nEnter your PIN', DateTime(2026, 10, 25, 23, 36));
      await processor.processPending();
      await processor.confirmAttempt((await db.select(db.paymentAttempts).get()).single, by: 'user');

      inbox.screen(gpay, 'Payment to Vikram\n₹1\nPaid • 11:36 pm', seenAt);
      await processor.processPending();
      expect(await db.allTransactionsOnce(), hasLength(1));
    });
  });

  group("GPay's history and payment details", () {
    // What exsy had by 11:50 pm on 25 Oct: three payments to Vikram from
    // GPay's chat, and his ₹2 back from the notification.
    Future<void> recordTonight() async {
      inbox
        ..notification(gpay, 'Vikram S paid you ₹2.00', 'Tap to view.', DateTime(2026, 10, 25, 23, 3, 44))
        ..screen(gpay, 'Payment to Vikram\n₹2\nPaid • 11:16 pm\nPayment to Vikram\n₹1\nPaid • 11:19 pm\n'
            'Payment to Vikram\n₹1\nPaid • 11:36 pm', DateTime(2026, 10, 25, 23, 37));
      await processor.processPending();
    }

    // The history list as exsy keeps it, 11:54 pm.
    const history = '2026\nOctober\nVikram Bose\n₹1 debited\n25 October\nVikram Bose\n₹1 debited\n25 October\n'
        'Vikram Bose\n₹2 debited\n25 October\nVikram Bose\n₹2 credited\n25 October\nVikram Bose\n₹2 debited\n25 October\n'
        'Bigsave Supermarket\n₹106 debited\n25 October\nl csk SHAWARMA\n₹130 debited\n25 October\n'
        'KING INTERNET\n₹10\n7 October\nFailed\nSharif Lifts\n₹70 credited\n2 October';
    final seenAt = DateTime(2026, 10, 25, 23, 54);

    String row(LocalTransaction t) => '${t.direction} ${t.amountPaise} ${t.merchant}';

    test('records what the list shows and exsy missed - no more, however often it is read', () async {
      await recordTonight();
      inbox.screen(gpay, history, seenAt);
      await processor.processPending();

      final rows = (await db.allTransactionsOnce()).map(row).toList()..sort();
      expect(rows, [
        'credit 200 Vikram S',
        'credit 7000 Sharif Lifts',
        'debit 100 Vikram',
        'debit 100 Vikram',
        'debit 10600 Bigsave Supermarket',
        'debit 13000 l csk SHAWARMA',
        'debit 200 Vikram',
        'debit 200 Vikram Bose',
      ]);

      // Read again, and scrolled to show only part of it.
      inbox
        ..screen(gpay, history, seenAt.add(const Duration(seconds: 1)))
        ..screen(gpay, 'Vikram Bose\n₹2 debited\n25 October\nBigsave Supermarket\n₹106 debited\n25 October', seenAt.add(const Duration(seconds: 2)));
      await processor.processPending();
      expect(await db.allTransactionsOnce(), hasLength(8));
    });

    test("a payment's details give a history entry its exact time and UPI reference", () async {
      inbox.screen(gpay, history, seenAt);
      await processor.processPending();
      const bigsave = 'To Bigsave Supermarket\n₹106\nCompleted\n25 Oct 2026, 9:56 pm\nState Bank of India ending with 4 3 2 1\n'
          '₹106 was debited\nUPI transaction ID\n2 5 0 4 1 2 8 7 1 6 4 2';
      inbox.screen(gpay, bigsave, seenAt.add(const Duration(minutes: 1)));
      await processor.processPending();

      final rows = (await db.allTransactionsOnce()).where((t) => t.amountPaise == 10600).toList();
      expect(rows, hasLength(1));
      expect(rows.single.occurredAt.toLocal(), DateTime(2026, 10, 25, 21, 56));
      expect(rows.single.rawText, contains('250412871642'));

      // Opened again: nothing changes.
      inbox.screen(gpay, bigsave, seenAt.add(const Duration(minutes: 2)));
      await processor.processPending();
      expect((await db.allTransactionsOnce()).where((t) => t.amountPaise == 10600), hasLength(1));
    });

    test("details of a payment the bank's alert recorded are the same payment", () async {
      inbox.smsArrived(shawarmaSender, shawarmaAlert, DateTime(2026, 10, 25, 21, 32));
      await processor.processPending();
      inbox
        ..screen(gpay, history, seenAt)
        ..screen(gpay, 'To l csk SHAWARMA\n₹130\nCompleted\n25 Oct 2026, 9:32 pm\nUPI transaction ID\n2 5 0 4 2 7 8 7 5 8 6 7', seenAt);
      await processor.processPending();

      final shawarma = (await db.allTransactionsOnce()).where((t) => t.amountPaise == 13000).toList();
      expect(shawarma, hasLength(1));
      expect(shawarma.single.source, 'bank_sms');
    });

    test('details of a payment never seen before are recorded with their exact time', () async {
      inbox.screen(
        gpay,
        'To RAHMAN BAKERY\n₹145\nCompleted\n2 Oct 2026, 6:16 pm\nState Bank of India ending with 4 3 2 1\n'
        '₹145 was debited\nUPI transaction ID\n2 2 1 7 1 0 0 6 2 5 9 8',
        seenAt,
      );
      await processor.processPending();
      final bakery = (await db.allTransactionsOnce()).single;
      expect(bakery.merchant, 'RAHMAN BAKERY');
      expect(bakery.occurredAt.toLocal(), DateTime(2026, 10, 2, 18, 16));
      expect(bakery.spaceId, isNotNull);
    });
  });

  test('spending saved before the guesser knew its payee gets a category; a chosen one is kept', () async {
    final repository = TransactionRepository(db: db);
    final food = (await db.allCategoriesOnce()).where((c) => c.name == 'Food & Dining').firstOrNull;
    // The test database has no seeded categories; add the two used here.
    if (food == null) {
      await db.replaceCategories([
        LocalCategoriesCompanion.insert(id: 'food', name: 'Food & Dining'),
        LocalCategoriesCompanion.insert(id: 'shopping', name: 'Shopping'),
      ]);
    }
    final shawarma = await repository.addTransaction(
      amountPaise: 13000, direction: 'debit', merchant: 'l csk SHAWARMA', occurredAt: DateTime(2026, 10, 25, 21, 32), source: 'upi_screen');
    final chosen = await repository.addTransaction(
      amountPaise: 4500, direction: 'debit', merchant: 'Kumar Tea', categoryId: 'shopping', occurredAt: DateTime(2026, 10, 25), source: 'manual');

    await processor.processPending();
    final rows = {for (final t in await db.allTransactionsOnce()) t.clientId: t.categoryId};
    expect(rows[shawarma], 'food');
    expect(rows[chosen], 'shopping');
  });
}
