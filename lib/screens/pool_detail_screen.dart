import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/swimming_pool.dart';
import '../models/review.dart';
import '../services/auth_service.dart';
import '../services/review_service.dart';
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

  @override
  void initState() {
    super.initState();
    _pool = widget.pool;
  }

  Future<void> _sendSuggestionEmail() async {
    final subject = Uri.encodeComponent('정보 수정 제안: ${_pool.name}');
    final body = Uri.encodeComponent(
      '수영장명: ${_pool.name}\n주소: ${_pool.address}\n\n제안 내용:\n',
    );
    final uri = Uri.parse('mailto:no21kg@gmail.com?subject=$subject&body=$body');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('이메일 앱을 열 수 없습니다.')),
      );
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
                _pool.hasLaneInfo ? _LaneCard(pool: _pool) : _MissingLaneCard(onSuggest: _sendSuggestionEmail),
                const SizedBox(height: 14),
                // 카카오 지도 버튼
                _KakaoMapButton(pool: _pool),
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
                _ReviewSection(poolId: _pool.id!),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSliverHeader(BuildContext context) {
    final laneColor = _pool.hasLaneInfo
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
          icon: const Icon(Icons.tips_and_updates_outlined, color: Colors.white),
          tooltip: '정보 수정 제안',
          onPressed: _sendSuggestionEmail,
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
  const _LaneCard({required this.pool});

  Color get _color => pool.laneLength == 50 ? const Color(0xFF1565C0) : const Color(0xFF00838F);

  @override
  Widget build(BuildContext context) {
    return Container(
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
              value: '${pool.laneLength!.toInt()}m',
              label: '레인 길이',
            ),
          ),
          Container(width: 1, height: 48, color: Colors.white.withValues(alpha: 0.3)),
          Expanded(
            child: _LaneStat(
              icon: Icons.view_column_outlined,
              value: '${pool.laneCount}레인',
              label: '레인 수',
            ),
          ),
        ],
      ),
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

// ── 리뷰 섹션 ──────────────────────────────────────────────

class _ReviewSection extends StatefulWidget {
  final int poolId;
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
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('로그인에 실패했습니다.')),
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
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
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
