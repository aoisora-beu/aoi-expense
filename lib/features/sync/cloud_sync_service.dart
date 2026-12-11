import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/database/app_database.dart';
import '../../core/database/database_provider.dart';

class SyncAccountState {
  const SyncAccountState({
    this.email,
    this.displayName,
    this.serverClientId,
    this.lastSyncUtc,
    this.isSyncing = false,
    this.statusMessage,
  });

  final String? email;
  final String? displayName;
  final String? serverClientId;
  final DateTime? lastSyncUtc;
  final bool isSyncing;
  final String? statusMessage;

  bool get isSignedIn => email != null && email!.isNotEmpty;
  bool get hasServerClientId =>
      serverClientId != null && serverClientId!.trim().isNotEmpty;

  SyncAccountState copyWith({
    String? email,
    String? displayName,
    String? serverClientId,
    DateTime? lastSyncUtc,
    bool? isSyncing,
    String? statusMessage,
    bool clearAccount = false,
    bool clearStatus = false,
  }) {
    return SyncAccountState(
      email: clearAccount ? null : (email ?? this.email),
      displayName: clearAccount ? null : (displayName ?? this.displayName),
      serverClientId: serverClientId ?? this.serverClientId,
      lastSyncUtc: lastSyncUtc ?? this.lastSyncUtc,
      isSyncing: isSyncing ?? this.isSyncing,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
    );
  }
}

class CloudSyncController extends Notifier<SyncAccountState> {
  static const _driveAppDataScope =
      'https://www.googleapis.com/auth/drive.appdata';
  static const _syncFileName = 'aoi_expense_sync.json';
  static const _envServerClientId = String.fromEnvironment(
  'GOOGLE_SERVER_CLIENT_ID',
  );

  bool _googleInitialized = false;
  GoogleSignInAccount? _currentAccount;

  bool get _supportsGoogleSignIn =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  SyncAccountState build() {
    _restorePersistedState();
    return SyncAccountState(
      serverClientId: _envServerClientId.isEmpty ? null : _envServerClientId,
    );
  }

  Future<void> _ensureGoogleInitialized() async {
    if (_googleInitialized) return;
    final clientId = state.serverClientId?.trim();
    await GoogleSignIn.instance.initialize(
      serverClientId: (clientId != null && clientId.isNotEmpty)
          ? clientId
          : null,
    );
    _googleInitialized = true;
  }

  Future<void> setServerClientId(String clientId) async {
    final trimmed = clientId.trim();
    final db = ref.read(appDatabaseProvider);
    await db.setPreference('google_server_client_id', trimmed);
    _googleInitialized = false;
    state = state.copyWith(
      serverClientId: trimmed,
      statusMessage: trimmed.isNotEmpty
          ? 'Saved Web Client ID. You can now tap Sign in with Google.'
          : 'Cleared Web Client ID.',
    );
  }

  Future<void> _restorePersistedState() async {
    final db = ref.read(appDatabaseProvider);
    final email = await db.watchPreference('sync_account_email').first;
    if (!ref.mounted) return;
    final name = await db.watchPreference('sync_account_name').first;
    if (!ref.mounted) return;
    final savedClientId =
        await db.watchPreference('google_server_client_id').first;
    if (!ref.mounted) return;
    final lastSyncRaw = await db.watchPreference('last_sync_utc').first;
    if (!ref.mounted) return;
    final lastSync = lastSyncRaw != null
        ? DateTime.tryParse(lastSyncRaw)
        : null;

    final effectiveClientId =
        (savedClientId != null && savedClientId.trim().isNotEmpty)
            ? savedClientId.trim()
            : (_envServerClientId.isEmpty ? null : _envServerClientId);

    state = state.copyWith(
      email: email,
      displayName: name,
      serverClientId: effectiveClientId,
      lastSyncUtc: lastSync,
    );

    if (_supportsGoogleSignIn &&
        email != null &&
        email.isNotEmpty &&
        (!Platform.isAndroid || (effectiveClientId != null && effectiveClientId.isNotEmpty))) {
      try {
        await _ensureGoogleInitialized();
        final future = GoogleSignIn.instance.attemptLightweightAuthentication();
        if (future != null) {
          _currentAccount = await future;
        }
      } catch (_) {
        // Ignore silent restore errors when OAuth is not configured yet.
      }
    }
  }

  Future<void> signInWithGoogle() async {
    if (!_supportsGoogleSignIn) {
      state = state.copyWith(
        statusMessage: 'Google Sign-In is available on Android/iOS builds.',
      );
      return;
    }

    state = state.copyWith(isSyncing: true, clearStatus: true);
    try {
      await _ensureGoogleInitialized();
      final account = await GoogleSignIn.instance.authenticate(
        scopeHint: const [_driveAppDataScope],
      );
      _currentAccount = account;

      await account.authorizationClient.authorizationHeaders(
        const [_driveAppDataScope],
        promptIfNecessary: true,
      );

      final db = ref.read(appDatabaseProvider);
      await db.setPreference('sync_account_email', account.email);
      await db.setPreference(
        'sync_account_name',
        account.displayName ?? account.email,
      );
      await db.recordAudit(
        entityType: 'sync',
        entityId: account.email,
        action: 'google_signin',
        profileMode: 'shared',
        summary: 'Signed in with Google (${account.email})',
      );

      state = state.copyWith(
        email: account.email,
        displayName: account.displayName ?? account.email,
        isSyncing: false,
        statusMessage: 'Connected as ${account.email}',
      );
    } catch (e) {
      state = state.copyWith(
        isSyncing: false,
        statusMessage:
            'Google Sign-In failed ($e). Verify your Web Client ID + Android OAuth Client ID (SHA-1) in Google Cloud Console.',
      );
    }
  }

  Future<void> signOut() async {
    if (_supportsGoogleSignIn && _googleInitialized) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    _currentAccount = null;
    final db = ref.read(appDatabaseProvider);
    final prevEmail = state.email ?? 'unknown';
    await db.setPreference('sync_account_email', '');
    await db.setPreference('sync_account_name', '');
    await db.recordAudit(
      entityType: 'sync',
      entityId: prevEmail,
      action: 'google_signout',
      profileMode: 'shared',
      summary: 'Signed out of Google Sync ($prevEmail)',
    );
    state = state.copyWith(
      clearAccount: true,
      statusMessage: 'Signed out',
    );
  }

  /// Builds a syncable JSON snapshot containing all UUID-keyed records with
  /// UTC `updatedAt` timestamps and `isDeleted` flags for LWW multi-device sync.
  Future<Map<String, dynamic>> buildSyncPayload() async {
    final db = ref.read(appDatabaseProvider);
    final profiles = await db.select(db.appProfiles).get();
    final budgets = await db.select(db.categoryBudgets).get();
    final customCats = await db.select(db.customCategories).get();
    final contactsList = await db.select(db.contacts).get();
    final messages = await db.select(db.contactMessages).get();
    final txs = await db.select(db.transactions).get();

    return {
      'schemaVersion': db.schemaVersion,
      'exportedAtUtc': DateTime.now().toUtc().toIso8601String(),
      'accountEmail': state.email,
      'profiles': profiles
          .map(
            (p) => {
              'id': p.id,
              'mode': p.mode,
              'displayName': p.displayName,
              'currencySymbol': p.currencySymbol,
              'cycleBudget': p.cycleBudget,
              'cycleStartDate': p.cycleStartDate.toUtc().toIso8601String(),
              'cycleDays': p.cycleDays,
              'isActive': p.isActive,
              'createdAt': p.createdAt.toUtc().toIso8601String(),
              'updatedAt': p.updatedAt.toUtc().toIso8601String(),
              'isDeleted': p.isDeleted,
            },
          )
          .toList(),
      'categoryBudgets': budgets
          .map(
            (b) => {
              'id': b.id,
              'profileMode': b.profileMode,
              'category': b.category,
              'monthlyLimit': b.monthlyLimit,
              'colorHex': b.colorHex,
              'iconName': b.iconName,
              'createdAt': b.createdAt.toUtc().toIso8601String(),
              'updatedAt': b.updatedAt.toUtc().toIso8601String(),
              'isDeleted': b.isDeleted,
            },
          )
          .toList(),
      'customCategories': customCats
          .map(
            (c) => {
              'id': c.id,
              'profileMode': c.profileMode,
              'transactionType': c.transactionType,
              'name': c.name,
              'colorHex': c.colorHex,
              'iconName': c.iconName,
              'createdAt': c.createdAt.toUtc().toIso8601String(),
              'updatedAt': c.updatedAt.toUtc().toIso8601String(),
              'isDeleted': c.isDeleted,
            },
          )
          .toList(),
      'contacts': contactsList
          .map(
            (c) => {
              'id': c.id,
              'name': c.name,
              'phone': c.phone,
              'email': c.email,
              'relationship': c.relationship,
              'notes': c.notes,
              'createdAt': c.createdAt.toUtc().toIso8601String(),
              'updatedAt': c.updatedAt.toUtc().toIso8601String(),
              'isDeleted': c.isDeleted,
            },
          )
          .toList(),
      'contactMessages': messages
          .map(
            (m) => {
              'id': m.id,
              'profileMode': m.profileMode,
              'personName': m.personName,
              'message': m.message,
              'createdAt': m.createdAt.toUtc().toIso8601String(),
              'updatedAt': m.updatedAt.toUtc().toIso8601String(),
              'isDeleted': m.isDeleted,
            },
          )
          .toList(),
      'transactions': txs
          .map(
            (t) => {
              'id': t.id,
              'profileMode': t.profileMode,
              'type': t.type,
              'amount': t.amount,
              'category': t.category,
              'paymentMethod': t.paymentMethod,
              'transactionDate': t.transactionDate.toUtc().toIso8601String(),
              'notes': t.notes,
              'personName': t.personName,
              'isSettled': t.isSettled,
              'settledAt': t.settledAt?.toUtc().toIso8601String(),
              'settlementGroupId': t.settlementGroupId,
              'splitGroupId': t.splitGroupId,
              'createdAt': t.createdAt.toUtc().toIso8601String(),
              'updatedAt': t.updatedAt.toUtc().toIso8601String(),
              'isDeleted': t.isDeleted,
            },
          )
          .toList(),
    };
  }

  /// Merges an incoming sync payload across all tables using Last-Write-Wins (LWW) on UTC `updatedAt`.
  Future<int> mergeSyncPayload(Map<String, dynamic> payload) async {
    final db = ref.read(appDatabaseProvider);
    int mergedCount = 0;

    await db.transaction(() async {
      final rawBudgets = (payload['categoryBudgets'] as List?) ?? const [];
      for (final item in rawBudgets.cast<Map<String, dynamic>>()) {
        final id = item['id'] as String;
        final incomingUpdated = DateTime.parse(item['updatedAt'] as String).toUtc();
        final existing = await (db.select(
          db.categoryBudgets,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (existing == null || incomingUpdated.isAfter(existing.updatedAt.toUtc())) {
          await db.into(db.categoryBudgets).insertOnConflictUpdate(
            CategoryBudgetsCompanion.insert(
              id: id,
              profileMode: item['profileMode'] as String,
              category: item['category'] as String,
              monthlyLimit: (item['monthlyLimit'] as num).toDouble(),
              colorHex: item['colorHex'] as int,
              iconName: item['iconName'] as String,
              createdAt: DateTime.parse(item['createdAt'] as String).toUtc(),
              updatedAt: incomingUpdated,
              isDeleted: Value((item['isDeleted'] as bool?) ?? false),
            ),
          );
          mergedCount++;
        }
      }

      final rawCats = (payload['customCategories'] as List?) ?? const [];
      for (final item in rawCats.cast<Map<String, dynamic>>()) {
        final id = item['id'] as String;
        final incomingUpdated = DateTime.parse(item['updatedAt'] as String).toUtc();
        final existing = await (db.select(
          db.customCategories,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (existing == null || incomingUpdated.isAfter(existing.updatedAt.toUtc())) {
          await db.into(db.customCategories).insertOnConflictUpdate(
            CustomCategoriesCompanion.insert(
              id: id,
              profileMode: item['profileMode'] as String,
              transactionType: item['transactionType'] as String,
              name: item['name'] as String,
              colorHex: item['colorHex'] as int,
              iconName: item['iconName'] as String,
              createdAt: DateTime.parse(item['createdAt'] as String).toUtc(),
              updatedAt: incomingUpdated,
              isDeleted: Value((item['isDeleted'] as bool?) ?? false),
            ),
          );
          mergedCount++;
        }
      }

      final rawContacts = (payload['contacts'] as List?) ?? const [];
      for (final item in rawContacts.cast<Map<String, dynamic>>()) {
        final id = item['id'] as String;
        final incomingUpdated = DateTime.parse(item['updatedAt'] as String).toUtc();
        final existing = await (db.select(
          db.contacts,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (existing == null || incomingUpdated.isAfter(existing.updatedAt.toUtc())) {
          await db.into(db.contacts).insertOnConflictUpdate(
            ContactsCompanion.insert(
              id: id,
              name: item['name'] as String,
              phone: Value((item['phone'] as String?) ?? ''),
              email: Value((item['email'] as String?) ?? ''),
              relationship: Value((item['relationship'] as String?) ?? 'Friend'),
              notes: Value((item['notes'] as String?) ?? ''),
              createdAt: DateTime.parse(item['createdAt'] as String).toUtc(),
              updatedAt: incomingUpdated,
              isDeleted: Value((item['isDeleted'] as bool?) ?? false),
            ),
          );
          mergedCount++;
        }
      }

      final rawMessages = (payload['contactMessages'] as List?) ?? const [];
      for (final item in rawMessages.cast<Map<String, dynamic>>()) {
        final id = item['id'] as String;
        final incomingUpdated = DateTime.parse(item['updatedAt'] as String).toUtc();
        final existing = await (db.select(
          db.contactMessages,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (existing == null || incomingUpdated.isAfter(existing.updatedAt.toUtc())) {
          await db.into(db.contactMessages).insertOnConflictUpdate(
            ContactMessagesCompanion.insert(
              id: id,
              profileMode: item['profileMode'] as String,
              personName: item['personName'] as String,
              message: item['message'] as String,
              createdAt: DateTime.parse(item['createdAt'] as String).toUtc(),
              updatedAt: incomingUpdated,
              isDeleted: Value((item['isDeleted'] as bool?) ?? false),
            ),
          );
          mergedCount++;
        }
      }

      final rawTxs = (payload['transactions'] as List?) ?? const [];
      for (final item in rawTxs.cast<Map<String, dynamic>>()) {
        final id = item['id'] as String;
        final incomingUpdated = DateTime.parse(
          item['updatedAt'] as String,
        ).toUtc();
        final existing = await (db.select(
          db.transactions,
        )..where((t) => t.id.equals(id))).getSingleOrNull();

        if (existing == null ||
            incomingUpdated.isAfter(existing.updatedAt.toUtc())) {
          await db.into(db.transactions).insertOnConflictUpdate(
            TransactionsCompanion.insert(
              id: id,
              profileMode: item['profileMode'] as String,
              type: item['type'] as String,
              amount: (item['amount'] as num).toDouble(),
              category: item['category'] as String,
              paymentMethod: item['paymentMethod'] as String,
              transactionDate: DateTime.parse(
                item['transactionDate'] as String,
              ).toUtc(),
              notes: Value((item['notes'] as String?) ?? ''),
              personName: Value(item['personName'] as String?),
              isSettled: Value((item['isSettled'] as bool?) ?? false),
              settledAt: Value(
                item['settledAt'] != null
                    ? DateTime.parse(item['settledAt'] as String).toUtc()
                    : null,
              ),
              settlementGroupId: Value(item['settlementGroupId'] as String?),
              splitGroupId: Value(item['splitGroupId'] as String?),
              createdAt: DateTime.parse(item['createdAt'] as String).toUtc(),
              updatedAt: incomingUpdated,
              isDeleted: Value((item['isDeleted'] as bool?) ?? false),
            ),
          );
          mergedCount++;
        }
      }
    });

    return mergedCount;
  }

  /// Syncs with Google Drive `appDataFolder` when signed in on mobile,
  /// and saves a local sync snapshot.
  Future<void> syncNow() async {
    state = state.copyWith(isSyncing: true, clearStatus: true);
    try {
      int mergedRemoteCount = 0;
      bool syncedToDrive = false;

      if (_supportsGoogleSignIn && _currentAccount != null) {
        final headers = await _currentAccount!.authorizationClient
            .authorizationHeaders(
              const [_driveAppDataScope],
              promptIfNecessary: true,
            );
        if (headers != null) {
          final remoteFileId = await _findDriveSyncFileId(headers);
          if (remoteFileId != null) {
            final remotePayload = await _downloadDriveSyncFile(
              remoteFileId,
              headers,
            );
            if (remotePayload != null) {
              mergedRemoteCount = await mergeSyncPayload(remotePayload);
            }
          }

          final mergedPayload = await buildSyncPayload();
          final jsonBody = jsonEncode(mergedPayload);
          if (remoteFileId != null) {
            await _updateDriveSyncFile(remoteFileId, jsonBody, headers);
          } else {
            await _createDriveSyncFile(jsonBody, headers);
          }
          syncedToDrive = true;
        }
      }

      final payload = await buildSyncPayload();
      final dir = await getApplicationDocumentsDirectory();
      final file = File(p.join(dir.path, 'aoi_expense_sync_snapshot.json'));
      await file.writeAsString(jsonEncode(payload), flush: true);

      final nowUtc = DateTime.now().toUtc();
      final db = ref.read(appDatabaseProvider);
      await db.setPreference('last_sync_utc', nowUtc.toIso8601String());
      await db.recordAudit(
        entityType: 'sync',
        entityId: syncedToDrive ? 'google_drive_appdata' : file.path,
        action: 'sync_now',
        profileMode: 'shared',
        summary: syncedToDrive
            ? 'Synced with Google Drive (merged $mergedRemoteCount remote updates)'
            : 'Saved local sync snapshot (${(payload['transactions'] as List).length} transactions)',
      );

      state = state.copyWith(
        lastSyncUtc: nowUtc,
        isSyncing: false,
        statusMessage: syncedToDrive
            ? 'Synced with Google Drive (merged $mergedRemoteCount updates)'
            : state.isSignedIn
                ? 'Re-sign in with Google to refresh Drive token'
                : 'Sign in with Google on Android to sync to Google Drive',
      );
    } catch (e) {
      state = state.copyWith(
        isSyncing: false,
        statusMessage: 'Sync failed: $e',
      );
    }
  }

  Future<String?> _findDriveSyncFileId(Map<String, String> headers) async {
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'spaces': 'appDataFolder',
      'q': "name = '$_syncFileName' and trashed = false",
      'fields': 'files(id,modifiedTime)',
    });
    final res = await http.get(uri, headers: headers);
    if (res.statusCode != 200) {
      throw HttpException('Drive list failed (${res.statusCode}): ${res.body}');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final files = (data['files'] as List?) ?? const [];
    if (files.isEmpty) return null;
    return (files.first as Map<String, dynamic>)['id'] as String?;
  }

  Future<Map<String, dynamic>?> _downloadDriveSyncFile(
    String fileId,
    Map<String, String> headers,
  ) async {
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files/$fileId', {
      'alt': 'media',
    });
    final res = await http.get(uri, headers: headers);
    if (res.statusCode != 200) return null;
    final decoded = jsonDecode(res.body);
    return decoded is Map<String, dynamic> ? decoded : null;
  }

  Future<void> _updateDriveSyncFile(
    String fileId,
    String jsonBody,
    Map<String, String> headers,
  ) async {
    final uri = Uri.https(
      'www.googleapis.com',
      '/upload/drive/v3/files/$fileId',
      {'uploadType': 'media'},
    );
    final res = await http.patch(
      uri,
      headers: {...headers, 'Content-Type': 'application/json'},
      body: jsonBody,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('Drive upload failed (${res.statusCode})');
    }
  }

  Future<void> _createDriveSyncFile(
    String jsonBody,
    Map<String, String> headers,
  ) async {
    const boundary = 'aoi_expense_sync_boundary';
    final metadata = jsonEncode({
      'name': _syncFileName,
      'parents': ['appDataFolder'],
    });
    final body =
        '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$metadata\r\n'
        '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$jsonBody\r\n'
        '--$boundary--';

    final uri = Uri.https('www.googleapis.com', '/upload/drive/v3/files', {
      'uploadType': 'multipart',
    });
    final res = await http.post(
      uri,
      headers: {
        ...headers,
        'Content-Type': 'multipart/related; boundary=$boundary',
      },
      body: body,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('Drive create failed (${res.statusCode})');
    }
  }
}

final cloudSyncProvider =
    NotifierProvider<CloudSyncController, SyncAccountState>(
      CloudSyncController.new,
    );
