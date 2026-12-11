import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/database_provider.dart';
import '../../core/database/tables.dart';
import '../profile/profile_providers.dart';
import '../transactions/transaction_providers.dart';

class PersonIouSummary {
  const PersonIouSummary({
    required this.personName,
    required this.lentTotal,
    required this.borrowedTotal,
    required this.netBalance,
    required this.entries,
  });

  final String personName;
  final double lentTotal;
  final double borrowedTotal;

  /// Positive means they owe you; negative means you owe them.
  final double netBalance;
  final List<Transaction> entries;

  bool get owesYou => netBalance > 0;
  bool get youOwe => netBalance < 0;
}

class SplitContactOverview {
  const SplitContactOverview({
    required this.name,
    this.savedContact,
    required this.netUnsettledBalance,
    required this.allEntries,
  });

  final String name;
  final Contact? savedContact;
  final double netUnsettledBalance;
  final List<Transaction> allEntries;
}

final savedContactsProvider = StreamProvider<List<Contact>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchContacts();
});

final contactMessagesProvider =
    StreamProvider.family<List<ContactMessage>, String>((ref, personName) {
      final db = ref.watch(appDatabaseProvider);
      final mode = ref.watch(activeProfileModeProvider);
      return db.watchContactMessages(profileMode: mode, personName: personName);
    });

final personIouSummariesProvider = Provider<List<PersonIouSummary>>((ref) {
  final txs = ref.watch(profileTransactionsProvider).asData?.value ?? const [];

  final grouped = <String, List<Transaction>>{};
  for (final tx in txs) {
    final type = TransactionType.fromDb(tx.type);
    if (!type.isIou || tx.isSettled) continue;
    final rawName = (tx.personName ?? '').trim();
    if (rawName.isEmpty) continue;
    grouped.putIfAbsent(rawName, () => []).add(tx);
  }

  final summaries = <PersonIouSummary>[];
  for (final entry in grouped.entries) {
    double lent = 0;
    double borrowed = 0;
    for (final tx in entry.value) {
      final type = TransactionType.fromDb(tx.type);
      if (type == TransactionType.lent) {
        lent += tx.amount;
      } else if (type == TransactionType.borrowed) {
        borrowed += tx.amount;
      }
    }
    final net = lent - borrowed;
    if (net.abs() < 0.005 && entry.value.isEmpty) continue;
    summaries.add(
      PersonIouSummary(
        personName: entry.key,
        lentTotal: lent,
        borrowedTotal: borrowed,
        netBalance: net,
        entries: entry.value,
      ),
    );
  }

  summaries.sort((a, b) => b.netBalance.abs().compareTo(a.netBalance.abs()));
  return summaries;
});

final allSplitContactsProvider = Provider<List<SplitContactOverview>>((ref) {
  final saved = ref.watch(savedContactsProvider).asData?.value ?? const [];
  final txs = ref.watch(profileTransactionsProvider).asData?.value ?? const [];

  final byLowerName = <String, Contact>{};
  for (final c in saved) {
    byLowerName[c.name.trim().toLowerCase()] = c;
  }

  final txsByLowerName = <String, List<Transaction>>{};
  final displayNames = <String, String>{};
  for (final c in saved) {
    final key = c.name.trim().toLowerCase();
    displayNames[key] = c.name.trim();
  }

  for (final tx in txs) {
    final type = TransactionType.fromDb(tx.type);
    if (!type.isIou && !type.isSettlement) continue;
    final name = (tx.personName ?? '').trim();
    if (name.isEmpty) continue;
    final key = name.toLowerCase();
    displayNames.putIfAbsent(key, () => name);
    txsByLowerName.putIfAbsent(key, () => []).add(tx);
  }

  final list = <SplitContactOverview>[];
  for (final key in displayNames.keys) {
    final entries = txsByLowerName[key] ?? const <Transaction>[];
    double net = 0;
    for (final tx in entries) {
      if (tx.isSettled) continue;
      final type = TransactionType.fromDb(tx.type);
      if (type == TransactionType.lent) {
        net += tx.amount;
      } else if (type == TransactionType.borrowed) {
        net -= tx.amount;
      }
    }
    list.add(
      SplitContactOverview(
        name: displayNames[key]!,
        savedContact: byLowerName[key],
        netUnsettledBalance: net,
        allEntries: entries,
      ),
    );
  }

  list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return list;
});

final knownPeopleProvider = Provider<List<String>>((ref) {
  final all = ref.watch(allSplitContactsProvider);
  return all.map((c) => c.name).toList();
});
