import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

/// نتيجة اختيار الصورة مع التحقق من الصيغ والبيانات
@immutable
class KnowledgeImagePickResult {
  final bool isSuccess;
  final Uint8List? bytes;
  final String? base64Data;
  final String? fileName;
  final String? extension;
  final double fileSizeKb;
  final String? errorMessageArabic;

  const KnowledgeImagePickResult._({
    required this.isSuccess,
    this.bytes,
    this.base64Data,
    this.fileName,
    this.extension,
    this.fileSizeKb = 0.0,
    this.errorMessageArabic,
  });

  factory KnowledgeImagePickResult.success({
    required Uint8List bytes,
    required String fileName,
    required String extension,
  }) {
    final base64Str = base64Encode(bytes);
    final sizeKb = bytes.lengthInBytes / 1024.0;
    return KnowledgeImagePickResult._(
      isSuccess: true,
      bytes: bytes,
      base64Data: base64Str,
      fileName: fileName,
      extension: extension.toLowerCase(),
      fileSizeKb: double.parse(sizeKb.toStringAsFixed(1)),
    );
  }

  factory KnowledgeImagePickResult.failure(String error) {
    return KnowledgeImagePickResult._(
      isSuccess: false,
      errorMessageArabic: error,
    );
  }

  factory KnowledgeImagePickResult.cancelled() {
    return const KnowledgeImagePickResult._(
      isSuccess: false,
      errorMessageArabic: 'تم إلغاء اختيار الصورة.',
    );
  }
}

/// خدمة اختيار وفحص الصور المرجعية من جهاز المستخدم
class KnowledgeImagePickerService {
  final ImagePicker _picker;

  KnowledgeImagePickerService({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  /// قائمة الصيغ المعتمدة للويب والموبايل
  static const List<String> supportedExtensions = [
    'png',
    'jpg',
    'jpeg',
    'webp',
  ];

  /// التحقق من دعم صيغة الملف
  static bool isExtensionSupported(String fileName) {
    final ext = _extractExtension(fileName);
    return supportedExtensions.contains(ext.toLowerCase());
  }

  static String _extractExtension(String fileName) {
    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex < 0 || dotIndex == fileName.length - 1) return '';
    return fileName.substring(dotIndex + 1).toLowerCase();
  }

  /// فتح منتقي الملفات واختيار صورة مع التحقق الصارم من الامتداد
  Future<KnowledgeImagePickResult> pickImage({
    ImageSource source = ImageSource.gallery,
  }) async {
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        maxWidth: 2560,
        maxHeight: 2560,
        imageQuality: 90,
      );

      if (file == null) {
        return KnowledgeImagePickResult.cancelled();
      }

      final fileName = file.name;
      final ext = _extractExtension(fileName);

      if (!supportedExtensions.contains(ext)) {
        return KnowledgeImagePickResult.failure(
          'صيغة الملف غير مدعومة ($ext). الصيغ المدعومة فقط هي: PNG, JPG, JPEG, WebP.',
        );
      }

      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        return KnowledgeImagePickResult.failure('الملف المختار فارغ (0 بايت).');
      }

      return KnowledgeImagePickResult.success(
        bytes: bytes,
        fileName: fileName,
        extension: ext,
      );
    } catch (e) {
      return KnowledgeImagePickResult.failure(
        'تعذر قراءة ملف الصورة من الجهاز: ${e.toString()}',
      );
    }
  }

  /// معالجة بايتات صورة مباشرة (مفيد للاختبارات والسحب والإفلات)
  KnowledgeImagePickResult processImageBytes({
    required Uint8List bytes,
    required String fileName,
  }) {
    final ext = _extractExtension(fileName);
    if (!supportedExtensions.contains(ext)) {
      return KnowledgeImagePickResult.failure(
        'صيغة الملف غير مدعومة ($ext). الصيغ المدعومة فقط هي: PNG, JPG, JPEG, WebP.',
      );
    }

    if (bytes.isEmpty) {
      return KnowledgeImagePickResult.failure('الملف المختار فارغ (0 بايت).');
    }

    return KnowledgeImagePickResult.success(
      bytes: bytes,
      fileName: fileName,
      extension: ext,
    );
  }
}
