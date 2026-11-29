import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:myswimmingpool/services/operation_catalog.dart';

class FixtureAssets extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(Uint8List.fromList(utf8.encode(
    key.contains('holidays') ? '{"years":[2026],"holidays":[]}' :
    '{"generatedAt":"2026-11-28T00:00:00+09:00","operations":[{"poolId":"p1","weekday":"일일입장","verifiedOn":"2026-11-28","informationType":"free_swim_sessions"}]}'
  )));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('bundled catalog remains available without Firebase/network', () async {
    SharedPreferences.setMockInitialValues({});
    final catalog = OperationCatalog(assets: FixtureAssets());
    await catalog.loadLocal();
    expect(catalog.operations['p1']?.hasDailyTimetable, isTrue);
    expect(catalog.calendar.covers(DateTime(2026, 11, 28)), isTrue);
    catalog.dispose();
  });
  test('older cache cannot replace newer curated bundle', () async {
    SharedPreferences.setMockInitialValues({'operation_catalog_v1': jsonEncode({
      'savedAt': '2026-11-01T00:00:00Z', 'operations': [],
    })});
    final catalog = OperationCatalog(assets: FixtureAssets());
    await catalog.loadLocal();
    expect(catalog.operations, contains('p1'));
    catalog.dispose();
  });
}
