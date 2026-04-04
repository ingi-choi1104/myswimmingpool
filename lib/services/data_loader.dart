import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/swimming_pool.dart';
import '../database/database_helper.dart';

class DataLoader {
  static const _prefKey = 'pools_data_version';
  static const _currentVersion = 13;

  /// 앱 최초 실행 시 번들된 JSON 데이터를 DB에 로드
  static Future<void> loadInitialDataIfNeeded() async {
    final prefs = await SharedPreferences.getInstance();
    final loadedVersion = prefs.getInt(_prefKey) ?? 0;
    if (loadedVersion >= _currentVersion) return;

    final jsonString = await rootBundle.loadString('assets/data/pools.json');
    final data = jsonDecode(jsonString) as Map<String, dynamic>;

    final pools = (data['pools'] as List<dynamic>)
        .map((m) => SwimmingPool.fromMap(m as Map<String, dynamic>))
        .toList();

    await DatabaseHelper.instance.deleteAllPools();
    await DatabaseHelper.instance.insertAll(pools);
    await prefs.setInt(_prefKey, _currentVersion);
  }
}
