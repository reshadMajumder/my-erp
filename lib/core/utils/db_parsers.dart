import 'package:intl/intl.dart';

/// Defensive parsing helpers for values returned by PostgreSQL (`package:postgres`),
/// where NUMERIC can arrive as String or num, and DATE/TIMESTAMPTZ as DateTime or String.
double parseDbDouble(dynamic value, [double fallback = 0.0]) {
  if (value == null) return fallback;
  if (value is double) return value;
  if (value is int) return value.toDouble();
  if (value is num) return value.toDouble();
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return fallback;
    return double.tryParse(trimmed) ?? fallback;
  }
  return fallback;
}

int parseDbInt(dynamic value, [int fallback = 0]) {
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return fallback;
    return int.tryParse(trimmed) ?? double.tryParse(trimmed)?.toInt() ?? fallback;
  }
  return fallback;
}

bool parseDbBool(dynamic value, [bool fallback = false]) {
  if (value == null) return fallback;
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final lower = value.trim().toLowerCase();
    if (lower == 'true' || lower == 't' || lower == '1' || lower == 'yes') {
      return true;
    }
    if (lower == 'false' || lower == 'f' || lower == '0' || lower == 'no') {
      return false;
    }
  }
  return fallback;
}

String parseDbString(dynamic value, [String fallback = '']) {
  if (value == null) return fallback;
  return value.toString();
}

String? parseDbNullableString(dynamic value) {
  if (value == null) return null;
  final s = value.toString();
  return s.isEmpty ? null : s;
}

/// Normalizes a DB date value to a local date-only DateTime (00:00:00).
DateTime parseDbDate(dynamic value, [DateTime? fallback]) {
  final parsed = parseDbNullableDate(value);
  if (parsed != null) return parsed;
  final fb = fallback ?? DateTime.now();
  return DateTime(fb.year, fb.month, fb.day);
}

DateTime? parseDbNullableDate(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) {
    return DateTime(value.year, value.month, value.day);
  }
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final dt = DateTime.tryParse(trimmed);
    if (dt == null) return null;
    return DateTime(dt.year, dt.month, dt.day);
  }
  return null;
}

DateTime parseDbDateTime(dynamic value, [DateTime? fallback]) {
  return parseDbNullableDateTime(value) ?? fallback ?? DateTime.now();
}

DateTime? parseDbNullableDateTime(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value.toLocal();
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    return DateTime.tryParse(trimmed)?.toLocal();
  }
  return null;
}

final DateFormat _sqlDateFormat = DateFormat('yyyy-MM-dd');

String formatSqlDate(DateTime date) =>
    _sqlDateFormat.format(DateTime(date.year, date.month, date.day));

DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

/// DST-safe calendar-day addition (avoids 23h/25h Duration(days:) bugs).
DateTime addCalendarDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

int daysBetweenDateOnly(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return b.difference(a).inDays;
}
