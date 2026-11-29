import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/swimming_pool.dart';

typedef MetricsSink =
    Future<void> Function(String name, Map<String, Object> parameters);

class UsageMetrics {
  static final instance = UsageMetrics();
  static const _key = 'usage_metrics_enabled';
  final MetricsSink? _sink;
  bool enabled = true;
  UsageMetrics({MetricsSink? sink}) : _sink = sink;

  Future<void> initialize() async {
    try {
      enabled = (await SharedPreferences.getInstance()).getBool(_key) ?? true;
    } catch (_) {
      enabled = false;
    }
    if (_sink == null) {
      try {
        await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(enabled);
      } catch (e) {
        debugPrint('Analytics unavailable: $e');
      }
    }
  }

  Future<void> setEnabled(bool value) async {
    enabled = value;
    await (await SharedPreferences.getInstance()).setBool(_key, value);
    if (_sink == null) {
      try {
        await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(value);
      } catch (e) {
        debugPrint('Analytics unavailable: $e');
      }
    }
  }

  Future<void> _record(String name, Map<String, Object> params) async {
    if (!enabled) return;
    try {
      if (_sink != null) {
        await _sink(name, params);
      } else {
        await FirebaseAnalytics.instance.logEvent(
          name: name,
          parameters: params,
        );
      }
    } catch (e) {
      debugPrint('Analytics event unavailable: $e');
    }
  }

  Map<String, Object> _pool(SwimmingPool p) => {
    'pool_id': p.stableKey,
    'region': p.region,
    'city': p.city,
  };
  Future<void> poolViewed(SwimmingPool p) => _record('pool_view', _pool(p));
  Future<void> favoriteChanged(SwimmingPool p, bool added) =>
      _record(added ? 'favorite_add' : 'favorite_remove', _pool(p));
  Future<void> regionSelected(
    String region,
    String? city, {
    String source = 'filter',
  }) => _record('region_select', {
    'region': region,
    'city': ?city,
    'source': source,
  });
  Future<void> sourceOpened(SwimmingPool p) =>
      _record('official_source_open', _pool(p));
  Future<void> reportSubmitted(SwimmingPool p, String reason) =>
      _record('operation_report', {..._pool(p), 'reason': reason});
}
