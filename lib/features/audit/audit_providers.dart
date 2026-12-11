import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/database_provider.dart';

final auditLogsProvider = StreamProvider<List<AuditLog>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchAuditLogs(limit: 250);
});
