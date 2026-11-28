import 'package:flutter_test/flutter_test.dart';
import 'package:mindstack/domain/reminder_scheduler.dart';

void main() {
  test('a time later today is scheduled today', () {
    expect(
      nextReminderAt(DateTime(2026, 11, 28, 7, 30), 8 * 60),
      DateTime(2026, 11, 28, 8),
    );
  });

  test('a time already passed today is scheduled tomorrow', () {
    expect(
      nextReminderAt(DateTime(2026, 11, 28, 21), 8 * 60 + 15),
      DateTime(2026, 11, 29, 8, 15),
    );
  });

  test('exactly now is scheduled tomorrow, not immediately', () {
    expect(
      nextReminderAt(DateTime(2026, 11, 28, 8), 8 * 60),
      DateTime(2026, 11, 29, 8),
    );
  });

  test('the end of a month rolls into the next month', () {
    expect(
      nextReminderAt(DateTime(2026, 11, 30, 23, 59), 0),
      DateTime(2026, 12, 1),
    );
  });

  test('the last minute of the day is allowed', () {
    expect(
      nextReminderAt(DateTime(2026, 11, 28, 12), minutesPerDay - 1),
      DateTime(2026, 11, 28, 23, 59),
    );
  });
}
