import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/pool_operation.dart';
import 'auth_service.dart';

/// 수영장 운영 정보 읽기/제안/승인.
///
/// 저장 구조
///  - `pool_operations/{pool_id}`              : 공개되는 확정 정보 (관리자만 기록)
///  - `pool_operation_submissions/{autoId}`    : 일반 사용자의 제안 (승인 대기)
///
/// 관리자는 Firestore 규칙에서도 이메일로 검증하므로, 클라이언트 판정만으로는
/// 우회할 수 없다. (firestore.rules 의 isOwner() 참고)
class PoolOperationService {
  static const ownerEmail = 'no21kg@gmail.com';

  static final _ops = FirebaseFirestore.instance.collection('pool_operations');
  static final _subs = FirebaseFirestore.instance.collection(
    'pool_operation_submissions',
  );

  static bool get isAdmin => AuthService.currentUser?.email == ownerEmail;

  /// 특정 수영장의 확정 운영 정보 구독. 문서가 없으면 null.
  static Stream<PoolOperation?> watch(String poolId) {
    return _ops.doc(poolId).snapshots().map((doc) {
      final data = doc.data();
      if (!doc.exists || data == null) return null;
      return PoolOperation.fromMap(poolId, data);
    });
  }

  /// 운영 정보 입력.
  /// 관리자는 즉시 반영, 일반 사용자는 제안으로 접수한다.
  /// 반환값 true = 즉시 반영됨 / false = 제안 접수됨.
  static Future<bool> submit({
    required String poolId,
    required String poolName,
    required PoolOperation operation,
    required String userId,
    required String userName,
  }) async {
    if (isAdmin) {
      await _applyToPool(poolId, operation, userName);
      return true;
    }
    await _subs.add({
      ...operation.toMap(),
      'poolId': poolId,
      'poolName': poolName,
      'userId': userId,
      'userName': userName,
      'submittedByName': userName,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return false;
  }

  static Future<void> _applyToPool(
    String poolId,
    PoolOperation operation,
    String byName,
  ) async {
    await _ops.doc(poolId).set({
      ...operation.toMap(),
      'submittedByName': byName,
      'updatedAt': FieldValue.serverTimestamp(),
      // Free text edits invalidate previously verified structured guidance.
      for (final key in [
        'schedule',
        'schemaVersion',
        'verifiedOn',
        'verifiedAt',
        'sourceUrl',
        'sourceUrls',
        'sourceTitle',
        'sourceType',
        'informationType',
      ])
        key: FieldValue.delete(),
    }, SetOptions(merge: true));
  }

  // ── 관리자용 ─────────────────────────────────────────────

  /// 승인 대기 중인 제안 목록 (최신순)
  static Stream<List<PoolOperationSubmission>> pendingSubmissions() {
    return _subs
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map(PoolOperationSubmission.fromFirestore).toList());
  }

  /// 제안을 승인해 확정 정보로 반영하고 대기열에서 제거
  static Future<void> approve(PoolOperationSubmission s) async {
    await _applyToPool(s.poolId, s.operation, s.userName);
    await _subs.doc(s.id).delete();
  }

  /// 제안 거절(삭제)
  static Future<void> reject(String submissionId) async {
    await _subs.doc(submissionId).delete();
  }
}
