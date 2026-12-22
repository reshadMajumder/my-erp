import '../../core/utils/db_parsers.dart';
import '../models/project.dart';
import '../models/sprint.dart';

class SprintShiftPreview {
  const SprintShiftPreview({
    required this.sprint,
    required this.newStartDate,
    required this.newEndDate,
    required this.newTotalDelayDays,
    required this.newStatus,
    required this.isTarget,
  });

  final Sprint sprint;
  final DateTime newStartDate;
  final DateTime newEndDate;
  final int newTotalDelayDays;
  final SprintStatus newStatus;
  final bool isTarget;
}

class SprintDelayPlan {
  const SprintDelayPlan({
    required this.projectId,
    required this.targetSprint,
    required this.extraDays,
    required this.cascadeToFuture,
    required this.shifts,
    required this.oldProjectEndDate,
    required this.newProjectEndDate,
    required this.newProjectTotalDelayDays,
  });

  final String projectId;
  final Sprint targetSprint;
  final int extraDays;
  final bool cascadeToFuture;
  final List<SprintShiftPreview> shifts;
  final DateTime oldProjectEndDate;
  final DateTime newProjectEndDate;
  final int newProjectTotalDelayDays;

  bool get projectEndDateChanged =>
      newProjectEndDate.isAfter(oldProjectEndDate);
}

class SprintDelayUseCase {
  const SprintDelayUseCase();

  SprintDelayPlan calculateDelay({
    required Project project,
    required List<Sprint> allSprints,
    required Sprint targetSprint,
    required int extraDays,
    required bool cascadeToFuture,
  }) {
    if (extraDays <= 0) {
      throw ArgumentError.value(
        extraDays,
        'extraDays',
        'Extra days must be greater than zero.',
      );
    }

    final shifts = <SprintShiftPreview>[];

    final targetNewEnd = addCalendarDays(targetSprint.currentEndDate, extraDays);
    final targetNewDelay = targetSprint.totalDelayDays + extraDays;
    final targetNewStatus = targetSprint.status == SprintStatus.completed
        ? SprintStatus.completed
        : SprintStatus.delayed;

    shifts.add(
      SprintShiftPreview(
        sprint: targetSprint,
        newStartDate: targetSprint.startDate,
        newEndDate: targetNewEnd,
        newTotalDelayDays: targetNewDelay,
        newStatus: targetNewStatus,
        isTarget: true,
      ),
    );

    if (cascadeToFuture) {
      final subsequent = allSprints
          .where(
            (s) =>
                s.projectId == project.id &&
                s.id != targetSprint.id &&
                s.sprintNumber > targetSprint.sprintNumber &&
                s.status != SprintStatus.completed,
          )
          .toList()
        ..sort((a, b) => a.sprintNumber.compareTo(b.sprintNumber));

      for (final s in subsequent) {
        shifts.add(
          SprintShiftPreview(
            sprint: s,
            newStartDate: addCalendarDays(s.startDate, extraDays),
            newEndDate: addCalendarDays(s.currentEndDate, extraDays),
            newTotalDelayDays: s.totalDelayDays + extraDays,
            newStatus: s.status,
            isTarget: false,
          ),
        );
      }
    }

    DateTime newProjectEnd = project.currentEndDate;
    int newProjectDelay = project.totalDelayDays;

    if (cascadeToFuture) {
      newProjectEnd = addCalendarDays(project.currentEndDate, extraDays);
      newProjectDelay = project.totalDelayDays + extraDays;
    } else if (targetNewEnd.isAfter(project.currentEndDate)) {
      final extraProjectDays =
          daysBetweenDateOnly(project.currentEndDate, targetNewEnd);
      newProjectEnd = targetNewEnd;
      newProjectDelay = project.totalDelayDays + extraProjectDays;
    }

    // Ensure project end covers the latest shifted sprint end date.
    for (final shift in shifts) {
      if (shift.newEndDate.isAfter(newProjectEnd)) {
        final diff = daysBetweenDateOnly(newProjectEnd, shift.newEndDate);
        newProjectEnd = shift.newEndDate;
        newProjectDelay += diff;
      }
    }

    return SprintDelayPlan(
      projectId: project.id,
      targetSprint: targetSprint,
      extraDays: extraDays,
      cascadeToFuture: cascadeToFuture,
      shifts: shifts,
      oldProjectEndDate: project.currentEndDate,
      newProjectEndDate: newProjectEnd,
      newProjectTotalDelayDays: newProjectDelay,
    );
  }
}
