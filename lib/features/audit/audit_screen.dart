import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/formatters.dart';
import 'audit_providers.dart';

class AuditScreen extends ConsumerStatefulWidget {
  const AuditScreen({super.key});

  @override
  ConsumerState<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends ConsumerState<AuditScreen> {
  String? _actionFilter;

  @override
  Widget build(BuildContext context) {
    final logsAsync = ref.watch(auditLogsProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Audit History')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    FilterChip(
                      label: const Text('All'),
                      selected: _actionFilter == null,
                      onSelected: (_) => setState(() => _actionFilter = null),
                    ),
                    const SizedBox(width: 8),
                    for (final action in [
                      ('create', 'Created'),
                      ('update', 'Edited'),
                      ('delete', 'Deleted'),
                      ('settle', 'Settled'),
                      ('switch_profile', 'Profile'),
                      ('export_csv', 'Export'),
                    ]) ...[
                      FilterChip(
                        label: Text(action.$2),
                        selected: _actionFilter == action.$1,
                        onSelected: (sel) => setState(
                          () => _actionFilter = sel ? action.$1 : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: logsAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('Error: $e')),
                  data: (logs) {
                    final filtered = _actionFilter == null
                        ? logs
                        : logs.where((l) => l.action == _actionFilter).toList();

                    if (filtered.isEmpty) {
                      return const Center(
                        child: Text('No audit actions recorded yet.'),
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final log = filtered[index];
                        final icon = switch (log.action) {
                          'create' => Icons.add_circle_outline_rounded,
                          'update' => Icons.edit_outlined,
                          'delete' => Icons.delete_outline_rounded,
                          'settle' => Icons.handshake_outlined,
                          'switch_profile' => Icons.swap_horiz_rounded,
                          'export_csv' => Icons.download_rounded,
                          _ => Icons.history_rounded,
                        };
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: scheme.primaryContainer,
                              child: Icon(
                                icon,
                                color: scheme.onPrimaryContainer,
                                size: 20,
                              ),
                            ),
                            title: Text(
                              log.summary,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '${log.profileMode.toUpperCase()} • ${log.entityType} • ${AppFormatters.shortDateTime(log.createdAt)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
