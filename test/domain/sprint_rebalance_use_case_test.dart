import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/domain/models/ai_models.dart';
import 'package:my_erp/domain/models/project.dart';
import 'package:my_erp/domain/models/sprint.dart';
import 'package:my_erp/domain/use_cases/sprint_rebalance_use_case.dart';

void main() {
  const uc = SprintRebalanceUseCase(minSprintDays: 2);
  final now = DateTime(2026, 12, 1);

  final project = Project(
    id: 'p1',
    clientId: 'c1',
    title: 'Acme',
    projectType: ProjectType.webApp,
    status: ProjectStatus.active,
    agreedBudget: 5000,
    currency: 'USD',
    startDate: DateTime(2026, 12, 1),
    originalEndDate: DateTime(2026, 12, 30),
    currentEndDate: DateTime(2026, 12, 30),
    createdAt: now,
    updatedAt: now,
  );

  Sprint sp(String id, int num, int sDay, int eDay,
          {SprintStatus status = SprintStatus.planned}) =>
      Sprint(
        id: id,
        projectId: 'p1',
        sprintNumber: num,
        title: 'Sprint $num',
        status: status,
        startDate: DateTime(2026, 12, sDay),
        originalEndDate: DateTime(2026, 12, eDay),
        currentEndDate: DateTime(2026, 12, eDay),
        createdAt: now,
        updatedAt: now,
      );

  test('borrowFromNext absorbs extra days from Sprint 2 and protects project deadline', () {
    final s1 = sp('s1', 1, 1, 10, status: SprintStatus.inProgress);
    final s2 = sp('s2', 2, 11, 20); // 9d duration -> 7d slack (min 2d)
    final s3 = sp('s3', 3, 21, 30);

    final mode = uc.recommendMode(
      project: project,
      allSprints: [s1, s2, s3],
      targetSprint: s1,
      extraDays: 3,
    );
    expect(mode, RebalanceMode.borrowFromNext);

    final plan = uc.calculate(
      project: project,
      allSprints: [s1, s2, s3],
      targetSprint: s1,
      extraDays: 3,
      mode: RebalanceMode.borrowFromNext,
    );

    expect(plan.shifts.length, 2); // s1 + s2 only (s3 untouched!)
    expect(plan.shifts[0].newEndDate, DateTime(2026, 12, 13));
    expect(plan.shifts[1].newStartDate, DateTime(2026, 12, 14));
    expect(plan.shifts[1].newEndDate, DateTime(2026, 12, 20)); // protected!
    expect(plan.shifts[1].daysBorrowedFromThis, 3);
    expect(plan.projectEndDateChanged, isFalse);
    expect(plan.newProjectEndDate, DateTime(2026, 12, 30));
  });

  test('borrowFromNext cascades to Sprint 3 and extends project only after hitting minSprintDays', () {
    final s1 = sp('s1', 1, 1, 10, status: SprintStatus.inProgress);
    final s2 = sp('s2', 2, 11, 14); // 3d -> 1d slack
    final s3 = sp('s3', 3, 15, 18); // 3d -> 1d slack
    final tightProj = project.copyWith(currentEndDate: DateTime(2026, 12, 18));

    final mode = uc.recommendMode(
      project: tightProj,
      allSprints: [s1, s2, s3],
      targetSprint: s1,
      extraDays: 4,
    );
    expect(mode, RebalanceMode.cascade);

    final plan = uc.calculate(
      project: tightProj,
      allSprints: [s1, s2, s3],
      targetSprint: s1,
      extraDays: 4,
      mode: RebalanceMode.borrowFromNext,
    );

    expect(plan.totalBorrowedDays, 2); // 1 from s2, 1 from s3
    expect(plan.projectEndDateChanged, isTrue);
    expect(plan.newProjectEndDate, DateTime(2026, 12, 20)); // extended by unabsorbed 2d
  });

  test('cascade shifts all subsequent sprints and project deadline', () {
    final s1 = sp('s1', 1, 1, 10, status: SprintStatus.inProgress);
    final s2 = sp('s2', 2, 11, 20);
    final plan = uc.calculate(
      project: project,
      allSprints: [s1, s2],
      targetSprint: s1,
      extraDays: 5,
      mode: RebalanceMode.cascade,
    );

    expect(plan.shifts[0].newEndDate, DateTime(2026, 12, 15));
    expect(plan.shifts[1].newStartDate, DateTime(2026, 12, 16));
    expect(plan.shifts[1].newEndDate, DateTime(2026, 12, 25));
    expect(plan.newProjectEndDate, DateTime(2027, 1, 4));
  });
}
