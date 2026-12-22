import '../../core/utils/db_parsers.dart';

enum InfraAssetType {
  domain('domain', 'Domain'),
  hosting('hosting', 'Hosting'),
  vps('vps', 'VPS / Server'),
  database('database', 'Database'),
  ssl('ssl', 'SSL Cert'),
  email('email', 'Email'),
  apiService('api_service', 'API / SaaS'),
  other('other', 'Other');

  const InfraAssetType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static InfraAssetType fromDb(String? value) {
    return InfraAssetType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => InfraAssetType.domain,
    );
  }
}

enum BillingCycle {
  monthly('monthly', 'Monthly'),
  quarterly('quarterly', 'Quarterly'),
  yearly('yearly', 'Yearly'),
  oneTime('one_time', 'One-Time');

  const BillingCycle(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static BillingCycle fromDb(String? value) {
    return BillingCycle.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => BillingCycle.yearly,
    );
  }
}

enum PaidBy {
  client('client', 'Client Paid'),
  agency('agency', 'Agency Paid'),
  clientReimbursed('client_reimbursed', 'Client Reimbursed');

  const PaidBy(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static PaidBy fromDb(String? value) {
    return PaidBy.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => PaidBy.client,
    );
  }
}

enum InfraStatus {
  active('active', 'Active'),
  cancelled('cancelled', 'Cancelled');

  const InfraStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static InfraStatus fromDb(String? value) {
    return InfraStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => InfraStatus.active,
    );
  }
}

class InfraAsset {
  const InfraAsset({
    required this.id,
    this.projectId,
    this.projectTitle,
    this.clientId,
    this.clientName,
    required this.assetType,
    required this.name,
    required this.provider,
    required this.renewalDate,
    required this.billingCycle,
    required this.cost,
    required this.currency,
    required this.paidBy,
    this.autoRenew = false,
    this.reminderDaysBefore = 30,
    this.status = InfraStatus.active,
    this.accountHint,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String? projectId;
  final String? projectTitle;
  final String? clientId;
  final String? clientName;
  final InfraAssetType assetType;
  final String name;
  final String provider;
  final DateTime renewalDate;
  final BillingCycle billingCycle;
  final double cost;
  final String currency;
  final PaidBy paidBy;
  final bool autoRenew;
  final int reminderDaysBefore;
  final InfraStatus status;
  final String? accountHint;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isAgencyExpense => paidBy == PaidBy.agency;

  int daysUntilRenewal({DateTime? from}) {
    final today = dateOnly(from ?? DateTime.now());
    return daysBetweenDateOnly(today, renewalDate);
  }
}
