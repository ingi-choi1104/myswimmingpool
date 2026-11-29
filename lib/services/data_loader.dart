import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/swimming_pool.dart';
import '../database/database_helper.dart';

class DataLoader {
  static const _prefKey = 'pools_data_version';
  static const _currentVersion = 20;

  // Firebase(Firestore)에 저장된 원격 데이터 위치
  static const _configCollection = 'app_config';
  static const _metaDoc = 'pools_meta'; // { version: int } — 매 실행 시 조회(작음)
  static const _dataDoc = 'pools_data'; // { version: int, json: string } — 버전 갱신 시에만 조회(큼)

  /// 앱 최초 실행 시 번들된 JSON 데이터를 DB에 로드 (오프라인/최초 설치 기준선)
  static Future<void> loadInitialDataIfNeeded() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final loadedVersion = prefs.getInt(_prefKey) ?? 0;
      debugPrint('[DataLoader] saved=$loadedVersion current=$_currentVersion');
      if (loadedVersion >= _currentVersion) return;

      final jsonString = await rootBundle.loadString('assets/data/pools.json');
      await _replacePoolsFromJson(jsonString);
      await prefs.setInt(_prefKey, _currentVersion);
      debugPrint('[DataLoader] bundle load done');
    } catch (e, st) {
      debugPrint('[DataLoader] bundle ERROR: $e\n$st');
    }
  }

  /// 앱 실행 시 Firebase의 데이터 버전을 확인해서, 로컬보다 최신이면 내려받아 교체.
  /// 실패(오프라인 등) 시 조용히 무시하고 기존 로컬 데이터를 유지한다.
  static Future<void> syncFromFirebaseIfNeeded() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final localVersion = prefs.getInt(_prefKey) ?? 0;

      final firestore = FirebaseFirestore.instance;

      // 1) 작은 메타 문서로 원격 버전만 먼저 확인
      final metaSnap = await firestore
          .collection(_configCollection)
          .doc(_metaDoc)
          .get()
          .timeout(const Duration(seconds: 8));
      if (!metaSnap.exists) return;
      final remoteVersion = (metaSnap.data()?['version'] as num?)?.toInt() ?? 0;
      debugPrint('[DataLoader] firebase remote=$remoteVersion local=$localVersion');
      if (remoteVersion <= localVersion) return;

      // 2) 원격이 최신일 때만 큰 데이터 문서를 내려받는다
      final dataSnap = await firestore
          .collection(_configCollection)
          .doc(_dataDoc)
          .get()
          .timeout(const Duration(seconds: 30));
      final jsonString = dataSnap.data()?['json'] as String?;
      if (jsonString == null || jsonString.isEmpty) return;

      final count = await _replacePoolsFromJson(jsonString);
      await prefs.setInt(_prefKey, remoteVersion);
      debugPrint('[DataLoader] firebase sync done: v$remoteVersion, $count pools');
    } catch (e, st) {
      debugPrint('[DataLoader] firebase sync ERROR: $e\n$st');
    }
  }

  /// pools.json 형식의 문자열을 파싱해 로컬 DB를 통째로 교체. 로드한 개수 반환.
  static Future<int> _replacePoolsFromJson(String jsonString) async {
    final data = jsonDecode(jsonString) as Map<String, dynamic>;
    final pools = (data['pools'] as List<dynamic>)
        .map((m) => SwimmingPool.fromMap(m as Map<String, dynamic>))
        .toList();
    await DatabaseHelper.instance.deleteAllPools();
    await DatabaseHelper.instance.insertAll(pools);
    return pools.length;
  }
}
