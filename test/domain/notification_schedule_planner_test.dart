import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/domain/models/infra_asset.dart';
import 'package:my_erp/domain/models/payment.dart';
import 'package:my_erp/domain/models/project.dart';
import 'package:my_erp/domain/models/sprint.dart';
import 'package:my_erp/domain/use_cases/notification_schedule_planner.dart';

void main() {
  const planner = NotificationSchedulePlanner(maxPending: 40);
  final now = DateTime(2026, 12, 22, 10, 0); // After 9 AM today

  test('schedules future 9:00 AM notifications, skips past and finished, enforces cap', () {
    final activeProject = Project(
      id: 'p1',
      clientId: 'c1',
      title: 'Acme',
      projectType: ProjectType.webApp,
      status: ProjectStatus.active,
      agreedBudget: 5000,
      currency: 'USD',
      startDate: DateTime(2026, 12, 1),
      originalEndDate: DateTime(2027, 2, 1),
      currentEndDate: DateTime(2027, 2, 1),
      createdAt: now,
      updatedAt: now,
    );
    final doneProject = activeProject.copyWith(
      id: 'p2',
      title: 'Done',
      status: ProjectStatus.completed,
    );

    final sprints = [
      Sprint(
        id: 's1',
        projectId: 'p1',
        projectTitle: 'Acme',
        sprintNumber: 1,
        title: 'Sprint 1',
        status: SprintStatus.inProgress,
        startDate: DateTime(2026, 12, 1),
        originalEndDate: DateTime(2026, 12, 26), // 3d=Dec 23 (future), 1d=Dec 25, 0d=Dec 26
        currentEndDate: DateTime(2026, 12, 26),
        createdAt: now,
        updatedAt: now,
      ),
      Sprint(
        id: 's2',
        projectId: 'p2',
        projectTitle: 'Done',
        sprintNumber: 1,
        title: 'Old Sprint',
        status: SprintStatus.inProgress,
        startDate: DateTime(2026, 12, 1),
        originalEndDate: DateTime(2026, 12, 26),
        currentEndDate: DateTime(2026, 12, 26),
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final payments = [
      ClientPayment(
        id: 'pay1',
        projectId: 'p1',
        label: 'Mid chunk',
        amount: 1000,
        currency: 'USD',
        status: PaymentStatus.planned,
        dueDate: DateTime(2026, 12, 25), // 2d=Dec 23, 0d=Dec 25
        createdAt: now,
      ),
      ClientPayment(
        id: 'pay_past',
        projectId: 'p1',
        label: 'Today already passed 9am',
        amount: 500,
        currency: 'USD',
        status: PaymentStatus.planned,
        dueDate: DateTime(2026, 12, 22),
        createdAt: now,
      ),
    ];

    final infra = [
      InfraAsset(
        id: 'i1',
        projectId: 'p1',
        assetType: InfraAssetType.domain,
        name: 'acme.com',
        provider: 'Cloudflare',
        renewalDate: DateTime(2027, 1, 25), // 30d=Dec 26, 7d=Jan 18, 1d=Jan 24, 0d=Jan 25
        billingCycle: BillingCycle.yearly,
        cost: 15,
        currency: 'USD',
        paidBy: PaidBy.client,
        reminderDaysBefore: 30,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final specs = planner.buildSchedule(
      now: now,
      projects: [activeProject, doneProject],
      sprints: sprints,
      payments: payments,
      infraAssets: infra,
    );

    // 3 sprint + 2 payment + 4 infra = 9 future specs
    expect(specs.length, 9);
    for (final s in specs) {
      expect(s.scheduledAt.isAfter(now), isTrue);
      expect(s.scheduledAt.hour, 9);
      expect(s.id > 0, isTrue);
    }
    // Sorted ascending
    for (var i = 1; i < specs.length; i++) {
      expect(specs[i].scheduledAt.isBefore(specs[i - 1].scheduledAt), isFalse);
    }
    // Deterministic ID
    expect(
      NotificationSchedulePlanner.stableId('sched:test:1'),
      NotificationSchedulePlanner.stableId('sched:test:1'),
    );
    expect(specs.any((s) => s.title.contains('Old Sprint')), isFalse);
  });

  test('enforces maxPending cap well below iOS 64 limit', () {
    final manyInfra = List.generate(
      20,
      (i) => InfraAsset(
        id: 'i$i',
        assetType: InfraAssetType.domain,
        name: 'site$i.com',
        provider: 'CF',
        renewalDate: DateTime(2027, 3, 1 + i),
        billingCycle: BillingCycle.yearly,
        cost: 10,
        currency: 'USD',
        paidBy: PaidBy.agency,
        reminderDaysBefore: 30,
        createdAt: now,
        updatedAt: now,
      ),
    );
    final specs = planner.buildSchedule(
      now: now,
      projects: const [],
      sprints: const [],
      payments: const [],
      infraAssets: manyInfra,
    );
    expect(specs.length, 40);
  });
}
