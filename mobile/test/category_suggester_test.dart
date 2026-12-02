import 'package:exsy/data/categories/category_suggester.dart';
import 'package:exsy/data/local/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final categories = [
    for (final (i, name) in [
      'Food & Dining', 'Groceries', 'Transport', 'Shopping', 'Bills & Utilities', 'Entertainment', 'Health',
      'Transfers', 'Other',
    ].indexed)
      LocalCategory(id: 'c$i', name: name),
  ];
  String? guess(String payee) => CategorySuggester.suggest(payee, categories)?.name;

  test("payees from Shajith's GPay history", () {
    expect(guess('l csk SHAWARMA'), 'Food & Dining');
    expect(guess('I csk SHAWARMA'), 'Food & Dining');
    expect(guess('RAHMAN BAKERY'), 'Food & Dining');
    expect(guess('Udai Tea Stall'), 'Food & Dining');
    expect(guess('Bigsave Supermarket'), 'Groceries');
    expect(guess('MYJIO'), 'Bills & Utilities');
    expect(guess('Jio Prepaid'), 'Bills & Utilities');
    expect(guess('KING INTERNET'), 'Bills & Utilities');
    expect(guess('Pani poori'), 'Food & Dining');
    expect(guess('Vikram Bose'), isNull);
    expect(guess('SRM INSTITUTE OF SCIENCE AND TECHNOLOGY'), isNull);
  });

  test('whole words only', () {
    expect(guess('Chocolate Factory'), isNull); // not "ola"
    expect(guess('Steam games'), isNull); // not "tea"
    expect(guess('Ola Cabs'), 'Transport');
    expect(guess('Coffee Shop'), 'Food & Dining');
  });
}
