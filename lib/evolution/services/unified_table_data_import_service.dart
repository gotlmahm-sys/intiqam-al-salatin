import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/evolution_table_models.dart';
import '../models/knowledge_base_models.dart';
import '../../core/utils/ocr_text_normalizer.dart';
import 'titan_300_json_importer.dart';
import 'seed_titan_300_table_data.dart';

/// تنسيقات الإدخال المدعومة في مركز الاستيراد الموحد
enum ImportedDataFormat {
  jsonTitan300,
  jsonGeneral,
  tsvTable,
  csvTable,
  pipeTable,
  whitespaceTable,
  faqText,
  plainText,
  unknown,
}

extension ImportedDataFormatExt on ImportedDataFormat {
  String get labelArabic {
    switch (this) {
      case ImportedDataFormat.jsonTitan300:
        return 'JSON مخصص (المارد 300)';
      case ImportedDataFormat.jsonGeneral:
        return 'JSON عام (مصفوفة كائنات)';
      case ImportedDataFormat.tsvTable:
        return 'جدول مجدول (Tab / Excel)';
      case ImportedDataFormat.csvTable:
        return 'جدول مفصول بفواصل (CSV)';
      case ImportedDataFormat.pipeTable:
        return 'جدول مفصول بأشرطة (Markdown Pipe |)';
      case ImportedDataFormat.whitespaceTable:
        return 'جدول مفصول بمسافات';
      case ImportedDataFormat.faqText:
        return 'أسئلة وأجوبة (س/ج)';
      case ImportedDataFormat.plainText:
        return 'نص معلوماتي عام';
      case ImportedDataFormat.unknown:
        return 'تنسيق غير معروف';
    }
  }
}

/// نتيجة المعالجة والاستيراد الموحدة لجميع مسارات الإدخال
@immutable
class UnifiedImportResult {
  final bool isValid;
  final EvolutionTable? table;
  final List<EvolutionTableRow> rows;
  final List<String> resources;
  final List<String> errors;
  final List<String> warnings;
  final List<int> missingLevels;
  final List<int> duplicateLevels;
  final List<int> milestoneLevels;
  final ImportedDataFormat detectedFormat;
  final List<KnowledgeQAItem>? qaItems;
  final String? textContent;
  final String? rawSource;

  const UnifiedImportResult({
    required this.isValid,
    this.table,
    this.rows = const [],
    this.resources = const [],
    this.errors = const [],
    this.warnings = const [],
    this.missingLevels = const [],
    this.duplicateLevels = const [],
    this.milestoneLevels = const [],
    required this.detectedFormat,
    this.qaItems,
    this.textContent,
    this.rawSource,
  });

  List<KnowledgeQAItem>? get faqEntries => qaItems;
  int get milestoneCount => milestoneLevels.length;
  int get unconfirmedCount => rows.where((r) => !r.isConfirmed).length;
  bool get isSuccess => isValid && errors.isEmpty;
  bool get hasWarnings => warnings.isNotEmpty;
  bool get hasErrors => errors.isNotEmpty;
  int get totalRowsCount => rows.length;
  String get errorMessageArabic => errors.isNotEmpty
      ? errors.join('\n')
      : (warnings.isNotEmpty ? warnings.join('\n') : '');

  factory UnifiedImportResult.failure({
    required List<String> errors,
    ImportedDataFormat format = ImportedDataFormat.unknown,
    String? rawSource,
  }) {
    return UnifiedImportResult(
      isValid: false,
      errors: errors,
      detectedFormat: format,
      rawSource: rawSource,
    );
  }
}

/// خدمة مركز الاستيراد والتحليل الموحد لجميع صيغ البيانات
/// Unified Knowledge & Data Import Engine
class UnifiedTableDataImportService {
  /// الكشف التلقائي عن نوع التنسيق المدخل
  static ImportedDataFormat detectFormat(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return ImportedDataFormat.unknown;

    // 1. فحص JSON
    if ((trimmed.startsWith('[') && trimmed.endsWith(']')) ||
        (trimmed.startsWith('{') && trimmed.endsWith('}'))) {
      if (trimmed.contains('"gold_cost"') || trimmed.contains("'gold_cost'")) {
        return ImportedDataFormat.jsonTitan300;
      }
      return ImportedDataFormat.jsonGeneral;
    }

    // 2. فحص نمط الأسئلة والأجوبة (س/ج أو Q&A)
    final faqRegExp = RegExp(
      r'(?:^|\n)\s*(?:س|سؤال|س\s*:|سؤال\s*:|Q\s*:|Question\s*:)\s*.+',
      caseSensitive: false,
    );
    if (faqRegExp.hasMatch(trimmed) &&
        RegExp(
          r'(?:^|\n)\s*(?:ج|جواب|ج\s*:|جواب\s*:|A\s*:|Answer\s*:)\s*.+',
          caseSensitive: false,
        ).hasMatch(trimmed)) {
      return ImportedDataFormat.faqText;
    }

    // 3. فحص الجداول المجدولة
    final lines = trimmed
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.length >= 2) {
      if (lines.any((l) => l.contains('\t'))) {
        return ImportedDataFormat.tsvTable;
      }
      if (lines.any((l) => l.contains('|'))) {
        return ImportedDataFormat.pipeTable;
      }
      if (lines.any((l) => l.contains(',') && RegExp(r'\d+').hasMatch(l))) {
        return ImportedDataFormat.csvTable;
      }
      // فحص المسافات بين أرقام
      if (lines.any((l) => RegExp(r'^\d+\s+\d+').hasMatch(l))) {
        return ImportedDataFormat.whitespaceTable;
      }
    }

    return ImportedDataFormat.plainText;
  }

  /// استيراد عام من أي نص (يكتشف النوع آلياً ويوجهه للمسار المناسب)
  static UnifiedImportResult importFromAnyText(
    String rawInput, {
    String? tableName,
    String? milestoneResourceName,
    String? categoryId,
  }) {
    final format = detectFormat(rawInput);

    switch (format) {
      case ImportedDataFormat.jsonTitan300:
      case ImportedDataFormat.jsonGeneral:
        return importFromJson(
          rawInput,
          tableName: tableName,
          milestoneResourceName: milestoneResourceName,
          categoryId: categoryId,
        );

      case ImportedDataFormat.tsvTable:
      case ImportedDataFormat.csvTable:
      case ImportedDataFormat.pipeTable:
      case ImportedDataFormat.whitespaceTable:
        return importFromDelimitedText(
          rawInput,
          tableName: tableName,
          milestoneResourceName: milestoneResourceName,
          categoryId: categoryId,
        );

      case ImportedDataFormat.faqText:
        return importFaqText(rawInput, title: tableName);

      case ImportedDataFormat.plainText:
      case ImportedDataFormat.unknown:
        // محاولة التحليل كجدول أولاً، فإن لم ينجح يعود كنص عام
        final tableAttempt = importFromDelimitedText(
          rawInput,
          tableName: tableName,
          milestoneResourceName: milestoneResourceName,
          categoryId: categoryId,
        );
        if (tableAttempt.isValid && tableAttempt.rows.isNotEmpty) {
          return tableAttempt;
        }
        return importPlainText(rawInput, title: tableName);
    }
  }

  /// 1. استيراد البيانات من نص مجدول مفصول (TSV / CSV / Pipe / Spaces)
  static UnifiedImportResult importFromDelimitedText(
    String rawText, {
    String? tableName,
    String? milestoneResourceName,
    String? categoryId,
    double defaultDiscount = 0.0,
    String? delimiter,
  }) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      return UnifiedImportResult.failure(
        errors: ['النص المدخل فارغ؛ يرجى لصق بيانات جدول صالحة.'],
      );
    }

    final normalized = OcrTextNormalizer.normalizeDigits(trimmed);
    final rawLines = normalized
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    if (rawLines.isEmpty) {
      return UnifiedImportResult.failure(
        errors: ['لا توجد أسطر بيانات قابلة للتحليل.'],
      );
    }

    // الكشف عن الفاصل الأنسب أو استخدام الفاصل المحدد
    Pattern activeDelimiter;
    ImportedDataFormat detectedFormat;
    if (delimiter != null) {
      activeDelimiter = delimiter;
      if (delimiter == '\t') {
        detectedFormat = ImportedDataFormat.tsvTable;
      } else if (delimiter == ',') {
        detectedFormat = ImportedDataFormat.csvTable;
      } else if (delimiter == '|') {
        detectedFormat = ImportedDataFormat.pipeTable;
      } else {
        detectedFormat = ImportedDataFormat.whitespaceTable;
      }
    } else if (rawLines.any((l) => l.contains('\t'))) {
      activeDelimiter = '\t';
      detectedFormat = ImportedDataFormat.tsvTable;
    } else if (rawLines.any((l) => l.contains('|'))) {
      activeDelimiter = '|';
      detectedFormat = ImportedDataFormat.pipeTable;
    } else if (rawLines.any((l) => l.contains(','))) {
      activeDelimiter = ',';
      detectedFormat = ImportedDataFormat.csvTable;
    } else {
      activeDelimiter = RegExp(r'\s+');
      detectedFormat = ImportedDataFormat.whitespaceTable;
    }

    final detectedResources = <String>[];
    final rows = <EvolutionTableRow>[];
    final errors = <String>[];
    final warnings = <String>[];
    final milestoneLevelsFound = <int>[];
    final seenLevels = <int>{};
    final duplicateLevels = <int>[];

    final effectiveMilestoneName =
        (milestoneResourceName != null &&
            milestoneResourceName.trim().isNotEmpty)
        ? milestoneResourceName.trim()
        : SeedTitan300TableData.defaultMilestoneResourceName;

    // استخراج ترويسة الأعمدة إن وجدت
    int dataStartIndex = 0;
    final firstLine = rawLines.first;
    final firstLineNormalized = OcrTextNormalizer.normalizePunctuation(
      firstLine,
    );

    if (firstLineNormalized.contains('المستوى') ||
        firstLineNormalized.toLowerCase().contains('level') ||
        firstLineNormalized.toLowerCase().contains('lvl')) {
      final headerCells = firstLine
          .split(activeDelimiter)
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty)
          .toList();
      for (int i = 1; i < headerCells.length; i++) {
        final colName = headerCells[i]
            .replaceAll(RegExp(r'^[#|\-:]+'), '')
            .trim();
        if (colName.isNotEmpty && !detectedResources.contains(colName)) {
          detectedResources.add(colName);
        }
      }
      dataStartIndex = 1;
    }

    // إذا لم تكن هناك ترويسة صريحة، نحدد الموارد الافتراضية
    if (detectedResources.isEmpty) {
      detectedResources.add(SeedTitan300TableData.flameResourceName);
    }

    for (int i = dataStartIndex; i < rawLines.length; i++) {
      final line = rawLines[i];
      // تخطي أسطر فواصل الماركداون مثل |---|---|
      if (RegExp(r'^[|\s\-:]+$').hasMatch(line)) continue;

      List<String> cells;
      if (activeDelimiter == RegExp(r'\s+')) {
        cells = line
            .split(RegExp(r'\s+'))
            .map((c) => c.trim())
            .where((c) => c.isNotEmpty)
            .toList();
      } else {
        cells = line.split(activeDelimiter).map((c) => c.trim()).toList();
        // إزالة الخلايا الفارغة في البداية والنهاية الناتجة عن | في أطراف الجدول
        while (cells.isNotEmpty && cells.first.isEmpty) {
          cells.removeAt(0);
        }
        while (cells.isNotEmpty && cells.last.isEmpty) {
          cells.removeLast();
        }
      }

      if (cells.isEmpty) continue;

      // الخلية الأولى يفترض أن تمثل المستوى
      final levelCell = cells[0];
      final levelMatch = RegExp(r'(\d+)').firstMatch(levelCell);
      if (levelMatch == null) {
        warnings.add(
          'السطر ${i + 1}: تعذر استخراج رقم المستوى من "${cells[0]}".',
        );
        continue;
      }

      final lvl = int.tryParse(levelMatch.group(1)!);
      if (lvl == null || lvl <= 0) {
        warnings.add('السطر ${i + 1}: رقم المستوى غير صالح ($lvl).');
        continue;
      }

      if (!seenLevels.add(lvl)) {
        duplicateLevels.add(lvl);
      }

      final costs = <String, num>{};
      final textValues = <String, String>{};
      bool isConfirmed = true;

      // قراءة التكاليف لباقي الأعمدة
      for (int c = 1; c < cells.length; c++) {
        final resIndex = c - 1;
        // إذا كان هناك أعمدة أكثر من الموارد المحددة، نضيف اسماً افتراضياً للعمود
        if (resIndex >= detectedResources.length) {
          final newColName = 'مورد ${detectedResources.length + 1}';
          detectedResources.add(newColName);
        }

        final resName = detectedResources[resIndex];
        final cellRaw = cells[c].trim();

        if (cellRaw.isEmpty || OcrTextNormalizer.isNonNumericMarker(cellRaw)) {
          textValues[resName] = cellRaw.isEmpty ? '-' : cellRaw;
          costs[resName] = 0;
        } else {
          final parsedNum = OcrTextNormalizer.parseNumber(cellRaw);
          if (parsedNum != null) {
            costs[resName] = parsedNum;
          } else {
            textValues[resName] = cellRaw;
            costs[resName] = 0;
            isConfirmed = false;
          }
        }
      }

      // التأكد من ملء الموارد غير المذكورة بصفر
      for (final res in detectedResources) {
        costs.putIfAbsent(res, () => 0);
      }

      // رصد المحطات والمستويات المفصلية (مضاعفات 10 أو ذكر صريح)
      final isMilestone =
          (lvl % 10 == 0) || line.contains('مفصلي') || line.contains('محطة');
      if (isMilestone) {
        milestoneLevelsFound.add(lvl);
      }

      rows.add(
        EvolutionTableRow(
          level: lvl,
          costs: costs,
          textValues: textValues,
          isMilestone: isMilestone,
          isConfirmed: isConfirmed,
          notes: isMilestone ? 'مستوى مفصلي ($effectiveMilestoneName)' : null,
        ),
      );
    }

    if (rows.isEmpty) {
      return UnifiedImportResult.failure(
        errors: ['لم يتم العثور على أي صفوف مستويات صالحة في النص المجدول.'],
        format: detectedFormat,
        rawSource: rawText,
      );
    }

    // ترتيب الصفوف تصاعدياً بحسب المستوى
    rows.sort((a, b) => a.level.compareTo(b.level));

    // فحص الفجوات والمستويات المفقودة
    final missingLevels = <int>[];
    if (rows.isNotEmpty) {
      final minLvl = rows.first.level;
      final maxLvl = rows.last.level;
      final levelSet = rows.map((r) => r.level).toSet();
      for (int l = minLvl; l <= maxLvl; l++) {
        if (!levelSet.contains(l)) {
          missingLevels.add(l);
        }
      }
    }

    if (missingLevels.isNotEmpty) {
      warnings.add(
        'توجد ${missingLevels.length} مستويات مفقودة في النطاق: ${missingLevels.take(5).join(", ")}${missingLevels.length > 5 ? "..." : ""}',
      );
    }

    if (duplicateLevels.isNotEmpty) {
      warnings.add(
        'توجد مستويات مكررة في البيانات: ${duplicateLevels.toSet().take(5).join(", ")}',
      );
    }

    final finalTableName = (tableName != null && tableName.trim().isNotEmpty)
        ? tableName.trim()
        : 'جدول مستورد من نص (${rows.length} مستوى)';

    final table = EvolutionTable(
      id: 'table_${DateTime.now().millisecondsSinceEpoch}',
      categoryId: categoryId ?? SeedTitan300TableData.categoryId,
      tableName: finalTableName,
      evolutionType: 'تطوير',
      description: 'جدول تطوير تم استيراده عبر مركز الاستيراد الموحد',
      keywords: ['تطوير', 'جدول', finalTableName],
      status: EvolutionTableStatus.draft,
      levelMeaning: LevelCostMeaning.transitionToLevel,
      resources: detectedResources,
      rates: const [
        EvolutionRate(
          id: 'r_std',
          name: 'بدون تخفيض',
          rateType: EvolutionRateType.calculatedDiscount,
          discountPercentage: 0.0,
        ),
        EvolutionRate(
          id: 'r_d20',
          name: 'تخفيض 20%',
          rateType: EvolutionRateType.calculatedDiscount,
          discountPercentage: 20.0,
        ),
      ],
      rows: rows,
      originalDiscountPercentage: defaultDiscount > 0 ? defaultDiscount : null,
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
      ownerUserId: 'owner-import-system',
    );

    return UnifiedImportResult(
      isValid: true,
      table: table,
      rows: rows,
      resources: detectedResources,
      errors: errors,
      warnings: warnings,
      missingLevels: missingLevels,
      duplicateLevels: duplicateLevels.toSet().toList(),
      milestoneLevels: milestoneLevelsFound,
      detectedFormat: detectedFormat,
      rawSource: rawText,
    );
  }

  /// 2. استيراد البيانات من JSON (عام أو مخصص للمارد)
  static UnifiedImportResult importFromJson(
    String jsonString, {
    String? tableName,
    String? milestoneResourceName,
    String? categoryId,
  }) {
    final trimmed = jsonString.trim();
    if (trimmed.isEmpty) {
      return UnifiedImportResult.failure(
        errors: ['نص JSON فارغ.'],
        format: ImportedDataFormat.jsonGeneral,
      );
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (e) {
      return UnifiedImportResult.failure(
        errors: ['صيغة JSON غير صالحة: $e'],
        format: ImportedDataFormat.jsonGeneral,
        rawSource: jsonString,
      );
    }

    // أ) التحقق مما إذا كان نمط المارد الجديد 1-300 (gold_cost)
    final isTitanFormat =
        trimmed.contains('"gold_cost"') || trimmed.contains("'gold_cost'");
    if (isTitanFormat) {
      final titanRes = Titan300JsonImporter.importFromJson(
        trimmed,
        tableName: tableName ?? Titan300JsonImporter.defaultTableName,
        milestoneResourceName:
            milestoneResourceName ??
            Titan300JsonImporter.defaultMilestoneResourceName,
      );

      return UnifiedImportResult(
        isValid: titanRes.isValid,
        table: titanRes.table,
        rows: titanRes.rows,
        resources: titanRes.resources,
        errors: titanRes.errors,
        warnings: titanRes.warnings,
        missingLevels: titanRes.missingLevels,
        duplicateLevels: titanRes.duplicateLevels,
        milestoneLevels: titanRes.milestoneLevelsFound,
        detectedFormat: ImportedDataFormat.jsonTitan300,
        rawSource: jsonString,
      );
    }

    // ب) تحليل JSON عام (مصفوفة كائنات أو كائن يحوي مصفوفة)
    List<dynamic> recordsList = [];
    if (decoded is List) {
      recordsList = decoded;
    } else if (decoded is Map<String, dynamic>) {
      if (decoded['rows'] is List) {
        recordsList = decoded['rows'] as List;
      } else if (decoded['data'] is List) {
        recordsList = decoded['data'] as List;
      } else if (decoded['levels'] is List) {
        recordsList = decoded['levels'] as List;
      } else {
        return UnifiedImportResult.failure(
          errors: [
            'كائن JSON لا يحتوي على مصفوفة مستويات صالحة (rows أو data أو levels).',
          ],
          format: ImportedDataFormat.jsonGeneral,
          rawSource: jsonString,
        );
      }
    } else {
      return UnifiedImportResult.failure(
        errors: [
          'نوع بيانات JSON غير مدعوم؛ يجب أن يكون مصفوفة كائنات مستويات.',
        ],
        format: ImportedDataFormat.jsonGeneral,
        rawSource: jsonString,
      );
    }

    final discoveredResources = <String>{};
    final rows = <EvolutionTableRow>[];
    final warnings = <String>[];
    final seenLevels = <int>{};
    final duplicateLevels = <int>[];
    final milestoneLevels = <int>[];

    // استكشاف أسماء الموارد من الكائنات
    for (final item in recordsList) {
      if (item is Map) {
        for (final k in item.keys) {
          final keyStr = k.toString().trim();
          final lower = keyStr.toLowerCase();
          if (lower != 'level' &&
              lower != 'lvl' &&
              lower != 'المستوى' &&
              lower != 'is_milestone' &&
              lower != 'notes' &&
              lower != 'is_confirmed') {
            discoveredResources.add(keyStr);
          }
        }
      }
    }

    if (discoveredResources.isEmpty) {
      discoveredResources.add(SeedTitan300TableData.flameResourceName);
    }

    final resourcesList = discoveredResources.toList();

    for (int i = 0; i < recordsList.length; i++) {
      final item = recordsList[i];
      if (item is! Map) continue;

      final dynamic rawLvl =
          item['level'] ?? item['lvl'] ?? item['المستوى'] ?? (i + 1);
      final int? lvl = (rawLvl is num)
          ? rawLvl.toInt()
          : int.tryParse(rawLvl.toString());

      if (lvl == null || lvl <= 0) {
        warnings.add('السجل رقم ${i + 1}: رقم مستوى غير صالح ($rawLvl).');
        continue;
      }

      if (!seenLevels.add(lvl)) {
        duplicateLevels.add(lvl);
      }

      final costs = <String, num>{};
      final textValues = <String, String>{};

      for (final res in resourcesList) {
        final val = item[res];
        if (val == null) {
          costs[res] = 0;
        } else if (val is num) {
          costs[res] = val;
        } else {
          final parsed = OcrTextNormalizer.parseNumber(val.toString());
          if (parsed != null) {
            costs[res] = parsed;
          } else {
            textValues[res] = val.toString();
            costs[res] = 0;
          }
        }
      }

      final bool isMilestone =
          (item['is_milestone'] == true) || (lvl % 10 == 0);
      if (isMilestone) {
        milestoneLevels.add(lvl);
      }

      final notes = item['notes']?.toString();

      rows.add(
        EvolutionTableRow(
          level: lvl,
          costs: costs,
          textValues: textValues,
          isMilestone: isMilestone,
          isConfirmed: item['is_confirmed'] != false,
          notes: notes,
        ),
      );
    }

    if (rows.isEmpty) {
      return UnifiedImportResult.failure(
        errors: ['لم يتم استخراج أي صفوف مستويات صالحة من ملف JSON.'],
        format: ImportedDataFormat.jsonGeneral,
        rawSource: jsonString,
      );
    }

    rows.sort((a, b) => a.level.compareTo(b.level));

    final missingLevels = <int>[];
    if (rows.isNotEmpty) {
      final minLvl = rows.first.level;
      final maxLvl = rows.last.level;
      final levelSet = rows.map((r) => r.level).toSet();
      for (int l = minLvl; l <= maxLvl; l++) {
        if (!levelSet.contains(l)) {
          missingLevels.add(l);
        }
      }
    }

    final effectiveName = (tableName != null && tableName.trim().isNotEmpty)
        ? tableName.trim()
        : 'جدول مستورد من JSON (${rows.length} مستوى)';

    final table = EvolutionTable(
      id: 'table_${DateTime.now().millisecondsSinceEpoch}',
      categoryId: categoryId ?? SeedTitan300TableData.categoryId,
      tableName: effectiveName,
      evolutionType: 'تطوير',
      description: 'جدول تطوير تم استيراده من ملف JSON عام',
      keywords: ['تطوير', effectiveName],
      status: EvolutionTableStatus.draft,
      levelMeaning: LevelCostMeaning.transitionToLevel,
      resources: resourcesList,
      rates: const [
        EvolutionRate(
          id: 'r_std',
          name: 'بدون تخفيض',
          rateType: EvolutionRateType.calculatedDiscount,
          discountPercentage: 0.0,
        ),
      ],
      rows: rows,
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
      ownerUserId: 'owner-import-system',
    );

    return UnifiedImportResult(
      isValid: true,
      table: table,
      rows: rows,
      resources: resourcesList,
      errors: const [],
      warnings: warnings,
      missingLevels: missingLevels,
      duplicateLevels: duplicateLevels.toSet().toList(),
      milestoneLevels: milestoneLevels,
      detectedFormat: ImportedDataFormat.jsonGeneral,
      rawSource: jsonString,
    );
  }

  /// 3. استيراد نص أسئلة وأجوبة (FAQ)
  static UnifiedImportResult importFaqText(String rawText, {String? title}) {
    final trimmed = rawText.trim();
    final entries = <KnowledgeQAItem>[];

    final qaRegex = RegExp(
      r'(?:^|\n)\s*(?:س|سؤال|Q|Question)\s*[:\-\.]?\s*(.+?)\s*\n\s*(?:ج|جواب|A|Answer)\s*[:\-\.]?\s*(.+?)(?=(?:\n\s*(?:س|سؤال|Q|Question)\s*[:\-\.]?)|$)',
      dotAll: true,
      caseSensitive: false,
    );

    final matches = qaRegex.allMatches(trimmed);
    int idx = 1;
    for (final m in matches) {
      final q = m.group(1)?.trim();
      final a = m.group(2)?.trim();
      if (q != null && q.isNotEmpty && a != null && a.isNotEmpty) {
        entries.add(
          KnowledgeQAItem(
            id: 'faq_$idx',
            question: q,
            answer: a,
            category: 'دليل',
          ),
        );
        idx++;
      }
    }

    if (entries.isEmpty) {
      return importPlainText(rawText, title: title);
    }

    return UnifiedImportResult(
      isValid: true,
      detectedFormat: ImportedDataFormat.faqText,
      qaItems: entries,
      rawSource: rawText,
    );
  }

  /// 4. استيراد نص عام
  static UnifiedImportResult importPlainText(String rawText, {String? title}) {
    final trimmed = rawText.trim();
    return UnifiedImportResult(
      isValid: trimmed.isNotEmpty,
      detectedFormat: ImportedDataFormat.plainText,
      textContent: trimmed,
      rawSource: rawText,
      errors: trimmed.isEmpty ? ['النص فارغ'] : const [],
    );
  }
}
