import 'dart:typed_data';

/// نتيجة استخراج النصوص والأرقام عبر محرك OCR
class OcrResult {
  final bool success;
  final String text;
  final double confidence;
  final String? error;

  const OcrResult({
    required this.success,
    this.text = '',
    this.confidence = 0.0,
    this.error,
  });

  factory OcrResult.failure(String error) => OcrResult(
        success: false,
        error: error,
      );

  factory OcrResult.success(String text, [double confidence = 0.0]) => OcrResult(
        success: true,
        text: text,
        confidence: confidence,
      );
}

/// موفر اختباري اختياري لتغذية نتائج OCR في بيئة الاختبارات الآلية (VM)
OcrResult Function(Uint8List bytes)? testOcrHandler;

/// تنفيذ الـ Stub للبيئات غير الويب (مثل اختبارات Dart VM)
Future<OcrResult> performBrowserOcr({
  required Uint8List imageBytes,
  String? mimeType,
  String? languages,
}) async {
  if (testOcrHandler != null) {
    return testOcrHandler!(imageBytes);
  }
  return OcrResult.failure(
    'محرك Tesseract OCR يعمل في بيئة المتصفح (Web).',
  );
}
