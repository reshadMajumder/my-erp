enum AlertSeverity {
  critical(0, 'Critical'),
  urgent(1, 'Urgent'),
  upcoming(2, 'Upcoming');

  const AlertSeverity(this.rank, this.label);
  final int rank;
  final String label;
}

enum AlertCategory {
  sprint('sprint', 'Sprints'),
  project('project', 'Projects'),
  payment('payment', 'Payments'),
  payout('payout', 'Payouts'),
  infra('infra', 'Domains & Hosting');

  const AlertCategory(this.key, this.label);
  final String key;
  final String label;
}

enum ReminderStateStatus {
  active('active'),
  snoozed('snoozed'),
  dismissed('dismissed');

  const ReminderStateStatus(this.dbValue);
  final String dbValue;

  static ReminderStateStatus fromDb(String? value) {
    return ReminderStateStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => ReminderStateStatus.active,
    );
  }
}

class ReminderState {
  const ReminderState({
    required this.reminderKey,
    required this.status,
    this.snoozedUntil,
    required this.updatedAt,
  });

  final String reminderKey;
  final ReminderStateStatus status;
  final DateTime? snoozedUntil;
  final DateTime updatedAt;

  bool isHidden(DateTime now) {
    if (status == ReminderStateStatus.dismissed) return true;
    if (status == ReminderStateStatus.snoozed &&
        snoozedUntil != null &&
        snoozedUntil!.isAfter(now)) {
      return true;
    }
    return false;
  }
}

class AlertItem {
  const AlertItem({
    required this.reminderKey,
    required this.severity,
    required this.category,
    required this.title,
    required this.subtitle,
    required this.daysRemaining,
    required this.targetRoute,
    this.targetDate,
  });

  final String reminderKey;
  final AlertSeverity severity;
  final AlertCategory category;
  final String title;
  final String subtitle;
  final int daysRemaining;
  final String targetRoute;
  final DateTime? targetDate;
}
