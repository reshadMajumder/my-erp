import '../../core/utils/db_parsers.dart';
import '../models/ai_models.dart';
import '../models/app_settings.dart';
import '../models/client.dart';
import '../models/expense.dart';
import '../models/infra_asset.dart';
import '../models/project.dart';
import '../models/reminder.dart';
import '../models/sprint.dart';
import '../models/team.dart';
import '../models/user_note.dart';

class ErpContextBuilder {
  const ErpContextBuilder();

  String build({
    required DateTime now,
    required AppSettings settings,
    required List<ClientWithStats> clients,
    required List<Project> projects,
    required Map<String, ProjectFinancials> projectFinancials,
    required List<Sprint> sprints,
    required List<TeamMember> teamMembers,
    required List<InfraAsset> infraAssets,
    required List<AlertItem> alerts,
    required List<AiSelfTask> selfTasks,
    List<AiMemory> memories = const [],
    List<ProjectExtraCost> extraCosts = const [],
    List<ExpenseEntry> expenses = const [],
    List<IncomeEntry> incomes = const [],
    List<UserNote> notes = const [],
    List<NoteFolder> noteFolders = const [],
  }) {
    final today = dateOnly(now);
    final b = StringBuffer();
    b.writeln('TODAY: ${formatSqlDate(today)} (${settings.agencyName}, default currency: ${settings.defaultCurrency})');
    b.writeln();

    if (memories.isNotEmpty) {
      b.writeln(
        'WHAT YOU KNOW ABOUT THE BOSS (LONG-TERM MEMORY — ADAPT YOUR STYLE & DECISIONS TO THIS):',
      );
      for (final m in memories.take(30)) {
        final pinTag = m.isPinned ? '[Pinned] ' : '';
        b.writeln(
          '- $pinTag(seen ${m.reinforcements}x) [${m.category.label}] ${m.memoryKey}: ${m.content}',
        );
      }
      b.writeln();
    }

    b.writeln('CLIENTS (${clients.length}):');
    for (final cs in clients.take(30)) {
      b.writeln('- id=${cs.client.id} | name="${cs.client.name}" | company="${cs.client.company ?? ''}" | billed=${cs.totalBilled} | collected=${cs.totalCollected}');
    }
    if (clients.isEmpty) b.writeln('- (none)');
    b.writeln();

    b.writeln('PROJECTS (${projects.length}):');
    for (final p in projects.take(30)) {
      final f = projectFinancials[p.id];
      final daysLeft = daysBetweenDateOnly(today, p.currentEndDate);
      final baseBudget = p.agreedBudget;
      final extraTotal = f?.extraCostsTotal ?? 0.0;
      final totalBudget = f?.totalBudget ?? baseBudget;
      b.writeln(
        '- id=${p.id} | title="${p.title}" | client="${p.clientName ?? p.clientId}" '
        '| status=${p.status.dbValue} | baseBudget=$baseBudget | extraCosts=$extraTotal | totalBudget=$totalBudget ${p.currency} '
        '| collected=${f?.totalReceived ?? 0} | remaining=${f?.remainingFromClient ?? totalBudget} '
        '| projectExpenses=${f?.projectExpensesTotal ?? 0} | netProfit=${f?.actualNetProfit ?? 0} '
        '| start=${formatSqlDate(p.startDate)} | origEnd=${formatSqlDate(p.originalEndDate)} '
        '| currentEnd=${formatSqlDate(p.currentEndDate)} (${daysLeft}d) | delayDays=${p.totalDelayDays}',
      );
      final pec = extraCosts.where((e) => e.projectId == p.id).toList();
      for (final ec in pec) {
        final noteSuffix = (ec.notes != null && ec.notes!.trim().isNotEmpty)
            ? ' | notes="${ec.notes!.trim()}"'
            : '';
        b.writeln(
          '    + extra_cost_id=${ec.id} | "${ec.title}" [${ec.category.dbValue}] = ${ec.amount} ${ec.currency} (${formatSqlDate(ec.incurredDate)})$noteSuffix',
        );
      }
      final ps = sprints.where((s) => s.projectId == p.id).toList()
        ..sort((a, b) => a.sprintNumber.compareTo(b.sprintNumber));
      for (final s in ps) {
        final sDays = daysBetweenDateOnly(today, s.currentEndDate);
        b.writeln(
          '    * sprint_id=${s.id} | #${s.sprintNumber} "${s.title}" '
          '| status=${s.status.dbValue} | ${formatSqlDate(s.startDate)}..${formatSqlDate(s.currentEndDate)} '
          '(${sDays}d left) | goals=${s.completedGoals}/${s.totalGoals} | delay=${s.totalDelayDays}d',
        );
      }
    }
    if (projects.isEmpty) b.writeln('- (none)');
    b.writeln();

    b.writeln('TEAM MEMBERS (${teamMembers.length}):');
    for (final m in teamMembers.take(25)) {
      b.writeln('- id=${m.id} | name="${m.name}" | role=${m.primaryRole.dbValue}');
    }
    if (teamMembers.isEmpty) b.writeln('- (none)');
    b.writeln();

    b.writeln('INFRASTRUCTURE / DOMAINS (${infraAssets.length}):');
    for (final a in infraAssets.where((x) => x.status == InfraStatus.active).take(25)) {
      final dLeft = daysBetweenDateOnly(today, a.renewalDate);
      b.writeln(
        '- id=${a.id} | name="${a.name}" | type=${a.assetType.dbValue} | provider="${a.provider}" '
        '| renews=${formatSqlDate(a.renewalDate)} (${dLeft}d) | cost=${a.cost} ${a.currency} | paidBy=${a.paidBy.dbValue} | project="${a.projectTitle ?? ''}"',
      );
    }
    if (infraAssets.isEmpty) b.writeln('- (none)');
    b.writeln();

    b.writeln('EXPENSES (${expenses.length}):');
    for (final ex in expenses.take(25)) {
      final scopeTag = ex.projectId != null
          ? 'project="${ex.projectTitle ?? ex.projectId}"'
          : 'scope=${ex.scope.dbValue}';
      b.writeln(
        '- id=${ex.id} | "${ex.title}" | $scopeTag | cat=${ex.category.dbValue} | amount=${ex.amount} ${ex.currency} | date=${formatSqlDate(ex.expenseDate)}',
      );
    }
    if (expenses.isEmpty) b.writeln('- (none)');
    b.writeln();

    b.writeln('SALARY & OTHER INCOME (${incomes.length}):');
    for (final inc in incomes.take(15)) {
      b.writeln(
        '- id=${inc.id} | "${inc.title}" | source=${inc.sourceType.dbValue} | employer="${inc.employerOrSource ?? ''}" | status=${inc.status.dbValue} | amount=${inc.amount} ${inc.currency} | date=${formatSqlDate(inc.receivedDate)}',
      );
    }
    if (incomes.isEmpty) b.writeln('- (none)');
    b.writeln();

    b.writeln('ACTIVE ALERTS (${alerts.length}):');
    for (final al in alerts.take(12)) {
      b.writeln('- [${al.severity.label}] ${al.title} (${al.subtitle})');
    }
    b.writeln();

    final pendingTasks = selfTasks.where((t) => t.isPending).toList();
    b.writeln('AI SELF-TASKS (${pendingTasks.length}):');
    for (final t in pendingTasks.take(15)) {
      b.writeln('- id=${t.id} | title="${t.title}" | trigger=${t.triggerAt.toIso8601String()} | recurrence=${t.recurrence}');
    }
    b.writeln();

    b.writeln('USER NOTES & SAVED INFORMATION (${notes.length}):');
    if (noteFolders.isNotEmpty) {
      b.writeln('  Folders: ${noteFolders.map((f) => f.name).join(', ')}');
    }
    final sortedNotes = List<UserNote>.from(notes)
      ..sort((a, b) {
        if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
    for (final n in sortedNotes.take(40)) {
      final flags = [
        if (n.isPinned) '[Pinned]',
        if (n.isFavorite) '[Favorite]',
      ].join(' ');
      final folderTag = n.folderName != null && n.folderName!.isNotEmpty
          ? ' | folder="${n.folderName}"'
          : '';
      final tagsTag = n.tags.isNotEmpty
          ? ' | tags=${n.tags.map((t) => '#$t').join(',')}'
          : '';
      final remTag = n.reminderAt != null
          ? ' | reminder=${n.reminderAt!.toIso8601String()}'
          : '';
      b.writeln(
        '- note_id=${n.id} | ${flags.isNotEmpty ? '$flags ' : ''}title="${n.displayTitle}"$folderTag$tagsTag$remTag',
      );
      final body = n.content.trim();
      if (body.isNotEmpty) {
        final clipped = body.length > 700 ? '${body.substring(0, 700)}...' : body;
        final single = clipped.replaceAll('\n', ' / ');
        b.writeln('    body: $single');
      }
      if (n.checklist.isNotEmpty) {
        final itemsStr = n.checklist
            .map((c) => '${c.isChecked ? '[x]' : '[ ]'} ${c.text}')
            .join('; ');
        b.writeln('    checklist: $itemsStr');
      }
    }
    if (notes.isEmpty) b.writeln('- (none)');

    return b.toString();
  }
}
