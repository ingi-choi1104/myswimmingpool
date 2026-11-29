import 'package:cloud_firestore/cloud_firestore.dart';
import 'swim_schedule.dart';

/// 수영장 운영 정보(운영시간·휴관일).
///
/// 기본 수영장 데이터(pools.json → app_config/pools_data)와 **분리해서**
/// `pool_operations/{pool_id}` 문서로 저장한다. 덕분에
///  - 기본 데이터를 재수집/재발행해도 운영 정보가 보존되고
///  - 수영장 한 곳의 시간만 바꿀 때 전체 데이터를 재발행하지 않아도 된다.
class PoolOperation {
  final String poolId;
  final String? weekday; // 평일
  final String? saturday; // 토요일
  final String? sunday; // 일요일
  final String? holiday; // 공휴일
  final String? closedDays; // 휴관일
  final DateTime? updatedAt;
  final String? submittedByName;
  final DateTime? verifiedOn;
  final String? sourceUrl;
  final String? sourceTitle;
  final String? informationType;
  final SwimSchedule? schedule;
  final Map<String, dynamic>? scheduleData;

  const PoolOperation({
    required this.poolId,
    this.weekday,
    this.saturday,
    this.sunday,
    this.holiday,
    this.closedDays,
    this.updatedAt,
    this.submittedByName,
    this.verifiedOn,
    this.sourceUrl,
    this.sourceTitle,
    this.informationType,
    this.schedule,
    this.scheduleData,
  });

  static String? _s(Object? v) {
    final t = v is String ? v.trim() : null;
    return (t == null || t.isEmpty) ? null : t;
  }

  factory PoolOperation.fromMap(String poolId, Map<String, dynamic> m) {
    return PoolOperation(
      poolId: poolId,
      weekday: _s(m['weekday']),
      saturday: _s(m['saturday']),
      sunday: _s(m['sunday']),
      holiday: _s(m['holiday']),
      closedDays: _s(m['closedDays']),
      updatedAt: m['updatedAt'] is Timestamp
          ? (m['updatedAt'] as Timestamp).toDate()
          : m['updatedAt'] is String
          ? DateTime.tryParse(m['updatedAt'] as String)
          : null,
      submittedByName: _s(m['submittedByName']),
      verifiedOn: readDate(m['verifiedOn']),
      sourceUrl: _s(m['sourceUrl']),
      sourceTitle: _s(m['sourceTitle']),
      informationType: _s(m['informationType']),
      scheduleData: m['schedule'] is Map
          ? Map<String, dynamic>.from(m['schedule'] as Map)
          : null,
      schedule: m['schedule'] is Map
          ? SwimSchedule.fromMap(
              Map<String, dynamic>.from(m['schedule'] as Map),
            )
          : null,
    );
  }

  Map<String, dynamic> toMap() => {
    'weekday': weekday,
    'saturday': saturday,
    'sunday': sunday,
    'holiday': holiday,
    'closedDays': closedDays,
    'submittedByName': submittedByName,
  };

  bool get hasAnyInfo =>
      weekday != null ||
      saturday != null ||
      sunday != null ||
      holiday != null ||
      closedDays != null;

  Uri? get sourceUri {
    final uri = Uri.tryParse(sourceUrl ?? '');
    return uri != null &&
            ['http', 'https'].contains(uri.scheme) &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty
        ? uri
        : null;
  }

  bool get hasDailyTimetable =>
      schedule?.sessions.any((s) => s.access == 'daily') == true ||
      (schedule == null && informationType == 'free_swim_sessions');

  bool get isMembershipOnly =>
      !hasDailyTimetable &&
      (schedule?.sessions.any((s) => s.access == 'monthly') == true ||
          informationType == 'monthly_free_swim_partial');

  String get informationLabel => hasDailyTimetable
      ? '자유수영 시간표 확인'
      : isMembershipOnly
      ? '월회원 등록 필요'
      : hasAnyInfo && informationType != null
      ? '운영시간 확인'
      : '정보 확인 필요';

  TodayGuidance today(DateTime instant, KoreanHolidayCalendar calendar) =>
      schedule?.today(instant, calendar) ?? TodayGuidance.unknown;

  Map<String, dynamic> toCacheMap() => {
    ...toMap(),
    'updatedAt': updatedAt?.toIso8601String(),
    'verifiedOn': verifiedOn == null ? null : dateKey(verifiedOn!),
    'sourceUrl': sourceUrl,
    'sourceTitle': sourceTitle,
    'informationType': informationType,
    if (scheduleData != null) 'schedule': scheduleData,
  };

  /// 운영시간 항목만 (라벨, 값) 목록으로. 값이 없는 항목은 제외.
  List<(String, String)> get hourRows => [
    if (weekday != null) ('평일', weekday!),
    if (saturday != null) ('토요일', saturday!),
    if (sunday != null) ('일요일', sunday!),
    if (holiday != null) ('공휴일', holiday!),
  ];

  /// "오늘 갱신" / "3일 전" / "2개월 전" 처럼 정보의 신선도를 표시.
  String? get freshnessLabel {
    final t = updatedAt;
    if (t == null) return null;
    final days = DateTime.now().difference(t).inDays;
    if (days <= 0) return '오늘 갱신';
    if (days < 7) return '$days일 전';
    if (days < 30) return '${days ~/ 7}주 전';
    if (days < 365) return '${days ~/ 30}개월 전';
    return '${days ~/ 365}년 전';
  }

  /// 6개월이 지난 정보는 재확인이 필요함을 표시
  bool get isStale {
    final t = updatedAt;
    return t != null && DateTime.now().difference(t).inDays > 180;
  }
}

/// 일반 사용자가 올린 운영 정보 제안(관리자 승인 대기).
class PoolOperationSubmission {
  final String id;
  final String poolId;
  final String poolName;
  final PoolOperation operation;
  final String userId;
  final String userName;
  final DateTime? createdAt;

  const PoolOperationSubmission({
    required this.id,
    required this.poolId,
    required this.poolName,
    required this.operation,
    required this.userId,
    required this.userName,
    this.createdAt,
  });

  factory PoolOperationSubmission.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    return PoolOperationSubmission(
      id: doc.id,
      poolId: (d['poolId'] as String?) ?? '',
      poolName: (d['poolName'] as String?) ?? '(이름 없음)',
      operation: PoolOperation.fromMap((d['poolId'] as String?) ?? '', d),
      userId: (d['userId'] as String?) ?? '',
      userName: (d['userName'] as String?) ?? '',
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}
