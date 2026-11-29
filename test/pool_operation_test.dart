import 'package:flutter_test/flutter_test.dart';
import 'package:myswimmingpool/models/pool_operation.dart';

void main() {
  test('official verification date is distinct from modification date', () {
    final op = PoolOperation.fromMap('p1', {
      'weekday': '08:00~08:50', 'verifiedOn': '2026-11-01',
      'sourceUrl': 'https://example.com/pool', 'informationType': 'free_swim_sessions',
    });
    expect(op.verifiedOn, DateTime(2026, 11, 1));
    expect(op.sourceUri?.host, 'example.com');
    expect(op.hasDailyTimetable, isTrue);
  });

  test('monthly-only and facility hours cannot pass daily timetable filter', () {
    final monthly = PoolOperation.fromMap('p', {'weekday': '월회원', 'informationType': 'monthly_free_swim_partial'});
    final facility = PoolOperation.fromMap('p', {'weekday': '06:00~22:00', 'informationType': 'facility_hours'});
    expect(monthly.hasDailyTimetable, isFalse);
    expect(facility.hasDailyTimetable, isFalse);
    expect(monthly.informationLabel, '월회원 등록 필요');
  });

  test('unsafe source links are rejected', () {
    final op = PoolOperation.fromMap('p', {'sourceUrl': 'javascript:alert(1)'});
    expect(op.sourceUri, isNull);
  });
}
