import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:exsy/data/accounts/account_matching.dart';
import 'package:exsy/data/accounts/accounts_service.dart';
import 'package:exsy/data/capture/capture_journal.dart';
import 'package:exsy/data/capture/capture_processor.dart';
import 'package:exsy/data/local/app_database.dart';
import 'package:exsy/data/notifications/upi_credit_parser.dart';
import 'package:exsy/data/sms/bank_sms_parser.dart';
import 'package:exsy/data/sms/sms_bridge.dart';
import 'package:exsy/data/sms/sms_capture.dart';
import 'package:exsy/data/transactions/transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/capture_fakes.dart';

// A new user with an IOB account, as found on a tester's phone on 1 Nov
// 2026 (testing 10 and 11). IOB's texts show two digits of the account,
// BHIM's alert four, Navi's none. Wording as the apps send it; names,
// numbers and references made up.
const iob = 'BV-IOBXYZ-S';
const bhim = 'in.org.npci.upiapp';
const navi = 'com.naviapp';
const gpay = 'com.google.android.apps.nbu.paisa.user';

String iobCredit(int rupees, String ref) =>
    'Your a/c no. XXXXX42 is credited by Rs.$rupees.00 on 2026-11-01 18:02:11.123, from A RAVI KUMAR-ravikumar01-1@okicici'
    '(UPI Ref no $ref).Payer Remark - testing 11';

String iobDebit(int rupees, String ref) =>
    'Your a/c XXXXX42 debited for payee Kumar Tea for Rs. $rupees.00 on 2026-10-26, ref $ref.'
    'If not you, report to your bank immediately-IOB';

const bhimAlert = 'Received INR 1.00 in your INDIAN OVERSEAS BANK account(XX7742) from A Ravi Kumar';

final now = DateTime.now();
DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('reading IOB', () {
    test("texts showing two digits of the account are payments on it", () {
      final credit = BankSmsParser.parse(iob, iobCredit(1, '293875918264'))!;
      expect(credit.amountPaise, 100);
      expect(credit.direction, 'credit');
      expect(credit.payee, 'A RAVI KUMAR', reason: 'the UPI ID after the name is left off');
      expect(credit.reference, '293875918264');
      expect(AccountRef.fromSms(iob, iobCredit(1, '293875918264'))?.digits, '42');
      expect(BankSmsParser.bankName(iob), 'IOB');

      final debit = BankSmsParser.parse(iob, iobDebit(80, '293175918264'))!;
      expect(debit.amountPaise, 8000);
      expect(debit.direction, 'debit');
      expect(debit.payee, 'Kumar Tea');
      expect(debit.reference, '293175918264');
    });

    test('two digits count only after "a/c" or "card" - a bare "XX42" is not an account', () {
      expect(BankSmsParser.accountSuffix('Rs 50 debited from XX42 today'), isNull);
      expect(BankSmsParser.accountSuffix('Rs 50 debited from XX454 today'), '454');
    });

    test('two digits match the same account written longer, and the exact digits win', () {
      expect(digitsMatch('42', '7742'), isTrue);
      expect(digitsMatch('4', '7742'), isFalse);
      BankAccount account(String id, String digits) =>
          BankAccount(id: id, bank: 'IOB', digits: digits, pending: false, createdAt: now);
      final accounts = [account('a', '6342'), account('b', '7742')];
      expect(matchAccount(accounts, const AccountRef(bank: 'IOB', digits: '7742'))?.id, 'b');
      expect(matchAccount(accounts, const AccountRef(bank: 'SBI', digits: '7742')), isNull);
    });
  });

  group("UPI apps' alerts name the account", () {
    test("BHIM: the bank and four digits", () {
      final credit = UpiCreditParser.parse('BHIM', bhimAlert)!;
      expect(credit.amountPaise, 100);
      expect(credit.payer, 'A Ravi Kumar');
      expect(credit.bank, 'IOB');
      expect(credit.accountDigits, '7742');
    });

    test('Navi: the bank only', () {
      final credit = UpiCreditParser.parse(
        '₹1 received',
        'Received ₹1 from A Ravi Kumar. Deposited in your Indian Overseas Bank account.',
      )!;
      expect(credit.payer, 'A Ravi Kumar');
      expect(credit.bank, 'IOB');
      expect(credit.accountDigits, isNull);
    });

    test("GPay: nothing - and a bank isn't made up", () {
      final credit = UpiCreditParser.parse('Mr Dinesh paid you ₹250.00', 'Tap to view.')!;
      expect(credit.bank, isNull);
      expect(UpiCreditParser.parse('Paytm', 'Received ₹99 from Priya in your account XX1234')!.bank, isNull);
    });

    test('bank names however an app writes them', () {
      expect(BankSmsParser.bankFromFullName('INDIAN OVERSEAS BANK'), 'IOB');
      expect(BankSmsParser.bankFromFullName('State Bank of India'), 'SBI');
      expect(BankSmsParser.bankFromFullName('SBI'), 'SBI');
      expect(BankSmsParser.bankFromFullName('HDFC Bank'), 'HDFC');
      expect(BankSmsParser.bankFromFullName('Indian Bank'), isNull);
    });
  });

  group('a new user', () {
    late AppDatabase db;
    late FakeSms sms;
    late SmsCapture capture;
    late AccountsService service;
    late FakeCaptureInbox inbox;
    late CaptureProcessor processor;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      sms = FakeSms();
      final repository = TransactionRepository(db: db);
      final journal = CaptureJournal(db: db);
      capture = SmsCapture(bridge: sms, transactions: repository, db: db, journal: journal);
      service = AccountsService(db: db, sms: capture, bridge: sms);
      inbox = FakeCaptureInbox();
      processor = CaptureProcessor(inbox: inbox, sms: capture, transactions: repository, db: db, journal: journal);
    });
    tearDown(() => db.close());

    Future<String> personal() async => (await db.allSpacesOnce()).single.id;

    test("setup finds an IOB account from its two-digit texts", () async {
      sms.inbox.addAll([
        BusinessSms(sender: iob, body: iobDebit(80, '293175918264'), receivedAt: ago(9000)),
        BusinessSms(sender: iob, body: iobCredit(500, '293175918260'), receivedAt: ago(3000)),
      ]);
      final found = await service.discover();
      expect([for (final d in found) '${d.ref.bank} ${d.ref.digits} ×${d.alerts}'], ['IOB 42 ×2']);
    });

    group('whose setup found no account', () {
      setUp(() => service.completeSetup(spaceNames: ['Personal'], accounts: []));

      test("BHIM's alert is saved, and its account is asked about", () async {
        inbox.notification(bhim, 'BHIM', bhimAlert, ago(5));
        expect(await processor.processPending(), 1);

        final credit = (await db.allTransactionsOnce()).single;
        expect(credit.amountPaise, 100);
        expect(credit.spaceId, await personal(), reason: 'shown while exsy asks');
        final asked = (await db.allBankAccountsOnce()).single;
        expect('${asked.bank} ${asked.digits} pending:${asked.pending}', 'IOB 7742 pending:true');
        expect(credit.bankAccountId, asked.id);

        // IOB's own text for it waits for the answer, then is the same payment.
        sms.inbox.add(BusinessSms(sender: iob, body: iobCredit(1, '293875918264'), receivedAt: ago(4)));
        await capture.scanNew();
        expect(await db.allTransactionsOnce(), hasLength(1));
        expect((await db.allBankAccountsOnce()), hasLength(1), reason: '"42" is the same account as "7742"');

        await service.trackAccount(asked.id, await personal());
        final tracked = await db.allTransactionsOnce();
        expect(tracked, hasLength(1));
        expect(tracked.single.bankAccountId, asked.id);
        expect(tracked.single.spaceId, await personal());
      });

      test("not tracking the account BHIM named hides what came into it", () async {
        inbox.notification(bhim, 'BHIM', bhimAlert, ago(5));
        await processor.processPending();
        await service.ignoreAccount((await db.allBankAccountsOnce()).single.id);
        expect((await db.allTransactionsOnce()).single.spaceId, isNull);
      });

      test("IOB's texts find the account by themselves; BHIM then fills in its digits", () async {
        sms.inbox.add(BusinessSms(sender: iob, body: iobDebit(80, '293175918264'), receivedAt: ago(600)));
        await capture.scanNew();
        final asked = (await db.allBankAccountsOnce()).single;
        expect('${asked.bank} ${asked.digits}', 'IOB 42');

        await service.trackAccount(asked.id, await personal());
        inbox.notification(bhim, 'BHIM', bhimAlert, ago(5));
        await processor.processPending();
        expect((await db.allBankAccountsOnce()).single.digits, '7742');
        final credit = (await db.allTransactionsOnce()).singleWhere((t) => t.direction == 'credit');
        expect(credit.bankAccountId, asked.id);
      });

      test("Navi's alert, naming no account, is saved in the space on screen", () async {
        inbox.notification(
          navi,
          '₹1 received',
          'Received ₹1 from A Ravi Kumar. Deposited in your Indian Overseas Bank account.',
          ago(5),
        );
        expect(await processor.processPending(), 1);
        final credit = (await db.allTransactionsOnce()).single;
        expect(credit.spaceId, await personal());
        expect(credit.bankAccountId, isNull);
        expect(await db.allBankAccountsOnce(), isEmpty, reason: 'no digits, so nothing to ask about');
      });

      test("a GPay payment is saved in the space on screen, not lost", () async {
        inbox.screen(gpay, '₹45\nPaid to\nKumar Tea\n25 October 2026, 10:10 pm', ago(1));
        expect(await processor.processPending(), 1);
        expect((await db.allTransactionsOnce()).single.spaceId, await personal());
      });

      test('records lost before 2.2 are filed into the space on screen - once', () async {
        Future<void> add(String id, String source, {String? accountId}) => db.upsertTransaction(
              LocalTransactionsCompanion.insert(
                clientId: id,
                amountPaise: 4500,
                direction: 'debit',
                source: source,
                occurredAt: ago(60),
                createdAt: ago(60),
                bankAccountId: Value(accountId),
              ),
            );
        await db.upsertBankAccount(
          BankAccountsCompanion.insert(id: 'ignored', bank: 'HDFC', digits: '4321', createdAt: now),
        );
        await add('gpay-lost', 'upi_screen');
        await add('gpay-ignored', 'upi_screen', accountId: 'ignored');
        await add('sms-ignored', 'bank_sms');

        await processor.processPending();
        final spaces = {for (final t in await db.allTransactionsOnce()) t.clientId: t.spaceId};
        expect(spaces, {'gpay-lost': await personal(), 'gpay-ignored': null, 'sms-ignored': null});

        await add('later', 'upi_screen');
        await processor.processPending();
        expect((await db.allTransactionsOnce()).singleWhere((t) => t.clientId == 'later').spaceId, isNull);
      });
    });

    test("the first scan after 2.2 looks back 30 days for accounts it couldn't read before", () async {
      const sbi = AccountRef(bank: 'SBI', digits: '4321');
      await service.completeSetup(spaceNames: ['Personal'], accounts: [(ref: sbi, spaceIndex: 0)]);
      // An SBI payment an hour ago: normally the scan reads from there on.
      sms.inbox.addAll([
        BusinessSms(
          sender: 'JD-SBIUPI-S',
          body: 'Dear UPI user A/C X4321 debited by 50.00 on date 01Nov26 trf to MYJIO Refno 293833333337',
          receivedAt: ago(60),
        ),
        BusinessSms(sender: iob, body: iobDebit(80, '293175918264'), receivedAt: ago(20 * 24 * 60)),
      ]);
      await capture.scanNew();
      expect([for (final a in await db.allBankAccountsOnce()) if (a.pending) '${a.bank} ${a.digits}'], ['IOB 42']);

      // Only once: another bank's old text isn't read again.
      sms.inbox.add(
        BusinessSms(
          sender: 'VM-HDFCBK-S',
          body: 'Rs.30.00 debited from a/c **9876 on 18-10-26 to VPA zomato@icici(UPI Ref No 293833333339).',
          receivedAt: ago(10 * 24 * 60),
        ),
      );
      await capture.scanNew();
      expect([for (final a in await db.allBankAccountsOnce()) if (a.pending) a.bank], ['IOB']);
    });
  });
}
