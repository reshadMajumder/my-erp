import '../../core/utils/db_parsers.dart';
import '../../core/utils/formatters.dart';
import '../models/ai_models.dart';
import '../models/infra_asset.dart';
import '../models/payment.dart';
import '../models/project.dart';
import '../models/sprint.dart';

class ProactiveCheckinCandidate {
  const ProactiveCheckinCandidate({
    required this.dedupeKey,
    required this.content,
    required this.quickReplies,
    this.relatedProjectId,
    this.dueSelfTask,
  });

  final String dedupeKey;
  final String content;
  final List<String> quickReplies;
  final String? relatedProjectId;
  final AiSelfTask? dueSelfTask;
}

class ProactiveCheckinUseCase {
  const ProactiveCheckinUseCase();

  List<ProactiveCheckinCandidate> findDueCheckins({
    required DateTime now,
    required List<Project> projects,
    required List<Sprint> sprints,
    required List<ClientPayment> payments,
    required List<InfraAsset> infraAssets,
    required List<AiSelfTask> selfTasks,
    required Set<String> existingDedupeKeys,
  }) {
    final today = dateOnly(now);
    final projectsById = {for (final p in projects) p.id: p};
    final out = <ProactiveCheckinCandidate>[];

    // 1. Due AI self-scheduled tasks
    for (final task in selfTasks) {
      if (!task.isPending) continue;
      if (task.triggerAt.isAfter(now)) continue;
      final key =
          'selftask:${task.id}:${formatSqlDate(task.triggerAt)}:${task.triggerAt.hour}';
      if (existingDedupeKeys.contains(key)) continue;

      final projectLabel =
          task.projectTitle != null ? ' for ${task.projectTitle}' : '';
      out.add(
        ProactiveCheckinCandidate(
          dedupeKey: key,
          content:
              'Boss, scheduled check-in$projectLabel: ${task.title}.\n${task.promptContext}',
          quickReplies: const [
            'On track',
            'Need +2 days',
            'Mark this done',
          ],
          relatedProjectId: task.projectId,
          dueSelfTask: task,
        ),
      );
    }

    // 2. Active sprint countdown check-ins (2 days, 24h/1 day, today, overdue)
    for (final s in sprints) {
      if (s.isCompleted) continue;
      final p = projectsById[s.projectId];
      if (p != null && p.isFinished) continue;

      final days = daysBetweenDateOnly(today, s.currentEndDate);
      if (days > 2) continue;

      final projectName = s.projectTitle ?? p?.title ?? 'Project';
      String bucket;
      String message;
      List<String> replies;

      if (days < 0) {
        final late = days.abs();
        bucket = 'overdue';
        message =
            'Boss, ${s.title} ($projectName) is $late ${late == 1 ? 'day' : 'days'} overdue with ${s.completedGoals}/${s.totalGoals} goals done. Should I mark it complete or rebalance extra days?';
        replies = [
          'Add +2d to ${s.title}',
          'Add +4d to ${s.title}',
          'Mark ${s.title} completed',
        ];
      } else if (days == 0) {
        bucket = 'd0';
        message =
            'Boss, ${s.title} ($projectName) wraps up today (${s.completedGoals}/${s.totalGoals} goals done). Are we shipping it or should I shift the schedule?';
        replies = [
          'Yes, finishing today',
          'Need +2d on ${s.title}',
          'Need +3d on ${s.title}',
        ];
      } else if (days == 1) {
        bucket = 'd1';
        message =
            'Quick check, Boss. ${s.title} ($projectName) ends tomorrow — 24 hours left (${s.completedGoals}/${s.totalGoals} goals done). Are we really making this deadline?';
        replies = [
          'Yes, on track',
          'Need +2d on ${s.title}',
          'Need +5d on ${s.title}',
        ];
      } else {
        bucket = 'd2';
        message =
            'Hey Boss, how is ${s.title} ($projectName) moving? 2 days left and ${s.completedGoals}/${s.totalGoals} goals done. Are we finishing on time?';
        replies = [
          'Yes, we can complete it',
          'Need +2d on ${s.title}',
          'Check sprint status',
        ];
      }

      final key =
          'checkin:sprint:${s.id}:${formatSqlDate(s.currentEndDate)}:$bucket';
      if (existingDedupeKeys.contains(key)) continue;

      out.add(
        ProactiveCheckinCandidate(
          dedupeKey: key,
          content: message,
          quickReplies: replies,
          relatedProjectId: s.projectId,
        ),
      );
    }

    // 3. Planned client payments due today or overdue
    for (final pay in payments) {
      if (pay.status != PaymentStatus.planned || pay.dueDate == null) continue;
      final p = projectsById[pay.projectId];
      if (p != null && p.status == ProjectStatus.cancelled) continue;
      final days = daysBetweenDateOnly(today, pay.dueDate!);
      if (days > 0) continue;

      final bucket = days == 0 ? 'd0' : 'overdue';
      final key = 'checkin:pay:${pay.id}:${formatSqlDate(pay.dueDate!)}:$bucket';
      if (existingDedupeKeys.contains(key)) continue;

      final amt = formatCurrency(pay.amount, pay.currency);
      out.add(
        ProactiveCheckinCandidate(
          dedupeKey: key,
          content: days == 0
              ? 'Boss, $amt (${pay.label} for ${pay.projectTitle ?? p?.title ?? 'Project'}) is expected today. Did it land?'
              : 'Boss, $amt (${pay.label} for ${pay.projectTitle ?? p?.title ?? 'Project'}) is ${days.abs()}d overdue. Should I mark it received or set a follow-up to nudge the client?',
          quickReplies: const [
            'Yes, mark as received',
            'Remind me in 2 days',
          ],
          relatedProjectId: pay.projectId,
        ),
      );
    }

    // 4. Expiring domains & hosting (<= 7 days)
    for (final a in infraAssets) {
      if (a.status != InfraStatus.active) continue;
      final days = daysBetweenDateOnly(today, a.renewalDate);
      if (days > 7) continue;

      final bucket = days <= 1 ? 'crit' : 'w7';
      final key = 'checkin:infra:${a.id}:${formatSqlDate(a.renewalDate)}:$bucket';
      if (existingDedupeKeys.contains(key)) continue;

      final cost = a.cost > 0 ? ' (${formatCurrency(a.cost, a.currency)})' : '';
      out.add(
        ProactiveCheckinCandidate(
          dedupeKey: key,
          content: days < 0
              ? 'Boss, ${a.name} (${a.provider})$cost expired ${days.abs()}d ago. Renew it before anything goes down — want me to mark it renewed once paid?'
              : 'Boss, ${a.name} (${a.provider})$cost renews in $days ${days == 1 ? 'day' : 'days'}. Should I remind you tomorrow or mark it renewed?',
          quickReplies: const [
            'Mark renewed',
            'Remind me tomorrow',
          ],
          relatedProjectId: a.projectId,
        ),
      );
    }

    return out;
  }
}
