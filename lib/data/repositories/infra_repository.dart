import '../../core/utils/db_parsers.dart';
import '../../domain/models/infra_asset.dart';
import '../../domain/use_cases/infra_renewal_use_case.dart';
import '../services/database_service.dart';

class InfraRepository {
  const InfraRepository(this._db);

  final DatabaseService _db;
  static const InfraRenewalUseCase _renewalUseCase = InfraRenewalUseCase();

  InfraAsset _mapAsset(Map<String, dynamic> r) {
    return InfraAsset(
      id: parseDbString(r['id']),
      projectId: parseDbNullableString(r['project_id']),
      projectTitle: parseDbNullableString(r['project_title']),
      clientId: parseDbNullableString(r['client_id']),
      clientName: parseDbNullableString(r['client_name']),
      assetType: InfraAssetType.fromDb(parseDbNullableString(r['asset_type'])),
      name: parseDbString(r['name']),
      provider: parseDbString(r['provider']),
      renewalDate: parseDbDate(r['renewal_date']),
      billingCycle:
          BillingCycle.fromDb(parseDbNullableString(r['billing_cycle'])),
      cost: parseDbDouble(r['cost']),
      currency: parseDbString(r['currency'], 'USD'),
      paidBy: PaidBy.fromDb(parseDbNullableString(r['paid_by'])),
      autoRenew: parseDbBool(r['auto_renew']),
      reminderDaysBefore: parseDbInt(r['reminder_days_before'], 30),
      status: InfraStatus.fromDb(parseDbNullableString(r['status'])),
      accountHint: parseDbNullableString(r['account_hint']),
      notes: parseDbNullableString(r['notes']),
      createdAt: parseDbDateTime(r['created_at']),
      updatedAt: parseDbDateTime(r['updated_at']),
    );
  }

  Future<List<InfraAsset>> getAllAssets() async {
    final rows = await _db.query('''
      SELECT
        ia.*,
        p.title AS project_title,
        c.name AS client_name
      FROM infra_assets ia
      LEFT JOIN projects p ON p.id = ia.project_id
      LEFT JOIN clients c ON c.id = ia.client_id
      ORDER BY
        CASE WHEN ia.status = 'active' THEN 0 ELSE 1 END ASC,
        ia.renewal_date ASC
    ''');
    return rows.map(_mapAsset).toList();
  }

  Future<List<InfraAsset>> getAssetsByProject(String projectId) async {
    final rows = await _db.query(
      '''
      SELECT
        ia.*,
        p.title AS project_title,
        c.name AS client_name
      FROM infra_assets ia
      LEFT JOIN projects p ON p.id = ia.project_id
      LEFT JOIN clients c ON c.id = ia.client_id
      WHERE ia.project_id = @project_id::uuid
      ORDER BY ia.renewal_date ASC
      ''',
      params: {'project_id': projectId},
    );
    return rows.map(_mapAsset).toList();
  }

  Future<void> createAsset({
    String? projectId,
    String? clientId,
    required InfraAssetType assetType,
    required String name,
    required String provider,
    required DateTime renewalDate,
    required BillingCycle billingCycle,
    required double cost,
    required String currency,
    required PaidBy paidBy,
    bool autoRenew = false,
    int reminderDaysBefore = 30,
    String? accountHint,
    String? notes,
  }) async {
    await _db.execute(
      '''
      INSERT INTO infra_assets (
        project_id, client_id, asset_type, name, provider, renewal_date,
        billing_cycle, cost, currency, paid_by, auto_renew, reminder_days_before,
        account_hint, notes
      )
      VALUES (
        @project_id::uuid, @client_id::uuid, @asset_type, @name, @provider, @renewal_date::date,
        @billing_cycle, @cost, @currency, @paid_by, @auto_renew, @reminder_days,
        @account_hint, @notes
      )
      ''',
      params: {
        'project_id': projectId?.isEmpty == true ? null : projectId,
        'client_id': clientId?.isEmpty == true ? null : clientId,
        'asset_type': assetType.dbValue,
        'name': name.trim(),
        'provider': provider.trim(),
        'renewal_date': formatSqlDate(renewalDate),
        'billing_cycle': billingCycle.dbValue,
        'cost': cost,
        'currency': currency.toUpperCase(),
        'paid_by': paidBy.dbValue,
        'auto_renew': autoRenew,
        'reminder_days': reminderDaysBefore,
        'account_hint': _nullIfBlank(accountHint),
        'notes': _nullIfBlank(notes),
      },
    );
  }

  Future<void> updateAsset({
    required String id,
    String? projectId,
    String? clientId,
    required InfraAssetType assetType,
    required String name,
    required String provider,
    required DateTime renewalDate,
    required BillingCycle billingCycle,
    required double cost,
    required String currency,
    required PaidBy paidBy,
    bool autoRenew = false,
    int reminderDaysBefore = 30,
    InfraStatus status = InfraStatus.active,
    String? accountHint,
    String? notes,
  }) async {
    await _db.execute(
      '''
      UPDATE infra_assets
      SET project_id = @project_id::uuid,
          client_id = @client_id::uuid,
          asset_type = @asset_type,
          name = @name,
          provider = @provider,
          renewal_date = @renewal_date::date,
          billing_cycle = @billing_cycle,
          cost = @cost,
          currency = @currency,
          paid_by = @paid_by,
          auto_renew = @auto_renew,
          reminder_days_before = @reminder_days,
          status = @status,
          account_hint = @account_hint,
          notes = @notes,
          updated_at = NOW()
      WHERE id = @id::uuid
      ''',
      params: {
        'id': id,
        'project_id': projectId?.isEmpty == true ? null : projectId,
        'client_id': clientId?.isEmpty == true ? null : clientId,
        'asset_type': assetType.dbValue,
        'name': name.trim(),
        'provider': provider.trim(),
        'renewal_date': formatSqlDate(renewalDate),
        'billing_cycle': billingCycle.dbValue,
        'cost': cost,
        'currency': currency.toUpperCase(),
        'paid_by': paidBy.dbValue,
        'auto_renew': autoRenew,
        'reminder_days': reminderDaysBefore,
        'status': status.dbValue,
        'account_hint': _nullIfBlank(accountHint),
        'notes': _nullIfBlank(notes),
      },
    );
  }

  Future<DateTime> renewAsset(InfraAsset asset) async {
    final nextDate = _renewalUseCase.nextRenewalDate(
      asset.renewalDate,
      asset.billingCycle,
    );
    await _db.execute(
      '''
      UPDATE infra_assets
      SET renewal_date = @next_date::date,
          updated_at = NOW()
      WHERE id = @id::uuid
      ''',
      params: {
        'id': asset.id,
        'next_date': formatSqlDate(nextDate),
      },
    );
    return nextDate;
  }

  Future<void> deleteAsset(String id) async {
    await _db.execute(
      'DELETE FROM infra_assets WHERE id = @id::uuid',
      params: {'id': id},
    );
  }

  String? _nullIfBlank(String? v) {
    if (v == null) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }
}
