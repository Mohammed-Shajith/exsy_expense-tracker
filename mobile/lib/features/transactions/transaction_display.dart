import 'package:intl/intl.dart';

import '../../data/local/app_database.dart';

final _wholeRupees = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);
final _exactRupees = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);
final _dayMonth = DateFormat('d MMM');
final _dayMonthYear = DateFormat('d MMM yyyy');

/// "₹3,900" - totals are shown in whole rupees, like the design.
String formatRupees(int paise) => _wholeRupees.format(paise / 100);

/// "₹189" or "₹189.50" - a single payment, exact but without a bare ".00".
String formatAmount(int paise) => paise % 100 == 0
    ? _wholeRupees.format(paise ~/ 100)
    : _exactRupees.format(paise / 100);

/// "−₹80" for money out, "+₹250" for money in.
String signedAmount(LocalTransaction t) =>
    '${isDebit(t) ? '−' : '+'}${formatAmount(t.amountPaise)}';

bool isDebit(LocalTransaction t) => t.direction == 'debit';

/// "Today", "Yesterday", "26 Sep" - or with the year once it isn't this one.
String relativeDay(DateTime at, DateTime now) {
  final day = DateTime(at.year, at.month, at.day);
  final today = DateTime(now.year, now.month, now.day);
  final daysAgo = today.difference(day).inDays;
  if (daysAgo == 0) return 'Today';
  if (daysAgo == 1) return 'Yesterday';
  return at.year == now.year ? _dayMonth.format(at) : _dayMonthYear.format(at);
}

const autoCapturedSources = {'bank_sms', 'android_notification'};

bool isAutoCaptured(LocalTransaction t) =>
    autoCapturedSources.contains(t.source);

/// Captured automatically but with no payee in the message - the row gets
/// a red dot asking the user to name it.
bool needsMerchant(LocalTransaction t) =>
    isAutoCaptured(t) && (t.merchant?.trim().isEmpty ?? true);

String? nicknameFor(LocalTransaction t, Map<String, String> aliases) {
  final merchant = t.merchant;
  return (merchant == null || merchant.isEmpty) ? null : aliases[merchant];
}

/// The nickname the user gave this payee, else the payee as captured.
String displayName(LocalTransaction t, Map<String, String> aliases) {
  final merchant = t.merchant?.trim();
  return nicknameFor(t, aliases) ??
      ((merchant == null || merchant.isEmpty) ? 'Unknown' : merchant);
}

/// Words that name a business rather than a person ("Corner store",
/// "SHARMA AQUA INDUSTRY", "SVS PG SERVICES").
final _businessWords = RegExp(
  r'(?<![a-z])(?:store|stores|mart|supermarket|super market|shop|shoppe|industry|industries|services|service|'
  r'corporation|corp|company|co|ltd|limited|pvt|private|llp|enterprises?|traders?|trading|agency|agencies|'
  r'hotel|restaurant|cafe|bakery|bakers|sweets|snacks|stall|mess|canteen|foods?|kitchen|juice|tea|coffee|chai|'
  r'shawarma|biryani|pizza|burger|chaat|momos|dosa|idli|parotta|tiffin|dhaba|bhavan|cakes|icecream|'
  r'medicals?|pharmacy|pharma|hospital|clinic|labs?|institute|college|university|school|academy|ist|'
  r'salon|saloon|makeovers?|beauty|textiles?|garments|tailors?|fuels?|petroleum|petrol|motors|'
  r'electricals?|electronics|mobiles?|internet|broadband|cloud|google|jio|myjio|airtel|vodafone|amazon|'
  r'flipkart|swiggy|zomato|uber|ola|rapido|irctc|metro|transport|travels|tours|insurance|recharge|'
  r'prepaid|hostel|pg|gym|fitness|studio|technologies|tech|solutions|systems|bazaar|depot|centre|center|'
  r'provisions|kirana|general|chicken|mutton|fish|vegetables|fruits|bank|finance|payments?|wallet)(?![a-z])',
  caseSensitive: false,
);

/// "Mr", "Mrs", "Ms", "Dr", "Shri", "Smt" before a name, or an initial
/// after it ("Vikram S", "Imran T"), mark a person.
final _personMarks = RegExp(
  r'^(?:mr|mrs|ms|miss|dr|shri|smt|kumari)\.?\s|\s[a-z]\.?$',
  caseSensitive: false,
);

/// Whether [name] reads as a business - a shop, a company, a service -
/// rather than a person. A guess from the words in it; digits ("SRM IST
/// 5") count as a business, an initial or a title as a person.
bool looksLikeBusiness(String? name) {
  final text = name?.trim() ?? '';
  if (text.isEmpty) return false;
  if (_businessWords.hasMatch(text)) return true;
  if (_personMarks.hasMatch(text)) return false;
  return RegExp(r'\d').hasMatch(text);
}

/// What the other side of [t] is called on its record: "Merchant" for a
/// business, "Receiver" for a person paid, "Payer" for a person who paid.
String partyLabel(LocalTransaction t) {
  if (looksLikeBusiness(t.merchant)) return 'Merchant';
  return isDebit(t) ? 'Receiver' : 'Payer';
}

/// Whether the payee's name can be changed: only when exsy captured none,
/// or the user typed it in. A captured name stays as recorded; a note says
/// what the payment was for.
bool canEditName(LocalTransaction t) =>
    needsMerchant(t) || t.source == 'manual';

String sourceLabel(String source) {
  switch (source) {
    case 'bank_sms':
      return 'Bank SMS';
    case 'android_notification':
      return 'UPI app notification';
    case 'statement_import':
      return 'Statement import';
    case 'upi_screen':
      return 'Read from GPay';
    default:
      return 'Added manually';
  }
}

const _appNames = {
  'com.google.android.apps.nbu.paisa.user': 'GPay',
  'com.phonepe.app': 'PhonePe',
  'net.one97.paytm': 'Paytm',
  'in.org.npci.upiapp': 'BHIM',
  'com.naviapp': 'Navi',
  'com.dreamplug.androidapp': 'CRED',
  'in.amazon.mShop.android.shopping': 'Amazon Pay',
  'com.mobikwik_new': 'MobiKwik',
  'com.freecharge.android': 'Freecharge',
  'money.super.payments': 'super.money',
  'com.nextbillion.groww': 'Groww',
  'com.myairtelapp': 'Airtel',
  'money.jupiter': 'Jupiter',
  'com.epifi.paisa': 'Fi',
  'com.sbi.upi': 'BHIM SBI Pay',
  'com.sbi.lotusintouch': 'YONO',
  'com.whatsapp': 'WhatsApp',
};

/// Where a payment came from, in a word or two: the UPI app's name
/// ("GPay"), "SMS", "Added by hand".
String sourceShortName(LocalTransaction t) {
  final app = _appNames[t.appPackage];
  if (app != null) return app;
  return switch (t.source) {
    'bank_sms' => 'SMS',
    'manual' => 'Added by hand',
    'statement_import' => 'Statement',
    'upi_screen' => 'GPay',
    _ => 'UPI app',
  };
}
