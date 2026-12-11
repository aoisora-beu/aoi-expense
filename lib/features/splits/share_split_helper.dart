import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/database/app_database.dart';
import '../../core/database/tables.dart';
import '../../core/utils/formatters.dart';

String buildPersonShareText({
  required String personName,
  required double netUnsettledBalance,
  required List<Transaction> entries,
  required String currencySymbol,
}) {
  final statusLine = netUnsettledBalance > 0
      ? 'Owes me: ${AppFormatters.currency(netUnsettledBalance, symbol: currencySymbol)}'
      : netUnsettledBalance < 0
          ? 'I owe: ${AppFormatters.currency(netUnsettledBalance.abs(), symbol: currencySymbol)}'
          : 'All settled up!';

  final buffer = StringBuffer()
    ..writeln('Aoi Expense • Split Summary with $personName')
    ..writeln('Status: $statusLine');

  final relevant = entries.where((t) => !t.isSettled).toList();
  final listToInclude = relevant.isNotEmpty ? relevant : entries.take(5).toList();

  if (listToInclude.isNotEmpty) {
    buffer.writeln();
    for (final tx in listToInclude) {
      final type = TransactionType.fromDb(tx.type);
      final desc = tx.notes.isNotEmpty ? tx.notes : tx.category;
      buffer.writeln(
        '• ${AppFormatters.shortDate(tx.transactionDate)}: ${type.label} ${AppFormatters.currency(tx.amount, symbol: currencySymbol)} ($desc)',
      );
    }
  }

  return buffer.toString().trim();
}

Future<void> sharePersonSummary(
  BuildContext context, {
  required String personName,
  required double netUnsettledBalance,
  required List<Transaction> entries,
  required String currencySymbol,
}) async {
  final text = buildPersonShareText(
    personName: personName,
    netUnsettledBalance: netUnsettledBalance,
    entries: entries,
    currencySymbol: currencySymbol,
  );

  try {
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject: 'Split Summary with $personName',
      ),
    );
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Copied split summary for $personName to clipboard'),
        ),
      );
    }
  }
}
