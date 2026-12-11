import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/csv_exporter.dart';
import '../../core/utils/formatters.dart';
import '../profile/profile_providers.dart';
import '../transactions/transaction_providers.dart';
import 'insights_calendar_card.dart';
import 'insights_providers.dart';

class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final insights = ref.watch(personalInsightsProvider);
    final periodDays = ref.watch(insightsPeriodDaysProvider);
    final currency = ref.watch(activeCurrencyProvider);
    final scheme = Theme.of(context).colorScheme;
    final fc = context.financeColors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Insights & Export'),
        actions: [
          FilledButton.tonalIcon(
            onPressed: () => _exportCsv(context, ref),
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('Export CSV'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              Row(
                children: [
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 7, label: Text('7D')),
                      ButtonSegment(value: 30, label: Text('30D')),
                      ButtonSegment(value: 90, label: Text('90D')),
                    ],
                    selected: {periodDays},
                    onSelectionChanged: (sel) {
                      ref
                          .read(insightsPeriodDaysProvider.notifier)
                          .setDays(sel.first);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (insights.excludedLentTotal > 0) ...[
                Card(
                  color: scheme.secondaryContainer.withValues(alpha: 0.45),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          color: scheme.onSecondaryContainer,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Excluding ${AppFormatters.currency(insights.excludedLentTotal, symbol: currency)} in unsettled lent money from personal spending charts.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              Row(
                children: [
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Personal Spending ($periodDays d)',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              AppFormatters.currency(
                                insights.totalPersonalExpense,
                                symbol: currency,
                              ),
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: fc.expense,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Personal Income ($periodDays d)',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              AppFormatters.currency(
                                insights.totalPersonalIncome,
                                symbol: currency,
                              ),
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: fc.income,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Spending by Category',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (insights.slices.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(
                            child: Text('No personal expenses in this period.'),
                          ),
                        )
                      else
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final isWide = constraints.maxWidth >= 600;
                            final chart = SizedBox(
                              height: 220,
                              child: PieChart(
                                PieChartData(
                                  sectionsSpace: 3,
                                  centerSpaceRadius: 46,
                                  sections: insights.slices.map((s) {
                                    return PieChartSectionData(
                                      value: s.amount,
                                      color: s.color,
                                      radius: 56,
                                      title: '${s.percentage.round()}%',
                                      titleStyle: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            );

                            final legend = Column(
                              children: insights.slices.map((s) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 5,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 12,
                                        height: 12,
                                        decoration: BoxDecoration(
                                          color: s.color,
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          s.category,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${AppFormatters.currency(s.amount, symbol: currency)} (${s.percentage.toStringAsFixed(1)}%)',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            );

                            if (isWide) {
                              return Row(
                                children: [
                                  Expanded(child: chart),
                                  const SizedBox(width: 24),
                                  Expanded(child: legend),
                                ],
                              );
                            }
                            return Column(
                              children: [
                                chart,
                                const SizedBox(height: 16),
                                legend,
                              ],
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Last 7 Days Trend',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        height: 200,
                        child: BarChart(
                          BarChartData(
                            borderData: FlBorderData(show: false),
                            gridData: const FlGridData(
                              show: true,
                              drawVerticalLine: false,
                            ),
                            titlesData: FlTitlesData(
                              topTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              rightTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              leftTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  getTitlesWidget: (val, meta) {
                                    final idx = val.toInt();
                                    if (idx < 0 ||
                                        idx >= insights.last7Days.length) {
                                      return const SizedBox.shrink();
                                    }
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        insights.last7Days[idx].dayLabel,
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            barGroups: [
                              for (
                                int i = 0;
                                i < insights.last7Days.length;
                                i++
                              )
                                BarChartGroupData(
                                  x: i,
                                  barRods: [
                                    BarChartRodData(
                                      toY: insights.last7Days[i].amount,
                                      color: scheme.primary,
                                      width: 18,
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(6),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const InsightsCalendarCard(),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _exportCsv(BuildContext context, WidgetRef ref) async {
    final txs = ref.read(profileTransactionsProvider).asData?.value ?? const [];
    final mode = ref.read(activeProfileModeProvider);
    final file = await CsvExporter.exportTransactionsToFile(
      txs,
      filePrefix: 'aoi_expense_${mode.dbValue}',
    );
    await ref.read(appDatabaseProvider).recordAudit(
      entityType: 'export',
      entityId: file.path,
      action: 'export_csv',
      profileMode: mode.dbValue,
      summary: 'Exported ${txs.length} transactions to CSV',
      metadata: {'path': file.path, 'count': txs.length},
    );

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Exported ${txs.length} rows to ${file.path}'),
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }
}
