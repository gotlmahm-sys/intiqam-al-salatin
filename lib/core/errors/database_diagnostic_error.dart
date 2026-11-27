import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// كائن تشخيصي آمن لأخطاء قاعدة البيانات والتخزين السحابي
/// يجمع التفاصيل الفنية الآمنة دون تسريب مفاتيح أو رموز مصادقة
@immutable
class DatabaseDiagnosticError {
  final String
  operation; // العملية (مثال: رفع صورة، حفظ سجل، تحديث حالة، قراءة بيانات)
  final String targetEntity; // الجدول أو السلة المتأثرة (مثال: knowledge_posts, knowledge-images)
  final String? originalCode; // كود الخطأ الأصلي من PostgreSQL أو Supabase (مثال: 23503, 42501)
  final String
  sanitizedTechnicalMessage; // الرسالة الفنية المنقاة من أي مفاتيح أو أسرار
  final String userFriendlyArabicMessage; // رسالة عربية مفهومة للمستخدم
  final String?
  failedColumnOrConstraint; // اسم العمود أو القيد المسبب للمشكلة إن توفر
  final DateTime timestamp;

  const DatabaseDiagnosticError({
    required this.operation,
    required this.targetEntity,
    this.originalCode,
    required this.sanitizedTechnicalMessage,
    required this.userFriendlyArabicMessage,
    this.failedColumnOrConstraint,
    required this.timestamp,
  });

  /// إنشاء كائن تشخيصي من استثناء عام أو سحابي
  factory DatabaseDiagnosticError.fromException({
    required Object exception,
    required String operation,
    required String targetEntity,
  }) {
    String? code;
    String rawMsg = exception.toString();
    String? constraint;
    String arabicMsg = 'حدث خطأ أثناء معالجة البيانات.';

    if (exception is PostgrestException) {
      code = exception.code;
      rawMsg = exception.message;
      final details = '${exception.details ?? ''} ${exception.hint ?? ''}'
          .trim();

      // استخراج اسم القيد أو العمود
      if (details.contains('constraint') || rawMsg.contains('constraint')) {
        final match = RegExp(r'constraint\s+"([^"]+)"')
            .firstMatch('$rawMsg $details');
        if (match != null) {
          constraint = match.group(1);
        }
      }
    } else if (exception is StorageException) {
      code = exception.statusCode;
      rawMsg = exception.message;
    } else {
      // فحص وجود كود خطأ في الرسالة العامة
      final codeMatch = RegExp(r'\b(23503|23505|42501|22P02|42P01|28P01)\b')
          .firstMatch(rawMsg);
      if (codeMatch != null) {
        code = codeMatch.group(1);
      }
    }

    if (code != null) {
      switch (code) {
        case '23503': // foreign key violation
          if (constraint?.contains('owner') == true ||
              rawMsg.contains('owner_user_id')) {
            arabicMsg = 'فشل التحقق من حساب المالك: معرف المالك غير مسجل في قاعدة بيانات المستخدمين.';
          } else if (constraint?.contains('category') == true) {
            arabicMsg = 'القسم المحدد غير موجود أو تم حذفه من قاعدة البيانات.';
          } else {
            arabicMsg = 'فشل الحفظ: يرتبط السجل ببيانات أخرى غير موجودة في النظام (Foreign Key).';
          }
          break;
        case '23505': // unique violation
          arabicMsg = 'توجد بيانات مسجلة بنفس هذا المعرف مسبقاً (Unique Violation - مكرر).';
          break;
        case '42501': // RLS policy violation / permission denied
          arabicMsg = 'صلاحية مرفوضة: سياسات الأمان (RLS) تمنع تنفيذ هذه العملية بهذا الحساب.';
          break;
        case '22P02': // invalid input syntax
          arabicMsg =
              'صيغة بيانات غير صحيحة مرسلة إلى الخادم (Invalid Input Syntax).';
          break;
        case '403':
          arabicMsg = 'فشل رفع الصورة: لا تملك صلاحية التخزين السحابي أو لم يتم التحقق من دور المالك.';
          break;
        case '413':
          arabicMsg = 'حجم ملف الصورة يتجاوز الحد المسموح به (5 ميجابايت).';
          break;
        default:
          if (rawMsg.contains('JWT') || rawMsg.contains('expired')) {
            arabicMsg =
                'انتهت جلسة تسجيل الدخول، يرجى إعادة تسجيل الدخول والمحاولة.';
          } else {
            arabicMsg =
                'تعذر إتمام العملية في قاعدة البيانات: ${_sanitize(rawMsg)}';
          }
      }
    } else {
      arabicMsg = 'خطأ تقني: ${_sanitize(rawMsg)}';
    }

    return DatabaseDiagnosticError(
      operation: operation,
      targetEntity: targetEntity,
      originalCode: code,
      sanitizedTechnicalMessage: _sanitize(rawMsg),
      userFriendlyArabicMessage: arabicMsg,
      failedColumnOrConstraint: constraint,
      timestamp: DateTime.now().toUtc(),
    );
  }

  /// إزالة أي كلمات مرور أو مفاتيح سرية قد تظهر في النصوص
  static String _sanitize(String text) {
    var s = text;
    s = s.replaceAll(RegExp(r'eyJ[a-zA-Z0-9_\-\.]{15,}'), '[REDACTED_JWT]');
    s = s.replaceAll(RegExp(r'sbp_[a-zA-Z0-9_\-]{10,}'), '[REDACTED_KEY]');
    s = s.replaceAll(
      RegExp(r'Bearer\s+[^\s,]+', caseSensitive: false),
      'Bearer [REDACTED_TOKEN]',
    );
    s = s.replaceAll(
      RegExp(
        r'password\s*[:=]\s*["\x27]?[^"\x27\s,]+["\x27]?',
        caseSensitive: false,
      ),
      'password: [REDACTED_PASSWORD]',
    );
    s = s.replaceAll(
      RegExp(
        r'anon[_-]?key\s*[:=]\s*["\x27]?[^"\x27\s,]+["\x27]?',
        caseSensitive: false,
      ),
      'anon_key: [REDACTED]',
    );
    return s;
  }

  @override
  String toString() {
    final parts = [
      'عملية: $operation',
      'الهدف: $targetEntity',
      if (originalCode != null) 'رمز الخطأ: $originalCode',
      if (failedColumnOrConstraint != null)
        'القيد المتأثر: $failedColumnOrConstraint',
      'الرسالة الفنية: $sanitizedTechnicalMessage',
    ];
    return parts.join(' | ');
  }

  /// ملخص تشخيصي آمن للعرض
  String toDiagnosticSummary() => toString();

  String get userFriendlyMessage => userFriendlyArabicMessage;
  String get sanitizedMessage => sanitizedTechnicalMessage;
  String? get originalErrorCode => originalCode;
}
