import 'dart:async';
import 'package:flutter/material.dart';
import '../models/pool_operation.dart';
import '../models/swim_schedule.dart';

/// Recomputes civil-day guidance on resume and at minute boundaries.
class OperationSummary extends StatefulWidget {
  final PoolOperation? operation;
  final KoreanHolidayCalendar calendar;
  final bool showToday;
  const OperationSummary({
    super.key,
    required this.operation,
    required this.calendar,
    this.showToday = false,
  });
  @override
  State<OperationSummary> createState() => _OperationSummaryState();
}

class _OperationSummaryState extends State<OperationSummary>
    with WidgetsBindingObserver {
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final op = widget.operation;
    final guidance =
        op?.today(DateTime.now(), widget.calendar) ?? TodayGuidance.unknown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        Text(
          op?.informationLabel ?? '정보 확인 필요',
          style: TextStyle(
            fontSize: 12,
            color: op?.hasDailyTimetable == true
                ? const Color(0xFF1565C0)
                : const Color(0xFF795548),
            fontWeight: FontWeight.w600,
          ),
        ),
        if (widget.showToday) ...[
          const SizedBox(height: 6),
          Text(guidance.label, style: const TextStyle(fontSize: 13)),
          for (final condition in op?.schedule?.entryConditions ?? <String>[])
            Text('• $condition', style: const TextStyle(fontSize: 12)),
          const Text(
            '공식 시간표 기준 · 임시 휴관·잔여 정원은 원문 확인',
            style: TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
      ],
    );
  }
}
