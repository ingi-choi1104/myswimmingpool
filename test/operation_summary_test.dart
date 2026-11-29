import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myswimmingpool/widgets/operation_summary.dart';
import 'package:myswimmingpool/models/swim_schedule.dart';
import 'package:myswimmingpool/models/pool_operation.dart';

void main() {
  testWidgets('favorites show known facility entry conditions', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OperationSummary(
      operation: PoolOperation.fromMap('p1', {'schedule': {'entryConditions': ['130cm 미만 입장 불가']}}),
      calendar: const KoreanHolidayCalendar.unknown(), showToday: true))));
    expect(find.textContaining('130cm 미만 입장 불가'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('unknown favorite is readable at narrow width and large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: OperationSummary(
                operation: null,
                calendar: KoreanHolidayCalendar.unknown(),
                showToday: true,
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('오늘 운영 여부 확인 필요'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
