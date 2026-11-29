import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/database_helper.dart';
import '../models/swimming_pool.dart';

/// 즐겨찾기한 수영장을 로컬(SharedPreferences)에 저장/조회.
///
/// 수영장은 [SwimmingPool.stableKey](pool_id)로 식별한다. DB의 AUTOINCREMENT
/// id는 Firebase 데이터 동기화 때마다 바뀌므로 즐겨찾기 키로 쓸 수 없다.
///
/// 앱 시작 시 [load]를 한 번 호출해 메모리 캐시를 채우면, 이후 [isFavorite]를
/// 동기적으로 조회할 수 있어 목록 그리기에서 편리하다.
class FavoritesService {
  static const _prefKey = 'favorite_pool_keys';
  static Set<String> _cache = <String>{};
  static bool _loaded = false;

  /// 앱 시작 시 1회 로드.
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _cache = (prefs.getStringList(_prefKey) ?? const <String>[]).toSet();
    } catch (_) {
      _cache = <String>{};
    }
    _loaded = true;
  }

  static bool get isLoaded => _loaded;

  static bool isFavorite(String key) => _cache.contains(key);

  static int get count => _cache.length;

  /// 옛 키가 남아 있을 때만 DB에서 수영장 목록을 읽어 이전한다.
  /// (평소 실행에서는 DB를 읽지 않도록 먼저 캐시만 확인)
  static Future<void> migrateLegacyKeysIfNeeded() async {
    if (!_cache.any((k) => k.contains('|'))) return;
    final pools = await DatabaseHelper.instance.getAllPools();
    await migrateLegacyKeys(pools);
  }

  /// pool_id 도입 전에 쓰던 '이름|주소' 형식의 키를 pool_id로 1회 이전한다.
  /// 매칭되는 수영장이 없는 옛 키(삭제된 중복 등)는 버린다.
  static Future<void> migrateLegacyKeys(List<SwimmingPool> pools) async {
    final legacy = _cache.where((k) => k.contains('|')).toList();
    if (legacy.isEmpty) return;

    final byLegacy = <String, String>{};
    for (final p in pools) {
      if (p.poolId != null) byLegacy['${p.name}|${p.address}'] = p.poolId!;
    }

    var moved = 0;
    for (final old in legacy) {
      _cache.remove(old);
      final pid = byLegacy[old];
      if (pid != null) {
        _cache.add(pid);
        moved++;
      }
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefKey, _cache.toList());
    } catch (_) {/* 저장 실패 시 다음 실행에 재시도 */}
    debugPrint('[Favorites] 옛 키 ${legacy.length}건 중 $moved건을 pool_id로 이전');
  }

  /// 즐겨찾기 토글. 토글 후 상태 반환(true = 추가됨, false = 제거됨).
  static Future<bool> toggle(String key) async {
    final added = !_cache.contains(key);
    if (added) {
      _cache.add(key);
    } else {
      _cache.remove(key);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefKey, _cache.toList());
    } catch (_) {
      // 저장 실패 시에도 메모리 캐시는 유지(다음 실행에 반영 안 될 수 있음)
    }
    return added;
  }
}
