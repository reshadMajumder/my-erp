import 'package:intl/intl.dart';

import 'db_parsers.dart';

const List<String> kSupportedCurrencies = [
  'USD',
  'BDT',
  'EUR',
  'GBP',
  'INR',
  'CAD',
  'AUD',
];

String currencySymbol(String code) {
  switch (code.toUpperCase()) {
    case 'USD':
      return r'$';
    case 'BDT':
      return '৳';
    case 'EUR':
      return '€';
    case 'GBP':
      return '£';
    case 'INR':
      return '₹';
    case 'CAD':
      return r'CA$';
    case 'AUD':
      return r'A$';
    default:
      return '${code.toUpperCase()} ';
  }
}

String formatCurrency(double amount, String currency, {bool compact = false}) {
  final symbol = currencySymbol(currency);
  if (compact && amount.abs() >= 1000) {
    final formatter = NumberFormat.compactCurrency(
      symbol: symbol,
      decimalDigits: amount.abs() >= 10000 ? 1 : 2,
    );
    return formatter.format(amount);
  }
  final hasCents = (amount - amount.roundToDouble()).abs() > 0.004;
  final formatter = NumberFormat.currency(
    symbol: symbol,
    decimalDigits: hasCents ? 2 : 0,
  );
  return formatter.format(amount);
}

final DateFormat _shortDateFormat = DateFormat('MMM d, yyyy');
final DateFormat _monthDayFormat = DateFormat('MMM d');
final DateFormat _monthYearFormat = DateFormat('MMM yyyy');
final DateFormat _dateTimeFormat = DateFormat('MMM d, yyyy • h:mm a');

String formatDate(DateTime date) => _shortDateFormat.format(date);
String formatMonthDay(DateTime date) => _monthDayFormat.format(date);
String formatMonthYear(DateTime date) => _monthYearFormat.format(date);
String formatDateTime(DateTime dt) => _dateTimeFormat.format(dt);

String formatCountdown(DateTime targetDate, {DateTime? now}) {
  final today = dateOnly(now ?? DateTime.now());
  final days = daysBetweenDateOnly(today, targetDate);
  if (days < 0) {
    final overdue = days.abs();
    return overdue == 1 ? 'Overdue 1d' : 'Overdue ${overdue}d';
  }
  if (days == 0) return 'Due today';
  if (days == 1) return '1 day left';
  return '$days days left';
}

String formatShortCountdown(DateTime targetDate, {DateTime? now}) {
  final today = dateOnly(now ?? DateTime.now());
  final days = daysBetweenDateOnly(today, targetDate);
  if (days < 0) return '${days.abs()}d late';
  if (days == 0) return 'Today';
  return '${days}d left';
}
