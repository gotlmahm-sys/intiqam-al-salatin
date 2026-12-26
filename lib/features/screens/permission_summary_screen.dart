import 'package:flutter/material.dart';

import '../../core/widgets/platform_top_header.dart';
import '../../theme.dart';
import '../models/unified_feature_models.dart';
import '../services/unified_feature_service.dart';

/// شاشة مستقلة «ملخص الصلاحيات» تعرض الميزة الرئيسية والفرعية،
/// والمستفيد، والـ ID، والعمليات، وتاريخ المنح والانتهاء، والمصدر (فردي/قالب)،
/// وصاحب قرار المنح، مع البحث والتصفية وسحب الصلاحيات.
class PermissionSummaryScreen extends StatefulWidget {
  final String currentUserId;
  final int kingdomNumber;
  final Map<String, String> gameUidByUserId;
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  const PermissionSummaryScreen({
    super.key,
    required this.currentUserId,
    required this.kingdomNumber,
    this.gameUidByUserId = const {},
    this.onToggleTheme,
    this.isDarkMode = false,
  });

  @override
  State<PermissionSummaryScreen> createState() =>
      _PermissionSummaryScreenState();
}

class _PermissionSummaryScreenState extends State<PermissionSummaryScreen> {
  final _service = UnifiedFeatureService.instance;
  String _searchQuery = '';
  String _statusFilter = 'all'; // all | active | expired | revoked | deny

  @override
  void initState() {
    super.initState();
    _service.addListener(_onChanged);
  }

  @override
  void dispose() {
    _service.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().toUtc();
    final relevant = _service.grants.where((g) {
      if (g.kingdomNumber != widget.kingdomNumber) return false;
      return g.ownerUserId == widget.currentUserId ||
          g.granteeUserId == widget.currentUserId;
    }).where((g) {
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.trim().toLowerCase();
        final matches = g.granteeName.toLowerCase().contains(q) ||
            g.ownerName.toLowerCase().contains(q) ||
            g.featureKey.toLowerCase().contains(q) ||
            g.granteeUserId.toLowerCase().contains(q);
        if (!matches) return false;
      }
      final state = _resolveStatus(g, now);
      if (_statusFilter != 'all' && state != _statusFilter) return false;
      return true;
    }).toList();

    return Scaffold(
      appBar: PlatformTopHeader(
        title: 'ملخص الصلاحيات',
        onToggleTheme: widget.onToggleTheme,
        isDarkMode: widget.isDarkMode,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                TextField(
                  key: const Key('permission_summary_search'),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'بحث بالمستفيد أو الميزة أو ID...',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _filterChip('all', 'الكل'),
                      _filterChip('active', 'سارية'),
                      _filterChip('deny', 'منع صريح'),
                      _filterChip('expired', 'منتهية'),
                      _filterChip('revoked', 'مسحوبة'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: relevant.isEmpty
                ? const Center(child: Text('لا توجد صلاحيات مطابقة للتصفية الحالية.'))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: relevant.length,
                    itemBuilder: (_, i) => _buildGrantCard(relevant[i], now),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String key, String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 12)),
        selected: _statusFilter == key,
        onSelected: (_) => setState(() => _statusFilter = key),
      ),
    );
  }

  String _resolveStatus(FeaturePermissionGrant g, DateTime now) {
    if (g.explicitDeny) return 'deny';
    if (g.revokedAtUtc != null) return 'revoked';
    if (g.expiresAtUtc != null && !g.expiresAtUtc!.isAfter(now)) return 'expired';
    return 'active';
  }

  Widget _buildGrantCard(FeaturePermissionGrant g, DateTime now) {
    final spec = _service.getSpec(g.featureKey);
    final parentSpec = spec?.parentFeatureId != null
        ? _service.getSpec(spec!.parentFeatureId!)
        : null;
    final st = _resolveStatus(g, now);
    final (stLabel, stColor) = switch (st) {
      'active' => ('سارية', AppColors.statusSuccess),
      'deny' => ('منع صريح', AppColors.statusDanger),
      'expired' => ('منتهية', AppColors.statusWarning),
      _ => ('مسحوبة', Colors.grey),
    };
    final sourceLabel = g.sourceType == 'template'
        ? 'قالب (${g.templateId ?? ''} v${g.templateVersion ?? 1})'
        : 'منح فردي';
    final gameUid = widget.gameUidByUserId[g.granteeUserId];

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    parentSpec != null
                        ? '${parentSpec.displayName} ← ${spec?.displayName ?? g.featureKey}'
                        : (spec?.displayName ?? g.featureKey),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: stColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(stLabel, style: TextStyle(fontSize: 11, color: stColor, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('المستفيد: ${g.granteeName} (ID: ${g.granteeUserId})', style: const TextStyle(fontSize: 12)),
            if (gameUid != null) Text('Game UID: $gameUid', style: const TextStyle(fontSize: 11)),
            Text('صاحب قرار المنح: ${g.grantedByName ?? g.ownerName} • المصدر: $sourceLabel', style: const TextStyle(fontSize: 11)),
            Text(
              'المشاهدة: ${g.canView ? "نعم" : "لا"} • التعديل: ${g.canEditOthers ? "نعم" : "لا"} • النطاق: ${g.scopeKey}',
              style: const TextStyle(fontSize: 11),
            ),
            Text(
              'تاريخ المنح: ${g.grantedAtUtc.toIso8601String().substring(0, 10)}'
              '${g.expiresAtUtc != null ? " • ينتهي: ${g.expiresAtUtc!.toIso8601String().substring(0, 10)}" : ""}',
              style: const TextStyle(fontSize: 11),
            ),
            if (g.ownerUserId == widget.currentUserId && st == 'active')
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _service.revokeGrant(
                    grantId: g.id,
                    actorUserId: widget.currentUserId,
                  ),
                  icon: const Icon(Icons.block, size: 16),
                  label: const Text('سحب الصلاحية'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
