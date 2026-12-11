import 'package:intl/intl.dart';

class AppFormatters {
  static String currency(double amount, {String symbol = '₹', bool signed = false}) {
    final abs = amount.abs();
    final hasDecimals = (abs - abs.truncateToDouble()).abs() > 0.005;
    final formatter = NumberFormat.currency(
      locale: 'en_IN',
      symbol: symbol,
      decimalDigits: hasDecimals ? 2 : 0,
    );
    final formatted = formatter.format(abs);
    if (amount < 0) return '-$formatted';
    if (signed && amount > 0) return '+$formatted';
    return formatted;
  }

  static String shortDate(DateTime date) {
    final local = date.toLocal();
    return DateFormat('dd MMM yyyy').format(local);
  }

  static String shortDateTime(DateTime date) {
    final local = date.toLocal();
    return DateFormat('dd MMM, hh:mm a').format(local);
  }

  static String monthYear(DateTime date) {
    final local = date.toLocal();
    return DateFormat('MMMM yyyy').format(local);
  }
}
