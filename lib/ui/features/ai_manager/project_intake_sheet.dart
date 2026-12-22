import 'package:flutter/material.dart';

import '../../../core/utils/db_parsers.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/models/ai_models.dart';
import '../../../domain/models/project.dart';

/// Opens a clean, keyboard-safe modal bottom sheet for entering new project details
/// and sending them straight to the AI Chief of Staff.
Future<ProjectIntakePrefill?> showProjectIntakeSheet(
  BuildContext context, {
  ProjectIntakePrefill? initial,
  required List<String> existingClients,
  required String defaultCurrency,
}) {
  return showModalBottomSheet<ProjectIntakePrefill>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _ProjectIntakeSheetContent(
      initial: initial,
      existingClients: existingClients,
      defaultCurrency: defaultCurrency,
    ),
  );
}

class _ProjectIntakeSheetContent extends StatefulWidget {
  const _ProjectIntakeSheetContent({
    this.initial,
    required this.existingClients,
    required this.defaultCurrency,
  });

  final ProjectIntakePrefill? initial;
  final List<String> existingClients;
  final String defaultCurrency;

  @override
  State<_ProjectIntakeSheetContent> createState() =>
      _ProjectIntakeSheetContentState();
}

class _ProjectIntakeSheetContentState
    extends State<_ProjectIntakeSheetContent> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _clientCtrl;
  late final TextEditingController _budgetCtrl;
  late final TextEditingController _requirementsCtrl;

  late String _projectType;
  late String _currency;
  late DateTime _startDate;
  late DateTime _endDate;
  late int _sprintCount;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    final today = dateOnly(DateTime.now());
    _titleCtrl = TextEditingController(text: init?.title ?? '');
    _clientCtrl = TextEditingController(text: init?.clientName ?? '');
    _budgetCtrl = TextEditingController(
      text: (init?.budget != null && init!.budget! > 0)
          ? (init.budget == init.budget!.roundToDouble()
              ? init.budget!.toStringAsFixed(0)
              : init.budget!.toStringAsFixed(2))
          : '',
    );
    _requirementsCtrl = TextEditingController(text: init?.requirements ?? '');
    _projectType = init?.projectType ?? ProjectType.webApp.dbValue;
    final initCurr = init?.currency ?? widget.defaultCurrency;
    _currency =
        kSupportedCurrencies.contains(initCurr) ? initCurr : 'USD';
    _startDate = _tryParseDate(init?.startDate) ?? today;
    _endDate = _tryParseDate(init?.endDate) ?? addCalendarDays(_startDate, 30);
    if (!_endDate.isAfter(_startDate)) {
      _endDate = addCalendarDays(_startDate, 14);
    }
    _sprintCount = (init?.sprintCount ?? 3).clamp(0, 6);
  }

  DateTime? _tryParseDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(raw.trim());
    return parsed == null ? null : dateOnly(parsed);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _clientCtrl.dispose();
    _budgetCtrl.dispose();
    _requirementsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = dateOnly(picked);
        if (!_endDate.isAfter(_startDate)) {
          _endDate = addCalendarDays(_startDate, 14);
        }
      } else {
        _endDate = dateOnly(picked);
        if (_endDate.isBefore(_startDate)) {
          _startDate = _endDate;
        }
      }
    });
  }

  void _applyDurationDays(int days) {
    setState(() {
      _endDate = addCalendarDays(_startDate, days);
    });
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final parsedBudget =
        double.tryParse(_budgetCtrl.text.replaceAll(',', '').trim());
    Navigator.of(context).pop(
      ProjectIntakePrefill(
        title: _titleCtrl.text.trim(),
        clientName: _clientCtrl.text.trim(),
        projectType: _projectType,
        budget: parsedBudget,
        currency: _currency,
        startDate: formatSqlDate(_startDate),
        endDate: formatSqlDate(_endDate),
        sprintCount: _sprintCount,
        requirements: _requirementsCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.90,
          maxWidth: 560,
        ),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 2),
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 8, 8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.add_box_outlined,
                      size: 19,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'New Project Details',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Fill once — AI will prepare your project & sprints',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close form',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            // Form body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _titleCtrl,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Project Name *',
                          hintText: 'e.g., Acme E-Commerce Platform',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Please enter a project name'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _clientCtrl,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Client Name',
                          hintText: 'Pick below or type a new client',
                        ),
                      ),
                      if (widget.existingClients.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: widget.existingClients
                              .take(8)
                              .map(
                                (name) => ChoiceChip(
                                  label: Text(
                                    name,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  selected: _clientCtrl.text.trim() == name,
                                  onSelected: (_) =>
                                      setState(() => _clientCtrl.text = name),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        'Project Type',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: ProjectType.values
                            .map(
                              (type) => ChoiceChip(
                                label: Text(
                                  type.label,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                visualDensity: VisualDensity.compact,
                                selected: _projectType == type.dbValue,
                                onSelected: (_) =>
                                    setState(() => _projectType = type.dbValue),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: _budgetCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Agreed Budget',
                                hintText: 'e.g., 4500',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _currency,
                              decoration: const InputDecoration(
                                labelText: 'Currency',
                              ),
                              items: kSupportedCurrencies
                                  .map(
                                    (code) => DropdownMenuItem(
                                      value: code,
                                      child: Text(code),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => _currency = v);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Timeline',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _DateTapCard(
                              label: 'Start Date',
                              value: formatDate(_startDate),
                              onTap: () => _pickDate(isStart: true),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _DateTapCard(
                              label: 'Target End',
                              value: formatDate(_endDate),
                              onTap: () => _pickDate(isStart: false),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final (label, days) in const [
                            ('2 Weeks', 14),
                            ('1 Month', 30),
                            ('2 Months', 60),
                            ('3 Months', 90),
                          ])
                            ActionChip(
                              label: Text(
                                label,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _applyDurationDays(days),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Sprint Plan',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final count in const [0, 2, 3, 4, 5, 6])
                            ChoiceChip(
                              label: Text(
                                count == 0 ? 'No sprints' : '$count sprints',
                                style: const TextStyle(fontSize: 12),
                              ),
                              visualDensity: VisualDensity.compact,
                              selected: _sprintCount == count,
                              onSelected: (_) =>
                                  setState(() => _sprintCount = count),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _requirementsCtrl,
                        minLines: 2,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'Requirements / Key Features (Optional)',
                          hintText:
                              'e.g., Auth, Stripe payments, admin dashboard, mobile app...',
                        ),
                      ),
                      const SizedBox(height: 20),
                      SafeArea(
                        top: false,
                        child: FilledButton.icon(
                          onPressed: _submit,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                          label: const Text(
                            'Send to AI Manager',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateTapCard extends StatelessWidget {
  const _DateTapCard({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: Border.all(color: theme.dividerColor),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(
              Icons.calendar_today_outlined,
              size: 16,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    value,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
