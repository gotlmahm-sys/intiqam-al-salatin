import 'dart:async';

import '../../features/models/unified_feature_models.dart';
import '../../features/services/unified_feature_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../config/supabase_config.dart';
import 'supabase_auth_service.dart';
import 'supabase_service.dart';

/// سياق التشغيل الأولي الموحّد (get_bootstrap_context - Phase 3)
class BootstrapContext {
  final String userId;
  final AppRole primaryRole;
  final String? activeKingdomId;
  final int? activeKingdomNumber;
  final Map<String, bool> featureFlags;
  final DateTime fetchedAtUtc;

  const BootstrapContext({
    required this.userId,
    required this.primaryRole,
    this.activeKingdomId,
    this.activeKingdomNumber,
    this.featureFlags = const {},
    required this.fetchedAtUtc,
  });
}

/// خدمة التحميل عند الطلب مع Request Deduplication و TTL Cache (Phase 3)
class BootstrapContextService {
  static final BootstrapContextService instance = BootstrapContextService._();
  BootstrapContextService._();

  BootstrapContext? _cached;
  Future<BootstrapContext>? _inFlight;
  static const Duration defaultTtl = Duration(minutes: 5);
  int _networkCallCount = 0;

  int get networkCallCountForTesting => _networkCallCount;

  void invalidate() {
    _cached = null;
    _inFlight = null;
  }

  void resetForTesting() {
    invalidate();
    _networkCallCount = 0;
  }

  /// يجلب سياق البدء مرة واحدة فقط عند التشغيل مع مشاركة الطلب المتزامن (Deduplication)
  Future<BootstrapContext> getBootstrapContext({bool forceRefresh = false}) async {
    final now = DateTime.now().toUtc();
    if (!forceRefresh &&
        _cached != null &&
        now.difference(_cached!.fetchedAtUtc) < defaultTtl) {
      return _cached!;
    }

    if (_inFlight != null) {
      return _inFlight!;
    }

    _inFlight = _fetchInternal();
    try {
      final result = await _inFlight!;
      _cached = result;
      return result;
    } finally {
      _inFlight = null;
    }
  }

  Future<BootstrapContext> _fetchInternal() async {
    _networkCallCount++;
    final session = SupabaseAuthService.instance.currentSession;
    final kingdomSvc = ActiveKingdomService.instance;

    if (SupabaseConfig.isConfigured &&
        SupabaseService.client != null &&
        session.isAuthenticated) {
      try {
        final res = await SupabaseService.client!.rpc('get_bootstrap_context');
        if (res is Map) {
          final m = Map<String, dynamic>.from(res);
          final flagsRaw = m['feature_flags'] as Map?;
          final flags = <String, bool>{};
          flagsRaw?.forEach((k, v) => flags[k.toString()] = v == true);
          return BootstrapContext(
            userId: m['user_id']?.toString() ?? session.userId,
            primaryRole: AppRoleExtension.fromApiKey(
              m['primary_role']?.toString(),
            ),
            activeKingdomId: m['active_kingdom_id']?.toString(),
            activeKingdomNumber: (m['active_kingdom_number'] as num?)?.toInt(),
            featureFlags: flags,
            fetchedAtUtc: DateTime.now().toUtc(),
          );
        }
      } catch (_) {}
    }

    final defs = UnifiedFeatureService.instance.registeredSpecs;
    final flags = <String, bool>{
      for (final d in defs)
        d.featureKey:
            d.isGloballyEnabled && d.status != FeatureLifecycleStatus.disabled,
    };

    return BootstrapContext(
      userId: session.userId,
      primaryRole: session.primaryRole,
      activeKingdomId: kingdomSvc.activeKingdomId,
      activeKingdomNumber: kingdomSvc.activeKingdomNumber,
      featureFlags: flags,
      fetchedAtUtc: DateTime.now().toUtc(),
    );
  }
}
