import 'package:flutter_test/flutter_test.dart';

import 'package:exsy/data/statements/statement_parser.dart';

void main() {
  group('StatementParser.parseCsv', () {
    test('parses a net-banking style export with separate debit/credit columns', () {
      const csv = 'Date,Narration,Withdrawal Amt.,Deposit Amt.,Closing Balance\n'
          '01/09/2026,UPI-SWIGGY-1234,249.50,,10000.00\n'
          '03/09/2026,UPI-SALARY-CREDIT,,50000.00,60000.00\n';

      final rows = StatementParser.parseCsv(csv);

      expect(rows, hasLength(2));
      expect(rows[0].direction, 'debit');
      expect(rows[0].amountPaise, 24950);
      expect(rows[0].description, 'UPI-SWIGGY-1234');
      expect(rows[0].date, DateTime(2026, 9, 1, 12));

      expect(rows[1].direction, 'credit');
      expect(rows[1].amountPaise, 5000000);
    });

    test('parses a UPI-app style export with a single amount + type column', () {
      const csv = 'Date,Type,Amount,To/From\n'
          '2026-09-05,Sent,150.00,Swiggy\n'
          '2026-09-06,Received,500.00,Amit Kumar\n';

      final rows = StatementParser.parseCsv(csv);

      expect(rows, hasLength(2));
      expect(rows[0].direction, 'debit');
      expect(rows[0].amountPaise, 15000);
      expect(rows[0].description, 'Swiggy');
      expect(rows[1].direction, 'credit');
      expect(rows[1].amountPaise, 50000);
    });

    test('throws when no date column is present', () {
      const csv = 'Foo,Bar\n1,2\n';
      expect(() => StatementParser.parseCsv(csv), throwsA(isA<StatementParseException>()));
    });

    test('throws when no amount column is present', () {
      const csv = 'Date,Narration\n01/09/2026,Something\n';
      expect(() => StatementParser.parseCsv(csv), throwsA(isA<StatementParseException>()));
    });

    test('skips rows with unparseable dates or amounts', () {
      const csv = 'Date,Amount,Type\n'
          'not-a-date,150.00,Sent\n'
          '01/09/2026,not-a-number,Sent\n'
          '02/09/2026,75.00,Sent\n';

      final rows = StatementParser.parseCsv(csv);

      expect(rows, hasLength(1));
      expect(rows[0].amountPaise, 7500);
    });
  });
}
