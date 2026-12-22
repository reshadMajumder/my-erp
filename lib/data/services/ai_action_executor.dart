import '../../core/utils/db_parsers.dart';
import '../../domain/models/ai_models.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/infra_asset.dart';
import '../../domain/models/payment.dart';
import '../../domain/models/project.dart';
import '../../domain/models/sprint.dart';
import '../../domain/models/team.dart';
import '../../domain/models/user_note.dart';
import '../../domain/use_cases/sprint_rebalance_use_case.dart';
import '../../ui/core/erp_store.dart';
import '../repositories/ai_repository.dart';

class ExecutionReceipt {
  const ExecutionReceipt({
    required this.appliedCount,
    required this.failedCount,
    required this.lines,
  });

  final int appliedCount;
  final int failedCount;
  final List<String> lines;
}

class AiActionExecutor {
  const AiActionExecutor({
    this.rebalanceUseCase = const SprintRebalanceUseCase(),
  });

  final SprintRebalanceUseCase rebalanceUseCase;

  Future<ExecutionReceipt> executeSelected({
    required ErpStore store,
    required AiRepository aiRepo,
    required List<AiProposedAction> actions,
  }) async {
    final createdClients = <String, String>{};
    final createdProjects = <String, String>{};

    var applied = 0;
    var failed = 0;
    final lines = <String>[];

    for (final action in actions) {
      if (!action.selected) continue;
      try {
        final summary = await _executeOne(
          store: store,
          aiRepo: aiRepo,
          action: action,
          createdClients: createdClients,
          createdProjects: createdProjects,
        );
        applied++;
        lines.add('✅ $summary');
      } catch (e) {
        failed++;
        lines.add('❌ ${action.title}: $e');
      }
    }

    return ExecutionReceipt(
      appliedCount: applied,
      failedCount: failed,
      lines: lines,
    );
  }

  Future<String> _executeOne({
    required ErpStore store,
    required AiRepository aiRepo,
    required AiProposedAction action,
    required Map<String, String> createdClients,
    required Map<String, String> createdProjects,
  }) async {
    final p = action.payload;

    String? resolveClientId() {
      final direct = p['client_id']?.toString().trim();
      if (direct != null && direct.isNotEmpty) return direct;
      final name = p['client_name']?.toString().trim().toLowerCase();
      if (name != null && name.isNotEmpty) {
        if (createdClients.containsKey(name)) return createdClients[name];
        final match = store.clients
            .where((c) => c.client.name.toLowerCase().contains(name))
            .firstOrNull;
        if (match != null) return match.client.id;
      }
      return null;
    }

    String? resolveProjectId() {
      final direct = p['project_id']?.toString().trim();
      if (direct != null && direct.isNotEmpty) return direct;
      final title = p['project_title']?.toString().trim().toLowerCase();
      if (title != null && title.isNotEmpty) {
        if (createdProjects.containsKey(title)) return createdProjects[title];
        final match = store.projects
            .where((pr) => pr.title.toLowerCase().contains(title))
            .firstOrNull;
        if (match != null) return match.id;
      }
      return null;
    }

    switch (action.type) {
      case AiActionType.createClient:
        final created = await store.clientRepo.createClient(
          name: p['name']?.toString() ?? 'New Client',
          company: p['company']?.toString(),
          email: p['email']?.toString(),
          phone: p['phone']?.toString(),
          contactChannel: p['contact_channel']?.toString(),
          notes: p['notes']?.toString(),
        );
        createdClients[created.name.toLowerCase()] = created.id;
        return 'Created client "${created.name}"';

      case AiActionType.updateClient:
        final id = resolveClientId();
        if (id == null) throw StateError('Client ID not found.');
        final existing = store.clients
            .where((c) => c.client.id == id)
            .firstOrNull
            ?.client;
        await store.clientRepo.updateClient(
          id: id,
          name: p['name']?.toString() ?? existing?.name ?? 'Client',
          company: p['company']?.toString() ?? existing?.company,
          email: p['email']?.toString() ?? existing?.email,
          phone: p['phone']?.toString() ?? existing?.phone,
          contactChannel:
              p['contact_channel']?.toString() ?? existing?.contactChannel,
          notes: p['notes']?.toString() ?? existing?.notes,
        );
        return 'Updated client "${p['name'] ?? existing?.name ?? id}"';

      case AiActionType.deleteClient:
        final id = resolveClientId();
        if (id == null) throw StateError('Client ID not found.');
        await store.clientRepo.deleteClient(id);
        return 'Deleted client';

      case AiActionType.createProject:
        var clientId = resolveClientId();
        if (clientId == null) {
          final cname = p['client_name']?.toString().trim();
          if (cname != null && cname.isNotEmpty) {
            final newClient = await store.clientRepo.createClient(name: cname);
            clientId = newClient.id;
            createdClients[cname.toLowerCase()] = clientId;
          } else if (store.clients.isNotEmpty) {
            clientId = store.clients.first.client.id;
          } else {
            throw StateError('No client specified or available.');
          }
        }
        final created = await store.projectRepo.createProject(
          clientId: clientId,
          title: p['title']?.toString() ?? 'Untitled Project',
          projectType: ProjectType.fromDb(p['project_type']?.toString()),
          requirements: p['requirements']?.toString(),
          status: ProjectStatus.fromDb(p['status']?.toString() ?? 'active'),
          agreedBudget: parseDbDouble(p['agreed_budget']),
          currency:
              p['currency']?.toString() ?? store.settings.defaultCurrency,
          startDate: parseDbDate(p['start_date']),
          endDate: parseDbDate(p['end_date'], addCalendarDays(DateTime.now(), 60)),
        );
        createdProjects[created.title.toLowerCase()] = created.id;
        return 'Created project "${created.title}"';

      case AiActionType.updateProject:
        final id = resolveProjectId();
        if (id == null) throw StateError('Project not found.');
        final existing =
            store.projects.where((pr) => pr.id == id).firstOrNull;
        if (existing == null) throw StateError('Project not found.');
        await store.projectRepo.updateProject(
          id: existing.id,
          clientId: existing.clientId,
          title: p['title']?.toString() ?? existing.title,
          projectType: p['project_type'] != null
              ? ProjectType.fromDb(p['project_type'].toString())
              : existing.projectType,
          requirements:
              p['requirements']?.toString() ?? existing.requirements,
          status: p['status'] != null
              ? ProjectStatus.fromDb(p['status'].toString())
              : existing.status,
          agreedBudget: p['agreed_budget'] != null
              ? parseDbDouble(p['agreed_budget'])
              : existing.agreedBudget,
          currency: p['currency']?.toString() ?? existing.currency,
          startDate: p['start_date'] != null
              ? parseDbDate(p['start_date'])
              : existing.startDate,
          currentEndDate: p['current_end_date'] != null
              ? parseDbDate(p['current_end_date'])
              : existing.currentEndDate,
        );
        return 'Updated project "${p['title'] ?? existing.title}"';

      case AiActionType.deleteProject:
        final id = resolveProjectId();
        if (id == null) throw StateError('Project not found.');
        await store.projectRepo.deleteProject(id);
        return 'Deleted project';

      case AiActionType.generateSprints:
        final projectId = resolveProjectId() ??
            (createdProjects.isNotEmpty ? createdProjects.values.last : null);
        if (projectId == null) {
          throw StateError('Target project not found for sprint generation.');
        }
        final rawList = p['sprints'];
        if (rawList is! List || rawList.isEmpty) {
          throw StateError('No sprints provided in plan.');
        }
        var createdCount = 0;
        for (final item in rawList) {
          if (item is! Map) continue;
          final s = await store.sprintRepo.createSprint(
            projectId: projectId,
            sprintNumber: parseDbInt(item['sprint_number'], createdCount + 1),
            title: item['title']?.toString() ?? 'Sprint ${createdCount + 1}',
            summary: item['summary']?.toString(),
            status: SprintStatus.planned,
            startDate: parseDbDate(item['start_date']),
            endDate: parseDbDate(
              item['end_date'],
              addCalendarDays(parseDbDate(item['start_date']), 14),
            ),
          );
          final goals = item['goals'];
          if (goals is List) {
            for (var i = 0; i < goals.length; i++) {
              final gt = goals[i].toString().trim();
              if (gt.isNotEmpty) {
                await store.sprintRepo.createGoal(
                  sprintId: s.id,
                  title: gt,
                  sortOrder: i,
                );
              }
            }
          }
          createdCount++;
        }
        return 'Created $createdCount sprints with goals';

      case AiActionType.updateSprint:
        final sid = p['sprint_id']?.toString();
        if (sid == null) throw StateError('Sprint ID missing.');
        final existing = store.sprints.where((s) => s.id == sid).firstOrNull;
        if (existing == null) throw StateError('Sprint not found.');
        await store.sprintRepo.updateSprint(
          id: existing.id,
          sprintNumber: existing.sprintNumber,
          title: p['title']?.toString() ?? existing.title,
          summary: p['summary']?.toString() ?? existing.summary,
          status: p['status'] != null
              ? SprintStatus.fromDb(p['status'].toString())
              : existing.status,
          startDate: p['start_date'] != null
              ? parseDbDate(p['start_date'])
              : existing.startDate,
          currentEndDate: p['current_end_date'] != null
              ? parseDbDate(p['current_end_date'])
              : existing.currentEndDate,
        );
        return 'Updated sprint "${p['title'] ?? existing.title}"';

      case AiActionType.deleteSprint:
        final sid = p['sprint_id']?.toString();
        if (sid == null) throw StateError('Sprint ID missing.');
        await store.sprintRepo.deleteSprint(sid);
        return 'Deleted sprint';

      case AiActionType.rebalanceSprintTimeline:
        final sid = p['sprint_id']?.toString();
        if (sid == null) throw StateError('Sprint ID missing.');
        final target = store.sprints.where((s) => s.id == sid).firstOrNull;
        if (target == null) throw StateError('Sprint not found.');
        final proj =
            store.projects.where((pr) => pr.id == target.projectId).firstOrNull;
        if (proj == null) throw StateError('Project not found.');
        final extraDays = parseDbInt(p['extra_days'], 2);
        final mode = RebalanceMode.fromDb(p['mode']?.toString());
        final plan = rebalanceUseCase.calculate(
          project: proj,
          allSprints: store.sprints,
          targetSprint: target,
          extraDays: extraDays,
          mode: mode,
        );
        await store.sprintRepo.applyRebalancePlan(
          plan: plan,
          reason: p['reason']?.toString() ?? 'AI timeline rebalance',
          causedBy: DelayCause.fromDb(p['caused_by']?.toString()),
        );
        return 'Rebalanced ${target.title} (+${extraDays}d, ${mode.label})';

      case AiActionType.manageSprintGoal:
        final op = p['operation']?.toString() ?? 'add';
        if (op == 'add') {
          final sid = p['sprint_id']?.toString();
          if (sid == null) throw StateError('Sprint ID missing.');
          await store.sprintRepo.createGoal(
            sprintId: sid,
            title: p['title']?.toString() ?? 'New Goal',
          );
          return 'Added goal "${p['title']}"';
        } else if (op == 'complete' || op == 'uncomplete') {
          final gid = p['goal_id']?.toString();
          if (gid == null) throw StateError('Goal ID missing.');
          await store.sprintRepo.toggleGoal(gid, op == 'complete');
          return op == 'complete' ? 'Completed goal' : 'Reopened goal';
        } else if (op == 'delete') {
          final gid = p['goal_id']?.toString();
          if (gid == null) throw StateError('Goal ID missing.');
          await store.sprintRepo.deleteGoal(gid);
          return 'Deleted goal';
        }
        return 'Updated goal';

      case AiActionType.recordClientPayment:
        final pid = resolveProjectId();
        if (pid == null) throw StateError('Project not found for payment.');
        final proj = store.projects.where((pr) => pr.id == pid).firstOrNull;
        final status = PaymentStatus.fromDb(p['status']?.toString());
        final dt = parseDbNullableDate(p['date']) ?? DateTime.now();
        await store.paymentRepo.createPayment(
          projectId: pid,
          sprintId: p['sprint_id']?.toString(),
          label: p['label']?.toString() ?? 'Payment Chunk',
          amount: parseDbDouble(p['amount']),
          currency: p['currency']?.toString() ??
              proj?.currency ??
              store.settings.defaultCurrency,
          status: status,
          dueDate: status == PaymentStatus.planned ? dt : null,
          paidAt: status == PaymentStatus.received ? dt : null,
          paymentMethod: p['payment_method']?.toString(),
        );
        return 'Recorded payment "${p['label']}" (${p['amount']})';

      case AiActionType.assignTeamMember:
        final pid = resolveProjectId();
        if (pid == null) throw StateError('Project not found for assignment.');
        var memberId = p['member_id']?.toString();
        final mName = p['member_name']?.toString().trim() ?? 'Team Member';
        if (memberId == null || memberId.isEmpty) {
          final existing = store.teamMembers
              .where((m) => m.name.toLowerCase() == mName.toLowerCase())
              .firstOrNull;
          if (existing != null) {
            memberId = existing.id;
          } else {
            final created = await store.teamRepo.createMember(
              name: mName,
              primaryRole:
                  p['assignment_role'] == 'lead_referrer'
                      ? MemberRole.commissionPartner
                      : MemberRole.developer,
            );
            memberId = created.id;
          }
        }
        await store.teamRepo.createAssignment(
          projectId: pid,
          teamMemberId: memberId,
          assignmentRole:
              AssignmentRole.fromDb(p['assignment_role']?.toString()),
          compensationType:
              CompensationType.fromDb(p['compensation_type']?.toString()),
          fixedAmount: parseDbDouble(p['fixed_amount']),
          percentageRate: parseDbDouble(p['percentage_rate']),
        );
        return 'Assigned $mName to project';

      case AiActionType.recordPayout:
        final pid = resolveProjectId();
        if (pid == null) throw StateError('Project not found for payout.');
        final mName = p['member_name']?.toString().trim().toLowerCase() ?? '';
        final assign = store.assignments
            .where(
              (a) =>
                  a.projectId == pid &&
                  (a.teamMemberName?.toLowerCase().contains(mName) ?? false),
            )
            .firstOrNull;
        if (assign == null) {
          throw StateError('No assignment found for ${p['member_name']}.');
        }
        final proj = store.projects.where((pr) => pr.id == pid).firstOrNull;
        final status = PayoutStatus.fromDb(p['status']?.toString());
        final dt = parseDbNullableDate(p['date']) ?? DateTime.now();
        await store.teamRepo.createPayout(
          assignmentId: assign.id,
          projectId: pid,
          teamMemberId: assign.teamMemberId,
          amount: parseDbDouble(p['amount']),
          currency: proj?.currency ?? store.settings.defaultCurrency,
          status: status,
          dueDate: status == PayoutStatus.scheduled ? dt : null,
          paidAt: status == PayoutStatus.paid ? dt : null,
          paymentMethod: p['payment_method']?.toString(),
        );
        return 'Recorded payout of ${p['amount']} to ${assign.teamMemberName}';

      case AiActionType.manageInfraAsset:
        final op = p['operation']?.toString() ?? 'create';
        if (op == 'create') {
          await store.infraRepo.createAsset(
            projectId: resolveProjectId(),
            assetType: InfraAssetType.fromDb(p['asset_type']?.toString()),
            name: p['name']?.toString() ?? 'New Asset',
            provider: p['provider']?.toString() ?? 'Provider',
            renewalDate: parseDbDate(
              p['renewal_date'],
              addCalendarDays(DateTime.now(), 30),
            ),
            billingCycle: BillingCycle.fromDb(p['billing_cycle']?.toString()),
            cost: parseDbDouble(p['cost']),
            currency: store.settings.defaultCurrency,
            paidBy: PaidBy.fromDb(p['paid_by']?.toString()),
          );
          return 'Added domain/hosting "${p['name']}"';
        } else if (op == 'renew') {
          final aid = p['asset_id']?.toString();
          final asset =
              store.infraAssets.where((a) => a.id == aid).firstOrNull;
          if (asset == null) throw StateError('Asset not found.');
          await store.infraRepo.renewAsset(asset);
          return 'Renewed "${asset.name}"';
        } else if (op == 'delete') {
          final aid = p['asset_id']?.toString();
          if (aid == null) throw StateError('Asset ID missing.');
          await store.infraRepo.deleteAsset(aid);
          return 'Deleted infrastructure asset';
        }
        return 'Updated infrastructure asset';

      case AiActionType.manageProjectExtraCost:
        final op = p['operation']?.toString() ?? 'add';
        if (op == 'add') {
          final pid = resolveProjectId();
          if (pid == null) throw StateError('Project not found for extra cost.');
          final proj = store.projects.where((pr) => pr.id == pid).firstOrNull;
          final title = p['title']?.toString().trim();
          if (title == null || title.isEmpty) {
            throw StateError('Extra cost title is required.');
          }
          final amount = parseDbDouble(p['amount']);
          final currency = p['currency']?.toString().trim().isNotEmpty == true
              ? p['currency'].toString().trim().toUpperCase()
              : (proj?.currency ?? store.settings.defaultCurrency);
          await store.projectRepo.createExtraCost(
            projectId: pid,
            title: title,
            category: ExtraCostCategory.fromDb(p['category']?.toString()),
            amount: amount,
            currency: currency,
            incurredDate: parseDbDate(p['incurred_date'], DateTime.now()),
            notes: p['notes']?.toString(),
          );
          return 'Added extra cost "$title" ($amount $currency)';
        }

        final targetId = p['extra_cost_id']?.toString().trim();
        final match = (targetId != null && targetId.isNotEmpty)
            ? store.extraCosts.where((ec) => ec.id == targetId).firstOrNull
            : store.extraCosts
                .where(
                  (ec) =>
                      (resolveProjectId() == null ||
                          ec.projectId == resolveProjectId()) &&
                      ec.title.toLowerCase().contains(
                            (p['title']?.toString() ?? '').trim().toLowerCase(),
                          ),
                )
                .firstOrNull;

        if (op == 'update') {
          if (match == null) throw StateError('Extra cost item not found.');
          await store.projectRepo.updateExtraCost(
            id: match.id,
            title: p['title']?.toString().trim().isNotEmpty == true
                ? p['title'].toString().trim()
                : match.title,
            category: p['category'] != null
                ? ExtraCostCategory.fromDb(p['category']?.toString())
                : match.category,
            amount: p['amount'] != null
                ? parseDbDouble(p['amount'])
                : match.amount,
            incurredDate: p['incurred_date'] != null
                ? parseDbDate(p['incurred_date'], match.incurredDate)
                : match.incurredDate,
            notes: p['notes']?.toString() ?? match.notes,
          );
          return 'Updated extra cost "${match.title}"';
        }

        if (op == 'delete') {
          final idToDelete =
              (targetId != null && targetId.isNotEmpty) ? targetId : match?.id;
          if (idToDelete == null) {
            throw StateError('Extra cost ID missing.');
          }
          await store.projectRepo.deleteExtraCost(idToDelete);
          return 'Deleted extra cost "${match?.title ?? idToDelete}"';
        }
        return 'Updated project extra cost';

      case AiActionType.recordExpense:
        final op = p['operation']?.toString() ?? 'add';
        if (op == 'delete') {
          final eid = p['expense_id']?.toString().trim();
          if (eid == null || eid.isEmpty) {
            throw StateError('Expense ID missing.');
          }
          await store.expenseRepo.deleteExpense(eid);
          return 'Deleted expense';
        }
        final pid = resolveProjectId();
        final rawScope = p['scope']?.toString();
        final scope = pid != null
            ? ExpenseScope.project
            : ExpenseScope.fromDb(rawScope);
        final title = p['title']?.toString().trim();
        if (title == null || title.isEmpty) {
          throw StateError('Expense title is required.');
        }
        final amount = parseDbDouble(p['amount']);
        final proj = pid != null
            ? store.projects.where((pr) => pr.id == pid).firstOrNull
            : null;
        final currency = p['currency']?.toString().trim().isNotEmpty == true
            ? p['currency'].toString().trim().toUpperCase()
            : (proj?.currency ?? store.settings.defaultCurrency);
        final expDate = parseDbDate(p['expense_date'], DateTime.now());
        await store.expenseRepo.createExpense(
          projectId: pid,
          scope: scope,
          title: title,
          category: ExpenseCategory.fromDb(p['category']?.toString()),
          amount: amount,
          currency: currency,
          expenseDate: expDate,
          vendor: p['vendor']?.toString(),
          paymentMethod: p['payment_method']?.toString(),
          notes: p['notes']?.toString(),
        );
        final billClientAmount = parseDbDouble(p['bill_client_amount']);
        if (pid != null && billClientAmount > 0) {
          await store.projectRepo.createExtraCost(
            projectId: pid,
            title: title,
            category: ExtraCostCategory.infrastructure,
            amount: billClientAmount,
            currency: currency,
            incurredDate: expDate,
            notes: 'Client charge linked to expense ($amount $currency)',
          );
          return 'Recorded expense "$title" ($amount $currency) & billed client $billClientAmount $currency';
        }
        return 'Recorded expense "$title" ($amount $currency)';

      case AiActionType.recordIncome:
        final op = p['operation']?.toString() ?? 'add';
        if (op == 'mark_received') {
          final iid = p['income_id']?.toString().trim();
          if (iid == null || iid.isEmpty) {
            throw StateError('Income ID missing.');
          }
          await store.expenseRepo.markIncomeReceived(iid);
          return 'Marked salary/income as received';
        }
        if (op == 'delete') {
          final iid = p['income_id']?.toString().trim();
          if (iid == null || iid.isEmpty) {
            throw StateError('Income ID missing.');
          }
          await store.expenseRepo.deleteIncome(iid);
          return 'Deleted salary/income entry';
        }
        final title = p['title']?.toString().trim();
        if (title == null || title.isEmpty) {
          throw StateError('Income title is required.');
        }
        final amount = parseDbDouble(p['amount']);
        final currency = p['currency']?.toString().trim().isNotEmpty == true
            ? p['currency'].toString().trim().toUpperCase()
            : store.settings.defaultCurrency;
        await store.expenseRepo.createIncome(
          sourceType: IncomeSourceType.fromDb(p['source_type']?.toString()),
          title: title,
          employerOrSource: p['employer_or_source']?.toString(),
          amount: amount,
          currency: currency,
          status: IncomeStatus.fromDb(p['status']?.toString()),
          receivedDate: parseDbDate(p['received_date'], DateTime.now()),
          paymentMethod: p['payment_method']?.toString(),
          notes: p['notes']?.toString(),
        );
        return 'Recorded income "$title" ($amount $currency)';

      case AiActionType.manageNote:
        final op = p['operation']?.toString() ?? 'create';
        if (op == 'delete') {
          final nid = p['note_id']?.toString().trim();
          if (nid == null || nid.isEmpty) {
            throw StateError('Note ID missing.');
          }
          await store.noteRepo.deleteNote(nid);
          return 'Deleted note';
        }
        String? resolvedFolderId;
        final folderName = p['folder_name']?.toString().trim();
        if (folderName != null && folderName.isNotEmpty) {
          final existingFolder = store.noteFolders
              .where((f) => f.name.toLowerCase() == folderName.toLowerCase())
              .firstOrNull;
          if (existingFolder != null) {
            resolvedFolderId = existingFolder.id;
          } else {
            final createdFolder =
                await store.noteRepo.createFolder(name: folderName);
            resolvedFolderId = createdFolder.id;
          }
        }
        final rawChecklist = p['checklist_items'];
        final checklist = rawChecklist is List
            ? [
                for (var i = 0; i < rawChecklist.length; i++)
                  NoteChecklistItem(
                    id: 'ai_${DateTime.now().microsecondsSinceEpoch}_$i',
                    text: rawChecklist[i].toString().trim(),
                  ),
              ].where((c) => c.text.isNotEmpty).toList()
            : const <NoteChecklistItem>[];
        final tags = UserNote.parseTags(p['tags']?.toString() ?? '');
        final rawRem = p['reminder_at']?.toString().trim();
        final reminderAt =
            rawRem != null && rawRem.isNotEmpty ? DateTime.tryParse(rawRem) : null;

        if (op == 'update') {
          final nid = p['note_id']?.toString().trim();
          final existing = store.notes.where((n) => n.id == nid).firstOrNull;
          if (existing == null) {
            throw StateError('Note not found for update.');
          }
          await store.noteRepo.updateNote(
            id: existing.id,
            folderId: resolvedFolderId ?? existing.folderId,
            title: p['title']?.toString() ?? existing.title,
            content: p['content']?.toString() ?? existing.content,
            checklist: checklist.isNotEmpty ? checklist : existing.checklist,
            tags: tags.isNotEmpty ? tags : existing.tags,
            colorKey: existing.colorKey,
            isPinned: p['is_pinned'] is bool
                ? p['is_pinned'] as bool
                : existing.isPinned,
            isFavorite: p['is_favorite'] is bool
                ? p['is_favorite'] as bool
                : existing.isFavorite,
            reminderAt: reminderAt ?? existing.reminderAt,
          );
          return 'Updated note "${p['title'] ?? existing.displayTitle}"';
        }

        final created = await store.noteRepo.createNote(
          folderId: resolvedFolderId,
          title: p['title']?.toString() ?? '',
          content: p['content']?.toString() ?? '',
          checklist: checklist,
          tags: tags,
          isPinned: p['is_pinned'] == true,
          isFavorite: p['is_favorite'] == true,
          reminderAt: reminderAt,
        );
        return 'Saved note "${created.displayTitle}"';

      case AiActionType.scheduleAiTask:
        final rawTrigger = p['trigger_at']?.toString() ?? '';
        final parsedTrigger = DateTime.tryParse(rawTrigger)?.toLocal() ??
            DateTime.now().add(const Duration(days: 2));
        await aiRepo.createSelfTask(
          title: p['title']?.toString() ?? 'Follow-up Check-In',
          promptContext: p['prompt_context']?.toString() ?? 'Check progress.',
          triggerAt: parsedTrigger,
          recurrence: p['recurrence']?.toString() ?? 'once',
          projectId: resolveProjectId(),
          sprintId: p['sprint_id']?.toString(),
        );
        return 'Scheduled AI check-in: "${p['title']}"';

      case AiActionType.cancelAiTask:
        final tid = p['task_id']?.toString();
        if (tid == null) throw StateError('Task ID missing.');
        await aiRepo.updateSelfTaskStatus(tid, 'cancelled');
        return 'Cancelled AI self-task';
    }
  }
}
