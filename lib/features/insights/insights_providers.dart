import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/tables.dart';
import '../../core/utils/category_meta.dart';
import '../profile/profile_providers.dart';
import '../transactions/transaction_providers.dart';

class CategorySpendingSlice {
  const CategorySpendingSlice({
    required this.category,
    required this.amount,
    required this.percentage,
    required this.color,
  });

  final String category;
  final double amount;
  final double percentage;
  final Color color;
}

class DailySpendingPoint {
  const DailySpendingPoint({
    required this.dayLabel,
    required this.amount,
    required this.date,
  });

  final String dayLabel;
  final double amount;
  final DateTime date;
}

class PersonalInsightsSummary {
  const PersonalInsightsSummary({
    required this.totalPersonalExpense,
    required this.totalPersonalIncome,
    required this.excludedLentTotal,
    required this.slices,
    required this.last7Days,
  });

  final double totalPersonalExpense;
  final double totalPersonalIncome;
  final double excludedLentTotal;
  final List<CategorySpendingSlice> slices;
  final List<DailySpendingPoint> last7Days;
}

class InsightsPeriodNotifier extends Notifier<int> {
  @override
  int build() => 30;

  void setDays(int days) => state = days;
}

final insightsPeriodDaysProvider = NotifierProvider<InsightsPeriodNotifier, int>(
  InsightsPeriodNotifier.new,
);

final personalInsightsProvider = Provider<PersonalInsightsSummary>((ref) {
  final txs = ref.watch(profileTransactionsProvider).asData?.value ?? const [];
  final customCats =
      ref.watch(customCategoriesProvider).asData?.value ?? const [];
  final periodDays = ref.watch(insightsPeriodDaysProvider);

  final now = DateTime.now();
  final todayStart = DateTime(now.year, now.month, now.day);
  final periodStart = todayStart.subtract(Duration(days: periodDays - 1));

  double totalExpense = 0;
  double totalIncome = 0;
  double excludedLent = 0;
  final byCategory = <String, double>{};

  // Pre-build 7-day buckets
  final dailyTotals = <DateTime, double>{};
  for (int i = 6; i >= 0; i--) {
    final day = todayStart.subtract(Duration(days: i));
    dailyTotals[day] = 0;
  }

  for (final tx in txs) {
    final type = TransactionType.fromDb(tx.type);
    final local = tx.transactionDate.toLocal();
    final txDay = DateTime(local.year, local.month, local.day);

    if (txDay.isBefore(periodStart)) continue;

    if (type == TransactionType.lent && !tx.isSettled) {
      excludedLent += tx.amount;
      continue;
    }

    if (type == TransactionType.expense) {
      totalExpense += tx.amount;
      byCategory[tx.category] = (byCategory[tx.category] ?? 0) + tx.amount;
      if (dailyTotals.containsKey(txDay)) {
        dailyTotals[txDay] = dailyTotals[txDay]! + tx.amount;
      }
    } else if (type == TransactionType.income) {
      totalIncome += tx.amount;
    }
  }

  final slices = byCategory.entries.map((e) {
    final meta = AppCategories.resolve(e.key, customCategories: customCats);
    final pct = totalExpense <= 0 ? 0.0 : (e.value / totalExpense) * 100;
    return CategorySpendingSlice(
      category: e.key,
      amount: e.value,
      percentage: pct,
      color: meta.color,
    );
  }).toList()
    ..sort((a, b) => b.amount.compareTo(a.amount));

  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final last7Days = dailyTotals.entries.map((e) {
    return DailySpendingPoint(
      dayLabel: weekdays[e.key.weekday - 1],
      amount: e.value,
      date: e.key,
    );
  }).toList();

  return PersonalInsightsSummary(
    totalPersonalExpense: totalExpense,
    totalPersonalIncome: totalIncome,
    excludedLentTotal: excludedLent,
    slices: slices,
    last7Days: last7Days,
  );
});
