import 'dart:async';

import 'package:drift/native.dart';
import 'package:exsy/data/accounts/account_matching.dart';
import 'package:exsy/data/accounts/accounts_service.dart';
import 'package:exsy/data/capture/capture_journal.dart';
import 'package:exsy/data/capture/capture_processor.dart';
import 'package:exsy/data/local/app_database.dart';
import 'package:exsy/data/sms/bank_sms_parser.dart';
import 'package:exsy/data/sms/sms_bridge.dart';
import 'package:exsy/data/sms/sms_capture.dart';
import 'package:exsy/data/transactions/transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/capture_fakes.dart';

const sbi = AccountRef(bank: 'SBI', digits: '0469');
const hdfc = AccountRef(bank: 'HDFC', digits: '4321');
const gpay = 'com.google.android.apps.nbu.paisa.user';

final now = DateTime.now();
DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));

String sbiBody(int rupees, String ref) =>
    'Dear UPI user A/C XXXXX0469 debited by $rupees.00 on date 18Sep26 trf to MYJIO Refno $ref '
    'If not u? call-1800111109';

BusinessSms sbiDebit(int rupees, String ref, DateTime at) =>
    BusinessSms(sender: 'JD-SBIUPI-S', body: sbiBody(rupees, ref), receivedAt: at);

BusinessSms hdfcDebit(int rupees, String ref, DateTime at) => BusinessSms(
      sender: 'VM-HDFCBK-S',
      body: 'Rs.$rupees.00 debited from a/c **4321 on 18-09-26 to VPA swiggy@icici(UPI Ref No $ref). '
          'Avl bal: Rs 12,345.67',
      receivedAt: at,
    );

String iciciBody(int rupees, String ref) =>
    'Rs.$rupees.00 debited from a/c **1111 on 18-09-26 to VPA amazon@apl(UPI Ref No $ref).';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late FakeSms sms;
  late TransactionRepository repository;
  late SmsCapture capture;
  late AccountsService service;
  late FakeCaptureInbox inbox;
  late CaptureProcessor processor;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    sms = FakeSms();
    repository = TransactionRepository(db: db);
    final journal = CaptureJournal(db: db);
    capture = SmsCapture(bridge: sms, transactions: repository, db: db, journal: journal);
    service = AccountsService(db: db, sms: capture, bridge: sms);
    inbox = FakeCaptureInbox();
    processor = CaptureProcessor(inbox: inbox, sms: capture, transactions: repository, db: db, journal: journal);
  });
  tearDown(() => db.close());

  Future<Map<int, String?>> spaceByAmount() async {
    final names = {for (final s in await db.allSpacesOnce()) s.id: s.name};
    return {for (final t in await db.allTransactionsOnce()) t.amountPaise: names[t.spaceId]};
  }

  group('account matching', () {
    test('digits match when one ends with the other and they share at least two', () {
      expect(digitsMatch('0469', '0469'), isTrue);
      expect(digitsMatch('469', '50469'), isTrue);
      expect(digitsMatch('0469', '1469'), isFalse);
      expect(digitsMatch('69', '0469'), isTrue);
      expect(digitsMatch('9', '0469'), isFalse);
    });

    test('only business sender IDs pass as a bank sender', () {
      expect(BankSmsParser.isSenderId('JD-SBIUPI-S'), isTrue);
      expect(BankSmsParser.isSenderId('VM-HDFCBK'), isTrue);
      expect(BankSmsParser.isSenderId('SBIUPI'), isTrue);
      expect(BankSmsParser.isSenderId('+919876543210'), isFalse);
      expect(BankSmsParser.isSenderId('987654'), isFalse);
      expect(BankSmsParser.isSenderId('State Bank of India'), isFalse);
      expect(BankSmsParser.isSenderId('Ravi'), isFalse);
      expect(BankSmsParser.isSenderId('jd-sbiupi-s'), isFalse);
    });

    test('discoverAccounts groups alerts by account, busiest first, under the longest digits', () {
      final found = discoverAccounts([
        for (final m in [
          sbiDebit(10, '252933333337', ago(30)),
          hdfcDebit(20, '252933333335', ago(20)),
          BusinessSms(
            sender: 'VM-HDFCBK-S',
            body: 'Rs.30.00 debited from a/c XX321 on 18-09-26 to VPA zomato@icici(UPI Ref No 252933333339).',
            receivedAt: ago(10),
          ),
        ])
          (sender: m.sender, body: m.body, at: m.receivedAt),
      ]);

      expect([for (final d in found) '${d.ref.bank} ${d.ref.digits} ×${d.alerts}'], ['HDFC 4321 ×2', 'SBI 0469 ×1']);
      expect(found.first.latest, ago(10));
    });
  });

  group('setup', () {
    test('files each tracked account into its space and keeps the rest out', () async {
      // Saved before spaces existed: an entry made by hand and an ICICI alert.
      await repository.addManualTransaction(amountPaise: 5000, direction: 'debit', occurredAt: ago(500));
      await repository.addBankSmsTransactionIfNew(
        amountPaise: 4000,
        direction: 'debit',
        dedupeKey: 'debit:252933333331',
        occurredAt: ago(400),
        rawText: 'AX-ICICIB-S\n${iciciBody(40, '252933333331')}',
      );
      sms.inbox.addAll([
        sbiDebit(10, '252933333337', ago(60)),
        hdfcDebit(20, '252933333335', ago(50)),
        BusinessSms(sender: 'AX-ICICIB-S', body: iciciBody(30, '252933333339'), receivedAt: ago(40)),
      ]);

      final found = await service.discover();
      expect(found.map((d) => d.ref.bank), unorderedEquals(['SBI', 'HDFC', 'ICICI']));
      await service.completeSetup(
        spaceNames: ['Personal', 'Shop'],
        accounts: [
          for (final d in found) (ref: d.ref, spaceIndex: switch (d.ref.bank) {'SBI' => 0, 'HDFC' => 1, _ => null}),
        ],
      );

      // ICICI's new alert isn't saved; its old one stays out of every space.
      expect(await spaceByAmount(), {1000: 'Personal', 2000: 'Shop', 4000: null, 5000: 'Personal'});
      final personal = (await db.allSpacesOnce()).first;
      expect(personal.name, 'Personal');
      expect(await db.setting(currentSpaceKey), personal.id);
      expect(await db.setting(setupDoneKey), '1');
      final icici = (await db.allBankAccountsOnce()).singleWhere((a) => a.bank == 'ICICI');
      expect(icici.spaceId, isNull);
      expect(icici.pending, isFalse);
    });

    test('nothing is captured before setup', () async {
      sms.inbox.add(sbiDebit(10, '252933333337', ago(5)));
      inbox.notification(gpay, 'Mr Dinesh paid you ₹250.00', 'Tap to view.', ago(4));

      expect(await capture.scanNew(), 0);
      expect(await processor.processPending(), 0);
      expect(await db.allTransactionsOnce(), isEmpty);
      // Still waiting for after setup.
      expect(inbox.items, hasLength(1));
    });
  });

  group('after setup', () {
    test('an alert from a new account waits for the user; tracking it brings its alerts in', () async {
      sms.inbox.add(sbiDebit(10, '252933333337', ago(60)));
      await service.completeSetup(spaceNames: ['Personal'], accounts: [(ref: sbi, spaceIndex: 0)]);

      sms.inbox.add(hdfcDebit(20, '252933333335', ago(5)));
      expect(await capture.scanNew(), 0);
      final pending = (await db.allBankAccountsOnce()).singleWhere((a) => a.pending);
      expect('${pending.bank} ${pending.digits}', 'HDFC 4321');

      final shop = await service.createSpace('Shop');
      await service.trackAccount(pending.id, shop);
      expect(await spaceByAmount(), {1000: 'Personal', 2000: 'Shop'});
      expect((await db.allTransactionsOnce()).singleWhere((t) => t.amountPaise == 2000).bankAccountId, pending.id);

      // Not tracking it any more hides its payments - they aren't deleted.
      await service.ignoreAccount(pending.id);
      expect(await spaceByAmount(), {1000: 'Personal', 2000: null});
    });

    test("alerts that don't name a tracked account of that bank aren't saved", () async {
      await service.completeSetup(spaceNames: ['Personal'], accounts: [(ref: sbi, spaceIndex: 0)]);
      sms.inbox.addAll([
        // No account digits at all.
        BusinessSms(
          sender: 'JD-SBIUPI-S',
          body: 'Dear UPI user debited by 70.00 on date 18Sep26 trf to X Refno 252933333330',
          receivedAt: ago(3),
        ),
        // The right digits from another bank.
        BusinessSms(
          sender: 'VM-HDFCBK-S',
          body: 'Rs.80.00 debited from a/c **0469 on 18-09-26 to VPA x@icici(UPI Ref No 252933333373).',
          receivedAt: ago(2),
        ),
      ]);

      await capture.scanNew();
      expect(await db.allTransactionsOnce(), isEmpty);
    });

    test("an account added by hand that exsy already knows isn't added twice", () async {
      sms.inbox.add(hdfcDebit(20, '252933333335', ago(30)));
      await service.completeSetup(
        spaceNames: ['Personal'],
        accounts: [(ref: sbi, spaceIndex: 0), (ref: hdfc, spaceIndex: null)],
      );
      final personal = (await db.allSpacesOnce()).single;

      await service.addAccount(const AccountRef(bank: 'HDFC', digits: '321'), spaceId: personal.id);
      final hdfcAccounts = (await db.allBankAccountsOnce()).where((a) => a.bank == 'HDFC');
      expect(hdfcAccounts.single.spaceId, personal.id);
      expect(await spaceByAmount(), {2000: 'Personal'});
    });

    test('tracking an account while a scan is running still reads its history', () async {
      await service.completeSetup(spaceNames: ['Personal'], accounts: [(ref: sbi, spaceIndex: 0)]);
      sms.inbox.add(hdfcDebit(20, '252933333335', ago(30)));
      await capture.scanNew();
      final pending = (await db.allBankAccountsOnce()).singleWhere((a) => a.pending);

      sms
        ..hold = Completer<void>()
        ..readStarted = Completer<void>();
      final scan = capture.scanNew();
      await sms.readStarted!.future;
      final track = service.trackAccount(pending.id, (await db.allSpacesOnce()).single.id);
      sms.hold!.complete();
      await Future.wait([scan, track]);

      expect(await spaceByAmount(), {2000: 'Personal'});
    });

    test('Truecaller copies of bank alerts count only from a real sender ID', () async {
      await service.completeSetup(spaceNames: ['Personal'], accounts: [(ref: sbi, spaceIndex: 0)]);
      // A name anyone could give their own number, then the real sender.
      inbox
        ..notification('com.truecaller', 'SBI Bank', sbiBody(40, '252933333375'), ago(3))
        ..notification('com.truecaller', 'JD-SBIUPI-S', sbiBody(50, '252933333377'), ago(2));

      expect(await processor.processPending(), 1);
      expect(await spaceByAmount(), {5000: 'Personal'});
      expect(inbox.items, isEmpty);

      // The inbox copy of the same alert is the same transaction.
      sms.inbox.add(sbiDebit(50, '252933333377', ago(2)));
      await capture.scanNew();
      expect(await db.allTransactionsOnce(), hasLength(1));
    });

    test("a UPI app's received money goes to the account set for it, else the busiest", () async {
      sms.inbox.addAll([
        sbiDebit(10, '252933333337', ago(90)),
        sbiDebit(11, '252933333335', ago(80)),
        hdfcDebit(20, '252933333339', ago(70)),
      ]);
      await service.completeSetup(
        spaceNames: ['Personal', 'Shop'],
        accounts: [(ref: sbi, spaceIndex: 0), (ref: hdfc, spaceIndex: 1)],
      );
      final accounts = await db.allBankAccountsOnce();
      final sbiAccount = accounts.singleWhere((a) => a.bank == 'SBI');
      final hdfcAccount = accounts.singleWhere((a) => a.bank == 'HDFC');
      inbox.notification(gpay, 'Mr Dinesh paid you ₹250.00', 'Tap to view.', ago(5));
      await processor.processPending();
      expect((await db.allTransactionsOnce()).singleWhere((t) => t.amountPaise == 25000).bankAccountId, sbiAccount.id);
      expect((await db.upiAppAccountsOnce())[gpay], sbiAccount.id);

      await service.setReceivingAccount('net.one97.paytm', hdfcAccount.id);
      inbox.notification('net.one97.paytm', 'Paytm', 'You have received Rs. 99.50 from Priya.', ago(4));
      await processor.processPending();
      expect((await spaceByAmount())[9950], 'Shop');
    });
  });
}
