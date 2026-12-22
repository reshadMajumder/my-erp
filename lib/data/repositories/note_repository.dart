import '../../core/utils/db_parsers.dart';
import '../../domain/models/user_note.dart';
import '../services/database_service.dart';

class NoteRepository {
  const NoteRepository(this._db);

  final DatabaseService _db;

  NoteFolder _mapFolder(Map<String, dynamic> r) {
    return NoteFolder(
      id: parseDbString(r['id']),
      name: parseDbString(r['name']),
      colorHex: parseDbString(r['color_hex'], '#6366F1'),
      sortOrder: parseDbInt(r['sort_order']),
      createdAt: parseDbDateTime(r['created_at']),
    );
  }

  UserNote _mapNote(Map<String, dynamic> r) {
    return UserNote(
      id: parseDbString(r['id']),
      folderId: parseDbNullableString(r['folder_id']),
      folderName: parseDbNullableString(r['folder_name']),
      title: parseDbString(r['title']),
      content: parseDbString(r['content']),
      checklist: UserNote.decodeChecklist(parseDbNullableString(r['checklist_json'])),
      tags: UserNote.parseTags(parseDbString(r['tags'])),
      colorKey: NoteColorKey.fromDb(parseDbNullableString(r['color_key'])),
      isPinned: parseDbBool(r['is_pinned']),
      isFavorite: parseDbBool(r['is_favorite']),
      reminderAt: parseDbNullableDateTime(r['reminder_at']),
      createdAt: parseDbDateTime(r['created_at']),
      updatedAt: parseDbDateTime(r['updated_at']),
    );
  }

  Future<List<NoteFolder>> getFolders() async {
    final rows = await _db.query('''
      SELECT *
      FROM note_folders
      ORDER BY sort_order ASC, LOWER(name) ASC
    ''');
    return rows.map(_mapFolder).toList();
  }

  Future<NoteFolder> createFolder({
    required String name,
    String colorHex = '#6366F1',
  }) async {
    final trimmed = name.trim();
    final rows = await _db.query(
      '''
      INSERT INTO note_folders (name, color_hex)
      VALUES (@name, @color_hex)
      ON CONFLICT (name) DO UPDATE SET name = EXCLUDED.name
      RETURNING *
      ''',
      params: {'name': trimmed, 'color_hex': colorHex},
    );
    return _mapFolder(rows.first);
  }

  Future<void> renameFolder(String id, String name) async {
    await _db.execute(
      '''
      UPDATE note_folders
      SET name = @name
      WHERE id = @id::uuid
      ''',
      params: {'id': id, 'name': name.trim()},
    );
  }

  Future<void> deleteFolder(String id) async {
    await _db.execute(
      'DELETE FROM note_folders WHERE id = @id::uuid',
      params: {'id': id},
    );
  }

  Future<List<UserNote>> getAllNotes() async {
    final rows = await _db.query('''
      SELECT n.*, f.name AS folder_name
      FROM notes n
      LEFT JOIN note_folders f ON f.id = n.folder_id
      ORDER BY n.is_pinned DESC, n.updated_at DESC
    ''');
    return rows.map(_mapNote).toList();
  }

  Future<UserNote> createNote({
    String? folderId,
    String title = '',
    String content = '',
    List<NoteChecklistItem> checklist = const [],
    List<String> tags = const [],
    NoteColorKey colorKey = NoteColorKey.defaultColor,
    bool isPinned = false,
    bool isFavorite = false,
    DateTime? reminderAt,
  }) async {
    final rows = await _db.query(
      '''
      WITH inserted AS (
        INSERT INTO notes (
          folder_id, title, content, checklist_json, tags,
          color_key, is_pinned, is_favorite, reminder_at
        )
        VALUES (
          @folder_id::uuid, @title, @content, @checklist_json, @tags,
          @color_key, @is_pinned, @is_favorite, @reminder_at::timestamptz
        )
        RETURNING *
      )
      SELECT i.*, f.name AS folder_name
      FROM inserted i
      LEFT JOIN note_folders f ON f.id = i.folder_id
      ''',
      params: {
        'folder_id': folderId?.isEmpty == true ? null : folderId,
        'title': title.trim(),
        'content': content,
        'checklist_json': UserNote.encodeChecklist(checklist),
        'tags': tags.join(', '),
        'color_key': colorKey.dbValue,
        'is_pinned': isPinned,
        'is_favorite': isFavorite,
        'reminder_at': reminderAt?.toUtc().toIso8601String(),
      },
    );
    return _mapNote(rows.first);
  }

  Future<void> updateNote({
    required String id,
    String? folderId,
    required String title,
    required String content,
    required List<NoteChecklistItem> checklist,
    required List<String> tags,
    required NoteColorKey colorKey,
    required bool isPinned,
    required bool isFavorite,
    DateTime? reminderAt,
  }) async {
    await _db.execute(
      '''
      UPDATE notes
      SET folder_id = @folder_id::uuid,
          title = @title,
          content = @content,
          checklist_json = @checklist_json,
          tags = @tags,
          color_key = @color_key,
          is_pinned = @is_pinned,
          is_favorite = @is_favorite,
          reminder_at = @reminder_at::timestamptz,
          updated_at = NOW()
      WHERE id = @id::uuid
      ''',
      params: {
        'id': id,
        'folder_id': folderId?.isEmpty == true ? null : folderId,
        'title': title.trim(),
        'content': content,
        'checklist_json': UserNote.encodeChecklist(checklist),
        'tags': tags.join(', '),
        'color_key': colorKey.dbValue,
        'is_pinned': isPinned,
        'is_favorite': isFavorite,
        'reminder_at': reminderAt?.toUtc().toIso8601String(),
      },
    );
  }

  Future<void> togglePin(String id, bool isPinned) async {
    await _db.execute(
      'UPDATE notes SET is_pinned = @val, updated_at = NOW() WHERE id = @id::uuid',
      params: {'id': id, 'val': isPinned},
    );
  }

  Future<void> toggleFavorite(String id, bool isFavorite) async {
    await _db.execute(
      'UPDATE notes SET is_favorite = @val, updated_at = NOW() WHERE id = @id::uuid',
      params: {'id': id, 'val': isFavorite},
    );
  }

  Future<void> moveToFolder(String id, String? folderId) async {
    await _db.execute(
      'UPDATE notes SET folder_id = @folder_id::uuid, updated_at = NOW() WHERE id = @id::uuid',
      params: {
        'id': id,
        'folder_id': folderId?.isEmpty == true ? null : folderId,
      },
    );
  }

  Future<void> updateChecklist(
    String id,
    List<NoteChecklistItem> checklist,
  ) async {
    await _db.execute(
      'UPDATE notes SET checklist_json = @json, updated_at = NOW() WHERE id = @id::uuid',
      params: {
        'id': id,
        'json': UserNote.encodeChecklist(checklist),
      },
    );
  }

  Future<void> deleteNote(String id) async {
    await _db.execute(
      'DELETE FROM notes WHERE id = @id::uuid',
      params: {'id': id},
    );
  }
}
