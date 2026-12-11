import 'package:flutter/material.dart';

import '../database/app_database.dart';
import '../database/tables.dart';

class CategoryMeta {
  const CategoryMeta(this.name, this.icon, this.color);

  final String name;
  final IconData icon;
  final Color color;
}

class AppCategories {
  static const Map<String, IconData> iconByName = {
    'shopping_basket': Icons.shopping_basket_rounded,
    'home': Icons.home_rounded,
    'bolt': Icons.bolt_rounded,
    'savings': Icons.savings_rounded,
    'directions_car': Icons.directions_car_rounded,
    'directions_bus': Icons.directions_bus_rounded,
    'medical_services': Icons.medical_services_rounded,
    'restaurant': Icons.restaurant_rounded,
    'menu_book': Icons.menu_book_rounded,
    'celebration': Icons.celebration_rounded,
    'subscriptions': Icons.subscriptions_rounded,
    'pets': Icons.pets_rounded,
    'fitness_center': Icons.fitness_center_rounded,
    'sports_esports': Icons.sports_esports_rounded,
    'flight': Icons.flight_rounded,
    'shopping_bag': Icons.shopping_bag_rounded,
    'coffee': Icons.coffee_rounded,
    'work': Icons.work_rounded,
    'category': Icons.category_rounded,
  };

  static const List<Color> selectableColors = [
    Color(0xFF4F46E5),
    Color(0xFF10B981),
    Color(0xFFF97316),
    Color(0xFF0EA5E9),
    Color(0xFFEC4899),
    Color(0xFF8B5CF6),
    Color(0xFFF59E0B),
    Color(0xFFEF4444),
    Color(0xFF14B8A6),
    Color(0xFF64748B),
  ];

  static const List<CategoryMeta> studentExpense = [
    CategoryMeta('Food & Canteen', Icons.restaurant_rounded, Color(0xFFF97316)),
    CategoryMeta('Transport', Icons.directions_bus_rounded, Color(0xFF8B5CF6)),
    CategoryMeta('Books & Study', Icons.menu_book_rounded, Color(0xFF0EA5E9)),
    CategoryMeta('Hangouts', Icons.celebration_rounded, Color(0xFFEC4899)),
    CategoryMeta(
      'Subscriptions',
      Icons.subscriptions_rounded,
      Color(0xFF6366F1),
    ),
    CategoryMeta('Other', Icons.category_rounded, Color(0xFF64748B)),
  ];

  static const List<CategoryMeta> familyExpense = [
    CategoryMeta(
      'Groceries',
      Icons.shopping_basket_rounded,
      Color(0xFF10B981),
    ),
    CategoryMeta('Rent', Icons.home_rounded, Color(0xFF6366F1)),
    CategoryMeta('Utilities', Icons.bolt_rounded, Color(0xFFF59E0B)),
    CategoryMeta('Savings', Icons.savings_rounded, Color(0xFF0EA5E9)),
    CategoryMeta('Transport', Icons.directions_car_rounded, Color(0xFF8B5CF6)),
    CategoryMeta(
      'Healthcare',
      Icons.medical_services_rounded,
      Color(0xFFEF4444),
    ),
    CategoryMeta('Dining', Icons.restaurant_rounded, Color(0xFFEC4899)),
    CategoryMeta('Other', Icons.category_rounded, Color(0xFF64748B)),
  ];

  static const List<CategoryMeta> income = [
    CategoryMeta(
      'Allowance',
      Icons.account_balance_wallet_rounded,
      Color(0xFF10B981),
    ),
    CategoryMeta('Salary', Icons.work_rounded, Color(0xFF059669)),
    CategoryMeta('Freelance', Icons.laptop_mac_rounded, Color(0xFF0EA5E9)),
    CategoryMeta('Refund', Icons.replay_rounded, Color(0xFF6366F1)),
    CategoryMeta('Gift', Icons.card_giftcard_rounded, Color(0xFFEC4899)),
    CategoryMeta('Other', Icons.category_rounded, Color(0xFF64748B)),
  ];

  static const List<CategoryMeta> iou = [
    CategoryMeta('Split Hangout', Icons.groups_rounded, Color(0xFF0284C7)),
    CategoryMeta('Food Split', Icons.fastfood_rounded, Color(0xFFF97316)),
    CategoryMeta('Travel Split', Icons.commute_rounded, Color(0xFF8B5CF6)),
    CategoryMeta('Emergency', Icons.handshake_rounded, Color(0xFFF59E0B)),
    CategoryMeta('Other', Icons.category_rounded, Color(0xFF64748B)),
  ];

  static List<CategoryMeta> forType(ProfileMode mode, TransactionType type) {
    return switch (type) {
      TransactionType.expense =>
        mode == ProfileMode.student ? studentExpense : familyExpense,
      TransactionType.income => income,
      TransactionType.lent || TransactionType.borrowed => iou,
      TransactionType.settlementIn || TransactionType.settlementOut => const [
        CategoryMeta('Settlement', Icons.handshake_rounded, Color(0xFF10B981)),
      ],
    };
  }

  /// Merges built-in categories with user-created [customCategories] for [type].
  static List<CategoryMeta> mergedForType(
    ProfileMode mode,
    TransactionType type,
    List<CustomCategory> customCategories,
  ) {
    final base = forType(mode, type);
    final seen = base.map((c) => c.name.toLowerCase()).toSet();
    final extras = <CategoryMeta>[];

    for (final custom in customCategories) {
      final matchesType = type.isIou
          ? (custom.transactionType == TransactionType.lent.dbValue ||
              custom.transactionType == TransactionType.borrowed.dbValue)
          : custom.transactionType == type.dbValue;
      if (!matchesType) continue;
      if (seen.add(custom.name.toLowerCase())) {
        extras.add(
          CategoryMeta(
            custom.name,
            iconByName[custom.iconName] ?? Icons.category_rounded,
            Color(custom.colorHex),
          ),
        );
      }
    }

    return [...base, ...extras];
  }

  static CategoryMeta resolve(
    String categoryName, {
    List<CustomCategory> customCategories = const [],
  }) {
    for (final custom in customCategories) {
      if (custom.name.toLowerCase() == categoryName.toLowerCase()) {
        return CategoryMeta(
          custom.name,
          iconByName[custom.iconName] ?? Icons.category_rounded,
          Color(custom.colorHex),
        );
      }
    }
    final all = [
      ...studentExpense,
      ...familyExpense,
      ...income,
      ...iou,
      const CategoryMeta(
        'Settlement',
        Icons.handshake_rounded,
        Color(0xFF10B981),
      ),
    ];
    for (final item in all) {
      if (item.name.toLowerCase() == categoryName.toLowerCase()) {
        return item;
      }
    }
    return CategoryMeta(
      categoryName,
      Icons.receipt_long_rounded,
      const Color(0xFF64748B),
    );
  }
}
