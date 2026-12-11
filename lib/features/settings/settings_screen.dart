import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/database_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../profile/profile_providers.dart';
import '../security/app_lock_service.dart';
import '../sync/cloud_sync_service.dart';
import '../sync/tamper_proof_backup.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode =
        ref.watch(themeModeProvider).asData?.value ?? ThemeMode.system;
    final themePalette =
        ref.watch(themePaletteProvider).asData?.value ?? AppThemePalette.indigo;
    final activeProfile = ref.watch(activeProfileProvider).asData?.value;
    final mode = ref.watch(activeProfileModeProvider);
    final currency = ref.watch(activeCurrencyProvider);
    final appLockEnabled =
        ref.watch(appLockEnabledProvider).asData?.value ?? false;
    final syncState = ref.watch(cloudSyncProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Appearance',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SegmentedButton<ThemeMode>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            icon: Icon(Icons.brightness_auto_rounded, size: 16),
                            label: Text('System'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            icon: Icon(Icons.light_mode_rounded, size: 16),
                            label: Text('Light'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            icon: Icon(Icons.dark_mode_rounded, size: 16),
                            label: Text('Dark'),
                          ),
                        ],
                        selected: {themeMode},
                        onSelectionChanged: (sel) {
                          final value = switch (sel.first) {
                            ThemeMode.light => 'light',
                            ThemeMode.dark => 'dark',
                            ThemeMode.system => 'system',
                          };
                          ref
                              .read(appDatabaseProvider)
                              .setPreference('theme_mode', value);
                        },
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Theme Color',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: AppThemePalette.values.map((palette) {
                          final selected = themePalette == palette;
                          return ChoiceChip(
                            avatar: CircleAvatar(
                              radius: 8,
                              backgroundColor: palette.seedColor,
                            ),
                            label: Text(palette.label),
                            selected: selected,
                            onSelected: (_) {
                              ref
                                  .read(appDatabaseProvider)
                                  .setPreference('theme_palette', palette.name);
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Currency & Profile',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Active: ${mode.label}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        children: ['₹', '\$', '€', '£'].map((sym) {
                          return ChoiceChip(
                            label: Text(sym),
                            selected: currency == sym,
                            onSelected: activeProfile == null
                                ? null
                                : (_) {
                                    ref
                                        .read(appDatabaseProvider)
                                        .updateProfileSettings(
                                          profileId: activeProfile.id,
                                          mode: mode,
                                          currencySymbol: sym,
                                        );
                                  },
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.history_rounded),
                      title: const Text(
                        'Audit History',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'View all creates, edits, deletes, settlements & exports',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/audit'),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.upload_file_rounded),
                      title: const Text(
                        'Export Data to External Storage',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Save tamper-proof (.aoibackup) file with HMAC-SHA256 verification',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _handleExternalExport(context, ref),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.download_for_offline_rounded),
                      title: const Text(
                        'Import Data from External Storage',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Verify integrity & merge records from a .aoibackup file',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _handleExternalImport(context, ref),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(Icons.lock_outline_rounded),
                      title: const Text(
                        'App Lock (4-digit PIN)',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        appLockEnabled
                            ? 'Locks on launch and when sent to background'
                            : 'Protect your expense data with a PIN',
                      ),
                      value: appLockEnabled,
                      onChanged: (enable) =>
                          _toggleAppLock(context, ref, enable),
                    ),
                    if (appLockEnabled) ...[
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.password_rounded),
                        title: const Text('Change PIN'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _changePin(context, ref),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.lock_rounded),
                        title: const Text('Lock App Now'),
                        onTap: () =>
                            ref.read(appLockStateProvider.notifier).lockNow(),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.cloud_sync_rounded, color: scheme.primary),
                          const SizedBox(width: 10),
                          Text(
                            'Cloud Sync & Google Account',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        syncState.isSignedIn
                            ? 'Signed in as ${syncState.displayName ?? syncState.email}'
                            : 'Back up and sync your ledger privately using your Google Drive AppData folder.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (syncState.lastSyncUtc != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Last synced: ${AppFormatters.shortDateTime(syncState.lastSyncUtc!)}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                      if (syncState.statusMessage != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          syncState.statusMessage!,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          if (!syncState.isSignedIn)
                            FilledButton.icon(
                              onPressed: syncState.isSyncing
                                  ? null
                                  : () => ref
                                      .read(cloudSyncProvider.notifier)
                                      .signInWithGoogle(),
                              icon: const Icon(Icons.login_rounded, size: 18),
                              label: const Text('Sign in with Google'),
                            )
                          else
                            OutlinedButton.icon(
                              onPressed: syncState.isSyncing
                                  ? null
                                  : () => ref
                                      .read(cloudSyncProvider.notifier)
                                      .signOut(),
                              icon: const Icon(Icons.logout_rounded, size: 18),
                              label: const Text('Sign Out'),
                            ),
                          FilledButton.tonalIcon(
                            onPressed: syncState.isSyncing
                                ? null
                                : () async {
                                    await ref
                                        .read(cloudSyncProvider.notifier)
                                        .syncNow();
                                    if (context.mounted) {
                                      final msg =
                                          ref.read(cloudSyncProvider).statusMessage ??
                                          'Sync complete';
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(content: Text(msg)),
                                      );
                                    }
                                  },
                            icon: syncState.isSyncing
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.sync_rounded, size: 18),
                            label: const Text('Sync Now'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.asset(
                          'assets/icon/app_icon.png',
                          width: 44,
                          height: 44,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Aoi Expense',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              'Version 1.0.0',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Offline-first personal and family expense tracker. All financial records remain stored locally on your device unless you explicitly export a backup or sync with your Google account.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _toggleAppLock(
    BuildContext context,
    WidgetRef ref,
    bool enable,
  ) async {
    if (enable) {
      final pin = await _promptPin(
        context,
        title: 'Set 4-Digit App Lock PIN',
        confirmLabel: 'Enable Lock',
      );
      if (pin != null) {
        await ref.read(appLockStateProvider.notifier).enableWithPin(pin);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('App Lock enabled')),
          );
        }
      }
    } else {
      final pin = await _promptPin(
        context,
        title: 'Enter Current PIN to Disable',
        confirmLabel: 'Disable Lock',
      );
      if (pin != null) {
        final ok = await ref.read(appLockStateProvider.notifier).verifyPin(pin);
        if (ok) {
          await ref.read(appLockStateProvider.notifier).disableLock();
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('App Lock disabled')),
            );
          }
        } else if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Incorrect PIN')),
          );
        }
      }
    }
  }

  Future<void> _changePin(BuildContext context, WidgetRef ref) async {
    final current = await _promptPin(
      context,
      title: 'Enter Current PIN',
      confirmLabel: 'Verify',
    );
    if (current == null) return;
    final ok = await ref.read(appLockStateProvider.notifier).verifyPin(current);
    if (!ok) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Incorrect current PIN')),
        );
      }
      return;
    }
    if (!context.mounted) return;
    final nextPin = await _promptPin(
      context,
      title: 'Enter New 4-Digit PIN',
      confirmLabel: 'Save PIN',
    );
    if (nextPin != null) {
      await ref.read(appLockStateProvider.notifier).enableWithPin(nextPin);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('App Lock PIN updated')),
        );
      }
    }
  }

  Future<String?> _promptPin(
    BuildContext context, {
    required String title,
    required String confirmLabel,
  }) async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();

    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            obscureText: true,
            maxLength: 4,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: '4-digit PIN',
              hintText: '••••',
            ),
            validator: (val) {
              if (val == null || val.length != 4) {
                return 'Enter exactly 4 digits';
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(ctx).pop(controller.text);
              }
            },
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }

  Future<String?> _promptOptionalPassphrase(
    BuildContext context, {
    required String title,
    required String description,
  }) async {
    final controller = TextEditingController();
    return showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(description, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Passphrase (optional)',
                hintText: 'Leave blank for default integrity key',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('__CANCEL__'),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleExternalExport(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final passphrase = await _promptOptionalPassphrase(
      context,
      title: 'Export Tamper-Proof Backup',
      description:
          'Optionally add a passphrase for extra HMAC-SHA256 tamper protection.',
    );
    if (passphrase == '__CANCEL__' || !context.mounted) return;

    try {
      final path = await TamperProofBackup.exportToExternalStorage(
        ref,
        passphrase: passphrase,
      );
      if (context.mounted && path != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Exported tamper-proof backup to $path')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    }
  }

  Future<void> _handleExternalImport(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final passphrase = await _promptOptionalPassphrase(
      context,
      title: 'Import Tamper-Proof Backup',
      description:
          'If this backup was exported with a passphrase, enter it below.',
    );
    if (passphrase == '__CANCEL__' || !context.mounted) return;

    try {
      final merged = await TamperProofBackup.importFromExternalStorage(
        ref,
        passphrase: passphrase,
      );
      if (context.mounted && merged != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Verified & imported $merged records cleanly.'),
          ),
        );
      }
    } on TamperDetectionException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Import failed: $e')),
        );
      }
    }
  }
}
