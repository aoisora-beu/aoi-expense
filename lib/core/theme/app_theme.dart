import 'package:flutter/material.dart';

/// Semantic color tokens for financial states (income, expense, lent, borrowed).
class FinanceColors extends ThemeExtension<FinanceColors> {
  const FinanceColors({
    required this.income,
    required this.expense,
    required this.lent,
    required this.borrowed,
    required this.warning,
    required this.cardBorder,
  });

  final Color income;
  final Color expense;
  final Color lent;
  final Color borrowed;
  final Color warning;
  final Color cardBorder;

  static const light = FinanceColors(
    income: Color(0xFF059669),
    expense: Color(0xFFDC2626),
    lent: Color(0xFF0284C7),
    borrowed: Color(0xFFD97706),
    warning: Color(0xFFF59E0B),
    cardBorder: Color(0xFFE2E8F0),
  );

  static const dark = FinanceColors(
    income: Color(0xFF34D399),
    expense: Color(0xFFF87171),
    lent: Color(0xFF38BDF8),
    borrowed: Color(0xFFFBBF24),
    warning: Color(0xFFFBBF24),
    cardBorder: Color(0xFF282E3D),
  );

  @override
  FinanceColors copyWith({
    Color? income,
    Color? expense,
    Color? lent,
    Color? borrowed,
    Color? warning,
    Color? cardBorder,
  }) {
    return FinanceColors(
      income: income ?? this.income,
      expense: expense ?? this.expense,
      lent: lent ?? this.lent,
      borrowed: borrowed ?? this.borrowed,
      warning: warning ?? this.warning,
      cardBorder: cardBorder ?? this.cardBorder,
    );
  }

  @override
  FinanceColors lerp(ThemeExtension<FinanceColors>? other, double t) {
    if (other is! FinanceColors) return this;
    return FinanceColors(
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      lent: Color.lerp(lent, other.lent, t)!,
      borrowed: Color.lerp(borrowed, other.borrowed, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
    );
  }
}

enum AppThemePalette {
  indigo('Indigo', Color(0xFF4F46E5)),
  emerald('Emerald', Color(0xFF059669)),
  ocean('Ocean', Color(0xFF0284C7)),
  sunset('Sunset', Color(0xFFEA580C)),
  rose('Rose', Color(0xFFE11D48)),
  slate('Slate', Color(0xFF475569));

  const AppThemePalette(this.label, this.seedColor);

  final String label;
  final Color seedColor;

  static AppThemePalette fromDb(String? value) =>
      AppThemePalette.values.firstWhere(
        (e) => e.name == value,
        orElse: () => AppThemePalette.indigo,
      );
}

class AppTheme {
  static ThemeData light([AppThemePalette palette = AppThemePalette.indigo]) {
    final scheme = ColorScheme.fromSeed(
      seedColor: palette.seedColor,
      brightness: Brightness.light,
      surface: const Color(0xFFF7F8FC),
    );
    return _baseTheme(scheme, FinanceColors.light).copyWith(
      scaffoldBackgroundColor: const Color(0xFFF4F6FB),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
    );
  }

  static ThemeData dark([AppThemePalette palette = AppThemePalette.indigo]) {
    final scheme = ColorScheme.fromSeed(
      seedColor: palette.seedColor,
      brightness: Brightness.dark,
      surface: const Color(0xFF151821),
    );
    return _baseTheme(scheme, FinanceColors.dark).copyWith(
      scaffoldBackgroundColor: const Color(0xFF0E1017),
      cardTheme: CardThemeData(
        color: const Color(0xFF171B26),
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFF282E3D)),
        ),
      ),
    );
  }

  static ThemeData _baseTheme(ColorScheme scheme, FinanceColors financeColors) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: [financeColors],
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
          letterSpacing: -0.3,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: financeColors.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}

extension ThemeContextX on BuildContext {
  FinanceColors get financeColors =>
      Theme.of(this).extension<FinanceColors>() ?? FinanceColors.light;
}
