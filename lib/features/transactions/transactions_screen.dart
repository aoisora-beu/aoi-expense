import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/tables.dart';
import '../profile/profile_providers.dart';
import 'transaction_form_sheet.dart';
import 'transaction_providers.dart';
import 'transaction_tile.dart';

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  String _searchQuery = '';
  TransactionType? _typeFilter;
  PaymentMethod? _methodFilter;

  @override
  Widget build(BuildContext context) {
    final txsAsync = ref.watch(profileTransactionsProvider);
    final currency = ref.watch(activeCurrencyProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transactions'),
        actions: [
          FilledButton.tonalIcon(
            onPressed: () => showTransactionFormSheet(context),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Log'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TextField(
                  onChanged: (val) => setState(() => _searchQuery = val.trim()),
                  decoration: const InputDecoration(
                    hintText: 'Search notes, category, or friend...',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    FilterChip(
                      label: const Text('All Types'),
                      selected: _typeFilter == null,
                      onSelected: (_) => setState(() => _typeFilter = null),
                    ),
                    const SizedBox(width: 8),
                    for (final type in [
                      TransactionType.expense,
                      TransactionType.income,
                      TransactionType.lent,
                      TransactionType.borrowed,
                    ]) ...[
                      FilterChip(
                        label: Text(type.label),
                        selected: _typeFilter == type,
                        onSelected: (sel) =>
                            setState(() => _typeFilter = sel ? type : null),
                      ),
                      const SizedBox(width: 8),
                    ],
                    for (final method in PaymentMethod.values) ...[
                      FilterChip(
                        label: Text(method.label),
                        selected: _methodFilter == method,
                        onSelected: (sel) =>
                            setState(() => _methodFilter = sel ? method : null),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: txsAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('Error: $e')),
                  data: (all) {
                    final filtered = all.where((tx) {
                      if (_typeFilter != null &&
                          TransactionType.fromDb(tx.type) != _typeFilter) {
                        return false;
                      }
                      if (_methodFilter != null &&
                          PaymentMethod.fromDb(tx.paymentMethod) !=
                              _methodFilter) {
                        return false;
                      }
                      if (_searchQuery.isNotEmpty) {
                        final q = _searchQuery.toLowerCase();
                        final haystack =
                            '${tx.category} ${tx.notes} ${tx.personName ?? ''}'
                                .toLowerCase();
                        if (!haystack.contains(q)) return false;
                      }
                      return true;
                    }).toList();

                    if (filtered.isEmpty) {
                      return const Center(
                        child: Text('No matching transactions.'),
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final tx = filtered[index];
                        return Card(
                          child: TransactionTile(
                            transaction: tx,
                            currencySymbol: currency,
                            onTap: () =>
                                showTransactionFormSheet(context, existing: tx),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
