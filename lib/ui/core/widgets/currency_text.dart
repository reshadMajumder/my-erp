import 'package:flutter/material.dart';

import '../../../core/utils/formatters.dart';

class CurrencyText extends StatelessWidget {
  const CurrencyText(
    this.amount, {
    super.key,
    required this.currency,
    this.style,
    this.compact = false,
  });

  final double amount;
  final String currency;
  final TextStyle? style;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final baseStyle = style ?? DefaultTextStyle.of(context).style;
    return Text(
      formatCurrency(amount, currency, compact: compact),
      style: baseStyle.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      overflow: TextOverflow.ellipsis,
    );
  }
}
