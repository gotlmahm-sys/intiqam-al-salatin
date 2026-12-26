import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../core/widgets/app_state_view.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/hero_catalog_models.dart';
import '../models/unified_reference_catalog.dart';

/// شاشة الأسلحة وبطاقات المهارة الخارقة الموحدة:
/// - لا تظهر تبويبات الأسلحة أو البطاقات للاعب إلا بعد نشر أول محتوى صالح من Owner (D-3B-06)
/// - تعرض مسارات الأسلحة (تجميع، تقوية، تنقية، تضحية) ورتب البطاقات (SSS..B)
class UnifiedReferenceCatalogScreen extends StatefulWidget {
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  const UnifiedReferenceCatalogScreen({
    super.key,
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
  bool _hasWeapons = false;
  bool _hasCards = false;
  List<UnifiedReferenceItem> _items = [];
  ReferenceDomainType _selectedDomain = ReferenceDomainType.weapon;

  bool get _isOwner =>
      SupabaseAuthService.instance.currentSession.primaryRole == AppRole.owner;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final hasW = await _repo.hasPublishedContent(ReferenceDomainType.weapon);
    final hasC = await _repo.hasPublishedContent(
      ReferenceDomainType.superSkillCard,
    );
    final items = await _repo.getItems(publishedOnly: !_isOwner);

    if (!_isOwner) {
      if (!hasW && hasC) {
        _selectedDomain = ReferenceDomainType.superSkillCard;
      } else if (hasW) {
        _selectedDomain = ReferenceDomainType.weapon;
      }
    }

    if (mounted) {
      setState(() {
        _hasWeapons = hasW;
        _hasCards = hasC;
        _items = items;
        _loading = false;
      });
    }
  }

  Future<void> _ownerAddItemDialog() async {
    final nameCtrl = TextEditingController();
    var domain = _selectedDomain;
    HeroRank? rank = HeroRank.sss;
    var status = HeroPublishStatus.published;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('إضافة عنصر مرجعي', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<ReferenceDomainType>(
                initialValue: domain,
                decoration: const InputDecoration(labelText: 'المجال', isDense: true),
                items: const [
                  DropdownMenuItem(value: ReferenceDomainType.weapon, child: Text('الأسلحة')),
                  DropdownMenuItem(value: ReferenceDomainType.superSkillCard, child: Text('بطاقات المهارة الخارقة')),
                ],
                onChanged: (v) {
                  if (v != null) setDlg(() => domain = v);
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'الاسم', isDense: true),
              ),
              if (domain == ReferenceDomainType.superSkillCard) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<HeroRank?>(
                  initialValue: rank,
                  decoration: const InputDecoration(labelText: 'الرتبة', isDense: true),
                  items: HeroRank.values
                      .map((r) => DropdownMenuItem(value: r, child: Text(r.label)))
                      .toList(),
                  onChanged: (v) => setDlg(() => rank = v),
                ),
              ],
              const SizedBox(height: 8),
              DropdownButtonFormField<HeroPublishStatus>(
                initialValue: status,
                decoration: const InputDecoration(labelText: 'حالة النشر', isDense: true),
                items: const [
                  DropdownMenuItem(value: HeroPublishStatus.draft, child: Text('مسودة')),
                  DropdownMenuItem(value: HeroPublishStatus.published, child: Text('منشور')),
                ],
                onChanged: (v) {
                  if (v != null) setDlg(() => status = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );

    final name = nameCtrl.text.trim();
    WidgetsBinding.instance.addPostFrameCallback((_) => nameCtrl.dispose());
    if (ok == true && name.isNotEmpty) {
      await _repo.saveItem(
        UnifiedReferenceItem(
          itemId: '${domain.name}_${DateTime.now().millisecondsSinceEpoch}',
          domainType: domain,
          nameArabic: name,
          rank: domain == ReferenceDomainType.superSkillCard ? rank : null,
          weaponPaths: domain == ReferenceDomainType.weapon
              ? WeaponUpgradePath.values
              : const [],
          status: status,
          updatedAtUtc: DateTime.now().toUtc(),
        ),
      );
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final showWeaponsTab = _isOwner || _hasWeapons;
    final showCardsTab = _isOwner || _hasCards;
    final filtered = _items
        .where((i) => i.domainType == _selectedDomain)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('الأسلحة وبطاقات المهارة'),
        actions: [
          if (_isOwner)
            IconButton(
              key: const Key('owner_add_ref_item_btn'),
              tooltip: 'إضافة سلاح أو بطاقة',
              icon: const Icon(Icons.add),
              onPressed: _ownerAddItemDialog,
            ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: _loading
              ? const AppStateView(
                  state: AppViewState.loading,
                  title: 'جاري تحميل المحتوى المرجعي...',
                )
              : (!showWeaponsTab && !showCardsTab)
              ? const AppStateView(
                  state: AppViewState.empty,
                  title: 'لا يوجد محتوى منشور حالياً',
                  message:
                      'تظهر تبويبات الأسلحة والبطاقات تلقائياً عند نشر أول محتوى معتمد من صاحب المنصة.',
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        if (showWeaponsTab)
                          ChoiceChip(
                            key: const Key('ref_tab_weapons'),
                            label: const Text('الأسلحة'),
                            selected:
                                _selectedDomain == ReferenceDomainType.weapon,
                            onSelected: (_) => setState(
                              () => _selectedDomain = ReferenceDomainType.weapon,
                            ),
                          ),
                        if (showCardsTab)
                          ChoiceChip(
                            key: const Key('ref_tab_cards'),
                            label: const Text('البطاقات'),
                            selected:
                                _selectedDomain ==
                                ReferenceDomainType.superSkillCard,
                            onSelected: (_) => setState(
                              () => _selectedDomain =
                                  ReferenceDomainType.superSkillCard,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: filtered.isEmpty
                          ? const AppStateView(
                              state: AppViewState.empty,
                              title: 'لا توجد عناصر في هذا القسم بعد',
                            )
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (ctx, idx) {
                                final item = filtered[idx];
                                return Card(
                                  child: ListTile(
                                    leading: Icon(
                                      item.domainType ==
                                              ReferenceDomainType.weapon
                                          ? Icons.hardware_outlined
                                          : Icons.style_outlined,
                                      color: AppColors.lightPrimary,
                                    ),
                                    title: Text(
                                      item.nameArabic,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    subtitle: Text(
                                      item.domainType ==
                                              ReferenceDomainType.weapon
                                          ? 'مسارات التطوير: ${item.weaponPaths.map((p) => p.labelArabic).join(' • ')}'
                                          : 'رتبة: ${item.rank?.label ?? '—'}',
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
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
