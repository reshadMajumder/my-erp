import '../../core/utils/db_parsers.dart';

enum SprintStatus {
  planned('planned', 'Planned'),
  inProgress('in_progress', 'In Progress'),
  inReview('in_review', 'In Review'),
  delayed('delayed', 'Delayed'),
  completed('completed', 'Completed');

  const SprintStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static SprintStatus fromDb(String? value) {
    return SprintStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => SprintStatus.planned,
    );
  }
}

enum DelayCause {
  client('client', 'Client Delay'),
  team('team', 'Team / Internal'),
  scopeChange('scope_change', 'Scope Change'),
  external('external', 'External / 3rd Party');

  const DelayCause(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static DelayCause fromDb(String? value) {
    return DelayCause.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => DelayCause.scopeChange,
    );
  }
}

class Sprint {
  const Sprint({
    required this.id,
    required this.projectId,
    this.projectTitle,
    required this.sprintNumber,
    required this.title,
    this.summary,
    required this.status,
    required this.startDate,
    required this.originalEndDate,
    required this.currentEndDate,
    this.totalDelayDays = 0,
    this.completedAt,
    required this.createdAt,
    required this.updatedAt,
    this.totalGoals = 0,
    this.completedGoals = 0,
  });

  final String id;
  final String projectId;
  final String? projectTitle;
  final int sprintNumber;
  final String title;
  final String? summary;
  final SprintStatus status;
  final DateTime startDate;
  final DateTime originalEndDate;
  final DateTime currentEndDate;
  final int totalDelayDays;
  final DateTime? completedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int totalGoals;
  final int completedGoals;

  bool get isCompleted => status == SprintStatus.completed;
  bool get isDelayed =>
      status == SprintStatus.delayed ||
      totalDelayDays > 0 ||
      currentEndDate.isAfter(originalEndDate);

  double get goalProgress =>
      totalGoals == 0 ? 0.0 : (completedGoals / totalGoals).clamp(0.0, 1.0);

  int daysRemaining({DateTime? from}) {
    final today = dateOnly(from ?? DateTime.now());
    return daysBetweenDateOnly(today, currentEndDate);
  }

  Sprint copyWith({
    String? id,
    String? projectId,
    String? projectTitle,
    int? sprintNumber,
    String? title,
    String? summary,
    SprintStatus? status,
    DateTime? startDate,
    DateTime? originalEndDate,
    DateTime? currentEndDate,
    int? totalDelayDays,
    DateTime? completedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? totalGoals,
    int? completedGoals,
  }) {
    return Sprint(
      id: id ?? this.id,
      projectId: projectId ?? this.projectId,
      projectTitle: projectTitle ?? this.projectTitle,
      sprintNumber: sprintNumber ?? this.sprintNumber,
      title: title ?? this.title,
      summary: summary ?? this.summary,
      status: status ?? this.status,
      startDate: startDate ?? this.startDate,
      originalEndDate: originalEndDate ?? this.originalEndDate,
      currentEndDate: currentEndDate ?? this.currentEndDate,
      totalDelayDays: totalDelayDays ?? this.totalDelayDays,
      completedAt: completedAt ?? this.completedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      totalGoals: totalGoals ?? this.totalGoals,
      completedGoals: completedGoals ?? this.completedGoals,
    );
  }
}

class SprintGoal {
  const SprintGoal({
    required this.id,
    required this.sprintId,
    required this.title,
    this.description,
    this.assignedMemberId,
    this.assignedMemberName,
    this.isCompleted = false,
    this.completedAt,
    this.sortOrder = 0,
    required this.createdAt,
  });

  final String id;
  final String sprintId;
  final String title;
  final String? description;
  final String? assignedMemberId;
  final String? assignedMemberName;
  final bool isCompleted;
  final DateTime? completedAt;
  final int sortOrder;
  final DateTime createdAt;

  SprintGoal copyWith({
    bool? isCompleted,
    DateTime? completedAt,
    String? title,
    String? description,
    String? assignedMemberId,
    String? assignedMemberName,
  }) {
    return SprintGoal(
      id: id,
      sprintId: sprintId,
      title: title ?? this.title,
      description: description ?? this.description,
      assignedMemberId: assignedMemberId ?? this.assignedMemberId,
      assignedMemberName: assignedMemberName ?? this.assignedMemberName,
      isCompleted: isCompleted ?? this.isCompleted,
      completedAt: completedAt ?? this.completedAt,
      sortOrder: sortOrder,
      createdAt: createdAt,
    );
  }
}

class SprintUpdate {
  const SprintUpdate({
    required this.id,
    required this.sprintId,
    required this.updateTitle,
    required this.highlights,
    this.demoUrl,
    this.sharedWithClient = false,
    this.sharedAt,
    required this.createdAt,
  });

  final String id;
  final String sprintId;
  final String updateTitle;
  final String highlights;
  final String? demoUrl;
  final bool sharedWithClient;
  final DateTime? sharedAt;
  final DateTime createdAt;
}

class DelayLog {
  const DelayLog({
    required this.id,
    required this.projectId,
    this.sprintId,
    this.sprintTitle,
    required this.extraDays,
    required this.reason,
    required this.causedBy,
    required this.cascadedToFuture,
    required this.createdAt,
  });

  final String id;
  final String projectId;
  final String? sprintId;
  final String? sprintTitle;
  final int extraDays;
  final String reason;
  final DelayCause causedBy;
  final bool cascadedToFuture;
  final DateTime createdAt;
}
