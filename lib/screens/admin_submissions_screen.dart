import 'package:flutter/material.dart';
import '../models/pool_operation.dart';
import '../services/pool_operation_service.dart';
import 'operation_reports_screen.dart';

/// 운영 정보 제안 승인 화면 (앱 소유자만 접근).
///
/// 목록 조회·승인·삭제는 Firestore 규칙(isOwner)에서도 막혀 있으므로,
/// 다른 계정으로는 여기에 들어와도 아무것도 읽거나 쓸 수 없다.
class AdminSubmissionsScreen extends StatelessWidget {
  const AdminSubmissionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F4FF),
      appBar: AppBar(
        actions: [IconButton(tooltip: '오류 신고 검토', icon: const Icon(Icons.flag_outlined),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OperationReportsScreen())))],
        title: const Text('운영 정보 제안 검토'),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      body: StreamBuilder<List<PoolOperationSubmission>>(
        stream: PoolOperationService.pendingSubmissions(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('제안을 불러올 수 없습니다.\n${snapshot.error}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: Color(0xFF8888AA))),
              ),
            );
          }
          final items = snapshot.data ?? const <PoolOperationSubmission>[];
          if (items.isEmpty) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.inbox_rounded, size: 48, color: Color(0xFFBBC4D8)),
                  SizedBox(height: 12),
                  Text('검토할 제안이 없습니다',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF4A4A6A))),
                ],
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (ctx, i) => _SubmissionCard(submission: items[i]),
          );
        },
      ),
    );
  }
}

class _SubmissionCard extends StatefulWidget {
  final PoolOperationSubmission submission;
  const _SubmissionCard({required this.submission});

  @override
  State<_SubmissionCard> createState() => _SubmissionCardState();
}

class _SubmissionCardState extends State<_SubmissionCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String doneMessage) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(doneMessage)));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('처리에 실패했습니다: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.submission;
    final op = s.operation;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFF1565C0).withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.poolName,
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF1A1A2E))),
          const SizedBox(height: 2),
          Text('${s.userName} · ${s.poolId}',
              style: const TextStyle(fontSize: 11, color: Color(0xFF8888AA))),
          const SizedBox(height: 12),
          ...op.hourRows.map((r) => _KV(label: r.$1, value: r.$2)),
          if (op.closedDays != null) _KV(label: '휴관일', value: op.closedDays!),
          const SizedBox(height: 12),
          if (_busy)
            const Center(
                child: Padding(
                    padding: EdgeInsets.all(4),
                    child: SizedBox(
                        width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))))
          else
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _run(
                        () => PoolOperationService.reject(s.id), '제안을 거절했습니다.'),
                    child: const Text('거절'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _run(
                        () => PoolOperationService.approve(s), '승인해 반영했습니다.'),
                    child: const Text('승인'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _KV extends StatelessWidget {
  final String label;
  final String value;
  const _KV({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 56,
              child: Text(label,
                  style: const TextStyle(fontSize: 13, color: Color(0xFF8888AA)))),
          Expanded(
              child: Text(value,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF1A1A2E)))),
        ],
      ),
    );
  }
}
