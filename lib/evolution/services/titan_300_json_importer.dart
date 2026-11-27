import 'dart:convert';

import '../models/evolution_table_models.dart';

/// نتيجة فحص واستيراد بيانات جدول المارد الجديد 1-300
class Titan300ImportResult {
  final bool isValid;
  final EvolutionTable? table;
  final List<String> errors;
  final List<String> warnings;
  final List<int> missingLevels;
  final List<int> duplicateLevels;
  final List<int> unconfirmedLevels;
  final List<int> milestoneLevelsFound;
  final num totalFlameCost;
  final num totalMilestoneCost;

  const Titan300ImportResult({
    required this.isValid,
    this.table,
    this.errors = const [],
    this.warnings = const [],
    this.missingLevels = const [],
    this.duplicateLevels = const [],
    this.unconfirmedLevels = const [],
    this.milestoneLevelsFound = const [],
    this.totalFlameCost = 0,
    this.totalMilestoneCost = 0,
  });

  bool get hasWarnings => warnings.isNotEmpty;
  bool get hasErrors => errors.isNotEmpty;
  bool get isSuccess => isValid && table != null;
  List<EvolutionTableRow> get rows => table?.rows ?? const [];
  List<String> get resources => table?.resources ?? const [];
  int get totalRowsCount => rows.length;
  int get unconfirmedCount => unconfirmedLevels.length;
  int get milestoneCount => milestoneLevelsFound.length;
  String get suggestedTableName =>
      table?.tableName ?? Titan300JsonImporter.defaultTableName;
  String get errorMessageArabic => errors.isNotEmpty
      ? errors.join('\n')
      : (warnings.isNotEmpty ? warnings.join('\n') : '');
}

/// خدمة استيراد والتحقق من صحة بيانات جدول المارد الجديد بالتخفيض 1-300
/// تدعم:
/// 1. قراءة JSON واستخراج المورد الأول «لهب» من الحقل التقني `gold_cost` أو «لهب».
/// 2. قراءة سجلات المستويات المفصلية (10، 20، 30 ... 300) ووضعها في مورد مفصل مستقل دون جمعها مع «لهب».
/// 3. فحص اكتمال النطاق (1 إلى 300)، واكتشاف المستويات المفقودة والمكررة.
/// 4. عدم الاكتفاء بـ `validation_status: verified` والسماح بمراجعة الأرقام غير المؤكدة.
/// 5. إمكانية تحديد اسم المورد المفصلي ديناميكياً بواسطة الأونر.
class Titan300JsonImporter {
  static const String defaultTableName =
      'المارد الجديد بالتخفيض من ليفيل 1 إلى ليفيل 300';
  static const String defaultCategoryId = 'cat_ayoosh';
  static const String defaultCategoryName = 'عيوش';
  static const String flameResourceName = 'لهب';
  static const String defaultMilestoneResourceName = 'مورد مفصلي';

  static const List<String> defaultKeywords = [
    'المارد',
    'المارد الجديد',
    'المارد بالتخفيض',
    'المارد الجديد بالتخفيض',
    'المارد الجديد بالتخفيض من ليفيل 1 إلى ليفيل 300',
    'المارد الجديد بالتخفيض من ليفل 1 إلى ليفل 300',
    'عيوش',
    'لهب',
    'ليفل',
    'ليفيل',
    'مورد المستويات المفصلية',
  ];

  /// استيراد وتحليل نص أو كائن JSON
  static Titan300ImportResult importFromJson(
    dynamic jsonData, {
    String? tableName,
    String? categoryId,
    String? milestoneResourceName,
    String ownerUserId = 'owner-admin',
    EvolutionTableStatus initialStatus = EvolutionTableStatus.draft,
  }) {
    final errors = <String>[];
    final warnings = <String>[];
    final missingLevels = <int>[];
    final duplicateLevels = <int>[];
    final unconfirmedLevels = <int>[];
    final milestoneLevelsFound = <int>[];

    final effectiveMilestoneName =
        (milestoneResourceName != null &&
            milestoneResourceName.trim().isNotEmpty)
        ? milestoneResourceName.trim()
        : defaultMilestoneResourceName;

    // 1. فك بنية الـ JSON
    dynamic rawList;
    if (jsonData is String) {
      final trimmed = jsonData.trim();
      if (trimmed.isEmpty) {
        return const Titan300ImportResult(
          isValid: false,
          errors: ['نص JSON فارغ.'],
        );
      }
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List) {
          rawList = decoded;
        } else if (decoded is Map<String, dynamic>) {
          rawList =
              decoded['levels'] ??
              decoded['records'] ??
              decoded['stages'] ??
              decoded['data'] ??
              [decoded];
        } else {
          return const Titan300ImportResult(
            isValid: false,
            errors: [
              'بنية JSON غير مدعومة. يجب أن تكون قائمة أو كائن يحتوي على سجلات.',
            ],
          );
        }
      } catch (e) {
        return Titan300ImportResult(
          isValid: false,
          errors: ['خطأ في صيغة أو صياغة JSON: $e'],
        );
      }
    } else if (jsonData is List) {
      rawList = jsonData;
    } else if (jsonData is Map<String, dynamic>) {
      rawList =
          jsonData['levels'] ??
          jsonData['records'] ??
          jsonData['stages'] ??
          jsonData['data'] ??
          [jsonData];
    } else {
      return const Titan300ImportResult(
        isValid: false,
        errors: ['نوع البيانات المدخلة غير مدعوم.'],
      );
    }

    if (rawList is! List || rawList.isEmpty) {
      return const Titan300ImportResult(
        isValid: false,
        errors: ['لا توجد سجلات مستويات داخل ملف JSON.'],
      );
    }

    // 2. معالجة وتصنيف السجلات
    // Map of level -> flameCost
    final flameCostByLevel = <int, num>{};
    // Map of level -> milestoneCost
    final milestoneCostByLevel = <int, num>{};
    // Map of level -> confirmation status
    final confirmationByLevel = <int, bool>{};
    // Track seen regular levels for duplicate detection
    final seenRegularLevels = <int>{};

    for (int idx = 0; idx < rawList.length; idx++) {
      final rawItem = rawList[idx];
      if (rawItem is! Map) {
        warnings.add('تم تجاهل السجل رقم ${idx + 1} لأنه ليس كائناً صالحاً.');
        continue;
      }

      final item = Map<String, dynamic>.from(rawItem);

      // استخراج رقم المستوى
      final rawLvl = item['stage_level'] ?? item['level'] ?? item['lvl'];
      final lvl = (rawLvl is num)
          ? rawLvl.toInt()
          : int.tryParse(rawLvl?.toString() ?? '');

      if (lvl == null) {
        warnings.add('تم تجاهل السجل رقم ${idx + 1} لعدم وجود رقم مستوى صالح.');
        continue;
      }

      if (lvl < 1 || lvl > 300) {
        warnings.add('السجل بالمستوى $lvl خارج النطاق المطلوب (1 إلى 300).');
      }

      // تحديد هل هذا سجل مفصلي إضافي
      final isMilestoneExplicit =
          item['is_milestone'] == true ||
          item['type'] == 'milestone' ||
          item['record_type'] == 'milestone' ||
          item.containsKey('milestone_cost') ||
          item.containsKey('milestone_value');

      // استخراج تكلفة المورد الأساسي (لهب)
      final rawFlame =
          item['gold_cost'] ??
          item['flame_cost'] ??
          item['لهب'] ??
          item['اللهب'] ??
          item['cost'];
      final flameCost = (rawFlame is num)
          ? rawFlame
          : num.tryParse(rawFlame?.toString() ?? '');

      // استخراج تكلفة المورد المفصلي إن وجدت كحقل مخصص
      final rawMilestone =
          item['milestone_cost'] ??
          item['milestone_value'] ??
          item['مورد_مفصلي'] ??
          item['مورد مفصلي'];
      final explicitMilestoneCost = (rawMilestone is num)
          ? rawMilestone
          : num.tryParse(rawMilestone?.toString() ?? '');

      // التحقق من حالة التأكيد (عدم الاكتفاء بـ validation_status: verified كدليل مطلق)
      final valStatus = item['validation_status']?.toString().toLowerCase();
      final isExplicitlyConfirmed =
          item['is_confirmed'] == true ||
          item['confirmed'] == true ||
          item['is_verified'] == true;
      // إذا كانت الحالة غير مؤكدة صراحة
      final isConfirmed = isExplicitlyConfirmed && valStatus != 'unverified';

      if (!isConfirmed) {
        unconfirmedLevels.add(lvl);
      }

      // إذا كان السجل يحتوي على حقل مفصلي مخصص صراحة
      if (explicitMilestoneCost != null && explicitMilestoneCost > 0) {
        milestoneCostByLevel[lvl] = explicitMilestoneCost;
        if (!milestoneLevelsFound.contains(lvl)) {
          milestoneLevelsFound.add(lvl);
        }
      }

      if (isMilestoneExplicit && explicitMilestoneCost == null) {
        // هذا السجل نفسه يمثل المورد المفصلي عند هذا المستوى
        if (flameCost != null) {
          milestoneCostByLevel[lvl] = flameCost;
          if (!milestoneLevelsFound.contains(lvl)) {
            milestoneLevelsFound.add(lvl);
          }
        }
        continue;
      }

      // هل المستوى مكرر في السجلات العادية؟
      if (seenRegularLevels.contains(lvl)) {
        // فحص إذا كان التكرار عند المستويات المفصلية (10، 20، 30 ... 300)
        // ففي بيانات اللعبة الأصلية، السجل الثاني عند هذه المستويات يمثل المورد المفصلي
        if (lvl % 10 == 0 && !milestoneCostByLevel.containsKey(lvl)) {
          if (flameCost != null) {
            milestoneCostByLevel[lvl] = flameCost;
            if (!milestoneLevelsFound.contains(lvl)) {
              milestoneLevelsFound.add(lvl);
            }
          }
        } else {
          duplicateLevels.add(lvl);
          warnings.add('تكرار في سجل المستوى $lvl تم رصده في البيانات.');
        }
      } else {
        seenRegularLevels.add(lvl);
        if (flameCost != null) {
          flameCostByLevel[lvl] = flameCost;
        } else {
          warnings.add('المستوى $lvl لا يحتوي على قيمة صالحة لتكلفة لهب.');
        }
        confirmationByLevel[lvl] = isConfirmed;
      }
    }

    // 3. التحقق من اكتمال المستويات من 1 إلى 300
    for (int lvl = 1; lvl <= 300; lvl++) {
      if (!flameCostByLevel.containsKey(lvl)) {
        missingLevels.add(lvl);
      }
    }

    if (missingLevels.isNotEmpty) {
      errors.add(
        'بيانات JSON غير مكتملة وبها نقص، يوجد ${missingLevels.length} مستوى مفقود بين 1 و 300 (أولها: ${missingLevels.take(5).join(", ")}).',
      );
    }

    // التحقق من قاعدة المستوى 1 = 0
    if (flameCostByLevel.containsKey(1) && flameCostByLevel[1] != 0) {
      warnings.add(
        'تكلفة المستوى 1 في البيانات هي ${flameCostByLevel[1]} بينما المفترض أن تكون صفر للمستوى الأساسي.',
      );
    }

    // 4. بناء صفوف الجدول النهائي
    final rows = <EvolutionTableRow>[];
    num sumFlame = 0;
    num sumMilestone = 0;

    for (int lvl = 1; lvl <= 300; lvl++) {
      final fCost = flameCostByLevel[lvl] ?? 0;
      final mCost = milestoneCostByLevel[lvl];
      final isConfirmed = confirmationByLevel[lvl] ?? false;

      final costsMap = <String, num>{flameResourceName: fCost};

      if (mCost != null && mCost > 0) {
        costsMap[effectiveMilestoneName] = mCost;
        sumMilestone += mCost;
      }

      final textMap = <String, String>{};
      if (lvl == 1 && fCost == 0) {
        textMap[flameResourceName] = '-';
      }

      sumFlame += fCost;

      rows.add(
        EvolutionTableRow(
          level: lvl,
          costs: costsMap,
          textValues: textMap,
          isMilestone: (mCost != null && mCost > 0) || (lvl % 10 == 0),
          isConfirmed: isConfirmed,
          notes: lvl % 10 == 0 ? 'مستوى مفصلي $lvl' : null,
        ),
      );
    }

    final resourcesList = <String>[flameResourceName];
    if (milestoneCostByLevel.isNotEmpty) {
      resourcesList.add(effectiveMilestoneName);
    }

    final finalTable = EvolutionTable(
      id: 'table_titan_discount_1_300',
      categoryId: categoryId ?? defaultCategoryId,
      tableName: tableName ?? defaultTableName,
      evolutionType: 'تطوير المارد بالتخفيض',
      publisherName: 'الناشر الرسمي',
      description: 'جدول المارد الجديد بالتخفيض من ليفيل 1 إلى ليفيل 300 شامل تكاليف اللهب ومورد المستويات المفصلية كل 10 مستويات.',
      keywords: defaultKeywords,
      status: initialStatus,
      levelMeaning: LevelCostMeaning.transitionToLevel,
      resources: resourcesList,
      rates: const [
        EvolutionRate(
          id: 'rate_standard_table',
          name: 'بيانات الجدول المخفضة الأصلية',
          rateType: EvolutionRateType.actualTable,
          discountPercentage: 0.0,
          roundingRule: RoundingRule.round,
          isActive: true,
        ),
      ],
      rows: rows,
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
      ownerUserId: ownerUserId,
    );

    return Titan300ImportResult(
      isValid: errors.isEmpty,
      table: finalTable,
      errors: errors,
      warnings: warnings,
      missingLevels: missingLevels,
      duplicateLevels: duplicateLevels,
      unconfirmedLevels: unconfirmedLevels.toSet().toList()..sort(),
      milestoneLevelsFound: milestoneLevelsFound..sort(),
      totalFlameCost: sumFlame,
      totalMilestoneCost: sumMilestone,
    );
  }
}
