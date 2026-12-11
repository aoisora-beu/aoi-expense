import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';

import 'contact_form_dialog.dart';

/// Opens a multi-person picker combining device Contacts (when permitted on
/// mobile) with a full Contact Form for creating new contacts and recent-friends chips.
Future<List<String>?> showContactOrManualPicker(
  BuildContext context, {
  required List<String> alreadySelected,
  required List<String> knownPeople,
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: _ContactOrManualPickerSheet(
        alreadySelected: alreadySelected,
        knownPeople: knownPeople,
      ),
    ),
  );
}

class _ContactOrManualPickerSheet extends StatefulWidget {
  const _ContactOrManualPickerSheet({
    required this.alreadySelected,
    required this.knownPeople,
  });

  final List<String> alreadySelected;
  final List<String> knownPeople;

  @override
  State<_ContactOrManualPickerSheet> createState() =>
      _ContactOrManualPickerSheetState();
}

class _ContactOrManualPickerSheetState
    extends State<_ContactOrManualPickerSheet> {
  final _searchController = TextEditingController();

  late final List<String> _selected;
  late final List<String> _known;
  PermissionStatus? _permissionStatus;
  List<Contact> _contacts = const [];
  bool _loadingContacts = false;
  String _searchQuery = '';

  bool get _supportsContacts =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  void initState() {
    super.initState();
    _selected = [...widget.alreadySelected];
    _known = [...widget.knownPeople];
    if (_supportsContacts) {
      _checkPermissionAndLoad();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _checkPermissionAndLoad() async {
    final status = await FlutterContacts.permissions.check(PermissionType.read);
    if (!mounted) return;
    setState(() => _permissionStatus = status);
    if (status == PermissionStatus.granted ||
        status == PermissionStatus.limited) {
      await _loadContacts();
    }
  }

  Future<void> _requestContactsPermission() async {
    final status = await FlutterContacts.permissions.request(
      PermissionType.read,
    );
    if (!mounted) return;
    setState(() => _permissionStatus = status);
    if (status == PermissionStatus.granted ||
        status == PermissionStatus.limited) {
      await _loadContacts();
    }
  }

  Future<void> _loadContacts() async {
    setState(() => _loadingContacts = true);
    try {
      final list = await FlutterContacts.getAll(
        properties: {ContactProperty.name, ContactProperty.phone},
      );
      if (!mounted) return;
      final named = list
          .where((c) => (c.displayName ?? '').trim().isNotEmpty)
          .toList()
        ..sort(
          (a, b) => (a.displayName ?? '').toLowerCase().compareTo(
            (b.displayName ?? '').toLowerCase(),
          ),
        );
      setState(() => _contacts = named);
    } catch (_) {
      // Fall back gracefully to manual contact creation.
    } finally {
      if (mounted) setState(() => _loadingContacts = false);
    }
  }

  void _togglePerson(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    setState(() {
      final idx = _selected.indexWhere(
        (e) => e.toLowerCase() == trimmed.toLowerCase(),
      );
      if (idx >= 0) {
        _selected.removeAt(idx);
      } else {
        _selected.add(trimmed);
      }
    });
  }

  Future<void> _openCreateContactForm() async {
    final createdName = await showContactFormDialog(context);
    if (createdName != null && createdName.trim().isNotEmpty && mounted) {
      setState(() {
        if (!_known.any(
          (e) => e.toLowerCase() == createdName.toLowerCase(),
        )) {
          _known.add(createdName);
        }
        if (!_selected.any(
          (e) => e.toLowerCase() == createdName.toLowerCase(),
        )) {
          _selected.add(createdName);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final filteredContacts = _searchQuery.isEmpty
        ? _contacts
        : _contacts.where((c) {
            final name = (c.displayName ?? '').toLowerCase();
            return name.contains(_searchQuery.toLowerCase());
          }).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'Select People (${_selected.length})',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(_selected),
                    child: const Text('Done'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _openCreateContactForm,
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('Create New Contact (Name, Phone, Email...)'),
              ),
              if (_selected.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _selected.map((name) {
                    return InputChip(
                      label: Text(name),
                      onDeleted: () => _togglePerson(name),
                    );
                  }).toList(),
                ),
              ],
              if (_known.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Saved & Recent Contacts',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _known.map((name) {
                    final isSelected = _selected.any(
                      (e) => e.toLowerCase() == name.toLowerCase(),
                    );
                    return FilterChip(
                      label: Text(name),
                      selected: isSelected,
                      onSelected: (_) => _togglePerson(name),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 12),
              if (_supportsContacts) ...[
                if (_permissionStatus != PermissionStatus.granted &&
                    _permissionStatus != PermissionStatus.limited)
                  Card(
                    color: scheme.secondaryContainer.withValues(alpha: 0.45),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Device Contacts Access',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _permissionStatus ==
                                    PermissionStatus.permanentlyDenied
                                ? 'Contacts permission is denied. Enable it in Settings or use "Create New Contact" above.'
                                : 'Allow contacts permission to pick friends directly from your phonebook, or create a new contact above.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            children: [
                              if (_permissionStatus ==
                                  PermissionStatus.permanentlyDenied)
                                FilledButton.tonalIcon(
                                  onPressed:
                                      FlutterContacts.permissions.openSettings,
                                  icon: const Icon(
                                    Icons.settings_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Open Settings'),
                                )
                              else
                                FilledButton.tonalIcon(
                                  onPressed: _requestContactsPermission,
                                  icon: const Icon(
                                    Icons.contacts_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Allow Contacts'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _searchQuery = v.trim()),
                    decoration: const InputDecoration(
                      hintText: 'Search phone contacts...',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _loadingContacts
                        ? const Center(child: CircularProgressIndicator())
                        : filteredContacts.isEmpty
                            ? const Center(
                                child: Text('No matching contacts found.'),
                              )
                            : ListView.builder(
                                controller: scrollController,
                                itemCount: filteredContacts.length,
                                itemBuilder: (context, index) {
                                  final contact = filteredContacts[index];
                                  final name =
                                      (contact.displayName ?? '').trim();
                                  final phone = contact.phones.isNotEmpty
                                      ? contact.phones.first.number
                                      : null;
                                  final checked = _selected.any(
                                    (e) =>
                                        e.toLowerCase() == name.toLowerCase(),
                                  );
                                  return CheckboxListTile(
                                    value: checked,
                                    onChanged: (_) => _togglePerson(name),
                                    title: Text(name),
                                    subtitle:
                                        phone != null ? Text(phone) : null,
                                    dense: true,
                                  );
                                },
                              ),
                  ),
                ],
              ] else
                Expanded(
                  child: Center(
                    child: Text(
                      'Tap "Create New Contact" above or pick from saved contacts.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
