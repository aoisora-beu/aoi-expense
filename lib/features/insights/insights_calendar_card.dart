import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/tables.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../profile/profile_providers.dart';
import '../transactions/transaction_form_sheet.dart';
import '../transactions/transaction_providers.dart';
import '../transactions/transaction_tile.dart';

class InsightsCalendarCard extends ConsumerStatefulWidget {
  const InsightsCalendarCard({super.key});

  @override
  ConsumerState<InsightsCalendarCard> createState() =>
      _InsightsCalendarCardState();
}

class _InsightsCalendarCardState extends ConsumerState<InsightsCalendarCard> {
  late DateTime _focusedMonth;
  DateTime? _selectedDay;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _focusedMonth = DateTime(now.year, now.month, 1);
    _selectedDay = DateTime(now.year, now.month, now.day);
  }

  @override
  Widget build(BuildContext context) {
    final txs = ref.watch(profileTransactionsProvider).asData?.value ?? const [];
    final currency = ref.watch(activeCurrencyProvider);
    final scheme = Theme.of(context).colorScheme;
    final fc = context.financeColors;

    final daysInMonth = DateUtils.getDaysInMonth(
      _focusedMonth.year,
      _focusedMonth.month,
    );
    final firstWeekdayOffset = _focusedMonth.weekday - 1; // Mon = 0 .. Sun = 6

    final expenseByDay = <int, double>{};
    final txsByDay = <int, List<Transaction>>{};
    double maxDaySpend = 0;

    for (final tx in txs) {
      final type = TransactionType.fromDb(tx.type);
      if (type.isIou && !tx.isSettled) continue;
      if (type.isSettlement) continue;

      final local = tx.transactionDate.toLocal();
      if (local.year == _focusedMonth.year &&
          local.month == _focusedMonth.month) {
        txsByDay.putIfAbsent(local.day, () => []).add(tx);
        if (type == TransactionType.expense) {
          final updated = (expenseByDay[local.day] ?? 0) + tx.amount;
          expenseByDay[local.day] = updated;
          if (updated > maxDaySpend) maxDaySpend = updated;
        }
      }
    }

    final selectedTxs = (_selectedDay != null &&
            _selectedDay!.year == _focusedMonth.year &&
            _selectedDay!.month == _focusedMonth.month)
        ? (txsByDay[_selectedDay!.day] ?? const <Transaction>[])
        : const <Transaction>[];

    final today = DateTime.now();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Spending Calendar',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Previous month',
                  onPressed: () {
                    setState(() {
                      _focusedMonth = DateTime(
                        _focusedMonth.year,
                        _focusedMonth.month - 1,
                        1,
                      );
                      _selectedDay = null;
                    });
                  },
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Text(
                  AppFormatters.monthYear(_focusedMonth),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                IconButton(
                  tooltip: 'Next month',
                  onPressed: () {
                    setState(() {
                      _focusedMonth = DateTime(
                        _focusedMonth.year,
                        _focusedMonth.month + 1,
                        1,
                      );
                      _selectedDay = null;
                    });
                  },
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
                  .map(
                    (d) => Expanded(
                      child: Center(
                        child: Text(
                          d,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: firstWeekdayOffset + daysInMonth,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                childAspectRatio: 1.0,
              ),
              itemBuilder: (context, index) {
                if (index < firstWeekdayOffset) {
                  return const SizedBox.shrink();
                }
                final day = index - firstWeekdayOffset + 1;
                final dayDate = DateTime(
                  _focusedMonth.year,
                  _focusedMonth.month,
                  day,
                );
                final spend = expenseByDay[day] ?? 0;
                final isSelected = _selectedDay == dayDate;
                final isToday = today.year == dayDate.year &&
                    today.month == dayDate.month &&
                    today.day == dayDate.day;

                final intensity = maxDaySpend <= 0
                    ? 0.0
                    : (spend / maxDaySpend).clamp(0.15, 1.0);

                final bgColor = isSelected
                    ? scheme.primary
                    : spend > 0
                        ? fc.expense.withValues(alpha: 0.1 + intensity * 0.22)
                        : scheme.surfaceContainerHighest.withValues(alpha: 0.3);

                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() => _selectedDay = dayDate),
                  child: Container(
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(12),
                      border: isToday && !isSelected
                          ? Border.all(color: scheme.primary, width: 1.5)
                          : null,
                    ),
                    padding: const EdgeInsets.all(4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$day',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? scheme.onPrimary
                                : scheme.onSurface,
                          ),
                        ),
                        if (spend > 0) ...[
                          const SizedBox(height: 2),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isSelected ? scheme.onPrimary : fc.expense,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
            if (_selectedDay != null) ...[
              const Divider(height: 24),
              Row(
                children: [
                  Text(
                    AppFormatters.shortDate(_selectedDay!),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Spent: ${AppFormatters.currency(expenseByDay[_selectedDay!.day] ?? 0, symbol: currency)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: fc.expense,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (selectedTxs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No personal entries on this day.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              else
                ...selectedTxs.map(
                  (tx) => TransactionTile(
                    transaction: tx,
                    currencySymbol: currency,
                    onTap: () => showTransactionFormSheet(context, existing: tx),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
