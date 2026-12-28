import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors/unauthorized_operation_exception.dart';
import '../../features/services/dynamic_war_tables_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../../war/services/kingdom_protection_ranking_service.dart';

/// لوحة ترتيب درع الحماية ومضاد التجسس لجميع أعضاء المملكة
/// - تعرض الترتيب حسب أقرب وقت انتهاء
/// - تميّز صراحة بين "غير مدخل" و"منتهي" و"محجوب"
/// - لا تعرض البيانات المحلية على أنها بيانات حية
class KingdomProtectionRankingPanel extends StatefulWidget {
  final String viewerUserId;
  final AppRole viewerRole;
  final int kingdomNumber;
  final String? kingdomId;
  final KingdomProtectionRankingService? service;

  const KingdomProtectionRankingPanel({
    super.key,
    required this.viewerUserId,
    required this.viewerRole,
    required this.kingdomNumber,
    this.kingdomId,
    this.service,
  });

  @override
  State<KingdomProtectionRankingPanel> createState() =>
      _KingdomProtectionRankingPanelState();
}

class _KingdomProtectionRankingPanelState
    extends State<KingdomProtectionRankingPanel> {
  late final KingdomProtectionRankingService _service;
  ProtectionItemType _selectedType = ProtectionItemType.peaceShield;
  bool _isLoading = true;
  String? _error;
  List<KingdomProtectionRankEntry> _entries = const [];
  Timer? _countdownTimer;
  final TextEditingController _searchCtrl = TextEditingController();
  String? _selectedGroupId;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? KingdomProtectionRankingService();
    _load();
    // تحديث العد التنازلي في الواجهة فقط كل ثانية دون أي كتابة في قاعدة البيانات
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _entries.isNotEmpty) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final list = await _service.fetchRanking(
        viewerUserId: widget.viewerUserId,
        viewerRole: widget.viewerRole,
        kingdomNumber: widget.kingdomNumber,
        kingdomId: widget.kingdomId,
        itemType: _selectedType,
      );
      if (mounted) {
        setState(() {
          _entries = list;
          _isLoading = false;
        });
      }
    } on UnauthorizedOperationException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _entries = const [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'تعذر تحميل الترتيب: $e';
          _isLoading = false;
        });
      }
    }
  }

  String _formatUtcGmt24(DateTime utc) {
    final u = utc.toUtc();
    final hh = u.hour.toString().padLeft(2, '0');
    final mm = u.minute.toString().padLeft(2, '0');
    final dd = u.day.toString().padLeft(2, '0');
    final mo = u.month.toString().padLeft(2, '0');
    return '$mo/$dd $hh:$mm GMT';
  }

  String _formatRemaining(Duration d) {
    final totalSec = d.inSeconds.clamp(0, 99999999);
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final s = totalSec % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isLive = _entries.any((e) => e.isLiveBackend);

    return Container(
      key: const Key('kingdom_protection_ranking_panel'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkSurface
            : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).brightness == Brightness.dark
              ? AppColors.darkBorder
              : AppColors.lightBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Icon(
                Icons.shield_outlined,
                color: AppColors.lightPrimary,
                size: 20,
              ),
              const Text(
                'ترتيب الدروع ومضاد التجسس (الأقرب انتهاءً)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (isLive ? AppColors.lightPrimary : AppColors.statusWarning)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isLive ? 'بيانات حية (Backend)' : 'معاينة محلية (ليست حية)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isLive
                        ? AppColors.lightPrimary
                        : AppColors.statusWarning,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'تحديث',
                onPressed: _load,
                icon: const Icon(Icons.refresh, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SegmentedButton<ProtectionItemType>(
            segments: const [
              ButtonSegment(
                value: ProtectionItemType.peaceShield,
                label: Text('درع الحماية'),
                icon: Icon(Icons.shield_outlined, size: 16),
              ),
              ButtonSegment(
                value: ProtectionItemType.antiSpy,
                label: Text('مضاد التجسس'),
                icon: Icon(Icons.visibility_off_outlined, size: 16),
              ),
            ],
            selected: {_selectedType},
            onSelectionChanged: (val) {
              if (val.isNotEmpty) {
                setState(() => _selectedType = val.first);
                _load();
              }
            },
          ),
          const SizedBox(height: 10),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _error!,
                style: const TextStyle(
                  color: AppColors.statusDanger,
                  fontSize: 12,
                ),
              ),
            )
          else if (_entries.isEmpty)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'لا توجد سجلات حماية متاحة حالياً في هذه المملكة.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            )
          else ...[
            Builder(
              builder: (context) {
                final groups = DynamicWarTablesService.instance.groups;
                final q = _searchCtrl.text.trim().toLowerCase();
                final selectedGrp = _selectedGroupId == null
                    ? null
                    : groups.where((g) => g.id == _selectedGroupId).firstOrNull;
                final filtered = _entries.where((e) {
                  if (q.isNotEmpty &&
                      !e.displayName.toLowerCase().contains(q) &&
                      !e.userId.toLowerCase().contains(q)) {
                    return false;
                  }
                  if (selectedGrp != null &&
                      !selectedGrp.memberNames.contains(e.displayName) &&
                      !selectedGrp.memberNames.contains(e.userId)) {
                    return false;
                  }
                  return true;
                }).toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            key: const Key('protection_search_field'),
                            controller: _searchCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              hintText: 'بحث بالاسم أو المعرف...',
                              prefixIcon: Icon(Icons.search, size: 18),
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        if (groups.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String?>(
                              key: const Key('protection_group_filter_dd'),
                              initialValue: _selectedGroupId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'المجموعة',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('الكل'),
                                ),
                                ...groups.map(
                                  (g) => DropdownMenuItem<String?>(
                                    value: g.id,
                                    child: Text(g.name),
                                  ),
                                ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _selectedGroupId = v),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: filtered.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final item = _entries[index];
                final nowUtc = DateTime.now().toUtc();
                final rem = item.remainingAt(nowUtc);

                Color badgeColor;
                switch (item.status) {
                  case ProtectionStatus.active:
                    badgeColor = AppColors.lightPrimary;
                  case ProtectionStatus.expired:
                    badgeColor = AppColors.statusDanger;
                  case ProtectionStatus.notEntered:
                    badgeColor = Colors.grey;
                  case ProtectionStatus.hidden:
                    badgeColor = AppColors.statusWarning;
                }

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text(
                          '${index + 1}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF111827),
                            fontWeight: FontWeight.w400,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          item.displayName,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (item.status == ProtectionStatus.active &&
                          rem != null &&
                          item.expiresAtUtc != null)
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            '${_formatRemaining(rem)} • ${_formatUtcGmt24(item.expiresAtUtc!)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF111827),
                              fontWeight: FontWeight.w400,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            item.statusLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: badgeColor,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
