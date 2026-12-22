import 'dart:convert';

enum AiActionType {
  createClient('create_client', 'Create Client'),
  updateClient('update_client', 'Update Client'),
  deleteClient('delete_client', 'Delete Client'),
  createProject('create_project', 'Create Project'),
  updateProject('update_project', 'Update Project'),
  deleteProject('delete_project', 'Delete Project'),
  generateSprints('generate_sprints', 'Create Sprints'),
  updateSprint('update_sprint', 'Update Sprint'),
  deleteSprint('delete_sprint', 'Delete Sprint'),
  rebalanceSprintTimeline('rebalance_sprint_timeline', 'Rebalance Timeline'),
  manageSprintGoal('manage_sprint_goal', 'Manage Sprint Goal'),
  recordClientPayment('record_client_payment', 'Record Client Payment'),
  assignTeamMember('assign_team_member', 'Assign Team Member'),
  recordPayout('record_payout', 'Record Payout'),
  manageInfraAsset('manage_infra_asset', 'Manage Domain / Hosting'),
  manageProjectExtraCost('manage_project_extra_cost', 'Manage Extra Cost'),
  recordExpense('record_expense', 'Record Expense'),
  recordIncome('record_income', 'Record Salary / Income'),
  manageNote('manage_note', 'Manage Note'),
  scheduleAiTask('schedule_ai_task', 'Schedule AI Check-In'),
  cancelAiTask('cancel_ai_task', 'Cancel AI Task');

  const AiActionType(this.key, this.label);
  final String key;
  final String label;

  static AiActionType fromKey(String key) {
    return AiActionType.values.firstWhere(
      (e) => e.key == key,
      orElse: () => AiActionType.scheduleAiTask,
    );
  }
}

enum ActionPlanStatus {
  pending('pending', 'Awaiting Approval'),
  applied('applied', 'Applied'),
  rejected('rejected', 'Rejected'),
  partiallyApplied('partially_applied', 'Partially Applied');

  const ActionPlanStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static ActionPlanStatus fromDb(String? value) {
    return ActionPlanStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => ActionPlanStatus.pending,
    );
  }
}

enum RebalanceMode {
  borrowFromNext('borrow_from_next', 'Borrow Next'),
  cascade('cascade', 'Cascade');

  const RebalanceMode(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static RebalanceMode fromDb(String? value) {
    return value == 'cascade'
        ? RebalanceMode.cascade
        : RebalanceMode.borrowFromNext;
  }
}

class AiProposedAction {
  const AiProposedAction({
    required this.id,
    required this.type,
    required this.title,
    required this.summary,
    this.details = const [],
    required this.payload,
    this.isDestructive = false,
    this.selected = true,
  });

  final String id;
  final AiActionType type;
  final String title;
  final String summary;
  final List<String> details;
  final Map<String, dynamic> payload;
  final bool isDestructive;
  final bool selected;

  AiProposedAction copyWith({
    String? title,
    String? summary,
    List<String>? details,
    Map<String, dynamic>? payload,
    bool? isDestructive,
    bool? selected,
  }) {
    return AiProposedAction(
      id: id,
      type: type,
      title: title ?? this.title,
      summary: summary ?? this.summary,
      details: details ?? this.details,
      payload: payload ?? this.payload,
      isDestructive: isDestructive ?? this.isDestructive,
      selected: selected ?? this.selected,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.key,
        'title': title,
        'summary': summary,
        'details': details,
        'payload': payload,
        'is_destructive': isDestructive,
        'selected': selected,
      };

  factory AiProposedAction.fromJson(Map<String, dynamic> json) {
    final rawDetails = json['details'];
    final detailsList = rawDetails is List
        ? rawDetails.map((e) => e.toString()).toList()
        : const <String>[];
    final rawPayload = json['payload'];
    final payloadMap = rawPayload is Map
        ? Map<String, dynamic>.from(rawPayload)
        : <String, dynamic>{};
    return AiProposedAction(
      id: json['id']?.toString() ?? '',
      type: AiActionType.fromKey(json['type']?.toString() ?? ''),
      title: json['title']?.toString() ?? '',
      summary: json['summary']?.toString() ?? '',
      details: detailsList,
      payload: payloadMap,
      isDestructive: json['is_destructive'] == true,
      selected: json['selected'] != false,
    );
  }
}

class AiActionPlan {
  const AiActionPlan({
    required this.actions,
    this.status = ActionPlanStatus.pending,
    this.appliedNote,
  });

  final List<AiProposedAction> actions;
  final ActionPlanStatus status;
  final String? appliedNote;

  bool get isPending => status == ActionPlanStatus.pending;

  AiActionPlan copyWith({
    List<AiProposedAction>? actions,
    ActionPlanStatus? status,
    String? appliedNote,
  }) {
    return AiActionPlan(
      actions: actions ?? this.actions,
      status: status ?? this.status,
      appliedNote: appliedNote ?? this.appliedNote,
    );
  }

  Map<String, dynamic> toJson() => {
        'actions': actions.map((a) => a.toJson()).toList(),
        'status': status.dbValue,
        if (appliedNote != null) 'applied_note': appliedNote,
      };

  String toJsonString() => jsonEncode(toJson());

  factory AiActionPlan.fromJson(Map<String, dynamic> json) {
    final rawActions = json['actions'];
    final actionsList = rawActions is List
        ? rawActions
            .whereType<Map>()
            .map((m) => AiProposedAction.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : const <AiProposedAction>[];
    return AiActionPlan(
      actions: actionsList,
      status: ActionPlanStatus.fromDb(json['status']?.toString()),
      appliedNote: json['applied_note']?.toString(),
    );
  }
}

class AiProjectProposal {
  const AiProjectProposal({
    required this.title,
    required this.clientName,
    required this.summary,
    this.deliverables = const [],
    this.sprintOutline = const [],
    this.timeline = '',
    this.budget = 0,
    this.currency = 'USD',
    this.paymentTerms = '',
    this.nextSteps = '',
  });

  final String title;
  final String clientName;
  final String summary;
  final List<String> deliverables;
  final List<String> sprintOutline;
  final String timeline;
  final double budget;
  final String currency;
  final String paymentTerms;
  final String nextSteps;

  Map<String, dynamic> toJson() => {
        'title': title,
        'client_name': clientName,
        'summary': summary,
        'deliverables': deliverables,
        'sprint_outline': sprintOutline,
        'timeline': timeline,
        'budget': budget,
        'currency': currency,
        'payment_terms': paymentTerms,
        'next_steps': nextSteps,
      };

  String toJsonString() => jsonEncode(toJson());

  /// Clean plain-text proposal ready to copy into WhatsApp, Email, or Docs.
  String toPlainText() {
    final b = StringBuffer();
    b.writeln('Project Proposal: $title');
    if (clientName.trim().isNotEmpty) b.writeln('Prepared for: $clientName');
    if (timeline.trim().isNotEmpty) b.writeln('Estimated Timeline: $timeline');
    if (budget > 0) {
      final rounded = budget == budget.roundToDouble()
          ? budget.toStringAsFixed(0)
          : budget.toStringAsFixed(2);
      b.writeln('Investment: $currency $rounded');
    }
    b.writeln();
    if (summary.trim().isNotEmpty) {
      b.writeln('Overview');
      b.writeln(summary.trim());
      b.writeln();
    }
    if (deliverables.isNotEmpty) {
      b.writeln('Deliverables');
      for (final d in deliverables) {
        b.writeln('• $d');
      }
      b.writeln();
    }
    if (sprintOutline.isNotEmpty) {
      b.writeln('Sprint Plan');
      for (final s in sprintOutline) {
        b.writeln('• $s');
      }
      b.writeln();
    }
    if (paymentTerms.trim().isNotEmpty) {
      b.writeln('Payment Schedule');
      b.writeln(paymentTerms.trim());
      b.writeln();
    }
    if (nextSteps.trim().isNotEmpty) {
      b.writeln('Next Steps');
      b.writeln(nextSteps.trim());
    }
    return b.toString().trim();
  }

  factory AiProjectProposal.fromJson(Map<String, dynamic> json) {
    List<String> strList(dynamic v) =>
        v is List ? v.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList() : const [];
    final rawBudget = json['budget'];
    final parsedBudget = rawBudget is num
        ? rawBudget.toDouble()
        : double.tryParse(rawBudget?.toString() ?? '') ?? 0.0;
    return AiProjectProposal(
      title: json['title']?.toString() ?? 'Project Proposal',
      clientName: json['client_name']?.toString() ?? '',
      summary: json['summary']?.toString() ?? '',
      deliverables: strList(json['deliverables']),
      sprintOutline: strList(json['sprint_outline']),
      timeline: json['timeline']?.toString() ?? '',
      budget: parsedBudget,
      currency: json['currency']?.toString() ?? 'USD',
      paymentTerms: json['payment_terms']?.toString() ?? '',
      nextSteps: json['next_steps']?.toString() ?? '',
    );
  }
}

class AiChatMessage {
  const AiChatMessage({
    required this.id,
    required this.role,
    required this.content,
    this.isProactive = false,
    this.isRead = true,
    this.actionPlan,
    this.proposal,
    this.quickReplies = const [],
    this.relatedProjectId,
    required this.createdAt,
  });

  final String id;
  final String role; // 'user', 'assistant', 'system'
  final String content;
  final bool isProactive;
  final bool isRead;
  final AiActionPlan? actionPlan;
  final AiProjectProposal? proposal;
  final List<String> quickReplies;
  final String? relatedProjectId;
  final DateTime createdAt;

  bool get isUser => role == 'user';

  AiChatMessage copyWith({
    bool? isRead,
    AiActionPlan? actionPlan,
    AiProjectProposal? proposal,
    List<String>? quickReplies,
  }) {
    return AiChatMessage(
      id: id,
      role: role,
      content: content,
      isProactive: isProactive,
      isRead: isRead ?? this.isRead,
      actionPlan: actionPlan ?? this.actionPlan,
      proposal: proposal ?? this.proposal,
      quickReplies: quickReplies ?? this.quickReplies,
      relatedProjectId: relatedProjectId,
      createdAt: createdAt,
    );
  }
}

class AiSelfTask {
  const AiSelfTask({
    required this.id,
    required this.title,
    required this.promptContext,
    required this.triggerAt,
    this.recurrence = 'once',
    this.status = 'pending',
    this.projectId,
    this.projectTitle,
    this.sprintId,
    this.dedupeKey,
    this.triggeredAt,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String promptContext;
  final DateTime triggerAt;
  final String recurrence; // 'once', 'daily', 'weekly'
  final String status; // 'pending', 'triggered', 'completed', 'cancelled'
  final String? projectId;
  final String? projectTitle;
  final String? sprintId;
  final String? dedupeKey;
  final DateTime? triggeredAt;
  final DateTime createdAt;

  bool get isPending => status == 'pending';
}

enum AiMemoryCategory {
  communicationStyle('communication_style', 'Communication'),
  workHabit('work_habit', 'Work Habit'),
  businessRule('business_rule', 'Business Rule'),
  pricingStyle('pricing_style', 'Pricing'),
  techStack('tech_stack', 'Tech Stack'),
  personalNote('personal_note', 'Preference');

  const AiMemoryCategory(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static AiMemoryCategory fromDb(String? value) {
    final normalized = value?.trim().toLowerCase() ?? '';
    return AiMemoryCategory.values.firstWhere(
      (e) => e.dbValue == normalized || e.name.toLowerCase() == normalized,
      orElse: () => AiMemoryCategory.personalNote,
    );
  }
}

class AiMemory {
  const AiMemory({
    required this.id,
    required this.category,
    required this.memoryKey,
    required this.content,
    this.confidence = 0.80,
    this.reinforcements = 1,
    this.isPinned = false,
    this.source = 'observed',
    required this.lastObservedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final AiMemoryCategory category;
  final String memoryKey;
  final String content;
  final double confidence;
  final int reinforcements;
  final bool isPinned;
  final String source; // 'observed', 'reflected', 'manual'
  final DateTime lastObservedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  AiMemory copyWith({
    AiMemoryCategory? category,
    String? memoryKey,
    String? content,
    double? confidence,
    int? reinforcements,
    bool? isPinned,
    String? source,
    DateTime? lastObservedAt,
    DateTime? updatedAt,
  }) {
    return AiMemory(
      id: id,
      category: category ?? this.category,
      memoryKey: memoryKey ?? this.memoryKey,
      content: content ?? this.content,
      confidence: confidence ?? this.confidence,
      reinforcements: reinforcements ?? this.reinforcements,
      isPinned: isPinned ?? this.isPinned,
      source: source ?? this.source,
      lastObservedAt: lastObservedAt ?? this.lastObservedAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class AiMemoryUpdate {
  const AiMemoryUpdate({
    this.category = AiMemoryCategory.personalNote,
    required this.memoryKey,
    this.content = '',
    this.confidence = 0.80,
    this.isForget = false,
  });

  final AiMemoryCategory category;
  final String memoryKey;
  final String content;
  final double confidence;
  final bool isForget;
}

class ProjectIntakePrefill {
  const ProjectIntakePrefill({
    this.title = '',
    this.clientName = '',
    this.projectType = 'web_app',
    this.budget,
    this.currency = 'USD',
    this.startDate,
    this.endDate,
    this.sprintCount = 3,
    this.requirements = '',
    this.submitted = false,
  });

  final String title;
  final String clientName;
  final String projectType;
  final double? budget;
  final String currency;
  final String? startDate;
  final String? endDate;
  final int sprintCount;
  final String requirements;
  final bool submitted;

  ProjectIntakePrefill copyWith({
    String? title,
    String? clientName,
    String? projectType,
    double? budget,
    String? currency,
    String? startDate,
    String? endDate,
    int? sprintCount,
    String? requirements,
    bool? submitted,
  }) {
    return ProjectIntakePrefill(
      title: title ?? this.title,
      clientName: clientName ?? this.clientName,
      projectType: projectType ?? this.projectType,
      budget: budget ?? this.budget,
      currency: currency ?? this.currency,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      sprintCount: sprintCount ?? this.sprintCount,
      requirements: requirements ?? this.requirements,
      submitted: submitted ?? this.submitted,
    );
  }
}
