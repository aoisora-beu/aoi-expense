import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/database_provider.dart';
import '../../core/database/tables.dart';
import '../../core/theme/app_theme.dart';

final activeProfileProvider = StreamProvider<AppProfile?>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchActiveProfile();
});

final allProfilesProvider = StreamProvider<List<AppProfile>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchAllProfiles();
});

final activeProfileModeProvider = Provider<ProfileMode>((ref) {
  final profile = ref.watch(activeProfileProvider).asData?.value;
  if (profile == null) return ProfileMode.student;
  return ProfileMode.fromDb(profile.mode);
});

final activeCurrencyProvider = Provider<String>((ref) {
  final profile = ref.watch(activeProfileProvider).asData?.value;
  return profile?.currencySymbol ?? '₹';
});

final categoryBudgetsProvider = StreamProvider<List<CategoryBudget>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final mode = ref.watch(activeProfileModeProvider);
  return db.watchBudgetsForProfile(mode);
});

final customCategoriesProvider = StreamProvider<List<CustomCategory>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final mode = ref.watch(activeProfileModeProvider);
  return db.watchCustomCategories(mode);
});

final themeModeProvider = StreamProvider<ThemeMode>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchPreference('theme_mode').map((value) {
    return switch (value) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  });
});

final themePaletteProvider = StreamProvider<AppThemePalette>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db
      .watchPreference('theme_palette')
      .map(AppThemePalette.fromDb);
});
