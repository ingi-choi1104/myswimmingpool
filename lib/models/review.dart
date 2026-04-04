import 'package:cloud_firestore/cloud_firestore.dart';

class Review {
  final String id;
  final String poolId; // swimming_pools 테이블의 id를 문자열로
  final String userId;
  final String userName;
  final String? userPhotoUrl;
  final double rating; // 1.0 ~ 5.0
  final String content;
  final DateTime createdAt;

  const Review({
    required this.id,
    required this.poolId,
    required this.userId,
    required this.userName,
    this.userPhotoUrl,
    required this.rating,
    required this.content,
    required this.createdAt,
  });

  factory Review.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Review(
      id: doc.id,
      poolId: data['poolId'] as String,
      userId: data['userId'] as String,
      userName: data['userName'] as String,
      userPhotoUrl: data['userPhotoUrl'] as String?,
      rating: (data['rating'] as num).toDouble(),
      content: data['content'] as String,
      createdAt: (data['createdAt'] as Timestamp).toDate(),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'poolId': poolId,
      'userId': userId,
      'userName': userName,
      'userPhotoUrl': userPhotoUrl,
      'rating': rating,
      'content': content,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}
