import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final GoogleSignIn _googleSignIn = GoogleSignIn();
  static final _usersCollection = FirebaseFirestore.instance.collection('users');

  static User? get currentUser => _auth.currentUser;
  static bool get isSignedIn => _auth.currentUser != null;

  static Stream<User?> get authStateChanges => _auth.authStateChanges();

  static Future<User?> signInWithGoogle() async {
    final googleUser = await _googleSignIn.signIn();
    if (googleUser == null) return null;

    final googleAuth = await googleUser.authentication;
    final credential = GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );

    final userCredential = await _auth.signInWithCredential(credential);
    return userCredential.user;
  }

  /// Firestore에서 닉네임 조회. 없으면 null 반환.
  static Future<String?> getNickname() async {
    final user = currentUser;
    if (user == null) return null;
    final doc = await _usersCollection.doc(user.uid).get();
    if (doc.exists) {
      return doc.data()?['nickname'] as String?;
    }
    return null;
  }

  /// 닉네임 저장
  static Future<void> setNickname(String nickname) async {
    final user = currentUser;
    if (user == null) return;
    await _usersCollection.doc(user.uid).set({
      'nickname': nickname,
      'photoUrl': user.photoURL,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// 닉네임 등록 여부 확인
  static Future<bool> hasNickname() async {
    final nickname = await getNickname();
    return nickname != null && nickname.isNotEmpty;
  }

  static Future<void> signOut() async {
    await _googleSignIn.signOut();
    await _auth.signOut();
  }
}
