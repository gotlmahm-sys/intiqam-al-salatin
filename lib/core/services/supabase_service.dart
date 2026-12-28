import '../config/demo_mode_config.dart';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import 'supabase_auth_service.dart';

/// مدير تهيئة وربط Supabase السحابي
class SupabaseService {
  static bool _isInitialized = false;
  static String? _initializationError;

  /// هل تمت تهيئة عميل Supabase بنجاح؟
  static bool get isInitialized => _isInitialized;

  /// رسالة الخطأ في التهيئة إن وُجدت
  static String? get initializationError => _initializationError;

  /// تهيئة اتصال Supabase عند بدء التطبيق بأمان
  /// لا يرمي استثناء إذا كانت الإعدادات ناقصة أو في وضع عدم الاتصال
  static Future<void> initialize() async {
    if (DemoModeConfig.isEnabled || _isInitialized) return;

    if (!SupabaseConfig.isConfigured) {
      _initializationError = 'المفتاح العام SUPABASE_ANON_KEY غير مزود';
      debugPrint(
        'ℹ️ [SupabaseService] لم يتم تزويد SUPABASE_ANON_KEY بعد. '
        'التطبيق يعمل في الوضع المحلي الآمن لحين تزويد المفتاح العام.',
      );
      return;
    }

    try {
      await Supabase.initialize(
        url: SupabaseConfig.projectUrl,
        anonKey: SupabaseConfig.anonKey, // ignore: deprecated_member_use
        debug: kDebugMode,
      );
      _isInitialized = true;
      _initializationError = null;
      debugPrint(
        '✅ [SupabaseService] تم تهيئة الاتصال بمشروع Supabase (${SupabaseConfig.projectId}) بنجاح.',
      );
      // إعادة ربط خدمة المصادقة بالعميل فور نجاح التهيئة
      SupabaseAuthService.instance.rebindClient();
    } catch (e, stack) {
      _initializationError = e.toString();
      debugPrint('⚠️ [SupabaseService] تعذر الاتصال بـ Supabase: $e');
      debugPrint(stack.toString());
    }
  }

  /// الحصول على العميل الحالي إن وجد (معطل تماماً في وضع المعاينة)
  static SupabaseClient? get client {
    if (DemoModeConfig.isEnabled || !_isInitialized) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// إعادة ضبط حالة التهيئة لبيئة الاختبارات المؤتمتة
  @visibleForTesting
  static void resetForTesting() {
    _isInitialized = false;
    _initializationError = null;
  }
}
