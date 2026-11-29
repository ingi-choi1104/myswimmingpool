import 'dart:math';

class SwimmingPool {
  final int? id;
  /// pools.json에서 부여한 안정적 식별자(주소 기반 해시). 데이터 재수집·동기화에도 유지된다.
  final String? poolId;
  final String name;
  final String address;
  final String region; // 시/도
  final String city; // 시/군/구
  final double? laneLength;
  final int? laneCount;
  final String? phone;
  final String? website;
  final String? notes;
  final String dataSource; // '공공데이터', '사용자입력'
  final double? latitude;
  final double? longitude;
  final String? priceInfo; // 이용요금 (네이버 수집, 실제와 다를 수 있음)

  // 거리 표시용 (DB에 저장 안 함, 조회 시 계산)
  final double? distanceKm;

  const SwimmingPool({
    this.id,
    this.poolId,
    required this.name,
    required this.address,
    required this.region,
    required this.city,
    this.laneLength,
    this.laneCount,
    this.phone,
    this.website,
    this.notes,
    this.dataSource = '공공데이터',
    this.latitude,
    this.longitude,
    this.priceInfo,
    this.distanceKm,
  });

  bool get hasLaneInfo => laneLength != null && laneCount != null;
  bool get hasCoordinates => latitude != null && longitude != null;

  /// 수영장별 데이터(즐겨찾기·리뷰·운영정보)를 식별하는 안정적 키.
  ///
  /// DB의 id는 Firebase 동기화(deleteAll+insertAll)마다 재발급되어 바뀌므로 쓸 수 없다.
  /// pools.json에 심어둔 [poolId]를 우선 사용하고, 없으면 이름+주소로 대체한다.
  String get stableKey => poolId ?? '$name|$address';

  /// Haversine 공식으로 두 좌표 간 거리(km) 계산
  double? distanceTo(double lat, double lon) {
    if (!hasCoordinates) return null;
    const r = 6371.0;
    final dLat = _toRad(lat - latitude!);
    final dLon = _toRad(lon - longitude!);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRad(latitude!)) * cos(_toRad(lat)) *
            sin(dLon / 2) * sin(dLon / 2);
    return r * 2 * atan2(sqrt(a), sqrt(1 - a));
  }

  static double _toRad(double deg) => deg * pi / 180;

  SwimmingPool withDistance(double km) =>
      copyWith(distanceKm: km);

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'pool_id': poolId,
      'name': name,
      'address': address,
      'region': region,
      'city': city,
      'lane_length': laneLength,
      'lane_count': laneCount,
      'phone': phone,
      'website': website,
      'notes': notes,
      'data_source': dataSource,
      'latitude': latitude,
      'longitude': longitude,
      'price_info': priceInfo,
    };
  }

  factory SwimmingPool.fromMap(Map<String, dynamic> map) {
    return SwimmingPool(
      id: map['id'] as int?,
      poolId: map['pool_id'] as String?,
      name: map['name'] as String,
      address: map['address'] as String,
      region: map['region'] as String,
      city: map['city'] as String,
      laneLength: map['lane_length'] != null
          ? (map['lane_length'] as num).toDouble()
          : null,
      laneCount: map['lane_count'] as int?,
      phone: map['phone'] as String?,
      website: map['website'] as String?,
      notes: map['notes'] as String?,
      dataSource: (map['data_source'] as String?) ?? '공공데이터',
      latitude: map['latitude'] != null
          ? (map['latitude'] as num).toDouble()
          : null,
      longitude: map['longitude'] != null
          ? (map['longitude'] as num).toDouble()
          : null,
      priceInfo: map['price_info'] as String?,
    );
  }

  SwimmingPool copyWith({
    int? id,
    String? poolId,
    String? name,
    String? address,
    String? region,
    String? city,
    Object? laneLength = _sentinel,
    Object? laneCount = _sentinel,
    Object? phone = _sentinel,
    Object? website = _sentinel,
    Object? notes = _sentinel,
    String? dataSource,
    Object? latitude = _sentinel,
    Object? longitude = _sentinel,
    Object? priceInfo = _sentinel,
    Object? distanceKm = _sentinel,
  }) {
    return SwimmingPool(
      id: id ?? this.id,
      poolId: poolId ?? this.poolId,
      name: name ?? this.name,
      address: address ?? this.address,
      region: region ?? this.region,
      city: city ?? this.city,
      laneLength:
          laneLength == _sentinel ? this.laneLength : laneLength as double?,
      laneCount: laneCount == _sentinel ? this.laneCount : laneCount as int?,
      phone: phone == _sentinel ? this.phone : phone as String?,
      website: website == _sentinel ? this.website : website as String?,
      notes: notes == _sentinel ? this.notes : notes as String?,
      dataSource: dataSource ?? this.dataSource,
      latitude: latitude == _sentinel ? this.latitude : latitude as double?,
      longitude:
          longitude == _sentinel ? this.longitude : longitude as double?,
      priceInfo:
          priceInfo == _sentinel ? this.priceInfo : priceInfo as String?,
      distanceKm:
          distanceKm == _sentinel ? this.distanceKm : distanceKm as double?,
    );
  }
}

const _sentinel = Object();

const List<String> kRegions = [
  '서울특별시',
  '부산광역시',
  '대구광역시',
  '인천광역시',
  '광주광역시',
  '대전광역시',
  '울산광역시',
  '세종특별자치시',
  '경기도',
  '강원특별자치도',
  '충청북도',
  '충청남도',
  '전북특별자치도',
  '전라남도',
  '경상북도',
  '경상남도',
  '제주특별자치도',
];

const List<double> kLaneLengths = [25.0, 50.0];
