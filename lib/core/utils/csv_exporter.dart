import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database/app_database.dart';

/// Generates RFC-4180 compliant CSV files for transactions and saves them locally.
class CsvExporter {
  static String buildTransactionsCsv(List<Transaction> rows) {
    final buffer = StringBuffer();
    buffer.writeln(
      'id,profile_mode,type,amount,category,payment_method,transaction_date_utc,person_name,is_settled,notes,updated_at_utc',
    );

    for (final tx in rows) {
      final fields = [
        tx.id,
        tx.profileMode,
        tx.type,
        tx.amount.toStringAsFixed(2),
        tx.category,
        tx.paymentMethod,
        tx.transactionDate.toUtc().toIso8601String(),
        tx.personName ?? '',
        tx.isSettled.toString(),
        tx.notes,
        tx.updatedAt.toUtc().toIso8601String(),
      ];
      buffer.writeln(fields.map(_escapeCsv).join(','));
    }

    return buffer.toString();
  }

  static Future<File> exportTransactionsToFile(
    List<Transaction> rows, {
    String? filePrefix,
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final timestamp = DateTime.now()
        .toUtc()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final name = '${filePrefix ?? 'aoi_expense_export'}_$timestamp.csv';
    final file = File(p.join(dir.path, name));
    final csvContent = buildTransactionsCsv(rows);
    await file.writeAsString(csvContent, flush: true);
    return file;
  }

  static String _escapeCsv(String value) {
    final needsQuotes =
        value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r');
    if (!needsQuotes) return value;
    final escaped = value.replaceAll('"', '""');
    return '"$escaped"';
  }
}
