import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../models/swimming_pool.dart';
import '../database/database_helper.dart';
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
  _LaneFilter _laneFilter = _LaneFilter.all;
  bool _nearbyMode = false;
  Position? _currentPosition;
  bool _locationLoading = false;
  bool _loading = true;
  ({int total, int missingLane}) _stats = (total: 0, missingLane: 0);

  static const double _radiusKm = 10.0;

  @override
  void initState() {
    super.initState();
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
      setState(() { _currentPosition = pos; _nearbyMode = true; _filterRegion = null; _searchQuery = ''; });
      await _loadPools();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('위치를 가져올 수 없습니다: $e')));
    } finally {
      if (mounted) setState(() => _locationLoading = false);
    }
  }

  Future<void> _loadPools() async {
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

    final stats = await DatabaseHelper.instance.getStats();
    setState(() { _pools = pools; _stats = stats; _loading = false; });
  }

  void _onSearchChanged(String value) {
    _searchQuery = value;
    if (value.isNotEmpty) setState(() { _nearbyMode = false; _filterRegion = null; });
    _loadPools();
  }

  void _showRegionFilter() async {
    final selected = await showModalBottomSheet<String?>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _RegionPickerSheet(selectedRegion: _filterRegion),
    );
    if (selected != null || _filterRegion != null) {
      setState(() { _filterRegion = selected; _searchQuery = ''; _nearbyMode = false; });
      _loadPools();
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
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('우리동네 수영장',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
          Text('전국 ${_stats.total}개',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline, fontWeight: FontWeight.w400)),
        ],
      ),
      actions: [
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
        IconButton(
          icon: const Icon(Icons.tips_and_updates_outlined),
          tooltip: '제안하기',
          onPressed: _showSuggestDialog,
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
        if (_nearbyMode && _currentPosition != null)
          _NearbyBanner(count: _pools.length, onDismiss: () {
            setState(() { _nearbyMode = false; _currentPosition = null; });
            _loadPools();
          })
        else if (_filterRegion != null)
          _RegionFilterBar(region: _filterRegion!, count: _pools.length,
            onClear: () { setState(() { _filterRegion = null; }); _loadPools(); }),
        Expanded(
          child: _pools.isEmpty
              ? _EmptyState(nearbyMode: _nearbyMode, hasFilter: _searchQuery.isNotEmpty || _filterRegion != null || _laneFilter != _LaneFilter.all)
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                  itemCount: _pools.length,
                  separatorBuilder: (context, index) => const SizedBox(height: 10),
                  itemBuilder: (ctx, i) => _PoolCard(
                    pool: _pools[i],
                    showDistance: _nearbyMode,
                    onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => PoolDetailScreen(pool: _pools[i]))),
                    onMapTap: () => KakaoMapLauncher.open(_pools[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Future<void> _showSuggestDialog() async {
    final ctrl = TextEditingController();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20,
            MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 40, height: 4,
                decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            const Text('제안하기', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('새 수영장 추가, 정보 수정, 오류 신고 등을 제안해 주세요.',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              maxLines: 5,
              decoration: InputDecoration(
                hintText: '예) ○○수영장이 누락되어 있습니다.\n주소: ...\n레인: 25m / 6레인',
                hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                contentPadding: const EdgeInsets.all(14),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await _sendSuggestionEmail(ctrl.text.trim());
                },
                icon: const Icon(Icons.send_rounded, size: 18),
                label: const Text('이메일로 제안 보내기'),
              ),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _sendSuggestionEmail(String body) async {
    final subject = Uri.encodeComponent('우리동네수영장 제안');
    final encodedBody = Uri.encodeComponent(body.isEmpty ? '(내용 없음)' : body);
    final uri = Uri.parse('mailto:no21kg@gmail.com?subject=$subject&body=$encodedBody');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('이메일 앱을 열 수 없습니다.')),
      );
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
  final bool showDistance;
  final VoidCallback onTap;
  final VoidCallback onMapTap;
  const _PoolCard({required this.pool, required this.showDistance, required this.onTap, required this.onMapTap});

  Color get _laneColor {
    if (!pool.hasLaneInfo) return const Color(0xFFE0E6F0);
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
                child: pool.hasLaneInfo
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('${pool.laneLength!.toInt()}m',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: _laneColor, letterSpacing: -0.5)),
                          Text('${pool.laneCount}레인',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: _laneColor.withValues(alpha: 0.8))),
                        ],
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
                    Text(pool.name,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF1A1A2E), letterSpacing: -0.3),
                        maxLines: 1, overflow: TextOverflow.ellipsis),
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
  final int count;
  final VoidCallback onClear;
  const _RegionFilterBar({required this.region, required this.count, required this.onClear});

  @override
  Widget build(BuildContext context) {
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
              Text(region, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onPrimaryContainer)),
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

class _RegionPickerSheet extends StatelessWidget {
  final String? selectedRegion;
  const _RegionPickerSheet({this.selectedRegion});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
        const SizedBox(height: 16),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Align(alignment: Alignment.centerLeft,
            child: Text('지역 선택', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3))),
        ),
        const SizedBox(height: 12),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              _RegionTile(label: '전체 지역', selected: selectedRegion == null, onTap: () => Navigator.pop(context, null)),
              const Divider(height: 1, indent: 20),
              ...kRegions.map((r) => _RegionTile(label: r, selected: r == selectedRegion, onTap: () => Navigator.pop(context, r))),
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
  const _RegionTile({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(label, style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w400, fontSize: 15)),
      trailing: selected ? Icon(Icons.check_rounded, color: Theme.of(context).colorScheme.primary) : null,
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final bool nearbyMode;
  final bool hasFilter;
  const _EmptyState({required this.nearbyMode, required this.hasFilter});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(color: Color(0xFFF0F4FF), shape: BoxShape.circle),
            child: Icon(nearbyMode ? Icons.near_me_disabled_rounded : hasFilter ? Icons.search_off_rounded : Icons.pool_rounded,
                size: 48, color: const Color(0xFFBBC4D8)),
          ),
          const SizedBox(height: 16),
          Text(nearbyMode ? '10km 이내 수영장 없음' : hasFilter ? '검색 결과가 없습니다' : '등록된 수영장이 없습니다',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF4A4A6A))),
        ],
      ),
    );
  }
}
