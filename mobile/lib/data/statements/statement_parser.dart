import 'package:csv/csv.dart';

class ParsedStatementRow {
  ParsedStatementRow({
    required this.date,
    required this.amountPaise,
    required this.direction,
    this.description,
  });

  final DateTime date;
  final int amountPaise;
  final String direction; // 'debit' or 'credit'
  final String? description;
}

class StatementParseException implements Exception {
  StatementParseException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Best-effort CSV parser for bank/UPI statement exports.
///
/// Every bank and UPI app uses its own column layout, and there's no
/// standard to target, so this detects columns by header keywords instead
/// of assuming a fixed format. It covers the two common shapes: separate
/// debit/credit columns (typical net-banking exports) and a single amount
/// column with a type/sign indicator (typical UPI app exports). Dates are
/// assumed DD/MM/YYYY or YYYY-MM-DD, matching Indian bank conventions.
class StatementParser {
  StatementParser._();

  static final _csv = Csv();

  static List<ParsedStatementRow> parseCsv(String content) {
    final rows = _csv.decode(content);
    if (rows.length < 2) {
      throw StatementParseException('No data rows found in this file.');
    }

    final header = rows.first
        .map((h) => h.toString().trim().toLowerCase())
        .toList();
    final dateIndex = _findColumn(header, ['date']);
    final descriptionIndex = _findColumn(header, [
      'narration',
      'description',
      'particulars',
      'remarks',
      'details',
      'payee',
      'to / from',
      'to/from',
    ]);
    final debitIndex = _findColumn(header, ['withdrawal', 'debit']);
    final creditIndex = _findColumn(header, ['deposit', 'credit']);
    final amountIndex = _findColumn(header, ['amount']);
    final typeIndex = _findColumn(header, [
      'type',
      'transaction type',
      'dr/cr',
    ]);

    if (dateIndex == null) {
      throw StatementParseException(
        "Couldn't find a date column in this file.",
      );
    }
    if (amountIndex == null && debitIndex == null && creditIndex == null) {
      throw StatementParseException(
        "Couldn't find an amount column in this file.",
      );
    }

    final results = <ParsedStatementRow>[];
    for (final row in rows.skip(1)) {
      if (row.length <= dateIndex) continue;
      final date = _parseDate(row[dateIndex].toString());
      if (date == null) continue;

      int? amountPaise;
      String? direction;

      if (debitIndex != null || creditIndex != null) {
        final debit = (debitIndex != null && debitIndex < row.length)
            ? _parseAmount(row[debitIndex].toString())
            : null;
        final credit = (creditIndex != null && creditIndex < row.length)
            ? _parseAmount(row[creditIndex].toString())
            : null;
        if (debit != null && debit > 0) {
          amountPaise = debit;
          direction = 'debit';
        } else if (credit != null && credit > 0) {
          amountPaise = credit;
          direction = 'credit';
        }
      } else if (amountIndex != null && amountIndex < row.length) {
        final raw = row[amountIndex].toString();
        final parsed = _parseAmount(raw);
        if (parsed != null && parsed > 0) {
          amountPaise = parsed;
          final typeText = (typeIndex != null && typeIndex < row.length)
              ? row[typeIndex].toString().toLowerCase()
              : '';
          final isCredit =
              raw.trim().startsWith('+') ||
              typeText.contains('credit') ||
              typeText.contains('received') ||
              typeText == 'cr';
          direction = isCredit ? 'credit' : 'debit';
        }
      }

      if (amountPaise == null || direction == null) continue;

      results.add(
        ParsedStatementRow(
          date: date,
          amountPaise: amountPaise,
          direction: direction,
          description:
              (descriptionIndex != null && descriptionIndex < row.length)
              ? row[descriptionIndex].toString().trim()
              : null,
        ),
      );
    }

    if (results.isEmpty) {
      throw StatementParseException(
        'No valid transaction rows could be read from this file.',
      );
    }
    return results;
  }

  static int? _findColumn(List<String> header, List<String> keywords) {
    for (var i = 0; i < header.length; i++) {
      for (final keyword in keywords) {
        if (header[i].contains(keyword)) return i;
      }
    }
    return null;
  }

  static int? _parseAmount(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^\d.]'), '');
    if (cleaned.isEmpty) return null;
    final value = double.tryParse(cleaned);
    if (value == null) return null;
    return (value * 100).round();
  }

  static final _dmyPattern = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$');
  static final _ymdPattern = RegExp(r'^(\d{4})[/-](\d{1,2})[/-](\d{1,2})$');

  static DateTime? _parseDate(String raw) {
    final trimmed = raw.trim();

    final dmy = _dmyPattern.firstMatch(trimmed);
    if (dmy != null) {
      final day = int.parse(dmy.group(1)!);
      final month = int.parse(dmy.group(2)!);
      final year = int.parse(dmy.group(3)!);
      if (month > 12) return null;
      // Noon local time avoids the date shifting a day when stored as UTC.
      return DateTime(year, month, day, 12);
    }

    final ymd = _ymdPattern.firstMatch(trimmed);
    if (ymd != null) {
      final year = int.parse(ymd.group(1)!);
      final month = int.parse(ymd.group(2)!);
      final day = int.parse(ymd.group(3)!);
      return DateTime(year, month, day, 12);
    }

    return null;
  }
}
