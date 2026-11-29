import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/swimming_pool.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    _database ??= await _initDB('swimming_pools.db');
    return _database!;
  }

  Future<Database> _initDB(String fileName) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, fileName);
    return await openDatabase(
      path,
      version: 5,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE swimming_pools (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        pool_id TEXT,
        name TEXT NOT NULL,
        address TEXT NOT NULL,
        region TEXT NOT NULL,
        city TEXT NOT NULL,
        lane_length REAL,
        lane_count INTEGER,
        phone TEXT,
        website TEXT,
        notes TEXT,
        data_source TEXT NOT NULL DEFAULT '공공데이터',
        latitude REAL,
        longitude REAL,
        price_info TEXT
      )
    ''');
  }

  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
        "ALTER TABLE swimming_pools ADD COLUMN data_source TEXT NOT NULL DEFAULT '공공데이터'",
      );
    }
    if (oldVersion < 3) {
      await db.execute(
          'ALTER TABLE swimming_pools ADD COLUMN latitude REAL');
      await db.execute(
          'ALTER TABLE swimming_pools ADD COLUMN longitude REAL');
    }
    if (oldVersion < 4) {
      await db.execute(
          'ALTER TABLE swimming_pools ADD COLUMN price_info TEXT');
    }
    if (oldVersion < 5) {
      // 안정적 수영장 식별자. 값은 pools.json 재로드 시 채워진다.
      await db.execute(
          'ALTER TABLE swimming_pools ADD COLUMN pool_id TEXT');
    }
  }

  Future<int> insertPool(SwimmingPool pool) async {
    final db = await database;
    return await db.insert('swimming_pools', pool.toMap());
  }

  Future<void> deleteAllPools() async {
    final db = await database;
    await db.delete('swimming_pools');
  }

  Future<void> insertAll(List<SwimmingPool> pools) async {
    final db = await database;
    const chunkSize = 200;
    for (var i = 0; i < pools.length; i += chunkSize) {
      final chunk = pools.sublist(
          i, i + chunkSize > pools.length ? pools.length : i + chunkSize);
      final batch = db.batch();
      for (final pool in chunk) {
        batch.insert('swimming_pools', pool.toMap());
      }
      await batch.commit(noResult: true);
    }
  }

  Future<List<SwimmingPool>> getAllPools({bool missingLaneOnly = false}) async {
    final db = await database;
    final maps = await db.query(
      'swimming_pools',
      where:
          missingLaneOnly ? 'lane_length IS NULL OR lane_count IS NULL' : null,
      orderBy: 'region, name',
    );
    return maps.map(SwimmingPool.fromMap).toList();
  }

  /// 위도/경도 바운딩 박스로 1차 필터 (빠름), 앱에서 정확한 거리로 2차 필터
  Future<List<SwimmingPool>> getPoolsNearby({
    required double lat,
    required double lon,
    double radiusKm = 10.0,
    bool missingLaneOnly = false,
  }) async {
    final db = await database;
    // 1도 ≈ 111km, 바운딩 박스 여유 1.2배
    final latDelta = (radiusKm / 111.0) * 1.2;
    final lonDelta = (radiusKm / (111.0 * _cosLat(lat))) * 1.2;

    final laneWhere =
        missingLaneOnly ? ' AND (lane_length IS NULL OR lane_count IS NULL)' : '';
    final maps = await db.query(
      'swimming_pools',
      where:
          'latitude IS NOT NULL AND longitude IS NOT NULL AND latitude BETWEEN ? AND ? AND longitude BETWEEN ? AND ?$laneWhere',
      whereArgs: [lat - latDelta, lat + latDelta, lon - lonDelta, lon + lonDelta],
    );
    return maps.map(SwimmingPool.fromMap).toList();
  }

  Future<List<SwimmingPool>> searchPools(String query,
      {bool missingLaneOnly = false}) async {
    final db = await database;
    final laneWhere = missingLaneOnly
        ? ' AND (lane_length IS NULL OR lane_count IS NULL)'
        : '';
    final maps = await db.query(
      'swimming_pools',
      where:
          '(name LIKE ? OR address LIKE ? OR city LIKE ?)$laneWhere',
      whereArgs: ['%$query%', '%$query%', '%$query%'],
      orderBy: 'region, name',
    );
    return maps.map(SwimmingPool.fromMap).toList();
  }

  Future<List<SwimmingPool>> getPoolsByRegion(String region,
      {bool missingLaneOnly = false}) async {
    final db = await database;
    final laneWhere = missingLaneOnly
        ? ' AND (lane_length IS NULL OR lane_count IS NULL)'
        : '';
    final maps = await db.query(
      'swimming_pools',
      where: 'region = ?$laneWhere',
      whereArgs: [region],
      orderBy: 'name',
    );
    return maps.map(SwimmingPool.fromMap).toList();
  }

  Future<List<String>> getCitiesByRegion(String region) async {
    final db = await database;
    final maps = await db.rawQuery(
      'SELECT DISTINCT city FROM swimming_pools WHERE region = ? ORDER BY city',
      [region],
    );
    return maps.map((m) => m['city'] as String).toList();
  }

  Future<List<SwimmingPool>> getPoolsByCity(String region, String city,
      {bool missingLaneOnly = false}) async {
    final db = await database;
    final laneWhere = missingLaneOnly
        ? ' AND (lane_length IS NULL OR lane_count IS NULL)'
        : '';
    final maps = await db.query(
      'swimming_pools',
      where: 'region = ? AND city = ?$laneWhere',
      whereArgs: [region, city],
      orderBy: 'name',
    );
    return maps.map(SwimmingPool.fromMap).toList();
  }

  Future<int> updatePool(SwimmingPool pool) async {
    final db = await database;
    return await db.update(
      'swimming_pools',
      pool.toMap(),
      where: 'id = ?',
      whereArgs: [pool.id],
    );
  }

  Future<int> deletePool(int id) async {
    final db = await database;
    return await db.delete('swimming_pools',
        where: 'id = ?', whereArgs: [id]);
  }

  Future<({int total, int missingLane})> getStats() async {
    final db = await database;
    final totalResult =
        await db.rawQuery('SELECT COUNT(*) as cnt FROM swimming_pools');
    final missingResult = await db.rawQuery(
        'SELECT COUNT(*) as cnt FROM swimming_pools WHERE lane_length IS NULL OR lane_count IS NULL');
    return (
      total: totalResult.first['cnt'] as int,
      missingLane: missingResult.first['cnt'] as int,
    );
  }

  Future<void> close() async {
    final db = await database;
    db.close();
  }

  static double _cosLat(double lat) {
    const pi = 3.141592653589793;
    return (lat * pi / 180.0).abs() < pi / 2
        ? (1.0 - (lat * pi / 180.0) * (lat * pi / 180.0) / 2.0)
            .clamp(0.1, 1.0)
        : 0.1;
  }
}
