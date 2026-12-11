import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'database_connection.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    AppProfiles,
    CategoryBudgets,
    CustomCategories,
    Contacts,
    ContactMessages,
    Transactions,
    AuditLogs,
    AppPreferences,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? openAppDatabaseConnection());

  static const _uuid = Uuid();

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await _seedInitialData();
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await m.createTable(customCategories);
        await m.addColumn(transactions, transactions.splitGroupId);
      }
      if (from < 3) {
        await m.createTable(contacts);
        await m.createTable(contactMessages);
      }
    },
  );

  Future<void> _seedInitialData() async {
    final now = DateTime.now().toUtc();
    final monthStart = DateTime.utc(now.year, now.month, 1);

    await into(appProfiles).insert(
      AppProfilesCompanion.insert(
        id: _uuid.v4(),
        mode: ProfileMode.student.dbValue,
        displayName: 'Student Allowance',
        currencySymbol: const Value('₹'),
        cycleBudget: const Value(12000.0),
        cycleStartDate: monthStart,
        cycleDays: const Value(30),
        isActive: const Value(true),
        createdAt: now,
        updatedAt: now,
      ),
    );

    await into(appProfiles).insert(
      AppProfilesCompanion.insert(
        id: _uuid.v4(),
        mode: ProfileMode.family.dbValue,
        displayName: 'Family Household',
        currencySymbol: const Value('₹'),
        cycleBudget: const Value(65000.0),
        cycleStartDate: monthStart,
        cycleDays: const Value(30),
        isActive: const Value(false),
        createdAt: now,
        updatedAt: now,
      ),
    );

    final familyBudgets = [
      ('Groceries', 14000.0, 0xFF10B981, 'shopping_basket'),
      ('Rent', 22000.0, 0xFF6366F1, 'home'),
      ('Utilities', 4500.0, 0xFFF59E0B, 'bolt'),
      ('Savings', 12000.0, 0xFF0EA5E9, 'savings'),
      ('Transport', 4000.0, 0xFF8B5CF6, 'directions_car'),
      ('Healthcare', 3500.0, 0xFFEF4444, 'medical_services'),
      ('Dining', 3500.0, 0xFFEC4899, 'restaurant'),
      ('Other', 1500.0, 0xFF64748B, 'category'),
    ];

    for (final (category, limit, colorHex, iconName) in familyBudgets) {
      await into(categoryBudgets).insert(
        CategoryBudgetsCompanion.insert(
          id: _uuid.v4(),
          profileMode: ProfileMode.family.dbValue,
          category: category,
          monthlyLimit: limit,
          colorHex: colorHex,
          iconName: iconName,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    final studentBudgets = [
      ('Food & Canteen', 4500.0, 0xFFF97316, 'restaurant'),
      ('Transport', 1800.0, 0xFF8B5CF6, 'directions_bus'),
      ('Books & Study', 1500.0, 0xFF0EA5E9, 'menu_book'),
      ('Hangouts', 2200.0, 0xFFEC4899, 'celebration'),
      ('Subscriptions', 800.0, 0xFF6366F1, 'subscriptions'),
      ('Other', 1200.0, 0xFF64748B, 'category'),
    ];

    for (final (category, limit, colorHex, iconName) in studentBudgets) {
      await into(categoryBudgets).insert(
        CategoryBudgetsCompanion.insert(
          id: _uuid.v4(),
          profileMode: ProfileMode.student.dbValue,
          category: category,
          monthlyLimit: limit,
          colorHex: colorHex,
          iconName: iconName,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    await into(appPreferences).insert(
      AppPreferencesCompanion.insert(
        id: _uuid.v4(),
        prefKey: 'theme_mode',
        prefValue: 'system',
        updatedAt: now,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Profiles
  // ---------------------------------------------------------------------------

  Stream<List<AppProfile>> watchAllProfiles() {
    return (select(
      appProfiles,
    )..where((t) => t.isDeleted.equals(false))).watch();
  }

  Stream<AppProfile?> watchActiveProfile() {
    return (select(appProfiles)
          ..where((t) => t.isDeleted.equals(false) & t.isActive.equals(true))
          ..limit(1))
        .watchSingleOrNull();
  }

  Future<void> switchProfile(ProfileMode targetMode) async {
    final now = DateTime.now().toUtc();
    await transaction(() async {
      await (update(
        appProfiles,
      )..where((t) => t.isDeleted.equals(false))).write(
        AppProfilesCompanion(isActive: const Value(false), updatedAt: Value(now)),
      );
      await (update(appProfiles)..where(
            (t) => t.isDeleted.equals(false) & t.mode.equals(targetMode.dbValue),
          ))
          .write(
            AppProfilesCompanion(
              isActive: const Value(true),
              updatedAt: Value(now),
            ),
          );

      await recordAudit(
        entityType: 'profile',
        entityId: targetMode.dbValue,
        action: 'switch_profile',
        profileMode: targetMode.dbValue,
        summary: 'Switched active profile to ${targetMode.label}',
        metadata: {'mode': targetMode.dbValue},
      );
    });
  }

  Future<void> updateProfileSettings({
    required String profileId,
    required ProfileMode mode,
    double? cycleBudget,
    DateTime? cycleStartDate,
    int? cycleDays,
    String? currencySymbol,
    String? displayName,
  }) async {
    final now = DateTime.now().toUtc();
    await transaction(() async {
      await (update(appProfiles)..where((t) => t.id.equals(profileId))).write(
        AppProfilesCompanion(
          cycleBudget:
              cycleBudget != null ? Value(cycleBudget) : const Value.absent(),
          cycleStartDate: cycleStartDate != null
              ? Value(cycleStartDate.toUtc())
              : const Value.absent(),
          cycleDays: cycleDays != null ? Value(cycleDays) : const Value.absent(),
          currencySymbol: currencySymbol != null
              ? Value(currencySymbol)
              : const Value.absent(),
          displayName:
              displayName != null ? Value(displayName) : const Value.absent(),
          updatedAt: Value(now),
        ),
      );

      await recordAudit(
        entityType: 'profile',
        entityId: profileId,
        action: 'update',
        profileMode: mode.dbValue,
        summary: 'Updated ${mode.label} settings',
        metadata: {
          'cycleBudget': ?cycleBudget,
          'cycleDays': ?cycleDays,
          'currencySymbol': ?currencySymbol,
        },
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Category Budgets
  // ---------------------------------------------------------------------------

  Stream<List<CategoryBudget>> watchBudgetsForProfile(ProfileMode mode) {
    return (select(categoryBudgets)
          ..where(
            (t) =>
                t.isDeleted.equals(false) & t.profileMode.equals(mode.dbValue),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.category)]))
        .watch();
  }

  Future<void> updateCategoryBudgetLimit({
    required String budgetId,
    required String category,
    required ProfileMode mode,
    required double newLimit,
  }) async {
    final now = DateTime.now().toUtc();
    await transaction(() async {
      await (update(categoryBudgets)..where((t) => t.id.equals(budgetId))).write(
        CategoryBudgetsCompanion(
          monthlyLimit: Value(newLimit),
          updatedAt: Value(now),
        ),
      );
      await recordAudit(
        entityType: 'budget',
        entityId: budgetId,
        action: 'update',
        profileMode: mode.dbValue,
        summary: 'Updated $category monthly budget to $newLimit',
        metadata: {'category': category, 'monthlyLimit': newLimit},
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Custom Categories
  // ---------------------------------------------------------------------------

  Stream<List<CustomCategory>> watchCustomCategories(ProfileMode mode) {
    return (select(customCategories)
          ..where(
            (t) =>
                t.isDeleted.equals(false) & t.profileMode.equals(mode.dbValue),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  Future<String> createCustomCategory({
    required ProfileMode profileMode,
    required TransactionType transactionType,
    required String name,
    required int colorHex,
    required String iconName,
    double? monthlyLimit,
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final trimmedName = name.trim();

    await transaction(() async {
      await into(customCategories).insert(
        CustomCategoriesCompanion.insert(
          id: id,
          profileMode: profileMode.dbValue,
          transactionType: transactionType.dbValue,
          name: trimmedName,
          colorHex: colorHex,
          iconName: iconName,
          createdAt: now,
          updatedAt: now,
        ),
      );

      if (transactionType == TransactionType.expense &&
          monthlyLimit != null &&
          monthlyLimit > 0) {
        await into(categoryBudgets).insert(
          CategoryBudgetsCompanion.insert(
            id: _uuid.v4(),
            profileMode: profileMode.dbValue,
            category: trimmedName,
            monthlyLimit: monthlyLimit,
            colorHex: colorHex,
            iconName: iconName,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }

      await recordAudit(
        entityType: 'category',
        entityId: id,
        action: 'create',
        profileMode: profileMode.dbValue,
        summary: 'Created custom ${transactionType.label} category "$trimmedName"',
        metadata: {
          'name': trimmedName,
          'transactionType': transactionType.dbValue,
          'monthlyLimit': ?monthlyLimit,
        },
      );
    });

    return id;
  }

  Future<void> softDeleteCustomCategory(CustomCategory cat) async {
    final now = DateTime.now().toUtc();
    await transaction(() async {
      await (update(customCategories)..where((t) => t.id.equals(cat.id))).write(
        CustomCategoriesCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(now),
        ),
      );
      await recordAudit(
        entityType: 'category',
        entityId: cat.id,
        action: 'delete',
        profileMode: cat.profileMode,
        summary: 'Deleted custom category "${cat.name}"',
        metadata: {'name': cat.name},
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Transactions
  // ---------------------------------------------------------------------------

  Stream<List<Transaction>> watchTransactionsForProfile(ProfileMode mode) {
    return (select(transactions)
          ..where(
            (t) =>
                t.isDeleted.equals(false) & t.profileMode.equals(mode.dbValue),
          )
          ..orderBy([
            (t) => OrderingTerm.desc(t.transactionDate),
            (t) => OrderingTerm.desc(t.createdAt),
          ]))
        .watch();
  }

  Stream<List<Transaction>> watchAllActiveTransactions() {
    return (select(transactions)
          ..where((t) => t.isDeleted.equals(false))
          ..orderBy([
            (t) => OrderingTerm.desc(t.transactionDate),
            (t) => OrderingTerm.desc(t.createdAt),
          ]))
        .watch();
  }

  Future<String> createTransaction({
    required ProfileMode profileMode,
    required TransactionType type,
    required double amount,
    required String category,
    required PaymentMethod paymentMethod,
    required DateTime transactionDate,
    String notes = '',
    String? personName,
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final normalizedPerson = personName?.trim();
    final effectivePerson =
        (normalizedPerson != null && normalizedPerson.isNotEmpty)
            ? normalizedPerson
            : null;

    await transaction(() async {
      await into(transactions).insert(
        TransactionsCompanion.insert(
          id: id,
          profileMode: profileMode.dbValue,
          type: type.dbValue,
          amount: amount,
          category: category,
          paymentMethod: paymentMethod.dbValue,
          transactionDate: transactionDate.toUtc(),
          notes: Value(notes.trim()),
          personName: Value(effectivePerson),
          createdAt: now,
          updatedAt: now,
        ),
      );

      await recordAudit(
        entityType: 'transaction',
        entityId: id,
        action: 'create',
        profileMode: profileMode.dbValue,
        summary:
            'Added ${type.label} of ${amount.toStringAsFixed(2)} ($category • ${paymentMethod.label})'
            '${effectivePerson != null ? ' with $effectivePerson' : ''}',
        metadata: {
          'type': type.dbValue,
          'amount': amount,
          'category': category,
          'paymentMethod': paymentMethod.dbValue,
          'personName': ?effectivePerson,
        },
      );
    });

    return id;
  }

  /// Creates one IOU transaction per person in a multi-person split, linked
  /// by a shared [splitGroupId] so each person can settle independently.
  Future<String> createMultiPersonSplit({
    required ProfileMode profileMode,
    required TransactionType type,
    required List<({String personName, double amount})> shares,
    required String category,
    required PaymentMethod paymentMethod,
    required DateTime transactionDate,
    String notes = '',
  }) async {
    assert(type.isIou, 'Multi-person splits must be lent or borrowed');
    final now = DateTime.now().toUtc();
    final splitGroupId = _uuid.v4();
    final cleanShares = shares
        .map((s) => (personName: s.personName.trim(), amount: s.amount))
        .where((s) => s.personName.isNotEmpty && s.amount > 0)
        .toList();

    await transaction(() async {
      for (final share in cleanShares) {
        await into(transactions).insert(
          TransactionsCompanion.insert(
            id: _uuid.v4(),
            profileMode: profileMode.dbValue,
            type: type.dbValue,
            amount: share.amount,
            category: category,
            paymentMethod: paymentMethod.dbValue,
            transactionDate: transactionDate.toUtc(),
            notes: Value(notes.trim()),
            personName: Value(share.personName),
            splitGroupId: Value(splitGroupId),
            createdAt: now,
            updatedAt: now,
          ),
        );
      }

      final totalAmount = cleanShares.fold<double>(0, (s, e) => s + e.amount);
      final names = cleanShares.map((s) => s.personName).join(', ');
      await recordAudit(
        entityType: 'transaction',
        entityId: splitGroupId,
        action: 'create',
        profileMode: profileMode.dbValue,
        summary:
            'Added ${type.label} split of ${totalAmount.toStringAsFixed(2)} across ${cleanShares.length} people ($names)',
        metadata: {
          'type': type.dbValue,
          'totalAmount': totalAmount,
          'peopleCount': cleanShares.length,
          'people': cleanShares.map((s) => s.personName).toList(),
          'category': category,
          'paymentMethod': paymentMethod.dbValue,
        },
      );
    });

    return splitGroupId;
  }

  Future<void> updateTransaction({
    required String id,
    required ProfileMode profileMode,
    required TransactionType type,
    required double amount,
    required String category,
    required PaymentMethod paymentMethod,
    required DateTime transactionDate,
    String notes = '',
    String? personName,
  }) async {
    final now = DateTime.now().toUtc();
    final normalizedPerson = personName?.trim();
    final effectivePerson =
        (normalizedPerson != null && normalizedPerson.isNotEmpty)
            ? normalizedPerson
            : null;

    await transaction(() async {
      await (update(transactions)..where((t) => t.id.equals(id))).write(
        TransactionsCompanion(
          type: Value(type.dbValue),
          amount: Value(amount),
          category: Value(category),
          paymentMethod: Value(paymentMethod.dbValue),
          transactionDate: Value(transactionDate.toUtc()),
          notes: Value(notes.trim()),
          personName: Value(effectivePerson),
          updatedAt: Value(now),
        ),
      );

      await recordAudit(
        entityType: 'transaction',
        entityId: id,
        action: 'update',
        profileMode: profileMode.dbValue,
        summary:
            'Edited ${type.label} to ${amount.toStringAsFixed(2)} ($category • ${paymentMethod.label})',
        metadata: {
          'type': type.dbValue,
          'amount': amount,
          'category': category,
          'paymentMethod': paymentMethod.dbValue,
          'personName': ?effectivePerson,
        },
      );
    });
  }

  Future<void> softDeleteTransaction(Transaction tx) async {
    final now = DateTime.now().toUtc();
    await transaction(() async {
      await (update(transactions)..where((t) => t.id.equals(tx.id))).write(
        TransactionsCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(now),
        ),
      );

      await recordAudit(
        entityType: 'transaction',
        entityId: tx.id,
        action: 'delete',
        profileMode: tx.profileMode,
        summary:
            'Deleted ${TransactionType.fromDb(tx.type).label} of ${tx.amount.toStringAsFixed(2)} (${tx.category})',
        metadata: {
          'type': tx.type,
          'amount': tx.amount,
          'category': tx.category,
        },
      );
    });
  }

  /// Settles all unsettled IOUs for [personName] in [profileMode].
  /// Marks existing unsettled lent/borrowed records as settled and inserts
  /// a settlement transaction so wallet balances update without distorting
  /// personal expense/income charts.
  Future<void> settlePersonIous({
    required ProfileMode profileMode,
    required String personName,
    required double netBalance,
    required PaymentMethod paymentMethod,
  }) async {
    if (netBalance.abs() < 0.005) return;

    final now = DateTime.now().toUtc();
    final settlementId = _uuid.v4();
    final settlementType = netBalance > 0
        ? TransactionType.settlementIn
        : TransactionType.settlementOut;
    final settledAmount = netBalance.abs();

    await transaction(() async {
      final unsettledRows = await (select(transactions)..where(
            (t) =>
                t.isDeleted.equals(false) &
                t.profileMode.equals(profileMode.dbValue) &
                t.isSettled.equals(false) &
                t.personName.equals(personName) &
                t.type.isIn([
                  TransactionType.lent.dbValue,
                  TransactionType.borrowed.dbValue,
                ]),
          ))
          .get();

      for (final row in unsettledRows) {
        await (update(transactions)..where((t) => t.id.equals(row.id))).write(
          TransactionsCompanion(
            isSettled: const Value(true),
            settledAt: Value(now),
            settlementGroupId: Value(settlementId),
            updatedAt: Value(now),
          ),
        );
      }

      await into(transactions).insert(
        TransactionsCompanion.insert(
          id: settlementId,
          profileMode: profileMode.dbValue,
          type: settlementType.dbValue,
          amount: settledAmount,
          category: 'Settlement',
          paymentMethod: paymentMethod.dbValue,
          transactionDate: now,
          notes: Value(
            netBalance > 0
                ? 'Received settlement from $personName'
                : 'Paid settlement to $personName',
          ),
          personName: Value(personName),
          isSettled: const Value(true),
          settledAt: Value(now),
          settlementGroupId: Value(settlementId),
          createdAt: now,
          updatedAt: now,
        ),
      );

      await recordAudit(
        entityType: 'iou_settlement',
        entityId: settlementId,
        action: 'settle',
        profileMode: profileMode.dbValue,
        summary:
            'Settled ${settledAmount.toStringAsFixed(2)} with $personName via ${paymentMethod.label} (${unsettledRows.length} entries)',
        metadata: {
          'personName': personName,
          'netBalance': netBalance,
          'settlementType': settlementType.dbValue,
          'paymentMethod': paymentMethod.dbValue,
          'settledCount': unsettledRows.length,
        },
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Contacts & Chat Notes
  // ---------------------------------------------------------------------------

  Stream<List<Contact>> watchContacts() {
    return (select(contacts)
          ..where((t) => t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  Future<String> upsertContact({
    String? id,
    required String name,
    String phone = '',
    String email = '',
    String relationship = 'Friend',
    String notes = '',
  }) async {
    final now = DateTime.now().toUtc();
    final trimmedName = name.trim();
    final contactId = id ?? _uuid.v4();

    await transaction(() async {
      if (id == null) {
        await into(contacts).insert(
          ContactsCompanion.insert(
            id: contactId,
            name: trimmedName,
            phone: Value(phone.trim()),
            email: Value(email.trim()),
            relationship: Value(relationship.trim()),
            notes: Value(notes.trim()),
            createdAt: now,
            updatedAt: now,
          ),
        );
        await recordAudit(
          entityType: 'contact',
          entityId: contactId,
          action: 'create',
          profileMode: 'shared',
          summary: 'Added contact "$trimmedName"',
          metadata: {
            'name': trimmedName,
            if (phone.trim().isNotEmpty) 'phone': phone.trim(),
            'relationship': relationship.trim(),
          },
        );
      } else {
        await (update(contacts)..where((t) => t.id.equals(id))).write(
          ContactsCompanion(
            name: Value(trimmedName),
            phone: Value(phone.trim()),
            email: Value(email.trim()),
            relationship: Value(relationship.trim()),
            notes: Value(notes.trim()),
            updatedAt: Value(now),
          ),
        );
        await recordAudit(
          entityType: 'contact',
          entityId: id,
          action: 'update',
          profileMode: 'shared',
          summary: 'Updated contact "$trimmedName"',
          metadata: {'name': trimmedName},
        );
      }
    });

    return contactId;
  }

  Stream<List<ContactMessage>> watchContactMessages({
    required ProfileMode profileMode,
    required String personName,
  }) {
    return (select(contactMessages)
          ..where(
            (t) =>
                t.isDeleted.equals(false) &
                t.profileMode.equals(profileMode.dbValue) &
                t.personName.equals(personName),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .watch();
  }

  Future<String> addContactMessage({
    required ProfileMode profileMode,
    required String personName,
    required String message,
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final trimmed = message.trim();

    await transaction(() async {
      await into(contactMessages).insert(
        ContactMessagesCompanion.insert(
          id: id,
          profileMode: profileMode.dbValue,
          personName: personName.trim(),
          message: trimmed,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await recordAudit(
        entityType: 'contact_message',
        entityId: id,
        action: 'create',
        profileMode: profileMode.dbValue,
        summary: 'Added note for ${personName.trim()}',
        metadata: {'personName': personName.trim()},
      );
    });

    return id;
  }

  // ---------------------------------------------------------------------------
  // Audit Logs
  // ---------------------------------------------------------------------------

  Stream<List<AuditLog>> watchAuditLogs({int limit = 200}) {
    return (select(auditLogs)
          ..where((t) => t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
          ..limit(limit))
        .watch();
  }

  Future<void> recordAudit({
    required String entityType,
    required String entityId,
    required String action,
    required String profileMode,
    required String summary,
    Map<String, dynamic> metadata = const {},
  }) async {
    final now = DateTime.now().toUtc();
    await into(auditLogs).insert(
      AuditLogsCompanion.insert(
        id: _uuid.v4(),
        entityType: entityType,
        entityId: entityId,
        action: action,
        profileMode: profileMode,
        summary: summary,
        metadataJson: Value(jsonEncode(metadata)),
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Preferences
  // ---------------------------------------------------------------------------

  Stream<String?> watchPreference(String key) {
    return (select(appPreferences)
          ..where((t) => t.isDeleted.equals(false) & t.prefKey.equals(key))
          ..limit(1))
        .watchSingleOrNull()
        .map((row) => row?.prefValue);
  }

  Future<void> setPreference(String key, String value) async {
    final now = DateTime.now().toUtc();
    final existing = await (select(
      appPreferences,
    )..where((t) => t.prefKey.equals(key))).getSingleOrNull();

    if (existing == null) {
      await into(appPreferences).insert(
        AppPreferencesCompanion.insert(
          id: _uuid.v4(),
          prefKey: key,
          prefValue: value,
          updatedAt: now,
        ),
      );
    } else {
      await (update(
        appPreferences,
      )..where((t) => t.id.equals(existing.id))).write(
        AppPreferencesCompanion(
          prefValue: Value(value),
          isDeleted: const Value(false),
          updatedAt: Value(now),
        ),
      );
    }
  }
}
