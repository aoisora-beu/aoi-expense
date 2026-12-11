import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aoi_expense/core/database/app_database.dart';
import 'package:aoi_expense/core/database/database_provider.dart';
import 'package:aoi_expense/core/database/tables.dart';
import 'package:aoi_expense/core/theme/app_theme.dart';
import 'package:aoi_expense/core/utils/amount_calculator.dart';
import 'package:aoi_expense/core/utils/csv_exporter.dart';
import 'package:aoi_expense/features/insights/insights_providers.dart';
import 'package:aoi_expense/features/profile/profile_providers.dart';
import 'package:aoi_expense/features/security/app_lock_service.dart';
import 'package:aoi_expense/features/splits/share_split_helper.dart';
import 'package:aoi_expense/features/splits/splits_providers.dart';
import 'package:aoi_expense/features/sync/cloud_sync_service.dart';
import 'package:aoi_expense/features/sync/tamper_proof_backup.dart';
import 'package:aoi_expense/features/transactions/transaction_providers.dart';
import 'package:aoi_expense/main.dart';

void main() {
  group('AppDatabase & Financial Logic', () {
    late AppDatabase db;
    late ProviderContainer container;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    test('seeds student & family profiles and switches cleanly', () async {
      final profiles = await db.watchAllProfiles().first;
      expect(profiles.length, 2);
      final activeInitial = await db.watchActiveProfile().first;
      expect(activeInitial?.mode, ProfileMode.student.dbValue);

      await db.switchProfile(ProfileMode.family);
      final activeAfter = await db.watchActiveProfile().first;
      expect(activeAfter?.mode, ProfileMode.family.dbValue);

      final logs = await db.watchAuditLogs().first;
      expect(logs.any((l) => l.action == 'switch_profile'), isTrue);
    });

    test(
      'IOU settle-up updates wallet balance without distorting personal expenses',
      () async {
        final sub = container.listen(profileTransactionsProvider, (_, _) {});
        addTearDown(sub.close);

        final now = DateTime.now();

        // 1. Income 1000 via UPI
        await db.createTransaction(
          profileMode: ProfileMode.student,
          type: TransactionType.income,
          amount: 1000,
          category: 'Allowance',
          paymentMethod: PaymentMethod.upi,
          transactionDate: now,
        );

        // 2. Personal expense 200 via UPI
        await db.createTransaction(
          profileMode: ProfileMode.student,
          type: TransactionType.expense,
          amount: 200,
          category: 'Food & Canteen',
          paymentMethod: PaymentMethod.upi,
          transactionDate: now,
        );

        // 3. Lent 300 to Rohan via UPI
        await db.createTransaction(
          profileMode: ProfileMode.student,
          type: TransactionType.lent,
          amount: 300,
          category: 'Split Hangout',
          paymentMethod: PaymentMethod.upi,
          transactionDate: now,
          personName: 'Rohan',
        );

        await Future<void>.delayed(const Duration(milliseconds: 50));

        final walletBefore = container.read(walletSummaryProvider);
        expect(walletBefore.upiBalance, 500);
        expect(walletBefore.totalBalance, 500);

        final insightsBefore = container.read(personalInsightsProvider);
        expect(insightsBefore.totalPersonalExpense, 200);
        expect(insightsBefore.excludedLentTotal, 300);

        final splitsBefore = container.read(personIouSummariesProvider);
        expect(splitsBefore.length, 1);
        expect(splitsBefore.first.personName, 'Rohan');
        expect(splitsBefore.first.netBalance, 300);

        // 4. Settle up with Rohan via Cash
        await db.settlePersonIous(
          profileMode: ProfileMode.student,
          personName: 'Rohan',
          netBalance: 300,
          paymentMethod: PaymentMethod.cash,
        );

        await Future<void>.delayed(const Duration(milliseconds: 50));

        final walletAfter = container.read(walletSummaryProvider);
        expect(walletAfter.upiBalance, 500);
        expect(walletAfter.cashBalance, 300);
        expect(walletAfter.totalBalance, 800);

        final insightsAfter = container.read(personalInsightsProvider);
        expect(insightsAfter.totalPersonalExpense, 200);
        expect(insightsAfter.totalPersonalIncome, 1000);
        expect(insightsAfter.excludedLentTotal, 0);

        final splitsAfter = container.read(personIouSummariesProvider);
        expect(splitsAfter, isEmpty);
      },
    );

    test('soft delete hides transaction and records audit log', () async {
      final id = await db.createTransaction(
        profileMode: ProfileMode.student,
        type: TransactionType.expense,
        amount: 150,
        category: 'Transport',
        paymentMethod: PaymentMethod.cash,
        transactionDate: DateTime.now(),
        notes: 'Bus pass',
      );

      var txs = await db.watchTransactionsForProfile(ProfileMode.student).first;
      expect(txs.length, 1);
      expect(txs.first.id, id);

      await db.softDeleteTransaction(txs.first);
      txs = await db.watchTransactionsForProfile(ProfileMode.student).first;
      expect(txs, isEmpty);

      final logs = await db.watchAuditLogs().first;
      expect(logs.any((l) => l.action == 'delete' && l.entityId == id), isTrue);
    });

    test('CSV exporter escapes commas and quotes properly', () async {
      await db.createTransaction(
        profileMode: ProfileMode.family,
        type: TransactionType.expense,
        amount: 420.50,
        category: 'Groceries',
        paymentMethod: PaymentMethod.card,
        transactionDate: DateTime.utc(2026, 12, 10),
        notes: 'Milk, eggs, "organic" bread',
      );

      final txs = await db.watchTransactionsForProfile(ProfileMode.family).first;
      final csv = CsvExporter.buildTransactionsCsv(txs);
      expect(csv, contains('"Milk, eggs, ""organic"" bread"'));
      expect(csv, contains('420.50'));
    });

    test('multi-person split creates independent per-person IOUs', () async {
      final sub = container.listen(profileTransactionsProvider, (_, _) {});
      addTearDown(sub.close);

      await db.createMultiPersonSplit(
        profileMode: ProfileMode.student,
        type: TransactionType.lent,
        shares: const [
          (personName: 'Rohan', amount: 300),
          (personName: 'Priya', amount: 300),
          (personName: 'Amit', amount: 300),
        ],
        category: 'Split Hangout',
        paymentMethod: PaymentMethod.upi,
        transactionDate: DateTime.now(),
        notes: 'Group dinner',
      );

      await Future<void>.delayed(const Duration(milliseconds: 50));

      final splits = container.read(personIouSummariesProvider);
      expect(splits.length, 3);
      expect(container.read(walletSummaryProvider).upiBalance, -900);

      // Settle only Rohan
      await db.settlePersonIous(
        profileMode: ProfileMode.student,
        personName: 'Rohan',
        netBalance: 300,
        paymentMethod: PaymentMethod.upi,
      );

      await Future<void>.delayed(const Duration(milliseconds: 50));

      final remainingSplits = container.read(personIouSummariesProvider);
      expect(remainingSplits.length, 2);
      expect(remainingSplits.any((s) => s.personName == 'Rohan'), isFalse);
      expect(container.read(walletSummaryProvider).upiBalance, -600);
    });

    test('custom category creation adds category, optional budget, and audit', () async {
      await db.createCustomCategory(
        profileMode: ProfileMode.family,
        transactionType: TransactionType.expense,
        name: 'Pets',
        colorHex: 0xFF14B8A6,
        iconName: 'pets',
        monthlyLimit: 2500,
      );

      final customCats = await db.watchCustomCategories(ProfileMode.family).first;
      expect(customCats.any((c) => c.name == 'Pets'), isTrue);

      final budgets = await db.watchBudgetsForProfile(ProfileMode.family).first;
      expect(
        budgets.any((b) => b.category == 'Pets' && b.monthlyLimit == 2500),
        isTrue,
      );

      final logs = await db.watchAuditLogs().first;
      expect(
        logs.any((l) => l.entityType == 'category' && l.action == 'create'),
        isTrue,
      );
    });

    test('contacts form upsert and chat note messages persist cleanly', () async {
      final contactId = await db.upsertContact(
        name: 'Aarav',
        phone: '+91 99999 00000',
        email: 'aarav@example.com',
        relationship: 'Roommate',
        notes: 'aarav@upi',
      );
      expect(contactId, isNotEmpty);

      final contacts = await db.watchContacts().first;
      expect(contacts.length, 1);
      expect(contacts.first.phone, '+91 99999 00000');
      expect(contacts.first.relationship, 'Roommate');

      await db.addContactMessage(
        profileMode: ProfileMode.student,
        personName: 'Aarav',
        message: 'Paid half for WiFi bill',
      );

      final messages = await db
          .watchContactMessages(
            profileMode: ProfileMode.student,
            personName: 'Aarav',
          )
          .first;
      expect(messages.length, 1);
      expect(messages.first.message, 'Paid half for WiFi bill');
    });

    test('app lock enables, locks, rejects wrong PIN, and unlocks with right PIN', () async {
      final sub = container.listen(appLockEnabledProvider, (_, _) {});
      final lockSub = container.listen(appLockStateProvider, (_, _) {});
      addTearDown(sub.close);
      addTearDown(lockSub.close);

      final controller = container.read(appLockStateProvider.notifier);
      await controller.enableWithPin('2580');
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(container.read(appLockEnabledProvider).asData?.value, isTrue);

      controller.lockNow();
      expect(container.read(appLockStateProvider), isTrue);

      expect(await controller.unlockWithPin('1111'), isFalse);
      expect(container.read(appLockStateProvider), isTrue);

      expect(await controller.unlockWithPin('2580'), isTrue);
      expect(container.read(appLockStateProvider), isFalse);

      await controller.disableLock();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(container.read(appLockEnabledProvider).asData?.value, isFalse);
    });

    test('AmountCalculator evaluates arithmetic expressions accurately', () {
      expect(AmountCalculator.evaluate('120+45*2'), 210);
      expect(AmountCalculator.evaluate('500÷4'), 125);
      expect(AmountCalculator.evaluate('100×2.5-50'), 200);
      expect(AmountCalculator.evaluate('10/0'), isNull);
      expect(AmountCalculator.evaluate('12+'), isNull);
    });

    test('theme palette preference persists and maps cleanly', () async {
      final sub = container.listen(themePaletteProvider, (_, _) {});
      addTearDown(sub.close);

      await db.setPreference('theme_palette', AppThemePalette.emerald.name);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(
        container.read(themePaletteProvider).asData?.value,
        AppThemePalette.emerald,
      );
    });

    test('cloud sync payload builds and merges via LWW UTC timestamps', () async {
      await db.createTransaction(
        profileMode: ProfileMode.student,
        type: TransactionType.expense,
        amount: 100,
        category: 'Other',
        paymentMethod: PaymentMethod.upi,
        transactionDate: DateTime.utc(2026, 12, 10),
        notes: 'Original',
      );

      final sync = container.read(cloudSyncProvider.notifier);
      final payload = await sync.buildSyncPayload();
      final txs = (payload['transactions'] as List).cast<Map<String, dynamic>>();
      expect(txs.length, 1);

      // Simulate newer remote edit
      final editedTx = Map<String, dynamic>.from(txs.first);
      editedTx['notes'] = 'Updated from second device';
      editedTx['updatedAt'] = DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 5))
          .toIso8601String();

      final merged = await sync.mergeSyncPayload({'transactions': [editedTx]});
      expect(merged, 1);

      final localTxs = await db.watchTransactionsForProfile(ProfileMode.student).first;
      expect(localTxs.first.notes, 'Updated from second device');
    });

    test('buildPersonShareText formats split summary cleanly', () async {
      await db.createTransaction(
        profileMode: ProfileMode.student,
        type: TransactionType.lent,
        amount: 250,
        category: 'Food Split',
        paymentMethod: PaymentMethod.upi,
        transactionDate: DateTime(2026, 12, 10),
        personName: 'Rohan',
        notes: 'Pizza',
      );
      final txs = await db.watchTransactionsForProfile(ProfileMode.student).first;
      final text = buildPersonShareText(
        personName: 'Rohan',
        netUnsettledBalance: 250,
        entries: txs,
        currencySymbol: '₹',
      );
      expect(text, contains('Split Summary with Rohan'));
      expect(text, contains('Owes me: ₹250'));
      expect(text, contains('Pizza'));
    });

    test('TamperProofBackup verifies valid backups and rejects tampered ones', () async {
      final sync = container.read(cloudSyncProvider.notifier);
      await db.createTransaction(
        profileMode: ProfileMode.student,
        type: TransactionType.expense,
        amount: 500,
        category: 'Other',
        paymentMethod: PaymentMethod.cash,
        transactionDate: DateTime.utc(2026, 12, 10),
        notes: 'Original amount',
      );

      final payload = await sync.buildSyncPayload();
      final signed = TamperProofBackup.createSignedEnvelope(
        payload,
        passphrase: 'secret123',
      );

      // Valid passphrase succeeds
      final extracted = TamperProofBackup.verifyAndExtract(
        signed,
        passphrase: 'secret123',
      );
      expect((extracted['transactions'] as List).length, 1);

      // Wrong passphrase fails
      expect(
        () => TamperProofBackup.verifyAndExtract(
          signed,
          passphrase: 'wrong',
        ),
        throwsA(isA<TamperDetectionException>()),
      );

      // Tampering with payload amount fails
      final tampered = signed.replaceAll('500.0', '9999.0');
      expect(
        () => TamperProofBackup.verifyAndExtract(
          tampered,
          passphrase: 'secret123',
        ),
        throwsA(isA<TamperDetectionException>()),
      );
    });
  });

  testWidgets('AoiExpenseApp renders dashboard smoke test', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const AoiExpenseApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Aoi Expense'), findsOneWidget);
    expect(find.text('Total Wallet Balance'), findsOneWidget);
    expect(find.text('Daily Safe-to-Spend'), findsOneWidget);
    expect(find.text('Spending Pulse'), findsOneWidget);
    expect(find.text('Pending Splits'), findsOneWidget);
    expect(find.text('Recent Activity'), findsNothing);

    // Unmount widget tree and flush Drift's zero-duration stream cleanup timer.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await db.close();
  });
}
