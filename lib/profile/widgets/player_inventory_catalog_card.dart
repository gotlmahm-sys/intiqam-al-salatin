import '../../core/widgets/unified_arabic_number.dart';

import 'package:flutter/material.dart';

import '../models/player_inventory_catalog.dart';

/// بطاقة مخزون الحقيبة القابلة للفتح والإغلاق (22 فئة معتمدة)
/// - الحقول اختيارية وتبدأ فارغة تماماً دون أصفار افتراضية.
/// - تدعم قواعد التحويل المعتمدة: 50 دمعة بطل = 1 قطرة ممالك، 1 Super VIP = 3 VIP عادي.
class PlayerInventoryCatalogCard extends StatefulWidget {
  final String? group;
  final PlayerInventoryCatalog catalog;
  final ValueChanged<PlayerInventoryCatalog> onSaveCatalog;

  const PlayerInventoryCatalogCard({
    super.key,
    required this.catalog,
    this.group,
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
    _selectedGroup = widget.group ?? 'الكل';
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

  Widget _quantity(Key key, String label, TextEditingController ctrl) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: UnifiedQuantityField(
          key: key,
          label: label,
          value: double.tryParse(ctrl.text),
          onChanged: (v) => setState(
            () => ctrl.text = v == null
                ? ''
                : v == v.roundToDouble()
                ? v.toStringAsFixed(0)
                : v.toString(),
          ),
        ),
      );
  void _emitSave() {
    final quantities = {...widget.catalog.quantities};
    if ([
      ..._catCtrls.values,
      _heroTearsCtrl,
      _palaceDropsCtrl,
      _kingdomDropsCtrl,
      _regularVipCtrl,
      _superVipCtrl,
      _ssCtrl,
      _tripleSCtrl,
      _legendaryCtrl,
      _regularMedalsCtrl,
      _advancedMedalsCtrl,
    ].any((c) => c.text.isNotEmpty && _parseNullable(c) == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل عدد قطع صحيحًا لكل كمية')),
      );
      return;
    }
    for (final entry in _catCtrls.entries) {
      final v = _parseNullable(entry.value);
      if (v == null) {
        quantities.remove(entry.key);
      } else {
        quantities[entry.key] = v;
      }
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
        initiallyExpanded: widget.group != null,
        leading: const Icon(Icons.backpack_outlined),
        title: Text(
          widget.group ?? 'الحقيبة ومواد التطوير',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        subtitle: const Text(
          'أدخل ما يتوفر لديك فقط — الحقول غير المدخلة تبقى فارغة',
          style: TextStyle(fontSize: 11),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        children: [
          const Divider(height: 12),
          if (widget.group == null || widget.group == 'الأوسمة والقطرات') ...[
            _quantity(
              const Key('regular_medals'),
              'الأوسمة العادية',
              _regularMedalsCtrl,
            ),
            _quantity(
              const Key('advanced_medals'),
              'الأوسمة المتقدمة',
              _advancedMedalsCtrl,
            ),
            _quantity(
              const Key('inv_hero_tears_field'),
              'دموع الأبطال',
              _heroTearsCtrl,
            ),
            _quantity(
              const Key('inv_kingdom_drops_field'),
              'قطرات الممالك',
              _kingdomDropsCtrl,
            ),
            _quantity(
              const Key('inv_palace_drops_field'),
              'قطرات القصر',
              _palaceDropsCtrl,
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
          ],
          if (widget.group == null) ...[
            _quantity(
              const Key('inv_regular_vip_field'),
              'VIP عادي',
              _regularVipCtrl,
            ),
            _quantity(
              const Key('inv_super_vip_field'),
              'Super VIP (×3)',
              _superVipCtrl,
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
            _quantity(
              const Key('inv_legendary_pieces_field'),
              'القطع الأسطورية',
              _legendaryCtrl,
            ),
            _quantity(const Key('inv_ss_pieces_field'), 'قطع SS', _ssCtrl),
            _quantity(
              const Key('inv_triple_s_pieces_field'),
              'قطع Triple S',
              _tripleSCtrl,
            ),
            const SizedBox(height: 10),
          ],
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
              children:
                  [
                    'الكل',
                    ...kApprovedInventoryCategories
                        .map((e) => e.groupArabic)
                        .toSet(),
                  ].map((grp) {
                    if (widget.group != null) return const SizedBox.shrink();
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
          ...kApprovedInventoryCategories
              .where((spec) {
                if (widget.group != null && spec.groupArabic != widget.group) {
                  return false;
                }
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
              })
              .map(
                (spec) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _quantity(
                    Key('inv_cat_${spec.key}'),
                    spec.titleArabic,
                    _catCtrls[spec.key]!,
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
