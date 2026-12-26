import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../models/vip_tier_model.dart';

/// خدمة إدارة باقات وحدود VIP المستقلة [REQ-55]
/// تطبق حدود الاستخدام على مستوى الخدمة لمنع تجاوز الصلاحيات عبر استدعاءات مباشرة
class VipService {
  static const String _vipStorageKey = 'vip_tier_v1';

  final StorageScopeResolver _scopeResolver;

  VipService({
    StorageScopeResolver? scopeResolver,
    SupabaseAuthService? authService,
    String? scopedUserId,
  }) : _scopeResolver =
           scopeResolver ??
           StorageScopeResolver(
             authService: authService,
             fixedUserId: scopedUserId,
           );

  /// جلب فئة الـ VIP للمستخدم الحالي
  /// في بيئة الإنتاج: الافتراضي دائماً هو VipTier.standard دون منح أي رتبة تلقائياً
  Future<VipTier> getVipTier({String? userId}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final tierName = await _scopeResolver.readScopedString(
        prefs,
        _vipStorageKey,
        overrideUserId: userId,
      );

      if (tierName == null || tierName.trim().isEmpty) {
        return VipTier.standard;
      }

      return VipTier.values.firstWhere(
        (t) => t.name == tierName.trim(),
        orElse: () => VipTier.standard,
      );
    } catch (e) {
      debugPrint('⚠️ [VipService] تعذر قراءة رتبة VIP: $e');
      return VipTier.standard;
    }
  }

  /// تعيين رتبة VIP للاختبار فقط
  @visibleForTesting
  Future<void> setVipTierForTesting(VipTier tier, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    await _scopeResolver.writeScopedString(
      prefs,
      _vipStorageKey,
      tier.name,
      overrideUserId: userId,
    );
  }

  /// التحقق من إمكانية حفظ تشكيلة جديدة وفرض الحد الأقصى للباقة
  Future<void> enforcePresetsLimit(
    int currentPresetsCount, {
    String? userId,
  }) async {
    final tier = await getVipTier(userId: userId);
    if (currentPresetsCount >= tier.maxSavedPresets) {
      throw VipLimitExceededException(
        featureKey: 'saved_presets',
        maxAllowed: tier.maxSavedPresets,
        currentAttempted: currentPresetsCount + 1,
        messageArabic:
            'لقد وصلت إلى الحد الأقصى للتشكيلات المحفوظة (${tier.maxSavedPresets}) في باقة "${tier.labelArabic}". يرجى ترقية باقتك لإضافة المزيد.',
      );
    }
  }

  /// التحقق من إمكانية إنشاء قوالب حروب جديدة
  Future<void> enforceWarTemplatesLimit(
    int currentTemplatesCount, {
    String? userId,
  }) async {
    final tier = await getVipTier(userId: userId);
    if (currentTemplatesCount >= tier.maxWarTemplates) {
      throw VipLimitExceededException(
        featureKey: 'war_templates',
        maxAllowed: tier.maxWarTemplates,
        currentAttempted: currentTemplatesCount + 1,
        messageArabic:
            'لقد وصلت إلى الحد الأقصى لقوالب الحروب (${tier.maxWarTemplates}) في باقة "${tier.labelArabic}".',
      );
    }
  }

  /// التحقق من صلاحية الوصول لتصدير التقارير الشهرية
  Future<bool> canExportMonthlyReports({String? userId}) async {
    final tier = await getVipTier(userId: userId);
    return tier.canExportMonthlyReports;
  }

  /// التحقق من صلاحية الوصول للمزادات التكتيكية
  Future<bool> canAccessTacticalAuctions({String? userId}) async {
    final tier = await getVipTier(userId: userId);
    return tier.canAccessTacticalAuctions;
  }

  /// التحقق من صلاحية الوصول لمستشار الذكاء الاصطناعي
  Future<bool> canAccessAiAdvisor({String? userId}) async {
    final tier = await getVipTier(userId: userId);
    return tier.canAccessAiAdvisor;
  }
}
