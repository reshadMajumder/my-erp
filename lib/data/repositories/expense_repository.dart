import '../../core/utils/db_parsers.dart';
import '../../domain/models/expense.dart';
import '../services/database_service.dart';

class ExpenseRepository {
  const ExpenseRepository(this._db);

  final DatabaseService _db;

  ExpenseEntry _mapExpense(Map<String, dynamic> r) {
    return ExpenseEntry(
      id: parseDbString(r['id']),
      projectId: parseDbNullableString(r['project_id']),
      projectTitle: parseDbNullableString(r['project_title']),
      scope: ExpenseScope.fromDb(parseDbNullableString(r['scope'])),
      title: parseDbString(r['title']),
      category: ExpenseCategory.fromDb(parseDbNullableString(r['category'])),
      amount: parseDbDouble(r['amount']),
      currency: parseDbString(r['currency'], 'USD'),
      expenseDate: parseDbDate(r['expense_date']),
      vendor: parseDbNullableString(r['vendor']),
      paymentMethod: parseDbNullableString(r['payment_method']),
      notes: parseDbNullableString(r['notes']),
      createdAt: parseDbDateTime(r['created_at']),
      updatedAt: parseDbDateTime(r['updated_at']),
    );
  }

  IncomeEntry _mapIncome(Map<String, dynamic> r) {
    return IncomeEntry(
      id: parseDbString(r['id']),
      sourceType:
          IncomeSourceType.fromDb(parseDbNullableString(r['source_type'])),
      title: parseDbString(r['title']),
      employerOrSource: parseDbNullableString(r['employer_or_source']),
      amount: parseDbDouble(r['amount']),
      currency: parseDbString(r['currency'], 'USD'),
      status: IncomeStatus.fromDb(parseDbNullableString(r['status'])),
      receivedDate: parseDbDate(r['received_date']),
      paymentMethod: parseDbNullableString(r['payment_method']),
      notes: parseDbNullableString(r['notes']),
      createdAt: parseDbDateTime(r['created_at']),
      updatedAt: parseDbDateTime(r['updated_at']),
    );
  }

  Future<List<ExpenseEntry>> getAllExpenses() async {
    final rows = await _db.query('''
      SELECT e.*, p.title AS project_title
      FROM expenses e
      LEFT JOIN projects p ON p.id = e.project_id
      ORDER BY e.expense_date DESC, e.created_at DESC
    ''');
    return rows.map(_mapExpense).toList();
  }

  Future<ExpenseEntry> createExpense({
    String? projectId,
    required ExpenseScope scope,
    required String title,
    required ExpenseCategory category,
    required double amount,
    required String currency,
    DateTime? expenseDate,
    String? vendor,
    String? paymentMethod,
    String? notes,
  }) async {
    final resolvedProjectId =
        (projectId != null && projectId.trim().isNotEmpty)
            ? projectId.trim()
            : null;
    final resolvedScope =
        resolvedProjectId != null ? ExpenseScope.project : scope;

    final rows = await _db.query(
      '''
      WITH inserted AS (
        INSERT INTO expenses (
          project_id, scope, title, category, amount, currency,
          expense_date, vendor, payment_method, notes
        )
        VALUES (
          @project_id::uuid, @scope, @title, @category, @amount, @currency,
          @expense_date::date, @vendor, @payment_method, @notes
        )
        RETURNING *
      )
      SELECT i.*, p.title AS project_title
      FROM inserted i
      LEFT JOIN projects p ON p.id = i.project_id
      ''',
      params: {
        'project_id': resolvedProjectId,
        'scope': resolvedScope.dbValue,
        'title': title.trim(),
        'category': category.dbValue,
        'amount': amount,
        'currency': currency.toUpperCase(),
        'expense_date': formatSqlDate(expenseDate ?? DateTime.now()),
        'vendor': vendor?.trim().isEmpty == true ? null : vendor?.trim(),
        'payment_method': paymentMethod?.trim().isEmpty == true
            ? null
            : paymentMethod?.trim(),
        'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
      },
    );
    return _mapExpense(rows.first);
  }

  Future<ExpenseEntry> updateExpense({
    required String id,
    String? projectId,
    required ExpenseScope scope,
    required String title,
    required ExpenseCategory category,
    required double amount,
    required DateTime expenseDate,
    String? vendor,
    String? paymentMethod,
    String? notes,
  }) async {
    final resolvedProjectId =
        (projectId != null && projectId.trim().isNotEmpty)
            ? projectId.trim()
            : null;
    final resolvedScope =
        resolvedProjectId != null ? ExpenseScope.project : scope;

    final rows = await _db.query(
      '''
      WITH updated AS (
        UPDATE expenses
        SET project_id = @project_id::uuid,
            scope = @scope,
            title = @title,
            category = @category,
            amount = @amount,
            expense_date = @expense_date::date,
            vendor = @vendor,
            payment_method = @payment_method,
            notes = @notes,
            updated_at = NOW()
        WHERE id = @id::uuid
        RETURNING *
      )
      SELECT u.*, p.title AS project_title
      FROM updated u
      LEFT JOIN projects p ON p.id = u.project_id
      ''',
      params: {
        'id': id,
        'project_id': resolvedProjectId,
        'scope': resolvedScope.dbValue,
        'title': title.trim(),
        'category': category.dbValue,
        'amount': amount,
        'expense_date': formatSqlDate(expenseDate),
        'vendor': vendor?.trim().isEmpty == true ? null : vendor?.trim(),
        'payment_method': paymentMethod?.trim().isEmpty == true
            ? null
            : paymentMethod?.trim(),
        'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
      },
    );
    return _mapExpense(rows.first);
  }

  Future<void> deleteExpense(String id) async {
    await _db.execute(
      'DELETE FROM expenses WHERE id = @id::uuid',
      params: {'id': id},
    );
  }

  Future<List<IncomeEntry>> getAllIncomes() async {
    final rows = await _db.query('''
      SELECT * FROM income_entries
      ORDER BY received_date DESC, created_at DESC
    ''');
    return rows.map(_mapIncome).toList();
  }

  Future<IncomeEntry> createIncome({
    required IncomeSourceType sourceType,
    required String title,
    String? employerOrSource,
    required double amount,
    required String currency,
    required IncomeStatus status,
    DateTime? receivedDate,
    String? paymentMethod,
    String? notes,
  }) async {
    final rows = await _db.query(
      '''
      INSERT INTO income_entries (
        source_type, title, employer_or_source, amount, currency,
        status, received_date, payment_method, notes
      )
      VALUES (
        @source_type, @title, @employer, @amount, @currency,
        @status, @received_date::date, @payment_method, @notes
      )
      RETURNING *
      ''',
      params: {
        'source_type': sourceType.dbValue,
        'title': title.trim(),
        'employer': employerOrSource?.trim().isEmpty == true
            ? null
            : employerOrSource?.trim(),
        'amount': amount,
        'currency': currency.toUpperCase(),
        'status': status.dbValue,
        'received_date': formatSqlDate(receivedDate ?? DateTime.now()),
        'payment_method': paymentMethod?.trim().isEmpty == true
            ? null
            : paymentMethod?.trim(),
        'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
      },
    );
    return _mapIncome(rows.first);
  }

  Future<IncomeEntry> updateIncome({
    required String id,
    required IncomeSourceType sourceType,
    required String title,
    String? employerOrSource,
    required double amount,
    required IncomeStatus status,
    required DateTime receivedDate,
    String? paymentMethod,
    String? notes,
  }) async {
    final rows = await _db.query(
      '''
      UPDATE income_entries
      SET source_type = @source_type,
          title = @title,
          employer_or_source = @employer,
          amount = @amount,
          status = @status,
          received_date = @received_date::date,
          payment_method = @payment_method,
          notes = @notes,
          updated_at = NOW()
      WHERE id = @id::uuid
      RETURNING *
      ''',
      params: {
        'id': id,
        'source_type': sourceType.dbValue,
        'title': title.trim(),
        'employer': employerOrSource?.trim().isEmpty == true
            ? null
            : employerOrSource?.trim(),
        'amount': amount,
        'status': status.dbValue,
        'received_date': formatSqlDate(receivedDate),
        'payment_method': paymentMethod?.trim().isEmpty == true
            ? null
            : paymentMethod?.trim(),
        'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
      },
    );
    return _mapIncome(rows.first);
  }

  Future<void> markIncomeReceived(String id) async {
    await _db.execute(
      '''
      UPDATE income_entries
      SET status = 'received',
          received_date = CURRENT_DATE,
          updated_at = NOW()
      WHERE id = @id::uuid
      ''',
      params: {'id': id},
    );
  }

  Future<void> deleteIncome(String id) async {
    await _db.execute(
      'DELETE FROM income_entries WHERE id = @id::uuid',
      params: {'id': id},
    );
  }
}
