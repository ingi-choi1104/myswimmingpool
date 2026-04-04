import 'package:flutter/material.dart';
import '../models/swimming_pool.dart';
import '../database/database_helper.dart';

class ContributeLaneScreen extends StatefulWidget {
  final SwimmingPool pool;

  const ContributeLaneScreen({super.key, required this.pool});

  @override
  State<ContributeLaneScreen> createState() => _ContributeLaneScreenState();
}

class _ContributeLaneScreenState extends State<ContributeLaneScreen> {
  double _selectedLaneLength = 25.0;
  int _laneCount = 6;

  @override
  void initState() {
    super.initState();
    if (widget.pool.laneLength != null) {
      _selectedLaneLength = widget.pool.laneLength!;
    }
    if (widget.pool.laneCount != null) {
      _laneCount = widget.pool.laneCount!;
    }
  }

  Future<void> _save() async {
    final updated = widget.pool.copyWith(
      laneLength: _selectedLaneLength,
      laneCount: _laneCount,
      dataSource: '사용자입력',
    );
    await DatabaseHelper.instance.updatePool(updated);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('레인 정보 입력')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(Icons.pool),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.pool.name,
                              style:
                                  Theme.of(context).textTheme.titleSmall),
                          Text(
                            '${widget.pool.region} ${widget.pool.city}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline,
                      size: 16,
                      color: Theme.of(context).colorScheme.onTertiaryContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '직접 방문하거나 공식 정보로 확인한 레인 정보를 입력해주세요.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onTertiaryContainer,
                          ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            Text('레인 길이', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Row(
              children: kLaneLengths.map((length) {
                final selected = _selectedLaneLength == length;
                return Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: ChoiceChip(
                    label: Text('${length.toInt()}m',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: selected ? Colors.white : null)),
                    selected: selected,
                    selectedColor: Theme.of(context).colorScheme.primary,
                    onSelected: (_) =>
                        setState(() => _selectedLaneLength = length),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 10),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 28),
            Text('레인 수', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Row(
              children: [
                IconButton.filled(
                  icon: const Icon(Icons.remove),
                  onPressed:
                      _laneCount > 1 ? () => setState(() => _laneCount--) : null,
                ),
                const SizedBox(width: 16),
                Text(
                  '$_laneCount 레인',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(width: 16),
                IconButton.filled(
                  icon: const Icon(Icons.add),
                  onPressed: () => setState(() => _laneCount++),
                ),
              ],
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check),
                label: const Text('저장'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
