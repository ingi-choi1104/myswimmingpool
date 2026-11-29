import 'package:flutter/material.dart';
import '../services/operation_report_service.dart';

class OperationReportsScreen extends StatelessWidget {
  const OperationReportsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('운영 정보 오류 신고')),
    body: StreamBuilder(
      stream: OperationReportService.pending(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('신고를 불러오지 못했습니다.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snapshot.data!.docs;
        if (docs.isEmpty) return const Center(child: Text('검토할 오류 신고가 없습니다.'));
        return ListView(
          children: docs.map((doc) {
            final data = doc.data();
            return ListTile(
              title: Text(data['poolName'] as String? ?? doc.id),
              subtitle: Text(
                '${OperationReportService.reasons[data['reason']] ?? data['reason']}\n${data['poolId']}',
              ),
              trailing: TextButton(
                child: const Text('확인 완료'),
                onPressed: () async {
                  try {
                    await OperationReportService.resolve(doc.id);
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('처리하지 못했습니다. 다시 시도해주세요.')),
                      );
                    }
                  }
                },
              ),
            );
          }).toList(),
        );
      },
    ),
  );
}
