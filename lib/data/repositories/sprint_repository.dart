import '../../core/utils/db_parsers.dart';
import '../../domain/models/sprint.dart';
import '../../domain/use_cases/sprint_delay_use_case.dart';
import '../../domain/use_cases/sprint_rebalance_use_case.dart';
import '../services/database_service.dart';

class SprintRepository {
  const SprintRepository(this._db);

  final DatabaseService _db;

  Sprint _mapSprint(Map<String, dynamic> r) {
    return Sprint(
      id: parseDbString(r['id']),
      projectId: parseDbString(r['project_id']),
      projectTitle: parseDbNullableString(r['project_title']),
      sprintNumber: parseDbInt(r['sprint_number']),
      title: parseDbString(r['title']),
      summary: parseDbNullableString(r['summary']),
      status: SprintStatus.fromDb(parseDbNullableString(r['status'])),
      startDate: parseDbDate(r['start_date']),
      originalEndDate: parseDbDate(r['original_end_date']),
      currentEndDate: parseDbDate(r['current_end_date']),
      totalDelayDays: parseDbInt(r['total_delay_days']),
      completedAt: parseDbNullableDateTime(r['completed_at']),
      createdAt: parseDbDateTime(r['created_at']),
      updatedAt: parseDbDateTime(r['updated_at']),
      totalGoals: parseDbInt(r['total_goals']),
      completedGoals: parseDbInt(r['completed_goals']),
    );
  }

  Future<List<Sprint>> getAllSprints() async {
    final rows = await _db.query('''
      SELECT
        s.*,
        p.title AS project_title,
        COALESCE(g.total_goals, 0)::int AS total_goals,
        COALESCE(g.completed_goals, 0)::int AS completed_goals
      FROM sprints s
      JOIN projects p ON p.id = s.project_id
      LEFT JOIN (
        SELECT
          sprint_id,
          COUNT(*)::int AS total_goals,
          COUNT(*) FILTER (WHERE is_completed = TRUE)::int AS completed_goals
        FROM sprint_goals
        GROUP BY sprint_id
      ) g ON g.sprint_id = s.id
      ORDER BY s.current_end_date ASC, s.sprint_number ASC
    ''');
    return rows.map(_mapSprint).toList();
  }

  Future<List<Sprint>> getSprintsByProject(String projectId) async {
    final rows = await _db.query(
      '''
      SELECT
        s.*,
        p.title AS project_title,
        COALESCE(g.total_goals, 0)::int AS total_goals,
        COALESCE(g.completed_goals, 0)::int AS completed_goals
      FROM sprints s
      JOIN projects p ON p.id = s.project_id
      LEFT JOIN (
        SELECT
          sprint_id,
          COUNT(*)::int AS total_goals,
          COUNT(*) FILTER (WHERE is_completed = TRUE)::int AS completed_goals
        FROM sprint_goals
        GROUP BY sprint_id
      ) g ON g.sprint_id = s.id
      WHERE s.project_id = @project_id::uuid
      ORDER BY s.sprint_number ASC
      ''',
      params: {'project_id': projectId},
    );
    return rows.map(_mapSprint).toList();
  }

  Future<Sprint> createSprint({
    required String projectId,
    required int sprintNumber,
    required String title,
    String? summary,
    required SprintStatus status,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final rows = await _db.query(
      '''
      INSERT INTO sprints (
        project_id, sprint_number, title, summary, status,
        start_date, original_end_date, current_end_date, total_delay_days, completed_at
      )
      VALUES (
        @project_id::uuid, @sprint_number, @title, @summary, @status,
        @start_date::date, @end_date::date, @end_date::date, 0,
        CASE WHEN @status = 'completed' THEN NOW() ELSE NULL END
      )
      RETURNING *, 0 AS total_goals, 0 AS completed_goals
      ''',
      params: {
        'project_id': projectId,
        'sprint_number': sprintNumber,
        'title': title.trim(),
        'summary': summary?.trim().isEmpty == true ? null : summary?.trim(),
        'status': status.dbValue,
        'start_date': formatSqlDate(startDate),
        'end_date': formatSqlDate(endDate),
      },
    );
    return _mapSprint(rows.first);
  }

  Future<void> updateSprint({
    required String id,
    required int sprintNumber,
    required String title,
    String? summary,
    required SprintStatus status,
    required DateTime startDate,
    required DateTime currentEndDate,
  }) async {
    await _db.execute(
      '''
      UPDATE sprints
      SET sprint_number = @sprint_number,
          title = @title,
          summary = @summary,
          status = @status,
          start_date = @start_date::date,
          current_end_date = @current_end_date::date,
          completed_at = CASE
            WHEN @status = 'completed' AND completed_at IS NULL THEN NOW()
            WHEN @status != 'completed' THEN NULL
            ELSE completed_at
          END,
          updated_at = NOW()
      WHERE id = @id::uuid
      ''',
      params: {
        'id': id,
        'sprint_number': sprintNumber,
        'title': title.trim(),
        'summary': summary?.trim().isEmpty == true ? null : summary?.trim(),
        'status': status.dbValue,
        'start_date': formatSqlDate(startDate),
        'current_end_date': formatSqlDate(currentEndDate),
      },
    );
  }

  Future<void> updateSprintStatus(String id, SprintStatus status) async {
    await _db.execute(
      '''
      UPDATE sprints
      SET status = @status,
          completed_at = CASE
            WHEN @status = 'completed' THEN NOW()
            ELSE NULL
          END,
          updated_at = NOW()
      WHERE id = @id::uuid
      ''',
      params: {'id': id, 'status': status.dbValue},
    );
  }

  Future<void> deleteSprint(String id) async {
    await _db.execute(
      'DELETE FROM sprints WHERE id = @id::uuid',
      params: {'id': id},
    );
  }

  /// Atomically logs a delay, shifts target + optional future sprints, and updates project deadline.
  Future<void> applySprintDelay({
    required SprintDelayPlan plan,
    required String reason,
    required DelayCause causedBy,
  }) async {
    await _db.runTx((tx) async {
      await tx.execute(
        '''
        INSERT INTO delay_logs (project_id, sprint_id, extra_days, reason, caused_by, cascaded_to_future)
        VALUES (@project_id::uuid, @sprint_id::uuid, @extra_days, @reason, @caused_by, @cascaded)
        ''',
        params: {
          'project_id': plan.projectId,
          'sprint_id': plan.targetSprint.id,
          'extra_days': plan.extraDays,
          'reason': reason.trim(),
          'caused_by': causedBy.dbValue,
          'cascaded': plan.cascadeToFuture,
        },
      );

      for (final shift in plan.shifts) {
        await tx.execute(
          '''
          UPDATE sprints
          SET start_date = @start_date::date,
              current_end_date = @end_date::date,
              total_delay_days = @delay_days,
              status = @status,
              updated_at = NOW()
          WHERE id = @id::uuid
          ''',
          params: {
            'id': shift.sprint.id,
            'start_date': formatSqlDate(shift.newStartDate),
            'end_date': formatSqlDate(shift.newEndDate),
            'delay_days': shift.newTotalDelayDays,
            'status': shift.newStatus.dbValue,
          },
        );
      }

      await tx.execute(
        '''
        UPDATE projects
        SET current_end_date = @end_date::date,
            total_delay_days = @delay_days,
            updated_at = NOW()
        WHERE id = @id::uuid
        ''',
        params: {
          'id': plan.projectId,
          'end_date': formatSqlDate(plan.newProjectEndDate),
          'delay_days': plan.newProjectTotalDelayDays,
        },
      );
    });
  }

  /// Atomically applies a smart rebalance plan (borrow-from-next OR cascade).
  Future<void> applyRebalancePlan({
    required SprintRebalanceResult plan,
    required String reason,
    required DelayCause causedBy,
  }) async {
    await _db.runTx((tx) async {
      await tx.execute(
        '''
        INSERT INTO delay_logs (project_id, sprint_id, extra_days, reason, caused_by, cascaded_to_future)
        VALUES (@project_id::uuid, @sprint_id::uuid, @extra_days, @reason, @caused_by, @cascaded)
        ''',
        params: {
          'project_id': plan.projectId,
          'sprint_id': plan.targetSprint.id,
          'extra_days': plan.extraDays,
          'reason': reason.trim(),
          'caused_by': causedBy.dbValue,
          'cascaded': plan.projectEndDateChanged,
        },
      );

      for (final shift in plan.shifts) {
        await tx.execute(
          '''
          UPDATE sprints
          SET start_date = @start_date::date,
              current_end_date = @end_date::date,
              total_delay_days = @delay_days,
              status = @status,
              updated_at = NOW()
          WHERE id = @id::uuid
          ''',
          params: {
            'id': shift.sprint.id,
            'start_date': formatSqlDate(shift.newStartDate),
            'end_date': formatSqlDate(shift.newEndDate),
            'delay_days': shift.newTotalDelayDays,
            'status': shift.newStatus.dbValue,
          },
        );
      }

      await tx.execute(
        '''
        UPDATE projects
        SET current_end_date = @end_date::date,
            total_delay_days = @delay_days,
            updated_at = NOW()
        WHERE id = @id::uuid
        ''',
        params: {
          'id': plan.projectId,
          'end_date': formatSqlDate(plan.newProjectEndDate),
          'delay_days': plan.newProjectTotalDelayDays,
        },
      );
    });
  }

  // --- Sprint Goals ---

  Future<List<SprintGoal>> getGoalsByProject(String projectId) async {
    final rows = await _db.query(
      '''
      SELECT g.*, tm.name AS assigned_member_name
      FROM sprint_goals g
      JOIN sprints s ON s.id = g.sprint_id
      LEFT JOIN team_members tm ON tm.id = g.assigned_member_id
      WHERE s.project_id = @project_id::uuid
      ORDER BY g.sort_order ASC, g.created_at ASC
      ''',
      params: {'project_id': projectId},
    );
    return rows.map((r) {
      return SprintGoal(
        id: parseDbString(r['id']),
        sprintId: parseDbString(r['sprint_id']),
        title: parseDbString(r['title']),
        description: parseDbNullableString(r['description']),
        assignedMemberId: parseDbNullableString(r['assigned_member_id']),
        assignedMemberName: parseDbNullableString(r['assigned_member_name']),
        isCompleted: parseDbBool(r['is_completed']),
        completedAt: parseDbNullableDateTime(r['completed_at']),
        sortOrder: parseDbInt(r['sort_order']),
        createdAt: parseDbDateTime(r['created_at']),
      );
    }).toList();
  }

  Future<void> createGoal({
    required String sprintId,
    required String title,
    String? description,
    String? assignedMemberId,
    int sortOrder = 0,
  }) async {
    await _db.execute(
      '''
      INSERT INTO sprint_goals (sprint_id, title, description, assigned_member_id, sort_order)
      VALUES (@sprint_id::uuid, @title, @description, @member_id::uuid, @sort_order)
      ''',
      params: {
        'sprint_id': sprintId,
        'title': title.trim(),
        'description':
            description?.trim().isEmpty == true ? null : description?.trim(),
        'member_id':
            assignedMemberId?.isEmpty == true ? null : assignedMemberId,
        'sort_order': sortOrder,
      },
    );
  }

  Future<void> toggleGoal(String goalId, bool isCompleted) async {
    await _db.execute(
      '''
      UPDATE sprint_goals
      SET is_completed = @completed,
          completed_at = CASE WHEN @completed THEN NOW() ELSE NULL END
      WHERE id = @id::uuid
      ''',
      params: {'id': goalId, 'completed': isCompleted},
    );
  }

  Future<void> deleteGoal(String goalId) async {
    await _db.execute(
      'DELETE FROM sprint_goals WHERE id = @id::uuid',
      params: {'id': goalId},
    );
  }

  // --- Client Sprint Updates ---

  Future<List<SprintUpdate>> getUpdatesByProject(String projectId) async {
    final rows = await _db.query(
      '''
      SELECT u.*
      FROM sprint_updates u
      JOIN sprints s ON s.id = u.sprint_id
      WHERE s.project_id = @project_id::uuid
      ORDER BY u.created_at DESC
      ''',
      params: {'project_id': projectId},
    );
    return rows.map((r) {
      return SprintUpdate(
        id: parseDbString(r['id']),
        sprintId: parseDbString(r['sprint_id']),
        updateTitle: parseDbString(r['update_title']),
        highlights: parseDbString(r['highlights']),
        demoUrl: parseDbNullableString(r['demo_url']),
        sharedWithClient: parseDbBool(r['shared_with_client']),
        sharedAt: parseDbNullableDateTime(r['shared_at']),
        createdAt: parseDbDateTime(r['created_at']),
      );
    }).toList();
  }

  Future<void> createUpdate({
    required String sprintId,
    required String updateTitle,
    required String highlights,
    String? demoUrl,
    bool sharedWithClient = false,
  }) async {
    await _db.execute(
      '''
      INSERT INTO sprint_updates (sprint_id, update_title, highlights, demo_url, shared_with_client, shared_at)
      VALUES (
        @sprint_id::uuid, @title, @highlights, @demo_url, @shared,
        CASE WHEN @shared THEN NOW() ELSE NULL END
      )
      ''',
      params: {
        'sprint_id': sprintId,
        'title': updateTitle.trim(),
        'highlights': highlights.trim(),
        'demo_url': demoUrl?.trim().isEmpty == true ? null : demoUrl?.trim(),
        'shared': sharedWithClient,
      },
    );
  }

  Future<void> markUpdateShared(String updateId, bool shared) async {
    await _db.execute(
      '''
      UPDATE sprint_updates
      SET shared_with_client = @shared,
          shared_at = CASE WHEN @shared THEN NOW() ELSE NULL END
      WHERE id = @id::uuid
      ''',
      params: {'id': updateId, 'shared': shared},
    );
  }
}
