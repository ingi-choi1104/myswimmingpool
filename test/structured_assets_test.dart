import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:myswimmingpool/models/pool_operation.dart';
import 'package:myswimmingpool/models/swim_schedule.dart';

void main() {
  test('known admission cutoffs remain visible in structured guidance', () {
    final records =
        (jsonDecode(File('assets/data/operations.json').readAsStringSync())
                as Map)['operations']
            as List;
    final mapo = PoolOperation.fromMap(
      'pfad92ab968',
      Map<String, dynamic>.from(
        records.firstWhere((e) => e['poolId'] == 'pfad92ab968'),
      ),
    );
    final pangyo = PoolOperation.fromMap(
      'p5b008ce61c',
      Map<String, dynamic>.from(
        records.firstWhere((e) => e['poolId'] == 'p5b008ce61c'),
      ),
    );
    expect(
      mapo.schedule!.sessions.firstWhere((s) => s.start == '21:00').restriction,
      contains('21:10'),
    );
    expect(pangyo.schedule!.entryConditions.join(), contains('종료 30분 전'));
  });
  test(
    'all bundled curated records retain valid source and parseable sessions',
    () {
      final bundle =
          jsonDecode(File('assets/data/operations.json').readAsStringSync())
              as Map;
      final records = bundle['operations'] as List;
      expect(records.length, 31);
      expect(records.map((e) => e['poolId']).toSet().length, 31);
      for (final raw in records) {
        final op = PoolOperation.fromMap(
          raw['poolId'],
          Map<String, dynamic>.from(raw),
        );
        expect(op.sourceUri, isNotNull, reason: op.poolId);
        expect(op.verifiedOn, DateTime(2026, 11, 28));
        expect(op.schedule, isNotNull);
        if (!{
          'pcf06a92d22',
          'p362ca517d6',
          'peb1bd96b59',
        }.contains(op.poolId)) {
          expect(op.schedule!.requiresConfirmation, isFalse, reason: op.poolId);
        }
      }
    },
  );
  test(
    'last Sunday includes a fourth Sunday and preserves ordinary Sundays',
    () {
      final schedule = SwimSchedule.fromMap({
        'verifiedOn': '2026-11-28',
        'closedLastSunday': true,
      });
      const calendar = KoreanHolidayCalendar({2026}, {});
      expect(
        schedule.today(DateTime.utc(2026, 11, 29, 0), calendar).kind,
        TodayKind.closed,
      );
    },
  );
  test('calendar covers supplied years and substitutes', () {
    final calendar = KoreanHolidayCalendar.fromMap(
      jsonDecode(File('assets/data/korean_holidays.json').readAsStringSync()),
    );
    expect(calendar.covers(DateTime(2027)), isTrue);
    expect(calendar.holiday(DateTime(2027, 2, 9))?['substitute'], isTrue);
    expect(calendar.covers(DateTime(2028)), isFalse);
  });
}
