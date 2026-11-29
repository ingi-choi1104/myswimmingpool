import '../services/operation_catalog.dart';
import '../services/usage_metrics.dart';
import '../widgets/operation_summary.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import '../models/swimming_pool.dart';
import '../services/auth_service.dart';
import '../services/pool_operation_service.dart';
import 'admin_submissions_screen.dart';
import '../database/database_helper.dart';
import '../services/favorites_service.dart';
import '../utils/kakao_map_launcher.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/ad_banner.dart';
import 'pool_detail_screen.dart';

enum _LaneFilter { all, hasLane, missingLane, fiftyMeter }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<SwimmingPool> _pools = [];
  String _searchQuery = '';
  String? _filterRegion;
  String? _filterCity;
  _LaneFilter _laneFilter = _LaneFilter.all;
  bool _favoritesOnly = false;
  String _operationFilter = '전체';
  bool _curatedOnly = false;
  int _loadGeneration = 0;
  static const _curatedIds = {'pb5293017e0', 'p20a0e3f1ca', 'p08c5055bb9'};

  void _catalogChanged() { if (mounted) _loadPools(); }
  @override
  void dispose() {
    OperationCatalog.instance.removeListener(_catalogChanged);
    super.dispose();
  }
  bool _nearbyMode = false;
  Position? _currentPosition;
  bool _locationLoading = false;
  bool _loading = true;
  ({int total, int missingLane}) _stats = (total: 0, missingLane: 0);

  static const double _radiusKm = 10.0;

  @override
  void initState() {
    super.initState();
    OperationCatalog.instance.addListener(_catalogChanged);
    _loadPools();
  }

  Future<void> _toggleNearbyMode() async {
    if (_nearbyMode) {
      setState(() { _nearbyMode = false; _currentPosition = null; });
      _loadPools();
      return;
    }
    setState(() => _locationLoading = true);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.deniedForever || perm == LocationPermission.denied) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('위치 권한이 필요합니다. 설정에서 허용해주세요.')),
          );
        }
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      setState(() { _curatedOnly = false; _favoritesOnly = false; _currentPosition = pos; _nearbyMode = true; _filterRegion = null; _filterCity = null; _searchQuery = ''; });
      await _loadPools();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('위치를 가져올 수 없습니다: $e')));
    } finally {
      if (mounted) setState(() => _locationLoading = false);
    }
  }

  Future<void> _loadPools() async {
    final generation = ++_loadGeneration;
    setState(() => _loading = true);
    final missingOnly = _laneFilter == _LaneFilter.missingLane;
    List<SwimmingPool> pools;

    if (_nearbyMode && _currentPosition != null) {
      final candidates = await DatabaseHelper.instance.getPoolsNearby(
        lat: _currentPosition!.latitude, lon: _currentPosition!.longitude,
        radiusKm: _radiusKm, missingLaneOnly: missingOnly,
      );
      pools = candidates.map((p) {
        final d = p.distanceTo(_currentPosition!.latitude, _currentPosition!.longitude);
        return d != null && d <= _radiusKm ? p.withDistance(d) : null;
      }).whereType<SwimmingPool>().toList()
        ..sort((a, b) => (a.distanceKm ?? 0).compareTo(b.distanceKm ?? 0));
    } else if (_searchQuery.isNotEmpty) {
      pools = await DatabaseHelper.instance.searchPools(_searchQuery, missingLaneOnly: missingOnly);
    } else if (_filterRegion != null && _filterCity != null) {
      pools = await DatabaseHelper.instance.getPoolsByCity(_filterRegion!, _filterCity!, missingLaneOnly: missingOnly);
    } else if (_filterRegion != null) {
      pools = await DatabaseHelper.instance.getPoolsByRegion(_filterRegion!, missingLaneOnly: missingOnly);
    } else {
      pools = await DatabaseHelper.instance.getAllPools(missingLaneOnly: missingOnly);
    }

    if (_laneFilter == _LaneFilter.hasLane) {
      pools = pools.where((p) => p.hasLaneInfo).toList();
    } else if (_laneFilter == _LaneFilter.fiftyMeter) {
      pools = pools.where((p) => p.laneLength == 50.0).toList();
    }

    if (_curatedOnly) pools = pools.where((p) => _curatedIds.contains(p.stableKey)).toList();
    if (_operationFilter != '전체') {
      pools = pools.where((p) => OperationCatalog.instance.operations[p.stableKey]?.informationLabel == _operationFilter).toList();
    }
    if (_favoritesOnly) {
      pools = pools.where((p) => FavoritesService.isFavorite(p.stableKey)).toList();
    }

    final stats = await DatabaseHelper.instance.getStats();
    if (!mounted || generation != _loadGeneration) return;
    setState(() { _pools = pools; _stats = stats; _loading = false; });
  }

  void _onSearchChanged(String value) {
    _curatedOnly = false;
    _searchQuery = value;
    if (value.isNotEmpty) setState(() { _nearbyMode = false; _filterRegion = null; _filterCity = null; });
    _loadPools();
  }

  void _showRegionFilter() async {
    final result = await showModalBottomSheet<({String? region, String? city})>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _RegionPickerSheet(selectedRegion: _filterRegion, selectedCity: _filterCity),
    );
    if (!mounted) return;
    if (result != null) {
      _curatedOnly = false;
      UsageMetrics.instance.regionSelected(result.region ?? "전체", result.city);
      setState(() { _filterRegion = result.region; _filterCity = result.city; _searchQuery = ''; _nearbyMode = false; _favoritesOnly = false; });
      _loadPools();
    }
  }

  void _toggleFavoritesOnly() {
    setState(() {
      _favoritesOnly = !_favoritesOnly;
      _curatedOnly = false;
      _operationFilter = "전체";
      if (_favoritesOnly) {
        // 즐겨찾기 보기는 다른 필터를 초기화하고 단독으로 동작
        _nearbyMode = false;
        _currentPosition = null;
        _filterRegion = null;
        _filterCity = null;
        _searchQuery = '';
      }
    });
    _loadPools();
  }

  Future<void> _onToggleFavorite(SwimmingPool pool) async {
    final added = await FavoritesService.toggle(pool.stableKey);
    UsageMetrics.instance.favoriteChanged(pool, added);
    if (!mounted) return;
    if (_favoritesOnly) {
      _loadPools(); // 즐겨찾기 보기에서 해제 시 목록에서 즉시 제거
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F4FF),
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [_buildAppBar()],
        body: _buildBody(),
      ),
      bottomNavigationBar: const AdBannerWidget(),
    );
  }

  Widget _buildAppBar() {
    return SliverAppBar(
      floating: true,
      snap: true,
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      titleSpacing: 16,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('우리동네 수영장',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
          Text(_favoritesOnly ? '즐겨찾기 ${_pools.length}개' : '전국 ${_stats.total}개',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline, fontWeight: FontWeight.w400)),
        ],
      ),
      actions: [
        // 운영 정보 제안 검토 (앱 소유자에게만 보임)
        StreamBuilder<User?>(
          stream: AuthService.authStateChanges,
          builder: (context, _) {
            if (!PoolOperationService.isAdmin) return const SizedBox.shrink();
            return IconButton(
              icon: const Icon(Icons.inbox_rounded),
              tooltip: '제안 검토',
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const AdminSubmissionsScreen())),
            );
          },
        ),
        IconButton(
          icon: Icon(_favoritesOnly ? Icons.star_rounded : Icons.star_border_rounded,
              color: _favoritesOnly ? const Color(0xFFF9A825) : null),
          tooltip: _favoritesOnly ? '전체 보기' : '즐겨찾기 보기',
          onPressed: _toggleFavoritesOnly,
        ),
        _locationLoading
            ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
            : IconButton(
                icon: Icon(_nearbyMode ? Icons.near_me : Icons.near_me_outlined,
                    color: _nearbyMode ? Theme.of(context).colorScheme.primary : null),
                tooltip: _nearbyMode ? '내 주변 해제' : '내 주변 10km',
                onPressed: _toggleNearbyMode,
              ),
        IconButton(
          icon: Icon(Icons.tune_rounded,
              color: _filterRegion != null ? Theme.of(context).colorScheme.primary : null),
          onPressed: _nearbyMode ? null : _showRegionFilter,
        ),
        PopupMenuButton<String>(
          tooltip: '설정 및 제안',
          onSelected: (value) async {
            if (value == 'suggest') { await _sendSuggestionEmail(); return; }
            await UsageMetrics.instance.setEnabled(!UsageMetrics.instance.enabled);
            if (mounted) setState(() {});
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'suggest', child: Text('제안하기')),
            CheckedPopupMenuItem(value: 'metrics', checked: UsageMetrics.instance.enabled,
              child: const Text('앱 이용 통계 허용')),
          ],
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(108),
        child: Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            children: [
              _SearchField(onChanged: _onSearchChanged, query: _searchQuery),
              const SizedBox(height: 10),
              _LaneFilterRow(
                selected: _laneFilter,
                missingCount: _stats.missingLane,
                onChanged: (v) { setState(() => _laneFilter = v); _loadPools(); },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Column(
      children: [
        SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [for (final label in ['전체', '자유수영 시간표 확인', '운영시간 확인', '월회원 등록 필요'])
            Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(label: Text(label), selected: _operationFilter == label,
              onSelected: (_) { setState(() => _operationFilter = label); _loadPools(); }))])),
        if (!_favoritesOnly)
          ListTile(dense: true, title: Text(_curatedOnly ? '부천 공공수영장 3곳 · 선택됨' : '부천 공공수영장 3곳 · 공식 시간표'),
            subtitle: const Text('소사 · 복사골 · 부천국민체육센터'),
            trailing: Icon(_curatedOnly ? Icons.close : Icons.chevron_right),
            onTap: () {
              setState(() {
                _curatedOnly = !_curatedOnly; _searchQuery = ''; _filterRegion = null;
                _filterCity = null; _nearbyMode = false; _laneFilter = _LaneFilter.all; _operationFilter = '전체';
              });
              if (_curatedOnly) UsageMetrics.instance.regionSelected('경기도', '부천시', source: 'curated');
              _loadPools();
            }),
        if (_favoritesOnly)
          const Padding(padding: EdgeInsets.all(8), child: Text('내 수영장 오늘 · 별표를 눌러 모아보세요')),
        if (_favoritesOnly)
          _FavoritesBar(count: _pools.length, onClear: _toggleFavoritesOnly)
        else if (_nearbyMode && _currentPosition != null)
          _NearbyBanner(count: _pools.length, onDismiss: () {
            setState(() { _nearbyMode = false; _currentPosition = null; });
            _loadPools();
          })
        else if (_filterRegion != null)
          _RegionFilterBar(region: _filterRegion!, city: _filterCity, count: _pools.length,
            onClear: () { setState(() { _filterRegion = null; _filterCity = null; }); _loadPools(); }),
        Expanded(
          child: _pools.isEmpty
              ? _EmptyState(
                  nearbyMode: _nearbyMode,
                  favoritesMode: _favoritesOnly,
                  hasFilter: _searchQuery.isNotEmpty || _filterRegion != null || _filterCity != null || _laneFilter != _LaneFilter.all)
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                  itemCount: _pools.length,
                  separatorBuilder: (context, index) => const SizedBox(height: 10),
                  itemBuilder: (ctx, i) => _PoolCard(
                    pool: _pools[i],
                    showToday: _favoritesOnly,
                    showDistance: _nearbyMode,
                    isFavorite: FavoritesService.isFavorite(_pools[i].stableKey),
                    onToggleFavorite: () => _onToggleFavorite(_pools[i]),
                    onTap: () async {
                      await Navigator.push(context,
                        MaterialPageRoute(builder: (_) => PoolDetailScreen(pool: _pools[i])));
                      // 상세화면에서 즐겨찾기를 바꿨을 수 있으니 복귀 시 갱신
                      if (!mounted) return;
                      if (_favoritesOnly) { _loadPools(); } else { setState(() {}); }
                    },
                    onMapTap: () => KakaoMapLauncher.open(_pools[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Future<void> _sendSuggestionEmail() async {
    final subject = Uri.encodeComponent('우리동네수영장 제안');
    final body = Uri.encodeComponent(
      '새 수영장 추가, 정보 수정, 오류 신고 등을 자유롭게 작성해 주세요.\n\n제안 내용:\n',
    );
    final uri = Uri.parse('mailto:no21kg@gmail.com?subject=$subject&body=$body');
    try {
      final launched = await launchUrl(uri);
      if (!launched) throw Exception('launchUrl returned false');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('이메일 앱을 열 수 없습니다.')),
        );
      }
    }
  }
}

// ── 서브 위젯 ──────────────────────────────────────────────

class _SearchField extends StatefulWidget {
  final ValueChanged<String> onChanged;
  final String query;
  const _SearchField({required this.onChanged, required this.query});

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  final _ctrl = TextEditingController();

  @override
  void didUpdateWidget(_SearchField old) {
    super.didUpdateWidget(old);
    if (widget.query.isEmpty && _ctrl.text.isNotEmpty) {
      _ctrl.clear();
    }
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: const Color(0xFFF0F4FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: TextField(
        controller: _ctrl,
        onChanged: widget.onChanged,
        style: const TextStyle(fontSize: 14, color: Color(0xFF1A1A2E)),
        decoration: InputDecoration(
          hintText: '수영장 이름, 주소 검색',
          hintStyle: const TextStyle(fontSize: 14, color: Color(0xFF8888AA)),
          prefixIcon: const Icon(Icons.search_rounded, size: 20, color: Color(0xFF8888AA)),
          suffixIcon: widget.query.isNotEmpty
              ? IconButton(icon: const Icon(Icons.close_rounded, size: 18), onPressed: () { _ctrl.clear(); widget.onChanged(''); })
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }
}

class _LaneFilterRow extends StatelessWidget {
  final _LaneFilter selected;
  final int missingCount;
  final ValueChanged<_LaneFilter> onChanged;
  const _LaneFilterRow({required this.selected, required this.missingCount, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _Chip(label: '전체', selected: selected == _LaneFilter.all, onTap: () => onChanged(_LaneFilter.all)),
          const SizedBox(width: 8),
          _Chip(label: '레인정보 있음', selected: selected == _LaneFilter.hasLane, onTap: () => onChanged(_LaneFilter.hasLane)),
          const SizedBox(width: 8),
          _Chip(label: '50m', selected: selected == _LaneFilter.fiftyMeter, onTap: () => onChanged(_LaneFilter.fiftyMeter)),
          const SizedBox(width: 8),
          _Chip(
            label: '미입력 $missingCount',
            selected: selected == _LaneFilter.missingLane,
            onTap: () => onChanged(_LaneFilter.missingLane),
            isAlert: missingCount > 0,
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool isAlert;
  final VoidCallback onTap;
  const _Chip({required this.label, required this.selected, required this.onTap, this.isAlert = false});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final alertColor = Theme.of(context).colorScheme.tertiary;
    final color = isAlert && !selected ? alertColor : primary;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? color : const Color(0xFFDDE3F0), width: 1.5),
        ),
        child: Text(label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : (isAlert ? color : const Color(0xFF4A4A6A)),
          )),
      ),
    );
  }
}

class _PoolCard extends StatelessWidget {
  final SwimmingPool pool;
  final bool showToday;
  final bool showDistance;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final VoidCallback onTap;
  final VoidCallback onMapTap;
  const _PoolCard({
    required this.pool,
    required this.showDistance,
    this.showToday = false,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onTap,
    required this.onMapTap,
  });

  Color get _laneColor {
    if (pool.laneLength == null) {
      // 길이는 없지만 레인 수는 아는 경우도 색을 입혀 뱃지가 보이게
      return pool.laneCount != null ? const Color(0xFF00838F) : const Color(0xFFE0E6F0);
    }
    return pool.laneLength == 50 ? const Color(0xFF1565C0) : const Color(0xFF00838F);
  }

  @override
  Widget build(BuildContext context) {
    final distance = showDistance && pool.distanceKm != null
        ? (pool.distanceKm! < 1 ? '${(pool.distanceKm! * 1000).round()}m' : '${pool.distanceKm!.toStringAsFixed(1)}km')
        : null;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: const Color(0xFF1565C0).withValues(alpha: 0.06), blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: Row(
          children: [
            // 레인 뱃지
            Container(
              width: 58,
              height: 80,
              decoration: BoxDecoration(
                color: _laneColor.withValues(alpha: 0.12),
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(16)),
              ),
              child: Center(
                child: (pool.laneLength != null || pool.laneCount != null)
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: pool.laneLength != null
                            // 길이가 있으면: '25m' / '6레인' 두 줄
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('${pool.laneLength!.toInt()}m',
                                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: _laneColor, letterSpacing: -0.5)),
                                  Text(pool.laneCount != null ? '${pool.laneCount}레인' : '?레인',
                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: _laneColor.withValues(alpha: 0.8))),
                                ],
                              )
                            // 레인 수만 있으면: '6레인' 한 줄
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('${pool.laneCount}레인',
                                    maxLines: 1,
                                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: _laneColor, letterSpacing: -0.5)),
                              ),
                      )
                    : Icon(Icons.help_outline_rounded, size: 22, color: const Color(0xFFBBC4D8)),
              ),
            ),
            // 정보
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(pool.name,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF1A1A2E), letterSpacing: -0.3),
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        GestureDetector(
                          onTap: onToggleFavorite,
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Icon(
                              isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                              size: 20,
                              color: isFavorite ? const Color(0xFFF9A825) : const Color(0xFFCBD2E0),
                            ),
                          ),
                        ),
                      ],
                    ),
                    OperationSummary(operation: OperationCatalog.instance.operations[pool.stableKey],
                      calendar: OperationCatalog.instance.calendar, showToday: showToday),
                    const SizedBox(height: 4),
                    Row(children: [
                      const Icon(Icons.location_on_rounded, size: 13, color: Color(0xFF8888AA)),
                      const SizedBox(width: 2),
                      Expanded(
                        child: Text(
                          showDistance && distance != null ? '${pool.city} · $distance' : '${pool.region} ${pool.city}',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF8888AA)),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
            // 지도 버튼
            GestureDetector(
              onTap: onMapTap,
              child: Container(
                width: 44,
                height: 80,
                decoration: const BoxDecoration(
                  border: Border(left: BorderSide(color: Color(0xFFF0F4FF), width: 1)),
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.map_rounded, size: 20, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(height: 2),
                      Text('지도', style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NearbyBanner extends StatelessWidget {
  final int count;
  final VoidCallback onDismiss;
  const _NearbyBanner({required this.count, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [
          Theme.of(context).colorScheme.primary,
          Theme.of(context).colorScheme.secondary,
        ]),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.near_me_rounded, size: 16, color: Colors.white),
          const SizedBox(width: 8),
          Expanded(child: Text('내 위치 10km 이내 · $count개', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600))),
          GestureDetector(onTap: onDismiss, child: const Text('해제', style: TextStyle(color: Colors.white70, fontSize: 12))),
        ],
      ),
    );
  }
}

class _RegionFilterBar extends StatelessWidget {
  final String region;
  final String? city;
  final int count;
  final VoidCallback onClear;
  const _RegionFilterBar({required this.region, this.city, required this.count, required this.onClear});

  @override
  Widget build(BuildContext context) {
    final label = city != null ? '$region $city' : region;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onPrimaryContainer)),
              const SizedBox(width: 6),
              GestureDetector(onTap: onClear, child: Icon(Icons.close_rounded, size: 16, color: Theme.of(context).colorScheme.onPrimaryContainer)),
            ]),
          ),
          const SizedBox(width: 8),
          Text('$count개', style: const TextStyle(fontSize: 13, color: Color(0xFF8888AA))),
        ],
      ),
    );
  }
}

class _RegionPickerSheet extends StatefulWidget {
  final String? selectedRegion;
  final String? selectedCity;
  const _RegionPickerSheet({this.selectedRegion, this.selectedCity});

  @override
  State<_RegionPickerSheet> createState() => _RegionPickerSheetState();
}

class _RegionPickerSheetState extends State<_RegionPickerSheet> {
  String? _region;
  List<String> _cities = [];
  bool _loadingCities = false;

  @override
  void initState() {
    super.initState();
    _region = widget.selectedRegion;
    if (_region != null) _loadCities(_region!);
  }

  Future<void> _loadCities(String region) async {
    setState(() => _loadingCities = true);
    final cities = await DatabaseHelper.instance.getCitiesByRegion(region);
    if (mounted) setState(() { _cities = cities; _loadingCities = false; });
  }

  void _selectRegion(String? region) {
    if (region == null) {
      Navigator.pop(context, (region: null, city: null));
      return;
    }
    setState(() { _region = region; _cities = []; });
    _loadCities(region);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              if (_region != null)
                GestureDetector(
                  onTap: () => setState(() { _region = null; _cities = []; }),
                  child: const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: Icon(Icons.arrow_back_ios_rounded, size: 18),
                  ),
                ),
              Text(
                _region == null ? '시/도 선택' : '$_region · 시/군/구 선택',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Flexible(
          child: _region == null
              ? ListView(
                  shrinkWrap: true,
                  children: [
                    _RegionTile(label: '전체 지역', selected: widget.selectedRegion == null, onTap: () => _selectRegion(null)),
                    const Divider(height: 1, indent: 20),
                    ...kRegions.map((r) => _RegionTile(
                      label: r,
                      selected: r == widget.selectedRegion,
                      trailing: const Icon(Icons.chevron_right_rounded, size: 20, color: Color(0xFFBBC4D8)),
                      onTap: () => _selectRegion(r),
                    )),
                  ],
                )
              : _loadingCities
                  ? const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        _RegionTile(
                          label: '$_region 전체',
                          selected: widget.selectedRegion == _region && widget.selectedCity == null,
                          onTap: () => Navigator.pop(context, (region: _region, city: null)),
                        ),
                        const Divider(height: 1, indent: 20),
                        ..._cities.map((c) => _RegionTile(
                          label: c,
                          selected: widget.selectedCity == c,
                          onTap: () => Navigator.pop(context, (region: _region, city: c)),
                        )),
                      ],
                    ),
        ),
        SizedBox(height: MediaQuery.of(context).padding.bottom + 12),
      ],
    );
  }
}

class _RegionTile extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;
  const _RegionTile({required this.label, required this.selected, required this.onTap, this.trailing});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(label, style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w400, fontSize: 15)),
      trailing: selected ? Icon(Icons.check_rounded, color: Theme.of(context).colorScheme.primary) : trailing,
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final bool nearbyMode;
  final bool favoritesMode;
  final bool hasFilter;
  const _EmptyState({required this.nearbyMode, required this.favoritesMode, required this.hasFilter});

  @override
  Widget build(BuildContext context) {
    final IconData icon;
    final String title;
    final String? subtitle;
    if (favoritesMode) {
      icon = Icons.star_border_rounded;
      title = '즐겨찾기한 수영장이 없습니다';
      subtitle = '수영장 카드의 별 아이콘을 눌러 추가해보세요';
    } else if (nearbyMode) {
      icon = Icons.near_me_disabled_rounded;
      title = '10km 이내 수영장 없음';
      subtitle = null;
    } else if (hasFilter) {
      icon = Icons.search_off_rounded;
      title = '검색 결과가 없습니다';
      subtitle = null;
    } else {
      icon = Icons.pool_rounded;
      title = '등록된 수영장이 없습니다';
      subtitle = null;
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(color: Color(0xFFF0F4FF), shape: BoxShape.circle),
            child: Icon(icon, size: 48, color: const Color(0xFFBBC4D8)),
          ),
          const SizedBox(height: 16),
          Text(title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF4A4A6A))),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(subtitle, style: const TextStyle(fontSize: 13, color: Color(0xFF8888AA))),
          ],
        ],
      ),
    );
  }
}

class _FavoritesBar extends StatelessWidget {
  final int count;
  final VoidCallback onClear;
  const _FavoritesBar({required this.count, required this.onClear});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF9A825).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.star_rounded, size: 15, color: Color(0xFFF57F17)),
              const SizedBox(width: 4),
              const Text('즐겨찾기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFF57F17))),
              const SizedBox(width: 6),
              GestureDetector(onTap: onClear, child: const Icon(Icons.close_rounded, size: 16, color: Color(0xFFF57F17))),
            ]),
          ),
          const SizedBox(width: 8),
          Text('$count개', style: const TextStyle(fontSize: 13, color: Color(0xFF8888AA))),
        ],
      ),
    );
  }
}
