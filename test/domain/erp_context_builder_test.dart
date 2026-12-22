import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/domain/models/ai_models.dart';
import 'package:my_erp/domain/models/app_settings.dart';
import 'package:my_erp/domain/models/project.dart';
import 'package:my_erp/domain/models/user_note.dart';
import 'package:my_erp/domain/use_cases/erp_context_builder.dart';

void main() {
  test('ErpContextBuilder includes pinned status, reinforcement count, and key for Boss memories', () {
    const builder = ErpContextBuilder();
    final now = DateTime(2026, 12, 22);
    final memories = [
      AiMemory(
        id: 'mem-1',
        category: AiMemoryCategory.communicationStyle,
        memoryKey: 'prefers_short_replies',
        content: 'Keep answers crisp with zero markdown.',
        confidence: 0.96,
        reinforcements: 4,
        isPinned: true,
        source: 'manual',
        lastObservedAt: now,
        createdAt: now,
        updatedAt: now,
      ),
      AiMemory(
        id: 'mem-2',
        category: AiMemoryCategory.pricingStyle,
        memoryKey: 'default_split',
        content: 'Suggest 40/30/30 payment splits.',
        confidence: 0.80,
        reinforcements: 2,
        isPinned: false,
        source: 'observed',
        lastObservedAt: now,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final ctx = builder.build(
      now: now,
      settings: const AppSettings(
        agencyName: 'Test Studio',
        defaultCurrency: 'USD',
      ),
      clients: const [],
      projects: const [],
      projectFinancials: const {},
      sprints: const [],
      teamMembers: const [],
      infraAssets: const [],
      alerts: const [],
      selfTasks: const [],
      memories: memories,
    );

    expect(ctx, contains('WHAT YOU KNOW ABOUT THE BOSS'));
    expect(ctx, contains('[Pinned] (seen 4x) [Communication] prefers_short_replies: Keep answers crisp with zero markdown.'));
    expect(ctx, contains('(seen 2x) [Pricing] default_split: Suggest 40/30/30 payment splits.'));
  });

  test('ErpContextBuilder includes base budget, extra costs total, and itemized audit lines', () {
    const builder = ErpContextBuilder();
    final now = DateTime(2026, 12, 22);
    final project = Project(
      id: 'p1',
      clientId: 'c1',
      clientName: 'Acme',
      title: 'Acme Store',
      projectType: ProjectType.webApp,
      status: ProjectStatus.active,
      agreedBudget: 5000,
      currency: 'USD',
      startDate: now,
      originalEndDate: now.add(const Duration(days: 30)),
      currentEndDate: now.add(const Duration(days: 30)),
      createdAt: now,
      updatedAt: now,
    );
    final fin = const ProjectFinancials(
      projectId: 'p1',
      agreedBudget: 5000,
      extraCostsTotal: 2000,
      currency: 'USD',
      totalReceived: 3000,
      totalPlanned: 0,
      remainingFromClient: 4000,
      totalAccruedTeamCost: 0,
      totalProjectedTeamCost: 0,
      totalPaidTeamCost: 0,
      totalOwedTeamCost: 0,
      agencyInfraCost: 0,
      actualNetProfit: 3000,
      projectedNetProfit: 7000,
    );
    final extras = [
      ProjectExtraCost(
        id: 'ec1',
        projectId: 'p1',
        title: 'AI Chatbot Integration',
        category: ExtraCostCategory.featureRequest,
        amount: 2000,
        currency: 'USD',
        incurredDate: now,
        notes: 'Approved via WhatsApp',
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final ctx = builder.build(
      now: now,
      settings: const AppSettings(agencyName: 'Test Studio', defaultCurrency: 'USD'),
      clients: const [],
      projects: [project],
      projectFinancials: {'p1': fin},
      sprints: const [],
      teamMembers: const [],
      infraAssets: const [],
      alerts: const [],
      selfTasks: const [],
      extraCosts: extras,
    );

    expect(ctx, contains('baseBudget=5000.0 | extraCosts=2000.0 | totalBudget=7000.0 USD'));
    expect(ctx, contains('extra_cost_id=ec1 | "AI Chatbot Integration" [feature_request] = 2000.0 USD'));
    expect(ctx, contains('notes="Approved via WhatsApp"'));
  });

  test('ErpContextBuilder includes user notes, folders, tags, reminders, and checklists for AI access', () {
    const builder = ErpContextBuilder();
    final now = DateTime(2026, 12, 23, 9, 0);
    final folders = [
      NoteFolder(id: 'f1', name: 'Clients', createdAt: now),
    ];
    final notes = [
      UserNote(
        id: 'n1',
        folderId: 'f1',
        folderName: 'Clients',
        title: 'Acme DNS & Credentials Reminder',
        content: 'Switch nameservers after client approves staging.',
        checklist: const [
          NoteChecklistItem(id: 'c1', text: 'Verify SSL', isChecked: true),
          NoteChecklistItem(id: 'c2', text: 'Point A record', isChecked: false),
        ],
        tags: const ['acme', 'dns'],
        isPinned: true,
        isFavorite: true,
        reminderAt: DateTime(2026, 12, 26, 14, 0),
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final ctx = builder.build(
      now: now,
      settings: const AppSettings(agencyName: 'Test Studio', defaultCurrency: 'USD'),
      clients: const [],
      projects: const [],
      projectFinancials: const {},
      sprints: const [],
      teamMembers: const [],
      infraAssets: const [],
      alerts: const [],
      selfTasks: const [],
      notes: notes,
      noteFolders: folders,
    );

    expect(ctx, contains('USER NOTES & SAVED INFORMATION (1):'));
    expect(ctx, contains('Folders: Clients'));
    expect(ctx, contains('[Pinned] [Favorite] title="Acme DNS & Credentials Reminder"'));
    expect(ctx, contains('folder="Clients"'));
    expect(ctx, contains('tags=#acme,#dns'));
    expect(ctx, contains('Switch nameservers after client approves staging.'));
    expect(ctx, contains('[x] Verify SSL; [ ] Point A record'));
  });
}
