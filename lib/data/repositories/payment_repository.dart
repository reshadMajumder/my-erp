import '../../core/utils/db_parsers.dart';
import '../../domain/models/payment.dart';
import '../services/database_service.dart';

class PaymentRepository {
  const PaymentRepository(this._db);

  final DatabaseService _db;

  ClientPayment _mapPayment(Map<String, dynamic> r) {
    return ClientPayment(
      id: parseDbString(r['id']),
      projectId: parseDbString(r['project_id']),
      projectTitle: parseDbNullableString(r['project_title']),
      clientName: parseDbNullableString(r['client_name']),
      sprintId: parseDbNullableString(r['sprint_id']),
      sprintTitle: parseDbNullableString(r['sprint_title']),
      label: parseDbString(r['label']),
      amount: parseDbDouble(r['amount']),
      currency: parseDbString(r['currency'], 'USD'),
      status: PaymentStatus.fromDb(parseDbNullableString(r['status'])),
      dueDate: parseDbNullableDate(r['due_date']),
      paidAt: parseDbNullableDateTime(r['paid_at']),
      paymentMethod: parseDbNullableString(r['payment_method']),
      referenceNo: parseDbNullableString(r['reference_no']),
      notes: parseDbNullableString(r['notes']),
      createdAt: parseDbDateTime(r['created_at']),
    );
  }

  Future<List<ClientPayment>> getAllPayments() async {
    final rows = await _db.query('''
      SELECT
        cp.*,
        p.title AS project_title,
        c.name AS client_name,
        s.title AS sprint_title
      FROM client_payments cp
      JOIN projects p ON p.id = cp.project_id
      JOIN clients c ON c.id = p.client_id
      LEFT JOIN sprints s ON s.id = cp.sprint_id
      ORDER BY COALESCE(cp.paid_at, cp.due_date::timestamptz, cp.created_at) DESC
    ''');
    return rows.map(_mapPayment).toList();
  }

  Future<List<ClientPayment>> getPaymentsByProject(String projectId) async {
    final rows = await _db.query(
      '''
      SELECT
        cp.*,
        p.title AS project_title,
        c.name AS client_name,
        s.title AS sprint_title
      FROM client_payments cp
      JOIN projects p ON p.id = cp.project_id
      JOIN clients c ON c.id = p.client_id
      LEFT JOIN sprints s ON s.id = cp.sprint_id
      WHERE cp.project_id = @project_id::uuid
      ORDER BY COALESCE(cp.paid_at, cp.due_date::timestamptz, cp.created_at) DESC
      ''',
      params: {'project_id': projectId},
    );
    return rows.map(_mapPayment).toList();
  }

  Future<void> createPayment({
    required String projectId,
    String? sprintId,
    required String label,
    required double amount,
    required String currency,
    required PaymentStatus status,
    DateTime? dueDate,
    DateTime? paidAt,
    String? paymentMethod,
    String? referenceNo,
    String? notes,
  }) async {
    await _db.execute(
      '''
      INSERT INTO client_payments (
        project_id, sprint_id, label, amount, currency, status,
        due_date, paid_at, payment_method, reference_no, notes
      )
      VALUES (
        @project_id::uuid, @sprint_id::uuid, @label, @amount, @currency, @status,
        @due_date::date, @paid_at::timestamptz, @method, @ref_no, @notes
      )
      ''',
      params: {
        'project_id': projectId,
        'sprint_id': sprintId?.isEmpty == true ? null : sprintId,
        'label': label.trim(),
        'amount': amount,
        'currency': currency.toUpperCase(),
        'status': status.dbValue,
        'due_date': dueDate != null ? formatSqlDate(dueDate) : null,
        'paid_at': status == PaymentStatus.received
            ? (paidAt ?? DateTime.now()).toUtc().toIso8601String()
            : null,
        'method': _nullIfBlank(paymentMethod),
        'ref_no': _nullIfBlank(referenceNo),
        'notes': _nullIfBlank(notes),
      },
    );
  }

  Future<void> markPaymentReceived({
    required String id,
    DateTime? paidAt,
    String? paymentMethod,
    String? referenceNo,
  }) async {
    await _db.execute(
      '''
      UPDATE client_payments
      SET status = 'received',
          paid_at = @paid_at::timestamptz,
          payment_method = COALESCE(@method, payment_method),
          reference_no = COALESCE(@ref_no, reference_no)
      WHERE id = @id::uuid
      ''',
      params: {
        'id': id,
        'paid_at': (paidAt ?? DateTime.now()).toUtc().toIso8601String(),
        'method': _nullIfBlank(paymentMethod),
        'ref_no': _nullIfBlank(referenceNo),
      },
    );
  }

  Future<void> deletePayment(String id) async {
    await _db.execute(
      'DELETE FROM client_payments WHERE id = @id::uuid',
      params: {'id': id},
    );
  }

  String? _nullIfBlank(String? v) {
    if (v == null) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }
}
