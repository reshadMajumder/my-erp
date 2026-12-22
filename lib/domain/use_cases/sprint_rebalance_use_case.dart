import 'dart:math';

import '../../core/utils/db_parsers.dart';
import '../../core/utils/formatters.dart';
import '../models/ai_models.dart';
import '../models/project.dart';
import '../models/sprint.dart';

class RebalancedSprintShift {
  const RebalancedSprintShift({
    required this.sprint,
    required this.newStartDate,
    required this.newEndDate,
    required this.newTotalDelayDays,
    required this.newStatus,
    required this.isTarget,
    this.daysBorrowedFromThis = 0,
  });

  final Sprint sprint;
  final DateTime newStartDate;
  final DateTime newEndDate;
  final int newTotalDelayDays;
  final SprintStatus newStatus;
  final bool isTarget;
  final int daysBorrowedFromThis;
}

class SprintRebalanceResult {
  const SprintRebalanceResult({
    required this.projectId,
    required this.targetSprint,
    required this.extraDays,
    required this.mode,
    required this.shifts,
    required this.oldProjectEndDate,
    required this.newProjectEndDate,
    required this.newProjectTotalDelayDays,
    required this.totalBorrowedDays,
  });

  final String projectId;
  final Sprint targetSprint;
  final int extraDays;
  final RebalanceMode mode;
  final List<RebalancedSprintShift> shifts;
  final DateTime oldProjectEndDate;
  final DateTime newProjectEndDate;
  final int newProjectTotalDelayDays;
  final int totalBorrowedDays;

  bool get projectEndDateChanged =>
      newProjectEndDate.isAfter(oldProjectEndDate);

  List<String> toPreviewLines() {
    final lines = <String>[];
    for (final s in shifts) {
      final oldRange =
          '${formatMonthDay(s.sprint.startDate)}→${formatMonthDay(s.sprint.currentEndDate)}';
      final newRange =
          '${formatMonthDay(s.newStartDate)}→${formatMonthDay(s.newEndDate)}';
      final tag = s.isTarget
          ? ' (+${extraDays}d)'
          : (s.daysBorrowedFromThis > 0
              ? ' (borrowed ${s.daysBorrowedFromThis}d)'
              : ' (shifted)');
      lines.add('${s.sprint.title}: $oldRange → $newRange$tag');
    }
    if (projectEndDateChanged) {
      lines.add(
        'Project deadline: ${formatDate(oldProjectEndDate)} → ${formatDate(newProjectEndDate)}',
      );
    } else {
      lines.add(
        'Project deadline protected: stays ${formatDate(oldProjectEndDate)}',
      );
    }
    return lines;
  }
}

class SprintRebalanceUseCase {
  const SprintRebalanceUseCase({this.minSprintDays = 2});

  final int minSprintDays;

  RebalanceMode recommendMode({
    required Project project,
    required List<Sprint> allSprints,
    required Sprint targetSprint,
    required int extraDays,
  }) {
    final borrowResult = calculate(
      project: project,
      allSprints: allSprints,
      targetSprint: targetSprint,
      extraDays: extraDays,
      mode: RebalanceMode.borrowFromNext,
    );
    return borrowResult.projectEndDateChanged
        ? RebalanceMode.cascade
        : RebalanceMode.borrowFromNext;
  }

  SprintRebalanceResult calculate({
    required Project project,
    required List<Sprint> allSprints,
    required Sprint targetSprint,
    required int extraDays,
    required RebalanceMode mode,
  }) {
    if (extraDays <= 0) {
      throw ArgumentError.value(
        extraDays,
        'extraDays',
        'Extra days must be greater than zero.',
      );
    }

    final shifts = <RebalancedSprintShift>[];
    final targetNewEnd = addCalendarDays(targetSprint.currentEndDate, extraDays);
    final targetNewDelay = targetSprint.totalDelayDays + extraDays;
    final targetNewStatus = targetSprint.status == SprintStatus.completed
        ? SprintStatus.completed
        : SprintStatus.delayed;

    shifts.add(
      RebalancedSprintShift(
        sprint: targetSprint,
        newStartDate: targetSprint.startDate,
        newEndDate: targetNewEnd,
        newTotalDelayDays: targetNewDelay,
        newStatus: targetNewStatus,
        isTarget: true,
      ),
    );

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

    var newProjectEnd = project.currentEndDate;
    var newProjectDelay = project.totalDelayDays;
    var totalBorrowed = 0;

    if (mode == RebalanceMode.cascade) {
      for (final s in subsequent) {
        shifts.add(
          RebalancedSprintShift(
            sprint: s,
            newStartDate: addCalendarDays(s.startDate, extraDays),
            newEndDate: addCalendarDays(s.currentEndDate, extraDays),
            newTotalDelayDays: s.totalDelayDays + extraDays,
            newStatus: s.status,
            isTarget: false,
          ),
        );
      }
      newProjectEnd = addCalendarDays(project.currentEndDate, extraDays);
      newProjectDelay = project.totalDelayDays + extraDays;
    } else {
      // Borrow / compress buffer from subsequent incomplete sprints first.
      var remainingToShift = extraDays;
      for (final s in subsequent) {
        if (remainingToShift <= 0) break;
        final currentDuration =
            daysBetweenDateOnly(s.startDate, s.currentEndDate);
        final slack = max(0, currentDuration - minSprintDays);
        final absorbedHere = min(remainingToShift, slack);
        final pushEndBy = remainingToShift - absorbedHere;

        shifts.add(
          RebalancedSprintShift(
            sprint: s,
            newStartDate: addCalendarDays(s.startDate, remainingToShift),
            newEndDate: addCalendarDays(s.currentEndDate, pushEndBy),
            newTotalDelayDays: s.totalDelayDays + pushEndBy,
            newStatus: s.status,
            isTarget: false,
            daysBorrowedFromThis: absorbedHere,
          ),
        );

        totalBorrowed += absorbedHere;
        remainingToShift = pushEndBy;
      }

      if (remainingToShift > 0 && subsequent.isNotEmpty) {
        newProjectEnd = addCalendarDays(project.currentEndDate, remainingToShift);
        newProjectDelay = project.totalDelayDays + remainingToShift;
      } else if (subsequent.isEmpty &&
          targetNewEnd.isAfter(project.currentEndDate)) {
        final overflow =
            daysBetweenDateOnly(project.currentEndDate, targetNewEnd);
        newProjectEnd = targetNewEnd;
        newProjectDelay = project.totalDelayDays + overflow;
      }
    }

    // Always guarantee project end date covers the latest shifted sprint end date.
    for (final shift in shifts) {
      if (shift.newEndDate.isAfter(newProjectEnd)) {
        final diff = daysBetweenDateOnly(newProjectEnd, shift.newEndDate);
        newProjectEnd = shift.newEndDate;
        newProjectDelay += diff;
      }
    }

    return SprintRebalanceResult(
      projectId: project.id,
      targetSprint: targetSprint,
      extraDays: extraDays,
      mode: mode,
      shifts: shifts,
      oldProjectEndDate: project.currentEndDate,
      newProjectEndDate: newProjectEnd,
      newProjectTotalDelayDays: newProjectDelay,
      totalBorrowedDays: totalBorrowed,
    );
  }
}
