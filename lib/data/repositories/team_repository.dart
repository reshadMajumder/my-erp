import '../../core/utils/db_parsers.dart';
import '../../domain/models/team.dart';
import '../services/database_service.dart';

class TeamRepository {
  const TeamRepository(this._db);

  final DatabaseService _db;

  TeamMember _mapMember(Map<String, dynamic> r) {
    return TeamMember(
      id: parseDbString(r['id']),
      name: parseDbString(r['name']),
      primaryRole: MemberRole.fromDb(parseDbNullableString(r['primary_role'])),
      email: parseDbNullableString(r['email']),
      phone: parseDbNullableString(r['phone']),
      payoutDetails: parseDbNullableString(r['payout_details']),
      isActive: parseDbBool(r['is_active'], true),
      authUserId: parseDbNullableString(r['auth_user_id']),
      createdAt: parseDbDateTime(r['created_at']),
      updatedAt: parseDbDateTime(r['updated_at']),
    );
  }

  ProjectAssignment _mapAssignment(Map<String, dynamic> r) {
    return ProjectAssignment(
      id: parseDbString(r['id']),
      projectId: parseDbString(r['project_id']),
      projectTitle: parseDbNullableString(r['project_title']),
      teamMemberId: parseDbString(r['team_member_id']),
      teamMemberName: parseDbNullableString(r['team_member_name']),
      assignmentRole:
          AssignmentRole.fromDb(parseDbNullableString(r['assignment_role'])),
      compensationType: CompensationType.fromDb(
        parseDbNullableString(r['compensation_type']),
      ),
      fixedAmount: parseDbDouble(r['fixed_amount']),
      percentageRate: parseDbDouble(r['percentage_rate']),
      notes: parseDbNullableString(r['notes']),
      createdAt: parseDbDateTime(r['created_at']),
      updatedAt: parseDbDateTime(r['updated_at']),
    );
  }

  MemberPayout _mapPayout(Map<String, dynamic> r) {
    return MemberPayout(
      id: parseDbString(r['id']),
      assignmentId: parseDbString(r['assignment_id']),
      projectId: parseDbString(r['project_id']),
      projectTitle: parseDbNullableString(r['project_title']),
      teamMemberId: parseDbString(r['team_member_id']),
      teamMemberName: parseDbNullableString(r['team_member_name']),
      amount: parseDbDouble(r['amount']),
      currency: parseDbString(r['currency'], 'USD'),
      status: PayoutStatus.fromDb(parseDbNullableString(r['status'])),
      dueDate: parseDbNullableDate(r['due_date']),
      paidAt: parseDbNullableDateTime(r['paid_at']),
      paymentMethod: parseDbNullableString(r['payment_method']),
      referenceNo: parseDbNullableString(r['reference_no']),
      notes: parseDbNullableString(r['notes']),
      createdAt: parseDbDateTime(r['created_at']),
    );
  }

  // --- Team Members ---

  Future<List<TeamMember>> getMembers() async {
    final rows = await _db.query(
      'SELECT * FROM team_members ORDER BY is_active DESC, name ASC',
    );
    return rows.map(_mapMember).toList();
  }

  Future<TeamMember> createMember({
    required String name,
    required MemberRole primaryRole,
    String? email,
    String? phone,
    String? payoutDetails,
    bool isActive = true,
  }) async {
    final rows = await _db.query(
      '''
      INSERT INTO team_members (name, primary_role, email, phone, payout_details, is_active)
      VALUES (@name, @role, @email, @phone, @payout_details, @is_active)
      RETURNING *
      ''',
      params: {
        'name': name.trim(),
        'role': primaryRole.dbValue,
        'email': _nullIfBlank(email),
        'phone': _nullIfBlank(phone),
        'payout_details': _nullIfBlank(payoutDetails),
        'is_active': isActive,
      },
    );
    return _mapMember(rows.first);
  }

  Future<void> updateMember({
    required String id,
    required String name,
    required MemberRole primaryRole,
    String? email,
    String? phone,
    String? payoutDetails,
    bool isActive = true,
  }) async {
    await _db.execute(
      '''
      UPDATE team_members
      SET name = @name,
          primary_role = @role,
          email = @email,
          phone = @phone,
          payout_details = @payout_details,
          is_active = @is_active,
          updated_at = NOW()
      WHERE id = @id::uuid
      ''',
      params: {
        'id': id,
        'name': name.trim(),
        'role': primaryRole.dbValue,
        'email': _nullIfBlank(email),
        'phone': _nullIfBlank(phone),
        'payout_details': _nullIfBlank(payoutDetails),
        'is_active': isActive,
      },
    );
  }

  Future<void> deleteMember(String id) async {
    await _db.execute(
      'DELETE FROM team_members WHERE id = @id::uuid',
      params: {'id': id},
    );
  }

  // --- Project Assignments ---

  Future<List<ProjectAssignment>> getAllAssignments() async {
    final rows = await _db.query('''
      SELECT
        pa.*,
        p.title AS project_title,
        tm.name AS team_member_name
      FROM project_assignments pa
      JOIN projects p ON p.id = pa.project_id
      JOIN team_members tm ON tm.id = pa.team_member_id
      ORDER BY pa.created_at DESC
    ''');
    return rows.map(_mapAssignment).toList();
  }

  Future<List<ProjectAssignment>> getAssignmentsByProject(
    String projectId,
  ) async {
    final rows = await _db.query(
      '''
      SELECT
        pa.*,
        p.title AS project_title,
        tm.name AS team_member_name
      FROM project_assignments pa
      JOIN projects p ON p.id = pa.project_id
      JOIN team_members tm ON tm.id = pa.team_member_id
      WHERE pa.project_id = @project_id::uuid
      ORDER BY pa.created_at ASC
      ''',
      params: {'project_id': projectId},
    );
    return rows.map(_mapAssignment).toList();
  }

  Future<void> createAssignment({
    required String projectId,
    required String teamMemberId,
    required AssignmentRole assignmentRole,
    required CompensationType compensationType,
    double fixedAmount = 0,
    double percentageRate = 0,
    String? notes,
  }) async {
    await _db.execute(
      '''
      INSERT INTO project_assignments (
        project_id, team_member_id, assignment_role, compensation_type,
        fixed_amount, percentage_rate, notes
      )
      VALUES (
        @project_id::uuid, @member_id::uuid, @role, @comp_type,
        @fixed_amount, @pct_rate, @notes
      )
      ''',
      params: {
        'project_id': projectId,
        'member_id': teamMemberId,
        'role': assignmentRole.dbValue,
        'comp_type': compensationType.dbValue,
        'fixed_amount': fixedAmount,
        'pct_rate': percentageRate,
        'notes': _nullIfBlank(notes),
      },
    );
  }

  Future<void> deleteAssignment(String id) async {
    await _db.execute(
      'DELETE FROM project_assignments WHERE id = @id::uuid',
      params: {'id': id},
    );
  }

  // --- Member Payouts ---

  Future<List<MemberPayout>> getAllPayouts() async {
    final rows = await _db.query('''
      SELECT
        mp.*,
        p.title AS project_title,
        tm.name AS team_member_name
      FROM member_payouts mp
      JOIN projects p ON p.id = mp.project_id
      JOIN team_members tm ON tm.id = mp.team_member_id
      ORDER BY COALESCE(mp.paid_at, mp.due_date::timestamptz, mp.created_at) DESC
    ''');
    return rows.map(_mapPayout).toList();
  }

  Future<List<MemberPayout>> getPayoutsByProject(String projectId) async {
    final rows = await _db.query(
      '''
      SELECT
        mp.*,
        p.title AS project_title,
        tm.name AS team_member_name
      FROM member_payouts mp
      JOIN projects p ON p.id = mp.project_id
      JOIN team_members tm ON tm.id = mp.team_member_id
      WHERE mp.project_id = @project_id::uuid
      ORDER BY COALESCE(mp.paid_at, mp.due_date::timestamptz, mp.created_at) DESC
      ''',
      params: {'project_id': projectId},
    );
    return rows.map(_mapPayout).toList();
  }

  Future<void> createPayout({
    required String assignmentId,
    required String projectId,
    required String teamMemberId,
    required double amount,
    required String currency,
    required PayoutStatus status,
    DateTime? dueDate,
    DateTime? paidAt,
    String? paymentMethod,
    String? referenceNo,
    String? notes,
  }) async {
    await _db.execute(
      '''
      INSERT INTO member_payouts (
        assignment_id, project_id, team_member_id, amount, currency,
        status, due_date, paid_at, payment_method, reference_no, notes
      )
      VALUES (
        @assignment_id::uuid, @project_id::uuid, @member_id::uuid, @amount, @currency,
        @status, @due_date::date, @paid_at::timestamptz, @method, @ref_no, @notes
      )
      ''',
      params: {
        'assignment_id': assignmentId,
        'project_id': projectId,
        'member_id': teamMemberId,
        'amount': amount,
        'currency': currency.toUpperCase(),
        'status': status.dbValue,
        'due_date': dueDate != null ? formatSqlDate(dueDate) : null,
        'paid_at': status == PayoutStatus.paid
            ? (paidAt ?? DateTime.now()).toUtc().toIso8601String()
            : null,
        'method': _nullIfBlank(paymentMethod),
        'ref_no': _nullIfBlank(referenceNo),
        'notes': _nullIfBlank(notes),
      },
    );
  }

  Future<void> markPayoutPaid({
    required String id,
    DateTime? paidAt,
    String? paymentMethod,
  }) async {
    await _db.execute(
      '''
      UPDATE member_payouts
      SET status = 'paid',
          paid_at = @paid_at::timestamptz,
          payment_method = COALESCE(@method, payment_method)
      WHERE id = @id::uuid
      ''',
      params: {
        'id': id,
        'paid_at': (paidAt ?? DateTime.now()).toUtc().toIso8601String(),
        'method': _nullIfBlank(paymentMethod),
      },
    );
  }

  Future<void> deletePayout(String id) async {
    await _db.execute(
      'DELETE FROM member_payouts WHERE id = @id::uuid',
      params: {'id': id},
    );
  }

  String? _nullIfBlank(String? v) {
    if (v == null) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }
}
