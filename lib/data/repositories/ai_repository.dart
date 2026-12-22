import 'dart:convert';

import '../../core/utils/db_parsers.dart';
import '../../domain/models/ai_models.dart';
import '../services/database_service.dart';

class AiRepository {
  const AiRepository(this._db);

  final DatabaseService _db;

  AiActionPlan? _decodeActionPlan(dynamic raw) {
    if (raw == null) return null;
    try {
      if (raw is Map) {
        return AiActionPlan.fromJson(Map<String, dynamic>.from(raw));
      }
      if (raw is String && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return AiActionPlan.fromJson(Map<String, dynamic>.from(decoded));
        }
      }
    } catch (_) {}
    return null;
  }

  List<String> _decodeQuickReplies(dynamic raw) {
    if (raw == null) return const [];
    try {
      if (raw is List) {
        return raw.map((e) => e.toString()).toList();
      }
      if (raw is String && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded.map((e) => e.toString()).toList();
        }
      }
    } catch (_) {}
    return const [];
  }

  AiProjectProposal? _decodeProposal(dynamic raw) {
    if (raw == null) return null;
    try {
      if (raw is Map) {
        return AiProjectProposal.fromJson(Map<String, dynamic>.from(raw));
      }
      if (raw is String && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return AiProjectProposal.fromJson(Map<String, dynamic>.from(decoded));
        }
      }
    } catch (_) {}
    return null;
  }

  AiChatMessage _mapMessage(Map<String, dynamic> r) {
    return AiChatMessage(
      id: parseDbString(r['id']),
      role: parseDbString(r['role'], 'assistant'),
      content: parseDbString(r['content']),
      isProactive: parseDbBool(r['is_proactive']),
      isRead: parseDbBool(r['is_read'], true),
      actionPlan: _decodeActionPlan(r['action_plan_json']),
      proposal: _decodeProposal(r['proposal_json']),
      quickReplies: _decodeQuickReplies(r['quick_replies_json']),
      relatedProjectId: parseDbNullableString(r['related_project_id']),
      createdAt: parseDbDateTime(r['created_at']),
    );
  }

  AiSelfTask _mapSelfTask(Map<String, dynamic> r) {
    return AiSelfTask(
      id: parseDbString(r['id']),
      title: parseDbString(r['title']),
      promptContext: parseDbString(r['prompt_context']),
      triggerAt: parseDbDateTime(r['trigger_at']),
      recurrence: parseDbString(r['recurrence'], 'once'),
      status: parseDbString(r['status'], 'pending'),
      projectId: parseDbNullableString(r['project_id']),
      projectTitle: parseDbNullableString(r['project_title']),
      sprintId: parseDbNullableString(r['sprint_id']),
      dedupeKey: parseDbNullableString(r['dedupe_key']),
      triggeredAt: parseDbNullableDateTime(r['triggered_at']),
      createdAt: parseDbDateTime(r['created_at']),
    );
  }

  AiMemory _mapMemory(Map<String, dynamic> r) {
    return AiMemory(
      id: parseDbString(r['id']),
      category: AiMemoryCategory.fromDb(parseDbNullableString(r['category'])),
      memoryKey: parseDbString(r['memory_key']),
      content: parseDbString(r['content']),
      confidence: parseDbDouble(r['confidence'], 0.80).clamp(0.0, 1.0),
      reinforcements: parseDbInt(r['reinforcements'], 1),
      isPinned: parseDbBool(r['is_pinned']),
      source: parseDbString(r['source'], 'observed'),
      lastObservedAt: parseDbDateTime(r['last_observed_at']),
      createdAt: parseDbDateTime(r['created_at']),
      updatedAt: parseDbDateTime(r['updated_at']),
    );
  }

  static String normalizeMemoryKey(String raw) {
    final cleaned = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (cleaned.isEmpty) return 'note_${DateTime.now().millisecondsSinceEpoch}';
    return cleaned.length > 64 ? cleaned.substring(0, 64) : cleaned;
  }

  Future<List<AiChatMessage>> getRecentMessages({int limit = 80}) async {
    final rows = await _db.query(
      '''
      SELECT * FROM (
        SELECT * FROM ai_chat_messages
        ORDER BY created_at DESC
        LIMIT @limit
      ) sub
      ORDER BY created_at ASC
      ''',
      params: {'limit': limit},
    );
    return rows.map(_mapMessage).toList();
  }

  Future<AiChatMessage> insertMessage({
    required String role,
    required String content,
    bool isProactive = false,
    bool isRead = true,
    AiActionPlan? actionPlan,
    AiProjectProposal? proposal,
    List<String> quickReplies = const [],
    String? relatedProjectId,
  }) async {
    final planJson = actionPlan?.toJsonString();
    final proposalJson = proposal?.toJsonString();
    final repliesJson =
        quickReplies.isEmpty ? null : jsonEncode(quickReplies);

    final rows = await _db.query(
      '''
      INSERT INTO ai_chat_messages (
        role, content, is_proactive, is_read,
        action_plan_json, action_plan_status, proposal_json, quick_replies_json, related_project_id
      )
      VALUES (
        @role, @content, @is_proactive, @is_read,
        @plan_json::jsonb, @plan_status, @proposal_json::jsonb, @replies_json::jsonb, @project_id::uuid
      )
      RETURNING *
      ''',
      params: {
        'role': role,
        'content': content,
        'is_proactive': isProactive,
        'is_read': isRead,
        'plan_json': planJson,
        'plan_status': actionPlan?.status.dbValue,
        'proposal_json': proposalJson,
        'replies_json': repliesJson,
        'project_id':
            relatedProjectId?.isEmpty == true ? null : relatedProjectId,
      },
    );
    return _mapMessage(rows.first);
  }

  Future<void> updateActionPlan(String messageId, AiActionPlan plan) async {
    await _db.execute(
      '''
      UPDATE ai_chat_messages
      SET action_plan_json = @plan_json::jsonb,
          action_plan_status = @plan_status
      WHERE id = @id::uuid
      ''',
      params: {
        'id': messageId,
        'plan_json': plan.toJsonString(),
        'plan_status': plan.status.dbValue,
      },
    );
  }

  Future<void> markAllMessagesRead() async {
    await _db.execute(
      'UPDATE ai_chat_messages SET is_read = TRUE WHERE is_read = FALSE',
    );
  }

  Future<void> clearHistory() async {
    await _db.execute('DELETE FROM ai_chat_messages');
  }

  // --- AI Self-Scheduled Tasks ---

  Future<List<AiSelfTask>> getSelfTasks() async {
    final rows = await _db.query('''
      SELECT t.*, p.title AS project_title
      FROM ai_self_tasks t
      LEFT JOIN projects p ON p.id = t.project_id
      ORDER BY
        CASE WHEN t.status = 'pending' THEN 0 ELSE 1 END ASC,
        t.trigger_at ASC
    ''');
    return rows.map(_mapSelfTask).toList();
  }

  Future<Set<String>> getExistingDedupeKeys() async {
    final rows = await _db.query(
      'SELECT dedupe_key FROM ai_self_tasks WHERE dedupe_key IS NOT NULL',
    );
    return rows
        .map((r) => parseDbNullableString(r['dedupe_key']))
        .whereType<String>()
        .toSet();
  }

  Future<AiSelfTask?> createSelfTask({
    required String title,
    required String promptContext,
    required DateTime triggerAt,
    String recurrence = 'once',
    String status = 'pending',
    String? projectId,
    String? sprintId,
    String? dedupeKey,
  }) async {
    final rows = await _db.query(
      '''
      INSERT INTO ai_self_tasks (
        title, prompt_context, trigger_at, recurrence, status,
        project_id, sprint_id, dedupe_key
      )
      VALUES (
        @title, @prompt_context, @trigger_at::timestamptz, @recurrence, @status,
        @project_id::uuid, @sprint_id::uuid, @dedupe_key
      )
      ON CONFLICT (dedupe_key) DO NOTHING
      RETURNING *, NULL::text AS project_title
      ''',
      params: {
        'title': title.trim(),
        'prompt_context': promptContext.trim(),
        'trigger_at': triggerAt.toUtc().toIso8601String(),
        'recurrence': recurrence,
        'status': status,
        'project_id': projectId?.isEmpty == true ? null : projectId,
        'sprint_id': sprintId?.isEmpty == true ? null : sprintId,
        'dedupe_key': dedupeKey?.isEmpty == true ? null : dedupeKey,
      },
    );
    if (rows.isEmpty) return null;
    return _mapSelfTask(rows.first);
  }

  Future<void> markSelfTaskTriggered(AiSelfTask task) async {
    if (task.recurrence == 'daily' || task.recurrence == 'weekly') {
      final stepDays = task.recurrence == 'daily' ? 1 : 7;
      var next = task.triggerAt.add(Duration(days: stepDays));
      final now = DateTime.now();
      while (!next.isAfter(now)) {
        next = next.add(Duration(days: stepDays));
      }
      await _db.execute(
        '''
        UPDATE ai_self_tasks
        SET trigger_at = @next::timestamptz, triggered_at = NOW()
        WHERE id = @id::uuid
        ''',
        params: {
          'id': task.id,
          'next': next.toUtc().toIso8601String(),
        },
      );
    } else {
      await _db.execute(
        '''
        UPDATE ai_self_tasks
        SET status = 'triggered', triggered_at = NOW()
        WHERE id = @id::uuid
        ''',
        params: {'id': task.id},
      );
    }
  }

  Future<void> updateSelfTaskStatus(String id, String status) async {
    await _db.execute(
      'UPDATE ai_self_tasks SET status = @status WHERE id = @id::uuid',
      params: {'id': id, 'status': status},
    );
  }

  Future<void> deleteSelfTask(String id) async {
    await _db.execute(
      'DELETE FROM ai_self_tasks WHERE id = @id::uuid',
      params: {'id': id},
    );
  }

  // --- Long-Term AI Memories ---

  Future<List<AiMemory>> getMemories({int limit = 60}) async {
    final rows = await _db.query(
      '''
      SELECT * FROM ai_memories
      ORDER BY is_pinned DESC, confidence DESC, last_observed_at DESC
      LIMIT @limit
      ''',
      params: {'limit': limit},
    );
    return rows.map(_mapMemory).toList();
  }

  Future<AiMemory> upsertMemory({
    required AiMemoryCategory category,
    required String memoryKey,
    required String content,
    double confidence = 0.80,
    bool isPinned = false,
    String source = 'observed',
  }) async {
    final normalizedKey = normalizeMemoryKey(memoryKey);
    final clampedConfidence = confidence.clamp(0.10, 1.0);
    final rows = await _db.query(
      '''
      INSERT INTO ai_memories (
        category, memory_key, content, confidence, is_pinned, source,
        last_observed_at, updated_at
      )
      VALUES (
        @category, @memory_key, @content, @confidence, @is_pinned, @source,
        NOW(), NOW()
      )
      ON CONFLICT (memory_key) DO UPDATE SET
        category = EXCLUDED.category,
        content = EXCLUDED.content,
        confidence = LEAST(1.0, GREATEST(ai_memories.confidence, EXCLUDED.confidence) + 0.08),
        reinforcements = ai_memories.reinforcements + 1,
        is_pinned = (ai_memories.is_pinned OR EXCLUDED.is_pinned),
        source = CASE
          WHEN ai_memories.source = 'manual' THEN 'manual'
          ELSE EXCLUDED.source
        END,
        last_observed_at = NOW(),
        updated_at = NOW()
      RETURNING *
      ''',
      params: {
        'category': category.dbValue,
        'memory_key': normalizedKey,
        'content': content.trim(),
        'confidence': clampedConfidence,
        'is_pinned': isPinned,
        'source': source,
      },
    );
    return _mapMemory(rows.first);
  }

  Future<void> toggleMemoryPin(String id, bool isPinned) async {
    await _db.execute(
      '''
      UPDATE ai_memories
      SET is_pinned = @is_pinned, updated_at = NOW()
      WHERE id = @id::uuid
      ''',
      params: {'id': id, 'is_pinned': isPinned},
    );
  }

  Future<void> deleteMemory(String id) async {
    await _db.execute(
      'DELETE FROM ai_memories WHERE id = @id::uuid',
      params: {'id': id},
    );
  }

  Future<void> deleteMemoryByKey(String memoryKey) async {
    final normalizedKey = normalizeMemoryKey(memoryKey);
    await _db.execute(
      'DELETE FROM ai_memories WHERE memory_key = @memory_key',
      params: {'memory_key': normalizedKey},
    );
  }
}
