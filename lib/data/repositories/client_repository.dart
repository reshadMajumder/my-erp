import '../../core/utils/db_parsers.dart';
import '../../domain/models/client.dart';
import '../services/database_service.dart';

class ClientRepository {
  const ClientRepository(this._db);

  final DatabaseService _db;

  Client _mapClient(Map<String, dynamic> r) {
    return Client(
      id: parseDbString(r['id']),
      name: parseDbString(r['name']),
      company: parseDbNullableString(r['company']),
      email: parseDbNullableString(r['email']),
      phone: parseDbNullableString(r['phone']),
      contactChannel: parseDbNullableString(r['contact_channel']),
      notes: parseDbNullableString(r['notes']),
      authUserId: parseDbNullableString(r['auth_user_id']),
      createdAt: parseDbDateTime(r['created_at']),
      updatedAt: parseDbDateTime(r['updated_at']),
    );
  }

  Future<List<Client>> getClients() async {
    final rows = await _db.query(
      'SELECT * FROM clients ORDER BY name ASC',
    );
    return rows.map(_mapClient).toList();
  }

  Future<List<ClientWithStats>> getClientsWithStats() async {
    final rows = await _db.query('''
      SELECT
        c.*,
        COALESCE(ps.project_count, 0)::int AS project_count,
        COALESCE(ps.active_project_count, 0)::int AS active_project_count,
        COALESCE(ps.total_billed, 0)::numeric AS total_billed,
        COALESCE(pay.total_collected, 0)::numeric AS total_collected
      FROM clients c
      LEFT JOIN (
        SELECT
          client_id,
          COUNT(*)::int AS project_count,
          COUNT(*) FILTER (WHERE status NOT IN ('completed', 'cancelled'))::int AS active_project_count,
          COALESCE(SUM(agreed_budget) FILTER (WHERE status != 'cancelled'), 0) AS total_billed
        FROM projects
        GROUP BY client_id
      ) ps ON ps.client_id = c.id
      LEFT JOIN (
        SELECT
          p.client_id,
          COALESCE(SUM(cp.amount) FILTER (WHERE cp.status = 'received'), 0) AS total_collected
        FROM projects p
        JOIN client_payments cp ON cp.project_id = p.id
        GROUP BY p.client_id
      ) pay ON pay.client_id = c.id
      ORDER BY c.created_at DESC
    ''');

    return rows.map((r) {
      return ClientWithStats(
        client: _mapClient(r),
        projectCount: parseDbInt(r['project_count']),
        activeProjectCount: parseDbInt(r['active_project_count']),
        totalBilled: parseDbDouble(r['total_billed']),
        totalCollected: parseDbDouble(r['total_collected']),
      );
    }).toList();
  }

  Future<Client> createClient({
    required String name,
    String? company,
    String? email,
    String? phone,
    String? contactChannel,
    String? notes,
  }) async {
    final rows = await _db.query(
      '''
      INSERT INTO clients (name, company, email, phone, contact_channel, notes)
      VALUES (@name, @company, @email, @phone, @contact_channel, @notes)
      RETURNING *
      ''',
      params: {
        'name': name.trim(),
        'company': _nullIfBlank(company),
        'email': _nullIfBlank(email),
        'phone': _nullIfBlank(phone),
        'contact_channel': _nullIfBlank(contactChannel),
        'notes': _nullIfBlank(notes),
      },
    );
    return _mapClient(rows.first);
  }

  Future<Client> updateClient({
    required String id,
    required String name,
    String? company,
    String? email,
    String? phone,
    String? contactChannel,
    String? notes,
  }) async {
    final rows = await _db.query(
      '''
      UPDATE clients
      SET name = @name,
          company = @company,
          email = @email,
          phone = @phone,
          contact_channel = @contact_channel,
          notes = @notes,
          updated_at = NOW()
      WHERE id = @id::uuid
      RETURNING *
      ''',
      params: {
        'id': id,
        'name': name.trim(),
        'company': _nullIfBlank(company),
        'email': _nullIfBlank(email),
        'phone': _nullIfBlank(phone),
        'contact_channel': _nullIfBlank(contactChannel),
        'notes': _nullIfBlank(notes),
      },
    );
    return _mapClient(rows.first);
  }

  Future<void> deleteClient(String id) async {
    await _db.execute(
      'DELETE FROM clients WHERE id = @id::uuid',
      params: {'id': id},
    );
  }

  String? _nullIfBlank(String? v) {
    if (v == null) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }
}
