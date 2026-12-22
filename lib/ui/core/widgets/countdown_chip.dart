import 'package:flutter/material.dart';

import '../../../core/utils/db_parsers.dart';
import '../../../core/utils/formatters.dart';
import '../theme/app_theme.dart';
import 'status_badge.dart';

class CountdownChip extends StatelessWidget {
  const CountdownChip({
    super.key,
    required this.targetDate,
    this.isCompleted = false,
    this.urgentDays = 3,
    this.compact = false,
  });

  final DateTime targetDate;
  final bool isCompleted;
  final int urgentDays;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.erpColors;
    if (isCompleted) {
      return StatusBadge(
        label: 'Done',
        color: c.profitGreen,
        backgroundColor: c.profitGreenBg,
        icon: Icons.check_circle_outline,
      );
    }

    final days = daysBetweenDateOnly(dateOnly(DateTime.now()), targetDate);
    final label = compact
        ? formatShortCountdown(targetDate)
        : formatCountdown(targetDate);

    if (days < 0) {
      return StatusBadge(
        label: label,
        color: c.dangerRose,
        backgroundColor: c.dangerRoseBg,
        icon: Icons.warning_amber_rounded,
      );
    }
    if (days <= urgentDays) {
      return StatusBadge(
        label: label,
        color: c.warningAmber,
        backgroundColor: c.warningAmberBg,
        icon: Icons.schedule,
      );
    }
    return StatusBadge(
      label: label,
      color: c.infoBlue,
      backgroundColor: c.infoBlueBg,
      icon: Icons.calendar_today_outlined,
    );
  }
}
