import '../../core/utils/db_parsers.dart';
import '../../domain/models/emi_asset.dart';
import '../../domain/use_cases/emi_calculator_use_case.dart';
import '../services/database_service.dart';

class EmiRepository {
  const EmiRepository(this._db);

  final DatabaseService _db;
  static const EmiCalculatorUseCase _calculator = EmiCalculatorUseCase();

  EmiAsset _mapAsset(Map<String, dynamic> r) {
    return EmiAsset(
      id: parseDbString(r['id']),
      name: parseDbString(r['name']),
      category: EmiAssetCategory.fromDb(parseDbNullableString(r['category'])),
      vendorOrLender: parseDbNullableString(r['vendor_or_lender']),
      purchaseDate: parseDbDate(r['purchase_date']),
      totalPrice: parseDbDouble(r['total_price']),
      downPayment: parseDbDouble(r['down_payment']),
      totalInstallments: parseDbInt(r['total_installments'], 1),
      monthlyEmi: parseDbDouble(r['monthly_emi']),
      currency: parseDbString(r['currency'], 'USD'),
      firstEmiDate: parseDbDate(r['first_emi_date']),
      notes: parseDbNullableString(r['notes']),
      createdAt: parseDbDateTime(r['created_at']),
      updatedAt: parseDbDateTime(r['updated_at']),
    );
  }

  EmiInstallment _mapInstallment(Map<String, dynamic> r) {
    return EmiInstallment(
      id: parseDbString(r['id']),
      emiAssetId: parseDbString(r['emi_asset_id']),
      installmentNumber: parseDbInt(r['installment_number'], 1),
      dueDate: parseDbDate(r['due_date']),
      amount: parseDbDouble(r['amount']),
      status: EmiInstallmentStatus.fromDb(parseDbNullableString(r['status'])),
      paidAt: r['paid_at'] == null ? null : parseDbDate(r['paid_at']),
      paymentMethod: parseDbNullableString(r['payment_method']),
      notes: parseDbNullableString(r['notes']),
      createdAt: parseDbDateTime(r['created_at']),
    );
  }

  Future<List<EmiAsset>> getAllAssets() async {
    final rows = await _db.query('''
      SELECT *
      FROM emi_assets
      ORDER BY created_at DESC
    ''');
    return rows.map(_mapAsset).toList();
  }

  Future<List<EmiInstallment>> getAllInstallments() async {
    final rows = await _db.query('''
      SELECT *
      FROM emi_installments
      ORDER BY emi_asset_id ASC, installment_number ASC
    ''');
    return rows.map(_mapInstallment).toList();
  }

  Future<List<EmiInstallment>> getInstallmentsForAsset(String assetId) async {
    final rows = await _db.query(
      '''
      SELECT *
      FROM emi_installments
      WHERE emi_asset_id = @asset_id::uuid
      ORDER BY installment_number ASC
      ''',
      params: {'asset_id': assetId},
    );
    return rows.map(_mapInstallment).toList();
  }

  Future<EmiAsset> createAssetWithSchedule({
    required String name,
    required EmiAssetCategory category,
    String? vendorOrLender,
    required DateTime purchaseDate,
    required double totalPrice,
    double downPayment = 0,
    required int totalInstallments,
    required double monthlyEmi,
    required String currency,
    required DateTime firstEmiDate,
    int alreadyPaidCount = 0,
    String? notes,
  }) async {
    final drafts = _calculator.generateSchedule(
      firstEmiDate: firstEmiDate,
      totalInstallments: totalInstallments,
      monthlyEmi: monthlyEmi,
      alreadyPaidCount: alreadyPaidCount,
    );

    return _db.runTx((tx) async {
      final inserted = await tx.query(
        '''
        INSERT INTO emi_assets (
          name, category, vendor_or_lender, purchase_date,
          total_price, down_payment, total_installments, monthly_emi,
          currency, first_emi_date, notes
        )
        VALUES (
          @name, @category, @vendor, @purchase_date::date,
          @total_price, @down_payment, @total_installments, @monthly_emi,
          @currency, @first_emi_date::date, @notes
        )
        RETURNING *
        ''',
        params: {
          'name': name.trim(),
          'category': category.dbValue,
          'vendor':
              vendorOrLender?.trim().isEmpty == true ? null : vendorOrLender?.trim(),
          'purchase_date': formatSqlDate(purchaseDate),
          'total_price': totalPrice,
          'down_payment': downPayment,
          'total_installments': totalInstallments,
          'monthly_emi': monthlyEmi,
          'currency': currency.toUpperCase(),
          'first_emi_date': formatSqlDate(firstEmiDate),
          'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
        },
      );
      final asset = _mapAsset(inserted.first);

      for (final d in drafts) {
        await tx.execute(
          '''
          INSERT INTO emi_installments (
            emi_asset_id, installment_number, due_date, amount, status, paid_at
          )
          VALUES (
            @asset_id::uuid, @num, @due_date::date, @amount, @status, @paid_at::date
          )
          ''',
          params: {
            'asset_id': asset.id,
            'num': d.installmentNumber,
            'due_date': formatSqlDate(d.dueDate),
            'amount': d.amount,
            'status': d.status.dbValue,
            'paid_at': d.paidAt == null ? null : formatSqlDate(d.paidAt!),
          },
        );
      }

      return asset;
    });
  }

  Future<void> updateAsset({
    required String id,
    required String name,
    required EmiAssetCategory category,
    String? vendorOrLender,
    required DateTime purchaseDate,
    required double totalPrice,
    required double downPayment,
    required double monthlyEmi,
    required String currency,
    required DateTime firstEmiDate,
    required int totalInstallments,
    String? notes,
    bool updatePendingAmounts = true,
  }) async {
    await _db.runTx((tx) async {
      final existingRows = await tx.query(
        '''
        SELECT installment_number, status
        FROM emi_installments
        WHERE emi_asset_id = @id::uuid
        ORDER BY installment_number ASC
        ''',
        params: {'id': id},
      );

      final maxExisting = existingRows.isEmpty
          ? 0
          : existingRows
              .map((r) => parseDbInt(r['installment_number']))
              .reduce((a, b) => a > b ? a : b);

      final maxPaid = existingRows
          .where((r) => parseDbNullableString(r['status']) == 'paid')
          .map((r) => parseDbInt(r['installment_number']))
          .fold<int>(0, (prev, instNo) => instNo > prev ? instNo : prev);

      final effectiveTotal =
          totalInstallments < maxPaid ? maxPaid : totalInstallments;

      await tx.execute(
        '''
        UPDATE emi_assets
        SET name = @name,
            category = @category,
            vendor_or_lender = @vendor,
            purchase_date = @purchase_date::date,
            total_price = @total_price,
            down_payment = @down_payment,
            total_installments = @total_installments,
            monthly_emi = @monthly_emi,
            currency = @currency,
            first_emi_date = @first_emi_date::date,
            notes = @notes,
            updated_at = NOW()
        WHERE id = @id::uuid
        ''',
        params: {
          'id': id,
          'name': name.trim(),
          'category': category.dbValue,
          'vendor':
              vendorOrLender?.trim().isEmpty == true ? null : vendorOrLender?.trim(),
          'purchase_date': formatSqlDate(purchaseDate),
          'total_price': totalPrice,
          'down_payment': downPayment,
          'total_installments': effectiveTotal,
          'monthly_emi': monthlyEmi,
          'currency': currency.toUpperCase(),
          'first_emi_date': formatSqlDate(firstEmiDate),
          'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
        },
      );

      if (updatePendingAmounts) {
        await tx.execute(
          '''
          UPDATE emi_installments
          SET amount = @amount
          WHERE emi_asset_id = @id::uuid AND status = 'pending'
          ''',
          params: {'id': id, 'amount': monthlyEmi},
        );
      }

      if (effectiveTotal > maxExisting) {
        for (var num = maxExisting + 1; num <= effectiveTotal; num++) {
          final dueDate = _calculator.addCalendarMonths(firstEmiDate, num - 1);
          await tx.execute(
            '''
            INSERT INTO emi_installments (
              emi_asset_id, installment_number, due_date, amount, status
            )
            VALUES (
              @asset_id::uuid, @num, @due_date::date, @amount, 'pending'
            )
            ''',
            params: {
              'asset_id': id,
              'num': num,
              'due_date': formatSqlDate(dueDate),
              'amount': monthlyEmi,
            },
          );
        }
      } else if (effectiveTotal < maxExisting) {
        // Only remove trailing unpaid rows — never delete paid installment history.
        await tx.execute(
          '''
          DELETE FROM emi_installments
          WHERE emi_asset_id = @id::uuid
            AND installment_number > @effective_total
            AND status != 'paid'
          ''',
          params: {'id': id, 'effective_total': effectiveTotal},
        );
      }
    });
  }

  Future<void> markInstallmentPaid({
    required String installmentId,
    DateTime? paidAt,
    String? paymentMethod,
    String? notes,
  }) async {
    await _db.execute(
      '''
      UPDATE emi_installments
      SET status = 'paid',
          paid_at = @paid_at::date,
          payment_method = @method,
          notes = @notes
      WHERE id = @id::uuid
      ''',
      params: {
        'id': installmentId,
        'paid_at': formatSqlDate(paidAt ?? DateTime.now()),
        'method':
            paymentMethod?.trim().isEmpty == true ? null : paymentMethod?.trim(),
        'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
      },
    );
  }

  Future<void> markInstallmentPending(String installmentId) async {
    await _db.execute(
      '''
      UPDATE emi_installments
      SET status = 'pending',
          paid_at = NULL
      WHERE id = @id::uuid
      ''',
      params: {'id': installmentId},
    );
  }

  Future<void> deleteAsset(String id) async {
    await _db.execute(
      'DELETE FROM emi_assets WHERE id = @id::uuid',
      params: {'id': id},
    );
  }
}
