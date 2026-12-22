import 'database_service.dart';

DatabaseService createDatabaseService({
  required String connectionUrl,
  required bool isPooler,
}) {
  return WebUnsupportedDatabaseService();
}

class WebUnsupportedDatabaseService implements DatabaseService {
  @override
  bool get isSupported => false;

  UnsupportedError _err() => UnsupportedError(
        'Direct PostgreSQL TCP connections are not supported inside a web browser. '
        'Run this ERP on macOS, Windows, Android, or iOS — or attach an HTTP adapter '
        '(Neon Data API / backend proxy) for Flutter Web.',
      );

  @override
  Future<void> close() async {}

  @override
  Future<int> execute(String sql, {Map<String, dynamic>? params}) =>
      Future.error(_err());

  @override
  Future<Duration> ping() => Future.error(_err());

  @override
  Future<List<Map<String, dynamic>>> query(
    String sql, {
    Map<String, dynamic>? params,
  }) =>
      Future.error(_err());

  @override
  Future<T> runTx<T>(Future<T> Function(DatabaseTx tx) action) =>
      Future.error(_err());
}
