import 'package:flutter_test/flutter_test.dart';
import 'package:main/utils/pickup_time.dart';

void main() {
  test('formats a DateTime without seconds or milliseconds', () {
    final date = DateTime(2026, 11, 29, 14, 35, 7, 123);
    expect(formatPickupTime(date), '2026-11-29 14:35');
  });

  test('formats a timestamp string without seconds or milliseconds', () {
    expect(formatPickupTime('2026-11-29T14:35:07.000'), '2026-11-29 14:35');
  });

  test('returns null for null input', () {
    expect(formatPickupTime(null), isNull);
  });

  test('returns null for an invalid timestamp string', () {
    expect(formatPickupTime('not a timestamp'), isNull);
  });
}
