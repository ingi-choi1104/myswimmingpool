import '../services/operation_catalog.dart';
import '../services/operation_report_service.dart';
import '../services/usage_metrics.dart';
import '../widgets/operation_summary.dart';
import '../models/swim_schedule.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/swimming_pool.dart';
import '../models/review.dart';
import '../models/pool_operation.dart';
import '../services/pool_operation_service.dart';
import '../services/auth_service.dart';
import '../services/review_service.dart';
import '../services/favorites_service.dart';
import '../utils/kakao_map_launcher.dart';
import '../widgets/ad_banner.dart';

class PoolDetailScreen extends StatefulWidget {
  final SwimmingPool pool;
  const PoolDetailScreen({super.key, required this.pool});

  @override
  State<PoolDetailScreen> createState() => _PoolDetailScreenState();
}

class _PoolDetailScreenState extends State<PoolDetailScreen> {
  late SwimmingPool _pool;
  bool _isFavorite = false;

  @override
  void initState() {
    super.initState();
    _pool = widget.pool;
    UsageMetrics.instance.poolViewed(_pool);
    _isFavorite = FavoritesService.isFavorite(_pool.stableKey);
  }

  Future<void> _toggleFavorite() async {
    final added = await FavoritesService.toggle(_pool.stableKey);
    UsageMetrics.instance.favoriteChanged(_pool, added);
    if (!mounted) return;
    setState(() => _isFavorite = added);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(added ? '즐겨찾기에 추가했습니다' : '즐겨찾기에서 제거했습니다'),
      duration: const Duration(seconds: 1),
    ));
  }

  Future<void> _sendSuggestionEmail() async {
    final subject = Uri.encodeComponent('정보 수정 제안: ${_pool.name}');
    final body = Uri.encodeComponent(
      '수영장명: ${_pool.name}\n주소: ${_pool.address}\n\n제안 내용:\n',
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F4FF),
      bottomNavigationBar: const AdBannerWidget(),
      body: CustomScrollView(
        slivers: [
          _buildSliverHeader(context),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                const SizedBox(height: 20),
                // 레인 정보
                (_pool.laneLength != null || _pool.laneCount != null)
                    ? _LaneCard(
                        pool: _pool,
                        onSuggest: (_pool.laneLength == null || _pool.laneCount == null)
                            ? _sendSuggestionEmail
                            : null,
                      )
                    : _MissingLaneCard(onSuggest: _sendSuggestionEmail),
                const SizedBox(height: 14),
                // 카카오 지도 버튼
                _KakaoMapButton(pool: _pool),
                const SizedBox(height: 14),
                // 운영 정보(운영시간·휴관일)
                _OperationSection(pool: _pool),
                const SizedBox(height: 14),
                // 위치 정보
                _InfoCard(
                  icon: Icons.location_on_rounded,
                  title: '위치',
                  children: [
                    _Row(label: '시/도', value: _pool.region),
                    _Row(label: '시/군/구', value: _pool.city),
                    _Row(label: '주소', value: _pool.address),
                  ],
                ),
                if (_pool.phone != null || _pool.website != null) ...[
                  const SizedBox(height: 14),
                  _InfoCard(
                    icon: Icons.call_rounded,
                    title: '연락처',
                    children: [
                      if (_pool.phone != null) _Row(label: '전화', value: _pool.phone!),
                      if (_pool.website != null) _Row(label: '웹', value: _pool.website!),
                    ],
                  ),
                ],
                if (_pool.priceInfo != null) ...[
                  const SizedBox(height: 14),
                  _PriceInfoCard(priceInfo: _pool.priceInfo!),
                ],
                if (_pool.notes != null) ...[
                  const SizedBox(height: 14),
                  _InfoCard(
                    icon: Icons.notes_rounded,
                    title: '비고',
                    children: [
                      Padding(padding: const EdgeInsets.only(top: 4), child: Text(_pool.notes!, style: const TextStyle(fontSize: 14, color: Color(0xFF4A4A6A)))),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                // 출처
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Icon(Icons.info_outline_rounded, size: 13, color: Colors.grey.shade400),
                  const SizedBox(width: 4),
                  Text('출처: ${_pool.dataSource}', style: TextStyle(fontSize: 12, color: Colors.grey.shade400)),
                ]),
                const SizedBox(height: 20),
                // 리뷰 섹션
                _ReviewSection(poolId: _pool.stableKey),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSliverHeader(BuildContext context) {
    final laneColor = _pool.laneLength != null
        ? (_pool.laneLength == 50 ? const Color(0xFF1565C0) : const Color(0xFF00838F))
        : const Color(0xFF546E7A);

    return SliverAppBar(
      expandedHeight: 160,
      pinned: true,
      backgroundColor: laneColor,
      surfaceTintColor: Colors.transparent,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
        onPressed: () => Navigator.pop(context),
      ),
      actions: [
        IconButton(
          icon: Icon(_isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
              color: _isFavorite ? const Color(0xFFFFD54F) : Colors.white),
          tooltip: _isFavorite ? '즐겨찾기 해제' : '즐겨찾기',
          onPressed: _toggleFavorite,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          child: TextButton.icon(
            onPressed: _sendSuggestionEmail,
            icon: const Icon(Icons.tips_and_updates_outlined, size: 18, color: Colors.white),
            label: const Text('제안하기',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
            style: TextButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.2),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
          ),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [laneColor, laneColor.withValues(alpha: 0.7)],
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 56, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(_pool.name,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.5),
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text('${_pool.region} ${_pool.city}',
                      style: TextStyle(fontSize: 13, color: Colors.white.withValues(alpha: 0.8))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

}

// ── 서브 위젯 ──────────────────────────────────────────────

class _LaneCard extends StatelessWidget {
  final SwimmingPool pool;
  final VoidCallback? onSuggest;
  const _LaneCard({required this.pool, this.onSuggest});

  Color get _color => pool.laneLength == 50 ? const Color(0xFF1565C0) : const Color(0xFF00838F);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [_color, _color.withValues(alpha: 0.75)],
              begin: Alignment.topLeft, end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [BoxShadow(color: _color.withValues(alpha: 0.3), blurRadius: 16, offset: const Offset(0, 6))],
          ),
          child: Row(
            children: [
              Expanded(
                child: _LaneStat(
                  icon: Icons.straighten_rounded,
                  value: pool.laneLength != null ? '${pool.laneLength!.toInt()}m' : '미확인',
                  label: '레인 길이',
                ),
              ),
              Container(width: 1, height: 48, color: Colors.white.withValues(alpha: 0.3)),
              Expanded(
                child: _LaneStat(
                  icon: Icons.view_column_outlined,
                  value: pool.laneCount != null ? '${pool.laneCount}레인' : '?레인',
                  label: '레인 수',
                ),
              ),
            ],
          ),
        ),
        if (onSuggest != null) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: onSuggest,
              icon: const Icon(Icons.send_rounded, size: 16),
              label: const Text('레인 정보 제안하기', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ],
    );
  }
}

class _LaneStat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  const _LaneStat({required this.icon, required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: Colors.white70, size: 18),
        const SizedBox(height: 6),
        Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.5)),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
      ],
    );
  }
}

class _MissingLaneCard extends StatelessWidget {
  final VoidCallback onSuggest;
  const _MissingLaneCard({required this.onSuggest});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE0E6F0), width: 1.5),
      ),
      child: Column(
        children: [
          const Icon(Icons.help_outline_rounded, size: 32, color: Color(0xFFBBC4D8)),
          const SizedBox(height: 10),
          const Text('레인 정보가 없습니다', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF4A4A6A))),
          const SizedBox(height: 4),
          const Text('레인 길이·수를 알고 계신다면 제안해 주세요.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Color(0xFF8888AA))),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: onSuggest,
              icon: const Icon(Icons.send_rounded, size: 16),
              label: const Text('레인 정보 제안하기', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }
}

class _KakaoMapButton extends StatelessWidget {
  final SwimmingPool pool;
  const _KakaoMapButton({required this.pool});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => KakaoMapLauncher.open(pool),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFFE600),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: const Color(0xFFFFE600).withValues(alpha: 0.4), blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset('assets/images/kakao_map_icon.png', width: 24, height: 24,
              errorBuilder: (context, error, stack) => const Icon(Icons.map_rounded, size: 24, color: Color(0xFF3A1D1D))),
            const SizedBox(width: 10),
            const Text('카카오맵에서 길찾기',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF3A1D1D), letterSpacing: -0.3)),
            const SizedBox(width: 8),
            const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF3A1D1D)),
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final List<Widget> children;
  const _InfoCard({required this.icon, required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: const Color(0xFF1565C0).withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 6),
            Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary, letterSpacing: 0.2)),
          ]),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

class _PriceInfoCard extends StatelessWidget {
  final String priceInfo;
  const _PriceInfoCard({required this.priceInfo});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF0),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFE082), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.monetization_on_rounded, size: 16, color: Color(0xFFF57F17)),
            const SizedBox(width: 6),
            const Text('이용요금', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFF57F17), letterSpacing: 0.2)),
          ]),
          const SizedBox(height: 10),
          Text(priceInfo, style: const TextStyle(fontSize: 14, color: Color(0xFF4A4A6A), height: 1.5)),
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.info_outline_rounded, size: 13, color: Color(0xFFBFAB50)),
            const SizedBox(width: 4),
            const Expanded(
              child: Text(
                '요금 정보는 실제와 다를 수 있습니다. 방문 전 반드시 확인하세요.',
                style: TextStyle(fontSize: 11, color: Color(0xFFBFAB50)),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String value;
  const _Row({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 56, child: Text(label, style: const TextStyle(fontSize: 13, color: Color(0xFF8888AA)))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF1A1A2E)))),
        ],
      ),
    );
  }
}

// ── 운영 정보 섹션 ─────────────────────────────────────────

class _OperationSection extends StatefulWidget {
  final SwimmingPool pool;
  const _OperationSection({required this.pool});

  @override
  State<_OperationSection> createState() => _OperationSectionState();
}

class _OperationSectionState extends State<_OperationSection> {
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: OperationCatalog.instance,
      builder: (context, _) {
        final op = OperationCatalog.instance.operations[widget.pool.stableKey];
        final hasInfo = op != null && op.hasAnyInfo;
        return _InfoCard(
          icon: Icons.schedule_rounded,
          title: '운영 정보',
          children: [
            if (!hasInfo)
              const Padding(
                padding: EdgeInsets.only(bottom: 4),
                child: Text('등록된 운영 정보가 없습니다.\n운영시간을 알고 계시면 알려주세요!',
                    style: TextStyle(fontSize: 13, color: Color(0xFF8888AA), height: 1.4)),
              )
            else ...[
              OperationSummary(operation: op, calendar: OperationCatalog.instance.calendar, showToday: true),
              if (op.verifiedOn != null) Text('공식 확인일: ${dateKey(op.verifiedOn!)}', style: const TextStyle(fontSize: 12)),
              if (op.sourceTitle != null) Text(op.sourceTitle!, style: const TextStyle(fontSize: 12)),
              if (op.sourceUri != null) TextButton.icon(
                icon: const Icon(Icons.open_in_new, size: 16), label: const Text('공식 안내 원문'),
                onPressed: () async {
                  try {
                    if (await launchUrl(op.sourceUri!, mode: LaunchMode.externalApplication)) {
                      UsageMetrics.instance.sourceOpened(widget.pool);
                    } else { throw StateError('unavailable'); }
                  } catch (_) {
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('공식 안내를 열 수 없습니다.')));
                  }
                }),
              ...op.hourRows.map((r) => _Row(label: r.$1, value: r.$2)),
              if (op.closedDays != null) _Row(label: '휴관일', value: op.closedDays!),
              const SizedBox(height: 8),
              if (op.verifiedOn == null) _FreshnessLine(op: op),
              TextButton.icon(onPressed: _reportIssue, icon: const Icon(Icons.flag_outlined, size: 16), label: const Text('운영 정보 오류 신고')),
            ],
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: () => _startSubmit(op),
                icon: Icon(hasInfo ? Icons.edit_rounded : Icons.add_rounded, size: 16),
                label: Text(
                  PoolOperationService.isAdmin
                      ? (hasInfo ? '운영 정보 수정' : '운영 정보 입력')
                      : (hasInfo ? '수정 제안하기' : '운영 정보 제안하기'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _reportIssue() async {
    final reason = await showModalBottomSheet<String>(context: context, builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(padding: EdgeInsets.all(16), child: Text('어떤 정보가 다른가요?')),
        for (final e in OperationReportService.reasons.entries)
          ListTile(title: Text(e.value), onTap: () => Navigator.pop(ctx, e.key)),
      ])));
    if (reason == null) return;
    try {
      if (!AuthService.isSignedIn && await AuthService.signInWithGoogle() == null) return;
      await OperationReportService.submit(widget.pool, reason);
      UsageMetrics.instance.reportSubmitted(widget.pool, reason);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('신고를 접수했습니다. 확인 후 수정하겠습니다.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('신고를 접수하지 못했습니다. 다시 시도해주세요.')));
    }
  }

  /// 로그인 → 닉네임 확인 → 입력 폼
  Future<void> _startSubmit(PoolOperation? current) async {
    if (!AuthService.isSignedIn) {
      try {
        final user = await AuthService.signInWithGoogle();
        if (user == null) return;
      } catch (e) {
        debugPrint('운영정보 로그인 실패: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('로그인에 실패했습니다.')),
          );
        }
        return;
      }
    }
    if (!mounted) return;

    var nickname = await AuthService.getNickname();
    if (!mounted) return;
    if (nickname == null || nickname.isEmpty) {
      nickname = await _askNickname();
      if (nickname == null || !mounted) return;
    }
    await _showForm(current, nickname);
  }

  /// 닉네임이 없으면 입력받아 저장하고 반환
  Future<String?> _askNickname() async {
    final controller = TextEditingController();
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(20, 24, 20,
            MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('닉네임 등록',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF1A1A2E))),
            const SizedBox(height: 8),
            const Text('제공자로 표시될 닉네임을 입력해주세요.',
                style: TextStyle(fontSize: 13, color: Color(0xFF8888AA))),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              maxLength: 20,
              autofocus: true,
              decoration: InputDecoration(
                hintText: '닉네임 (2~20자)',
                hintStyle: const TextStyle(color: Color(0xFFBBC4D8)),
                filled: true,
                fillColor: const Color(0xFFF0F4FF),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.all(14),
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  final v = controller.text.trim();
                  if (v.length < 2) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('닉네임은 2자 이상 입력해주세요.')),
                    );
                    return;
                  }
                  Navigator.pop(ctx, v);
                },
                child: const Text('등록하고 계속'),
              ),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result != null) await AuthService.setNickname(result);
    return result;
  }

  Future<void> _showForm(PoolOperation? current, String nickname) async {
    final weekday = TextEditingController(text: current?.weekday ?? '');
    final saturday = TextEditingController(text: current?.saturday ?? '');
    final sunday = TextEditingController(text: current?.sunday ?? '');
    final holiday = TextEditingController(text: current?.holiday ?? '');
    final closed = TextEditingController(text: current?.closedDays ?? '');
    final isAdmin = PoolOperationService.isAdmin;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(20, 20, 20,
            MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Text('운영 정보',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF1A1A2E))),
                const Spacer(),
                Text(nickname, style: const TextStyle(fontSize: 13, color: Color(0xFF8888AA))),
              ]),
              const SizedBox(height: 4),
              Text(
                isAdmin
                    ? '입력한 내용이 바로 반영됩니다.'
                    : '아는 항목만 채워주세요. 검토 후 반영됩니다.',
                style: const TextStyle(fontSize: 13, color: Color(0xFF8888AA)),
              ),
              const SizedBox(height: 16),
              _OpField(label: '평일', controller: weekday, hint: '예) 06:00~22:00'),
              _OpField(label: '토요일', controller: saturday, hint: '예) 08:00~18:00'),
              _OpField(label: '일요일', controller: sunday, hint: '예) 휴무'),
              _OpField(label: '공휴일', controller: holiday, hint: '예) 09:00~17:00'),
              _OpField(label: '휴관일', controller: closed, hint: '예) 매주 월요일, 1월 1일'),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    final anyFilled = [weekday, saturday, sunday, holiday, closed]
                        .any((c) => c.text.trim().isNotEmpty);
                    if (!anyFilled) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(content: Text('최소 한 항목은 입력해주세요.')),
                      );
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  child: Text(isAdmin ? '반영하기' : '제안 보내기'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    String? v(TextEditingController c) {
      final t = c.text.trim();
      return t.isEmpty ? null : t;
    }

    final op = PoolOperation(
      poolId: widget.pool.stableKey,
      weekday: v(weekday),
      saturday: v(saturday),
      sunday: v(sunday),
      holiday: v(holiday),
      closedDays: v(closed),
    );
    for (final c in [weekday, saturday, sunday, holiday, closed]) {
      c.dispose();
    }
    if (confirmed != true) return;

    try {
      final applied = await PoolOperationService.submit(
        poolId: widget.pool.stableKey,
        poolName: widget.pool.name,
        operation: op,
        userId: AuthService.currentUser!.uid,
        userName: nickname,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(applied ? '운영 정보를 반영했습니다.' : '제안이 접수되었습니다. 검토 후 반영됩니다.'),
      ));
    } catch (e) {
      debugPrint('운영정보 저장 실패: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('저장에 실패했습니다. 잠시 후 다시 시도해주세요.')),
        );
      }
    }
  }
}

class _FreshnessLine extends StatelessWidget {
  final PoolOperation op;
  const _FreshnessLine({required this.op});

  @override
  Widget build(BuildContext context) {
    final stale = op.isStale;
    final color = stale ? const Color(0xFFF57F17) : Colors.grey.shade500;
    final parts = <String>[
      if (op.freshnessLabel != null) op.freshnessLabel!,
      if (op.submittedByName != null) '${op.submittedByName} 제공',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(stale ? Icons.warning_amber_rounded : Icons.update_rounded, size: 13, color: color),
          const SizedBox(width: 4),
          Expanded(child: Text(parts.join(' · '), style: TextStyle(fontSize: 11, color: color))),
        ]),
        if (stale)
          Padding(
            padding: const EdgeInsets.only(top: 2, left: 17),
            child: Text('오래된 정보입니다. 방문 전 확인해주세요.',
                style: TextStyle(fontSize: 11, color: color)),
          ),
      ],
    );
  }
}

class _OpField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String hint;
  const _OpField({required this.label, required this.controller, required this.hint});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(label,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF4A4A6A))),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              maxLength: 500,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(color: Color(0xFFBBC4D8), fontSize: 13),
                filled: true,
                fillColor: const Color(0xFFF0F4FF),
                counterText: '',
                isDense: true,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── 리뷰 섹션 ──────────────────────────────────────────────

class _ReviewSection extends StatefulWidget {
  /// SwimmingPool.stableKey (= pools.json의 pool_id)
  final String poolId;
  const _ReviewSection({required this.poolId});

  @override
  State<_ReviewSection> createState() => _ReviewSectionState();
}

class _ReviewSectionState extends State<_ReviewSection> {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 헤더
        Row(
          children: [
            Icon(Icons.rate_review_rounded, size: 16, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 6),
            Text('리뷰', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
            const Spacer(),
            // 로그인 상태에 따라 리뷰 작성 버튼
            StreamBuilder<User?>(
              stream: AuthService.authStateChanges,
              builder: (context, authSnapshot) {
                if (authSnapshot.data != null) {
                  return TextButton.icon(
                    onPressed: () => _ensureNicknameAndWrite(context),
                    icon: const Icon(Icons.edit_rounded, size: 16),
                    label: const Text('리뷰 쓰기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  );
                }
                return TextButton.icon(
                  onPressed: () => _signInAndWrite(context),
                  icon: const Icon(Icons.login_rounded, size: 16),
                  label: const Text('로그인하고 리뷰 쓰기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        // 리뷰 목록
        StreamBuilder<List<Review>>(
          stream: ReviewService.reviewsStream(widget.poolId),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: Padding(
                padding: EdgeInsets.all(20),
                child: CircularProgressIndicator(strokeWidth: 2),
              ));
            }
            if (snapshot.hasError) {
              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Center(child: Text('리뷰를 불러올 수 없습니다.', style: TextStyle(fontSize: 13, color: Color(0xFF8888AA)))),
              );
            }
            final reviews = snapshot.data ?? [];
            if (reviews.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(color: const Color(0xFF1565C0).withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2))],
                ),
                child: const Center(
                  child: Column(
                    children: [
                      Icon(Icons.chat_bubble_outline_rounded, size: 32, color: Color(0xFFBBC4D8)),
                      SizedBox(height: 8),
                      Text('아직 리뷰가 없습니다', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF8888AA))),
                      SizedBox(height: 4),
                      Text('첫 번째 리뷰를 남겨보세요!', style: TextStyle(fontSize: 12, color: Color(0xFFBBC4D8))),
                    ],
                  ),
                ),
              );
            }

            // 평균 별점
            final avgRating = reviews.map((r) => r.rating).reduce((a, b) => a + b) / reviews.length;

            return Column(
              children: [
                // 평균 별점 카드
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [BoxShadow(color: const Color(0xFF1565C0).withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2))],
                  ),
                  child: Row(
                    children: [
                      Text(avgRating.toStringAsFixed(1), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Color(0xFFF57F17))),
                      const SizedBox(width: 8),
                      _StarRating(rating: avgRating, size: 18),
                      const Spacer(),
                      Text('${reviews.length}개 리뷰', style: const TextStyle(fontSize: 13, color: Color(0xFF8888AA))),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // 리뷰 리스트
                ...reviews.map((review) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ReviewCard(review: review, onDelete: () => _deleteReview(review)),
                )),
              ],
            );
          },
        ),
        // 리뷰 하단 광고
        const SizedBox(height: 16),
        const Center(child: AdBannerWidget()),
      ],
    );
  }

  Future<void> _signInAndWrite(BuildContext context) async {
    try {
      final user = await AuthService.signInWithGoogle();
      if (user != null && context.mounted) {
        await _ensureNicknameAndWrite(context);
      }
    } catch (e) {
      debugPrint('Google 로그인 실패: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('로그인에 실패했습니다. ($e)')),
        );
      }
    }
  }

  /// 닉네임이 있으면 바로 리뷰 작성, 없으면 닉네임 등록 후 리뷰 작성
  Future<void> _ensureNicknameAndWrite(BuildContext context) async {
    final nickname = await AuthService.getNickname();
    if (!context.mounted) return;
    if (nickname != null && nickname.isNotEmpty) {
      _showWriteReviewDialog(context, nickname);
    } else {
      _showNicknameDialog(context);
    }
  }

  void _showNicknameDialog(BuildContext context) {
    final controller = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: EdgeInsets.fromLTRB(20, 24, 20, MediaQuery.of(context).viewInsets.bottom + 20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('닉네임 등록', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF1A1A2E))),
            const SizedBox(height: 8),
            const Text('리뷰에 표시될 닉네임을 입력해주세요.', style: TextStyle(fontSize: 13, color: Color(0xFF8888AA))),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              maxLength: 20,
              autofocus: true,
              decoration: InputDecoration(
                hintText: '닉네임 (2~20자)',
                hintStyle: const TextStyle(color: Color(0xFFBBC4D8)),
                filled: true,
                fillColor: const Color(0xFFF0F4FF),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.all(14),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  final nickname = controller.text.trim();
                  if (nickname.length < 2) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('닉네임은 2자 이상 입력해주세요.')),
                    );
                    return;
                  }
                  await AuthService.setNickname(nickname);
                  if (context.mounted) {
                    Navigator.pop(context);
                    _showWriteReviewDialog(context, nickname);
                  }
                },
                child: const Text('등록하고 리뷰 쓰기'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showWriteReviewDialog(BuildContext context, String nickname) {
    double selectedRating = 5.0;
    final contentController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Container(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).padding.bottom + 20,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text('리뷰 작성', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF1A1A2E))),
                  const Spacer(),
                  Text(nickname, style: const TextStyle(fontSize: 13, color: Color(0xFF8888AA))),
                ],
              ),
              const SizedBox(height: 16),
              // 별점 선택
              Row(
                children: [
                  const Text('별점', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF4A4A6A))),
                  const SizedBox(width: 12),
                  ...List.generate(5, (i) {
                    final starValue = i + 1.0;
                    return GestureDetector(
                      onTap: () => setSheetState(() => selectedRating = starValue),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Icon(
                          starValue <= selectedRating ? Icons.star_rounded : Icons.star_outline_rounded,
                          color: const Color(0xFFF57F17),
                          size: 32,
                        ),
                      ),
                    );
                  }),
                ],
              ),
              const SizedBox(height: 16),
              // 내용 입력
              TextField(
                controller: contentController,
                maxLines: 4,
                maxLength: 500,
                decoration: InputDecoration(
                  hintText: '수영장 경험을 공유해주세요...',
                  hintStyle: const TextStyle(color: Color(0xFFBBC4D8)),
                  filled: true,
                  fillColor: const Color(0xFFF0F4FF),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.all(14),
                ),
              ),
              const SizedBox(height: 12),
              // 제출 버튼
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    final content = contentController.text.trim();
                    if (content.isEmpty) return;
                    final user = AuthService.currentUser!;
                    await ReviewService.addReview(
                      poolId: widget.poolId,
                      userId: user.uid,
                      userName: nickname,
                      userPhotoUrl: user.photoURL,
                      rating: selectedRating,
                      content: content,
                    );
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('리뷰 등록'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteReview(Review review) async {
    final user = AuthService.currentUser;
    if (user == null || user.uid != review.userId) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('리뷰 삭제'),
        content: const Text('이 리뷰를 삭제하시겠습니까?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('삭제', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (confirmed == true) {
      await ReviewService.deleteReview(review.id);
    }
  }
}

class _StarRating extends StatelessWidget {
  final double rating;
  final double size;
  const _StarRating({required this.rating, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final starValue = i + 1.0;
        if (starValue <= rating) {
          return Icon(Icons.star_rounded, size: size, color: const Color(0xFFF57F17));
        } else if (starValue - 0.5 <= rating) {
          return Icon(Icons.star_half_rounded, size: size, color: const Color(0xFFF57F17));
        }
        return Icon(Icons.star_outline_rounded, size: size, color: const Color(0xFFBBC4D8));
      }),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  final Review review;
  final VoidCallback onDelete;
  const _ReviewCard({required this.review, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final isOwner = AuthService.currentUser?.uid == review.userId;
    final timeAgo = _formatTimeAgo(review.createdAt);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: const Color(0xFF1565C0).withValues(alpha: 0.04), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // 프로필 이미지
              CircleAvatar(
                radius: 14,
                backgroundColor: const Color(0xFFE0E6F0),
                backgroundImage: review.userPhotoUrl != null ? NetworkImage(review.userPhotoUrl!) : null,
                child: review.userPhotoUrl == null
                    ? const Icon(Icons.person_rounded, size: 16, color: Color(0xFF8888AA))
                    : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(review.userName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1A1A2E))),
                    Row(
                      children: [
                        _StarRating(rating: review.rating, size: 12),
                        const SizedBox(width: 6),
                        Text(timeAgo, style: const TextStyle(fontSize: 11, color: Color(0xFFBBC4D8))),
                      ],
                    ),
                  ],
                ),
              ),
              if (isOwner)
                IconButton(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFBBC4D8)),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: '삭제',
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(review.content, style: const TextStyle(fontSize: 13, color: Color(0xFF4A4A6A), height: 1.5)),
        ],
      ),
    );
  }

  String _formatTimeAgo(DateTime dateTime) {
    final diff = DateTime.now().difference(dateTime);
    if (diff.inDays > 365) return '${diff.inDays ~/ 365}년 전';
    if (diff.inDays > 30) return '${diff.inDays ~/ 30}개월 전';
    if (diff.inDays > 0) return '${diff.inDays}일 전';
    if (diff.inHours > 0) return '${diff.inHours}시간 전';
    if (diff.inMinutes > 0) return '${diff.inMinutes}분 전';
    return '방금 전';
  }
}
