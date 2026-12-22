import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/core/utils/db_parsers.dart';

void main() {
  test('parseDbDouble handles String, num, null and blank safely', () {
    expect(parseDbDouble('1250.50'), 1250.5);
    expect(parseDbDouble(42), 42.0);
    expect(parseDbDouble(99.99), 99.99);
    expect(parseDbDouble(''), 0.0);
    expect(parseDbDouble(null, 7.5), 7.5);
  });

  test('parseDbInt and parseDbBool handle Postgres text/numeric representations', () {
    expect(parseDbInt('12'), 12);
    expect(parseDbInt('15.0'), 15);
    expect(parseDbInt(null, 3), 3);
    expect(parseDbBool('t'), isTrue);
    expect(parseDbBool('TRUE'), isTrue);
    expect(parseDbBool(1), isTrue);
    expect(parseDbBool('f'), isFalse);
    expect(parseDbBool(0), isFalse);
    expect(parseDbBool(null, true), isTrue);
  });

  test('addCalendarDays and daysBetweenDateOnly handle leap years & month boundaries', () {
    final feb28 = DateTime(2024, 2, 28);
    expect(addCalendarDays(feb28, 1), DateTime(2024, 2, 29));
    expect(addCalendarDays(feb28, 2), DateTime(2024, 3, 1));
    expect(daysBetweenDateOnly(DateTime(2024, 2, 28), DateTime(2024, 3, 1)), 2);

    final nonLeap = DateTime(2026, 2, 28);
    expect(addCalendarDays(nonLeap, 1), DateTime(2026, 3, 1));
    expect(daysBetweenDateOnly(DateTime(2026, 2, 28), DateTime(2026, 3, 1)), 1);

    // Date-only ignores time-of-day
    expect(
      daysBetweenDateOnly(
        DateTime(2026, 12, 22, 23, 59),
        DateTime(2026, 12, 23, 0, 1),
      ),
      1,
    );
  });
}
