import 'package:flutter/material.dart';

import '../../../../core/utils/db_parsers.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../domain/models/project.dart';
import '../../../../domain/use_cases/sprint_generator_use_case.dart';
import '../../../core/erp_store.dart';

class ProjectFormDialog extends StatefulWidget {
  const ProjectFormDialog({
    super.key,
    required this.store,
    this.existing,
  });

  final ErpStore store;
  final Project? existing;

  @override
  State<ProjectFormDialog> createState() => _ProjectFormDialogState();
}

class _ProjectFormDialogState extends State<ProjectFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _budget = TextEditingController(
    text: widget.existing != null
        ? widget.existing!.agreedBudget.toStringAsFixed(0)
        : '',
  );
  late final _requirements =
      TextEditingController(text: widget.existing?.requirements ?? '');
  late final _quickClientName = TextEditingController();

  String? _clientId;
  bool _creatingQuickClient = false;
  late ProjectType _type = widget.existing?.projectType ?? ProjectType.webApp;
  late ProjectStatus _status = widget.existing?.status ?? ProjectStatus.active;
  late String _currency =
      widget.existing?.currency ?? widget.store.settings.defaultCurrency;
  late DateTime _startDate =
      dateOnly(widget.existing?.startDate ?? DateTime.now());
  late DateTime _endDate = dateOnly(
    widget.existing?.currentEndDate ?? addCalendarDays(DateTime.now(), 60),
  );
  int _autoSprintCount = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _clientId = widget.existing?.clientId ??
        (widget.store.clients.isNotEmpty
            ? widget.store.clients.first.client.id
            : null);
    _creatingQuickClient = widget.store.clients.isEmpty;
  }

  @override
  void dispose() {
    _title.dispose();
    _budget.dispose();
    _requirements.dispose();
    _quickClientName.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isStart) async {
    final initial = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = dateOnly(picked);
        if (_endDate.isBefore(_startDate)) {
          _endDate = addCalendarDays(_startDate, 30);
        }
      } else {
        _endDate = dateOnly(picked);
      }
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_endDate.isBefore(_startDate)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Target end date cannot be before start date.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      String? resolvedClientId = _clientId;
      if (_creatingQuickClient) {
        final created = await widget.store.clientRepo.createClient(
          name: _quickClientName.text.trim(),
        );
        resolvedClientId = created.id;
      }
      if (resolvedClientId == null) {
        throw StateError('Please select or create a client.');
      }

      final budget = double.tryParse(_budget.text.trim()) ?? 0;
      if (widget.existing == null) {
        final createdProject = await widget.store.projectRepo.createProject(
          clientId: resolvedClientId,
          title: _title.text,
          projectType: _type,
          requirements: _requirements.text,
          status: _status,
          agreedBudget: budget,
          currency: _currency,
          startDate: _startDate,
          endDate: _endDate,
        );
        if (_autoSprintCount > 0) {
          final drafts = const SprintGeneratorUseCase().generateSprints(
            startDate: _startDate,
            endDate: _endDate,
            count: _autoSprintCount,
          );
          for (final draft in drafts) {
            await widget.store.sprintRepo.createSprint(
              projectId: createdProject.id,
              sprintNumber: draft.sprintNumber,
              title: draft.title,
              status: draft.status,
              startDate: draft.startDate,
              endDate: draft.endDate,
            );
          }
        }
      } else {
        await widget.store.projectRepo.updateProject(
          id: widget.existing!.id,
          clientId: resolvedClientId,
          title: _title.text,
          projectType: _type,
          requirements: _requirements.text,
          status: _status,
          agreedBudget: budget,
          currency: _currency,
          startDate: _startDate,
          currentEndDate: _endDate,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final clients = widget.store.clients;

    return AlertDialog(
      title: Text(widget.existing == null ? 'New Project' : 'Edit Project'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SizedBox(
          width: double.maxFinite,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: _title,
                    decoration: const InputDecoration(
                      labelText: 'Project Title *',
                      hintText: 'e.g. Acme E-Commerce Website',
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  if (!_creatingQuickClient && clients.isNotEmpty)
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue:
                                clients.any((c) => c.client.id == _clientId)
                                    ? _clientId
                                    : clients.first.client.id,
                            decoration:
                                const InputDecoration(labelText: 'Client *'),
                            items: clients
                                .map((cs) => DropdownMenuItem(
                                      value: cs.client.id,
                                      child: Text(
                                        cs.client.displayName,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ))
                                .toList(),
                            onChanged: (v) => setState(() => _clientId = v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: () =>
                              setState(() => _creatingQuickClient = true),
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('New'),
                        ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _quickClientName,
                            decoration: const InputDecoration(
                              labelText: 'New Client Name *',
                            ),
                            validator: (v) =>
                                _creatingQuickClient && (v ?? '').trim().isEmpty
                                    ? 'Required'
                                    : null,
                          ),
                        ),
                        if (clients.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () =>
                                setState(() => _creatingQuickClient = false),
                            child: const Text('Pick Existing'),
                          ),
                        ],
                      ],
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<ProjectType>(
                          isExpanded: true,
                          initialValue: _type,
                          decoration:
                              const InputDecoration(labelText: 'Project Type'),
                          items: ProjectType.values
                              .map((t) => DropdownMenuItem(
                                    value: t,
                                    child: Text(
                                      t.label,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _type = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<ProjectStatus>(
                          isExpanded: true,
                          initialValue: _status,
                          decoration:
                              const InputDecoration(labelText: 'Status'),
                          items: ProjectStatus.values
                              .map((s) => DropdownMenuItem(
                                    value: s,
                                    child: Text(
                                      s.label,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _status = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: _budget,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Agreed Budget *',
                          ),
                          validator: (v) {
                            final parsed = double.tryParse((v ?? '').trim());
                            if (parsed == null || parsed < 0) {
                              return 'Enter valid amount';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: kSupportedCurrencies.contains(_currency)
                              ? _currency
                              : 'USD',
                          decoration:
                              const InputDecoration(labelText: 'Currency'),
                          items: kSupportedCurrencies
                              .map((code) => DropdownMenuItem(
                                    value: code,
                                    child: Text(
                                      code,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _currency = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final startBtn = OutlinedButton.icon(
                        onPressed: () => _pickDate(true),
                        icon: const Icon(Icons.calendar_today, size: 16),
                        label: Text(
                          'Start: ${formatDate(_startDate)}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                      final endBtn = OutlinedButton.icon(
                        onPressed: () => _pickDate(false),
                        icon: const Icon(Icons.event, size: 16),
                        label: Text(
                          'Target: ${formatDate(_endDate)}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                      if (constraints.maxWidth < 360) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            startBtn,
                            const SizedBox(height: 8),
                            endBtn,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: startBtn),
                          const SizedBox(width: 12),
                          Expanded(child: endBtn),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final preset in const [
                        ('14d', 14),
                        ('30d', 30),
                        ('2 mo', 60),
                        ('3 mo', 90),
                      ])
                        ActionChip(
                          label: Text('+${preset.$1}'),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(
                            () =>
                                _endDate = addCalendarDays(_startDate, preset.$2),
                          ),
                        ),
                    ],
                  ),
                  if (widget.existing == null) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Auto-create Sprints (optional)',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final opt in const [
                          (0, 'None'),
                          (2, '2 Sprints'),
                          (3, '3 Sprints'),
                          (4, '4 Sprints'),
                        ])
                          ChoiceChip(
                            label: Text(opt.$2),
                            visualDensity: VisualDensity.compact,
                            selected: _autoSprintCount == opt.$1,
                            onSelected: (_) =>
                                setState(() => _autoSprintCount = opt.$1),
                          ),
                      ],
                    ),
                    if (_autoSprintCount > 0) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Splits ${formatDate(_startDate)} → ${formatDate(_endDate)} into $_autoSprintCount evenly spaced sprints.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                    ],
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _requirements,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Client Requirements & Scope',
                      hintText: 'Key features, tech stack, deliverables...',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving...' : 'Save Project'),
        ),
      ],
    );
  }
}
