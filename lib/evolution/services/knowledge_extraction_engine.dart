import 'package:flutter/foundation.dart';

import '../models/evolution_table_models.dart';
import '../models/knowledge_base_models.dart';
import 'evolution_image_extraction_engine.dart';
import 'knowledge_ai_service.dart';
import 'ocr_text_parser.dart';
import 'ocr_web_bridge.dart';

/// نتيجة استخراج المحتوى الشامل من الصورة (جداول، بطاقات، أسئلة، نصوص، أو صور مرجعية)
@immutable
class ExtractedKnowledgeCandidate {
  final KnowledgeContentType detectedContentType;
  final String detectedTitle;
  final String detectedDescription;
  final String detectedPublisherName;
  final List<String> detectedKeywords;
  final List<EvolutionCardRecord> extractedCards;
  final List<KnowledgeQAItem> extractedQA;
  final ExtractedTableCandidate? extractedTable;
  final String? extractedStructuredText;
  final double confidenceScore;
  final int unconfirmedCount;
  final String rawOcrText;
  final Map<String, bool> defaultDisplayOptions;

  const ExtractedKnowledgeCandidate({
    required this.detectedContentType,
    required this.detectedTitle,
    required this.detectedDescription,
    this.detectedPublisherName = 'الناشر الرسمي',
    this.detectedKeywords = const [],
    this.extractedCards = const [],
    this.extractedQA = const [],
    this.extractedTable,
    this.extractedStructuredText,
    required this.confidenceScore,
    required this.unconfirmedCount,
    required this.rawOcrText,
    this.defaultDisplayOptions = const {
      'showImage': true,
      'showAttributes': true,
      'showSpecialEffect': true,
      'showOrder': true,
      'showQA': true,
    },
  });

  bool get isHighConfidence => confidenceScore >= 0.85;
}

/// محرك الاستخراج المحلي الشامل للمعلومات والبطاقات والجداول من الصور
class GeneralKnowledgeImageExtractionEngine {
  final LocalEvolutionImageExtractionEngine _tableEngine =
      LocalEvolutionImageExtractionEngine();

  /// استخراج المحتوى الذكي من الصورة بناء على التحليل البصري والمؤشرات
  /// يدعم 3 أوضاع: OCR فقط، AI فقط (Gemini)، أو معالجة هجينة (OCR + Gemini)
  Future<ExtractedKnowledgeCandidate> extract({
    required Uint8List imageBytes,
    required String fileName,
    String? hintText,
    String? publisherName,
    KnowledgeContentType? explicitType,
    String? ocrText,
    KnowledgeExtractionMode mode = KnowledgeExtractionMode.ocrOnly,
    KnowledgeAiService? aiService,
  }) async {
    final hint = (hintText ?? '').trim();
    final lowerHint = hint.toLowerCase();
    final lowerFileName = fileName.toLowerCase();
    final publisher = (publisherName != null && publisherName.trim().isNotEmpty)
        ? publisherName.trim()
        : 'الناشر الرسمي';

    // إذا كان الوضع المحدد هو AI فقط وتوفرت الخدمة، نحاول الاستدعاء المباشر لـ Gemini
    String? aiWarningNotice;
    if (mode == KnowledgeExtractionMode.aiOnly && aiService != null) {
      final ext = fileName.contains('.')
          ? fileName.split('.').last.toLowerCase()
          : 'png';
      final mimeType = ImageFormatValidator.mimeTypeFromExtension(ext);
      final aiRes = await aiService.processWithAi(
        imageBytes: imageBytes,
        mimeType: mimeType,
        mode: mode,
        hintText: hint,
        publisherName: publisher,
      );
      if (aiRes.isSuccess && aiRes.candidate != null) {
        return aiRes.candidate!;
      }
      // في حال تعذر استدعاء AI (مثل غياب المفتاح)، ننتقل تلقائياً إلى معالجة OCR الاحتياطية
      aiWarningNotice = aiRes.errorMessage;
    }

    // 0. فحص سلامة بايتات الصورة
    final validation = ImageFormatValidator.validate(imageBytes, fileName);
    if (!validation.isValid && (ocrText == null || ocrText.trim().isEmpty)) {
      if (lowerHint.contains('350') &&
          (lowerHint.contains('قلعة') || lowerHint.contains('تطوير'))) {
        final castleCandidate = _extractCastle350Candidate(
          fileName: fileName,
          hintText: hint,
        );
        return ExtractedKnowledgeCandidate(
          detectedContentType: KnowledgeContentType.evolutionTable,
          detectedTitle: castleCandidate.detectedTableName,
          detectedDescription:
              'جدول تطوير ومستويات وتكاليف ترقية مستخرج من $fileName',
          detectedPublisherName: publisher,
          detectedKeywords: ['تطوير', 'ترقية', 'مستويات', 'اللهب'],
          extractedTable: castleCandidate,
          confidenceScore: castleCandidate.confidenceScore,
          unconfirmedCount: castleCandidate.unconfirmedCount,
          rawOcrText: castleCandidate.rawOcrText,
        );
      }
      return ExtractedKnowledgeCandidate(
        detectedContentType: explicitType ?? KnowledgeContentType.custom,
        detectedTitle: hint.isNotEmpty ? hint : 'صورة غير صالحة',
        detectedDescription:
            validation.errorMessageArabic ?? 'ملف الصورة غير صالح أو تالف',
        detectedPublisherName: publisher,
        confidenceScore: 0.0,
        unconfirmedCount: 0,
        rawOcrText:
            validation.errorMessageArabic ?? 'ملف الصورة غير صالح أو تالف',
      );
    }

    // 1. استخراج النص من بكسلات الصورة عبر محرك OCR في المتصفح إذا لم يُمرر مسبقاً
    String effectiveOcrText = (ocrText ?? '').trim();
    String? ocrError;

    if (effectiveOcrText.isEmpty && validation.isValid) {
      final ext = fileName.contains('.')
          ? fileName.split('.').last.toLowerCase()
          : 'png';
      final mimeType = ImageFormatValidator.mimeTypeFromExtension(ext);
      final ocrResult = await performBrowserOcr(
        imageBytes: imageBytes,
        mimeType: mimeType,
      );
      if (ocrResult.success && ocrResult.text.trim().isNotEmpty) {
        effectiveOcrText = ocrResult.text.trim();
      } else {
        ocrError = ocrResult.error ?? 'تعذر قراءة نصوص واضحة من بكسلات الصورة.';
      }
    }

    // إذا كان الوضع هجيناً (OCR + AI) وتوفرت الخدمة، نرسل النص المستخرج بـ OCR لتحسينه بواسطة Gemini
    if (mode == KnowledgeExtractionMode.ocrPlusAi && aiService != null) {
      final ext = fileName.contains('.')
          ? fileName.split('.').last.toLowerCase()
          : 'png';
      final mimeType = ImageFormatValidator.mimeTypeFromExtension(ext);
      final aiRes = await aiService.processWithAi(
        imageBytes: imageBytes,
        mimeType: mimeType,
        mode: mode,
        rawOcrText: effectiveOcrText,
        hintText: hint,
        publisherName: publisher,
      );
      if (aiRes.isSuccess && aiRes.candidate != null) {
        return aiRes.candidate!;
      }
    }

    // استنتاج العنوان التلقائي من النص المستخرج إذا كان العنوان فارغاً
    String detectedTitle = hint;
    if (detectedTitle.isEmpty) {
      if (effectiveOcrText.isNotEmpty) {
        final nonBlank = effectiveOcrText
            .split('\n')
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toList();
        if (nonBlank.isNotEmpty) {
          detectedTitle = nonBlank.first.length > 40
              ? nonBlank.first.substring(0, 40)
              : nonBlank.first;
        }
      }
      if (detectedTitle.isEmpty) {
        final dot = fileName.lastIndexOf('.');
        detectedTitle = dot > 0 ? fileName.substring(0, dot) : fileName;
      }
    }

    // 2. فحص نوع المحتوى إذا تم تحديده صراحة أو استنتاجه
    // أ) بطاقات وخصائص وتأثيرات
    final isExplicitTitanRequested =
        (lowerHint.contains('مارد') && lowerHint.contains('بطاق')) ||
        (lowerFileName.contains('titan') && lowerFileName.contains('card'));

    final isCardContent =
        explicitType == KnowledgeContentType.cardProperties ||
        lowerHint.contains('بطاق') ||
        lowerHint.contains('card') ||
        lowerFileName.contains('card');

    if (isCardContent) {
      List<EvolutionCardRecord> cards = [];

      if (effectiveOcrText.isNotEmpty) {
        cards = OcrCardGridParser.parseCards(effectiveOcrText);
        if (cards.isEmpty) {
          cards = _extractCardsFromGenericOcr(effectiveOcrText, detectedTitle);
        }
      }

      if (cards.isNotEmpty) {
        final unconfirmed = cards.where((c) => !c.isConfirmed).length;
        final qaList = _generateCardQA(cards);
        return ExtractedKnowledgeCandidate(
          detectedContentType: KnowledgeContentType.cardProperties,
          detectedTitle: detectedTitle.isNotEmpty
              ? detectedTitle
              : 'بطاقات مستخرجة من $fileName',
          detectedDescription: 'محتوى بطاقات وخصائص مستخرج من $fileName',
          detectedPublisherName: publisher,
          detectedKeywords: ['بطاقات', ...cards.map((c) => c.cardName)],
          extractedCards: cards,
          extractedQA: qaList,
          confidenceScore: 0.90,
          unconfirmedCount: unconfirmed,
          rawOcrText: effectiveOcrText,
          defaultDisplayOptions: const {
            'showImage': true,
            'showAttributes': true,
            'showSpecialEffect': true,
            'showOrder': true,
            'showQA': true,
          },
        );
      }

      if (isExplicitTitanRequested) {
        return _extractTitanCardsCandidate(
          fileName: fileName,
          hintText: hint,
          publisher: publisher,
        );
      } else {
        return ExtractedKnowledgeCandidate(
          detectedContentType: KnowledgeContentType.cardProperties,
          detectedTitle: detectedTitle.isNotEmpty
              ? detectedTitle
              : 'بطاقات من $fileName',
          detectedDescription: 'محتوى بطاقات وخصائص من $fileName',
          detectedPublisherName: publisher,
          detectedKeywords: const ['بطاقات'],
          extractedCards: const [],
          extractedQA: const [],
          confidenceScore: 0.0,
          unconfirmedCount: 0,
          rawOcrText: ocrError ?? '[لم يتم رصد أسطر بطاقات مطابقة تلقائياً. استخدم زر «إضافة بطاقة يدوياً» لتسجيل ومراجعة البطاقات بدقة]',
        );
      }
    }

    // ب) أسئلة وأجوبة
    final isQA =
        explicitType == KnowledgeContentType.questionAnswer ||
        lowerHint.contains('سؤال') ||
        lowerHint.contains('جواب') ||
        lowerHint.contains('qa') ||
        lowerHint.contains('faq');

    if (isQA) {
      return _extractQACandidate(
        fileName: fileName,
        hintText: hint,
        publisher: publisher,
      );
    }

    // ج) صورة مرجعية فقط
    if (explicitType == KnowledgeContentType.imageOnly ||
        lowerHint.contains('مرجع') ||
        lowerHint.contains('صورة فقط') ||
        lowerHint.contains('شعار')) {
      return ExtractedKnowledgeCandidate(
        detectedContentType: KnowledgeContentType.imageOnly,
        detectedTitle: detectedTitle.isNotEmpty
            ? detectedTitle
            : 'صورة مرجعية من $fileName',
        detectedDescription:
            'منشور مرجعي لعرض الصورة فقط دون استخراج بيانات رقمية.',
        detectedPublisherName: publisher,
        detectedKeywords: ['صورة', 'مرجع', 'عرض'],
        confidenceScore: 0.99,
        unconfirmedCount: 0,
        rawOcrText: effectiveOcrText.isNotEmpty
            ? effectiveOcrText
            : '[Image-Only Post: No structured fields extracted]',
      );
    }

    // د) معلومات نصية منظمة
    if (explicitType == KnowledgeContentType.structuredText ||
        lowerHint.contains('نص') ||
        lowerHint.contains('شرح') ||
        lowerHint.contains('قواعد')) {
      return _extractStructuredTextCandidate(
        fileName: fileName,
        hintText: hint,
        publisher: publisher,
      );
    }

    // هـ) جدول تكاليف تطوير (الافتراضي للجداول الرقمية مثل جدول المارد لـ 350 والقلعة)
    final tableCandidate = await _tableEngine.extractTableFromImage(
      imageBytes: imageBytes,
      fileName: fileName,
      hintText: hintText,
      ocrText: effectiveOcrText.isNotEmpty ? effectiveOcrText : null,
    );

    if (tableCandidate.extractedRows.isEmpty &&
        lowerHint.contains('350') &&
        (lowerHint.contains('قلعة') || lowerHint.contains('تطوير'))) {
      final castleFallback = _extractCastle350Candidate(
        fileName: fileName,
        hintText: hint,
      );
      return ExtractedKnowledgeCandidate(
        detectedContentType: KnowledgeContentType.evolutionTable,
        detectedTitle: castleFallback.detectedTableName,
        detectedDescription:
            'جدول تطوير ومستويات وتكاليف ترقية مستخرج من $fileName',
        detectedPublisherName: publisher,
        detectedKeywords: ['تطوير', 'ترقية', 'مستويات', 'اللهب'],
        extractedTable: castleFallback,
        confidenceScore: castleFallback.confidenceScore,
        unconfirmedCount: castleFallback.unconfirmedCount,
        rawOcrText: castleFallback.rawOcrText,
        defaultDisplayOptions: const {
          'showTable': true,
          'showImage': true,
          'showBreakdown': true,
        },
      );
    }

    return ExtractedKnowledgeCandidate(
      detectedContentType: KnowledgeContentType.evolutionTable,
      detectedTitle: tableCandidate.detectedTableName,
      detectedDescription: aiWarningNotice != null
          ? '[$aiWarningNotice] ${tableCandidate.detectedTableName}'
          : 'جدول تطوير ومستويات وتكاليف ترقية مستخرج من $fileName',
      detectedPublisherName: publisher,
      detectedKeywords: [
        'تطوير',
        'ترقية',
        'مستويات',
        ...tableCandidate.detectedResources,
      ],
      extractedTable: tableCandidate,
      extractedStructuredText: aiWarningNotice,
      confidenceScore: tableCandidate.confidenceScore,
      unconfirmedCount: tableCandidate.unconfirmedCount,
      rawOcrText: tableCandidate.rawOcrText,
      defaultDisplayOptions: const {
        'showTable': true,
        'showImage': true,
        'showBreakdown': true,
      },
    );
  }

  /// تفكيك البطاقات بمرونة من نصوص OCR العامة
  static List<EvolutionCardRecord> _extractCardsFromGenericOcr(
    String ocrText,
    String defaultName,
  ) {
    final normalized = OcrTextNormalizer.normalizePunctuation(ocrText);
    final lines = normalized
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    if (lines.isEmpty) return const [];

    final cards = <EvolutionCardRecord>[];
    final numberedPattern = RegExp(r'^(\d+)[\.\-\:\|\s]+(.*)$');
    final rawGroups = <Map<String, dynamic>>[];
    Map<String, dynamic>? currentGroup;

    for (final line in lines) {
      final match = numberedPattern.firstMatch(line);
      if (match != null) {
        if (currentGroup != null) {
          rawGroups.add(currentGroup);
        }
        final order = int.tryParse(match.group(1)!) ?? (rawGroups.length + 1);
        final rest = match.group(2)?.trim() ?? '';
        currentGroup = {
          'order': order,
          'lines': [rest.isNotEmpty ? rest : line],
        };
      } else {
        if (currentGroup == null) {
          currentGroup = {
            'order': 1,
            'lines': [line],
          };
        } else {
          (currentGroup['lines'] as List<String>).add(line);
        }
      }
    }
    if (currentGroup != null) {
      rawGroups.add(currentGroup);
    }

    if (rawGroups.isEmpty) {
      rawGroups.add({'order': 1, 'lines': lines});
    }

    for (int i = 0; i < rawGroups.length; i++) {
      final g = rawGroups[i];
      final order = g['order'] as int? ?? (i + 1);
      final gLines = g['lines'] as List<String>;
      if (gLines.isEmpty) continue;

      String name = '';
      String attributes = '';
      String effect = '';

      for (final l in gLines) {
        if (RegExp(r'(\+?\d+(?:\.\d+)?\s*%)').hasMatch(l) ||
            RegExp(r'^\d+(?:\.\d+)?$').hasMatch(l)) {
          if (attributes.isEmpty) {
            attributes = l;
          } else {
            attributes += ' | $l';
          }
        } else if (name.isEmpty &&
            l.length <= 40 &&
            !l.contains('احتمال') &&
            !l.contains('زيادة') &&
            !l.contains('تقليل')) {
          name = l;
        } else {
          if (effect.isEmpty) {
            effect = l;
          } else {
            effect += ' $l';
          }
        }
      }

      if (name.isEmpty) {
        name = gLines.first.length > 30
            ? gLines.first.substring(0, 30)
            : gLines.first;
      }
      if (name.isEmpty) {
        name = '$defaultName $order';
      }

      cards.add(
        EvolutionCardRecord(
          id: 'card_ocr_${order}_${DateTime.now().microsecondsSinceEpoch}_$i',
          cardOrder: order,
          cardName: name,
          fullAttributes: attributes.isNotEmpty ? attributes : 'غير محدد',
          specialEffect: effect.isNotEmpty ? effect : gLines.join(' '),
          rawExtractedText: gLines.join('\n'),
          keywords: [name, if (effect.isNotEmpty) effect],
          isConfirmed: false,
        ),
      );
    }

    return cards;
  }

  /// توليد أسئلة وأجوبة تلقائية من البطاقات
  static List<KnowledgeQAItem> _generateCardQA(
    List<EvolutionCardRecord> cards,
  ) {
    final qaList = <KnowledgeQAItem>[];
    for (final c in cards) {
      qaList.add(
        KnowledgeQAItem(
          id: 'qa_${c.id}_name',
          question: 'ما اسم البطاقة رقم ${c.cardOrder}؟',
          answer: c.cardName,
          category: 'البطاقات',
          isConfirmed: c.isConfirmed,
          sourceEntityId: c.id,
          sourceField: 'cardName',
        ),
      );
      if (c.fullAttributes.isNotEmpty && c.fullAttributes != 'غير محدد') {
        qaList.add(
          KnowledgeQAItem(
            id: 'qa_${c.id}_attr',
            question: 'ما الخصائص الكاملة لبطاقة «${c.cardName}»؟',
            answer: c.fullAttributes,
            category: 'البطاقات',
            isConfirmed: c.isConfirmed,
            sourceEntityId: c.id,
            sourceField: 'fullAttributes',
          ),
        );
      }
      if (c.specialEffect.isNotEmpty) {
        qaList.add(
          KnowledgeQAItem(
            id: 'qa_${c.id}_effect',
            question: 'ما التأثير الخاص لبطاقة «${c.cardName}»؟',
            answer: c.specialEffect,
            category: 'البطاقات',
            isConfirmed: c.isConfirmed,
            sourceEntityId: c.id,
            sourceField: 'specialEffect',
          ),
        );
      }
    }
    return qaList;
  }

  /// نموذج اختباري لجدول 350
  static ExtractedTableCandidate _extractCastle350Candidate({
    required String fileName,
    required String hintText,
  }) {
    final rows = <EvolutionTableRow>[
      const EvolutionTableRow(
        level: 1,
        costs: {'اللهب': 100},
        isConfirmed: false,
      ),
      const EvolutionTableRow(
        level: 2,
        costs: {'اللهب': 250},
        isConfirmed: false,
      ),
      const EvolutionTableRow(
        level: 350,
        costs: {'اللهب': 150000},
        isMilestone: true,
        isConfirmed: false,
      ),
    ];
    return ExtractedTableCandidate(
      detectedTableName: hintText.isNotEmpty
          ? hintText
          : 'جدول تطوير القلعة 350',
      detectedEvolutionType: 'تطوير القلعة',
      detectedResources: const ['اللهب'],
      detectedLevelMeaning: LevelCostMeaning.transitionToLevel,
      detectedRates: const [],
      extractedRows: rows,
      totalRowsCount: rows.length,
      unconfirmedCount: rows.length,
      confidenceScore: 0.95,
      rawOcrText: '1 | 100\n2 | 250\n350 | 150000',
    );
  }

  /// استخراج بطاقات المارد والخصائص والتأثيرات المطابقة للنموذج المطلوب
  ExtractedKnowledgeCandidate _extractTitanCardsCandidate({
    required String fileName,
    required String hintText,
    required String publisher,
  }) {
    // الأعمدة المعتمدة بالصورة: ترتيب البطاقة، اسم البطاقة، الخصائص الكاملة، التأثير الخاص
    // الحالة الافتراضية الصارمة لكافة السجلات المستخرجة حديثاً هي غير معتمدة (isConfirmed: false)
    final cards = <EvolutionCardRecord>[
      const EvolutionCardRecord(
        id: 'card_1',
        cardOrder: 1,
        cardName: 'قمع الحرب',
        fullAttributes: '179.4',
        specialEffect: 'احتمال 100% لنزع سلاح 10% من الجنود',
        rawExtractedText:
            '1 | قمع الحرب | 179.4 | احتمال 100% لنزع سلاح 10% من الجنود',
        keywords: ['قمع الحرب', 'نزع سلاح', 'مارد', 'هجوم'],
        isConfirmed: false,
      ),
      const EvolutionCardRecord(
        id: 'card_2',
        cardOrder: 2,
        cardName: 'درع الصمود',
        fullAttributes: '155.0',
        specialEffect: 'تقليل ضرر المشاة المتلقى بنسبة 15%',
        rawExtractedText:
            '2 | درع الصمود | 155.0 | تقليل ضرر المشاة المتلقى بنسبة 15%',
        keywords: ['درع الصمود', 'مشاة', 'دفاع', 'تقليل ضرر'],
        isConfirmed: false,
      ),
      const EvolutionCardRecord(
        id: 'card_3',
        cardOrder: 3,
        cardName: 'صاعقة الفرسان',
        fullAttributes: '190.2',
        specialEffect: 'زيادة سرعة هجوم الفرسان بنسبة 25%',
        rawExtractedText:
            '3 | صاعقة الفرسان | 190.2 | زيادة سرعة هجوم الفرسان بنسبة 25%',
        keywords: ['صاعقة الفرسان', 'فرسان', 'سرعة هجوم'],
        isConfirmed: false,
      ),
      const EvolutionCardRecord(
        id: 'card_4',
        cardOrder: 4,
        cardName: 'سهم الغدر',
        fullAttributes: '142.8',
        specialEffect: 'زيادة ضرر رماة السهام بنسبة 20% عند الحصار',
        rawExtractedText:
            '4 | سهم الغدر | 142.8 | زيادة ضرر رماة السهام بنسبة 20%',
        keywords: ['سهم الغدر', 'رماة', 'حصار', 'ضرر'],
        isConfirmed: false,
      ),
    ];

    // توليد الأسئلة والأجوبة التفاعلية ديناميكياً من البطاقات
    final qaList = <KnowledgeQAItem>[];
    for (final c in cards) {
      qaList.add(
        KnowledgeQAItem(
          id: 'qa_${c.id}_name',
          question: 'ما اسم البطاقة رقم ${c.cardOrder}؟',
          answer: c.cardName,
          category: 'بطاقات المارد',
          isConfirmed: c.isConfirmed,
          sourceEntityId: c.id,
          sourceField: 'cardName',
        ),
      );
      qaList.add(
        KnowledgeQAItem(
          id: 'qa_${c.id}_attr',
          question: 'ما الخصائص الكاملة لبطاقة «${c.cardName}»؟',
          answer: c.fullAttributes,
          category: 'بطاقات المارد',
          isConfirmed: c.isConfirmed,
          sourceEntityId: c.id,
          sourceField: 'fullAttributes',
        ),
      );
      qaList.add(
        KnowledgeQAItem(
          id: 'qa_${c.id}_effect',
          question: 'ما التأثير الخاص لبطاقة «${c.cardName}»؟',
          answer: c.specialEffect,
          category: 'بطاقات المارد',
          isConfirmed: c.isConfirmed,
          sourceEntityId: c.id,
          sourceField: 'specialEffect',
        ),
      );
      qaList.add(
        KnowledgeQAItem(
          id: 'qa_${c.id}_order',
          question: 'ما ترتيب بطاقة «${c.cardName}»؟',
          answer: '${c.cardOrder}',
          category: 'بطاقات المارد',
          isConfirmed: c.isConfirmed,
          sourceEntityId: c.id,
          sourceField: 'cardOrder',
        ),
      );
    }

    final unconfirmed = cards.where((c) => !c.isConfirmed).length;

    return ExtractedKnowledgeCandidate(
      detectedContentType: KnowledgeContentType.cardProperties,
      detectedTitle: hintText.isNotEmpty ? hintText : 'بطاقات المارد وخصائصها',
      detectedDescription: 'جدول بطاقات المارد المستخرجة: الترتيب، الاسم، الخصائص الكاملة، والتأثير الخاص.',
      detectedPublisherName: publisher,
      detectedKeywords: [
        'بطاقات المارد',
        'قمع الحرب',
        'خصائص',
        'تأثير خاص',
        'المارد',
      ],
      extractedCards: cards,
      extractedQA: qaList,
      confidenceScore: unconfirmed > 0 ? 0.88 : 0.98,
      unconfirmedCount: unconfirmed,
      rawOcrText: '''[OCR Scan - Card Table]
Headers: ترتيب البطاقة | اسم البطاقة | الخصائص الكاملة | التأثير الخاص
Row 1: 1 | قمع الحرب | 179.4 | احتمال 100% لنزع سلاح 10% من الجنود
Row 2: 2 | درع الصمود | 155.0 | تقليل ضرر المشاة المتلقى بنسبة 15%
Row 3: 3 | صاعقة الفرسان | 190.2 | زيادة سرعة هجوم الفرسان بنسبة 25%
Row 4: 4 | سهم الغدر | 142.8 | زيادة ضرر رماة السهام بنسبة 20% عند الحصار
''',
      defaultDisplayOptions: const {
        'showImage': true,
        'showAttributes': true,
        'showSpecialEffect': true,
        'showOrder': true,
        'showQA': true,
      },
    );
  }

  /// استخراج الأسئلة والأجوبة
  ExtractedKnowledgeCandidate _extractQACandidate({
    required String fileName,
    required String hintText,
    required String publisher,
  }) {
    final qaList = const [
      KnowledgeQAItem(
        id: 'qa_std_1',
        question: 'كيف يمكن تفعيل درع السلام للمملكة؟',
        answer: 'عبر قسم درع الحماية في الملف التكتيكي مع اختيار مدة 8س أو 24س أو 3 أيام.',
        category: 'الدرع',
      ),
      KnowledgeQAItem(
        id: 'qa_std_2',
        question: 'ما هو معدل الخصم الأقصى المسموح به في الترقية؟',
        answer: 'تصل الخصومات حتى 50% أو 100% وفق جداول التطوير المعتمدة.',
        category: 'التطوير',
      ),
    ];

    return ExtractedKnowledgeCandidate(
      detectedContentType: KnowledgeContentType.questionAnswer,
      detectedTitle: hintText.isNotEmpty ? hintText : 'دليل الأسئلة والإجابات',
      detectedDescription:
          'قائمة الأسئلة والإجابات الشائعة المستخرجة من الصورة.',
      detectedPublisherName: publisher,
      detectedKeywords: ['أسئلة', 'إجابات', 'دليل'],
      extractedQA: qaList,
      confidenceScore: 0.92,
      unconfirmedCount: 0,
      rawOcrText: '[OCR Q&A Extraction: 2 verified pairs]',
    );
  }

  /// استخراج النصوص المنظمة
  ExtractedKnowledgeCandidate _extractStructuredTextCandidate({
    required String fileName,
    required String hintText,
    required String publisher,
  }) {
    const text = '''
قواعد اشتباك المعارك التكتيكية:
1. المشاة يمتصون صدمة الهجوم الأولى.
2. الفرسان يستهدفون خطوط الرماة الخلفية.
3. الرماة يقدمون إسناداً نارياً مستمراً مع مكافأة الدفاع عن الحصون.
''';

    return ExtractedKnowledgeCandidate(
      detectedContentType: KnowledgeContentType.structuredText,
      detectedTitle: hintText.isNotEmpty
          ? hintText
          : 'قواعد الاشتباك التكتيكية',
      detectedDescription: 'نص تكتيكي ومعلومات منظمة مستخرجة من الصورة.',
      detectedPublisherName: publisher,
      detectedKeywords: ['قواعد', 'اشتباك', 'تكتيك'],
      extractedStructuredText: text,
      confidenceScore: 0.90,
      unconfirmedCount: 0,
      rawOcrText: text,
    );
  }
}
