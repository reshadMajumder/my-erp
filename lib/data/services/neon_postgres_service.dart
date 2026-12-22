import 'package:postgres/postgres.dart';

import 'database_service.dart';

DatabaseService createDatabaseService({
  required String connectionUrl,
  required bool isPooler,
}) {
  return NeonPostgresService(
    connectionUrl: connectionUrl,
    isPooler: isPooler,
  );
}

/// Normalizes any `UndecodedBytes` returned by `package:postgres` (e.g. under
/// simple query mode or unmapped OIDs) into a safe String representation.
dynamic _decodePgValue(dynamic value) {
  if (value is UndecodedBytes) {
    if (value.isBinary && value.typeOid == 2950 && value.bytes.length == 16) {
      final hex = value.bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
          '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
          '${hex.substring(20, 32)}';
    }
    return value.asString;
  }
  return value;
}

Map<String, dynamic> _decodeRow(ResultRow row) {
  final raw = row.toColumnMap();
  return raw.map((key, value) => MapEntry(key, _decodePgValue(value)));
}

class _PostgresTx implements DatabaseTx {
  _PostgresTx(this._session);

  final TxSession _session;

  @override
  Future<List<Map<String, dynamic>>> query(
    String sql, {
    Map<String, dynamic>? params,
  }) async {
    final hasParams = params != null && params.isNotEmpty;
    final result = await _session.execute(
      hasParams ? Sql.named(sql) : sql,
      parameters: hasParams ? params : null,
      queryMode: QueryMode.extended,
    );
    return result.map(_decodeRow).toList();
  }

  @override
  Future<int> execute(
    String sql, {
    Map<String, dynamic>? params,
  }) async {
    final hasParams = params != null && params.isNotEmpty;
    final result = await _session.execute(
      hasParams ? Sql.named(sql) : sql,
      parameters: hasParams ? params : null,
      queryMode: hasParams ? QueryMode.extended : QueryMode.simple,
    );
    return result.affectedRows;
  }
}

class NeonPostgresService implements DatabaseService {
  NeonPostgresService({
    required this.connectionUrl,
    required this.isPooler,
  }) : _pool = Pool.withUrl(_normalizeConnectionUrl(connectionUrl));

  /// Strips libpq-only query params (like `channel_binding` / `uselibpqcompat`)
  /// that Dart's `package:postgres` rejects, and enforces `sslmode=require`.
  static String _normalizeConnectionUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return trimmed;
    const unsupportedParams = {
      'channel_binding',
      'uselibpqcompat',
      'gssencmode',
      'target_session_attrs',
    };
    final updatedParams = Map<String, String>.from(uri.queryParameters)
      ..removeWhere((key, _) => unsupportedParams.contains(key.toLowerCase()));
    updatedParams.putIfAbsent('sslmode', () => 'require');
    return uri.replace(queryParameters: updatedParams).toString();
  }

  final String connectionUrl;
  final bool isPooler;
  final Pool<void> _pool;

  @override
  bool get isSupported => true;

  bool _isTransient(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('connection is not open') ||
        msg.contains('closed') ||
        msg.contains('broken pipe') ||
        msg.contains('connection reset') ||
        msg.contains('timeout') ||
        msg.contains('severed') ||
        msg.contains('unexpected end of stream');
  }

  Future<T> _withRetry<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (e) {
      if (_isTransient(e)) {
        await Future<void>.delayed(const Duration(milliseconds: 600));
        return await action();
      }
      rethrow;
    }
  }

  @override
  Future<List<Map<String, dynamic>>> query(
    String sql, {
    Map<String, dynamic>? params,
  }) {
    final hasParams = params != null && params.isNotEmpty;
    return _withRetry(() async {
      final result = await _pool.execute(
        hasParams ? Sql.named(sql) : sql,
        parameters: hasParams ? params : null,
        queryMode: QueryMode.extended,
      );
      return result.map(_decodeRow).toList();
    });
  }

  @override
  Future<int> execute(
    String sql, {
    Map<String, dynamic>? params,
  }) {
    final hasParams = params != null && params.isNotEmpty;
    return _withRetry(() async {
      final result = await _pool.execute(
        hasParams ? Sql.named(sql) : sql,
        parameters: hasParams ? params : null,
        queryMode: hasParams ? QueryMode.extended : QueryMode.simple,
      );
      return result.affectedRows;
    });
  }

  @override
  Future<T> runTx<T>(Future<T> Function(DatabaseTx tx) action) {
    return _pool.runTx((session) async {
      final tx = _PostgresTx(session);
      return action(tx);
    });
  }

  @override
  Future<Duration> ping() {
    return _withRetry(() async {
      final sw = Stopwatch()..start();
      await _pool.execute('SELECT 1', queryMode: QueryMode.simple);
      sw.stop();
      return sw.elapsed;
    });
  }

  @override
  Future<void> close() async {
    await _pool.close();
  }
}
