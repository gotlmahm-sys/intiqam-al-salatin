import '../../rbac/models/rbac_models.dart';

/// بيانات اعتماد حساب معاينة محلي (للمعاينة فقط — ليست حسابات Supabase Auth حقيقية)
class DemoAccountCredential {
  final AppRole role;
  final String userId;
  final String email;
  final String password;
  final String displayName;
  final String titleArabic;

  const DemoAccountCredential({
    required this.role,
    required this.userId,
    required this.email,
    required this.password,
    required this.displayName,
    required this.titleArabic,
  });
}

/// إعداد مركزي واحد للتحكم في وضع المعاينة بدون تسجيل دخول (Demo Mode)
/// - الافتراضي `false` للحفاظ على مسار Supabase Auth الحقيقي في الإنتاج والاختبارات.
/// - يُفعّل في نسخة المعاينة فقط عبر `--dart-define=DEMO_MODE=true`.
class DemoModeConfig {
  DemoModeConfig._();

  static const bool isEnabled = bool.fromEnvironment(
    'DEMO_MODE',
    defaultValue: false,
  );

  /// رقم مملكة المعاينة المعزولة
  static const int demoKingdomNumber = 9901;

  /// حسابات المعاينة المحلية الخمسة (للاختبار المحلي فقط — بدون أي بيانات شخصية أو أسرار)
  static const List<DemoAccountCredential> demoAccounts = [
    DemoAccountCredential(
      role: AppRole.owner,
      userId: 'demo_owner',
      email: 'owner@demo.local',
      password: 'Demo@Owner123',
      displayName: 'معاينة: مالك النظام',
      titleArabic: 'Owner (مالك النظام)',
    ),
    DemoAccountCredential(
      role: AppRole.kingdomOwner,
      userId: 'demo_kingdom_owner',
      email: 'kingdom@demo.local',
      password: 'Demo@Kingdom123',
      displayName: 'معاينة: قائد المملكة',
      titleArabic: 'Kingdom Owner (قائد المملكة)',
    ),
    DemoAccountCredential(
      role: AppRole.coordinator,
      userId: 'demo_coordinator',
      email: 'coordinator@demo.local',
      password: 'Demo@Coord123',
      displayName: 'معاينة: المنسق',
      titleArabic: 'Coordinator (المنسق)',
    ),
    DemoAccountCredential(
      role: AppRole.assistantCoordinator,
      userId: 'demo_assistant',
      email: 'assistant@demo.local',
      password: 'Demo@Assist123',
      displayName: 'معاينة: مساعد المنسق',
      titleArabic: 'Assistant Coordinator (مساعد المنسق)',
    ),
    DemoAccountCredential(
      role: AppRole.player,
      userId: 'demo_player',
      email: 'player@demo.local',
      password: 'Demo@Player123',
      displayName: 'معاينة: اللاعب',
      titleArabic: 'Player (اللاعب)',
    ),
  ];

  /// البحث عن حساب معاينة بالبريد وكلمة المرور
  static DemoAccountCredential? authenticateDemoAccount(
    String email,
    String password,
  ) {
    final normalizedEmail = email.trim().toLowerCase();
    for (final acc in demoAccounts) {
      if (acc.email == normalizedEmail && acc.password == password) {
        return acc;
      }
    }
    return null;
  }

  /// استرجاع بيانات الحساب التجريبي حسب الدور
  static DemoAccountCredential accountForRole(AppRole role) {
    return demoAccounts.firstWhere(
      (acc) => acc.role == role,
      orElse: () => demoAccounts.last,
    );
  }
}
