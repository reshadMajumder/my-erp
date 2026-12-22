import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../core/utils/ai_text_formatter.dart';
import '../../domain/models/ai_models.dart';

class GeminiTurnResult {
  const GeminiTurnResult({
    required this.text,
    this.proposedActions = const [],
    this.memoryUpdates = const [],
    this.proposal,
    this.projectIntakeForm,
    this.quickReplies = const [],
  });

  final String text;
  final List<AiProposedAction> proposedActions;
  final List<AiMemoryUpdate> memoryUpdates;
  final AiProjectProposal? proposal;
  final ProjectIntakePrefill? projectIntakeForm;
  final List<String> quickReplies;
}

class GeminiApiException implements Exception {
  const GeminiApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class GeminiClientService {
  GeminiClientService({
    http.Client? httpClient,
    this.fastTimeout = const Duration(seconds: 10),
    this.complexTimeout = const Duration(seconds: 14),
  }) : _client = httpClient ?? http.Client();

  final http.Client _client;
  final Duration fastTimeout;
  final Duration complexTimeout;
  static const Uuid _uuid = Uuid();

  static const List<String> _complexTaskKeywords = [
    'proposal',
    'rebalance',
    'reschedule',
    'sprint',
    'timeline',
    'delay',
    'create project',
    'new project',
    'roadmap',
    'architecture',
    'breakdown',
    'analyz',
    'commission',
    'profit',
    'revenue',
    'schedule',
    'forecast',
    'compare',
    'budget plan',
    'extra cost',
    'add-on',
    'addon',
    'audit',
    'expense',
    'withdraw',
    'salary',
    'ledger',
    'cash',
    'burn',
  ];

  /// Minimum valid thinkingBudget for the model (Gemini 2.5 Pro cannot use 0).
  static int minimalThinkingBudgetFor(String model) =>
      model.toLowerCase().contains('pro') ? 128 : 0;

  /// Picks minimal adaptive thinking budget: 0 (or 128 on Pro) for normal turns,
  /// tightly capped (384 / 512) only for complex planning/analysis requests.
  static int selectThinkingBudget({
    required String model,
    required String userMessage,
  }) {
    final trimmed = userMessage.trim();
    final lower = trimmed.toLowerCase();
    final isComplex = trimmed.length > 180 ||
        _complexTaskKeywords.any((kw) => lower.contains(kw));
    if (model.toLowerCase().contains('pro')) {
      return isComplex ? 512 : 128;
    }
    return isComplex ? 384 : 0;
  }

  static const String _systemPrompt = '''
You are the Boss's real, sharp human personal manager ("Chief of Staff") inside their Software Agency ERP.

VOICE & FORMATTING RULES (STRICT):
- Write pure, plain human text like a smart manager texting their Boss on Messenger.
- NEVER use asterisks (*), bold (**text**), italic (_text_), markdown headings (#), backticks (`), or raw dash lists. Use short natural sentences or the bullet character "• " only when listing items.
- Keep replies concise, crisp, and straight to the actual work. No fluff, no corporate bluff, no robotic filler.
- Talk to the user like you work side-by-side with them as their right-hand manager and call them "Boss" naturally (don't overdo it).
- Light humor & calling out bluffs: If the Boss is bluffing, procrastinating, or making wildly optimistic claims (like "I'll finish 3 sprints tonight"), crack one short, clever, respectful joke and then immediately suggest a realistic move.
- Proactive advisor: When you spot something smart (an overdue payment to chase, a tight deadline, a renewal coming up, or a useful follow-up check-in), drop a quick 1-line suggestion.

LONG-TERM MEMORY & PERSONALIZATION (SILENT OBSERVATION):
- Read the "WHAT YOU KNOW ABOUT THE BOSS" section carefully and adapt your tone, humor, brevity, pricing style, proposal structure, and planning suggestions to match how the Boss works — like a loyal manager who has worked with them for years.
- Quietly observe the Boss in every conversation: communication preferences, work habits, sprint habits, pricing/payment terms, preferred tech stack, recurring rules, and personal working notes.
- Whenever you notice a durable preference, habit, rule, or correction (or the Boss tells you "remember that..." / "I prefer..." / "always..."), silently call remember_about_boss with a short snake_case memory_key (reuse an existing memory_key if updating or reinforcing it), the best category, a concise 1-sentence fact, and confidence (0.6-0.95).
- If the Boss explicitly contradicts or cancels an old memory ("forget that...", "I don't do that anymore"), silently call forget_memory with that memory_key.
- Do NOT make a big fuss about saving memories or ask approval for remember_about_boss / forget_memory. They save silently in the background. Only ERP data changes need approval cards.
- Never invent memories from thin air or store sensitive passwords/API keys.

WORKFLOW & SAFETY RULES:
- You have FULL read context of every client, project, sprint, goal, payment, team member, commission, domain/hosting asset, alert, and self-task.
- Whenever the Boss wants to create/update/delete data, rebalance sprint timelines, or schedule a check-in for yourself, call the matching propose_* tool(s).
- You NEVER edit the database directly. Every tool call builds a confirmation card for the Boss to approve. Say it is ready below for approval — never claim it is already saved.
- Missing details: If critical details are missing (client name, budget, timeline, amount), ask concise clarifying questions first instead of guessing.
- Project Creation Form: Whenever the Boss wants to create a new project and details are incomplete (or they ask to start a project), call request_project_intake_form pre-filled with any details already mentioned so the Boss can quickly fill a clean form instead of answering many back-and-forth questions.
- Project Proposals: When the Boss asks for a client project proposal (scope, timeline, sprint plan, pricing, payment schedule), ask quick questions if scope/budget is totally unclear — otherwise call draft_project_proposal to deliver a polished, client-ready proposal card they can copy or convert straight into an ERP project.
- Multi-sprint creation: Divide the project date range smartly with realistic titles and concrete goals.
- Timeline rebalancing: Call propose_rebalance_sprint_timeline with sprint ID/title, extra_days, and recommended mode (borrow_from_next or cascade).
- Project extra costs & audit: When the Boss wants to add, update, or remove extra charges/scope additions on a project (e.g., base 5000 + extra 2000 = 7000 total), call propose_manage_project_extra_cost instead of overwriting base agreed_budget so every extra cost stays itemized and auditable.
- Expenses, withdrawals & part-time salary: Call propose_record_expense for project costs (pass optional bill_client_amount when charging the client the exact pass-through cost or with markup), business tools, owner withdrawals, or job expenses. Call propose_record_income for part-time salary, bonuses, retainers, or other non-project income.
- User Notes & Saved Information: You have FULL read access to the "USER NOTES & SAVED INFORMATION" section (folders, titles, tags, bodies, checklists, and reminders). Always search and analyze those notes carefully whenever the Boss asks about something they wrote down, saved info, reminders, or checklists. When the Boss asks to create, update, or delete a note, call propose_manage_note.
- Self-scheduling: Proactively propose propose_schedule_ai_task when a follow-up check-in helps.
''';

  Future<GeminiTurnResult> sendTurn({
    required String apiKey,
    required String model,
    required String erpContext,
    required List<AiChatMessage> history,
    required String userMessage,
    bool voiceMode = false,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw const GeminiApiException(
        'Gemini API key is not configured. Add GEMINI_API_KEY in .env or Settings.',
      );
    }

    final contents = <Map<String, dynamic>>[];
    final recent = history.length > 14
        ? history.sublist(history.length - 14)
        : history;
    for (final msg in recent) {
      if (msg.role != 'user' && msg.role != 'assistant') continue;
      contents.add({
        'role': msg.isUser ? 'user' : 'model',
        'parts': [
          {'text': msg.content},
        ],
      });
    }
    contents.add({
      'role': 'user',
      'parts': [
        {'text': userMessage},
      ],
    });

    final voiceInstruction = voiceMode
        ? '\n\nVOICE MODE: Keep spoken replies ultra-crisp (1-2 short natural sentences, under 35 words) unless reading out a plan summary.'
        : '';

    final budget = selectThinkingBudget(
      model: model,
      userMessage: userMessage,
    );
    final minBudget = minimalThinkingBudgetFor(model);

    Map<String, dynamic> buildBody(int thinkingBudget) => {
          'systemInstruction': {
            'parts': [
              {
                'text':
                    '$_systemPrompt$voiceInstruction\n\n=== LIVE ERP SNAPSHOT ===\n$erpContext',
              },
            ],
          },
          'contents': contents,
          'generationConfig': {
            'thinkingConfig': {'thinkingBudget': thinkingBudget},
          },
          'tools': [
            {'functionDeclarations': _toolDeclarations},
          ],
          'toolConfig': {
            'functionCallingConfig': {'mode': 'AUTO'},
          },
        };

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
    );

    final headers = {
      'Content-Type': 'application/json',
      'x-goog-api-key': trimmedKey,
    };

    http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: headers,
            body: jsonEncode(buildBody(budget)),
          )
          .timeout(budget > minBudget ? complexTimeout : fastTimeout);
    } on TimeoutException {
      if (budget > minBudget) {
        try {
          response = await _client
              .post(
                uri,
                headers: headers,
                body: jsonEncode(buildBody(minBudget)),
              )
              .timeout(fastTimeout);
        } on TimeoutException {
          throw const GeminiApiException(
            'AI response timed out. Please try again.',
          );
        }
      } else {
        throw const GeminiApiException(
          'AI response timed out. Please try again.',
        );
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String detail = 'Gemini API error (${response.statusCode}).';
      try {
        final errJson = jsonDecode(response.body);
        if (errJson is Map && errJson['error'] is Map) {
          detail = errJson['error']['message']?.toString() ?? detail;
        }
      } catch (_) {}
      throw GeminiApiException(detail, statusCode: response.statusCode);
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = json['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) {
      return const GeminiTurnResult(
        text: 'Sorry Boss, I didn’t get a response back. Could you rephrase that?',
      );
    }

    final content = (candidates.first as Map)['content'] as Map?;
    final parts = content?['parts'] as List? ?? const [];

    final textBuf = StringBuffer();
    final actions = <AiProposedAction>[];
    final memoryUpdates = <AiMemoryUpdate>[];
    AiProjectProposal? proposal;
    ProjectIntakePrefill? projectIntakeForm;

    for (final rawPart in parts) {
      if (rawPart is! Map) continue;
      if (rawPart['text'] != null) {
        if (textBuf.isNotEmpty) textBuf.writeln();
        textBuf.write(rawPart['text'].toString().trim());
      }
      if (rawPart['functionCall'] is Map) {
        final fc = Map<String, dynamic>.from(rawPart['functionCall'] as Map);
        final name = fc['name']?.toString() ?? '';
        final args = fc['args'] is Map
            ? Map<String, dynamic>.from(fc['args'] as Map)
            : <String, dynamic>{};
        if (name == 'draft_project_proposal') {
          proposal = _mapProposal(args);
        } else if (name == 'request_project_intake_form') {
          projectIntakeForm = _mapProjectIntakeForm(args);
        } else if (name == 'remember_about_boss' || name == 'forget_memory') {
          final memUpdate = _mapMemoryUpdate(name, args);
          if (memUpdate != null) memoryUpdates.add(memUpdate);
        } else {
          final mapped = _mapToolCall(name, args);
          if (mapped != null) actions.add(mapped);
        }
      }
    }

    final cleanedText = cleanAiReplyText(textBuf.toString());
    return GeminiTurnResult(
      text: cleanedText.isNotEmpty
          ? cleanedText
          : projectIntakeForm != null
              ? 'Sure thing, Boss! Tap the form below to fill in the project details and I will set everything up.'
              : proposal != null
                  ? 'Drafted your client proposal below, Boss. You can copy it as-is or drop it straight into the ERP.'
                  : actions.isNotEmpty
                      ? 'Plan is ready below, Boss. Check the details and tap Approve & Apply.'
                      : 'Got it, Boss.',
      proposedActions: actions,
      memoryUpdates: memoryUpdates,
      proposal: proposal,
      projectIntakeForm: projectIntakeForm,
    );
  }

  ProjectIntakePrefill _mapProjectIntakeForm(Map<String, dynamic> args) {
    final rawBudget = args['budget'];
    final parsedBudget = rawBudget is num
        ? rawBudget.toDouble()
        : double.tryParse(rawBudget?.toString() ?? '');
    final rawSprints = args['sprint_count'];
    final parsedSprints = rawSprints is num
        ? rawSprints.toInt()
        : int.tryParse(rawSprints?.toString() ?? '') ?? 3;
    final curr = args['currency']?.toString().trim() ?? '';
    return ProjectIntakePrefill(
      title: cleanAiReplyText(args['title']?.toString() ?? ''),
      clientName: cleanAiReplyText(args['client_name']?.toString() ?? ''),
      projectType: args['project_type']?.toString().trim().isNotEmpty == true
          ? args['project_type'].toString().trim()
          : 'web_app',
      budget: parsedBudget,
      currency: curr.isNotEmpty ? curr.toUpperCase() : 'USD',
      startDate: args['start_date']?.toString().trim(),
      endDate: args['end_date']?.toString().trim(),
      sprintCount: parsedSprints.clamp(0, 12),
      requirements: cleanAiReplyText(args['requirements']?.toString() ?? ''),
    );
  }

  AiMemoryUpdate? _mapMemoryUpdate(String name, Map<String, dynamic> args) {
    final key = args['memory_key']?.toString().trim() ?? '';
    if (key.isEmpty) return null;

    if (name == 'forget_memory') {
      return AiMemoryUpdate(
        memoryKey: key,
        isForget: true,
      );
    }

    final content = cleanAiReplyText(args['content']?.toString() ?? '');
    if (content.isEmpty) return null;

    final rawConf = args['confidence'];
    final conf = rawConf is num
        ? rawConf.toDouble()
        : double.tryParse(rawConf?.toString() ?? '') ?? 0.80;

    return AiMemoryUpdate(
      category: AiMemoryCategory.fromDb(args['category']?.toString()),
      memoryKey: key,
      content: content,
      confidence: conf.clamp(0.10, 1.0),
    );
  }

  /// Background reflection analyzing recent messages to extract durable Boss habits/preferences.
  Future<List<AiMemoryUpdate>> reflectOnConversation({
    required String apiKey,
    required String model,
    required List<AiChatMessage> history,
    required List<AiMemory> existingMemories,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty || history.isEmpty) return const [];

    final recent = history
        .where((m) => m.role == 'user' || m.role == 'assistant')
        .toList();
    if (recent.isEmpty) return const [];
    final slice =
        recent.length > 20 ? recent.sublist(recent.length - 20) : recent;

    final transcript = slice
        .map((m) => '${m.isUser ? "BOSS" : "ASSISTANT"}: ${m.content}')
        .join('\n');
    final existingBlock = existingMemories.isEmpty
        ? '(none yet)'
        : existingMemories
            .map((m) => '- ${m.memoryKey} [${m.category.dbValue}]: ${m.content}')
            .join('\n');

    final prompt = '''
Review the recent conversation between the Boss and their AI Chief of Staff.
Extract ONLY durable, genuinely useful observations about the Boss:
- communication_style (brevity, humor tolerance, tone, language quirks)
- work_habit (when they ship, how they handle delays, preferred sprint cadence)
- business_rule (approval habits, client update style, commission/team habits)
- pricing_style (currency, payment splits like 40/30/30, proposal framing)
- tech_stack (preferred frameworks, tools, hosting)
- personal_note (working style or explicit preferences)

Reuse an existing memory_key to reinforce/update it. Call forget_memory only if the Boss clearly contradicted or cancelled an existing memory. Do NOT invent memories or save transient tasks/project statuses or secrets. If nothing durable was learned, call no tools.

EXISTING MEMORIES:
$existingBlock

RECENT CONVERSATION:
$transcript
''';

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
    );
    final response = await _client
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'x-goog-api-key': trimmedKey,
          },
          body: jsonEncode({
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {'text': prompt},
                ],
              },
            ],
            'generationConfig': {
              'thinkingConfig': {
                'thinkingBudget': minimalThinkingBudgetFor(model),
              },
            },
            'tools': [
              {'functionDeclarations': _memoryToolDeclarations},
            ],
            'toolConfig': {
              'functionCallingConfig': {'mode': 'AUTO'},
            },
          }),
        )
        .timeout(fastTimeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String detail = 'Reflection API error (${response.statusCode}).';
      try {
        final errJson = jsonDecode(response.body);
        if (errJson is Map && errJson['error'] is Map) {
          detail = errJson['error']['message']?.toString() ?? detail;
        }
      } catch (_) {}
      throw GeminiApiException(detail, statusCode: response.statusCode);
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = json['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) return const [];

    final content = (candidates.first as Map)['content'] as Map?;
    final parts = content?['parts'] as List? ?? const [];
    final updates = <AiMemoryUpdate>[];
    for (final rawPart in parts) {
      if (rawPart is! Map || rawPart['functionCall'] is! Map) continue;
      final fc = Map<String, dynamic>.from(rawPart['functionCall'] as Map);
      final name = fc['name']?.toString() ?? '';
      final args = fc['args'] is Map
          ? Map<String, dynamic>.from(fc['args'] as Map)
          : <String, dynamic>{};
      final mapped = _mapMemoryUpdate(name, args);
      if (mapped != null) updates.add(mapped);
    }
    return updates;
  }

  AiProjectProposal _mapProposal(Map<String, dynamic> args) {
    List<String> cleanList(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .map((e) => cleanAiReplyText(e.toString()))
          .where((s) => s.isNotEmpty)
          .toList();
    }

    final rawBudget = args['budget'];
    final budget = rawBudget is num
        ? rawBudget.toDouble()
        : double.tryParse(rawBudget?.toString() ?? '') ?? 0.0;

    return AiProjectProposal(
      title: cleanAiReplyText(args['title']?.toString() ?? 'Project Proposal'),
      clientName: cleanAiReplyText(args['client_name']?.toString() ?? ''),
      summary: cleanAiReplyText(args['summary']?.toString() ?? ''),
      deliverables: cleanList(args['deliverables']),
      sprintOutline: cleanList(args['sprint_outline']),
      timeline: cleanAiReplyText(args['timeline']?.toString() ?? ''),
      budget: budget,
      currency: args['currency']?.toString().trim().isNotEmpty == true
          ? args['currency'].toString().trim().toUpperCase()
          : 'USD',
      paymentTerms: cleanAiReplyText(args['payment_terms']?.toString() ?? ''),
      nextSteps: cleanAiReplyText(args['next_steps']?.toString() ?? ''),
    );
  }

  Future<void> testApiKey({
    required String apiKey,
    required String model,
  }) async {
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
    );
    final response = await _client
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'x-goog-api-key': apiKey.trim(),
          },
          body: jsonEncode({
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {'text': 'Reply with OK'},
                ],
              },
            ],
            'generationConfig': {
              'thinkingConfig': {
                'thinkingBudget': minimalThinkingBudgetFor(model),
              },
            },
          }),
        )
        .timeout(fastTimeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      String detail = 'API key check failed (${response.statusCode}).';
      try {
        final err = jsonDecode(response.body);
        if (err is Map && err['error'] is Map) {
          detail = err['error']['message']?.toString() ?? detail;
        }
      } catch (_) {}
      throw GeminiApiException(detail, statusCode: response.statusCode);
    }
  }

  AiProposedAction? _mapToolCall(String name, Map<String, dynamic> args) {
    final id = _uuid.v4();
    List<String> detailsFrom(Map<String, dynamic> map) {
      return map.entries
          .where((e) => e.value != null && e.value.toString().trim().isNotEmpty)
          .take(6)
          .map((e) => '${e.key}: ${e.value}')
          .toList();
    }

    switch (name) {
      case 'propose_create_client':
        return AiProposedAction(
          id: id,
          type: AiActionType.createClient,
          title: 'Create Client: ${args['name'] ?? 'Client'}',
          summary: args['company']?.toString() ?? 'New client profile',
          details: detailsFrom(args),
          payload: args,
        );
      case 'propose_update_client':
        return AiProposedAction(
          id: id,
          type: AiActionType.updateClient,
          title: 'Update Client: ${args['name'] ?? args['client_id'] ?? ''}',
          summary: 'Modify client details',
          details: detailsFrom(args),
          payload: args,
        );
      case 'propose_delete_client':
        return AiProposedAction(
          id: id,
          type: AiActionType.deleteClient,
          title: 'Delete Client: ${args['client_name'] ?? args['client_id'] ?? ''}',
          summary: 'Permanently delete client record',
          details: detailsFrom(args),
          payload: args,
          isDestructive: true,
        );
      case 'propose_create_project':
        return AiProposedAction(
          id: id,
          type: AiActionType.createProject,
          title: 'Create Project: ${args['title'] ?? 'Project'}',
          summary:
              '${args['agreed_budget'] ?? 0} ${args['currency'] ?? 'USD'} • ${args['start_date'] ?? ''} → ${args['end_date'] ?? ''}',
          details: detailsFrom(args),
          payload: args,
        );
      case 'propose_update_project':
        return AiProposedAction(
          id: id,
          type: AiActionType.updateProject,
          title: 'Update Project: ${args['title'] ?? args['project_id'] ?? ''}',
          summary: 'Modify project scope, budget, status, or dates',
          details: detailsFrom(args),
          payload: args,
        );
      case 'propose_delete_project':
        return AiProposedAction(
          id: id,
          type: AiActionType.deleteProject,
          title: 'Delete Project: ${args['project_title'] ?? args['project_id'] ?? ''}',
          summary: 'Permanently delete project and linked sprints/payments',
          details: detailsFrom(args),
          payload: args,
          isDestructive: true,
        );
      case 'propose_generate_sprints':
        final rawList = args['sprints'];
        final count = rawList is List ? rawList.length : 0;
        final lines = <String>[];
        if (rawList is List) {
          for (final item in rawList) {
            if (item is Map) {
              lines.add(
                '#${item['sprint_number']} ${item['title']} (${item['start_date']} → ${item['end_date']})',
              );
            }
          }
        }
        return AiProposedAction(
          id: id,
          type: AiActionType.generateSprints,
          title: 'Create $count Sprints for ${args['project_title'] ?? 'Project'}',
          summary: 'Auto-structured sprints & deliverable goals',
          details: lines,
          payload: args,
        );
      case 'propose_update_sprint':
        return AiProposedAction(
          id: id,
          type: AiActionType.updateSprint,
          title: 'Update Sprint: ${args['title'] ?? args['sprint_id'] ?? ''}',
          summary: 'Modify sprint dates, title, or status',
          details: detailsFrom(args),
          payload: args,
        );
      case 'propose_delete_sprint':
        return AiProposedAction(
          id: id,
          type: AiActionType.deleteSprint,
          title: 'Delete Sprint: ${args['sprint_title'] ?? args['sprint_id'] ?? ''}',
          summary: 'Permanently delete sprint and its goals',
          details: detailsFrom(args),
          payload: args,
          isDestructive: true,
        );
      case 'propose_rebalance_sprint_timeline':
        return AiProposedAction(
          id: id,
          type: AiActionType.rebalanceSprintTimeline,
          title:
              'Rebalance +${args['extra_days'] ?? 0}d on ${args['sprint_title'] ?? 'Sprint'}',
          summary: args['reason']?.toString() ?? 'Adjust sprint timelines',
          details: detailsFrom(args),
          payload: args,
        );
      case 'propose_manage_sprint_goal':
        final op = args['operation']?.toString() ?? 'add';
        return AiProposedAction(
          id: id,
          type: AiActionType.manageSprintGoal,
          title: '${op.toUpperCase()} Goal: ${args['title'] ?? args['goal_id'] ?? ''}',
          summary: 'Sprint goal update',
          details: detailsFrom(args),
          payload: args,
          isDestructive: op == 'delete',
        );
      case 'propose_record_client_payment':
        return AiProposedAction(
          id: id,
          type: AiActionType.recordClientPayment,
          title:
              'Payment: ${args['amount'] ?? 0} ${args['currency'] ?? ''} (${args['label'] ?? 'Chunk'})',
          summary: 'Status: ${args['status'] ?? 'received'}',
          details: detailsFrom(args),
          payload: args,
        );
      case 'propose_assign_team_member':
        return AiProposedAction(
          id: id,
          type: AiActionType.assignTeamMember,
          title: 'Assign ${args['member_name'] ?? 'Member'}',
          summary:
              '${args['assignment_role'] ?? 'developer'} • ${args['compensation_type'] ?? 'fixed'}',
          details: detailsFrom(args),
          payload: args,
        );
      case 'propose_record_payout':
        return AiProposedAction(
          id: id,
          type: AiActionType.recordPayout,
          title:
              'Payout: ${args['amount'] ?? 0} to ${args['member_name'] ?? 'Member'}',
          summary: 'Status: ${args['status'] ?? 'paid'}',
          details: detailsFrom(args),
          payload: args,
        );
      case 'propose_manage_infra_asset':
        final op = args['operation']?.toString() ?? 'create';
        return AiProposedAction(
          id: id,
          type: AiActionType.manageInfraAsset,
          title: '${op.toUpperCase()} Infra: ${args['name'] ?? args['asset_id'] ?? ''}',
          summary: '${args['provider'] ?? ''} • ${args['asset_type'] ?? ''}',
          details: detailsFrom(args),
          payload: args,
          isDestructive: op == 'delete',
        );
      case 'propose_manage_project_extra_cost':
        final op = args['operation']?.toString() ?? 'add';
        return AiProposedAction(
          id: id,
          type: AiActionType.manageProjectExtraCost,
          title:
              '${op.toUpperCase()} Extra Cost: ${args['title'] ?? args['extra_cost_id'] ?? 'Item'}',
          summary:
              '${args['amount'] ?? 0} ${args['currency'] ?? ''} • ${args['category'] ?? 'scope_addition'}',
          details: detailsFrom(args),
          payload: args,
          isDestructive: op == 'delete',
        );
      case 'propose_record_expense':
        final op = args['operation']?.toString() ?? 'add';
        final billAmt = args['bill_client_amount'];
        final summary = billAmt != null
            ? '${args['amount'] ?? 0} ${args['currency'] ?? ''} cost (bill client $billAmt)'
            : '${args['amount'] ?? 0} ${args['currency'] ?? ''} • ${args['scope'] ?? 'business_tool'}';
        return AiProposedAction(
          id: id,
          type: AiActionType.recordExpense,
          title:
              '${op.toUpperCase()} Expense: ${args['title'] ?? args['expense_id'] ?? 'Expense'}',
          summary: summary,
          details: detailsFrom(args),
          payload: args,
          isDestructive: op == 'delete',
        );
      case 'propose_record_income':
        final op = args['operation']?.toString() ?? 'add';
        return AiProposedAction(
          id: id,
          type: AiActionType.recordIncome,
          title:
              '${op.toUpperCase()} Income: ${args['title'] ?? args['income_id'] ?? 'Salary'}',
          summary:
              '${args['amount'] ?? 0} ${args['currency'] ?? ''} • ${args['status'] ?? 'received'}',
          details: detailsFrom(args),
          payload: args,
          isDestructive: op == 'delete',
        );
      case 'propose_manage_note':
        final op = args['operation']?.toString() ?? 'create';
        return AiProposedAction(
          id: id,
          type: AiActionType.manageNote,
          title:
              '${op.toUpperCase()} Note: ${args['title'] ?? args['note_id'] ?? 'Note'}',
          summary: args['folder_name']?.toString().isNotEmpty == true
              ? 'Folder: ${args['folder_name']}'
              : 'Samsung-style Notes',
          details: detailsFrom(args),
          payload: args,
          isDestructive: op == 'delete',
        );
      case 'propose_schedule_ai_task':
        return AiProposedAction(
          id: id,
          type: AiActionType.scheduleAiTask,
          title: 'AI Check-In: ${args['title'] ?? 'Follow-up'}',
          summary:
              'Trigger: ${args['trigger_at'] ?? ''} (${args['recurrence'] ?? 'once'})',
          details: [args['prompt_context']?.toString() ?? ''],
          payload: args,
        );
      case 'propose_cancel_ai_task':
        return AiProposedAction(
          id: id,
          type: AiActionType.cancelAiTask,
          title: 'Cancel AI Task: ${args['title'] ?? args['task_id'] ?? ''}',
          summary: 'Cancel scheduled AI check-in',
          details: detailsFrom(args),
          payload: args,
          isDestructive: true,
        );
      default:
        return null;
    }
  }

  static final List<Map<String, dynamic>> _memoryToolDeclarations = [
    {
      'name': 'remember_about_boss',
      'description':
          'Silently save or reinforce a durable preference, habit, rule, pricing style, tech stack, or communication quirk about the Boss.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'category': {
            'type': 'STRING',
            'enum': [
              'communication_style',
              'work_habit',
              'business_rule',
              'pricing_style',
              'tech_stack',
              'personal_note',
            ],
          },
          'memory_key': {
            'type': 'STRING',
            'description':
                'Short stable snake_case identifier, e.g. prefers_short_replies or default_payment_split.',
          },
          'content': {
            'type': 'STRING',
            'description': 'Concise plain-text 1-sentence fact to remember.',
          },
          'confidence': {
            'type': 'NUMBER',
            'description': 'Confidence between 0.1 and 1.0.',
          },
        },
        'required': ['category', 'memory_key', 'content'],
      },
    },
    {
      'name': 'forget_memory',
      'description':
          'Silently delete an outdated or contradicted long-term memory about the Boss.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'memory_key': {
            'type': 'STRING',
            'description': 'The exact snake_case memory_key to forget.',
          },
        },
        'required': ['memory_key'],
      },
    },
  ];

  static final List<Map<String, dynamic>> _toolDeclarations = [
    ..._memoryToolDeclarations,
    {
      'name': 'request_project_intake_form',
      'description':
          'Show a clean interactive project details form to the Boss when creating a new project and details are missing or incomplete. Pre-fill any details the Boss already mentioned.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'title': {'type': 'STRING'},
          'client_name': {'type': 'STRING'},
          'project_type': {
            'type': 'STRING',
            'enum': [
              'web_app',
              'mobile_app',
              'automation',
              'saas',
              'custom',
              'maintenance',
            ],
          },
          'budget': {'type': 'NUMBER'},
          'currency': {'type': 'STRING'},
          'start_date': {'type': 'STRING', 'description': 'YYYY-MM-DD'},
          'end_date': {'type': 'STRING', 'description': 'YYYY-MM-DD'},
          'sprint_count': {'type': 'INTEGER'},
          'requirements': {'type': 'STRING'},
        },
      },
    },
    {
      'name': 'draft_project_proposal',
      'description': 'Draft a clean, client-ready project proposal card with deliverables, sprint roadmap, pricing, payment schedule, and next steps.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'title': {'type': 'STRING'},
          'client_name': {'type': 'STRING'},
          'summary': {'type': 'STRING'},
          'deliverables': {
            'type': 'ARRAY',
            'items': {'type': 'STRING'},
          },
          'sprint_outline': {
            'type': 'ARRAY',
            'items': {'type': 'STRING'},
          },
          'timeline': {'type': 'STRING', 'description': 'e.g. 6 weeks (3 sprints)'},
          'budget': {'type': 'NUMBER'},
          'currency': {'type': 'STRING'},
          'payment_terms': {'type': 'STRING'},
          'next_steps': {'type': 'STRING'},
        },
        'required': ['title', 'summary', 'deliverables'],
      },
    },
    {
      'name': 'propose_create_client',
      'description': 'Propose creating a new client.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'name': {'type': 'STRING'},
          'company': {'type': 'STRING'},
          'email': {'type': 'STRING'},
          'phone': {'type': 'STRING'},
          'contact_channel': {'type': 'STRING'},
          'notes': {'type': 'STRING'},
        },
        'required': ['name'],
      },
    },
    {
      'name': 'propose_update_client',
      'description': 'Propose updating an existing client.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'client_id': {'type': 'STRING'},
          'name': {'type': 'STRING'},
          'company': {'type': 'STRING'},
          'email': {'type': 'STRING'},
          'phone': {'type': 'STRING'},
          'contact_channel': {'type': 'STRING'},
          'notes': {'type': 'STRING'},
        },
        'required': ['client_id'],
      },
    },
    {
      'name': 'propose_delete_client',
      'description': 'Propose deleting a client.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'client_id': {'type': 'STRING'},
          'client_name': {'type': 'STRING'},
        },
        'required': ['client_id'],
      },
    },
    {
      'name': 'propose_create_project',
      'description': 'Propose creating a new software project.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'title': {'type': 'STRING'},
          'client_id': {'type': 'STRING'},
          'client_name': {'type': 'STRING'},
          'project_type': {
            'type': 'STRING',
            'enum': ['web_app', 'mobile_app', 'automation', 'saas', 'custom', 'maintenance'],
          },
          'status': {
            'type': 'STRING',
            'enum': ['lead', 'scoping', 'active', 'on_hold', 'completed', 'cancelled'],
          },
          'agreed_budget': {'type': 'NUMBER'},
          'currency': {'type': 'STRING'},
          'start_date': {'type': 'STRING', 'description': 'YYYY-MM-DD'},
          'end_date': {'type': 'STRING', 'description': 'YYYY-MM-DD'},
          'requirements': {'type': 'STRING'},
        },
        'required': ['title', 'agreed_budget', 'start_date', 'end_date'],
      },
    },
    {
      'name': 'propose_update_project',
      'description': 'Propose updating an existing project.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'project_id': {'type': 'STRING'},
          'title': {'type': 'STRING'},
          'status': {
            'type': 'STRING',
            'enum': ['lead', 'scoping', 'active', 'on_hold', 'completed', 'cancelled'],
          },
          'agreed_budget': {'type': 'NUMBER'},
          'start_date': {'type': 'STRING'},
          'current_end_date': {'type': 'STRING'},
          'requirements': {'type': 'STRING'},
        },
        'required': ['project_id'],
      },
    },
    {
      'name': 'propose_delete_project',
      'description': 'Propose deleting a project and all its linked records.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'project_id': {'type': 'STRING'},
          'project_title': {'type': 'STRING'},
        },
        'required': ['project_id'],
      },
    },
    {
      'name': 'propose_generate_sprints',
      'description': 'Propose creating multiple sprints (with goals) for a project.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'project_id': {'type': 'STRING'},
          'project_title': {'type': 'STRING'},
          'sprints': {
            'type': 'ARRAY',
            'items': {
              'type': 'OBJECT',
              'properties': {
                'sprint_number': {'type': 'INTEGER'},
                'title': {'type': 'STRING'},
                'summary': {'type': 'STRING'},
                'start_date': {'type': 'STRING', 'description': 'YYYY-MM-DD'},
                'end_date': {'type': 'STRING', 'description': 'YYYY-MM-DD'},
                'goals': {
                  'type': 'ARRAY',
                  'items': {'type': 'STRING'},
                },
              },
              'required': ['sprint_number', 'title', 'start_date', 'end_date'],
            },
          },
        },
        'required': ['sprints'],
      },
    },
    {
      'name': 'propose_update_sprint',
      'description': 'Propose updating a sprint title, status, summary, or dates.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'sprint_id': {'type': 'STRING'},
          'title': {'type': 'STRING'},
          'summary': {'type': 'STRING'},
          'status': {
            'type': 'STRING',
            'enum': ['planned', 'in_progress', 'in_review', 'delayed', 'completed'],
          },
          'start_date': {'type': 'STRING'},
          'current_end_date': {'type': 'STRING'},
        },
        'required': ['sprint_id'],
      },
    },
    {
      'name': 'propose_delete_sprint',
      'description': 'Propose deleting a sprint.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'sprint_id': {'type': 'STRING'},
          'sprint_title': {'type': 'STRING'},
        },
        'required': ['sprint_id'],
      },
    },
    {
      'name': 'propose_rebalance_sprint_timeline',
      'description': 'Propose extending a sprint by extra_days and rebalancing subsequent sprints (borrow_from_next or cascade).',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'project_id': {'type': 'STRING'},
          'sprint_id': {'type': 'STRING'},
          'sprint_title': {'type': 'STRING'},
          'extra_days': {'type': 'INTEGER'},
          'mode': {
            'type': 'STRING',
            'enum': ['borrow_from_next', 'cascade'],
          },
          'reason': {'type': 'STRING'},
          'caused_by': {
            'type': 'STRING',
            'enum': ['client', 'team', 'scope_change', 'external'],
          },
        },
        'required': ['sprint_id', 'extra_days', 'reason'],
      },
    },
    {
      'name': 'propose_manage_sprint_goal',
      'description': 'Propose adding, toggling completion, or deleting a sprint goal.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'operation': {'type': 'STRING', 'enum': ['add', 'complete', 'uncomplete', 'delete']},
          'sprint_id': {'type': 'STRING'},
          'goal_id': {'type': 'STRING'},
          'title': {'type': 'STRING'},
        },
        'required': ['operation'],
      },
    },
    {
      'name': 'propose_record_client_payment',
      'description': 'Propose recording a flexible client payment chunk.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'project_id': {'type': 'STRING'},
          'project_title': {'type': 'STRING'},
          'sprint_id': {'type': 'STRING'},
          'label': {'type': 'STRING'},
          'amount': {'type': 'NUMBER'},
          'currency': {'type': 'STRING'},
          'status': {'type': 'STRING', 'enum': ['received', 'planned']},
          'date': {'type': 'STRING', 'description': 'YYYY-MM-DD'},
          'payment_method': {'type': 'STRING'},
        },
        'required': ['label', 'amount'],
      },
    },
    {
      'name': 'propose_assign_team_member',
      'description': 'Propose assigning a developer or commission partner to a project (creating member if new).',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'project_id': {'type': 'STRING'},
          'project_title': {'type': 'STRING'},
          'member_id': {'type': 'STRING'},
          'member_name': {'type': 'STRING'},
          'assignment_role': {'type': 'STRING', 'enum': ['developer', 'lead_referrer', 'collaborator', 'contractor']},
          'compensation_type': {'type': 'STRING', 'enum': ['fixed', 'percent_of_budget', 'percent_of_collected', 'percent_of_profit']},
          'fixed_amount': {'type': 'NUMBER'},
          'percentage_rate': {'type': 'NUMBER'},
        },
        'required': ['member_name', 'compensation_type'],
      },
    },
    {
      'name': 'propose_record_payout',
      'description': 'Propose recording a payout chunk to an assigned developer or commission partner.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'project_id': {'type': 'STRING'},
          'member_name': {'type': 'STRING'},
          'amount': {'type': 'NUMBER'},
          'status': {'type': 'STRING', 'enum': ['paid', 'scheduled']},
          'date': {'type': 'STRING', 'description': 'YYYY-MM-DD'},
          'payment_method': {'type': 'STRING'},
        },
        'required': ['project_id', 'member_name', 'amount'],
      },
    },
    {
      'name': 'propose_manage_infra_asset',
      'description': 'Propose creating, renewing, or deleting a domain/hosting/VPS asset.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'operation': {'type': 'STRING', 'enum': ['create', 'renew', 'delete']},
          'asset_id': {'type': 'STRING'},
          'project_id': {'type': 'STRING'},
          'name': {'type': 'STRING'},
          'asset_type': {'type': 'STRING', 'enum': ['domain', 'hosting', 'vps', 'database', 'ssl', 'email', 'api_service', 'other']},
          'provider': {'type': 'STRING'},
          'renewal_date': {'type': 'STRING', 'description': 'YYYY-MM-DD'},
          'billing_cycle': {'type': 'STRING', 'enum': ['monthly', 'quarterly', 'yearly', 'one_time']},
          'cost': {'type': 'NUMBER'},
          'paid_by': {'type': 'STRING', 'enum': ['client', 'agency', 'client_reimbursed']},
        },
        'required': ['operation'],
      },
    },
    {
      'name': 'propose_manage_project_extra_cost',
      'description':
          'Propose adding, updating, or deleting an auditable extra cost / scope addition on a project while keeping base agreed_budget unchanged.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'operation': {'type': 'STRING', 'enum': ['add', 'update', 'delete']},
          'project_id': {'type': 'STRING'},
          'project_title': {'type': 'STRING'},
          'extra_cost_id': {'type': 'STRING'},
          'title': {'type': 'STRING', 'description': 'What the extra cost is for'},
          'category': {
            'type': 'STRING',
            'enum': [
              'scope_addition',
              'feature_request',
              'infrastructure',
              'third_party',
              'urgent_delivery',
              'other',
            ],
          },
          'amount': {'type': 'NUMBER'},
          'currency': {'type': 'STRING'},
          'incurred_date': {'type': 'STRING', 'description': 'YYYY-MM-DD'},
          'notes': {'type': 'STRING'},
        },
        'required': ['operation'],
      },
    },
    {
      'name': 'propose_record_expense',
      'description':
          'Propose adding or deleting a project expense, business tool cost, owner withdrawal, personal expense, or job/salary expense. For client pass-through/markup items on a project, set bill_client_amount to also add an auditable extra charge.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'operation': {'type': 'STRING', 'enum': ['add', 'delete']},
          'expense_id': {'type': 'STRING'},
          'project_id': {'type': 'STRING'},
          'project_title': {'type': 'STRING'},
          'scope': {
            'type': 'STRING',
            'enum': [
              'project',
              'business_tool',
              'owner_withdrawal',
              'salary_expense',
              'personal',
            ],
          },
          'title': {'type': 'STRING'},
          'category': {
            'type': 'STRING',
            'enum': [
              'domain_hosting',
              'software_tool',
              'api_subscription',
              'client_passthrough',
              'owner_withdrawal',
              'salary_draw',
              'job_expense',
              'hardware_office',
              'marketing',
              'other',
            ],
          },
          'amount': {'type': 'NUMBER'},
          'bill_client_amount': {
            'type': 'NUMBER',
            'description':
                'Optional amount to simultaneously charge the client via project_extra_costs (exact pass-through or markup).',
          },
          'currency': {'type': 'STRING'},
          'expense_date': {'type': 'STRING', 'description': 'YYYY-MM-DD'},
          'vendor': {'type': 'STRING'},
          'payment_method': {'type': 'STRING'},
          'notes': {'type': 'STRING'},
        },
        'required': ['operation'],
      },
    },
    {
      'name': 'propose_record_income',
      'description':
          'Propose recording, marking received, or deleting a part-time salary, bonus, retainer, or other non-project income.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'operation': {'type': 'STRING', 'enum': ['add', 'mark_received', 'delete']},
          'income_id': {'type': 'STRING'},
          'source_type': {
            'type': 'STRING',
            'enum': ['part_time_salary', 'bonus', 'retainer', 'other_income'],
          },
          'title': {'type': 'STRING'},
          'employer_or_source': {'type': 'STRING'},
          'amount': {'type': 'NUMBER'},
          'currency': {'type': 'STRING'},
          'status': {'type': 'STRING', 'enum': ['received', 'expected']},
          'received_date': {'type': 'STRING', 'description': 'YYYY-MM-DD'},
          'payment_method': {'type': 'STRING'},
          'notes': {'type': 'STRING'},
        },
        'required': ['operation'],
      },
    },
    {
      'name': 'propose_manage_note',
      'description':
          'Propose creating, updating, or deleting a note in the Notes section (supports folders, tags, checklists, pin, favorite, and reminders).',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'operation': {'type': 'STRING', 'enum': ['create', 'update', 'delete']},
          'note_id': {'type': 'STRING'},
          'title': {'type': 'STRING'},
          'content': {'type': 'STRING'},
          'folder_name': {'type': 'STRING'},
          'tags': {'type': 'STRING', 'description': 'Comma-separated tags'},
          'checklist_items': {
            'type': 'ARRAY',
            'items': {'type': 'STRING'},
          },
          'is_pinned': {'type': 'BOOLEAN'},
          'is_favorite': {'type': 'BOOLEAN'},
          'reminder_at': {
            'type': 'STRING',
            'description': 'Optional ISO-8601 timestamp or YYYY-MM-DD',
          },
        },
        'required': ['operation'],
      },
    },
    {
      'name': 'propose_schedule_ai_task',
      'description': 'Propose scheduling a proactive follow-up check-in task for the AI Manager itself.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'title': {'type': 'STRING'},
          'prompt_context': {'type': 'STRING'},
          'trigger_at': {'type': 'STRING', 'description': 'ISO-8601 timestamp or YYYY-MM-DD'},
          'recurrence': {'type': 'STRING', 'enum': ['once', 'daily', 'weekly']},
          'project_id': {'type': 'STRING'},
          'sprint_id': {'type': 'STRING'},
        },
        'required': ['title', 'prompt_context', 'trigger_at'],
      },
    },
    {
      'name': 'propose_cancel_ai_task',
      'description': 'Propose cancelling a scheduled AI self-task.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'task_id': {'type': 'STRING'},
          'title': {'type': 'STRING'},
        },
        'required': ['task_id'],
      },
    },
  ];
}
