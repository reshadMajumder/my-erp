enum MemberRole {
  developer('developer', 'Developer'),
  commissionPartner('commission_partner', 'Commission Partner'),
  designer('designer', 'Designer'),
  qa('qa', 'QA Engineer'),
  contractor('contractor', 'Contractor');

  const MemberRole(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static MemberRole fromDb(String? value) {
    return MemberRole.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => MemberRole.developer,
    );
  }
}

enum AssignmentRole {
  developer('developer', 'Developer'),
  leadReferrer('lead_referrer', 'Lead / Referrer'),
  collaborator('collaborator', 'Collaborator'),
  contractor('contractor', 'Contractor');

  const AssignmentRole(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static AssignmentRole fromDb(String? value) {
    return AssignmentRole.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => AssignmentRole.developer,
    );
  }
}

enum CompensationType {
  fixed('fixed', 'Fixed Amount'),
  percentOfBudget('percent_of_budget', '% of Budget'),
  percentOfCollected('percent_of_collected', '% of Collected'),
  percentOfProfit('percent_of_profit', '% of Net Profit');

  const CompensationType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static CompensationType fromDb(String? value) {
    return CompensationType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => CompensationType.fixed,
    );
  }
}

enum PayoutStatus {
  scheduled('scheduled', 'Scheduled'),
  paid('paid', 'Paid');

  const PayoutStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static PayoutStatus fromDb(String? value) {
    return PayoutStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => PayoutStatus.paid,
    );
  }
}

class TeamMember {
  const TeamMember({
    required this.id,
    required this.name,
    required this.primaryRole,
    this.email,
    this.phone,
    this.payoutDetails,
    this.isActive = true,
    this.authUserId,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final MemberRole primaryRole;
  final String? email;
  final String? phone;
  final String? payoutDetails;
  final bool isActive;
  final String? authUserId;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class ProjectAssignment {
  const ProjectAssignment({
    required this.id,
    required this.projectId,
    this.projectTitle,
    required this.teamMemberId,
    this.teamMemberName,
    required this.assignmentRole,
    required this.compensationType,
    this.fixedAmount = 0,
    this.percentageRate = 0,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String projectId;
  final String? projectTitle;
  final String teamMemberId;
  final String? teamMemberName;
  final AssignmentRole assignmentRole;
  final CompensationType compensationType;
  final double fixedAmount;
  final double percentageRate;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class AssignmentFinancials {
  const AssignmentFinancials({
    required this.assignment,
    required this.currency,
    required this.accruedAmount,
    required this.projectedAmount,
    required this.paidAmount,
    required this.remainingPayable,
  });

  final ProjectAssignment assignment;
  final String currency;
  final double accruedAmount;
  final double projectedAmount;
  final double paidAmount;
  final double remainingPayable;
}

class MemberPayout {
  const MemberPayout({
    required this.id,
    required this.assignmentId,
    required this.projectId,
    this.projectTitle,
    required this.teamMemberId,
    this.teamMemberName,
    required this.amount,
    required this.currency,
    required this.status,
    this.dueDate,
    this.paidAt,
    this.paymentMethod,
    this.referenceNo,
    this.notes,
    required this.createdAt,
  });

  final String id;
  final String assignmentId;
  final String projectId;
  final String? projectTitle;
  final String teamMemberId;
  final String? teamMemberName;
  final double amount;
  final String currency;
  final PayoutStatus status;
  final DateTime? dueDate;
  final DateTime? paidAt;
  final String? paymentMethod;
  final String? referenceNo;
  final String? notes;
  final DateTime createdAt;

  bool get isPaid => status == PayoutStatus.paid;
}

class TeamMemberSummary {
  const TeamMemberSummary({
    required this.member,
    required this.assignmentCount,
    required this.totalEarned,
    required this.totalPaid,
    required this.totalOwed,
  });

  final TeamMember member;
  final int assignmentCount;
  final double totalEarned;
  final double totalPaid;
  final double totalOwed;
}
