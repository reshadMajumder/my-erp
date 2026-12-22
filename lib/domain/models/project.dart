import '../../core/utils/db_parsers.dart';

enum ProjectStatus {
  lead('lead', 'Lead'),
  scoping('scoping', 'Scoping'),
  active('active', 'Active'),
  onHold('on_hold', 'On Hold'),
  completed('completed', 'Completed'),
  cancelled('cancelled', 'Cancelled');

  const ProjectStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static ProjectStatus fromDb(String? value) {
    return ProjectStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => ProjectStatus.active,
    );
  }
}

enum ProjectType {
  webApp('web_app', 'Web App'),
  mobileApp('mobile_app', 'Mobile App'),
  automation('automation', 'Automation'),
  saas('saas', 'SaaS Product'),
  custom('custom', 'Custom Software'),
  maintenance('maintenance', 'Maintenance');

  const ProjectType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static ProjectType fromDb(String? value) {
    return ProjectType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => ProjectType.webApp,
    );
  }
}

class Project {
  const Project({
    required this.id,
    required this.clientId,
    this.clientName,
    required this.title,
    required this.projectType,
    this.requirements,
    required this.status,
    required this.agreedBudget,
    required this.currency,
    required this.startDate,
    required this.originalEndDate,
    required this.currentEndDate,
    this.totalDelayDays = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String clientId;
  final String? clientName;
  final String title;
  final ProjectType projectType;
  final String? requirements;
  final ProjectStatus status;
  final double agreedBudget;
  final String currency;
  final DateTime startDate;
  final DateTime originalEndDate;
  final DateTime currentEndDate;
  final int totalDelayDays;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isDelayed =>
      totalDelayDays > 0 || currentEndDate.isAfter(originalEndDate);

  bool get isFinished =>
      status == ProjectStatus.completed || status == ProjectStatus.cancelled;

  int daysRemaining({DateTime? from}) {
    final today = dateOnly(from ?? DateTime.now());
    return daysBetweenDateOnly(today, currentEndDate);
  }

  Project copyWith({
    String? id,
    String? clientId,
    String? clientName,
    String? title,
    ProjectType? projectType,
    String? requirements,
    ProjectStatus? status,
    double? agreedBudget,
    String? currency,
    DateTime? startDate,
    DateTime? originalEndDate,
    DateTime? currentEndDate,
    int? totalDelayDays,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Project(
      id: id ?? this.id,
      clientId: clientId ?? this.clientId,
      clientName: clientName ?? this.clientName,
      title: title ?? this.title,
      projectType: projectType ?? this.projectType,
      requirements: requirements ?? this.requirements,
      status: status ?? this.status,
      agreedBudget: agreedBudget ?? this.agreedBudget,
      currency: currency ?? this.currency,
      startDate: startDate ?? this.startDate,
      originalEndDate: originalEndDate ?? this.originalEndDate,
      currentEndDate: currentEndDate ?? this.currentEndDate,
      totalDelayDays: totalDelayDays ?? this.totalDelayDays,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

enum ExtraCostCategory {
  scopeAddition('scope_addition', 'Scope Addition'),
  featureRequest('feature_request', 'Extra Feature'),
  infrastructure('infrastructure', 'Server / Domain'),
  thirdParty('third_party', 'Third-Party / License'),
  urgentDelivery('urgent_delivery', 'Rush / Priority'),
  other('other', 'Other');

  const ExtraCostCategory(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static ExtraCostCategory fromDb(String? value) {
    return ExtraCostCategory.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => ExtraCostCategory.scopeAddition,
    );
  }
}

class ProjectExtraCost {
  const ProjectExtraCost({
    required this.id,
    required this.projectId,
    this.projectTitle,
    required this.title,
    required this.category,
    required this.amount,
    required this.currency,
    required this.incurredDate,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String projectId;
  final String? projectTitle;
  final String title;
  final ExtraCostCategory category;
  final double amount;
  final String currency;
  final DateTime incurredDate;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class ProjectFinancials {
  const ProjectFinancials({
    required this.projectId,
    required this.agreedBudget,
    this.extraCostsTotal = 0.0,
    required this.currency,
    required this.totalReceived,
    required this.totalPlanned,
    required this.remainingFromClient,
    required this.totalAccruedTeamCost,
    required this.totalProjectedTeamCost,
    required this.totalPaidTeamCost,
    required this.totalOwedTeamCost,
    this.projectExpensesTotal = 0.0,
    required this.agencyInfraCost,
    required this.actualNetProfit,
    required this.projectedNetProfit,
  });

  final String projectId;
  final double agreedBudget;
  final double extraCostsTotal;
  final String currency;
  final double totalReceived;
  final double totalPlanned;
  final double remainingFromClient;
  final double totalAccruedTeamCost;
  final double totalProjectedTeamCost;
  final double totalPaidTeamCost;
  final double totalOwedTeamCost;
  final double projectExpensesTotal;
  final double agencyInfraCost;
  final double actualNetProfit;
  final double projectedNetProfit;

  /// Effective total project value (base agreed budget + auditable extra costs).
  double get totalBudget => agreedBudget + extraCostsTotal;

  /// Total cash paid out on this project (team payouts + project expenses + agency infra).
  double get totalMoneyOut =>
      totalPaidTeamCost + projectExpensesTotal + agencyInfraCost;

  double get collectedRatio => totalBudget <= 0
      ? 0.0
      : (totalReceived / totalBudget).clamp(0.0, 1.0);

  double get profitMarginPercent => totalReceived <= 0
      ? 0.0
      : (actualNetProfit / totalReceived) * 100.0;
}

class ProjectOverview {
  const ProjectOverview({
    required this.project,
    required this.financials,
    required this.totalSprints,
    required this.completedSprints,
    this.nextActiveSprintTitle,
    this.nextActiveSprintEndDate,
    this.nextActiveSprintStatus,
  });

  final Project project;
  final ProjectFinancials financials;
  final int totalSprints;
  final int completedSprints;
  final String? nextActiveSprintTitle;
  final DateTime? nextActiveSprintEndDate;
  final String? nextActiveSprintStatus;
}
