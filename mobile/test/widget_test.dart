import 'package:exsy/core/theme/app_theme.dart';
import 'package:exsy/data/app_providers.dart';
import 'package:exsy/data/backup/backup_service.dart';
import 'package:exsy/data/local/app_database.dart';
import 'package:exsy/features/transactions/activity_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 9, 29, 12);

  LocalTransaction transaction({
    required String direction,
    required String source,
    String? merchant,
    int amountPaise = 8000,
    String? rawText,
  }) {
    return LocalTransaction(
      clientId: 'id',
      amountPaise: amountPaise,
      direction: direction,
      merchant: merchant,
      source: source,
      rawText: rawText,
      occurredAt: now,
      createdAt: now,
      synced: true,
    );
  }

  Future<void> pumpRow(
    WidgetTester tester,
    LocalTransaction t, {
    Map<String, String> aliases = const {},
    VoidCallback? onEdit,
  }) {
    return tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupStatusProvider.overrideWith((ref) => Stream.value(BackupStatus(lastBackupAt: now))),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ActivityRow(transaction: t, category: null, aliases: aliases, now: now, onEdit: onEdit ?? () {}),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('a capture with no payee asks for a merchant name', (tester) async {
    await pumpRow(tester, transaction(direction: 'debit', source: 'bank_sms'));

    expect(find.text('Unknown'), findsOneWidget);
    expect(find.textContaining('Update merchant'), findsOneWidget);
    expect(find.text('−₹80'), findsOneWidget);
  });

  testWidgets('a nickname replaces the payee, and money in is signed +', (tester) async {
    await pumpRow(
      tester,
      transaction(direction: 'credit', source: 'android_notification', merchant: 'Mr Dinesh', amountPaise: 25050),
      aliases: {'Mr Dinesh': 'Dinesh'},
    );

    expect(find.text('Dinesh'), findsOneWidget);
    expect(find.textContaining('Money in'), findsOneWidget);
    expect(find.text('+₹250.50'), findsOneWidget);
  });

  testWidgets('a row brought up from another screen opens already dropped down', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupStatusProvider.overrideWith((ref) => Stream.value(BackupStatus(lastBackupAt: now))),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ActivityRow(
                transaction: transaction(direction: 'debit', source: 'bank_sms'),
                category: null,
                aliases: const {},
                now: now,
                highlighted: true,
                onEdit: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Date & time'), findsOneWidget);
    expect(find.text('Add merchant name'), findsOneWidget);
  });

  testWidgets('tapping a row drops down its details, and again folds them away', (tester) async {
    var edits = 0;
    await pumpRow(
      tester,
      transaction(
        direction: 'debit',
        source: 'bank_sms',
        merchant: 'MYJIO',
        amountPaise: 18900,
        rawText: 'JD-SBIUPI-S\nDear UPI user A/C X4321 debited by 189.00 trf to MYJIO',
      ),
      onEdit: () => edits++,
    );
    expect(find.text('Original message'), findsNothing);

    await tester.tap(find.text('MYJIO'));
    await tester.pumpAndSettle();
    expect(find.text('Date & time'), findsOneWidget);
    expect(find.text('Bank SMS'), findsOneWidget);
    expect(find.text('Backed up'), findsOneWidget);
    expect(find.textContaining('debited by 189.00'), findsOneWidget);

    // Named but not yet in a category - the lime nudge, not the plain edit.
    await tester.tap(find.text('Add details'));
    expect(edits, 1);

    await tester.tap(find.text('MYJIO'));
    await tester.pumpAndSettle();
    expect(find.text('Date & time'), findsNothing);
  });
}
