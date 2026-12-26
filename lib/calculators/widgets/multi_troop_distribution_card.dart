import 'package:flutter/material.dart';

/// بطاقة توزيع التدريب أو العلاج على أكثر من نوع جيش (بالتساوي أو مخصص + جدول ملخص)
class MultiTroopDistributionCard extends StatefulWidget {
  final String title;
  final String unitLabel;
  final double totalAvailable;
  final bool isDarkMode;

  const MultiTroopDistributionCard({
    super.key,
    required this.title,
    required this.unitLabel,
    required this.totalAvailable,
    this.isDarkMode = false,
  });

  @override
  State<MultiTroopDistributionCard> createState() =>
      _MultiTroopDistributionCardState();
}

class _MultiTroopDistributionCardState
    extends State<MultiTroopDistributionCard> {
  static const _troopTypes = [
    ('infantry', 'مشاة'),
    ('archers', 'رماة'),
    ('cavalry', 'فرسان'),
    ('chariots', 'عربات'),
  ];

  final Set<String> _selectedTroops = {'infantry', 'archers'};
  bool _equalSplit = true;
  final Map<String, TextEditingController> _customCtrls = {
    'infantry': TextEditingController(),
    'archers': TextEditingController(),
    'cavalry': TextEditingController(),
    'chariots': TextEditingController(),
  };

  @override
  void dispose() {
    for (final c in _customCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selectedList = _troopTypes
        .where((t) => _selectedTroops.contains(t.$1))
        .toList();
    final equalVal = selectedList.isEmpty
        ? 0.0
        : (widget.totalAvailable / selectedList.length);

    final allocations = <String, double>{};
    var allocatedSum = 0.0;
    for (final t in selectedList) {
      final v = _equalSplit
          ? equalVal
          : (double.tryParse(_customCtrls[t.$1]!.text.trim()) ?? 0.0);
      allocations[t.$1] = v;
      allocatedSum += v;
    }
    final diff = widget.totalAvailable - allocatedSum;

    return Card(
      margin: const EdgeInsets.only(top: 14),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: _troopTypes.map((t) {
                final sel = _selectedTroops.contains(t.$1);
                return FilterChip(
                  key: Key('multi_troop_chip_${t.$1}'),
                  label: Text(t.$2, style: const TextStyle(fontSize: 11)),
                  selected: sel,
                  onSelected: (v) {
                    setState(() {
                      if (v) {
                        _selectedTroops.add(t.$1);
                      } else if (_selectedTroops.length > 1) {
                        _selectedTroops.remove(t.$1);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  key: const Key('multi_dist_equal_chip'),
                  label: const Text('توزيع بالتساوي', style: TextStyle(fontSize: 11)),
                  selected: _equalSplit,
                  onSelected: (_) => setState(() => _equalSplit = true),
                ),
                ChoiceChip(
                  key: const Key('multi_dist_custom_chip'),
                  label: const Text('مخصص لكل نوع', style: TextStyle(fontSize: 11)),
                  selected: !_equalSplit,
                  onSelected: (_) => setState(() => _equalSplit = false),
                ),
              ],
            ),
            if (!_equalSplit) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: selectedList.map((t) {
                  return SizedBox(
                    width: 135,
                    child: TextField(
                      key: Key('multi_dist_input_${t.$1}'),
                      controller: _customCtrls[t.$1],
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: '${t.$2} (${widget.unitLabel})',
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                key: const Key('multi_dist_summary_table'),
                headingRowHeight: 34,
                dataRowMinHeight: 32,
                dataRowMaxHeight: 34,
                columnSpacing: 16,
                columns: [
                  const DataColumn(label: Text('نوع الجيش', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('الحصة (${widget.unitLabel})', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                ],
                rows: [
                  for (final t in selectedList)
                    DataRow(
                      cells: [
                        DataCell(Text(t.$2, style: const TextStyle(fontSize: 11))),
                        DataCell(Text(
                          (allocations[t.$1] ?? 0).toStringAsFixed(1),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                        )),
                      ],
                    ),
                  DataRow(
                    cells: [
                      const DataCell(Text('الإجمالي / المتبقي', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                      DataCell(Text(
                        '${allocatedSum.toStringAsFixed(1)} (${diff >= 0 ? 'فائض: ${diff.toStringAsFixed(1)}' : 'عجز: ${(-diff).toStringAsFixed(1)}'})',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: diff >= 0 ? const Color(0xFF065F46) : const Color(0xFF991B1B),
                        ),
                      )),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
