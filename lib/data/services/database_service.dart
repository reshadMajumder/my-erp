abstract class DatabaseTx {
  Future<List<Map<String, dynamic>>> query(
    String sql, {
    Map<String, dynamic>? params,
  });

  Future<int> execute(
    String sql, {
    Map<String, dynamic>? params,
  });
}

abstract class DatabaseService {
  bool get isSupported;

  Future<List<Map<String, dynamic>>> query(
    String sql, {
    Map<String, dynamic>? params,
  });

  Future<int> execute(
    String sql, {
    Map<String, dynamic>? params,
  });

  Future<T> runTx<T>(Future<T> Function(DatabaseTx tx) action);

  Future<Duration> ping();

  Future<void> close();
}
