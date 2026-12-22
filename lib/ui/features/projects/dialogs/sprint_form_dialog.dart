import 'package:flutter/material.dart';

import '../../../../core/utils/db_parsers.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../domain/models/sprint.dart';
import '../../../core/erp_store.dart';

class SprintFormDialog extends StatefulWidget {
  const SprintFormDialog({
    super.key,
    required this.store,
    required this.projectId,
    required this.nextSprintNumber,
    required this.suggestedStartDate,
    this.existing,
  });

  final ErpStore store;
  final String projectId;
  final int nextSprintNumber;
  final DateTime suggestedStartDate;
  final Sprint? existing;

  @override
  State<SprintFormDialog> createState() => _SprintFormDialogState();
}

class _SprintFormDialogState extends State<SprintFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _number = TextEditingController(
    text: (widget.existing?.sprintNumber ?? widget.nextSprintNumber).toString(),
  );
  late final _title = TextEditingController(
    text: widget.existing?.title ?? 'Sprint ${widget.nextSprintNumber}: ',
  );
  late final _summary =
      TextEditingController(text: widget.existing?.summary ?? '');
  late SprintStatus _status = widget.existing?.status ?? SprintStatus.planned;
  late DateTime _startDate =
      dateOnly(widget.existing?.startDate ?? widget.suggestedStartDate);
  late DateTime _endDate = dateOnly(
    widget.existing?.currentEndDate ??
        addCalendarDays(widget.suggestedStartDate, 14),
  );
  bool _saving = false;

  @override
  void dispose() {
    _number.dispose();
    _title.dispose();
    _summary.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isStart) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = dateOnly(picked);
        if (_endDate.isBefore(_startDate)) {
          _endDate = addCalendarDays(_startDate, 14);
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
          content: Text('Sprint end date cannot be before start date.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final num = int.tryParse(_number.text.trim()) ?? widget.nextSprintNumber;
      if (widget.existing == null) {
        await widget.store.sprintRepo.createSprint(
          projectId: widget.projectId,
          sprintNumber: num,
          title: _title.text,
          summary: _summary.text,
          status: _status,
          startDate: _startDate,
          endDate: _endDate,
        );
      } else {
        await widget.store.sprintRepo.updateSprint(
          id: widget.existing!.id,
          sprintNumber: num,
          title: _title.text,
          summary: _summary.text,
          status: _status,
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
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add Sprint' : 'Edit Sprint'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SizedBox(
          width: double.maxFinite,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 84,
                        child: TextFormField(
                          controller: _number,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: '#'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<SprintStatus>(
                          isExpanded: true,
                          initialValue: _status,
                          decoration:
                              const InputDecoration(labelText: 'Status'),
                          items: SprintStatus.values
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
                  TextFormField(
                    controller: _title,
                    decoration: const InputDecoration(
                      labelText: 'Sprint Title *',
                      hintText: 'e.g. Sprint 1: Auth & Core UI',
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Required' : null,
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
                        icon: const Icon(Icons.flag_outlined, size: 16),
                        label: Text(
                          'End: ${formatDate(_endDate)}',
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
                          const SizedBox(width: 10),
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
                      for (final days in const [7, 14, 21, 30])
                        ActionChip(
                          label: Text('+${days}d'),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(
                            () => _endDate = addCalendarDays(_startDate, days),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _summary,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Sprint Goal Summary',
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
          child: Text(_saving ? 'Saving...' : 'Save Sprint'),
        ),
      ],
    );
  }
}
