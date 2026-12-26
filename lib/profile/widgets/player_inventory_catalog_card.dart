import 'package:flutter/material.dart';

import '../models/player_inventory_catalog.dart';

/// بطاقة مخزون الحقيبة القابلة للفتح والإغلاق (22 فئة معتمدة)
/// - الحقول اختيارية وتبدأ فارغة تماماً دون أصفار افتراضية.
/// - تدعم قواعد التحويل المعتمدة: 50 دمعة بطل = 1 قطرة ممالك، 1 Super VIP = 3 VIP عادي.
class PlayerInventoryCatalogCard extends StatefulWidget {
  final PlayerInventoryCatalog catalog;
  final ValueChanged<PlayerInventoryCatalog> onSaveCatalog;

  const PlayerInventoryCatalogCard({
    super.key,
    required this.catalog,
    required this.onSaveCatalog,
  });

  @override
  State<PlayerInventoryCatalogCard> createState() =>
      _PlayerInventoryCatalogCardState();
}

class _PlayerInventoryCatalogCardState
    extends State<PlayerInventoryCatalogCard> {
  late final TextEditingController _heroTearsCtrl;
  late final TextEditingController _kingdomDropsCtrl;
  late final TextEditingController _palaceDropsCtrl;
  late final TextEditingController _regularVipCtrl;
  late final TextEditingController _superVipCtrl;
  late final TextEditingController _regularMedalsCtrl;
  late final TextEditingController _advancedMedalsCtrl;
  late final TextEditingController _legendaryCtrl;
  late final TextEditingController _ssCtrl;
  late final TextEditingController _tripleSCtrl;
  final Map<String, TextEditingController> _catCtrls = {};
  String _searchQuery = '';
  String _selectedGroup = 'الكل';

  @override
  void initState() {
    super.initState();
    final c = widget.catalog;
    _heroTearsCtrl = TextEditingController(
      text: c.heroTearsCount != null ? '${c.heroTearsCount}' : '',
    );
    _kingdomDropsCtrl = TextEditingController(
      text: c.kingdomDropsCount != null ? '${c.kingdomDropsCount}' : '',
    );
    _palaceDropsCtrl = TextEditingController(
      text: c.palaceDropsCount != null ? '${c.palaceDropsCount}' : '',
    );
    _regularVipCtrl = TextEditingController(
      text: c.regularVipCount != null ? '${c.regularVipCount}' : '',
    );
    _superVipCtrl = TextEditingController(
      text: c.superVipCount != null ? '${c.superVipCount}' : '',
    );
    _regularMedalsCtrl = TextEditingController(
      text: c.regularMedalsCount != null ? '${c.regularMedalsCount}' : '',
    );
    _advancedMedalsCtrl = TextEditingController(
      text: c.advancedMedalsCount != null ? '${c.advancedMedalsCount}' : '',
    );
    _legendaryCtrl = TextEditingController(
      text: c.legendaryPiecesCount != null ? '${c.legendaryPiecesCount}' : '',
    );
    _ssCtrl = TextEditingController(
      text: c.ssPiecesCount != null ? '${c.ssPiecesCount}' : '',
    );
    _tripleSCtrl = TextEditingController(
      text: c.tripleSPiecesCount != null ? '${c.tripleSPiecesCount}' : '',
    );
    for (final spec in kApprovedInventoryCategories) {
      final val = c.quantities[spec.key];
      _catCtrls[spec.key] = TextEditingController(
        text: val != null ? '$val' : '',
      );
    }
  }

  @override
  void dispose() {
    _heroTearsCtrl.dispose();
    _kingdomDropsCtrl.dispose();
    _palaceDropsCtrl.dispose();
    _regularVipCtrl.dispose();
    _superVipCtrl.dispose();
    _regularMedalsCtrl.dispose();
    _advancedMedalsCtrl.dispose();
    _legendaryCtrl.dispose();
    _ssCtrl.dispose();
    _tripleSCtrl.dispose();
    for (final ctrl in _catCtrls.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  int? _parseNullable(TextEditingController ctrl) {
    final t = ctrl.text.trim();
    if (t.isEmpty) return null;
    final parsed = int.tryParse(t);
    if (parsed == null || parsed < 0) return null;
    return parsed;
  }

  void _emitSave() {
    final quantities = <String, int?>{};
    for (final entry in _catCtrls.entries) {
      final v = _parseNullable(entry.value);
      if (v != null) quantities[entry.key] = v;
    }
    widget.onSaveCatalog(
      PlayerInventoryCatalog(
        quantities: quantities,
        regularVipCount: _parseNullable(_regularVipCtrl),
        superVipCount: _parseNullable(_superVipCtrl),
        heroTearsCount: _parseNullable(_heroTearsCtrl),
        kingdomDropsCount: _parseNullable(_kingdomDropsCtrl),
        palaceDropsCount: _parseNullable(_palaceDropsCtrl),
        regularMedalsCount: _parseNullable(_regularMedalsCtrl),
        advancedMedalsCount: _parseNullable(_advancedMedalsCtrl),
        legendaryPiecesCount: _parseNullable(_legendaryCtrl),
        ssPiecesCount: _parseNullable(_ssCtrl),
        tripleSPiecesCount: _parseNullable(_tripleSCtrl),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tears = _parseNullable(_heroTearsCtrl);
    final dropsFromTears = PlayerInventoryCatalog.heroTearsToKingdomDrops(
      tears,
    );
    final regVip = _parseNullable(_regularVipCtrl);
    final supVip = _parseNullable(_superVipCtrl);
    final effectiveVip = (regVip == null && supVip == null)
        ? null
        : (regVip ?? 0) +
              (PlayerInventoryCatalog.superVipToRegularVip(supVip) ?? 0);

    return Card(
      key: const Key('inventory_catalog_card'),
      margin: const EdgeInsets.only(bottom: 14),
      child: ExpansionTile(
        leading: const Icon(Icons.backpack_outlined),
        title: const Text(
          'الحقيبة ومواد التطوير (22 فئة)',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        subtitle: const Text(
          'أدخل ما يتوفر لديك فقط — الحقول غير المدخلة تبقى فارغة',
          style: TextStyle(fontSize: 11),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        children: [
          const Divider(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('inv_hero_tears_field'),
                  controller: _heroTearsCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'دموع الأبطال',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  key: const Key('inv_kingdom_drops_field'),
                  controller: _kingdomDropsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'قطرات الممالك',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  key: const Key('inv_palace_drops_field'),
                  controller: _palaceDropsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'قطرات القصر',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          if (dropsFromTears != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'تحويل دموع الأبطال (50 = 1 قطرة ممالك): $dropsFromTears قطرة ممالك',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('inv_regular_vip_field'),
                  controller: _regularVipCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'VIP عادي',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  key: const Key('inv_super_vip_field'),
                  controller: _superVipCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Super VIP (×3)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          if (effectiveVip != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'إجمالي معادل VIP العادي: $effectiveVip',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('inv_legendary_pieces_field'),
                  controller: _legendaryCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'القطع الأسطورية',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  key: const Key('inv_ss_pieces_field'),
                  controller: _ssCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'قطع SS',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  key: const Key('inv_triple_s_pieces_field'),
                  controller: _tripleSCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'قطع Triple S',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('inv_catalog_search_field'),
            onChanged: (v) => setState(() => _searchQuery = v.trim()),
            decoration: const InputDecoration(
              hintText: 'بحث في فئات الحقيبة...',
              prefixIcon: Icon(Icons.search, size: 18),
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                'الكل',
                ...kApprovedInventoryCategories
                    .map((e) => e.groupArabic)
                    .toSet(),
              ].map((grp) {
                final selected = _selectedGroup == grp;
                return Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    key: Key('inv_group_chip_$grp'),
                    label: Text(grp, style: const TextStyle(fontSize: 11)),
                    selected: selected,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _selectedGroup = grp),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          ...kApprovedInventoryCategories.where((spec) {
            if (_selectedGroup != 'الكل' &&
                spec.groupArabic != _selectedGroup) {
              return false;
            }
            if (_searchQuery.isNotEmpty) {
              final q = _searchQuery.toLowerCase();
              return spec.titleArabic.toLowerCase().contains(q) ||
                  spec.groupArabic.toLowerCase().contains(q);
            }
            return true;
          }).map(
            (spec) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextFormField(
                key: Key('inv_cat_${spec.key}'),
                controller: _catCtrls[spec.key],
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: spec.titleArabic,
                  helperText: spec.pendingDetails
                      ? '${spec.groupArabic} • التفاصيل الدقيقة معلقة حتى الاعتماد'
                      : spec.groupArabic,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: OutlinedButton.icon(
              key: const Key('save_inventory_catalog_btn'),
              onPressed: _emitSave,
              icon: const Icon(Icons.save_outlined, size: 16),
              label: const Text('حفظ بيانات الحقيبة'),
            ),
          ),
        ],
      ),
    );
  }
}
