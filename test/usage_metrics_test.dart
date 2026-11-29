import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:myswimmingpool/models/swimming_pool.dart';
import 'package:myswimmingpool/services/usage_metrics.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pool = SwimmingPool(poolId: 'p1', name: 'pool', address: 'street', region: '경기도', city: '부천시');
  test('metrics use facility/region categories without raw search text or user data', () async {
    SharedPreferences.setMockInitialValues({});
    final events = <Map<String, Object>>[];
    final metrics = UsageMetrics(sink: (name, params) async { events.add({'name': name, ...params}); });
    await metrics.poolViewed(pool);
    await metrics.favoriteChanged(pool, true);
    expect(events[0]['name'], 'pool_view');
    expect(events[0]['pool_id'], 'p1');
    expect(events[1]['name'], 'favorite_add');
    expect(events[0].keys, isNot(contains('address')));
    expect(events[0].keys, isNot(contains('user_id')));
  });
  test('disabled metrics do not send events and preference survives restart', () async {
    SharedPreferences.setMockInitialValues({});
    var sent = 0;
    final metrics = UsageMetrics(sink: (_, _) async { sent++; });
    await metrics.setEnabled(false);
    await metrics.poolViewed(pool);
    expect(sent, 0);
    final next = UsageMetrics(sink: (_, _) async { sent++; });
    await next.initialize();
    expect(next.enabled, isFalse);
  });
}
