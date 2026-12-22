import '../../core/utils/db_parsers.dart';
import '../../core/utils/formatters.dart';
import '../models/app_settings.dart';
import '../models/infra_asset.dart';
import '../models/payment.dart';
import '../models/project.dart';
import '../models/reminder.dart';
import '../models/sprint.dart';
import '../models/team.dart';

class ReminderEngineUseCase {
  const ReminderEngineUseCase();

  List<AlertItem> buildAlerts({
    required DateTime now,
    required AppSettings settings,
    required List<Project> projects,
    required List<Sprint> sprints,
    required List<ClientPayment> payments,
    required List<AssignmentFinancials> assignments,
    required List<MemberPayout> payouts,
    required List<InfraAsset> infraAssets,
    required Map<String, ReminderState> states,
  }) {
    final today = dateOnly(now);
    final alerts = <AlertItem>[];
    final projectsById = {for (final p in projects) p.id: p};

    // 1. Sprint deadline countdowns, delays & overdue starts
    for (final sprint in sprints) {
      if (sprint.isCompleted) continue;
      final project = projectsById[sprint.projectId];
      if (project != null && project.isFinished) continue;

      final projectName = sprint.projectTitle ?? project?.title ?? 'Project';
      final days = daysBetweenDateOnly(today, sprint.currentEndDate);
      final isFlaggedDelayed = sprint.status == SprintStatus.delayed;

      if (days <= settings.sprintWarnDays || isFlaggedDelayed) {
        final key =
            'sprint:${sprint.id}:${formatSqlDate(sprint.currentEndDate)}';
        if (_isHidden(key, states, now)) continue;

        final severity = days <= 0
            ? AlertSeverity.critical
            : (days <= 2 || isFlaggedDelayed
                ? AlertSeverity.urgent
                : AlertSeverity.upcoming);

        final title = days < 0
            ? '${sprint.title} ($projectName) is overdue by ${days.abs()} ${days.abs() == 1 ? 'day' : 'days'}'
            : days == 0
                ? '${sprint.title} ($projectName) is due today'
                : '$days ${days == 1 ? 'day' : 'days'} left for ${sprint.title} ($projectName)';

        final subtitle = sprint.totalDelayDays > 0
            ? 'Extended +${sprint.totalDelayDays}d • ${sprint.completedGoals}/${sprint.totalGoals} goals done'
            : 'Target ${formatDate(sprint.currentEndDate)} • ${sprint.completedGoals}/${sprint.totalGoals} goals done';

        alerts.add(
          AlertItem(
            reminderKey: key,
            severity: severity,
            category: AlertCategory.sprint,
            title: title,
            subtitle: subtitle,
            daysRemaining: days,
            targetRoute: '/projects/${sprint.projectId}?tab=1',
            targetDate: sprint.currentEndDate,
          ),
        );
      } else if (sprint.status == SprintStatus.planned) {
        final daysSinceStart = daysBetweenDateOnly(sprint.startDate, today);
        if (daysSinceStart >= 0) {
          final key =
              'sprint_start:${sprint.id}:${formatSqlDate(sprint.startDate)}';
          if (!_isHidden(key, states, now)) {
            alerts.add(
              AlertItem(
                reminderKey: key,
                severity: daysSinceStart >= 2
                    ? AlertSeverity.urgent
                    : AlertSeverity.upcoming,
                category: AlertCategory.sprint,
                title: daysSinceStart == 0
                    ? '${sprint.title} ($projectName) starts today'
                    : '${sprint.title} ($projectName) was scheduled to start ${daysSinceStart}d ago',
                subtitle:
                    'Still marked Planned • Start ${formatDate(sprint.startDate)}',
                daysRemaining: -daysSinceStart,
                targetRoute: '/projects/${sprint.projectId}?tab=1',
                targetDate: sprint.startDate,
              ),
            );
          }
        }
      }
    }

    // 2. Project revised target deadlines
    for (final project in projects) {
      if (project.isFinished) continue;
      final days = daysBetweenDateOnly(today, project.currentEndDate);
      if (days <= settings.sprintWarnDays + 4) {
        final key =
            'project:${project.id}:${formatSqlDate(project.currentEndDate)}';
        if (_isHidden(key, states, now)) continue;

        final severity = days <= 0
            ? AlertSeverity.critical
            : (days <= 3 ? AlertSeverity.urgent : AlertSeverity.upcoming);

        final title = days < 0
            ? '${project.title} deadline passed ${days.abs()}d ago'
            : days == 0
                ? '${project.title} delivery is due today'
                : '${project.title} due in $days ${days == 1 ? 'day' : 'days'}';

        alerts.add(
          AlertItem(
            reminderKey: key,
            severity: severity,
            category: AlertCategory.project,
            title: title,
            subtitle: project.isDelayed
                ? 'Original ${formatDate(project.originalEndDate)} • Revised ${formatDate(project.currentEndDate)}'
                : 'Client: ${project.clientName ?? 'Client'} • Target ${formatDate(project.currentEndDate)}',
            daysRemaining: days,
            targetRoute: '/projects/${project.id}',
            targetDate: project.currentEndDate,
          ),
        );
      }
    }

    // 3. Expected / planned client payments (skip cancelled projects)
    for (final payment in payments) {
      if (payment.status != PaymentStatus.planned || payment.dueDate == null) {
        continue;
      }
      final project = projectsById[payment.projectId];
      if (project != null && project.status == ProjectStatus.cancelled) {
        continue;
      }
      final days = daysBetweenDateOnly(today, payment.dueDate!);
      if (days <= settings.paymentWarnDays) {
        final key =
            'payment:${payment.id}:${formatSqlDate(payment.dueDate!)}';
        if (_isHidden(key, states, now)) continue;

        final severity = days < 0
            ? AlertSeverity.critical
            : (days <= 2 ? AlertSeverity.urgent : AlertSeverity.upcoming);

        final projectName =
            payment.projectTitle ?? project?.title ?? 'Project';
        final amountStr = formatCurrency(payment.amount, payment.currency);

        alerts.add(
          AlertItem(
            reminderKey: key,
            severity: severity,
            category: AlertCategory.payment,
            title: days < 0
                ? 'Overdue payment: $amountStr (${payment.label})'
                : days == 0
                    ? 'Payment due today: $amountStr (${payment.label})'
                    : 'Payment in ${days}d: $amountStr (${payment.label})',
            subtitle: '$projectName • Expected ${formatDate(payment.dueDate!)}',
            daysRemaining: days,
            targetRoute: '/projects/${payment.projectId}?tab=2',
            targetDate: payment.dueDate,
          ),
        );
      }
    }

    // 4. Scheduled team/commission payouts & unscheduled owed balances (deduplicated)
    final scheduledUnpaidByAssignment = <String, double>{};
    for (final payout in payouts) {
      if (payout.isPaid) continue;
      scheduledUnpaidByAssignment[payout.assignmentId] =
          (scheduledUnpaidByAssignment[payout.assignmentId] ?? 0.0) +
              payout.amount;

      if (payout.dueDate == null) continue;
      final days = daysBetweenDateOnly(today, payout.dueDate!);
      if (days <= settings.paymentWarnDays) {
        final key = 'payout:${payout.id}:${formatSqlDate(payout.dueDate!)}';
        if (_isHidden(key, states, now)) continue;

        final severity = days < 0
            ? AlertSeverity.critical
            : (days <= 2 ? AlertSeverity.urgent : AlertSeverity.upcoming);

        alerts.add(
          AlertItem(
            reminderKey: key,
            severity: severity,
            category: AlertCategory.payout,
            title:
                'Payout due for ${payout.teamMemberName ?? 'Member'}: ${formatCurrency(payout.amount, payout.currency)}',
            subtitle:
                '${payout.projectTitle ?? 'Project'} • ${formatCountdown(payout.dueDate!, now: today)}',
            daysRemaining: days,
            targetRoute: '/projects/${payout.projectId}?tab=3',
            targetDate: payout.dueDate,
          ),
        );
      }
    }

    for (final af in assignments) {
      final alreadyScheduled =
          scheduledUnpaidByAssignment[af.assignment.id] ?? 0.0;
      final unscheduledOwed = af.remainingPayable - alreadyScheduled;
      if (unscheduledOwed <= 0.01) continue;
      final key =
          'owed:${af.assignment.id}:${unscheduledOwed.toStringAsFixed(0)}';
      if (_isHidden(key, states, now)) continue;

      alerts.add(
        AlertItem(
          reminderKey: key,
          severity: AlertSeverity.upcoming,
          category: AlertCategory.payout,
          title:
              'Owed ${formatCurrency(unscheduledOwed, af.currency)} to ${af.assignment.teamMemberName ?? 'Member'}',
          subtitle:
              '${af.assignment.projectTitle ?? projectsById[af.assignment.projectId]?.title ?? 'Project'} • ${af.assignment.compensationType.label}',
          daysRemaining: 999,
          targetRoute: '/projects/${af.assignment.projectId}?tab=3',
        ),
      );
    }

    // 5. Domain, Hosting & Infrastructure renewals
    for (final asset in infraAssets) {
      if (asset.status != InfraStatus.active) continue;
      final warnDays = asset.reminderDaysBefore > 0
          ? asset.reminderDaysBefore
          : settings.infraWarnDays;
      final days = daysBetweenDateOnly(today, asset.renewalDate);
      if (days <= warnDays) {
        final key = 'infra:${asset.id}:${formatSqlDate(asset.renewalDate)}';
        if (_isHidden(key, states, now)) continue;

        final severity = days <= 1
            ? AlertSeverity.critical
            : (days <= 7 ? AlertSeverity.urgent : AlertSeverity.upcoming);

        final title = days < 0
            ? '${asset.name} (${asset.assetType.label}) expired ${days.abs()}d ago!'
            : days == 0
                ? '${asset.name} renews today!'
                : '${asset.name} renews in $days ${days == 1 ? 'day' : 'days'}';

        final costLabel = asset.cost > 0
            ? ' • ${formatCurrency(asset.cost, asset.currency)} (${asset.paidBy.label})'
            : ' • ${asset.paidBy.label}';

        alerts.add(
          AlertItem(
            reminderKey: key,
            severity: severity,
            category: AlertCategory.infra,
            title: title,
            subtitle:
                '${asset.provider}${asset.projectTitle != null ? ' • ${asset.projectTitle}' : ''}$costLabel',
            daysRemaining: days,
            targetRoute: asset.projectId != null
                ? '/projects/${asset.projectId}?tab=4'
                : '/infra',
            targetDate: asset.renewalDate,
          ),
        );
      }
    }

    alerts.sort((a, b) {
      final sev = a.severity.rank.compareTo(b.severity.rank);
      if (sev != 0) return sev;
      return a.daysRemaining.compareTo(b.daysRemaining);
    });

    return alerts;
  }

  bool _isHidden(String key, Map<String, ReminderState> states, DateTime now) {
    final state = states[key];
    if (state == null) return false;
    return state.isHidden(now);
  }
}
