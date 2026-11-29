import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:myswimmingpool/models/pool_operation.dart';
import 'package:myswimmingpool/models/swim_schedule.dart';

void main() {
  final bundle =
      jsonDecode(File('assets/data/operations.json').readAsStringSync()) as Map;
  final records = {
    for (final row in bundle['operations'] as List)
      row['poolId'] as String: Map<String, dynamic>.from(row),
  };
  final calendar = KoreanHolidayCalendar.fromMap(
    jsonDecode(File('assets/data/korean_holidays.json').readAsStringSync()),
  );
  PoolOperation op(String id) => PoolOperation.fromMap(id, records[id]!);

  test(
    'Seoul batch covers 14 exact existing facilities with source evidence',
    () {
      final batch =
          jsonDecode(
                File(
                  'research/operations/2026-11-28-seoul/collected_operations.json',
                ).readAsStringSync(),
              )
              as List;
      expect(batch.length, 14);
      final pools = {
        for (final row
            in (jsonDecode(File('assets/data/pools.json').readAsStringSync())
                    as Map)['pools']
                as List)
          row['pool_id']: row,
      };
      for (final row in batch) {
        expect(pools[row['poolId']]['region'], '서울특별시');
        expect(pools[row['poolId']]['address'], row['poolAddress']);
        expect(op(row['poolId']).sourceUri, isNotNull);
        expect(op(row['poolId']).verifiedOn, DateTime(2026, 11, 28));
        expect(row['evidenceIds'], isNotEmpty);
      }
    },
  );
  test(
    'Jongno repair closure overrides old weekend FAQ through December 6',
    () {
      final pool = op('p02251dcb3f');
      expect(
        pool.today(DateTime.utc(2026, 11, 28, 0), calendar).kind,
        TodayKind.closed,
      );
      expect(
        pool.today(DateTime.utc(2026, 12, 5, 0), calendar).kind,
        TodayKind.closed,
      );
      expect(
        pool.today(DateTime.utc(2026, 12, 12, 0), calendar).kind,
        TodayKind.scheduled,
      );
      expect(
        pool.today(DateTime.utc(2026, 12, 25, 0), calendar).kind,
        TodayKind.closed,
      );
    },
  );
  test('Jongno Olympic December Sunday times replace legacy FAQ times', () {
    final guidance = op(
      'pa1c509f304',
    ).today(DateTime.utc(2026, 12, 6, 0), calendar);
    expect(guidance.sessions.map((s) => s.start).toList(), [
      '09:30',
      '12:00',
      '14:30',
    ]);
    expect(guidance.sessions.any((s) => s.start == '15:00'), isFalse);
  });
  test('Geumcheon winter Sundays and December repair dates are closed', () {
    final pool = op('p1f4510e09f');
    expect(
      pool.today(DateTime.utc(2026, 11, 29, 0), calendar).kind,
      TodayKind.closed,
    );
    expect(
      pool.today(DateTime.utc(2026, 12, 16, 0), calendar).kind,
      TodayKind.closed,
    );
    expect(
      pool.schedule!.sessions
          .firstWhere((s) => s.weekdays.contains(6) && s.start == '08:00')
          .access,
      'monthly',
    );
  });
  test('Jamsil suspended programs never advertise old daily entry', () {
    final pool = op('p4e72111742');
    expect(pool.hasDailyTimetable, isFalse);
    expect(
      pool.today(DateTime.utc(2026, 11, 30, 0), calendar).kind,
      TodayKind.closed,
    );
  });
  test(
    'Eunpyeong Sunday is the fourth Sunday, not stale second-Sunday data',
    () {
      final pool = op('pa7a9acd908');
      expect(
        pool.today(DateTime.utc(2026, 12, 13, 0), calendar).kind,
        TodayKind.closed,
      );
      expect(
        pool.today(DateTime.utc(2026, 12, 27, 0), calendar).kind,
        TodayKind.scheduled,
      );
    },
  );
  test(
    'Seodaemun ended weekday daily entry and Nowon uncertain cleaning day stay unconfirmed',
    () {
      expect(
        op('p362ca517d6').today(DateTime.utc(2026, 11, 30, 0), calendar).kind,
        TodayKind.confirmation,
      );
      expect(
        op('peb1bd96b59').today(DateTime.utc(2026, 11, 30, 0), calendar).kind,
        TodayKind.confirmation,
      );
    },
  );
}
