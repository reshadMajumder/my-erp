import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/domain/models/sprint.dart';
import 'package:my_erp/domain/use_cases/sprint_generator_use_case.dart';

void main() {
  const useCase = SprintGeneratorUseCase();

  test('splits 60-day range evenly into 3 contiguous sprints with smart titles',
      () {
    final start = DateTime(2026, 3, 1);
    final end = DateTime(2026, 4, 29); // 60 days inclusive
    final today = DateTime(2026, 3, 1);

    final drafts = useCase.generateSprints(
      startDate: start,
      endDate: end,
      count: 3,
      referenceToday: today,
    );

    expect(drafts.length, 3);
    expect(drafts[0].sprintNumber, 1);
    expect(drafts[0].title, 'Sprint 1: Foundation & Setup');
    expect(drafts[0].status, SprintStatus.inProgress);
    expect(drafts[0].startDate, start);
    expect(drafts[0].endDate, DateTime(2026, 3, 20));

    expect(drafts[1].sprintNumber, 2);
    expect(drafts[1].title, 'Sprint 2: Core Features');
    expect(drafts[1].status, SprintStatus.planned);
    expect(drafts[1].startDate, DateTime(2026, 3, 21));
    expect(drafts[1].endDate, DateTime(2026, 4, 9));

    expect(drafts[2].sprintNumber, 3);
    expect(drafts[2].title, 'Sprint 3: QA & Delivery');
    expect(drafts[2].status, SprintStatus.planned);
    expect(drafts[2].startDate, DateTime(2026, 4, 10));
    expect(drafts[2].endDate, end);
  });

  test('distributes remainder days across earliest sprints (10 days / 3 -> 4,3,3)',
      () {
    final start = DateTime(2026, 5, 1);
    final end = DateTime(2026, 5, 10); // 10 days inclusive

    final drafts = useCase.generateSprints(
      startDate: start,
      endDate: end,
      count: 3,
      referenceToday: DateTime(2026, 4, 1),
    );

    expect(drafts.length, 3);
    expect(drafts[0].endDate.difference(drafts[0].startDate).inDays + 1, 4);
    expect(drafts[1].endDate.difference(drafts[1].startDate).inDays + 1, 3);
    expect(drafts[2].endDate.difference(drafts[2].startDate).inDays + 1, 3);
    expect(drafts[0].status, SprintStatus.planned);
    expect(drafts.last.endDate, end);
  });

  test('falls back to sequential 7-day sprints when range is shorter than count',
      () {
    final start = DateTime(2026, 6, 10);

    final drafts = useCase.generateSprints(
      startDate: start,
      endDate: start,
      count: 3,
      referenceToday: start,
    );

    expect(drafts.length, 3);
    expect(drafts[0].startDate, DateTime(2026, 6, 10));
    expect(drafts[0].endDate, DateTime(2026, 6, 16));
    expect(drafts[1].startDate, DateTime(2026, 6, 17));
    expect(drafts[1].endDate, DateTime(2026, 6, 23));
    expect(drafts[2].startDate, DateTime(2026, 6, 24));
    expect(drafts[2].endDate, DateTime(2026, 6, 30));
  });

  test('uses Milestone titles and planned status when startingSprintNumber > 1',
      () {
    final drafts = useCase.generateSprints(
      startDate: DateTime(2026, 7, 1),
      endDate: DateTime(2026, 7, 28),
      count: 2,
      startingSprintNumber: 4,
      referenceToday: DateTime(2026, 7, 5),
    );

    expect(drafts.length, 2);
    expect(drafts[0].sprintNumber, 4);
    expect(drafts[0].title, 'Sprint 4: Milestone 4');
    expect(drafts[0].status, SprintStatus.planned);
    expect(drafts[1].sprintNumber, 5);
    expect(drafts[1].title, 'Sprint 5: Milestone 5');
    expect(drafts[1].status, SprintStatus.planned);
  });
}
