import 'package:flutter/material.dart';

import '../../../../core/utils/db_parsers.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../domain/models/emi_asset.dart';
import '../../../../domain/use_cases/emi_calculator_use_case.dart';
import '../../../core/erp_store.dart';

class EmiAssetFormDialog extends StatefulWidget {
  const EmiAssetFormDialog({
    super.key,
    required this.store,
    this.existing,
  });

  final ErpStore store;
  final EmiAsset? existing;

  @override
  State<EmiAssetFormDialog> createState() => _EmiAssetFormDialogState();
}

class _EmiAssetFormDialogState extends State<EmiAssetFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _calculator = const EmiCalculatorUseCase();

  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _vendor =
      TextEditingController(text: widget.existing?.vendorOrLender ?? '');
  late final _totalPrice = TextEditingController(
    text: widget.existing != null
        ? _formatInputNum(widget.existing!.totalPrice)
        : '',
  );
  late final _downPayment = TextEditingController(
    text: widget.existing != null
        ? _formatInputNum(widget.existing!.downPayment)
        : '0',
  );
  late final _totalInstallments = TextEditingController(
    text: (widget.existing?.totalInstallments ?? 12).toString(),
  );
  late final _monthlyEmi = TextEditingController(
    text: widget.existing != null
        ? _formatInputNum(widget.existing!.monthlyEmi)
        : '',
  );
  late final _alreadyPaid = TextEditingController(text: '0');
  late final _notes = TextEditingController(text: widget.existing?.notes ?? '');

  late EmiAssetCategory _category =
      widget.existing?.category ?? EmiAssetCategory.laptop;
  late String _currency =
      widget.existing?.currency ?? widget.store.settings.defaultCurrency;
  late DateTime _purchaseDate =
      dateOnly(widget.existing?.purchaseDate ?? DateTime.now());
  late DateTime _firstEmiDate = dateOnly(
    widget.existing?.firstEmiDate ??
        _calculator.addCalendarMonths(DateTime.now(), 1),
  );

  bool _manualMonthlyOverride = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _manualMonthlyOverride = widget.existing != null;
  }

  @override
  void dispose() {
    _name.dispose();
    _vendor.dispose();
    _totalPrice.dispose();
    _downPayment.dispose();
    _totalInstallments.dispose();
    _monthlyEmi.dispose();
    _alreadyPaid.dispose();
    _notes.dispose();
    super.dispose();
  }

  static String _formatInputNum(double v) {
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    return v.toStringAsFixed(2);
  }

  double get _parsedTotalPrice => double.tryParse(_totalPrice.text.trim()) ?? 0;
  double get _parsedDownPayment =>
      (double.tryParse(_downPayment.text.trim()) ?? 0).clamp(0, double.infinity);
  int get _parsedInstallments =>
      (int.tryParse(_totalInstallments.text.trim()) ?? 0).clamp(0, 600);
  double get _parsedMonthlyEmi => double.tryParse(_monthlyEmi.text.trim()) ?? 0;
  int get _parsedAlreadyPaid {
    final total = _parsedInstallments;
    if (total <= 0) return 0;
    return (int.tryParse(_alreadyPaid.text.trim()) ?? 0).clamp(0, total);
  }

  double get _financedAmount =>
      (_parsedTotalPrice - _parsedDownPayment).clamp(0.0, double.infinity);

  void _recalculateMonthlyAuto() {
    if (_manualMonthlyOverride) return;
    final count = _parsedInstallments;
    if (count <= 0 || _parsedTotalPrice <= 0) return;
    final computed = _financedAmount / count;
    _monthlyEmi.text = _formatInputNum(computed);
  }

  Future<void> _pickDate(bool isPurchase) async {
    final initial = isPurchase ? _purchaseDate : _firstEmiDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2018),
      lastDate: DateTime(2045),
    );
    if (picked == null) return;
    setState(() {
      if (isPurchase) {
        _purchaseDate = dateOnly(picked);
        if (widget.existing == null && _firstEmiDate.isBefore(_purchaseDate)) {
          _firstEmiDate = _calculator.addCalendarMonths(_purchaseDate, 1);
        }
      } else {
        _firstEmiDate = dateOnly(picked);
      }
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final totalInst = _parsedInstallments < 1 ? 1 : _parsedInstallments;
      if (widget.existing == null) {
        await widget.store.emiRepo.createAssetWithSchedule(
          name: _name.text,
          category: _category,
          vendorOrLender: _vendor.text,
          purchaseDate: _purchaseDate,
          totalPrice: _parsedTotalPrice,
          downPayment: _parsedDownPayment,
          totalInstallments: totalInst,
          monthlyEmi: _parsedMonthlyEmi,
          currency: _currency,
          firstEmiDate: _firstEmiDate,
          alreadyPaidCount: _parsedAlreadyPaid,
          notes: _notes.text,
        );
      } else {
        await widget.store.emiRepo.updateAsset(
          id: widget.existing!.id,
          name: _name.text,
          category: _category,
          vendorOrLender: _vendor.text,
          purchaseDate: _purchaseDate,
          totalPrice: _parsedTotalPrice,
          downPayment: _parsedDownPayment,
          monthlyEmi: _parsedMonthlyEmi,
          currency: _currency,
          firstEmiDate: _firstEmiDate,
          totalInstallments: totalInst,
          notes: _notes.text,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving EMI asset: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCreate = widget.existing == null;
    final totalInst = _parsedInstallments;
    final estPayoff = totalInst > 0
        ? _calculator.addCalendarMonths(_firstEmiDate, totalInst - 1)
        : _firstEmiDate;
    final remainingPreview =
        isCreate ? (totalInst - _parsedAlreadyPaid).clamp(0, totalInst) : 0;

    return AlertDialog(
      title: Text(isCreate ? 'Add EMI Asset' : 'Edit EMI Asset'),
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
                    controller: _name,
                    decoration: const InputDecoration(
                      labelText: 'Asset Name *',
                      hintText: 'e.g. MacBook Air M3',
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<EmiAssetCategory>(
                          isExpanded: true,
                          initialValue: _category,
                          decoration:
                              const InputDecoration(labelText: 'Category'),
                          items: EmiAssetCategory.values
                              .map(
                                (cat) => DropdownMenuItem(
                                  value: cat,
                                  child: Text(
                                    cat.label,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _category = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: kSupportedCurrencies.contains(_currency)
                              ? _currency
                              : 'USD',
                          decoration:
                              const InputDecoration(labelText: 'Currency'),
                          items: kSupportedCurrencies
                              .map(
                                (code) => DropdownMenuItem(
                                  value: code,
                                  child: Text(
                                    code,
                                    overflow: TextOverflow.ellipsis,
                                  ),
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
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _vendor,
                    decoration: const InputDecoration(
                      labelText: 'Vendor / Bank / Card (optional)',
                      hintText: 'e.g. City Bank 0% EMI / Apple Store',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _totalPrice,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration:
                              const InputDecoration(labelText: 'Total Price *'),
                          onChanged: (_) => setState(_recalculateMonthlyAuto),
                          validator: (v) {
                            final parsed = double.tryParse((v ?? '').trim());
                            if (parsed == null || parsed <= 0) {
                              return 'Enter > 0';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _downPayment,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration:
                              const InputDecoration(labelText: 'Down Payment'),
                          onChanged: (_) => setState(_recalculateMonthlyAuto),
                          validator: (v) {
                            final parsed = double.tryParse((v ?? '').trim());
                            if ((v ?? '').trim().isNotEmpty &&
                                (parsed == null || parsed < 0)) {
                              return 'Invalid';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _totalInstallments,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Total EMIs (Months) *',
                    ),
                    onChanged: (_) => setState(_recalculateMonthlyAuto),
                    validator: (v) {
                      final n = int.tryParse((v ?? '').trim());
                      if (n == null || n < 1) return 'Min 1 month';
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final months in const [3, 6, 9, 12, 18, 24, 36])
                        ActionChip(
                          label: Text('${months}m'),
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            _totalInstallments.text = '$months';
                            setState(_recalculateMonthlyAuto);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _monthlyEmi,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Monthly EMI *',
                            suffixIcon: _manualMonthlyOverride
                                ? Tooltip(
                                    message: 'Reset auto calculation',
                                    child: IconButton(
                                      icon: const Icon(
                                        Icons.refresh_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        _manualMonthlyOverride = false;
                                        setState(_recalculateMonthlyAuto);
                                      },
                                    ),
                                  )
                                : null,
                          ),
                          onChanged: (_) => setState(
                            () => _manualMonthlyOverride = true,
                          ),
                          validator: (v) {
                            final parsed = double.tryParse((v ?? '').trim());
                            if (parsed == null || parsed <= 0) {
                              return 'Enter > 0';
                            }
                            return null;
                          },
                        ),
                      ),
                      if (isCreate) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _alreadyPaid,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Already Paid EMIs',
                            ),
                            onChanged: (_) => setState(() {}),
                            validator: (v) {
                              final raw = (v ?? '').trim();
                              if (raw.isEmpty) return null;
                              final n = int.tryParse(raw);
                              if (n == null || n < 0) return 'Min 0';
                              if (totalInst > 0 && n > totalInst) {
                                return 'Max $totalInst';
                              }
                              return null;
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final purchaseBtn = OutlinedButton.icon(
                        onPressed: () => _pickDate(true),
                        icon: const Icon(Icons.shopping_bag_outlined, size: 16),
                        label: Text(
                          'Bought: ${formatDate(_purchaseDate)}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                      final firstEmiBtn = OutlinedButton.icon(
                        onPressed: () => _pickDate(false),
                        icon: const Icon(Icons.calendar_month, size: 16),
                        label: Text(
                          '1st EMI: ${formatDate(_firstEmiDate)}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                      if (constraints.maxWidth < 380) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            purchaseBtn,
                            const SizedBox(height: 8),
                            firstEmiBtn,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: purchaseBtn),
                          const SizedBox(width: 10),
                          Expanded(child: firstEmiBtn),
                        ],
                      );
                    },
                  ),
                  if (_parsedTotalPrice > 0 && totalInst > 0) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Independent Schedule Preview',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Financed: ${formatCurrency(_financedAmount, _currency)} · '
                            '${formatCurrency(_parsedMonthlyEmi, _currency)} × $totalInst mo',
                            style: theme.textTheme.bodySmall,
                          ),
                          if (isCreate)
                            Text(
                              'Paid: $_parsedAlreadyPaid · Remaining: $remainingPreview · '
                              'Payoff: ${formatDate(estPayoff)}',
                              style: theme.textTheme.bodySmall,
                            )
                          else
                            Text(
                              'Est. Payoff: ${formatDate(estPayoff)} (existing paid EMIs are preserved)',
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notes,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Notes (optional)',
                      hintText: 'Serial number, card details, interest info...',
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
          child: Text(_saving ? 'Saving...' : 'Save Asset'),
        ),
      ],
    );
  }
}
