import 'package:drift/drift.dart' show Value;
import 'package:uuid/uuid.dart';

import '../local/app_database.dart';

/// What became of a captured message.
enum CaptureOutcome {
  /// Recorded as a new transaction.
  saved,

  /// Already recorded - the same alert from another source, or seen before.
  duplicate,

  /// Not a debit or credit (an OTP, a mandate, a reward...).
  notPayment,

  /// A bank alert that names none of the user's accounts.
  noAccount,

  /// Supposedly a bank alert, but not from a bank sender ID.
  notBankSender,

  /// From an account exsy hasn't seen; the user is asked about it.
  newAccount,

  /// From an account the user chose not to track.
  untracked,

  /// A payment seen starting (a UPI app's PIN screen); not yet confirmed.
  paymentStarted,

  /// A started payment confirmed - by the app's chat, or the bank's alert.
  paymentConfirmed,

  /// A started payment the app showed as failed.
  paymentFailed,

  /// The app's success screen showed right after a payment's PIN screen.
  successSeen,

  /// Another screen showed after a payment's PIN screen: the user went
  /// back, unless the success screen follows.
  pinLeft,

  /// An existing record got its exact time or UPI reference from the app.
  enriched,

  /// Something went wrong; tried again next time.
  error,
}

/// Writes the capture log (see [CaptureLogs]) and keeps it to three months.
class CaptureJournal {
  CaptureJournal({required this.db});

  final AppDatabase db;

  static const _uuid = Uuid();
  static const _keep = Duration(days: 90);
  static const _maxBody = 800;

  /// A stable id for an SMS read from the inbox, so reading it again
  /// updates its entry instead of adding one.
  static String inboxId({
    required String sender,
    required String body,
    required DateTime at,
  }) =>
      'inbox:${_uuid.v5(Namespace.url.value, '$sender|${at.millisecondsSinceEpoch}|$body')}';

  /// Returns how many times this item has now been tried.
  Future<int> record({
    required String id,
    required String source,
    String? packageName,
    required String sender,
    required String body,
    required DateTime at,
    required String outcome,
    String? detail,
  }) {
    return db.recordCapture(
      CaptureLogsCompanion.insert(
        id: id,
        source: source,
        packageName: Value(packageName),
        sender: sender,
        body: body.length > _maxBody ? body.substring(0, _maxBody) : body,
        at: at,
        outcome: outcome,
        detail: Value(detail),
        loggedAt: DateTime.now(),
      ),
    );
  }

  Future<void> prune() => db.pruneCaptureLog(DateTime.now().subtract(_keep));
}
