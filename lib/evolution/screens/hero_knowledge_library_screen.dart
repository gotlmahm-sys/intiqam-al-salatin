import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../core/widgets/app_state_view.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/hero_catalog_models.dart';
import '../services/hero_catalog_repository.dart';

/// مكتبة الأبطال المرجعية:
/// المسار: الجداول ← معلومات التطوير ← الأبطال
/// تدعم الفلترة بالتصنيف والرتبة والبحث، وعرض المراحل الأربع بألوان القيم المرجعية،
/// وإدارة Owner (إضافة/مسودة/معاينة/نشر) مع فصل ملكية اللاعب بـ hero_id.
class HeroKnowledgeLibraryScreen extends StatefulWidget {
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;
  final String? heroId;

  const HeroKnowledgeLibraryScreen({
    super.key,
    this.heroId,
    this.onToggleTheme,
    this.isDarkMode = false,
  });

  @override
  State<HeroKnowledgeLibraryScreen> createState() =>
      _HeroKnowledgeLibraryScreenState();
}

class _HeroKnowledgeLibraryScreenState
    extends State<HeroKnowledgeLibraryScreen> {
  final _searchCtrl = TextEditingController();
  HeroTroopCategory? _categoryFilter;
  HeroRank? _rankFilter;
  List<HeroCatalogEntry> _heroes = [];
  Map<String, PlayerHeroOwnership> _ownerships = {};
  bool _loading = true;

  bool get _isOwner =>
      SupabaseAuthService.instance.currentSession.primaryRole == AppRole.owner;

  @override
  void initState() {
    super.initState();
    _loadData().then((_) {
      if (!mounted || widget.heroId == null) return;
      final hero = _heroes
          .where(
            (h) =>
                h.heroId == widget.heroId &&
                h.status == HeroPublishStatus.published,
          )
          .firstOrNull;
      if (hero != null) _openHeroDetails(hero);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final heroes = await HeroCatalogRepository.instance.getCatalog(
      publishedOnly: !_isOwner,
      searchQuery: _searchCtrl.text,
      categoryFilter: _categoryFilter,
      rankFilter: _rankFilter,
    );
    final ownerships = _isOwner
        ? const <String, PlayerHeroOwnership>{}
        : await HeroCatalogRepository.instance.getPlayerOwnerships();

    if (mounted) {
      setState(() {
        _heroes = heroes;
        _ownerships = ownerships;
        _loading = false;
      });
    }
  }

  Color _parseColor(String? hex, Color fallback) {
    if (hex == null || hex.isEmpty) return fallback;
    final clean = hex.replaceFirst('#', '');
    final val = int.tryParse(clean.length == 6 ? 'FF$clean' : clean, radix: 16);
    return val != null ? Color(val) : fallback;
  }

  IconData _categoryIcon(HeroTroopCategory cat) {
    switch (cat) {
      case HeroTroopCategory.infantry:
        return Icons.shield_outlined;
      case HeroTroopCategory.archers:
        return Icons.gps_fixed_outlined;
      case HeroTroopCategory.cavalry:
        return Icons.bolt_outlined;
      case HeroTroopCategory.other:
        return Icons.auto_awesome_outlined;
    }
  }

  Future<void> _openHeroDetails(HeroCatalogEntry hero) async {
    final ownership = _ownerships[hero.heroId];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final muted = isDark
            ? AppColors.darkTextSecondary
            : AppColors.lightTextSecondary;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.78,
          maxChildSize: 0.94,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: AppColors.lightPrimarySoft,
                    child: Icon(
                      _categoryIcon(hero.category),
                      color: AppColors.lightPrimary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hero.nameArabic,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${hero.category.labelArabic}${hero.rank != null ? ' • رتبة ${hero.rank!.label}' : ''}',
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (hero.generalInfo != null && hero.generalInfo!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  hero.generalInfo!,
                  style: TextStyle(fontSize: 12.5, color: muted),
                ),
              ],
              if (!_isOwner) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(
                      'حالة الامتلاك: ',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                    Text(
                      ownership?.isOwned == null
                          ? 'غير محددة'
                          : (ownership!.isOwned! ? 'مملوك' : 'غير مملوك'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () async {
                        final nextOwned = ownership?.isOwned == true
                            ? false
                            : true;
                        await HeroCatalogRepository.instance
                            .savePlayerOwnership(
                              PlayerHeroOwnership(
                                heroId: hero.heroId,
                                isOwned: nextOwned,
                                updatedAtUtc: DateTime.now().toUtc(),
                              ),
                            );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        _loadData();
                      },
                      child: const Text(
                        'تحديث الامتلاك',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
              const Divider(height: 20),
              ...List.generate(4, (i) {
                final stageNum = i + 1;
                final stage = hero.stages
                    .where((s) => s.stageNumber == stageNum)
                    .firstOrNull;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isDark
                            ? AppColors.darkBorder
                            : AppColors.lightBorder,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          stage?.stageTitleArabic ?? 'المرحلة $stageNum',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (stage == null || stage.attributes.isEmpty)
                          Text(
                            'بيانات هذه المرحلة غير مكتملة بعد.',
                            style: TextStyle(fontSize: 12, color: muted),
                          )
                        else
                          ...stage.attributes.map((attr) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    attr.attributeName,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: attr.values.map((v) {
                                      final color = _parseColor(
                                        v.colorHex,
                                        isDark
                                            ? AppColors.darkNumericText
                                            : AppColors.lightNumericText,
                                      );
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: color.withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(
                                            5,
                                          ),
                                        ),
                                        child: Directionality(
                                          textDirection: TextDirection.ltr,
                                          child: Text(
                                            '${v.valueText}${v.unit ?? ''}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: color,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showOwnerAddHeroDialog() async {
    final nameCtrl = TextEditingController();
    var category = HeroTroopCategory.infantry;
    HeroRank? rank;
    var status = HeroPublishStatus.draft;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text(
            'إضافة بطل مرجعي',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'اسم البطل',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<HeroTroopCategory>(
                initialValue: category,
                decoration: const InputDecoration(
                  labelText: 'التصنيف',
                  isDense: true,
                ),
                items: HeroTroopCategory.values
                    .map(
                      (c) => DropdownMenuItem(
                        value: c,
                        child: Text(c.labelArabic),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlgState(() => category = v);
                },
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<HeroRank?>(
                initialValue: rank,
                decoration: const InputDecoration(
                  labelText: 'الرتبة (اختياري)',
                  isDense: true,
                ),
                items: [
                  const DropdownMenuItem<HeroRank?>(
                    value: null,
                    child: Text('غير محددة'),
                  ),
                  ...HeroRank.values.map(
                    (r) => DropdownMenuItem(value: r, child: Text(r.label)),
                  ),
                ],
                onChanged: (v) => setDlgState(() => rank = v),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<HeroPublishStatus>(
                initialValue: status,
                decoration: const InputDecoration(
                  labelText: 'الحالة',
                  isDense: true,
                ),
                items: const [
                  DropdownMenuItem(
                    value: HeroPublishStatus.draft,
                    child: Text('مسودة'),
                  ),
                  DropdownMenuItem(
                    value: HeroPublishStatus.preview,
                    child: Text('معاينة'),
                  ),
                  DropdownMenuItem(
                    value: HeroPublishStatus.published,
                    child: Text('منشور'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setDlgState(() => status = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );

    final name = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (saved == true && name.isNotEmpty) {
      await HeroCatalogRepository.instance.saveHero(
        HeroCatalogEntry(
          heroId: 'hero_${DateTime.now().millisecondsSinceEpoch}',
          nameArabic: name,
          category: category,
          rank: rank,
          status: status,
          isPartialData: true,
          stages: const [
            HeroStageDefinition(
              stageNumber: 1,
              stageTitleArabic: 'المرحلة الأولى',
            ),
            HeroStageDefinition(
              stageNumber: 2,
              stageTitleArabic: 'المرحلة الثانية',
            ),
            HeroStageDefinition(
              stageNumber: 3,
              stageTitleArabic: 'المرحلة الثالثة',
            ),
            HeroStageDefinition(
              stageNumber: 4,
              stageTitleArabic: 'المرحلة الرابعة',
            ),
          ],
          updatedAtUtc: DateTime.now().toUtc(),
        ),
      );
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('مكتبة الأبطال المرجعية'),
        actions: [
          if (_isOwner)
            IconButton(
              key: const Key('owner_add_hero_btn'),
              tooltip: 'إضافة بطل',
              icon: const Icon(Icons.add),
              onPressed: _showOwnerAddHeroDialog,
            ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              TextField(
                key: const Key('hero_library_search_field'),
                controller: _searchCtrl,
                onChanged: (_) => _loadData(),
                decoration: const InputDecoration(
                  hintText: 'ابحث باسم البطل...',
                  prefixIcon: Icon(Icons.search, size: 18),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<HeroTroopCategory?>(
                      key: const Key('hero_category_filter_dd'),
                      initialValue: _categoryFilter,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'التصنيف',
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem<HeroTroopCategory?>(
                          value: null,
                          child: Text(
                            'جميع التصنيفات',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        ...HeroTroopCategory.values.map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(
                              c.labelArabic,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        setState(() => _categoryFilter = v);
                        _loadData();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<HeroRank?>(
                      key: const Key('hero_rank_filter_dd'),
                      initialValue: _rankFilter,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'الرتبة',
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem<HeroRank?>(
                          value: null,
                          child: Text(
                            'جميع الرتب',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        ...HeroRank.values.map(
                          (r) => DropdownMenuItem(
                            value: r,
                            child: Text(
                              r.label,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        setState(() => _rankFilter = v);
                        _loadData();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _loading
                    ? const AppStateView(
                        state: AppViewState.loading,
                        title: 'جاري تحميل مكتبة الأبطال...',
                      )
                    : _heroes.isEmpty
                    ? const AppStateView(
                        state: AppViewState.empty,
                        title: 'لا توجد أبطال مطابقة للبحث',
                      )
                    : ListView.separated(
                        itemCount: _heroes.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, idx) {
                          final hero = _heroes[idx];
                          return Card(
                            child: ListTile(
                              key: Key('hero_card_${hero.heroId}'),
                              leading: CircleAvatar(
                                backgroundColor: AppColors.lightPrimarySoft,
                                child: Icon(
                                  _categoryIcon(hero.category),
                                  color: AppColors.lightPrimary,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                hero.nameArabic,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                '${hero.category.labelArabic}${hero.rank != null ? ' • ${hero.rank!.label}' : ''}${hero.isPartialData ? ' • بيانات جزئية' : ''}',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              trailing: const Icon(
                                Icons.chevron_right,
                                size: 18,
                              ),
                              onTap: () => _openHeroDetails(hero),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
