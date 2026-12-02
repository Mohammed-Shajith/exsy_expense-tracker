import '../../data/local/app_database.dart';

/// "SBI •••• 0469": an account as exsy names it everywhere.
String accountLabel(String bank, String digits) => '$bank •••• $digits';

extension BankAccountLabel on BankAccount {
  String get label => accountLabel(bank, digits);
}
