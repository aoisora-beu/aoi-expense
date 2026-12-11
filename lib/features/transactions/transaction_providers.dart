import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/database_provider.dart';
import '../../core/database/tables.dart';
import '../profile/profile_providers.dart';

class WalletSummary {
  const WalletSummary({
    required this.totalBalance,
    required this.upiBalance,
    required this.cashBalance,
    required this.cardBalance,
    required this.monthlyIncome,
    required this.monthlyExpense,
  });

  final double totalBalance;
  final double upiBalance;
  final double cashBalance;
  final double cardBalance;
  final double monthlyIncome;
  final double monthlyExpense;
}

class StudentCycleStats {
  const StudentCycleStats({
    required this.cycleBudget,
    required this.spentInCycle,
    required this.remainingAllowance,
    required this.remainingDays,
    required this.totalDays,
    required this.dailySafeToSpend,
    required this.spentToday,
    required this.cycleEndDate,
  });

  final double cycleBudget;
  final double spentInCycle;
  final double remainingAllowance;
  final int remainingDays;
  final int totalDays;
  final double dailySafeToSpend;
  final double spentToday;
  final DateTime cycleEndDate;

  double get progress =>
      cycleBudget <= 0 ? 0 : (spentInCycle / cycleBudget).clamp(0.0, 1.0);
  bool get isOverspent => remainingAllowance < 0;
}

class FamilyCategoryStatus {
  const FamilyCategoryStatus({
    required this.budget,
    required this.spentThisMonth,
  });

  final CategoryBudget budget;
  final double spentThisMonth;

  double get remaining => budget.monthlyLimit - spentThisMonth;
  double get ratio => budget.monthlyLimit <= 0
      ? 0
      : (spentThisMonth / budget.monthlyLimit);
  bool get isOverBudget => spentThisMonth > budget.monthlyLimit;
  bool get isNearLimit => !isOverBudget && ratio >= 0.8;
}

final profileTransactionsProvider = StreamProvider<List<Transaction>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final mode = ref.watch(activeProfileModeProvider);
  return db.watchTransactionsForProfile(mode);
});

final walletSummaryProvider = Provider<WalletSummary>((ref) {
  final txs = ref.watch(profileTransactionsProvider).asData?.value ?? const [];
  final nowLocal = DateTime.now();

  double upi = 0;
  double cash = 0;
  double card = 0;
  double monthlyIncome = 0;
  double monthlyExpense = 0;

  for (final tx in txs) {
    final type = TransactionType.fromDb(tx.type);
    final method = PaymentMethod.fromDb(tx.paymentMethod);

    final delta = switch (type) {
      TransactionType.income ||
      TransactionType.borrowed ||
      TransactionType.settlementIn => tx.amount,
      TransactionType.expense ||
      TransactionType.lent ||
      TransactionType.settlementOut => -tx.amount,
    };

    switch (method) {
      case PaymentMethod.upi:
        upi += delta;
      case PaymentMethod.cash:
        cash += delta;
      case PaymentMethod.card:
        card += delta;
    }

    final localDate = tx.transactionDate.toLocal();
    if (localDate.year == nowLocal.year && localDate.month == nowLocal.month) {
      if (type == TransactionType.income) {
        monthlyIncome += tx.amount;
      } else if (type == TransactionType.expense) {
        monthlyExpense += tx.amount;
      }
    }
  }

  return WalletSummary(
    totalBalance: upi + cash + card,
    upiBalance: upi,
    cashBalance: cash,
    cardBalance: card,
    monthlyIncome: monthlyIncome,
    monthlyExpense: monthlyExpense,
  );
});

final studentCycleStatsProvider = Provider<StudentCycleStats>((ref) {
  final profile = ref.watch(activeProfileProvider).asData?.value;
  final txs = ref.watch(profileTransactionsProvider).asData?.value ?? const [];

  final now = DateTime.now();
  final todayStart = DateTime(now.year, now.month, now.day);
  final cycleStart = (profile?.cycleStartDate ?? DateTime.utc(now.year, now.month, 1))
      .toLocal();
  final cycleStartDay = DateTime(
    cycleStart.year,
    cycleStart.month,
    cycleStart.day,
  );
  final totalDays = (profile?.cycleDays ?? 30).clamp(1, 365);
  final cycleEndDay = cycleStartDay.add(Duration(days: totalDays));
  final cycleBudget = profile?.cycleBudget ?? 12000.0;

  double spentInCycle = 0;
  double spentToday = 0;

  for (final tx in txs) {
    final type = TransactionType.fromDb(tx.type);
    if (type != TransactionType.expense) continue;

    final localDate = tx.transactionDate.toLocal();
    final txDay = DateTime(localDate.year, localDate.month, localDate.day);

    if (!txDay.isBefore(cycleStartDay) && txDay.isBefore(cycleEndDay)) {
      spentInCycle += tx.amount;
    }
    if (txDay == todayStart) {
      spentToday += tx.amount;
    }
  }

  final remainingDays = cycleEndDay.difference(todayStart).inDays.clamp(1, totalDays);
  final remainingAllowance = cycleBudget - spentInCycle;
  final dailySafe = remainingAllowance <= 0
      ? 0.0
      : remainingAllowance / remainingDays;

  return StudentCycleStats(
    cycleBudget: cycleBudget,
    spentInCycle: spentInCycle,
    remainingAllowance: remainingAllowance,
    remainingDays: remainingDays,
    totalDays: totalDays,
    dailySafeToSpend: dailySafe,
    spentToday: spentToday,
    cycleEndDate: cycleEndDay,
  );
});

final familyBudgetStatusesProvider = Provider<List<FamilyCategoryStatus>>((ref) {
  final budgets = ref.watch(categoryBudgetsProvider).asData?.value ?? const [];
  final txs = ref.watch(profileTransactionsProvider).asData?.value ?? const [];
  final now = DateTime.now();

  final spentByCategory = <String, double>{};
  for (final tx in txs) {
    final type = TransactionType.fromDb(tx.type);
    if (type != TransactionType.expense) continue;
    final local = tx.transactionDate.toLocal();
    if (local.year == now.year && local.month == now.month) {
      final key = tx.category.toLowerCase();
      spentByCategory[key] = (spentByCategory[key] ?? 0) + tx.amount;
    }
  }

  return budgets
      .map(
        (b) => FamilyCategoryStatus(
          budget: b,
          spentThisMonth: spentByCategory[b.category.toLowerCase()] ?? 0.0,
        ),
      )
      .toList();
});
