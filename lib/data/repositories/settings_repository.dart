import '../../core/utils/db_parsers.dart';
import '../../domain/models/app_settings.dart';
import '../services/database_service.dart';

class SettingsRepository {
  const SettingsRepository(this._db);

  final DatabaseService _db;

  Future<AppSettings> getSettings() async {
    final rows = await _db.query(
      'SELECT agency_name, default_currency, sprint_warn_days, payment_warn_days, infra_warn_days, updated_at '
      'FROM app_settings WHERE id = 1',
    );
    if (rows.isEmpty) {
      return const AppSettings();
    }
    final r = rows.first;
    return AppSettings(
      agencyName: parseDbString(r['agency_name'], 'My Software Agency'),
      defaultCurrency: parseDbString(r['default_currency'], 'USD'),
      sprintWarnDays: parseDbInt(r['sprint_warn_days'], 3),
      paymentWarnDays: parseDbInt(r['payment_warn_days'], 5),
      infraWarnDays: parseDbInt(r['infra_warn_days'], 30),
      updatedAt: parseDbNullableDateTime(r['updated_at']),
    );
  }

  Future<AppSettings> updateSettings(AppSettings settings) async {
    final rows = await _db.query(
      '''
      INSERT INTO app_settings (id, agency_name, default_currency, sprint_warn_days, payment_warn_days, infra_warn_days, updated_at)
      VALUES (1, @agency_name, @default_currency, @sprint_warn_days, @payment_warn_days, @infra_warn_days, NOW())
      ON CONFLICT (id) DO UPDATE SET
        agency_name = EXCLUDED.agency_name,
        default_currency = EXCLUDED.default_currency,
        sprint_warn_days = EXCLUDED.sprint_warn_days,
        payment_warn_days = EXCLUDED.payment_warn_days,
        infra_warn_days = EXCLUDED.infra_warn_days,
        updated_at = NOW()
      RETURNING agency_name, default_currency, sprint_warn_days, payment_warn_days, infra_warn_days, updated_at
      ''',
      params: {
        'agency_name': settings.agencyName.trim(),
        'default_currency': settings.defaultCurrency.toUpperCase(),
        'sprint_warn_days': settings.sprintWarnDays,
        'payment_warn_days': settings.paymentWarnDays,
        'infra_warn_days': settings.infraWarnDays,
      },
    );
    final r = rows.first;
    return AppSettings(
      agencyName: parseDbString(r['agency_name']),
      defaultCurrency: parseDbString(r['default_currency']),
      sprintWarnDays: parseDbInt(r['sprint_warn_days']),
      paymentWarnDays: parseDbInt(r['payment_warn_days']),
      infraWarnDays: parseDbInt(r['infra_warn_days']),
      updatedAt: parseDbNullableDateTime(r['updated_at']),
    );
  }
}
