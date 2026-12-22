import '../../core/utils/db_parsers.dart';
import '../../domain/models/project.dart';
import '../../domain/models/sprint.dart';
import '../services/database_service.dart';

class ProjectRepository {
  const ProjectRepository(this._db);

  final DatabaseService _db;

  Project _mapProject(Map<String, dynamic> r) {
    return Project(
      id: parseDbString(r['id']),
      clientId: parseDbString(r['client_id']),
      clientName: parseDbNullableString(r['client_name']),
      title: parseDbString(r['title']),
      projectType: ProjectType.fromDb(parseDbNullableString(r['project_type'])),
      requirements: parseDbNullableString(r['requirements']),
      status: ProjectStatus.fromDb(parseDbNullableString(r['status'])),
      agreedBudget: parseDbDouble(r['agreed_budget']),
      currency: parseDbString(r['currency'], 'USD'),
      startDate: parseDbDate(r['start_date']),
      originalEndDate: parseDbDate(r['original_end_date']),
      currentEndDate: parseDbDate(r['current_end_date']),
      totalDelayDays: parseDbInt(r['total_delay_days']),
      createdAt: parseDbDateTime(r['created_at']),
      updatedAt: parseDbDateTime(r['updated_at']),
    );
  }

  Future<List<Project>> getAllProjects() async {
    final rows = await _db.query('''
      SELECT p.*, c.name AS client_name
      FROM projects p
      JOIN clients c ON c.id = p.client_id
      ORDER BY
        CASE WHEN p.status IN ('completed', 'cancelled') THEN 1 ELSE 0 END ASC,
        p.current_end_date ASC
    ''');
    return rows.map(_mapProject).toList();
  }

  Future<Project?> getProject(String id) async {
    final rows = await _db.query(
      '''
      SELECT p.*, c.name AS client_name
      FROM projects p
      JOIN clients c ON c.id = p.client_id
      WHERE p.id = @id::uuid
      ''',
      params: {'id': id},
    );
    if (rows.isEmpty) return null;
    return _mapProject(rows.first);
  }

  Future<Project> createProject({
    required String clientId,
    required String title,
    required ProjectType projectType,
    String? requirements,
    required ProjectStatus status,
    required double agreedBudget,
    required String currency,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final startSql = formatSqlDate(startDate);
    final endSql = formatSqlDate(endDate);
    final rows = await _db.query(
      '''
      WITH inserted AS (
        INSERT INTO projects (
          client_id, title, project_type, requirements, status,
          agreed_budget, currency, start_date, original_end_date, current_end_date, total_delay_days
        )
        VALUES (
          @client_id::uuid, @title, @project_type, @requirements, @status,
          @agreed_budget, @currency, @start_date::date, @end_date::date, @end_date::date, 0
        )
        RETURNING *
      )
      SELECT i.*, c.name AS client_name
      FROM inserted i
      JOIN clients c ON c.id = i.client_id
      ''',
      params: {
        'client_id': clientId,
        'title': title.trim(),
        'project_type': projectType.dbValue,
        'requirements':
            requirements?.trim().isEmpty == true ? null : requirements?.trim(),
        'status': status.dbValue,
        'agreed_budget': agreedBudget,
        'currency': currency.toUpperCase(),
        'start_date': startSql,
        'end_date': endSql,
      },
    );
    return _mapProject(rows.first);
  }

  Future<Project> updateProject({
    required String id,
    required String clientId,
    required String title,
    required ProjectType projectType,
    String? requirements,
    required ProjectStatus status,
    required double agreedBudget,
    required String currency,
    required DateTime startDate,
    required DateTime currentEndDate,
  }) async {
    final rows = await _db.query(
      '''
      WITH updated AS (
        UPDATE projects
        SET client_id = @client_id::uuid,
            title = @title,
            project_type = @project_type,
            requirements = @requirements,
            status = @status,
            agreed_budget = @agreed_budget,
            currency = @currency,
            start_date = @start_date::date,
            current_end_date = @current_end_date::date,
            updated_at = NOW()
        WHERE id = @id::uuid
        RETURNING *
      )
      SELECT u.*, c.name AS client_name
      FROM updated u
      JOIN clients c ON c.id = u.client_id
      ''',
      params: {
        'id': id,
        'client_id': clientId,
        'title': title.trim(),
        'project_type': projectType.dbValue,
        'requirements':
            requirements?.trim().isEmpty == true ? null : requirements?.trim(),
        'status': status.dbValue,
        'agreed_budget': agreedBudget,
        'currency': currency.toUpperCase(),
        'start_date': formatSqlDate(startDate),
        'current_end_date': formatSqlDate(currentEndDate),
      },
    );
    return _mapProject(rows.first);
  }

  Future<void> deleteProject(String id) async {
    await _db.execute(
      'DELETE FROM projects WHERE id = @id::uuid',
      params: {'id': id},
    );
  }

  Future<List<DelayLog>> getDelayLogs(String projectId) async {
    final rows = await _db.query(
      '''
      SELECT dl.*, s.title AS sprint_title
      FROM delay_logs dl
      LEFT JOIN sprints s ON s.id = dl.sprint_id
      WHERE dl.project_id = @project_id::uuid
      ORDER BY dl.created_at DESC
      ''',
      params: {'project_id': projectId},
    );
    return rows.map((r) {
      return DelayLog(
        id: parseDbString(r['id']),
        projectId: parseDbString(r['project_id']),
        sprintId: parseDbNullableString(r['sprint_id']),
        sprintTitle: parseDbNullableString(r['sprint_title']),
        extraDays: parseDbInt(r['extra_days']),
        reason: parseDbString(r['reason']),
        causedBy: DelayCause.fromDb(parseDbNullableString(r['caused_by'])),
        cascadedToFuture: parseDbBool(r['cascaded_to_future']),
        createdAt: parseDbDateTime(r['created_at']),
      );
    }).toList();
  }

  ProjectExtraCost _mapExtraCost(Map<String, dynamic> r) {
    return ProjectExtraCost(
      id: parseDbString(r['id']),
      projectId: parseDbString(r['project_id']),
      projectTitle: parseDbNullableString(r['project_title']),
      title: parseDbString(r['title']),
      category: ExtraCostCategory.fromDb(parseDbNullableString(r['category'])),
      amount: parseDbDouble(r['amount']),
      currency: parseDbString(r['currency'], 'USD'),
      incurredDate: parseDbDate(r['incurred_date']),
      notes: parseDbNullableString(r['notes']),
      createdAt: parseDbDateTime(r['created_at']),
      updatedAt: parseDbDateTime(r['updated_at']),
    );
  }

  Future<List<ProjectExtraCost>> getAllExtraCosts() async {
    final rows = await _db.query('''
      SELECT ec.*, p.title AS project_title
      FROM project_extra_costs ec
      JOIN projects p ON p.id = ec.project_id
      ORDER BY ec.incurred_date DESC, ec.created_at DESC
    ''');
    return rows.map(_mapExtraCost).toList();
  }

  Future<List<ProjectExtraCost>> getExtraCostsByProject(String projectId) async {
    final rows = await _db.query(
      '''
      SELECT ec.*, p.title AS project_title
      FROM project_extra_costs ec
      JOIN projects p ON p.id = ec.project_id
      WHERE ec.project_id = @project_id::uuid
      ORDER BY ec.incurred_date DESC, ec.created_at DESC
      ''',
      params: {'project_id': projectId},
    );
    return rows.map(_mapExtraCost).toList();
  }

  Future<ProjectExtraCost> createExtraCost({
    required String projectId,
    required String title,
    ExtraCostCategory category = ExtraCostCategory.scopeAddition,
    required double amount,
    required String currency,
    DateTime? incurredDate,
    String? notes,
  }) async {
    final dateSql = formatSqlDate(incurredDate ?? DateTime.now());
    final rows = await _db.query(
      '''
      WITH inserted AS (
        INSERT INTO project_extra_costs (
          project_id, title, category, amount, currency, incurred_date, notes
        )
        VALUES (
          @project_id::uuid, @title, @category, @amount, @currency, @incurred_date::date, @notes
        )
        RETURNING *
      )
      SELECT i.*, p.title AS project_title
      FROM inserted i
      JOIN projects p ON p.id = i.project_id
      ''',
      params: {
        'project_id': projectId,
        'title': title.trim(),
        'category': category.dbValue,
        'amount': amount,
        'currency': currency.toUpperCase(),
        'incurred_date': dateSql,
        'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
      },
    );
    return _mapExtraCost(rows.first);
  }

  Future<ProjectExtraCost> updateExtraCost({
    required String id,
    required String title,
    required ExtraCostCategory category,
    required double amount,
    required DateTime incurredDate,
    String? notes,
  }) async {
    final rows = await _db.query(
      '''
      WITH updated AS (
        UPDATE project_extra_costs
        SET title = @title,
            category = @category,
            amount = @amount,
            incurred_date = @incurred_date::date,
            notes = @notes,
            updated_at = NOW()
        WHERE id = @id::uuid
        RETURNING *
      )
      SELECT u.*, p.title AS project_title
      FROM updated u
      JOIN projects p ON p.id = u.project_id
      ''',
      params: {
        'id': id,
        'title': title.trim(),
        'category': category.dbValue,
        'amount': amount,
        'incurred_date': formatSqlDate(incurredDate),
        'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
      },
    );
    return _mapExtraCost(rows.first);
  }

  Future<void> deleteExtraCost(String id) async {
    await _db.execute(
      'DELETE FROM project_extra_costs WHERE id = @id::uuid',
      params: {'id': id},
    );
  }
}
