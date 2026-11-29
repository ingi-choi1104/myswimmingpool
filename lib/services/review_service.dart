import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/review.dart';

class ReviewService {
  static final _collection = FirebaseFirestore.instance.collection('reviews');

  /// 특정 수영장의 리뷰 스트림 (최신순).
  /// [poolId]는 SwimmingPool.stableKey(= pools.json의 pool_id). DB의 AUTOINCREMENT
  /// id는 데이터 동기화마다 바뀌므로 절대 쓰지 않는다.
  static Stream<List<Review>> reviewsStream(String poolId) {
    return _collection
        .where('poolId', isEqualTo: poolId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => Review.fromFirestore(doc)).toList());
  }

  /// 리뷰 추가
  static Future<void> addReview({
    required String poolId,
    required String userId,
    required String userName,
    String? userPhotoUrl,
    required double rating,
    required String content,
  }) async {
    await _collection.add({
      'poolId': poolId,
      'userId': userId,
      'userName': userName,
      'userPhotoUrl': userPhotoUrl,
      'rating': rating,
      'content': content,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// 리뷰 삭제 (본인 리뷰만)
  static Future<void> deleteReview(String reviewId) async {
    await _collection.doc(reviewId).delete();
  }
}
