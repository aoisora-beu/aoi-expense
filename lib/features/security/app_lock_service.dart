import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/database/database_provider.dart';

final appLockEnabledProvider = StreamProvider<bool>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchPreference('app_lock_enabled').map((v) => v == 'true');
});

class AppLockController extends Notifier<bool> {
  static const _uuid = Uuid();
  bool _initialized = false;

  @override
  bool build() {
    ref.listen<AsyncValue<bool>>(appLockEnabledProvider, (prev, next) {
      final enabled = next.asData?.value ?? false;
      if (!_initialized) {
        _initialized = true;
        if (enabled) state = true;
      } else if (!enabled) {
        state = false;
      }
    });
    return false;
  }

  static String hashPin(String pin, String salt) {
    final bytes = utf8.encode('$salt:$pin');
    return sha256.convert(bytes).toString();
  }

  Future<bool> verifyPin(String pin) async {
    final db = ref.read(appDatabaseProvider);
    final salt = await db.watchPreference('app_lock_pin_salt').first;
    final expectedHash = await db.watchPreference('app_lock_pin_hash').first;
    if (salt == null || expectedHash == null) return false;
    return hashPin(pin, salt) == expectedHash;
  }

  Future<bool> unlockWithPin(String pin) async {
    final ok = await verifyPin(pin);
    if (ok) {
      state = false;
    }
    return ok;
  }

  Future<void> enableWithPin(String pin) async {
    final db = ref.read(appDatabaseProvider);
    final salt = _uuid.v4();
    final hash = hashPin(pin, salt);
    await db.setPreference('app_lock_pin_salt', salt);
    await db.setPreference('app_lock_pin_hash', hash);
    await db.setPreference('app_lock_enabled', 'true');
    await db.recordAudit(
      entityType: 'security',
      entityId: 'app_lock',
      action: 'update',
      profileMode: 'shared',
      summary: 'Enabled 4-digit App Lock PIN',
    );
    state = false;
  }

  Future<void> disableLock() async {
    final db = ref.read(appDatabaseProvider);
    await db.setPreference('app_lock_enabled', 'false');
    await db.recordAudit(
      entityType: 'security',
      entityId: 'app_lock',
      action: 'update',
      profileMode: 'shared',
      summary: 'Disabled App Lock PIN',
    );
    state = false;
  }

  void lockNow() {
    final enabled = ref.read(appLockEnabledProvider).asData?.value ?? false;
    if (enabled) {
      state = true;
    }
  }
}

final appLockStateProvider = NotifierProvider<AppLockController, bool>(
  AppLockController.new,
);
