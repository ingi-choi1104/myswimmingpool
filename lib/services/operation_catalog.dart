import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/pool_operation.dart';
import '../models/swim_schedule.dart';

/// One catalog subscription for lists/favorites, with offline source metadata.
class OperationCatalog extends ChangeNotifier {
  static final instance = OperationCatalog();
  final AssetBundle _assets;
  OperationCatalog({AssetBundle? assets}) : _assets = assets ?? rootBundle;
  static const _cacheKey = 'operation_catalog_v1';
  Map<String, PoolOperation> _operations = {};
  Map<String, PoolOperation> get operations => Map.unmodifiable(_operations);
  KoreanHolidayCalendar calendar = const KoreanHolidayCalendar.unknown();
  bool remoteUnavailable = false;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;

  void _replace(List raw) {
    _operations = {
      for (final entry in raw.whereType<Map>())
        if (entry['poolId'] is String)
          entry['poolId'] as String: PoolOperation.fromMap(
            entry['poolId'] as String,
            Map<String, dynamic>.from(entry),
          ),
    };
  }

  Future<void> loadLocal() async {
    DateTime? bundledAt;
    try {
      final bundle =
          jsonDecode(await _assets.loadString('assets/data/operations.json'))
              as Map;
      bundledAt = DateTime.tryParse(bundle['generatedAt'] as String? ?? '');
      _replace(bundle['operations'] as List? ?? []);
    } catch (e) {
      debugPrint('Operation bundle unavailable: $e');
    }
    try {
      calendar = KoreanHolidayCalendar.fromMap(
        jsonDecode(await _assets.loadString('assets/data/korean_holidays.json'))
            as Map<String, dynamic>,
      );
    } catch (e) {
      debugPrint('Holiday calendar unavailable: $e');
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = prefs.getString(_cacheKey);
      if (text != null) {
        final cache = jsonDecode(text) as Map;
        final savedAt = DateTime.tryParse(cache['savedAt'] as String? ?? '');
        if (savedAt != null &&
            (bundledAt == null || savedAt.isAfter(bundledAt))) {
          _replace(cache['operations'] as List? ?? []);
        }
      }
    } catch (e) {
      debugPrint('Operation cache unavailable: $e');
    }
    notifyListeners();
  }

  void startRemote() {
    if (_subscription != null) return;
    try {
      _subscription = FirebaseFirestore.instance
          .collection('pool_operations')
          .snapshots(includeMetadataChanges: true)
          .listen(
            (snapshot) {
              // The local bundle/cache is preferable to a possibly incomplete SDK cache.
              if (snapshot.metadata.isFromCache) return;
              _replace(
                snapshot.docs
                    .map((d) => {...d.data(), 'poolId': d.id})
                    .toList(),
              );
              remoteUnavailable = false;
              notifyListeners();
              unawaited(_saveCache());
            },
            onError: (Object e) {
              remoteUnavailable = true;
              notifyListeners();
              debugPrint('Operation sync unavailable: $e');
            },
          );
    } catch (e) {
      remoteUnavailable = true;
      notifyListeners();
    }
  }

  Future<void> _saveCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKey,
        jsonEncode({
          'savedAt': DateTime.now().toUtc().toIso8601String(),
          'operations': _operations.entries
              .map((e) => {'poolId': e.key, ...e.value.toCacheMap()})
              .toList(),
        }),
      );
    } catch (e) {
      debugPrint('Operation cache write failed: $e');
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
