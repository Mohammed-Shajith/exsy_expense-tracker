import '../local/app_database.dart';
import '../sms/bank_sms_parser.dart';

/// A bank account as it appears in SMS alerts: the bank (from the sender
/// ID) and the digits the alert shows.
class AccountRef {
  const AccountRef({required this.bank, required this.digits});

  final String bank;
  final String digits;

  /// The account an alert is about, or null when it names none - that
  /// alert can't be trusted to be the user's.
  static AccountRef? fromSms(String sender, String body) {
    final digits = BankSmsParser.accountSuffix(body);
    if (digits == null) return null;
    return AccountRef(bank: BankSmsParser.bankName(sender), digits: digits);
  }

  /// From a captured bank SMS row's stored text ("sender\nbody").
  static AccountRef? fromRawText(String? raw) {
    if (raw == null) return null;
    final newline = raw.indexOf('\n');
    if (newline < 0) return null;
    return fromSms(raw.substring(0, newline), raw.substring(newline + 1));
  }
}

/// Banks print different amounts of an account number - "X4321",
/// "XXXXX0469", "**469", IOB's "XXXXX42" - so two are the same account when
/// one ends with the other and they share at least two digits.
bool digitsMatch(String a, String b) {
  final (short, long) = a.length <= b.length ? (a, b) : (b, a);
  return short.length >= 2 && long.endsWith(short);
}

/// The saved account an alert belongs to: same bank, matching digits - the
/// exact digits first, when two accounts there end the same way.
BankAccount? matchAccount(Iterable<BankAccount> accounts, AccountRef ref) {
  final atBank = accounts.where((a) => a.bank == ref.bank);
  return atBank.where((a) => a.digits == ref.digits).firstOrNull ??
      atBank.where((a) => digitsMatch(a.digits, ref.digits)).firstOrNull;
}

/// An account found while reading the user's SMS during setup.
class DiscoveredAccount {
  DiscoveredAccount({
    required this.ref,
    required this.alerts,
    required this.latest,
  });

  /// Under the longest digits its alerts show.
  AccountRef ref;

  /// How many transaction alerts named it.
  int alerts;
  DateTime latest;
}

/// Groups transaction alerts by the account they name, busiest first.
/// Different digit lengths for one account ("X4321", "**321") count as one,
/// kept under the longest.
List<DiscoveredAccount> discoverAccounts(
  Iterable<({String sender, String body, DateTime at})> messages,
) {
  final found = <DiscoveredAccount>[];
  for (final sms in messages) {
    if (BankSmsParser.parse(sms.sender, sms.body) == null) continue;
    final ref = AccountRef.fromSms(sms.sender, sms.body);
    if (ref == null) continue;
    final known = found
        .where(
          (d) =>
              d.ref.bank == ref.bank && digitsMatch(d.ref.digits, ref.digits),
        )
        .firstOrNull;
    if (known == null) {
      found.add(DiscoveredAccount(ref: ref, alerts: 1, latest: sms.at));
      continue;
    }
    known.alerts++;
    if (ref.digits.length > known.ref.digits.length) known.ref = ref;
    if (sms.at.isAfter(known.latest)) known.latest = sms.at;
  }
  return found..sort((a, b) => b.alerts.compareTo(a.alerts));
}
