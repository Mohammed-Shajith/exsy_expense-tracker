/// A completed payment as a UPI app's success screen shows it, read line by
/// line. GPay's reads "₹2", "Paid to", "Vikram S", "Banking name: Vikram S",
/// "25 October 2026, 11:01 pm".
class PaymentScreen {
  const PaymentScreen({
    required this.amountPaise,
    this.payee,
    this.paidAt,
    this.reference,
  });

  final int amountPaise;
  final String? payee;

  /// When the screen says it was paid, to the minute.
  final DateTime? paidAt;

  /// The UPI transaction ID, when the screen shows it.
  final String? reference;

  static final _paidTo = RegExp(r'^paid to\b[:\s]*(.*)$', caseSensitive: false);
  static final _amount = RegExp(r'₹\s*([\d,]+(?:\.\d{1,2})?)');
  static final _bankingName = RegExp(
    r'^banking name[:\s]*(.+)$',
    caseSensitive: false,
  );
  static final _reference = RegExp(
    r'upi (?:transaction|txn|ref(?:erence)?)\.?\s*(?:id|no\.?)?[:\s]*(\d{10,})',
    caseSensitive: false,
  );
  static final _date = RegExp(
    r'(\d{1,2})\s+(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\s+(\d{4}),?\s+(\d{1,2}):(\d{2})\s*([ap])\.?\s*m',
    caseSensitive: false,
  );
  static const _months = [
    'jan',
    'feb',
    'mar',
    'apr',
    'may',
    'jun',
    'jul',
    'aug',
    'sep',
    'oct',
    'nov',
    'dec',
  ];

  /// Null unless it's a success screen with an amount.
  static PaymentScreen? parse(String text) {
    // GPay spaces names with doubled spaces ("Vikram  S") and puts a narrow
    // no-break space before "pm".
    final lines = [
      for (final line in text.split('\n'))
        if (line.trim().isNotEmpty) line.replaceAll(RegExp(r'\s+'), ' ').trim(),
    ];
    final paidToAt = lines.indexWhere(_paidTo.hasMatch);
    if (paidToAt < 0) return null;

    // The amount is shown above "Paid to"; anything below may be cashback
    // or a reward.
    final amountLine = [
      ...lines.take(paidToAt).toList().reversed,
      ...lines.skip(paidToAt),
    ].where(_amount.hasMatch).firstOrNull;
    final rupees = amountLine == null
        ? null
        : double.tryParse(
            _amount.firstMatch(amountLine)!.group(1)!.replaceAll(',', ''),
          );
    if (rupees == null || rupees <= 0) return null;

    final sameLine = _paidTo.firstMatch(lines[paidToAt])!.group(1)!.trim();
    final next = lines
        .skip(paidToAt + 1)
        .where((l) => !_amount.hasMatch(l) && !_bankingName.hasMatch(l))
        .firstOrNull;
    final bankingName = lines
        .map(_bankingName.firstMatch)
        .whereType<RegExpMatch>()
        .firstOrNull
        ?.group(1)
        ?.trim();
    final payee = sameLine.isNotEmpty ? sameLine : (next ?? bankingName);

    final all = lines.join('\n');
    return PaymentScreen(
      amountPaise: (rupees * 100).round(),
      payee: payee,
      paidAt: _parseDate(all),
      reference: _reference.firstMatch(all)?.group(1),
    );
  }

  static DateTime? _parseDate(String text) {
    final m = _date.firstMatch(text);
    if (m == null) return null;
    final month = _months.indexOf(m.group(2)!.toLowerCase()) + 1;
    var hour = int.parse(m.group(4)!) % 12;
    if (m.group(6)!.toLowerCase() == 'p') hour += 12;
    return DateTime(
      int.parse(m.group(3)!),
      month,
      int.parse(m.group(1)!),
      hour,
      int.parse(m.group(5)!),
    );
  }

  /// Identifies the payment across re-reads of its screen.
  String get identity =>
      reference ??
      '$amountPaise|${payee ?? ''}|${paidAt?.toIso8601String() ?? ''}';
}

List<String> _lines(String text) => [
  for (final line in text.split('\n'))
    if (line.trim().isNotEmpty) line.replaceAll(RegExp(r'\s+'), ' ').trim(),
];

int? _paise(String amount) {
  final rupees = double.tryParse(amount.replaceAll(',', ''));
  return rupees == null || rupees <= 0 ? null : (rupees * 100).round();
}

final _anyAmount = RegExp(r'₹\s*([\d,]+(?:\.\d{1,2})?)');

/// GPay's UPI PIN screen, shown before every payment: the paying bank,
/// "Pay ₹2.00", "To Vikram S", "Enter your PIN". (The PIN itself is never
/// readable.)
class PinScreen {
  const PinScreen({required this.amountPaise, this.payee, this.bank});

  final int amountPaise;
  final String? payee;

  /// The paying bank as the screen names it - "State Bank of India".
  final String? bank;

  static final _enterPin = RegExp(
    r'\benter (?:your )?(?:upi )?pin\b',
    caseSensitive: false,
  );
  static final _pay = RegExp(
    r'^pay\s*₹\s*([\d,]+(?:\.\d{1,2})?)',
    caseSensitive: false,
  );
  static final _to = RegExp(r'^to\s+(.+)$', caseSensitive: false);

  static PinScreen? parse(String text) {
    final lines = _lines(text);
    if (!lines.any(_enterPin.hasMatch)) return null;
    final pay = lines.map(_pay.firstMatch).whereType<RegExpMatch>().firstOrNull;
    final paise = pay == null ? null : _paise(pay.group(1)!);
    if (paise == null) return null;
    final bankLabel = lines.indexWhere((l) => l.toLowerCase() == 'bank name');
    return PinScreen(
      amountPaise: paise,
      payee: lines
          .map(_to.firstMatch)
          .whereType<RegExpMatch>()
          .firstOrNull
          ?.group(1),
      bank: bankLabel > 0 ? lines[bankLabel - 1] : null,
    );
  }
}

/// What the phone's screen reader puts on the capture inbox, instead of the
/// screen, for a screen shown right after a payment's PIN screen (see
/// AfterPinWatcher on the Android side): GPay's success screen, which it
/// hides from exsy and so reads blank, or any other screen.
class AfterPinMarker {
  AfterPinMarker._();

  static const hidden = 'exsy:after-pin:hidden';
  static const other = 'exsy:after-pin:other';
}

/// GPay's "Your money has not been debited" screen.
class FailedPaymentScreen {
  const FailedPaymentScreen({required this.amountPaise, this.payee});

  final int amountPaise;
  final String? payee;

  static final _failed = RegExp(
    r'not been debited|payment (?:has )?(?:failed|declined)',
    caseSensitive: false,
  );
  static final _paying = RegExp(r'^paying\s+(.+)$', caseSensitive: false);

  static FailedPaymentScreen? parse(String text) {
    final lines = _lines(text);
    if (!lines.any(_failed.hasMatch)) return null;
    final amount = lines
        .map(_anyAmount.firstMatch)
        .whereType<RegExpMatch>()
        .firstOrNull;
    final paise = amount == null ? null : _paise(amount.group(1)!);
    if (paise == null) return null;
    return FailedPaymentScreen(
      amountPaise: paise,
      payee: lines
          .map(_paying.firstMatch)
          .whereType<RegExpMatch>()
          .firstOrNull
          ?.group(1),
    );
  }
}

/// A payment line in GPay's chat with someone: "Payment to Vikram", "₹2",
/// "Paid • 11:01 pm".
class ChatPayment {
  const ChatPayment({
    required this.payee,
    required this.amountPaise,
    required this.status,
    this.at,
  });

  final String payee;
  final int amountPaise;

  /// "paid", "failed", "declined", "pending" or "processing".
  final String status;

  /// When, if the line gives a time of day (today's payments do; older
  /// ones show only a date).
  final DateTime? at;

  static final _start = RegExp(r'^payment to\s+(.+)$', caseSensitive: false);
  static final _amount = RegExp(r'^₹\s*([\d,]+(?:\.\d{1,2})?)$');
  static final _status = RegExp(
    r'^(paid|failed|declined|pending|processing)\s*•\s*(.*)$',
    caseSensitive: false,
  );
  static final _time = RegExp(
    r'^(\d{1,2}):(\d{2})\s*([ap])\.?\s*m',
    caseSensitive: false,
  );

  /// The outgoing payments a chat shows, read at [seenAt].
  static List<ChatPayment> parseAll(String text, {required DateTime seenAt}) {
    final found = <ChatPayment>[];
    String? payee;
    int? paise;
    for (final line in _lines(text)) {
      final start = _start.firstMatch(line);
      if (start != null) {
        final to = start.group(1)!;
        payee = to.toLowerCase() == 'you' ? null : to;
        paise = null;
        continue;
      }
      final amount = _amount.firstMatch(line);
      if (amount != null) {
        paise = _paise(amount.group(1)!);
        continue;
      }
      final status = _status.firstMatch(line);
      if (status == null || payee == null || paise == null) continue;
      found.add(
        ChatPayment(
          payee: payee,
          amountPaise: paise,
          status: status.group(1)!.toLowerCase(),
          at: _timeToday(status.group(2)!, seenAt),
        ),
      );
      payee = null;
      paise = null;
    }
    return found;
  }

  static DateTime? _timeToday(String text, DateTime seenAt) {
    final m = _time.firstMatch(text.trim());
    if (m == null) return null;
    var hour = int.parse(m.group(1)!) % 12;
    if (m.group(3)!.toLowerCase() == 'p') hour += 12;
    final at = DateTime(
      seenAt.year,
      seenAt.month,
      seenAt.day,
      hour,
      int.parse(m.group(2)!),
    );
    // Read just after midnight, "11:58 pm" was yesterday.
    return at.isAfter(seenAt.add(const Duration(minutes: 5)))
        ? at.subtract(const Duration(days: 1))
        : at;
  }
}

/// Whether two names for the same person agree - GPay's chat uses the
/// contact's name ("Vikram"), the PIN screen the banking name ("Vikram S").
bool samePayee(String? a, String? b) {
  if (a == null || b == null) return true;
  String first(String name) =>
      name.toLowerCase().trim().split(RegExp(r'\s+')).first;
  return first(a) == first(b);
}

const _monthNames = [
  'january',
  'february',
  'march',
  'april',
  'may',
  'june',
  'july',
  'august',
  'september',
  'october',
  'november',
  'december',
];

int? _month(String name) {
  final lower = name.toLowerCase();
  for (var i = 0; i < 12; i++) {
    if (_monthNames[i].startsWith(
      lower.length >= 3 ? lower.substring(0, 3) : lower,
    ))
      return i + 1;
  }
  return null;
}

/// One entry of GPay's transaction history list: "Bigsave Supermarket",
/// "₹106 debited", "25 October" (no time). A failed one shows "₹10" with
/// "Failed" and moved no money.
class HistoryEntry {
  const HistoryEntry({
    required this.payee,
    required this.amountPaise,
    required this.direction,
    required this.date,
  });

  final String? payee;
  final int amountPaise;

  /// "debit" or "credit".
  final String direction;

  /// The day only - the list doesn't show times.
  final DateTime date;

  static final _moved = RegExp(
    r'^₹\s*([\d,]+(?:\.\d{1,2})?)\s+(debited|credited)$',
    caseSensitive: false,
  );
  static final _plain = RegExp(r'^₹\s*([\d,]+(?:\.\d{1,2})?)$');
  static final _dayMonth = RegExp(
    r'^(\d{1,2})\s+([a-z]+)$',
    caseSensitive: false,
  );
  static final _year = RegExp(r'^(20\d{2})$');
  static final _status = RegExp(
    r'^(completed|pending|processing|refunded|failed)$',
    caseSensitive: false,
  );

  /// The entries a history screen shows, read at [seenAt]. Entries that
  /// failed, or are still pending, are left out.
  static List<HistoryEntry> parseAll(String text, {required DateTime seenAt}) {
    final lines = _lines(text);
    final entries = <HistoryEntry>[];
    int? year;
    for (var i = 0; i < lines.length; i++) {
      final heading = _year.firstMatch(lines[i]);
      if (heading != null) {
        year = int.parse(heading.group(1)!);
        continue;
      }
      final moved = _moved.firstMatch(lines[i]);
      final plain = moved == null ? _plain.firstMatch(lines[i]) : null;
      if (moved == null && plain == null) continue;
      // The date follows the amount; a status, if any, follows the date.
      final dateLine = i + 1 < lines.length
          ? _dayMonth.firstMatch(lines[i + 1])
          : null;
      if (dateLine == null) continue;
      final status = i + 2 < lines.length
          ? _status.firstMatch(lines[i + 2])?.group(1)?.toLowerCase()
          : null;
      if (moved == null ||
          status == 'failed' ||
          status == 'pending' ||
          status == 'processing')
        continue;
      final paise = _paise(moved.group(1)!);
      final month = _month(dateLine.group(2)!);
      if (paise == null || month == null) continue;
      final day = int.parse(dateLine.group(1)!);
      var date = DateTime(year ?? seenAt.year, month, day);
      // No year heading in view: the latest such date not after today.
      if (year == null && date.isAfter(seenAt))
        date = DateTime(seenAt.year - 1, month, day);
      final name =
          i > 0 && !_year.hasMatch(lines[i - 1]) && _month(lines[i - 1]) == null
          ? lines[i - 1]
          : null;
      entries.add(
        HistoryEntry(
          payee:
              name == null || _dayMonth.hasMatch(name) || _status.hasMatch(name)
              ? null
              : name,
          amountPaise: paise,
          direction: moved.group(2)!.toLowerCase() == 'debited'
              ? 'debit'
              : 'credit',
          date: date,
        ),
      );
    }
    return entries;
  }
}

/// A payment's details screen in GPay: "To Bigsave Supermarket", "₹106",
/// "Completed", "25 Oct 2026, 9:56 pm", "State Bank of India ending with
/// 4 3 2 1", "₹106 was debited", "UPI transaction ID", "2 5 0 4 ...".
class PaymentDetails {
  const PaymentDetails({
    required this.amountPaise,
    required this.direction,
    required this.at,
    this.payee,
    this.bank,
    this.accountDigits,
    this.reference,
  });

  final int amountPaise;
  final String direction;
  final DateTime at;
  final String? payee;

  /// "State Bank of India", and the account's digits, "4321".
  final String? bank;
  final String? accountDigits;

  /// The UPI transaction ID - the same reference the bank's SMS carries.
  final String? reference;

  static final _status = RegExp(r'^completed$', caseSensitive: false);
  static final _dateTime = RegExp(
    r'^(\d{1,2})\s+([a-z]{3,9})\s+(\d{4})(?:,|\s+at)\s+(\d{1,2}):(\d{2})\s*([ap])\.?\s*m$',
    caseSensitive: false,
  );
  static final _plain = RegExp(r'^₹\s*([\d,]+(?:\.\d{1,2})?)$');
  static final _credited = RegExp(
    r'^₹\s*[\d,.]+\s+(?:was credited|received|credited)',
    caseSensitive: false,
  );
  static final _to = RegExp(r'^to\s+([^:].*)$', caseSensitive: false);
  static final _from = RegExp(r'^from\s+([^:].*)$', caseSensitive: false);
  static final _account = RegExp(
    r'^(.+?)\s+ending with\s+([\d ]+)$',
    caseSensitive: false,
  );
  static final _referenceLabel = RegExp(
    r'^upi transaction id$',
    caseSensitive: false,
  );

  /// Only completed payments; null for anything else.
  static PaymentDetails? parse(String text) {
    final lines = _lines(text);
    if (!lines.any(_status.hasMatch)) return null;
    final when = lines
        .map(_dateTime.firstMatch)
        .whereType<RegExpMatch>()
        .firstOrNull;
    final amount = lines
        .map(_plain.firstMatch)
        .whereType<RegExpMatch>()
        .firstOrNull;
    final paise = amount == null ? null : _paise(amount.group(1)!);
    final month = when == null ? null : _month(when.group(2)!);
    if (when == null || paise == null || month == null) return null;
    var hour = int.parse(when.group(4)!) % 12;
    if (when.group(6)!.toLowerCase() == 'p') hour += 12;
    final credit =
        lines.any(_credited.hasMatch) ||
        (lines.any(_from.hasMatch) && !lines.any(_to.hasMatch));
    final account = lines
        .map(_account.firstMatch)
        .whereType<RegExpMatch>()
        .firstOrNull;
    final labelAt = lines.indexWhere(_referenceLabel.hasMatch);
    final reference = labelAt >= 0 && labelAt + 1 < lines.length
        ? lines[labelAt + 1].replaceAll(' ', '')
        : null;
    return PaymentDetails(
      amountPaise: paise,
      direction: credit ? 'credit' : 'debit',
      at: DateTime(
        int.parse(when.group(3)!),
        month,
        int.parse(when.group(1)!),
        hour,
        int.parse(when.group(5)!),
      ),
      payee: (credit ? lines.map(_from.firstMatch) : lines.map(_to.firstMatch))
          .whereType<RegExpMatch>()
          .firstOrNull
          ?.group(1),
      bank: account?.group(1),
      accountDigits: account?.group(2)?.replaceAll(' ', ''),
      reference: reference != null && RegExp(r'^\d{10,}$').hasMatch(reference)
          ? reference
          : null,
    );
  }
}
