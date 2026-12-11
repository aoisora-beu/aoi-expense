import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/database_provider.dart';

/// Opens a full contact creation/edit form dialog and returns the saved contact name.
Future<String?> showContactFormDialog(
  BuildContext context, {
  Contact? existing,
  String? initialName,
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) =>
        _ContactFormDialog(existing: existing, initialName: initialName),
  );
}

class _ContactFormDialog extends ConsumerStatefulWidget {
  const _ContactFormDialog({this.existing, this.initialName});

  final Contact? existing;
  final String? initialName;

  @override
  ConsumerState<_ContactFormDialog> createState() => _ContactFormDialogState();
}

class _ContactFormDialogState extends ConsumerState<_ContactFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _notesController;
  late String _relationship;
  bool _saving = false;

  static const _relationships = [
    'Friend',
    'Roommate',
    'Family',
    'Colleague',
    'Other',
  ];

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(
      text: e?.name ?? widget.initialName ?? '',
    );
    _phoneController = TextEditingController(text: e?.phone ?? '');
    _emailController = TextEditingController(text: e?.email ?? '');
    _notesController = TextEditingController(text: e?.notes ?? '');
    _relationship = e?.relationship ?? 'Friend';
    if (!_relationships.contains(_relationship)) {
      _relationship = 'Friend';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Contact' : 'New Contact'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 420,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _nameController,
                  autofocus: !_isEditing,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Full Name *',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                    hintText: 'e.g. Rohan Sharma',
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Name is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone Number',
                    prefixIcon: Icon(Icons.phone_outlined),
                    hintText: 'e.g. +91 98765 43210',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email (optional)',
                    prefixIcon: Icon(Icons.email_outlined),
                    hintText: 'e.g. rohan@example.com',
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Relationship',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _relationships.map((rel) {
                    return ChoiceChip(
                      label: Text(rel),
                      selected: _relationship == rel,
                      onSelected: (_) => setState(() => _relationship = rel),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesController,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Notes / UPI ID (optional)',
                    prefixIcon: Icon(Icons.notes_rounded),
                    hintText: 'e.g. rohan@okaxis',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.check_rounded, size: 18),
          label: Text(_isEditing ? 'Save' : 'Save Contact'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    try {
      final name = _nameController.text.trim();
      await ref.read(appDatabaseProvider).upsertContact(
        id: widget.existing?.id,
        name: name,
        phone: _phoneController.text,
        email: _emailController.text,
        relationship: _relationship,
        notes: _notesController.text,
      );
      if (mounted) Navigator.of(context).pop(name);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
