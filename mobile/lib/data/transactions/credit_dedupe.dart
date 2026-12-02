import '../local/app_database.dart';

/// Decides whether an incoming credit is one already recorded under another
/// capture. One real payment can surface more than once: a bank SMS plus a
/// UPI app notification (for banks that do text on credits), or the same
/// app notification re-posted. Callers only compare against credits of the
/// same amount within [window] of each other.
class CreditDedupe {
  CreditDedupe._();

  static const window = Duration(minutes: 15);

  static const _autoCaptured = {'bank_sms', 'android_notification'};

  static bool isSameCredit({
    required LocalTransaction existing,
    required String candidateSource,
    String? payer,
  }) {
    if (!_autoCaptured.contains(existing.source)) return false;
    // A bank's name for the payer ("dinesh@okaxis") and an app's
    // ("Mr Dinesh") aren't comparable, so across the two sources amount and
    // time decide on their own.
    if (existing.source != candidateSource) return true;
    // Two bank SMS are the same payment only if their reference numbers say
    // so, which the row id already encodes - never guess from amount/time.
    if (candidateSource == 'bank_sms') return false;
    // Two notifications: a re-post, unless they name different people - two
    // friends each sending ₹100 for a split bill are two payments.
    final a = _normalize(existing.merchant);
    final b = _normalize(payer);
    return a == null || b == null || a.contains(b) || b.contains(a);
  }

  static String? _normalize(String? name) {
    if (name == null || name.trim().isEmpty) return null;
    return name
        .toLowerCase()
        .replaceAll(RegExp(r'^(?:mr|mrs|ms|dr)\.?\s+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
