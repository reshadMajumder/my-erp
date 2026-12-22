enum PaymentStatus {
  planned('planned', 'Planned'),
  received('received', 'Received'),
  cancelled('cancelled', 'Cancelled');

  const PaymentStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static PaymentStatus fromDb(String? value) {
    return PaymentStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => PaymentStatus.received,
    );
  }
}

class ClientPayment {
  const ClientPayment({
    required this.id,
    required this.projectId,
    this.projectTitle,
    this.clientName,
    this.sprintId,
    this.sprintTitle,
    required this.label,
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
  final String projectId;
  final String? projectTitle;
  final String? clientName;
  final String? sprintId;
  final String? sprintTitle;
  final String label;
  final double amount;
  final String currency;
  final PaymentStatus status;
  final DateTime? dueDate;
  final DateTime? paidAt;
  final String? paymentMethod;
  final String? referenceNo;
  final String? notes;
  final DateTime createdAt;

  bool get isReceived => status == PaymentStatus.received;
  bool get isPlanned => status == PaymentStatus.planned;
}
