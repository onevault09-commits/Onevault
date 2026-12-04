import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/features/reminders/data/fln_notification_gateway.dart';
import 'package:onevault/features/reminders/domain/reminder_plan.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

PlannedReminder _r(LocalDate d) => PlannedReminder(
  id: 1,
  kind: ReminderKind.renewal,
  subscriptionId: 's',
  date: d,
  hour: 9,
  title: 't',
  body: 'b',
);

void main() {
  setUpAll(tzdata.initializeTimeZones);

  test('stays at 09:00 local across a daylight-saving change', () {
    final ny = tz.getLocation('America/New_York');
    // US DST ends on 2026-11-01.
    final before = reminderInstant(_r(LocalDate(2026, 10, 31)), ny);
    final after = reminderInstant(_r(LocalDate(2026, 11, 2)), ny);
    expect(before.hour, 9);
    expect(after.hour, 9);
    expect(before.timeZoneOffset, const Duration(hours: -4));
    expect(after.timeZoneOffset, const Duration(hours: -5));
  });

  test('resolves to the local wall clock of the current zone', () {
    final day = LocalDate(2026, 9, 20);
    final karachi = reminderInstant(_r(day), tz.getLocation('Asia/Karachi'));
    final london = reminderInstant(_r(day), tz.getLocation('Europe/London'));
    expect(karachi.hour, 9);
    expect(london.hour, 9);
    // Same wall clock, different instants (UTC+5 vs UTC+1).
    expect(
      london.toUtc().difference(karachi.toUtc()),
      const Duration(hours: 4),
    );
  });
}
