import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/app_database.dart';
import '../../core/database/database_provider.dart';
import '../../core/database/tables.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/category_meta.dart';
import '../../core/utils/formatters.dart';
import '../insights/insights_providers.dart';
import '../profile/profile_providers.dart';
import '../splits/splits_providers.dart';
import '../transactions/transaction_form_sheet.dart';
import '../transactions/transaction_providers.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(activeProfileProvider);
    final mode = ref.watch(activeProfileModeProvider);
    final currency = ref.watch(activeCurrencyProvider);
    final wallet = ref.watch(walletSummaryProvider);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= 960;
    final showMobileFab = screenWidth < 720;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/icon/app_icon.png',
                width: 28,
                height: 28,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            const Text('Aoi Expense'),
          ],
        ),
        actions: [
          _ProfileModeSwitcher(currentMode: mode),
          const SizedBox(width: 12),
        ],
      ),
      floatingActionButton: showMobileFab
          ? FloatingActionButton.extended(
              heroTag: 'home_add_fab',
              onPressed: () => showTransactionFormSheet(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Log'),
            )
          : null,
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error loading profile: $e')),
        data: (profile) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isWide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: _WalletOverviewCard(
                              wallet: wallet,
                              currency: currency,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 6,
                            child: mode == ProfileMode.student
                                ? _StudentAllowanceCard(
                                    profile: profile,
                                    currency: currency,
                                  )
                                : _FamilyBudgetsSummaryCard(currency: currency),
                          ),
                        ],
                      )
                    else ...[
                      _WalletOverviewCard(wallet: wallet, currency: currency),
                      const SizedBox(height: 14),
                      if (mode == ProfileMode.student)
                        _StudentAllowanceCard(
                          profile: profile,
                          currency: currency,
                        )
                      else
                        _FamilyBudgetsSummaryCard(currency: currency),
                    ],
                    const SizedBox(height: 16),
                    _QuickActionsRow(),
                    const SizedBox(height: 18),
                    if (mode == ProfileMode.family) ...[
                      _FamilyCategoryBudgetsGrid(currency: currency),
                      const SizedBox(height: 18),
                    ],
                    if (isWide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _MonthlyPulseCard(
                              wallet: wallet,
                              currency: currency,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _SplitsSnapshotCard(currency: currency),
                          ),
                        ],
                      )
                    else ...[
                      _MonthlyPulseCard(wallet: wallet, currency: currency),
                      const SizedBox(height: 14),
                      _SplitsSnapshotCard(currency: currency),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ProfileModeSwitcher extends ConsumerWidget {
  const _ProfileModeSwitcher({required this.currentMode});

  final ProfileMode currentMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SegmentedButton<ProfileMode>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
      segments: const [
        ButtonSegment(
          value: ProfileMode.student,
          icon: Icon(Icons.school_rounded, size: 16),
          label: Text('Student'),
        ),
        ButtonSegment(
          value: ProfileMode.family,
          icon: Icon(Icons.family_restroom_rounded, size: 16),
          label: Text('Family'),
        ),
      ],
      selected: {currentMode},
      onSelectionChanged: (selection) {
        final next = selection.first;
        if (next != currentMode) {
          ref.read(appDatabaseProvider).switchProfile(next);
        }
      },
    );
  }
}

class _WalletOverviewCard extends StatelessWidget {
  const _WalletOverviewCard({required this.wallet, required this.currency});

  final WalletSummary wallet;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fc = context.financeColors;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Total Wallet Balance',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    AppFormatters.monthYear(DateTime.now()),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              AppFormatters.currency(wallet.totalBalance, symbol: currency),
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _MiniBalanceChip(
                  label: 'UPI',
                  amount: wallet.upiBalance,
                  currency: currency,
                  icon: Icons.qr_code_rounded,
                ),
                _MiniBalanceChip(
                  label: 'Cash',
                  amount: wallet.cashBalance,
                  currency: currency,
                  icon: Icons.payments_outlined,
                ),
                _MiniBalanceChip(
                  label: 'Card',
                  amount: wallet.cardBalance,
                  currency: currency,
                  icon: Icons.credit_card_rounded,
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                  child: _FlowStat(
                    label: 'Month Income',
                    value: AppFormatters.currency(
                      wallet.monthlyIncome,
                      symbol: currency,
                    ),
                    color: fc.income,
                    icon: Icons.south_west_rounded,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _FlowStat(
                    label: 'Month Expense',
                    value: AppFormatters.currency(
                      wallet.monthlyExpense,
                      symbol: currency,
                    ),
                    color: fc.expense,
                    icon: Icons.north_east_rounded,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniBalanceChip extends StatelessWidget {
  const _MiniBalanceChip({
    required this.label,
    required this.amount,
    required this.currency,
    required this.icon,
  });

  final String label;
  final double amount;
  final String currency;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: scheme.primary),
          const SizedBox(width: 6),
          Text(
            '$label: ${AppFormatters.currency(amount, symbol: currency)}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _FlowStat extends StatelessWidget {
  const _FlowStat({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CircleAvatar(
          radius: 15,
          backgroundColor: color.withValues(alpha: 0.14),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                value,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StudentAllowanceCard extends ConsumerWidget {
  const _StudentAllowanceCard({
    required this.profile,
    required this.currency,
  });

  final AppProfile? profile;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(studentCycleStatsProvider);
    final scheme = Theme.of(context).colorScheme;
    final fc = context.financeColors;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.shield_rounded, color: scheme.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Daily Safe-to-Spend',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: profile == null
                      ? null
                      : () => _showEditCycleDialog(context, ref, profile!),
                  icon: const Icon(Icons.tune_rounded, size: 16),
                  label: const Text('Cycle'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  AppFormatters.currency(
                    stats.dailySafeToSpend,
                    symbol: currency,
                  ),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: stats.isOverspent ? fc.expense : fc.income,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '/ day',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: stats.progress,
                minHeight: 10,
                backgroundColor: scheme.surfaceContainerHighest,
                color: stats.isOverspent ? fc.expense : scheme.primary,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Remaining: ${AppFormatters.currency(stats.remainingAllowance, symbol: currency)} of ${AppFormatters.currency(stats.cycleBudget, symbol: currency)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${stats.remainingDays} days left',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Spent today: ${AppFormatters.currency(stats.spentToday, symbol: currency)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: stats.spentToday > stats.dailySafeToSpend &&
                        stats.dailySafeToSpend > 0
                    ? fc.warning
                    : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditCycleDialog(
    BuildContext context,
    WidgetRef ref,
    AppProfile profile,
  ) async {
    final budgetController = TextEditingController(
      text: profile.cycleBudget.toStringAsFixed(0),
    );
    final daysController = TextEditingController(
      text: profile.cycleDays.toString(),
    );

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Student Cycle Settings'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: budgetController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Cycle Allowance',
                prefixText: '${profile.currencySymbol} ',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: daysController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Cycle Length (days)'),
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
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved == true) {
      final newBudget = double.tryParse(budgetController.text.trim());
      final newDays = int.tryParse(daysController.text.trim());
      if (newBudget != null && newBudget > 0 && newDays != null && newDays > 0) {
        await ref.read(appDatabaseProvider).updateProfileSettings(
          profileId: profile.id,
          mode: ProfileMode.student,
          cycleBudget: newBudget,
          cycleDays: newDays,
        );
      }
    }
  }
}

class _FamilyBudgetsSummaryCard extends ConsumerWidget {
  const _FamilyBudgetsSummaryCard({required this.currency});

  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statuses = ref.watch(familyBudgetStatusesProvider);
    final scheme = Theme.of(context).colorScheme;
    final fc = context.financeColors;

    final totalLimit = statuses.fold<double>(
      0,
      (sum, s) => sum + s.budget.monthlyLimit,
    );
    final totalSpent = statuses.fold<double>(
      0,
      (sum, s) => sum + s.spentThisMonth,
    );
    final ratio =
        totalLimit <= 0 ? 0.0 : (totalSpent / totalLimit).clamp(0.0, 1.0);
    final remaining = totalLimit - totalSpent;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.home_work_rounded, color: scheme.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Household Monthly Plan',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '${AppFormatters.currency(totalSpent, symbol: currency)} / ${AppFormatters.currency(totalLimit, symbol: currency)}',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 10,
                backgroundColor: scheme.surfaceContainerHighest,
                color: remaining < 0 ? fc.expense : scheme.primary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              remaining >= 0
                  ? '${AppFormatters.currency(remaining, symbol: currency)} left across ${statuses.length} categories'
                  : 'Over monthly budget by ${AppFormatters.currency(remaining.abs(), symbol: currency)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: remaining < 0 ? fc.expense : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FamilyCategoryBudgetsGrid extends ConsumerWidget {
  const _FamilyCategoryBudgetsGrid({required this.currency});

  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statuses = ref.watch(familyBudgetStatusesProvider);
    final fc = context.financeColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Text(
                'Monthly Category Budgets',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                'Tap to edit limit',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final crossAxisCount = constraints.maxWidth >= 900
                ? 4
                : constraints.maxWidth >= 580
                    ? 2
                    : 1;
            const spacing = 12.0;
            final itemWidth =
                (constraints.maxWidth - spacing * (crossAxisCount - 1)) /
                crossAxisCount;

            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: statuses.map((status) {
                final meta = AppCategories.resolve(status.budget.category);
                final progressColor = status.isOverBudget
                    ? fc.expense
                    : status.isNearLimit
                        ? fc.warning
                        : meta.color;

                return SizedBox(
                  width: itemWidth,
                  child: Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () =>
                          _editBudgetLimit(context, ref, status.budget),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(meta.icon, color: meta.color, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    status.budget.category,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${(status.ratio * 100).round()}%',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: progressColor,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: status.ratio.clamp(0.0, 1.0),
                                minHeight: 7,
                                color: progressColor,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${AppFormatters.currency(status.spentThisMonth, symbol: currency)} / ${AppFormatters.currency(status.budget.monthlyLimit, symbol: currency)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  Future<void> _editBudgetLimit(
    BuildContext context,
    WidgetRef ref,
    CategoryBudget budget,
  ) async {
    final controller = TextEditingController(
      text: budget.monthlyLimit.toStringAsFixed(0),
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${budget.category} Monthly Limit'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Monthly Budget',
            prefixText: '$currency ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) {
      final parsed = double.tryParse(controller.text.trim());
      if (parsed != null && parsed >= 0) {
        await ref.read(appDatabaseProvider).updateCategoryBudgetLimit(
          budgetId: budget.id,
          category: budget.category,
          mode: ProfileMode.fromDb(budget.profileMode),
          newLimit: parsed,
        );
      }
    }
  }
}

class _QuickActionsRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final fc = context.financeColors;

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _QuickActionChip(
          label: 'Expense',
          icon: Icons.remove_circle_outline_rounded,
          color: fc.expense,
          onTap: () => showTransactionFormSheet(
            context,
            initialType: TransactionType.expense,
          ),
        ),
        _QuickActionChip(
          label: 'Income',
          icon: Icons.add_circle_outline_rounded,
          color: fc.income,
          onTap: () => showTransactionFormSheet(
            context,
            initialType: TransactionType.income,
          ),
        ),
        _QuickActionChip(
          label: 'Lent',
          icon: Icons.call_made_rounded,
          color: fc.lent,
          onTap: () => showTransactionFormSheet(
            context,
            initialType: TransactionType.lent,
          ),
        ),
        _QuickActionChip(
          label: 'Borrowed',
          icon: Icons.call_received_rounded,
          color: fc.borrowed,
          onTap: () => showTransactionFormSheet(
            context,
            initialType: TransactionType.borrowed,
          ),
        ),
      ],
    );
  }
}

class _QuickActionChip extends StatelessWidget {
  const _QuickActionChip({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 18, color: color),
      label: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      onPressed: onTap,
    );
  }
}

class _MonthlyPulseCard extends ConsumerWidget {
  const _MonthlyPulseCard({required this.wallet, required this.currency});

  final WalletSummary wallet;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final insights = ref.watch(personalInsightsProvider);
    final fc = context.financeColors;
    final netCashflow = wallet.monthlyIncome - wallet.monthlyExpense;
    final savingsRate = wallet.monthlyIncome <= 0
        ? 0.0
        : ((netCashflow / wallet.monthlyIncome) * 100).clamp(-100.0, 100.0);
    final topSlices = insights.slices.take(4).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Spending Pulse',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => context.go('/insights'),
                  child: const Text('Insights'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Net Cashflow',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        AppFormatters.currency(
                          netCashflow,
                          symbol: currency,
                          signed: true,
                        ),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: netCashflow >= 0 ? fc.income : fc.expense,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: (netCashflow >= 0 ? fc.income : fc.expense)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Savings: ${savingsRate.toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: netCashflow >= 0 ? fc.income : fc.expense,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 22),
            if (topSlices.isEmpty)
              Text(
                'No personal expenses logged in this period yet.',
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              for (final s in topSlices) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.category,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          Text(
                            '${AppFormatters.currency(s.amount, symbol: currency)} (${s.percentage.round()}%)',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: (s.percentage / 100).clamp(0.0, 1.0),
                          minHeight: 6,
                          color: s.color,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }
}

class _SplitsSnapshotCard extends ConsumerWidget {
  const _SplitsSnapshotCard({required this.currency});

  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaries = ref.watch(personIouSummariesProvider);
    final fc = context.financeColors;
    final totalOwesYou = summaries
        .where((s) => s.owesYou)
        .fold<double>(0, (sum, s) => sum + s.netBalance);
    final totalYouOwe = summaries
        .where((s) => s.youOwe)
        .fold<double>(0, (sum, s) => sum + s.netBalance.abs());

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Pending Splits',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => context.go('/splits'),
                  child: const Text('Open Splits'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Owes you',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        AppFormatters.currency(totalOwesYou, symbol: currency),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: fc.income,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'You owe',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        AppFormatters.currency(totalYouOwe, symbol: currency),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: fc.borrowed,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 22),
            if (summaries.isEmpty)
              Text(
                'All settled up! No pending IOUs.',
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              for (final person in summaries.take(4)) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 13,
                        child: Text(
                          person.personName.characters.first.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          person.personName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        person.owesYou
                            ? '+${AppFormatters.currency(person.netBalance, symbol: currency)}'
                            : '-${AppFormatters.currency(person.netBalance.abs(), symbol: currency)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: person.owesYou ? fc.income : fc.borrowed,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }
}
