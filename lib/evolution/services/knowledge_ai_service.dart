import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/supabase_service.dart';
import '../models/evolution_table_models.dart';
import '../models/knowledge_base_models.dart';
import 'evolution_image_extraction_engine.dart';
import 'knowledge_extraction_engine.dart';

/// أوضاع المعالجة والاستخراج المتاحة في مكتبة المعرفة
enum KnowledgeExtractionMode {
  /// الوضع الأول: OCR فقط (محرك محلي بحت بدون استدعاء الذكاء الاصطناعي)
  ocrOnly,

  /// الوضع الثاني: AI فقط (تحليل الصورة مباشرة بواسطة Google Gemini)
  aiOnly,

  /// الوضع الثالث: OCR + AI (معالجة هجينة: استخراج أولي بـ OCR ثم تحسين وتنظيم بـ Gemini)
  ocrPlusAi,
}

extension KnowledgeExtractionModeExt on KnowledgeExtractionMode {
  String get labelArabic {
    switch (this) {
      case KnowledgeExtractionMode.ocrOnly:
        return 'محرك OCR فقط';
      case KnowledgeExtractionMode.aiOnly:
        return 'ذكاء اصطناعي فقط (Gemini)';
      case KnowledgeExtractionMode.ocrPlusAi:
        return 'هجين (OCR + Gemini)';
    }
  }

  String get descriptionArabic {
    switch (this) {
      case KnowledgeExtractionMode.ocrOnly:
        return 'استخراج النصوص والأرقام محلياً عبر محرك المتصفح دون الحاجة لاتصال بـ AI.';
      case KnowledgeExtractionMode.aiOnly:
        return 'إرسال الصورة إلى Google Gemini لتحليل المحتوى وتصنيفه واستخراج البيانات.';
      case KnowledgeExtractionMode.ocrPlusAi:
        return 'استخراج النصوص بـ OCR أولاً، ثم استخدام Gemini لإعادة التدقيق والمحاذاة.';
    }
  }
}

/// نتيجة استدعاء خدمة الذكاء الاصطناعي
class KnowledgeAiResult {
  final bool isSuccess;
  final bool isKeyConfigured;
  final String? errorMessage;
  final ExtractedKnowledgeCandidate? candidate;
  final String? rawText;
  final String? modelUsed;

  const KnowledgeAiResult({
    required this.isSuccess,
    this.isKeyConfigured = true,
    this.errorMessage,
    this.candidate,
    this.rawText,
    this.modelUsed,
  });

  factory KnowledgeAiResult.success({
    required ExtractedKnowledgeCandidate candidate,
    String? rawText,
    String? modelUsed,
  }) {
    return KnowledgeAiResult(
      isSuccess: true,
      candidate: candidate,
      rawText: rawText,
      modelUsed: modelUsed,
    );
  }

  factory KnowledgeAiResult.failure(
    String message, {
    bool isKeyConfigured = true,
  }) {
    return KnowledgeAiResult(
      isSuccess: false,
      isKeyConfigured: isKeyConfigured,
      errorMessage: message,
    );
  }
}

/// خدمة وسيطة في Flutter لاستدعاء خدمة Google AI Studio عبر Supabase Edge Function
class KnowledgeAiService {
  final SupabaseClient? _client;
  final String _functionName;

  KnowledgeAiService({
    SupabaseClient? client,
    this._functionName = 'knowledge-ai-assistant',
  }) : _client = client ?? SupabaseService.client;

  /// إرسال طلب استخراج وتحليل ذكي إلى Edge Function
  Future<KnowledgeAiResult> processWithAi({
    required Uint8List? imageBytes,
    required String? mimeType,
    required KnowledgeExtractionMode mode,
    String? rawOcrText,
    String? hintText,
    String? publisherName,
  }) async {
    if (mode == KnowledgeExtractionMode.ocrOnly) {
      return KnowledgeAiResult.failure(
        'الوضع المحدد هو OCR فقط؛ لا يتطلب استدعاء AI.',
      );
    }

    if (_client == null || _client.auth.currentSession == null) {
      return KnowledgeAiResult.failure(
        'يتطلب التحليل بالذكاء الاصطناعي جلسة مسجلة في التطبيق للاتصال بالخدمة الخلفية الآمنة.',
      );
    }

    try {
      final base64Data = imageBytes != null ? base64Encode(imageBytes) : null;

      final payload = {
        'mode': mode == KnowledgeExtractionMode.aiOnly
            ? 'ai_only'
            : 'ocr_plus_ai',
        'imageBytesBase64': base64Data,
        'mimeType': mimeType ?? 'image/png',
        'rawOcrText': rawOcrText ?? '',
        'hintText': hintText ?? '',
      };

      final response = await _client.functions.invoke(
        _functionName,
        body: payload,
      );

      final data = response.data;
      if (data == null || data is! Map) {
        return KnowledgeAiResult.failure(
          'استجابة غير متوقعة من خدمة الذكاء الاصطناعي (${response.status}).',
        );
      }

      final success = data['success'] == true;
      final isConfigured = data['isConfigured'] != false;
      if (!success) {
        final msg =
            data['messageArabic'] as String? ??
            data['error'] as String? ??
            'فشلت معالجة الطلب في خدمة الذكاء الاصطناعي.';
        return KnowledgeAiResult.failure(msg, isKeyConfigured: isConfigured);
      }

      final rawResult = data['result'] as Map<String, dynamic>? ?? {};
      final modelUsed = data['modelUsed'] as String?;

      final candidate = _parseCandidate(
        rawResult,
        fallbackPublisher: publisherName ?? 'الناشر الرسمي',
      );

      return KnowledgeAiResult.success(
        candidate: candidate,
        rawText: rawResult['rawExtractedText'] as String?,
        modelUsed: modelUsed,
      );
    } on FunctionException catch (fe) {
      final details = fe.details;
      if (details is Map && details['messageArabic'] != null) {
        return KnowledgeAiResult.failure(
          details['messageArabic'] as String,
          isKeyConfigured: details['isConfigured'] != false,
        );
      }
      return KnowledgeAiResult.failure(
        'خطأ أثناء استدعاء وظيفة الذكاء الاصطناعي: ${fe.status} ${fe.reasonPhrase ?? fe.details ?? ""}',
      );
    } catch (e) {
      return KnowledgeAiResult.failure('تعذر إكمال التحليل الذكي: $e');
    }
  }

  /// تحليل وتنظيم النصوص المنسوخة أو الأسئلة والأجوبة أو الملاحظات عبر Gemini
  Future<KnowledgeAiResult> analyzeTextWithAi({
    required String text,
    String? hintText,
    String? publisherName,
  }) async {
    return processWithAi(
      imageBytes: null,
      mimeType: null,
      mode: KnowledgeExtractionMode.ocrPlusAi,
      rawOcrText: text,
      hintText: hintText ?? 'يرجى استخراج وتصنيف هذا المحتوى النصي إلى جدول أو أسئلة وأجوبة أو بطاقات.',
      publisherName: publisherName,
    );
  }

  /// تحويل كائن الـ JSON الوارد من Gemini إلى ExtractedKnowledgeCandidate المنظم
  ExtractedKnowledgeCandidate _parseCandidate(
    Map<String, dynamic> map, {
    required String fallbackPublisher,
  }) {
    // 1. تحديد نوع المحتوى
    KnowledgeContentType contentType = KnowledgeContentType.custom;
    final typeStr = map['detectedContentType'] as String?;
    for (final t in KnowledgeContentType.values) {
      if (t.name == typeStr) {
        contentType = t;
        break;
      }
    }

    final title =
        map['detectedTitle'] as String? ?? 'محتوى مستخرج عبر Gemini AI';
    final desc = map['detectedDescription'] as String? ?? '';
    final keywords =
        (map['detectedKeywords'] as List?)
            ?.map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];
    final confidence = (map['confidenceScore'] as num?)?.toDouble() ?? 0.9;
    final rawText = map['rawExtractedText'] as String? ?? '';

    // 2. تحليل الجداول إن وجدت
    ExtractedTableCandidate? tableCandidate;
    if (map['extractedTable'] is Map) {
      final tMap = map['extractedTable'] as Map<String, dynamic>;
      final resources =
          (tMap['detectedResources'] as List?)
              ?.map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const <String>[];

      final rows = <EvolutionTableRow>[];
      if (tMap['extractedRows'] is List) {
        for (final r in tMap['extractedRows']) {
          if (r is Map) {
            final lvl = (r['level'] as num?)?.toInt() ?? 1;
            final costs = <String, int>{};
            if (r['costs'] is Map) {
              r['costs'].forEach((k, v) {
                final costNum = (v as num?)?.toInt();
                if (costNum != null) {
                  costs[k.toString()] = costNum;
                }
              });
            }
            rows.add(
              EvolutionTableRow(
                level: lvl,
                costs: costs,
                isConfirmed: r['isConfirmed'] == true,
              ),
            );
          }
        }
      }

      tableCandidate = ExtractedTableCandidate(
        detectedTableName: tMap['detectedTableName'] as String? ?? title,
        detectedResources: resources,
        extractedRows: rows,
        rawOcrText: rawText,
        confidenceScore: confidence,
      );
    }

    // 3. تحليل البطاقات إن وجدت
    final cards = <EvolutionCardRecord>[];
    if (map['extractedCards'] is List) {
      int order = 1;
      for (final c in map['extractedCards']) {
        if (c is Map) {
          cards.add(
            EvolutionCardRecord(
              id: 'c_${DateTime.now().millisecondsSinceEpoch}_$order',
              cardOrder: (c['cardOrder'] as num?)?.toInt() ?? order,
              cardName: c['cardName'] as String? ?? 'بطاقة $order',
              fullAttributes: c['fullAttributes'] as String? ?? '',
              specialEffect: c['specialEffect'] as String? ?? '',
              isConfirmed: c['isConfirmed'] == true,
            ),
          );
          order++;
        }
      }
    }

    // 4. تحليل الأسئلة والأجوبة إن وجدت
    final qaList = <KnowledgeQAItem>[];
    if (map['extractedQA'] is List) {
      int idx = 1;
      for (final q in map['extractedQA']) {
        if (q is Map) {
          qaList.add(
            KnowledgeQAItem(
              id: 'qa_${DateTime.now().millisecondsSinceEpoch}_$idx',
              question: q['question'] as String? ?? '',
              answer: q['answer'] as String? ?? '',
              isConfirmed: true,
            ),
          );
          idx++;
        }
      }
    }

    return ExtractedKnowledgeCandidate(
      detectedContentType: contentType,
      detectedTitle: title,
      detectedDescription: desc,
      detectedPublisherName: fallbackPublisher,
      detectedKeywords: keywords,
      extractedCards: cards,
      extractedQA: qaList,
      extractedTable: tableCandidate,
      confidenceScore: confidence,
      unconfirmedCount:
          cards.where((c) => !c.isConfirmed).length +
          (tableCandidate?.unconfirmedCount ?? 0),
      rawOcrText: rawText,
    );
  }
}
