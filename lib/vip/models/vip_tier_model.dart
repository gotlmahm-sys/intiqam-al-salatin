/// فئات باقات VIP المعمارية والحدود التشغيلية [REQ-55]
enum VipTier {
  standard, // الباقة الأساسية الافتراضية لجميع المستخدمين
  silver, // الباقة الفضية
  gold, // الباقة الذهبية
  royal, // الباقة الملكية
}

extension VipTierExt on VipTier {
  String get labelArabic {
    switch (this) {
      case VipTier.standard:
        return 'الأساسية';
      case VipTier.silver:
        return 'الفضية';
      case VipTier.gold:
        return 'الذهبية';
      case VipTier.royal:
        return 'الملكية';
    }
  }

  /// الحد الأقصى لنماذج التشكيلات المحفوظة
  int get maxSavedPresets {
    switch (this) {
      case VipTier.standard:
        return 3;
      case VipTier.silver:
        return 10;
      case VipTier.gold:
        return 50;
      case VipTier.royal:
        return 999;
    }
  }

  /// الحد الأقصى لقوالب الحروب المحفوظة
  int get maxWarTemplates {
    switch (this) {
      case VipTier.standard:
        return 2;
      case VipTier.silver:
        return 10;
      case VipTier.gold:
        return 50;
      case VipTier.royal:
        return 999;
    }
  }

  /// الحد الأقصى لمزادات الحروب النشطة
  int get maxActiveTacticalAuctions {
    switch (this) {
      case VipTier.standard:
        return 0; // غير متاح في الباقة الأساسية
      case VipTier.silver:
        return 2;
      case VipTier.gold:
        return 10;
      case VipTier.royal:
        return 50;
    }
  }

  /// الوصول لتصدير التقارير الشهرية المجمعة
  bool get canExportMonthlyReports => this != VipTier.standard;

  /// الوصول للتحليلات المقارنة المتقدمة ومقارنة الممالك
  bool get canAccessAdvancedComparativeReports =>
      this == VipTier.gold || this == VipTier.royal;

  /// أولوية البث المباشر لأحداث الحرب
  bool get hasLiveStreamPriority =>
      this == VipTier.gold || this == VipTier.royal;

  /// الوصول للمزادات التكتيكية
  bool get canAccessTacticalAuctions => this != VipTier.standard;

  /// الوصول لمساعد الذكاء الاصطناعي التكتيكي
  bool get canAccessAiAdvisor =>
      this == VipTier.gold || this == VipTier.royal;
}

/// استثناء تجاوز حدود باقة VIP
class VipLimitExceededException implements Exception {
  final String featureKey;
  final int maxAllowed;
  final int currentAttempted;
  final String messageArabic;

  const VipLimitExceededException({
    required this.featureKey,
    required this.maxAllowed,
    required this.currentAttempted,
    required this.messageArabic,
  });

  @override
  String toString() =>
      'VipLimitExceededException: $messageArabic (الحد الأقصى: $maxAllowed, المحاولة: $currentAttempted)';
}
