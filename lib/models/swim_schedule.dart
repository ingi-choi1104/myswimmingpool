/// Dates and session times in this model are Korean civil dates/times.
DateTime koreaNow(DateTime instant) =>
    instant.toUtc().add(const Duration(hours: 9));
String dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
DateTime? readDate(Object? value) {
  if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    return null;
  }
  final d = DateTime.tryParse(value);
  return d != null && dateKey(d) == value ? d : null;
}

DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

class KoreanHolidayCalendar {
  final Set<int> years;
  final Map<String, Map<String, dynamic>> holidays;
  const KoreanHolidayCalendar(this.years, this.holidays);
  const KoreanHolidayCalendar.unknown() : years = const {}, holidays = const {};

  factory KoreanHolidayCalendar.fromMap(Map<String, dynamic> data) {
    return KoreanHolidayCalendar(
      (data['years'] as List? ?? []).whereType<int>().toSet(),
      {
        for (final h in (data['holidays'] as List? ?? []).whereType<Map>())
          if (readDate(h['date']) != null)
            h['date'] as String: Map<String, dynamic>.from(h),
      },
    );
  }
  bool covers(DateTime date) => years.contains(date.year);
  Map<String, dynamic>? holiday(DateTime date) => holidays[dateKey(date)];
}

enum TodayKind { scheduled, closed, confirmation, membershipOnly, finished }

class TodayGuidance {
  final TodayKind kind;
  final String label;
  final List<SwimSession> sessions;
  const TodayGuidance(this.kind, this.label, [this.sessions = const []]);
  static const unknown = TodayGuidance(
    TodayKind.confirmation,
    '오늘 운영 여부 확인 필요',
  );
}

class SwimSession {
  final List<int> weekdays;
  final String start;
  final String end;
  final String access;
  final String? restriction;
  final DateTime? validFrom;
  final DateTime? validUntil;
  const SwimSession({
    required this.weekdays,
    required this.start,
    required this.end,
    required this.access,
    this.restriction,
    this.validFrom,
    this.validUntil,
  });

  static int? minutes(Object? text) {
    if (text is! String || !RegExp(r'^\d{2}:\d{2}$').hasMatch(text)) {
      return null;
    }
    final parts = text.split(':').map(int.parse).toList();
    if (parts[0] > 23 || parts[1] > 59) return null;
    return parts[0] * 60 + parts[1];
  }

  static SwimSession? parse(Map data) {
    final start = minutes(data['start']);
    final end = minutes(data['end']);
    final days = (data['weekdays'] is List ? data['weekdays'] as List : const []).whereType<int>().toList();
    final access = data['access'];
    if (start == null ||
        end == null ||
        start >= end ||
        days.isEmpty ||
        days.any((d) => d < 1 || d > 7) ||
        !['daily', 'monthly'].contains(access)) {
      return null;
    }
    final from = readDate(data['validFrom']);
    final until = readDate(data['validUntil']);
    if ((data['validFrom'] != null && from == null) ||
        (data['validUntil'] != null && until == null) ||
        (from != null && until != null && until.isBefore(from))) {
      return null;
    }
    return SwimSession(
      weekdays: days,
      start: data['start'] as String,
      end: data['end'] as String,
      access: access as String,
      restriction: data['restriction'] is String ? data['restriction'] as String : null,
      validFrom: from,
      validUntil: until,
    );
  }

  bool applies(DateTime date, {bool holiday = false}) =>
      (holiday || weekdays.contains(date.weekday)) &&
      (validFrom == null || !_day(date).isBefore(_day(validFrom!))) &&
      (validUntil == null || !_day(date).isAfter(_day(validUntil!)));
  String get label =>
      '$start~$end${restriction == null || restriction!.isEmpty ? '' : ' · $restriction'}';
}

class SwimSchedule {
  final DateTime? verifiedOn;
  final DateTime? validFrom;
  final DateTime? validUntil;
  final List<SwimSession> sessions;
  final List<SwimSession> holidaySessions;
  final List<int> closedWeekdays;
  final List<int> closedSundayOrdinals;
  final List<String> closedDates;
  final List<String> closedHolidayTags;
  final String holidayPolicy;
  final bool requiresConfirmation;
  final bool closedLastSunday;
  final List<String> entryConditions;
  const SwimSchedule({
    this.verifiedOn,
    this.validFrom,
    this.validUntil,
    this.sessions = const [],
    this.holidaySessions = const [],
    this.closedWeekdays = const [],
    this.closedSundayOrdinals = const [],
    this.closedDates = const [],
    this.closedHolidayTags = const [],
    this.holidayPolicy = 'unknown',
    this.requiresConfirmation = false,
    this.closedLastSunday = false,
    this.entryConditions = const [],
  });

  factory SwimSchedule.fromMap(Map<String, dynamic> data) {
    var invalid = false;
    List<SwimSession> parseSessions(Object? raw) {
      if (raw == null) return [];
      if (raw is! List) {
        invalid = true;
        return [];
      }
      final result = <SwimSession>[];
      for (final item in raw) {
        final parsed = item is Map ? SwimSession.parse(item) : null;
        if (parsed == null) {
          invalid = true;
        } else {
          result.add(parsed);
        }
      }
      return result;
    }

    final sessions = parseSessions(data['sessions']);
    final holidays = parseSessions(data['holidaySessions']);
    for (final key in ['closedWeekdays', 'closedSundayOrdinals', 'closedDates', 'closedHolidayTags', 'entryConditions']) {
      final raw = data[key];
      if (raw == null) continue;
      if (raw is! List) { invalid = true; continue; }
      for (final value in raw) {
        if (key == 'closedWeekdays' || key == 'closedSundayOrdinals') {
          if (value is! int || value < 1 || value > (key == 'closedWeekdays' ? 7 : 5)) invalid = true;
        } else if (value is! String || value.isEmpty || (key == 'closedDates' && readDate(value) == null)) {
          invalid = true;
        }
      }
    }
    for (final key in ['closedLastSunday', 'requiresConfirmation']) {
      if (data[key] != null && data[key] is! bool) invalid = true;
    }
    if (data['holidayPolicy'] != null && !['unknown', 'closed', 'sessions'].contains(data['holidayPolicy'])) invalid = true;
    final from = readDate(data['validFrom']);
    final until = readDate(data['validUntil']);
    if (from != null && until != null && until.isBefore(from)) invalid = true;
    for (final key in ['verifiedOn', 'validFrom', 'validUntil']) {
      if (data[key] != null && readDate(data[key]) == null) invalid = true;
    }
    return SwimSchedule(
      verifiedOn: readDate(data['verifiedOn']),
      validFrom: readDate(data['validFrom']),
      validUntil: readDate(data['validUntil']),
      sessions: sessions,
      holidaySessions: holidays,
      closedWeekdays: (data['closedWeekdays'] is List ? data['closedWeekdays'] as List : const [])
          .whereType<int>()
          .toList(),
      closedSundayOrdinals: (data['closedSundayOrdinals'] is List ? data['closedSundayOrdinals'] as List : const [])
          .whereType<int>()
          .toList(),
      closedDates: (data['closedDates'] is List ? data['closedDates'] as List : const [])
          .whereType<String>()
          .toList(),
      closedHolidayTags: (data['closedHolidayTags'] is List ? data['closedHolidayTags'] as List : const [])
          .whereType<String>()
          .toList(),
      holidayPolicy: data['holidayPolicy'] is String ? data['holidayPolicy'] as String : 'unknown',
      requiresConfirmation: invalid || data['requiresConfirmation'] == true,
      closedLastSunday: data['closedLastSunday'] == true,
      entryConditions:
          (data['entryConditions'] is List
                  ? data['entryConditions'] as List
                  : const [])
              .whereType<String>()
              .toList(),
    );
  }

  bool isFresh(DateTime date) {
    final verified = verifiedOn;
    if (verified == null) return false;
    final age = _day(date).difference(_day(verified)).inDays;
    return age >= 0 &&
        age <= 30 &&
        (validFrom == null || !_day(date).isBefore(_day(validFrom!))) &&
        (validUntil == null || !_day(date).isAfter(_day(validUntil!)));
  }

  TodayGuidance today(DateTime instant, KoreanHolidayCalendar calendar) {
    final now = koreaNow(instant);
    if (requiresConfirmation || !isFresh(now)) return TodayGuidance.unknown;
    if (closedDates.contains(dateKey(now)) ||
        closedWeekdays.contains(now.weekday) ||
        (closedLastSunday &&
            now.weekday == DateTime.sunday &&
            DateTime.utc(now.year, now.month, now.day + 7).month !=
                now.month) ||
        (now.weekday == DateTime.sunday &&
            closedSundayOrdinals.contains((now.day - 1) ~/ 7 + 1))) {
      return const TodayGuidance(TodayKind.closed, '오늘 정기·지정 휴관');
    }
    if (!calendar.covers(now)) return TodayGuidance.unknown;
    final holiday = calendar.holiday(now);
    List<SwimSession> candidates;
    if (holiday != null) {
      if (holidayPolicy == 'closed' ||
          closedHolidayTags.contains(holiday['tag']) ||
          (holiday['substitute'] == true &&
              closedHolidayTags.contains('substitute'))) {
        return TodayGuidance(TodayKind.closed, '오늘 ${holiday['name']} 휴관');
      }
      if (holidayPolicy != 'sessions') {
        return const TodayGuidance(TodayKind.confirmation, '공휴일 운영 여부 확인 필요');
      }
      candidates = holidaySessions
          .where((s) => s.applies(now, holiday: true))
          .toList();
    } else {
      candidates = sessions.where((s) => s.applies(now)).toList();
    }
    final daily = candidates.where((s) => s.access == 'daily').toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    if (daily.isEmpty) {
      if (candidates.any((s) => s.access == 'monthly')) {
        return const TodayGuidance(
          TodayKind.membershipOnly,
          '월회원 등록 필요 · 일일입장 별도 확인',
        );
      }
      return const TodayGuidance(TodayKind.confirmation, '오늘 일일입장 회차 확인 필요');
    }
    final remaining = daily
        .where((s) => SwimSession.minutes(s.end)! > now.hour * 60 + now.minute)
        .toList();
    if (remaining.isEmpty) {
      return const TodayGuidance(TodayKind.finished, '오늘 자유수영 회차 종료');
    }
    return TodayGuidance(
      TodayKind.scheduled,
      '자유수영 예정 ${remaining.map((s) => s.label).join(' / ')}',
      remaining,
    );
  }
}
