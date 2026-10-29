import '../models/evolution_table_models.dart';
import 'seed_titan_table_data.dart';

/// بيانات البداية والاعتماد لجدول «المارد الجديد بالتخفيض من ليفيل 1 إلى ليفيل 300»
/// بقسم «عيوش»
class SeedTitan300TableData {
  static const String categoryId = 'cat_ayoosh';
  static const String categoryName = 'عيوش';
  static const String tableId = 'table_titan_discount_1_300';
  static const String tableName =
      'المارد الجديد بالتخفيض من ليفيل 1 إلى ليفيل 300';
  static const String flameResourceName = 'لهب';
  static const String defaultMilestoneResourceName = 'مورد مفصلي';

  static String get defaultTableName => tableName;
  static String get defaultTableId => tableId;
  static String get categoryAyooshId => categoryId;
  static List<String> get defaultKeywords => tableKeywords;

  static const List<String> tableKeywords = [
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
    'مورد مفصلي',
    'مورد المستويات المفصلية',
  ];

  /// قسم «عيوش»
  static EvolutionCategory get ayooshCategory => EvolutionCategory(
        id: categoryId,
        name: categoryName,
        description:
            'قسم عيوش المعتمد لجداول ترقيات وتكاليف المارد التكتيكي الجديد بالتخفيض من ليفيل 1 إلى 300',
        publisherName: 'الناشر الرسمي',
        keywords: tableKeywords,
        isActive: true,
        createdAt: DateTime.utc(2026, 10, 28),
        updatedAt: DateTime.utc(2026, 10, 28),
      );

  /// خريطة تكاليف المستويات المفصلية المعتمدة في اللعبة (المورد الثاني المستقل)
  static const Map<int, num> verifiedMilestoneCosts = {
    10: 180,
    20: 270,
    30: 360,
    40: 425,
    50: 680,
    60: 510,
    70: 630,
    80: 810,
    90: 1080,
    100: 1700,
    110: 1700,
    120: 1700,
    130: 2550,
    140: 3400,
    150: 3400,
    160: 4250,
    170: 4250,
    180: 4930,
    190: 5440,
    200: 6800,
    210: 5950,
    220: 5950,
    230: 6290,
    240: 6545,
    250: 10200,
    260: 6800,
    270: 6800,
    280: 6800,
    290: 7905,
    300: 12240,
  };

  /// استخراج تكلفة «لهب» لكل مستوى من 1 إلى 300 من المصدر المعتمد
  static Map<int, num> getVerifiedFlameCosts() {
    // نعتمد بيانات جدول 350 الموجود مسبقاً لاستخراج تكاليف 1 إلى 300 غير المفصلية
    final oldTable = SeedTitanTableData.createTitanDiscount350Table();
    final map = <int, num>{};

    for (final r in oldTable.rows) {
      if (r.level >= 1 && r.level <= 300 && !r.isMilestone) {
        // إذا كان هناك أكثر من سجل للمستوى نأخذ التكلفة العادية
        final cost = r.costs['اللهب'] ?? r.costs['لهب'] ?? 0;
        map[r.level] = cost;
      }
    }

    // التأكد من الحالات المحددة
    map[1] = 0;
    map[2] = 90;
    map[3] = 99;

    return map;
  }

  /// إنشاء جدول «المارد الجديد بالتخفيض من ليفيل 1 إلى ليفيل 300»
  static EvolutionTable createTitanDiscount1To300Table({
    String id = tableId,
    String ownerUserId = 'owner-admin',
    String milestoneResourceName = defaultMilestoneResourceName,
    EvolutionTableStatus status = EvolutionTableStatus.draft,
  }) {
    final flameCosts = getVerifiedFlameCosts();
    final rows = <EvolutionTableRow>[];

    for (int lvl = 1; lvl <= 300; lvl++) {
      final fCost = flameCosts[lvl] ?? 0;
      final mCost = verifiedMilestoneCosts[lvl];

      final costsMap = <String, num>{
        flameResourceName: fCost,
      };

      if (mCost != null && mCost > 0) {
        costsMap[milestoneResourceName] = mCost;
      }

      final textMap = <String, String>{};
      if (lvl == 1 && fCost == 0) {
        textMap[flameResourceName] = '-';
      }

      rows.add(
        EvolutionTableRow(
          level: lvl,
          costs: costsMap,
          textValues: textMap,
          isMilestone: (mCost != null && mCost > 0) || (lvl % 10 == 0),
          isConfirmed: true,
          notes: lvl == 1
              ? 'المستوى الأساسي'
              : (lvl % 10 == 0 ? 'مستوى مفصلي $lvl' : null),
        ),
      );
    }

    return EvolutionTable(
      id: id,
      categoryId: categoryAyooshId,
      tableName: tableName,
      evolutionType: 'تطوير المارد بالتخفيض',
      publisherName: 'الناشر الرسمي',
      description:
          'جدول المارد الجديد بالتخفيض من ليفيل 1 إلى ليفيل 300 المعتمد بقسم عيوش مع فصل تكلفة لهب عن المورد المفصلي.',
      keywords: tableKeywords,
      status: status,
      levelMeaning: LevelCostMeaning.transitionToLevel,
      resources: [flameResourceName, milestoneResourceName],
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
      createdAt: DateTime.utc(2026, 10, 28),
      updatedAt: DateTime.utc(2026, 10, 28),
      ownerUserId: ownerUserId,
    );
  }

  /// إنشاء تمثيل JSON قياسي للمستويات من 1 إلى 300 للاستيراد والتصدير
  static List<Map<String, dynamic>> exportToJsonRecords({
    String milestoneResourceName = defaultMilestoneResourceName,
  }) {
    final flameCosts = getVerifiedFlameCosts();
    final records = <Map<String, dynamic>>[];

    for (int lvl = 1; lvl <= 300; lvl++) {
      final fCost = flameCosts[lvl] ?? 0;
      final mCost = verifiedMilestoneCosts[lvl];

      // سجل مستوى لهب الأساسي
      final record = <String, dynamic>{
        'stage_level': lvl,
        'gold_cost': fCost, // الحقل التقني في JSON
        'validation_status': 'verified',
        'is_confirmed': true,
      };

      if (mCost != null && mCost > 0) {
        record['milestone_cost'] = mCost;
      }

      records.add(record);

      // في حال تمثيل السجلات المفصلية كسجلات إضافية مستقلة عند كل 10 مستويات
      if (mCost != null && mCost > 0) {
        records.add({
          'stage_level': lvl,
          'gold_cost': mCost,
          'is_milestone': true,
          'record_type': 'milestone',
          'validation_status': 'verified',
          'is_confirmed': true,
          'note': 'المورد المفصلي للمستوى $lvl',
        });
      }
    }

    return records;
  }
}
