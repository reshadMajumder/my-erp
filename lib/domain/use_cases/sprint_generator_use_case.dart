import '../../core/utils/db_parsers.dart';
import '../models/sprint.dart';

class GeneratedSprintDraft {
  const GeneratedSprintDraft({
    required this.sprintNumber,
    required this.title,
    required this.startDate,
    required this.endDate,
    required this.status,
  });

  final int sprintNumber;
  final String title;
  final DateTime startDate;
  final DateTime endDate;
  final SprintStatus status;
}

class SprintGeneratorUseCase {
  const SprintGeneratorUseCase();

  List<GeneratedSprintDraft> generateSprints({
    required DateTime startDate,
    required DateTime endDate,
    required int count,
    int startingSprintNumber = 1,
    DateTime? referenceToday,
  }) {
    final start = dateOnly(startDate);
    final end = dateOnly(endDate);
    final today = dateOnly(referenceToday ?? DateTime.now());
    final sprintCount = count.clamp(1, 12);
    final rawDays = daysBetweenDateOnly(start, end) + 1;

    final drafts = <GeneratedSprintDraft>[];
    var cursor = start;

    if (rawDays < sprintCount) {
      for (var i = 0; i < sprintCount; i++) {
        final number = startingSprintNumber + i;
        final sStart = cursor;
        final sEnd = addCalendarDays(sStart, 6);
        cursor = addCalendarDays(sEnd, 1);
        drafts.add(
          GeneratedSprintDraft(
            sprintNumber: number,
            title: _defaultTitle(
              number: number,
              index: i,
              count: sprintCount,
              startingSprintNumber: startingSprintNumber,
            ),
            startDate: sStart,
            endDate: sEnd,
            status: (startingSprintNumber == 1 && i == 0 && !sStart.isAfter(today))
                ? SprintStatus.inProgress
                : SprintStatus.planned,
          ),
        );
      }
      return drafts;
    }

    final baseLen = rawDays ~/ sprintCount;
    final remainder = rawDays % sprintCount;

    for (var i = 0; i < sprintCount; i++) {
      final number = startingSprintNumber + i;
      final len = baseLen + (i < remainder ? 1 : 0);
      final sStart = cursor;
      final sEnd = i == sprintCount - 1 ? end : addCalendarDays(sStart, len - 1);
      cursor = addCalendarDays(sEnd, 1);
      drafts.add(
        GeneratedSprintDraft(
          sprintNumber: number,
          title: _defaultTitle(
            number: number,
            index: i,
            count: sprintCount,
            startingSprintNumber: startingSprintNumber,
          ),
          startDate: sStart,
          endDate: sEnd,
          status: (startingSprintNumber == 1 && i == 0 && !sStart.isAfter(today))
              ? SprintStatus.inProgress
              : SprintStatus.planned,
        ),
      );
    }

    return drafts;
  }

  String _defaultTitle({
    required int number,
    required int index,
    required int count,
    required int startingSprintNumber,
  }) {
    if (startingSprintNumber == 1) {
      const twoSprint = ['Core Build', 'Polish & Launch'];
      const threeSprint = [
        'Foundation & Setup',
        'Core Features',
        'QA & Delivery',
      ];
      const fourSprint = [
        'Architecture & Setup',
        'Core Modules',
        'Integrations & Polish',
        'Testing & Launch',
      ];
      if (count == 2) return 'Sprint $number: ${twoSprint[index]}';
      if (count == 3) return 'Sprint $number: ${threeSprint[index]}';
      if (count == 4) return 'Sprint $number: ${fourSprint[index]}';
    }
    return 'Sprint $number: Milestone $number';
  }
}
