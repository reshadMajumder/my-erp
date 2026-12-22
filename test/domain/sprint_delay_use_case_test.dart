import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/domain/models/project.dart';
import 'package:my_erp/domain/models/sprint.dart';
import 'package:my_erp/domain/use_cases/sprint_delay_use_case.dart';

void main() {
  const useCase = SprintDelayUseCase();
  final now = DateTime(2026, 12, 1);

  Project makeProject({DateTime? end, int delay = 0}) => Project(
        id: 'p1',
        clientId: 'c1',
        title: 'Acme App',
        projectType: ProjectType.webApp,
        status: ProjectStatus.active,
        agreedBudget: 5000,
        currency: 'USD',
        startDate: DateTime(2026, 12, 1),
        originalEndDate: end ?? DateTime(2027, 1, 31),
        currentEndDate: end ?? DateTime(2027, 1, 31),
        totalDelayDays: delay,
        createdAt: now,
        updatedAt: now,
      );

  Sprint makeSprint(
    String id,
    int num,
    DateTime start,
    DateTime end, {
    SprintStatus status = SprintStatus.planned,
  }) =>
      Sprint(
        id: id,
        projectId: 'p1',
        sprintNumber: num,
        title: 'Sprint $num',
        status: status,
        startDate: start,
        originalEndDate: end,
        currentEndDate: end,
        createdAt: now,
        updatedAt: now,
      );

  test('cascades delay to future incomplete sprints and project deadline', () {
    final project = makeProject();
    final s1 = makeSprint(
      's1',
      1,
      DateTime(2026, 12, 1),
      DateTime(2026, 12, 14),
      status: SprintStatus.inProgress,
    );
    final s2 = makeSprint(
      's2',
      2,
      DateTime(2026, 12, 15),
      DateTime(2026, 12, 28),
    );
    final s3Done = makeSprint(
      's3',
      3,
      DateTime(2026, 12, 29),
      DateTime(2027, 1, 10),
      status: SprintStatus.completed,
    );

    final plan = useCase.calculateDelay(
      project: project,
      allSprints: [s1, s2, s3Done],
      targetSprint: s1,
      extraDays: 5,
      cascadeToFuture: true,
    );

    // Target + S2 shifted; completed S3 skipped
    expect(plan.shifts.length, 2);
    expect(plan.shifts[0].newEndDate, DateTime(2026, 12, 19));
    expect(plan.shifts[0].newStatus, SprintStatus.delayed);
    expect(plan.shifts[0].newTotalDelayDays, 5);

    expect(plan.shifts[1].sprint.id, 's2');
    expect(plan.shifts[1].newStartDate, DateTime(2026, 12, 20));
    expect(plan.shifts[1].newEndDate, DateTime(2027, 1, 2));

    expect(plan.newProjectEndDate, DateTime(2027, 2, 5));
    expect(plan.newProjectTotalDelayDays, 5);
  });

  test('non-cascading delay leaves future sprints untouched', () {
    final project = makeProject();
    final s1 = makeSprint('s1', 1, DateTime(2026, 12, 1), DateTime(2026, 12, 14));
    final s2 = makeSprint('s2', 2, DateTime(2026, 12, 15), DateTime(2026, 12, 28));

    final plan = useCase.calculateDelay(
      project: project,
      allSprints: [s1, s2],
      targetSprint: s1,
      extraDays: 4,
      cascadeToFuture: false,
    );

    expect(plan.shifts.length, 1);
    expect(plan.shifts.first.newEndDate, DateTime(2026, 12, 18));
    expect(plan.newProjectEndDate, DateTime(2027, 1, 31));
  });

  test('rejects non-positive extraDays', () {
    final project = makeProject();
    final s1 = makeSprint('s1', 1, DateTime(2026, 12, 1), DateTime(2026, 12, 14));

    expect(
      () => useCase.calculateDelay(
        project: project,
        allSprints: [s1],
        targetSprint: s1,
        extraDays: 0,
        cascadeToFuture: true,
      ),
      throwsArgumentError,
    );
  });

  test('stacked consecutive delays accumulate accurately and non-cascading overflow extends project end', () {
    final project = makeProject(end: DateTime(2026, 12, 20));
    final s1 = makeSprint(
      's1',
      1,
      DateTime(2026, 12, 1),
      DateTime(2026, 12, 18),
      status: SprintStatus.inProgress,
    );

    // First delay: +5d non-cascading -> Dec 23 overflows project end Dec 20 by 3d
    final plan1 = useCase.calculateDelay(
      project: project,
      allSprints: [s1],
      targetSprint: s1,
      extraDays: 5,
      cascadeToFuture: false,
    );
    expect(plan1.shifts.first.newEndDate, DateTime(2026, 12, 23));
    expect(plan1.newProjectEndDate, DateTime(2026, 12, 23));
    expect(plan1.newProjectTotalDelayDays, 3);

    // Second stacked delay: +4d cascading on already-delayed sprint & project
    final delayedProject = project.copyWith(
      currentEndDate: plan1.newProjectEndDate,
      totalDelayDays: plan1.newProjectTotalDelayDays,
    );
    final delayedS1 = s1.copyWith(
      currentEndDate: plan1.shifts.first.newEndDate,
      totalDelayDays: plan1.shifts.first.newTotalDelayDays,
      status: plan1.shifts.first.newStatus,
    );
    final plan2 = useCase.calculateDelay(
      project: delayedProject,
      allSprints: [delayedS1],
      targetSprint: delayedS1,
      extraDays: 4,
      cascadeToFuture: true,
    );
    expect(plan2.shifts.first.newEndDate, DateTime(2026, 12, 27));
    expect(plan2.shifts.first.newTotalDelayDays, 9);
    expect(plan2.newProjectEndDate, DateTime(2026, 12, 27));
    expect(plan2.newProjectTotalDelayDays, 7);
  });
}
