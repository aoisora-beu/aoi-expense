import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_provider.dart';
import '../../core/database/tables.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../profile/profile_providers.dart';
import '../transactions/transaction_form_sheet.dart';
import 'contact_form_dialog.dart';
import 'contact_ledger_screen.dart';
import 'share_split_helper.dart';
import 'splits_providers.dart';

class SplitsScreen extends ConsumerWidget {
  const SplitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Splits / IOUs'),
          actions: [
            TextButton.icon(
              onPressed: () => showTransactionFormSheet(
                context,
                initialType: TransactionType.lent,
              ),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Log Split'),
            ),
            const SizedBox(width: 8),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Pending'),
              Tab(text: 'Contacts'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _PendingSplitsTab(),
            _ContactsTab(),
          ],
        ),
      ),
    );
  }
}

class _PendingSplitsTab extends ConsumerWidget {
  const _PendingSplitsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaries = ref.watch(personIouSummariesProvider);
    final currency = ref.watch(activeCurrencyProvider);
    final fc = context.financeColors;

    final totalOwesYou = summaries
        .where((s) => s.owesYou)
        .fold<double>(0, (sum, s) => sum + s.netBalance);
    final totalYouOwe = summaries
        .where((s) => s.youOwe)
        .fold<double>(0, (sum, s) => sum + s.netBalance.abs());

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            Row(
              children: [
                Expanded(
                  child: _IouSummaryBanner(
                    label: 'Owes you',
                    amount: AppFormatters.currency(
                      totalOwesYou,
                      symbol: currency,
                    ),
                    color: fc.income,
                    icon: Icons.call_received_rounded,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _IouSummaryBanner(
                    label: 'You owe',
                    amount: AppFormatters.currency(
                      totalYouOwe,
                      symbol: currency,
                    ),
                    color: fc.borrowed,
                    icon: Icons.call_made_rounded,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (summaries.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    children: [
                      Icon(
                        Icons.handshake_outlined,
                        size: 44,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'All settled up!',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Log Lent or Borrowed entries to track splits with friends.',
                        style: Theme.of(context).textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              )
            else
              for (final person in summaries) ...[
                _PersonIouCard(summary: person, currency: currency),
                const SizedBox(height: 12),
              ],
          ],
        ),
      ),
    );
  }
}

class _ContactsTab extends ConsumerStatefulWidget {
  const _ContactsTab();

  @override
  ConsumerState<_ContactsTab> createState() => _ContactsTabState();
}

class _ContactsTabState extends ConsumerState<_ContactsTab> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final contacts = ref.watch(allSplitContactsProvider);
    final currency = ref.watch(activeCurrencyProvider);
    final fc = context.financeColors;

    final filtered = _query.isEmpty
        ? contacts
        : contacts
            .where((c) => c.name.toLowerCase().contains(_query.toLowerCase()))
            .toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v.trim()),
                      decoration: const InputDecoration(
                        hintText: 'Search contacts...',
                        prefixIcon: Icon(Icons.search_rounded),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.tonalIcon(
                    onPressed: () => showContactFormDialog(context),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                    label: const Text('New Contact'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        'No contacts yet. Tap "New Contact" to add one.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        final saved = item.savedContact;
                        final net = item.netUnsettledBalance;

                        final statusText = net > 0
                            ? 'Owes you ${AppFormatters.currency(net, symbol: currency)}'
                            : net < 0
                                ? 'You owe ${AppFormatters.currency(net.abs(), symbol: currency)}'
                                : 'Settled';
                        final statusColor = net > 0
                            ? fc.income
                            : net < 0
                                ? fc.borrowed
                                : Theme.of(context).colorScheme.outline;

                        return Card(
                          child: ListTile(
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ContactLedgerScreen(
                                  personName: item.name,
                                ),
                              ),
                            ),
                            leading: CircleAvatar(
                              child: Text(
                                item.name.characters.first.toUpperCase(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            title: Text(
                              item.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              [
                                if (saved != null) saved.relationship,
                                if (saved != null && saved.phone.isNotEmpty)
                                  saved.phone,
                                '${item.allEntries.length} entries',
                              ].join(' • '),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  statusText,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: statusColor,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Share summary with ${item.name}',
                                  icon: const Icon(
                                    Icons.share_outlined,
                                    size: 18,
                                  ),
                                  onPressed: () => sharePersonSummary(
                                    context,
                                    personName: item.name,
                                    netUnsettledBalance: net,
                                    entries: item.allEntries,
                                    currencySymbol: currency,
                                  ),
                                ),
                                const Icon(Icons.chevron_right_rounded),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IouSummaryBanner extends StatelessWidget {
  const _IouSummaryBanner({
    required this.label,
    required this.amount,
    required this.color,
    required this.icon,
  });

  final String label;
  final String amount;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.14),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 2),
                  Text(
                    amount,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: color,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PersonIouCard extends ConsumerWidget {
  const _PersonIouCard({required this.summary, required this.currency});

  final PersonIouSummary summary;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fc = context.financeColors;
    final statusColor = summary.owesYou
        ? fc.income
        : summary.youOwe
            ? fc.borrowed
            : Theme.of(context).colorScheme.outline;
    final statusLabel = summary.owesYou
        ? 'Owes you ${AppFormatters.currency(summary.netBalance, symbol: currency)}'
        : summary.youOwe
            ? 'You owe ${AppFormatters.currency(summary.netBalance.abs(), symbol: currency)}'
            : 'Balanced';

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ContactLedgerScreen(personName: summary.personName),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    child: Text(
                      summary.personName.characters.first.toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          summary.personName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          statusLabel,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: statusColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _handleSettleUp(context, ref),
                    icon: const Icon(
                      Icons.check_circle_outline_rounded,
                      size: 18,
                    ),
                    label: const Text('Settle Up'),
                  ),
                ],
              ),
              const Divider(height: 20),
              ...summary.entries.map((tx) {
                final type = TransactionType.fromDb(tx.type);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(
                        type == TransactionType.lent
                            ? Icons.arrow_outward_rounded
                            : Icons.south_west_rounded,
                        size: 16,
                        color: type == TransactionType.lent
                            ? fc.lent
                            : fc.borrowed,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tx.notes.isNotEmpty ? tx.notes : tx.category,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      Text(
                        '${AppFormatters.shortDate(tx.transactionDate)}  •  ${AppFormatters.currency(tx.amount, symbol: currency)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleSettleUp(BuildContext context, WidgetRef ref) async {
    var selectedMethod = PaymentMethod.upi;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Settle up with ${summary.personName}?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                summary.owesYou
                    ? 'Record ${AppFormatters.currency(summary.netBalance, symbol: currency)} received into your wallet.'
                    : 'Record ${AppFormatters.currency(summary.netBalance.abs(), symbol: currency)} paid from your wallet.',
              ),
              const SizedBox(height: 14),
              const Text(
                'Wallet / Payment Method',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: PaymentMethod.values.map((m) {
                  return ChoiceChip(
                    label: Text(m.label),
                    selected: selectedMethod == m,
                    onSelected: (_) => setState(() => selectedMethod = m),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Confirm Settle'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      final mode = ref.read(activeProfileModeProvider);
      await ref.read(appDatabaseProvider).settlePersonIous(
        profileMode: mode,
        personName: summary.personName,
        netBalance: summary.netBalance,
        paymentMethod: selectedMethod,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Settled up with ${summary.personName} via ${selectedMethod.label}',
            ),
          ),
        );
      }
    }
  }
}
