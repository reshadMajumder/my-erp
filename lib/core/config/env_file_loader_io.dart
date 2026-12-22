import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Reads the first non-empty env value matching [keys] from bundled `.env`
/// (via `flutter_dotenv`), falling back to reading `.env` from disk.
Future<String?> loadEnvValueFromFile(List<String> keys) async {
  try {
    if (!dotenv.isInitialized) {
      await dotenv.load(fileName: '.env');
    }
    for (final key in keys) {
      final val = dotenv.env[key]?.trim();
      if (val != null && val.isNotEmpty) return val;
    }
  } catch (_) {
    // Fallback to filesystem lookup below.
  }

  try {
    final candidates = [
      File('${Directory.current.path}/.env'),
      File('.env'),
    ];
    for (final file in candidates) {
      if (await file.exists()) {
        final lines = await file.readAsLines();
        for (final rawLine in lines) {
          final line = rawLine.trim();
          if (line.isEmpty || line.startsWith('#')) continue;
          final eqIndex = line.indexOf('=');
          if (eqIndex <= 0) continue;
          final key = line.substring(0, eqIndex).trim();
          if (!keys.contains(key)) continue;
          var value = line.substring(eqIndex + 1).trim();
          if ((value.startsWith('"') && value.endsWith('"')) ||
              (value.startsWith("'") && value.endsWith("'"))) {
            value = value.substring(1, value.length - 1).trim();
          }
          if (value.isNotEmpty) return value;
        }
      }
    }
  } catch (_) {
    // Ignore file-access errors (e.g. sandboxed mobile filesystem without .env).
  }
  return null;
}

/// Reads `NEON_DATABASE_URL` from a local/bundled `.env` file.
Future<String?> loadNeonUrlFromEnvFile() =>
    loadEnvValueFromFile(const ['NEON_DATABASE_URL', 'DATABASE_URL']);
