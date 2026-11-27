import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

export 'ocr_web_bridge_stub.dart' show OcrResult, testOcrHandler;

import 'ocr_web_bridge_stub.dart' show OcrResult, testOcrHandler;

@JS('performOcrOnImage')
external JSPromise<JSString> _performOcrOnImage(
  JSString base64Data,
  JSString mimeType,
  JSString languages,
);

/// تنفيذ محرك OCR الحقيقي في بيئة المتصفح (Web) عبر Tesseract.js WebAssembly
Future<OcrResult> performBrowserOcr({
  required Uint8List imageBytes,
  String? mimeType,
  String? languages,
}) async {
  if (testOcrHandler != null) {
    return testOcrHandler!(imageBytes);
  }

  try {
    final base64Data = base64Encode(imageBytes);
    final effectiveMime = mimeType ?? 'image/png';
    final effectiveLang = languages ?? 'ara+eng';

    final jsPromise = _performOcrOnImage(
      base64Data.toJS,
      effectiveMime.toJS,
      effectiveLang.toJS,
    );

    final jsString = await jsPromise.toDart;
    final resultJson = jsString.toDart;

    final Map<String, dynamic> decoded =
        jsonDecode(resultJson) as Map<String, dynamic>;

    final bool isSuccess = decoded['success'] == true;
    if (isSuccess) {
      final text = (decoded['text']?.toString() ?? '').trim();
      final confidence = (decoded['confidence'] as num?)?.toDouble() ?? 0.0;
      return OcrResult.success(text, confidence);
    } else {
      final err =
          decoded['error']?.toString() ?? 'فشل استخراج النصوص من الصورة';
      return OcrResult.failure(err);
    }
  } catch (e) {
    return OcrResult.failure('خطأ أثناء تشغيل محرك OCR في المتصفح: $e');
  }
}
