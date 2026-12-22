import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/domain/models/app_settings.dart';
import 'package:my_erp/domain/models/infra_asset.dart';
import 'package:my_erp/domain/models/payment.dart';
import 'package:my_erp/domain/models/project.dart';
import 'package:my_erp/domain/models/reminder.dart';
import 'package:my_erp/domain/models/sprint.dart';
import 'package:my_erp/domain/models/team.dart';
import 'package:my_erp/domain/use_cases/reminder_engine_use_case.dart';

void main() {
  const engine = ReminderEngineUseCase();
  final now = DateTime(2026, 12, 10, 10, 0);

  test('generates tiered alerts, handles overdue start, deduplicates scheduled payouts, skips cancelled projects', () {
    final activeProject = Project(
      id: 'p1',
      clientId: 'c1',
      title: 'Acme Web',
      projectType: ProjectType.webApp,
      status: ProjectStatus.active,
      agreedBudget: 5000,
      currency: 'USD',
      startDate: DateTime(2026, 12, 1),
      originalEndDate: DateTime(2027, 1, 30),
      currentEndDate: DateTime(2027, 1, 30),
      createdAt: now,
      updatedAt: now,
    );
    final cancelledProject = activeProject.copyWith(
      id: 'p_cancel',
      title: 'Cancelled Job',
      status: ProjectStatus.cancelled,
    );

    final sprints = [
      Sprint(
        id: 's1',
        projectId: 'p1',
        projectTitle: 'Acme Web',
        sprintNumber: 1,
        title: 'Sprint 1',
        status: SprintStatus.inProgress,
        startDate: DateTime(2026, 12, 1),
        originalEndDate: DateTime(2026, 12, 13),
        currentEndDate: DateTime(2026, 12, 13), // 3 days left
        createdAt: now,
        updatedAt: now,
      ),
      Sprint(
        id: 's2',
        projectId: 'p1',
        projectTitle: 'Acme Web',
        sprintNumber: 2,
        title: 'Sprint 2',
        status: SprintStatus.delayed,
        startDate: DateTime(2026, 11, 20),
        originalEndDate: DateTime(2026, 12, 8),
        currentEndDate: DateTime(2026, 12, 8), // 2 days overdue
        createdAt: now,
        updatedAt: now,
      ),
      Sprint(
        id: 's3_late_start',
        projectId: 'p1',
        projectTitle: 'Acme Web',
        sprintNumber: 3,
        title: 'Sprint 3',
        status: SprintStatus.planned,
        startDate: DateTime(2026, 12, 7), // 3 days past planned start!
        originalEndDate: DateTime(2026, 12, 25),
        currentEndDate: DateTime(2026, 12, 25),
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final payments = [
      ClientPayment(
        id: 'pay1',
        projectId: 'p1',
        projectTitle: 'Acme Web',
        label: 'Mid chunk',
        amount: 1500,
        currency: 'USD',
        status: PaymentStatus.planned,
        dueDate: DateTime(2026, 12, 12), // 2 days
        createdAt: now,
      ),
      ClientPayment(
        id: 'pay_cancelled',
        projectId: 'p_cancel',
        projectTitle: 'Cancelled Job',
        label: 'Old chunk',
        amount: 999,
        currency: 'USD',
        status: PaymentStatus.planned,
        dueDate: DateTime(2026, 12, 11),
        createdAt: now,
      ),
    ];

    final assignment = ProjectAssignment(
      id: 'a1',
      projectId: 'p1',
      projectTitle: 'Acme Web',
      teamMemberId: 'm1',
      teamMemberName: 'Nabil',
      assignmentRole: AssignmentRole.developer,
      compensationType: CompensationType.fixed,
      fixedAmount: 1000,
      createdAt: now,
      updatedAt: now,
    );
    final afs = [
      AssignmentFinancials(
        assignment: assignment,
        currency: 'USD',
        accruedAmount: 1000,
        projectedAmount: 1000,
        paidAmount: 0,
        remainingPayable: 1000,
      ),
    ];
    final payouts = [
      MemberPayout(
        id: 'po_sched',
        assignmentId: 'a1',
        projectId: 'p1',
        projectTitle: 'Acme Web',
        teamMemberId: 'm1',
        teamMemberName: 'Nabil',
        amount: 1000, // Entire owed balance is already scheduled!
        currency: 'USD',
        status: PayoutStatus.scheduled,
        dueDate: DateTime(2026, 12, 12),
        createdAt: now,
      ),
    ];

    final infra = [
      InfraAsset(
        id: 'i1',
        projectId: 'p1',
        projectTitle: 'Acme Web',
        assetType: InfraAssetType.domain,
        name: 'acme.com',
        provider: 'Cloudflare',
        renewalDate: DateTime(2026, 12, 11), // 1 day -> critical
        billingCycle: BillingCycle.yearly,
        cost: 15,
        currency: 'USD',
        paidBy: PaidBy.client,
        reminderDaysBefore: 30,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final alerts = engine.buildAlerts(
      now: now,
      settings: const AppSettings(sprintWarnDays: 3, paymentWarnDays: 5),
      projects: [activeProject, cancelledProject],
      sprints: sprints,
      payments: payments,
      assignments: afs,
      payouts: payouts,
      infraAssets: infra,
      states: const {},
    );

    // Cancelled payment suppressed & unscheduled "Owed $1,000" NOT duplicated
    expect(alerts.any((a) => a.title.contains('Old chunk')), isFalse);
    expect(alerts.any((a) => a.title.startsWith('Owed ')), isFalse);
    expect(alerts.any((a) => a.title.contains('Payout due for Nabil')), isTrue);
    expect(alerts.any((a) => a.title.contains('scheduled to start 3d ago')), isTrue);
    expect(alerts.any((a) => a.title.contains('3 days left for Sprint 1')), isTrue);
    expect(alerts.any((a) => a.title.contains('acme.com renews in 1 day')), isTrue);
    expect(alerts.first.severity, AlertSeverity.critical);
    expect(alerts.first.title, contains('overdue by 2 days'));

    // Expired snooze reappears; active snooze hides; dismissed hides
    final withStates = engine.buildAlerts(
      now: now,
      settings: const AppSettings(sprintWarnDays: 3, paymentWarnDays: 5),
      projects: [activeProject, cancelledProject],
      sprints: sprints,
      payments: payments,
      assignments: afs,
      payouts: payouts,
      infraAssets: infra,
      states: {
        'sprint:s1:2026-12-13': ReminderState(
          reminderKey: 'sprint:s1:2026-12-13',
          status: ReminderStateStatus.snoozed,
          snoozedUntil: now.subtract(const Duration(minutes: 1)), // Expired!
          updatedAt: now,
        ),
        'infra:i1:2026-12-11': ReminderState(
          reminderKey: 'infra:i1:2026-12-11',
          status: ReminderStateStatus.dismissed,
          updatedAt: now,
        ),
      },
    );
    expect(withStates.any((a) => a.reminderKey == 'sprint:s1:2026-12-13'), isTrue);
    expect(withStates.any((a) => a.reminderKey == 'infra:i1:2026-12-11'), isFalse);
  });
}
