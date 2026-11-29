import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/swimming_pool.dart';
import 'auth_service.dart';

class OperationReportService {
  static const reasons = <String, String>{
    'hours': '운영 시간이 달라요',
    'closed': '휴관일이 달라요',
    'access': '일일입장·이용 조건이 달라요',
    'source': '공식 링크가 열리지 않아요',
  };
  static CollectionReference<Map<String, dynamic>> get _reports =>
      FirebaseFirestore.instance.collection('pool_operation_reports');
  static Future<void> submit(SwimmingPool pool, String reason) async {
    final user = AuthService.currentUser;
    if (user == null || !reasons.containsKey(reason)) {
      throw StateError('로그인과 신고 유형을 확인해주세요.');
    }
    await _reports.add({
      'poolId': pool.stableKey,
      'poolName': pool.name,
      'userId': user.uid,
      'reason': reason,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> pending() =>
      _reports.where('status', isEqualTo: 'pending').snapshots();
  static Future<void> resolve(String id) => _reports.doc(id).update({
    'status': 'resolved',
    'resolvedAt': FieldValue.serverTimestamp(),
  });
}
