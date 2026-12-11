import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/database/database_provider.dart';
import 'cloud_sync_service.dart';

class TamperDetectionException implements Exception {
  TamperDetectionException(this.message);
  final String message;

  @override
  String toString() => message;
}

class TamperProofBackup {
  static const _formatVersion = 'aoi_expense_tamper_proof_v1';
  static const _appIntegritySecret = 'aoi_expense_offline_integrity_key_v1';

  static List<int> _deriveKey({String? passphrase}) {
    final trimmed = passphrase?.trim() ?? '';
    final material = trimmed.isNotEmpty
        ? '$_appIntegritySecret::$trimmed'
        : _appIntegritySecret;
    return sha256.convert(utf8.encode(material)).bytes;
  }

  static String _computeHmac(String payloadJson, {String? passphrase}) {
    final key = _deriveKey(passphrase: passphrase);
    final hmac = Hmac(sha256, key);
    return hmac.convert(utf8.encode(payloadJson)).toString();
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Wraps [payload] in a tamper-proof JSON envelope signed with HMAC-SHA256.
  static String createSignedEnvelope(
    Map<String, dynamic> payload, {
    String? passphrase,
  }) {
    final payloadJson = jsonEncode(payload);
    final hasPassphrase = (passphrase?.trim() ?? '').isNotEmpty;
    final signature = _computeHmac(payloadJson, passphrase: passphrase);

    return jsonEncode({
      'format': _formatVersion,
      'protectedWithPassphrase': hasPassphrase,
      'exportedAtUtc': DateTime.now().toUtc().toIso8601String(),
      'payloadJson': payloadJson,
      'integrityHmac': signature,
    });
  }

  /// Verifies the HMAC-SHA256 signature and extracts the original payload.
  /// Throws [TamperDetectionException] if modified, corrupted, or wrong passphrase.
  static Map<String, dynamic> verifyAndExtract(
    String rawContent, {
    String? passphrase,
  }) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(rawContent);
    } catch (_) {
      throw TamperDetectionException(
        'Invalid backup file format (corrupted JSON).',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw TamperDetectionException('Invalid backup envelope structure.');
    }
    if (decoded['format'] != _formatVersion) {
      throw TamperDetectionException(
        'Unsupported or tampered backup format.',
      );
    }

    final payloadJson = decoded['payloadJson'];
    final expectedHmac = decoded['integrityHmac'];
    if (payloadJson is! String || expectedHmac is! String) {
      throw TamperDetectionException('Missing backup integrity signature.');
    }

    final protectedWithPassphrase =
        (decoded['protectedWithPassphrase'] as bool?) ?? false;
    if (protectedWithPassphrase && (passphrase?.trim() ?? '').isEmpty) {
      throw TamperDetectionException(
        'This backup is protected with a passphrase. Enter the passphrase to import.',
      );
    }

    final actualHmac = _computeHmac(payloadJson, passphrase: passphrase);
    if (!_constantTimeEquals(actualHmac, expectedHmac)) {
      throw TamperDetectionException(
        'Tamper check failed! This backup file was modified or the passphrase is incorrect.',
      );
    }

    final payload = jsonDecode(payloadJson);
    if (payload is! Map<String, dynamic>) {
      throw TamperDetectionException('Corrupted payload inside backup.');
    }
    return payload;
  }

  /// Exports a tamper-proof `.aoibackup` file to user-selected external storage.
  static Future<String?> exportToExternalStorage(
    WidgetRef ref, {
    String? passphrase,
  }) async {
    final payload =
        await ref.read(cloudSyncProvider.notifier).buildSyncPayload();
    final signedEnvelope = createSignedEnvelope(
      payload,
      passphrase: passphrase,
    );
    final bytes = Uint8List.fromList(utf8.encode(signedEnvelope));

    final timestamp = DateTime.now()
        .toUtc()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final fileName = 'aoi_expense_backup_$timestamp.aoibackup';

    String? savedPath;
    try {
      final savedUri = await FilePicker.saveFile(
        dialogTitle: 'Export Tamper-Proof Backup',
        fileName: fileName,
        bytes: bytes,
      );

      if (savedUri != null) {
        savedPath = savedUri.scheme == 'file'
            ? savedUri.toFilePath()
            : savedUri.toString();
        if (savedUri.scheme == 'file') {
          final outFile = File(savedPath);
          if (!await outFile.exists() || await outFile.length() == 0) {
            await outFile.writeAsBytes(bytes, flush: true);
          }
        }
      }
    } on MissingPluginException {
      // Fallback if the native file_picker channel isn't registered yet.
      final dir =
          (Platform.isAndroid ? await getExternalStorageDirectory() : null) ??
          await getDownloadsDirectory() ??
          await getApplicationDocumentsDirectory();
      final outFile = File(p.join(dir.path, fileName));
      await outFile.writeAsBytes(bytes, flush: true);
      savedPath = outFile.path;
    }

    if (savedPath != null) {
      await ref.read(appDatabaseProvider).recordAudit(
        entityType: 'backup',
        entityId: savedPath,
        action: 'export_backup',
        profileMode: 'shared',
        summary: 'Exported tamper-proof backup to external storage',
      );
      return savedPath;
    }

    return null;
  }

  /// Picks a `.aoibackup` file from external storage, verifies its HMAC, and merges it.
  static Future<int?> importFromExternalStorage(
    WidgetRef ref, {
    String? passphrase,
  }) async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Import Tamper-Proof Backup',
      type: FileType.any,
    );
    if (files.isEmpty) return null;

    final picked = files.first;
    final bytes = await picked.readAsBytes();
    final rawContent = utf8.decode(bytes);

    try {
      final payload = verifyAndExtract(rawContent, passphrase: passphrase);
      final mergedCount =
          await ref.read(cloudSyncProvider.notifier).mergeSyncPayload(payload);

      await ref.read(appDatabaseProvider).recordAudit(
        entityType: 'backup',
        entityId: picked.name,
        action: 'import_backup',
        profileMode: 'shared',
        summary:
            'Imported verified backup "${picked.name}" (merged $mergedCount records)',
      );
      return mergedCount;
    } on TamperDetectionException {
      await ref.read(appDatabaseProvider).recordAudit(
        entityType: 'backup',
        entityId: picked.name,
        action: 'tamper_rejected',
        profileMode: 'shared',
        summary: 'Rejected tampered/invalid backup "${picked.name}"',
      );
      rethrow;
    }
  }
}
