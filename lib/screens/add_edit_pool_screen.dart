import 'package:flutter/material.dart';
import '../models/swimming_pool.dart';
import '../database/database_helper.dart';

class AddEditPoolScreen extends StatefulWidget {
  final SwimmingPool? pool;

  const AddEditPoolScreen({super.key, this.pool});

  @override
  State<AddEditPoolScreen> createState() => _AddEditPoolScreenState();
}

class _AddEditPoolScreenState extends State<AddEditPoolScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _websiteCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String _selectedRegion = kRegions.first;
  double? _selectedLaneLength;
  int? _laneCount;

  bool get _isEditing => widget.pool != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      final p = widget.pool!;
      _nameCtrl.text = p.name;
      _addressCtrl.text = p.address;
      _cityCtrl.text = p.city;
      _phoneCtrl.text = p.phone ?? '';
      _websiteCtrl.text = p.website ?? '';
      _notesCtrl.text = p.notes ?? '';
      _selectedRegion = p.region;
      _selectedLaneLength = p.laneLength;
      _laneCount = p.laneCount;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _phoneCtrl.dispose();
    _websiteCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final pool = SwimmingPool(
      id: widget.pool?.id,
      name: _nameCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      region: _selectedRegion,
      city: _cityCtrl.text.trim(),
      laneLength: _selectedLaneLength,
      laneCount: _laneCount,
      phone: _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
      website:
          _websiteCtrl.text.trim().isEmpty ? null : _websiteCtrl.text.trim(),
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      dataSource: _isEditing ? widget.pool!.dataSource : '사용자입력',
    );

    if (_isEditing) {
      await DatabaseHelper.instance.updatePool(pool);
    } else {
      await DatabaseHelper.instance.insertPool(pool);
    }

    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? '수영장 수정' : '수영장 추가'),
        actions: [
          IconButton(icon: const Icon(Icons.check), onPressed: _save),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 기본 정보
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: '수영장 이름 *',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '이름을 입력하세요' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _selectedRegion,
              decoration: const InputDecoration(
                labelText: '시/도 *',
                border: OutlineInputBorder(),
              ),
              items: kRegions
                  .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                  .toList(),
              onChanged: (v) => setState(() => _selectedRegion = v!),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _cityCtrl,
              decoration: const InputDecoration(
                labelText: '시/군/구 *',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '시/군/구를 입력하세요' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _addressCtrl,
              decoration: const InputDecoration(
                labelText: '상세 주소 *',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '주소를 입력하세요' : null,
            ),

            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),

            // 레인 정보 (선택)
            Row(
              children: [
                Text('레인 정보',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(width: 8),
                Chip(
                  label: const Text('선택'),
                  padding: EdgeInsets.zero,
                  labelPadding:
                      const EdgeInsets.symmetric(horizontal: 8),
                  side: BorderSide.none,
                  backgroundColor:
                      Theme.of(context).colorScheme.surfaceContainerHighest,
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 레인 길이
            Text('레인 길이',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.outline,
                    )),
            const SizedBox(height: 8),
            Row(
              children: [
                ...[null, ...kLaneLengths].map((length) {
                  final selected = _selectedLaneLength == length;
                  final labelText =
                      length == null ? '모름' : '${length.toInt()}m';
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(labelText),
                      selected: selected,
                      onSelected: (_) =>
                          setState(() => _selectedLaneLength = length),
                    ),
                  );
                }),
              ],
            ),
            const SizedBox(height: 16),

            // 레인 수
            Text('레인 수',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.outline,
                    )),
            const SizedBox(height: 8),
            Row(
              children: [
                IconButton.outlined(
                  icon: const Icon(Icons.remove),
                  onPressed: _laneCount != null && _laneCount! > 1
                      ? () => setState(() => _laneCount = _laneCount! - 1)
                      : null,
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 80,
                  child: Text(
                    _laneCount == null ? '모름' : '$_laneCount 레인',
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 12),
                IconButton.outlined(
                  icon: const Icon(Icons.add),
                  onPressed: () => setState(
                      () => _laneCount = (_laneCount ?? 0) + 1),
                ),
                if (_laneCount != null)
                  TextButton(
                    onPressed: () => setState(() => _laneCount = null),
                    child: const Text('초기화'),
                  ),
              ],
            ),

            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),

            // 추가 정보
            Text('추가 정보 (선택)',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phoneCtrl,
              decoration: const InputDecoration(
                labelText: '전화번호',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _websiteCtrl,
              decoration: const InputDecoration(
                labelText: '웹사이트',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesCtrl,
              decoration: const InputDecoration(
                labelText: '비고',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save),
              label: Text(_isEditing ? '수정 저장' : '추가'),
            ),
          ],
        ),
      ),
    );
  }
}
