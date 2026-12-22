import 'package:shared_preferences/shared_preferences.dart';

import 'env_file_loader.dart';

enum EnvUrlSource { none, saved, dartDefine, envFile }

class EnvConfig {
  EnvConfig({
    required this.databaseUrl,
    required this.source,
  });

  static const String _prefsKey = 'neon_database_url';
  static const String _dartDefineUrl = String.fromEnvironment('NEON_DATABASE_URL');

  String? databaseUrl;
  EnvUrlSource source;

  bool get hasUrl => databaseUrl != null && databaseUrl!.trim().isNotEmpty;

  bool get isPoolerUrl {
    final url = databaseUrl;
    if (url == null || url.isEmpty) return false;
    final uri = Uri.tryParse(url);
    return uri?.host.contains('-pooler.') ?? url.contains('-pooler.');
  }

  /// Masks the password in a PostgreSQL connection URL for safe display in UI.
  String get maskedUrl {
    final url = databaseUrl;
    if (url == null || url.isEmpty) return 'Not configured';
    try {
      final uri = Uri.parse(url);
      final userPart = uri.userInfo.contains(':')
          ? '${uri.userInfo.split(':').first}:••••••'
          : uri.userInfo;
      final portPart = uri.hasPort ? ':${uri.port}' : '';
      return '${uri.scheme}://$userPart@${uri.host}$portPart${uri.path}';
    } catch (_) {
      return 'Configured (hidden)';
    }
  }

  String get sourceLabel {
    switch (source) {
      case EnvUrlSource.saved:
        return 'Saved in app';
      case EnvUrlSource.dartDefine:
        return '--dart-define';
      case EnvUrlSource.envFile:
        return '.env file';
      case EnvUrlSource.none:
        return 'Not set';
    }
  }

  static Future<EnvConfig> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKey)?.trim();
    if (saved != null && saved.isNotEmpty) {
      return EnvConfig(databaseUrl: saved, source: EnvUrlSource.saved);
    }
    if (_dartDefineUrl.trim().isNotEmpty) {
      return EnvConfig(
        databaseUrl: _dartDefineUrl.trim(),
        source: EnvUrlSource.dartDefine,
      );
    }
    final envFileUrl = await loadNeonUrlFromEnvFile();
    if (envFileUrl != null && envFileUrl.trim().isNotEmpty) {
      return EnvConfig(
        databaseUrl: envFileUrl.trim(),
        source: EnvUrlSource.envFile,
      );
    }
    return EnvConfig(databaseUrl: null, source: EnvUrlSource.none);
  }

  Future<void> saveUrl(String url) async {
    final cleaned = url.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, cleaned);
    databaseUrl = cleaned;
    source = EnvUrlSource.saved;
  }

  Future<void> clearSavedUrl() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
    final refreshed = await EnvConfig.load();
    databaseUrl = refreshed.databaseUrl;
    source = refreshed.source;
  }

  static String? validateUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Please enter a Neon PostgreSQL connection URL.';
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        (uri.scheme != 'postgres' && uri.scheme != 'postgresql')) {
      return 'URL must start with postgresql:// or postgres://';
    }
    if (uri.host.isEmpty) {
      return 'Connection URL is missing the host name.';
    }
    if (uri.pathSegments.isEmpty || uri.pathSegments.first.isEmpty) {
      return 'Connection URL is missing the database name.';
    }
    return null;
  }
}
