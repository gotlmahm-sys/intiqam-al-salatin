/// إعدادات الاتصال بمشروع Supabase المعتمد
///
/// المشروع المستهدف: ojvavmvpddswjbjxhjzh
/// بريد المالك الرسمي: abdallahadid2001@icloud.com
class SupabaseConfig {
  /// معرّف المشروع المعتمد
  static const String projectId = 'ojvavmvpddswjbjxhjzh';

  /// عنوان الـ API الرسمي للمشروع (يمكن تجاوزه بـ SUPABASE_URL إن لزم الأمر)
  static const String _defaultProjectUrl =
      'https://ojvavmvpddswjbjxhjzh.supabase.co';

  static const String projectUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: _defaultProjectUrl,
  );

  /// البريد المعتمد لحساب المالك
  static const String ownerEmail = 'abdallahadid2001@icloud.com';

  /// المفتاح العام (Anon/Publishable Key)
  /// يُقرأ بمرونة من SUPABASE_ANON_KEY أو SUPABASE_PUBLISHABLE_KEY
  /// سواء مُرر عبر --dart-define أو --dart-define-from-file=.env
  /// يُحظر قطيعاً وضع Service Role Key هنا!
  static const String _envAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static const String _envPublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: '',
  );

  /// المفتاح العام الفعلي المستخدم
  static String get anonKey {
    if (_envAnonKey.isNotEmpty) return _envAnonKey;
    if (_envPublishableKey.isNotEmpty) return _envPublishableKey;
    return '';
  }

  /// هل إعدادات الاتصال مكتملة وجاهزة للاتصال السحابي الحقيقي؟
  static bool get isConfigured {
    final key = anonKey;
    return projectUrl.isNotEmpty &&
        key.isNotEmpty &&
        key != 'sb_anon_placeholder' &&
        key != 'sb_publishable_placeholder';
  }
}
