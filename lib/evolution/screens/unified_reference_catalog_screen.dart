import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../core/widgets/app_state_view.dart';
import '../../rbac/models/rbac_models.dart';

import '../models/hero_catalog_models.dart';
import '../models/unified_reference_catalog.dart';

/// شاشة الأسلحة وبطاقات المهارة الخارقة الموحدة:
/// - لا تظهر تبويبات الأسلحة أو البطاقات للاعب إلا بعد نشر أول محتوى صالح من Owner (D-3B-06)
/// - تعرض مسارات الأسلحة (تجميع، تقوية، تنقية، تضحية) ورتب البطاقات (SSS..B)
class UnifiedReferenceCatalogScreen extends StatefulWidget {
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;
  final String? itemId;

  const UnifiedReferenceCatalogScreen({
    super.key,
    this.itemId,
    this.onToggleTheme,
    this.isDarkMode = false,
  });

  @override
  State<UnifiedReferenceCatalogScreen> createState() =>
      _UnifiedReferenceCatalogScreenState();
}

class _UnifiedReferenceCatalogScreenState
    extends State<UnifiedReferenceCatalogScreen> {
  final _repo = UnifiedReferenceCatalogRepository.instance;
  bool _loading = true;

  List<UnifiedReferenceItem> _items = [];
  String? _selected;
  bool get _isOwner {
    final s = SupabaseAuthService.instance.currentSession;
    return s.isAuthenticated &&
        s.accountStatus == AccountStatus.active &&
        s.primaryRole == AppRole.owner;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final owner = _isOwner;
    final items = await _repo.getItems(
      publishedOnly: !owner || widget.itemId != null,
    );
    if (!mounted || owner != _isOwner) return;
    setState(() {
      _items = items
          .where((e) => widget.itemId == null || e.itemId == widget.itemId)
          .toList();
      _loading = false;
    });
  }

  static const labels = {
    ReferenceDomainType.weapon: 'الأسلحة',
    ReferenceDomainType.superSkillCard: 'بطاقات المهارة الخارقة',
    ReferenceDomainType.powerSource: 'مصادر القوة',
  };
  Future<void> _edit([UnifiedReferenceItem? item]) async {
    if (!_isOwner) return;
    final form = GlobalKey<FormState>();
    var name = item?.nameArabic ?? '';
    var category = item?.domainLabel ?? _selected ?? '';
    var rank = item?.rank;
    final metadata = {...?item?.metadata};
    final status = await showDialog<HeroPublishStatus>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(item == null ? 'إضافة معلومة' : 'تحرير المعلومة'),
          content: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    initialValue: category,
                    decoration: const InputDecoration(
                      labelText: 'الفئة',
                      helperText: 'اكتب اسمًا جديدًا لإنشاء فئة',
                    ),
                    onChanged: (v) => update(() => category = v.trim()),
                    validator: (v) => category.isEmpty ? 'حدد الفئة' : null,
                  ),
                  TextFormField(
                    initialValue: name,
                    decoration: const InputDecoration(labelText: 'الاسم'),
                    onChanged: (v) => name = v.trim(),
                    validator: (v) => name.isEmpty ? 'أدخل الاسم' : null,
                  ),
                  if (category == labels[ReferenceDomainType.superSkillCard])
                    DropdownButtonFormField<HeroRank>(
                      initialValue: rank,
                      decoration: const InputDecoration(
                        labelText: 'الرتبة الاختيارية',
                      ),
                      items: [
                        for (final r in HeroRank.values)
                          DropdownMenuItem(value: r, child: Text(r.label)),
                      ],
                      onChanged: (v) => rank = v,
                    ),
                  for (final k in [
                    'الوصف',
                    'المصدر',
                    'الخبير',
                    'الأسماء البديلة',
                    'شروط التفعيل',
                  ])
                    TextFormField(
                      initialValue: metadata[k]?.toString(),
                      maxLines: null,
                      decoration: InputDecoration(labelText: k),
                      onChanged: (v) {
                        if (v.trim().isEmpty) {
                          metadata.remove(k);
                        } else {
                          metadata[k] = v.trim();
                        }
                      },
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            for (final e in {
              HeroPublishStatus.draft: 'مسودة',
              HeroPublishStatus.preview: 'معاينة',
              HeroPublishStatus.published: 'نشر',
              if (item != null) HeroPublishStatus.archived: 'أرشفة',
            }.entries)
              TextButton(
                onPressed: () {
                  if (form.currentState!.validate()) Navigator.pop(ctx, e.key);
                },
                child: Text(e.value),
              ),
          ],
        ),
      ),
    );
    if (status == null || !mounted || !_isOwner) return;
    final type =
        labels.entries.where((e) => e.value == category).firstOrNull?.key ??
        ReferenceDomainType.custom;
    final now = DateTime.now().toUtc();
    await _repo.saveItem(
      UnifiedReferenceItem(
        itemId: item?.itemId ?? now.microsecondsSinceEpoch.toString(),
        domainType: type,
        nameArabic: name,
        categoryLabel: category,
        metadata: metadata,
        rank: type == ReferenceDomainType.superSkillCard ? rank : null,
        versionNumber: (item?.versionNumber ?? 0) + 1,
        status: status,
        updatedAtUtc: now,
        imageUrl: item?.imageUrl,
        maxLevel: item?.maxLevel,
        maxStars: item?.maxStars,
        weaponPaths: item?.weaponPaths ?? const [],
      ),
    );
    _selected = category;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items.where(
      (e) => _isOwner || e.status == HeroPublishStatus.published,
    );
    final categories = {
      if (_isOwner && widget.itemId == null) ...labels.values,
      ...items.map((e) => e.domainLabel),
    };
    final current = categories.contains(_selected)
        ? _selected
        : categories.firstOrNull;
    final rows = items.where((e) => e.domainLabel == current).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('معلومات التطوير'),
        actions: [
          if (_isOwner)
            IconButton(
              key: const Key('owner_add_ref_item_btn'),
              tooltip: 'إضافة معلومة أو فئة',
              icon: const Icon(Icons.add),
              onPressed: () => _edit(),
            ),
        ],
      ),
      body: _loading
          ? const AppStateView(
              state: AppViewState.loading,
              title: 'تحميل المعلومات',
            )
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final label in categories)
                        ChoiceChip(
                          key: ValueKey(
                            label == labels[ReferenceDomainType.weapon]
                                ? 'ref_tab_weapons'
                                : label ==
                                      labels[ReferenceDomainType.superSkillCard]
                                ? 'ref_tab_cards'
                                : 'domain_$label',
                          ),
                          label: Text(label),
                          selected: current == label,
                          onSelected: (_) => setState(() => _selected = label),
                        ),
                    ],
                  ),
                  if (rows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('لا توجد معلومات منشورة هنا بعد'),
                    ),
                  for (final row in rows)
                    Card(
                      child: ListTile(
                        title: Text(row.nameArabic),
                        subtitle: Text(
                          [
                            if (row.rank != null) row.rank!.label,
                            ...row.weaponPaths.map((p) => p.labelArabic),
                            for (final e in row.metadata.entries)
                              '${e.key} • ${e.value}',
                            if (_isOwner)
                              'إصدار ${row.versionNumber} • ${const {HeroPublishStatus.published: "منشور", HeroPublishStatus.archived: "مؤرشف", HeroPublishStatus.preview: "معاينة", HeroPublishStatus.draft: "مسودة"}[row.status]}',
                          ].join('\n'),
                        ),
                        trailing: _isOwner
                            ? IconButton(
                                tooltip: 'تحرير',
                                onPressed: () => _edit(row),
                                icon: const Icon(Icons.edit_outlined),
                              )
                            : null,
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
