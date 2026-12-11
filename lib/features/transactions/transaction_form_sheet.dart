import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/database_provider.dart';
import '../../core/database/tables.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/amount_calculator.dart';
import '../../core/utils/category_meta.dart';
import '../../core/utils/formatters.dart';
import '../profile/profile_providers.dart';
import '../splits/contact_form_dialog.dart';
import '../splits/contact_picker_sheet.dart';
import '../splits/splits_providers.dart';
import 'create_category_dialog.dart';

Future<void> showTransactionFormSheet(
  BuildContext context, {
  Transaction? existing,
  TransactionType initialType = TransactionType.expense,
}) {
  final isWide = MediaQuery.sizeOf(context).width >= 680;
  if (isWide) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: TransactionFormContent(
            existing: existing,
            initialType: initialType,
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: TransactionFormContent(
        existing: existing,
        initialType: initialType,
      ),
    ),
  );
}

class TransactionFormContent extends ConsumerStatefulWidget {
  const TransactionFormContent({
    super.key,
    this.existing,
    this.initialType = TransactionType.expense,
  });

  final Transaction? existing;
  final TransactionType initialType;

  @override
  ConsumerState<TransactionFormContent> createState() =>
      _TransactionFormContentState();
}

class _TransactionFormContentState
    extends ConsumerState<TransactionFormContent> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _personController;
  late final TextEditingController _notesController;

  late TransactionType _type;
  late PaymentMethod _paymentMethod;
  late String _category;
  late DateTime _selectedDate;

  final List<String> _splitPeople = [];
  final Map<String, TextEditingController> _customShareControllers = {};
  bool _splitEqually = true;
  bool _showCalculator = false;
  bool _isSaving = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      final parsedType = TransactionType.fromDb(existing.type);
      _type = parsedType.isUserSelectable
          ? parsedType
          : TransactionType.expense;
      _paymentMethod = PaymentMethod.fromDb(existing.paymentMethod);
      _category = existing.category;
      _selectedDate = existing.transactionDate.toLocal();
      _amountController = TextEditingController(
        text: existing.amount % 1 == 0
            ? existing.amount.toStringAsFixed(0)
            : existing.amount.toStringAsFixed(2),
      );
      _personController = TextEditingController(
        text: existing.personName ?? '',
      );
      _notesController = TextEditingController(text: existing.notes);
    } else {
      _type = widget.initialType;
      _paymentMethod = PaymentMethod.upi;
      _selectedDate = DateTime.now();
      _amountController = TextEditingController();
      _personController = TextEditingController();
      _notesController = TextEditingController();
      _category = '';
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _personController.dispose();
    _notesController.dispose();
    for (final c in _customShareControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncPeopleControllers(List<String> updatedPeople) {
    setState(() {
      _splitPeople
        ..clear()
        ..addAll(updatedPeople);
      _customShareControllers.removeWhere((k, c) {
        if (!updatedPeople.contains(k)) {
          c.dispose();
          return true;
        }
        return false;
      });
      for (final p in updatedPeople) {
        _customShareControllers.putIfAbsent(p, () => TextEditingController());
      }
    });
  }

  void _addManualSplitPerson() {
    final trimmed = _personController.text.trim();
    if (trimmed.isEmpty) return;
    if (!_splitPeople.any((e) => e.toLowerCase() == trimmed.toLowerCase())) {
      _syncPeopleControllers([..._splitPeople, trimmed]);
    }
    _personController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(activeProfileModeProvider);
    final currency = ref.watch(activeCurrencyProvider);
    final customCats =
        ref.watch(customCategoriesProvider).asData?.value ?? const [];
    final knownPeople = ref.watch(knownPeopleProvider);
    final categories = AppCategories.mergedForType(mode, _type, customCats);

    if (_category.isEmpty || !categories.any((c) => c.name == _category)) {
      _category = categories.first.name;
    }

    final fc = context.financeColors;
    final evaluatedAmount = AmountCalculator.evaluate(_amountController.text);
    final totalEntered = evaluatedAmount ?? 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  _isEditing ? 'Edit Transaction' : 'Quick Log',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                if (_isEditing)
                  IconButton(
                    tooltip: 'Delete transaction',
                    onPressed: _isSaving ? null : _confirmDelete,
                    icon: Icon(Icons.delete_outline_rounded, color: fc.expense),
                  ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<TransactionType>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: TransactionType.expense,
                  label: Text('Expense'),
                ),
                ButtonSegment(
                  value: TransactionType.income,
                  label: Text('Income'),
                ),
                ButtonSegment(
                  value: TransactionType.lent,
                  label: Text('Lent'),
                ),
                ButtonSegment(
                  value: TransactionType.borrowed,
                  label: Text('Borrowed'),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (selection) {
                setState(() {
                  _type = selection.first;
                  final nextCats = AppCategories.mergedForType(
                    mode,
                    _type,
                    customCats,
                  );
                  _category = nextCats.first.name;
                });
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amountController,
              autofocus: !_isEditing,
              onChanged: (_) => setState(() {}),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.+\-*/×÷]')),
              ],
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              decoration: InputDecoration(
                labelText: _type.isIou && !_isEditing && _splitPeople.length > 1
                    ? 'Total Split Amount'
                    : 'Amount',
                prefixText: '$currency ',
                hintText: '0 or e.g. 120+45',
                suffixIcon: IconButton(
                  tooltip: _showCalculator
                      ? 'Hide calculator'
                      : 'Open calculator',
                  icon: Icon(
                    _showCalculator
                        ? Icons.calculate_rounded
                        : Icons.calculate_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _showCalculator = !_showCalculator),
                ),
              ),
              validator: (val) {
                if (_type.isIou &&
                    !_isEditing &&
                    !_splitEqually &&
                    _splitPeople.length > 1) {
                  return null;
                }
                final parsed = AmountCalculator.evaluate(val ?? '');
                if (parsed == null || parsed <= 0) {
                  return 'Enter an amount greater than 0';
                }
                return null;
              },
            ),
            if (evaluatedAmount != null &&
                RegExp(r'[+\-*/×÷]').hasMatch(_amountController.text)) ...[
              const SizedBox(height: 6),
              Text(
                '= ${AppFormatters.currency(evaluatedAmount, symbol: currency)}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ],
            if (_showCalculator) ...[
              const SizedBox(height: 10),
              _AmountCalculatorPad(
                onKey: (key) {
                  setState(() {
                    _amountController.text = '${_amountController.text}$key';
                    _amountController.selection = TextSelection.collapsed(
                      offset: _amountController.text.length,
                    );
                  });
                },
                onBackspace: () {
                  final text = _amountController.text;
                  if (text.isEmpty) return;
                  setState(() {
                    _amountController.text = text.substring(0, text.length - 1);
                    _amountController.selection = TextSelection.collapsed(
                      offset: _amountController.text.length,
                    );
                  });
                },
                onClear: () => setState(() => _amountController.clear()),
                onEquals: () {
                  final res = AmountCalculator.evaluate(_amountController.text);
                  if (res == null) return;
                  setState(() {
                    _amountController.text = res % 1 == 0
                        ? res.toStringAsFixed(0)
                        : res.toStringAsFixed(2);
                    _amountController.selection = TextSelection.collapsed(
                      offset: _amountController.text.length,
                    );
                  });
                },
              ),
            ],
            const SizedBox(height: 14),
            if (_type.isIou) ...[
              if (_isEditing)
                TextFormField(
                  controller: _personController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: _type == TransactionType.lent
                        ? 'Lent to (Friend / Person)'
                        : 'Borrowed from (Friend / Person)',
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                    suffixIcon: IconButton(
                      tooltip: 'Pick from Contacts or Recent',
                      icon: const Icon(Icons.contacts_outlined),
                      onPressed: () async {
                        final picked = await showContactOrManualPicker(
                          context,
                          alreadySelected: _personController.text.trim().isEmpty
                              ? const []
                              : [_personController.text.trim()],
                          knownPeople: knownPeople,
                        );
                        if (picked != null && picked.isNotEmpty) {
                          _personController.text = picked.first;
                        }
                      },
                    ),
                  ),
                  validator: (val) {
                    if (_type.isIou && (val == null || val.trim().isEmpty)) {
                      return 'Person name is required for Lent/Borrowed';
                    }
                    return null;
                  },
                )
              else
                _buildMultiPersonSplitSection(
                  context,
                  currency: currency,
                  knownPeople: knownPeople,
                  totalEntered: totalEntered,
                ),
              const SizedBox(height: 14),
            ],
            Text(
              'Payment Method',
              style: Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: PaymentMethod.values.map((method) {
                final selected = _paymentMethod == method;
                return ChoiceChip(
                  label: Text(method.label),
                  selected: selected,
                  onSelected: (_) => setState(() => _paymentMethod = method),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Text(
              'Category',
              style: Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...categories.map((cat) {
                  final selected = _category == cat.name;
                  return ChoiceChip(
                    avatar: Icon(cat.icon, size: 16, color: cat.color),
                    label: Text(cat.name),
                    selected: selected,
                    onSelected: (_) => setState(() => _category = cat.name),
                  );
                }),
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('New Category'),
                  onPressed: () async {
                    final created = await showCreateCategoryDialog(
                      context,
                      transactionType: _type,
                    );
                    if (created != null && mounted) {
                      setState(() => _category = created);
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today_rounded, size: 18),
                    label: Text(AppFormatters.shortDate(_selectedDate)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                prefixIcon: Icon(Icons.notes_rounded),
                hintText: 'e.g. Canteen lunch, split bill',
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _isSaving ? null : _save,
              icon: Icon(_isEditing ? Icons.check_rounded : Icons.add_rounded),
              label: Text(
                _isEditing
                    ? 'Save Changes'
                    : (_type.isIou && _splitPeople.length > 1)
                        ? 'Add Split (${_splitPeople.length} people)'
                        : 'Add Entry',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMultiPersonSplitSection(
    BuildContext context, {
    required String currency,
    required List<String> knownPeople,
    required double totalEntered,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final perPerson = _splitPeople.isEmpty || totalEntered <= 0
        ? 0.0
        : totalEntered / _splitPeople.length;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.financeColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                _type == TransactionType.lent
                    ? 'Split / Lent to'
                    : 'Split / Borrowed from',
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () async {
                  final picked = await showContactOrManualPicker(
                    context,
                    alreadySelected: _splitPeople,
                    knownPeople: knownPeople,
                  );
                  if (picked != null) {
                    _syncPeopleControllers(picked);
                  }
                },
                icon: const Icon(Icons.contacts_outlined, size: 16),
                label: const Text('Contacts / Friends'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _personController,
                  textCapitalization: TextCapitalization.words,
                  onSubmitted: (_) => _addManualSplitPerson(),
                  decoration: const InputDecoration(
                    labelText: 'Add person manually',
                    hintText: 'Type name & tap Add',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: _addManualSplitPerson,
                child: const Text('Add'),
              ),
              const SizedBox(width: 6),
              IconButton.outlined(
                tooltip: 'New Contact Form',
                onPressed: () async {
                  final created = await showContactFormDialog(
                    context,
                    initialName: _personController.text.trim(),
                  );
                  if (created != null && created.trim().isNotEmpty && mounted) {
                    _personController.clear();
                    if (!_splitPeople.any(
                      (e) => e.toLowerCase() == created.toLowerCase(),
                    )) {
                      _syncPeopleControllers([..._splitPeople, created]);
                    }
                  }
                },
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              ),
            ],
          ),
          if (_splitPeople.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _splitPeople.map((name) {
                return InputChip(
                  label: Text(name),
                  onDeleted: () {
                    _syncPeopleControllers(
                      _splitPeople.where((e) => e != name).toList(),
                    );
                  },
                );
              }).toList(),
            ),
          ],
          if (_splitPeople.length > 1) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _splitEqually
                        ? 'Equal split: ${AppFormatters.currency(perPerson, symbol: currency)} each'
                        : 'Custom amount per person:',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Switch(
                  value: _splitEqually,
                  onChanged: (v) => setState(() => _splitEqually = v),
                ),
                const Text('Equal', style: TextStyle(fontSize: 12)),
              ],
            ),
            if (!_splitEqually) ...[
              const SizedBox(height: 6),
              for (final person in _splitPeople) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextFormField(
                    controller: _customShareControllers[person],
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}'),
                      ),
                    ],
                    decoration: InputDecoration(
                      labelText: '$person share',
                      prefixText: '$currency ',
                      isDense: true,
                    ),
                    validator: (val) {
                      if (_splitEqually) return null;
                      final parsed = double.tryParse((val ?? '').trim());
                      if (parsed == null || parsed <= 0) {
                        return 'Enter share > 0 for $person';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ],
          ],
        ],
      ),
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _selectedDate.hour,
          _selectedDate.minute,
        );
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    if (_type.isIou && !_isEditing) {
      // Allow typing a single name in the manual field without clicking Add first.
      if (_personController.text.trim().isNotEmpty) {
        _addManualSplitPerson();
      }
      if (_splitPeople.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Add at least one person for Lent/Borrowed.'),
          ),
        );
        return;
      }
    }

    setState(() => _isSaving = true);

    try {
      final db = ref.read(appDatabaseProvider);
      final mode = ref.read(activeProfileModeProvider);

      if (_isEditing) {
        final amount = AmountCalculator.evaluate(_amountController.text)!;
        await db.updateTransaction(
          id: widget.existing!.id,
          profileMode: mode,
          type: _type,
          amount: amount,
          category: _category,
          paymentMethod: _paymentMethod,
          transactionDate: _selectedDate,
          notes: _notesController.text,
          personName: _type.isIou ? _personController.text : null,
        );
      } else if (_type.isIou && _splitPeople.length > 1) {
        final shares = <({String personName, double amount})>[];
        if (_splitEqually) {
          final total = AmountCalculator.evaluate(_amountController.text)!;
          final each = total / _splitPeople.length;
          for (final p in _splitPeople) {
            shares.add((personName: p, amount: each));
          }
        } else {
          for (final p in _splitPeople) {
            final amt = double.parse(_customShareControllers[p]!.text.trim());
            shares.add((personName: p, amount: amt));
          }
        }

        await db.createMultiPersonSplit(
          profileMode: mode,
          type: _type,
          shares: shares,
          category: _category,
          paymentMethod: _paymentMethod,
          transactionDate: _selectedDate,
          notes: _notesController.text,
        );
      } else {
        final amount = AmountCalculator.evaluate(_amountController.text)!;
        await db.createTransaction(
          profileMode: mode,
          type: _type,
          amount: amount,
          category: _category,
          paymentMethod: _paymentMethod,
          transactionDate: _selectedDate,
          notes: _notesController.text,
          personName: _type.isIou ? _splitPeople.first : null,
        );
      }

      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Transaction?'),
        content: const Text(
          'This entry will be soft-deleted and recorded in the audit log.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && widget.existing != null) {
      await ref
          .read(appDatabaseProvider)
          .softDeleteTransaction(widget.existing!);
      if (mounted) Navigator.of(context).pop();
    }
  }
}

class _AmountCalculatorPad extends StatelessWidget {
  const _AmountCalculatorPad({
    required this.onKey,
    required this.onBackspace,
    required this.onClear,
    required this.onEquals,
  });

  final ValueChanged<String> onKey;
  final VoidCallback onBackspace;
  final VoidCallback onClear;
  final VoidCallback onEquals;

  static const _operators = {'÷', '×', '-', '+'};

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rows = [
      ['7', '8', '9', '÷'],
      ['4', '5', '6', '×'],
      ['1', '2', '3', '-'],
      ['.', '0', 'C', '+'],
    ];

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.financeColors.cardBorder),
      ),
      child: Column(
        children: [
          for (final row in rows) ...[
            Row(
              children: [
                for (final key in row)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: SizedBox(
                        height: 46,
                        child: FilledButton.tonal(
                          onPressed: key == 'C' ? onClear : () => onKey(key),
                          style: FilledButton.styleFrom(
                            minimumSize: Size.zero,
                            padding: EdgeInsets.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            backgroundColor: key == 'C'
                                ? scheme.errorContainer
                                : _operators.contains(key)
                                    ? scheme.secondaryContainer
                                    : scheme.surface,
                            foregroundColor: key == 'C'
                                ? scheme.onErrorContainer
                                : _operators.contains(key)
                                    ? scheme.onSecondaryContainer
                                    : scheme.onSurface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            key,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: SizedBox(
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: onBackspace,
                      style: OutlinedButton.styleFrom(
                        minimumSize: Size.zero,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.backspace_outlined, size: 18),
                      label: const Text('Del'),
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: onEquals,
                      style: FilledButton.styleFrom(
                        minimumSize: Size.zero,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('= Calculate'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
