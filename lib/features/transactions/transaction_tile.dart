import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/tables.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/category_meta.dart';
import '../../core/utils/formatters.dart';
import '../profile/profile_providers.dart';

class TransactionTile extends ConsumerWidget {
  const TransactionTile({
    super.key,
    required this.transaction,
    required this.currencySymbol,
    this.onTap,
  });

  final Transaction transaction;
  final String currencySymbol;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final type = TransactionType.fromDb(transaction.type);
    final method = PaymentMethod.fromDb(transaction.paymentMethod);
    final customCats =
        ref.watch(customCategoriesProvider).asData?.value ?? const [];
    final catMeta = AppCategories.resolve(
      transaction.category,
      customCategories: customCats,
    );
    final fc = context.financeColors;

    final amountColor = switch (type) {
      TransactionType.income || TransactionType.settlementIn => fc.income,
      TransactionType.expense || TransactionType.settlementOut => fc.expense,
      TransactionType.lent => fc.lent,
      TransactionType.borrowed => fc.borrowed,
    };

    final signedAmount = switch (type) {
      TransactionType.income ||
      TransactionType.borrowed ||
      TransactionType.settlementIn =>
        AppFormatters.currency(
          transaction.amount,
          symbol: currencySymbol,
          signed: true,
        ),
      TransactionType.expense ||
      TransactionType.lent ||
      TransactionType.settlementOut =>
        AppFormatters.currency(
          -transaction.amount,
          symbol: currencySymbol,
        ),
    };

    final subtitleParts = <String>[
      type.label,
      method.label,
      if (transaction.personName != null && transaction.personName!.isNotEmpty)
        transaction.personName!,
      AppFormatters.shortDate(transaction.transactionDate),
    ];

    return ListTile(
      onTap: type.isSettlement ? null : onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: CircleAvatar(
        radius: 22,
        backgroundColor: catMeta.color.withValues(alpha: 0.14),
        child: Icon(catMeta.icon, color: catMeta.color, size: 20),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              transaction.notes.isNotEmpty
                  ? transaction.notes
                  : transaction.category,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          if (type.isIou && transaction.isSettled) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: fc.income.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Settled',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: fc.income,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: Text(
        subtitleParts.join(' • '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall,
      ),
      trailing: Text(
        signedAmount,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 15,
          color: amountColor,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
