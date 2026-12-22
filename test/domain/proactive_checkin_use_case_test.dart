import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/domain/models/ai_models.dart';
import 'package:my_erp/domain/models/project.dart';
import 'package:my_erp/domain/models/sprint.dart';
import 'package:my_erp/domain/use_cases/proactive_checkin_use_case.dart';

void main() {
  const uc = ProactiveCheckinUseCase();
  final now = DateTime(2026, 12, 22, 14, 0);

  test('detects 2-day & 24h sprint check-ins, due self-tasks, and honors dedupe keys', () {
    final project = Project(
      id: 'p1',
      clientId: 'c1',
      title: 'Acme',
      projectType: ProjectType.webApp,
      status: ProjectStatus.active,
      agreedBudget: 5000,
      currency: 'USD',
      startDate: DateTime(2026, 12, 1),
      originalEndDate: DateTime(2027, 1, 15),
      currentEndDate: DateTime(2027, 1, 15),
      createdAt: now,
      updatedAt: now,
    );

    final s2d = Sprint(
      id: 's1',
      projectId: 'p1',
      projectTitle: 'Acme',
      sprintNumber: 1,
      title: 'Sprint 1',
      status: SprintStatus.inProgress,
      startDate: DateTime(2026, 12, 10),
      originalEndDate: DateTime(2026, 12, 24),
      currentEndDate: DateTime(2026, 12, 24), // 2 days left
      createdAt: now,
      updatedAt: now,
    );
    final s24h = Sprint(
      id: 's2',
      projectId: 'p1',
      projectTitle: 'Acme',
      sprintNumber: 2,
      title: 'Sprint 2',
      status: SprintStatus.inProgress,
      startDate: DateTime(2026, 12, 10),
      originalEndDate: DateTime(2026, 12, 23),
      currentEndDate: DateTime(2026, 12, 23), // 1 day left (24h)
      createdAt: now,
      updatedAt: now,
    );
    final dueTask = AiSelfTask(
      id: 't1',
      title: 'Check API keys',
      promptContext: 'Did client share Stripe credentials?',
      triggerAt: now.subtract(const Duration(minutes: 30)),
      projectId: 'p1',
      projectTitle: 'Acme',
      createdAt: now,
    );

    final results = uc.findDueCheckins(
      now: now,
      projects: [project],
      sprints: [s2d, s24h],
      payments: const [],
      infraAssets: const [],
      selfTasks: [dueTask],
      existingDedupeKeys: const {},
    );

    expect(results.length, 3);
    expect(results.any((c) => c.content.contains('Check API keys')), isTrue);
    expect(results.any((c) => c.content.contains('2 days')), isTrue);
    expect(results.any((c) => c.content.contains('24 hours')), isTrue);

    // Dedupe suppresses already-sent check-in
    final deduped = uc.findDueCheckins(
      now: now,
      projects: [project],
      sprints: [s2d, s24h],
      payments: const [],
      infraAssets: const [],
      selfTasks: [dueTask],
      existingDedupeKeys: {'checkin:sprint:s1:2026-12-24:d2'},
    );
    expect(deduped.length, 2);
  });
}
