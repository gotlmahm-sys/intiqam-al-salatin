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
  static const String _defaultAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im9qdmF2bXZwZGRzd2pianhoanpoIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTE3Mzk5ODksImV4cCI6MjEwNzMxNTk4OX0.QKk_i5QYTGbY25--VRHWjyYithc3DZ0wd1mGNiJxVAI';

  static const String _envAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: _defaultAnonKey,
  );

  static const String _envPublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: '',
  );

  /// المفتاح العام الفعلي المستخدم
  static String get anonKey {
    if (_envAnonKey.isNotEmpty) return _envAnonKey;
    if (_envPublishableKey.isNotEmpty) return _envPublishableKey;
    return _defaultAnonKey;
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
