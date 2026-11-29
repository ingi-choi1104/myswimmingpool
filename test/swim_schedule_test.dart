import 'package:flutter_test/flutter_test.dart';
import 'package:myswimmingpool/models/swim_schedule.dart';

Map<String, dynamic> fixture([Map<String, dynamic> changes = const {}]) => {
  'verifiedOn': '2026-11-01',
  'holidayPolicy': 'closed',
  'closedSundayOrdinals': [2, 4],
  'sessions': [
    {'weekdays': [1, 2, 3, 4, 5, 6, 7], 'start': '09:00', 'end': '10:50', 'access': 'daily'},
  ],
  ...changes,
};

void main() {
  test('malformed closure and restriction data require confirmation', () {
    for (final invalid in [
      {'closedWeekdays': ['1']}, {'closedSundayOrdinals': ['5']},
      {'closedWeekdays': 1}, {'closedDates': ['bad-date']},
      {'closedSundayOrdinals': [6]}, {'closedLastSunday': 'true'},
      {'closedHolidayTags': [false]}, {'entryConditions': [123]},
    ]) {
      final schedule = SwimSchedule.fromMap(fixture(invalid));
      expect(schedule.today(DateTime.utc(2026, 11, 2, 0), const KoreanHolidayCalendar({2026}, {})).kind,
        TodayKind.confirmation, reason: invalid.toString());
    }
  });
  final calendar = KoreanHolidayCalendar.fromMap({
    'years': [2026],
    'holidays': [
      {'date': '2026-12-25', 'name': '기독탄신일', 'tag': 'christmas'},
    ],
  });

  test('Korea date determines Sunday closure even when UTC is Saturday', () {
    final s = SwimSchedule.fromMap(fixture());
    final result = s.today(DateTime.utc(2026, 11, 7, 16), calendar);
    expect(result.kind, TodayKind.closed);
  });

  test('fifth Sunday is not accidentally treated as fourth Sunday', () {
    final s = SwimSchedule.fromMap(fixture());
    expect(s.today(DateTime.utc(2026, 11, 28, 23), calendar).kind, TodayKind.scheduled);
  });

  test('public holiday closure overrides ordinary weekday sessions', () {
    final s = SwimSchedule.fromMap(fixture({'verifiedOn': '2026-12-01'}));
    expect(s.today(DateTime.utc(2026, 12, 25, 0), calendar).kind, TodayKind.closed);
  });

  test('unknown holiday policy never falls back to weekday opening', () {
    final s = SwimSchedule.fromMap(fixture({'verifiedOn': '2026-12-01', 'holidayPolicy': 'unknown'}));
    expect(s.today(DateTime.utc(2026, 12, 25, 0), calendar).kind, TodayKind.confirmation);
  });

  test('monthly membership does not become daily entry', () {
    final s = SwimSchedule.fromMap(fixture({'sessions': [
      {'weekdays': [6], 'start': '09:00', 'end': '10:50', 'access': 'monthly'},
    ]}));
    expect(s.today(DateTime.utc(2026, 11, 28, 0), calendar).kind, TodayKind.membershipOnly);
  });

  test('entry restriction remains visible in today guidance', () {
    final s = SwimSchedule.fromMap(fixture({'sessions': [
      {'weekdays': [6], 'start': '09:00', 'end': '10:50', 'access': 'daily', 'restriction': '여성 전용'},
    ]}));
    expect(s.today(DateTime.utc(2026, 11, 28, 0), calendar).label, contains('여성 전용'));
  });

  test('expired temporary session is not advertised', () {
    final s = SwimSchedule.fromMap(fixture({'sessions': [
      {'weekdays': [6], 'start': '09:00', 'end': '10:50', 'access': 'daily', 'validUntil': '2026-11-27'},
    ]}));
    expect(s.today(DateTime.utc(2026, 11, 28, 0), calendar).kind, TodayKind.confirmation);
  });

  test('expired source and unsupported calendar year require confirmation', () {
    final stale = SwimSchedule.fromMap(fixture({'verifiedOn': '2026-09-01'}));
    expect(stale.today(DateTime.utc(2026, 11, 28), calendar).kind, TodayKind.confirmation);
    final future = SwimSchedule.fromMap(fixture({'verifiedOn': '2027-01-01'}));
    expect(future.today(DateTime.utc(2027, 1, 2), calendar).kind, TodayKind.confirmation);
  });

  test('invalid session data cannot create positive guidance', () {
    final s = SwimSchedule.fromMap(fixture({'sessions': [
      {'weekdays': [6], 'start': '25:00', 'end': '10:50', 'access': 'daily'},
    ]}));
    expect(s.today(DateTime.utc(2026, 11, 28), calendar).kind, TodayKind.confirmation);
  });

  test('finished sessions say finished rather than closed', () {
    final s = SwimSchedule.fromMap(fixture());
    expect(s.today(DateTime.utc(2026, 11, 28, 3), calendar).kind, TodayKind.finished);
  });
}
