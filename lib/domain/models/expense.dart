enum ExpenseScope {
  project('project', 'Project Cost'),
  businessTool('business_tool', 'Business Tool / Overhead'),
  ownerWithdrawal('owner_withdrawal', 'My Withdrawal / Draw'),
  salaryExpense('salary_expense', 'Job / Salary Expense'),
  personal('personal', 'Personal Expense');

  const ExpenseScope(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static ExpenseScope fromDb(String? value) {
    return ExpenseScope.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => ExpenseScope.businessTool,
    );
  }
}

enum ExpenseCategory {
  domainHosting('domain_hosting', 'Domain / Hosting'),
  softwareTool('software_tool', 'Software / Tool'),
  apiSubscription('api_subscription', 'API / Cloud'),
  clientPassthrough('client_passthrough', 'Client Pass-Through'),
  ownerWithdrawal('owner_withdrawal', 'Owner Withdrawal'),
  salaryDraw('salary_draw', 'Self Salary'),
  jobExpense('job_expense', 'Job / Commute Expense'),
  hardwareOffice('hardware_office', 'Hardware / Office'),
  marketing('marketing', 'Marketing'),
  other('other', 'Other');

  const ExpenseCategory(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static ExpenseCategory fromDb(String? value) {
    return ExpenseCategory.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => ExpenseCategory.softwareTool,
    );
  }
}

class ExpenseEntry {
  const ExpenseEntry({
    required this.id,
    this.projectId,
    this.projectTitle,
    required this.scope,
    required this.title,
    required this.category,
    required this.amount,
    required this.currency,
    required this.expenseDate,
    this.vendor,
    this.paymentMethod,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String? projectId;
  final String? projectTitle;
  final ExpenseScope scope;
  final String title;
  final ExpenseCategory category;
  final double amount;
  final String currency;
  final DateTime expenseDate;
  final String? vendor;
  final String? paymentMethod;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isProjectExpense => projectId != null;
  bool get isGlobalExpense => projectId == null;
  bool get isOwnerWithdrawal =>
      scope == ExpenseScope.ownerWithdrawal ||
      category == ExpenseCategory.ownerWithdrawal ||
      category == ExpenseCategory.salaryDraw;
}

enum IncomeSourceType {
  partTimeSalary('part_time_salary', 'Part-Time Salary'),
  bonus('bonus', 'Bonus / Incentive'),
  retainer('retainer', 'Monthly Retainer'),
  otherIncome('other_income', 'Other Income');

  const IncomeSourceType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static IncomeSourceType fromDb(String? value) {
    return IncomeSourceType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => IncomeSourceType.partTimeSalary,
    );
  }
}

enum IncomeStatus {
  received('received', 'Received'),
  expected('expected', 'Expected');

  const IncomeStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static IncomeStatus fromDb(String? value) {
    return value == 'expected' ? IncomeStatus.expected : IncomeStatus.received;
  }
}

class IncomeEntry {
  const IncomeEntry({
    required this.id,
    required this.sourceType,
    required this.title,
    this.employerOrSource,
    required this.amount,
    required this.currency,
    required this.status,
    required this.receivedDate,
    this.paymentMethod,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final IncomeSourceType sourceType;
  final String title;
  final String? employerOrSource;
  final double amount;
  final String currency;
  final IncomeStatus status;
  final DateTime receivedDate;
  final String? paymentMethod;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isReceived => status == IncomeStatus.received;
}
