import '../../core/utils/db_parsers.dart';
import '../../core/utils/formatters.dart';
import '../models/infra_asset.dart';
import '../models/payment.dart';
import '../models/project.dart';
import '../models/sprint.dart';

class ScheduledNotificationSpec {
  const ScheduledNotificationSpec({
    required this.id,
    required this.key,
    required this.title,
    required this.body,
    required this.scheduledAt,
    required this.payloadRoute,
  });

  final int id;
  final String key;
  final String title;
  final String body;
  final DateTime scheduledAt;
  final String payloadRoute;
}

class NotificationSchedulePlanner {
  const NotificationSchedulePlanner({this.maxPending = 40});

  /// Safe cap well below iOS's 64 pending local notification limit.
  final int maxPending;

  /// Deterministic positive 31-bit integer ID from a string key.
  static int stableId(String key) {
    var hash = 0x811c9dc5;
    for (final codeUnit in key.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  List<ScheduledNotificationSpec> buildSchedule({
    required DateTime now,
    required List<Project> projects,
    required List<Sprint> sprints,
    required List<ClientPayment> payments,
    required List<InfraAsset> infraAssets,
  }) {
    final specs = <ScheduledNotificationSpec>[];
    final projectsById = {for (final p in projects) p.id: p};

    void addSpec({
      required String key,
      required DateTime targetDate,
      required int daysBefore,
      required String title,
      required String body,
      required String route,
    }) {
      final fireDate = addCalendarDays(dateOnly(targetDate), -daysBefore);
      final scheduledAt = DateTime(fireDate.year, fireDate.month, fireDate.day, 9, 0);
      if (!scheduledAt.isAfter(now)) return;
      specs.add(
        ScheduledNotificationSpec(
          id: stableId(key),
          key: key,
          title: title,
          body: body,
          scheduledAt: scheduledAt,
          payloadRoute: route,
        ),
      );
    }

    // 1. Active sprints: 3 days before, 1 day before, and day-of deadline.
    for (final sprint in sprints) {
      if (sprint.isCompleted) continue;
      final project = projectsById[sprint.projectId];
      if (project != null && project.isFinished) continue;
      final projectName = sprint.projectTitle ?? project?.title ?? 'Project';

      for (final d in const [3, 1, 0]) {
        final label = d == 0
            ? 'due today'
            : (d == 1 ? 'due tomorrow' : 'due in $d days');
        addSpec(
          key: 'sched:sprint:${sprint.id}:${formatSqlDate(sprint.currentEndDate)}:$d',
          targetDate: sprint.currentEndDate,
          daysBefore: d,
          title: '${sprint.title} is $label',
          body: '$projectName • Target ${formatDate(sprint.currentEndDate)}',
          route: '/projects/${sprint.projectId}?tab=1',
        );
      }
    }

    // 2. Planned client payments: 2 days before and day-of due date.
    for (final payment in payments) {
      if (payment.status != PaymentStatus.planned || payment.dueDate == null) {
        continue;
      }
      final project = projectsById[payment.projectId];
      if (project != null && project.status == ProjectStatus.cancelled) {
        continue;
      }
      final amountStr = formatCurrency(payment.amount, payment.currency);
      final projectName = payment.projectTitle ?? project?.title ?? 'Project';

      for (final d in const [2, 0]) {
        final label = d == 0 ? 'due today' : 'due in 2 days';
        addSpec(
          key: 'sched:payment:${payment.id}:${formatSqlDate(payment.dueDate!)}:$d',
          targetDate: payment.dueDate!,
          daysBefore: d,
          title: 'Payment $label: $amountStr',
          body: '${payment.label} • $projectName',
          route: '/projects/${payment.projectId}?tab=2',
        );
      }
    }

    // 3. Domains, hosting & infra renewals: 30d, 7d, 1d before, and day-of.
    for (final asset in infraAssets) {
      if (asset.status != InfraStatus.active) continue;
      final costStr = asset.cost > 0
          ? ' (${formatCurrency(asset.cost, asset.currency)})'
          : '';

      for (final d in const [30, 7, 1, 0]) {
        if (asset.reminderDaysBefore > 0 && d > asset.reminderDaysBefore && d != 0) {
          continue;
        }
        final label = d == 0
            ? 'renews today!'
            : (d == 1 ? 'renews tomorrow!' : 'renews in $d days');
        addSpec(
          key: 'sched:infra:${asset.id}:${formatSqlDate(asset.renewalDate)}:$d',
          targetDate: asset.renewalDate,
          daysBefore: d,
          title: '${asset.name} $label',
          body: '${asset.provider} • ${asset.paidBy.label}$costStr',
          route: asset.projectId != null
              ? '/projects/${asset.projectId}?tab=4'
              : '/infra',
        );
      }
    }

    specs.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    if (specs.length > maxPending) {
      return specs.sublist(0, maxPending);
    }
    return specs;
  }
}
