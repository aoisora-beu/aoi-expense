import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/database_provider.dart';
import '../../core/database/tables.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../profile/profile_providers.dart';
import '../transactions/transaction_form_sheet.dart';
import '../transactions/transaction_providers.dart';
import 'contact_form_dialog.dart';
import 'share_split_helper.dart';
import 'splits_providers.dart';

class ContactLedgerScreen extends ConsumerStatefulWidget {
  const ContactLedgerScreen({super.key, required this.personName});

  final String personName;

  @override
  ConsumerState<ContactLedgerScreen> createState() =>
      _ContactLedgerScreenState();
}

class _ContactLedgerScreenState extends ConsumerState<ContactLedgerScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(activeCurrencyProvider);
    final allContacts = ref.watch(allSplitContactsProvider);
    final messagesAsync = ref.watch(contactMessagesProvider(widget.personName));
    final txs = ref.watch(profileTransactionsProvider).asData?.value ?? const [];
    final fc = context.financeColors;
    final scheme = Theme.of(context).colorScheme;

    final contactOverview = allContacts
        .where(
          (c) => c.name.toLowerCase() == widget.personName.toLowerCase(),
        )
        .firstOrNull;
    final savedContact = contactOverview?.savedContact;

    final personTxs = txs.where((tx) {
      final type = TransactionType.fromDb(tx.type);
      if (!type.isIou && !type.isSettlement) return false;
      return (tx.personName ?? '').trim().toLowerCase() ==
          widget.personName.toLowerCase();
    }).toList();

    double netUnsettled = 0;
    for (final tx in personTxs) {
      if (tx.isSettled) continue;
      final type = TransactionType.fromDb(tx.type);
      if (type == TransactionType.lent) {
        netUnsettled += tx.amount;
      } else if (type == TransactionType.borrowed) {
        netUnsettled -= tx.amount;
      }
    }

    final messages = messagesAsync.asData?.value ?? const <ContactMessage>[];

    // Combine transactions and chat note messages into a single chronological timeline.
    final timeline = <_TimelineItem>[
      for (final tx in personTxs)
        _TimelineItem(
          timestamp: tx.transactionDate.toLocal(),
          transaction: tx,
        ),
      for (final msg in messages)
        _TimelineItem(
          timestamp: msg.createdAt.toLocal(),
          message: msg,
        ),
    ]..sort((a, b) => a.timestamp.compareTo(b.timestamp));

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.personName),
            if (savedContact != null)
              Text(
                [
                  savedContact.relationship,
                  if (savedContact.phone.isNotEmpty) savedContact.phone,
                ].join(' • '),
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Share summary',
            icon: const Icon(Icons.share_outlined),
            onPressed: () => sharePersonSummary(
              context,
              personName: widget.personName,
              netUnsettledBalance: netUnsettled,
              entries: personTxs,
              currencySymbol: currency,
            ),
          ),
          IconButton(
            tooltip: savedContact == null ? 'Save Contact Details' : 'Edit Contact',
            icon: Icon(
              savedContact == null
                  ? Icons.person_add_alt_1_rounded
                  : Icons.edit_outlined,
            ),
            onPressed: () => showContactFormDialog(
              context,
              existing: savedContact,
              initialName: savedContact == null ? widget.personName : null,
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                netUnsettled > 0
                                    ? 'Owes you'
                                    : netUnsettled < 0
                                        ? 'You owe'
                                        : 'All settled up',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                AppFormatters.currency(
                                  netUnsettled.abs(),
                                  symbol: currency,
                                ),
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: netUnsettled > 0
                                      ? fc.income
                                      : netUnsettled < 0
                                          ? fc.borrowed
                                          : scheme.onSurface,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (netUnsettled.abs() >= 0.01)
                          FilledButton.tonalIcon(
                            onPressed: () => _settleUp(context, netUnsettled),
                            icon: const Icon(
                              Icons.check_circle_outline_rounded,
                              size: 18,
                            ),
                            label: const Text('Settle Up'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: timeline.isEmpty
                    ? Center(
                        child: Text(
                          'No lent, borrowed, or note history with ${widget.personName} yet.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        itemCount: timeline.length,
                        itemBuilder: (context, index) {
                          final item = timeline[index];
                          if (item.transaction != null) {
                            return _TransactionBubble(
                              tx: item.transaction!,
                              currency: currency,
                              onTap: () => showTransactionFormSheet(
                                context,
                                existing: item.transaction,
                              ),
                            );
                          }
                          return _ChatNoteBubble(msg: item.message!);
                        },
                      ),
              ),
              SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    border: Border(top: BorderSide(color: fc.cardBorder)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _messageController,
                          textCapitalization: TextCapitalization.sentences,
                          onSubmitted: (_) => _sendNote(),
                          decoration: const InputDecoration(
                            hintText: 'Write a note or reminder...',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        tooltip: 'Send note',
                        onPressed: _sendNote,
                        icon: const Icon(Icons.send_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _sendNote() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    _messageController.clear();
    final mode = ref.read(activeProfileModeProvider);
    await ref.read(appDatabaseProvider).addContactMessage(
      profileMode: mode,
      personName: widget.personName,
      message: text,
    );
  }

  Future<void> _settleUp(BuildContext context, double netBalance) async {
    var selectedMethod = PaymentMethod.upi;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Settle up with ${widget.personName}?'),
          content: Wrap(
            spacing: 8,
            children: PaymentMethod.values.map((m) {
              return ChoiceChip(
                label: Text(m.label),
                selected: selectedMethod == m,
                onSelected: (_) => setState(() => selectedMethod = m),
              );
            }).toList(),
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
        personName: widget.personName,
        netBalance: netBalance,
        paymentMethod: selectedMethod,
      );
    }
  }
}

class _TimelineItem {
  const _TimelineItem({
    required this.timestamp,
    this.transaction,
    this.message,
  });

  final DateTime timestamp;
  final Transaction? transaction;
  final ContactMessage? message;
}

class _TransactionBubble extends StatelessWidget {
  const _TransactionBubble({
    required this.tx,
    required this.currency,
    required this.onTap,
  });

  final Transaction tx;
  final String currency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = TransactionType.fromDb(tx.type);
    final method = PaymentMethod.fromDb(tx.paymentMethod);
    final fc = context.financeColors;
    final color = switch (type) {
      TransactionType.lent => fc.lent,
      TransactionType.borrowed => fc.borrowed,
      TransactionType.settlementIn => fc.income,
      TransactionType.settlementOut => fc.expense,
      _ => Theme.of(context).colorScheme.primary,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Card(
        child: ListTile(
          onTap: type.isSettlement ? null : onTap,
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.14),
            child: Icon(
              type == TransactionType.lent
                  ? Icons.arrow_outward_rounded
                  : type == TransactionType.borrowed
                      ? Icons.south_west_rounded
                      : Icons.handshake_rounded,
              color: color,
              size: 18,
            ),
          ),
          title: Text(
            '${type.label} • ${AppFormatters.currency(tx.amount, symbol: currency)}',
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
          ),
          subtitle: Text(
            [
              if (tx.notes.isNotEmpty) tx.notes else tx.category,
              method.label,
              AppFormatters.shortDateTime(tx.transactionDate),
            ].join(' • '),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          trailing: tx.isSettled && type.isIou
              ? Chip(
                  label: const Text('Settled', style: TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                )
              : null,
        ),
      ),
    );
  }
}

class _ChatNoteBubble extends StatelessWidget {
  const _ChatNoteBubble({required this.msg});

  final ContactMessage msg;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: const BoxConstraints(maxWidth: 420),
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(16),
            bottomRight: Radius.circular(4),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              msg.message,
              style: TextStyle(
                color: scheme.onPrimaryContainer,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              AppFormatters.shortDateTime(msg.createdAt),
              style: TextStyle(
                fontSize: 10,
                color: scheme.onPrimaryContainer.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
