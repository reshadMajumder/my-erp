import '../../core/utils/db_parsers.dart';
import '../../domain/models/reminder.dart';
import '../services/database_service.dart';

class ReminderRepository {
  const ReminderRepository(this._db);

  final DatabaseService _db;

  Future<Map<String, ReminderState>> getReminderStates() async {
    final rows = await _db.query('SELECT * FROM reminder_states');
    final map = <String, ReminderState>{};
    for (final r in rows) {
      final key = parseDbString(r['reminder_key']);
      map[key] = ReminderState(
        reminderKey: key,
        status: ReminderStateStatus.fromDb(parseDbNullableString(r['status'])),
        snoozedUntil: parseDbNullableDateTime(r['snoozed_until']),
        updatedAt: parseDbDateTime(r['updated_at']),
      );
    }
    return map;
  }

  Future<void> snoozeReminder(String key, Duration duration) async {
    final until = DateTime.now().add(duration).toUtc().toIso8601String();
    await _db.execute(
      '''
      INSERT INTO reminder_states (reminder_key, status, snoozed_until, updated_at)
      VALUES (@key, 'snoozed', @until::timestamptz, NOW())
      ON CONFLICT (reminder_key) DO UPDATE SET
        status = 'snoozed',
        snoozed_until = EXCLUDED.snoozed_until,
        updated_at = NOW()
      ''',
      params: {'key': key, 'until': until},
    );
  }

  Future<void> dismissReminder(String key) async {
    await _db.execute(
      '''
      INSERT INTO reminder_states (reminder_key, status, snoozed_until, updated_at)
      VALUES (@key, 'dismissed', NULL, NOW())
      ON CONFLICT (reminder_key) DO UPDATE SET
        status = 'dismissed',
        snoozed_until = NULL,
        updated_at = NOW()
      ''',
      params: {'key': key},
    );
  }

  Future<void> restoreReminder(String key) async {
    await _db.execute(
      'DELETE FROM reminder_states WHERE reminder_key = @key',
      params: {'key': key},
    );
  }
}
