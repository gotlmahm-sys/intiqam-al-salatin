import 'dart:convert';

import '../../profile/models/player_profile.dart';

/// فلاتر الوقت الأربعة المعتمدة لسجلات جيش اللاعبين
enum ArmyTimeFilterType {
  latest, // أحدث لقطة/سجل لكل قلعة
  last5, // آخر 5 سجلات زمنية مسجلة
  afterDt, // السجلات المسجلة بعد تاريخ/وقت محدد
  range, // السجلات المحصورة بين تاريخين محددين بدقة
}

/// سجل لقطة جيش القلعة للمنسق مع الحفاظ الصارم على التاريخ وتوثيق التصحيحات
class CoordinatorArmyRecord {
  final String id; // معرف فريد للسجل UUID
  final String playerUid; // UID اللاعب الثابت
  final String castleName; // اسم القلعة
  final int kingdomNumber; // رقم المملكة
  final String allianceTag; // التحالف
  final double combatPower; // القوة القتالية
  final CastleTroopInventory troops; // تفصيل وحدات الجيش
  final DateTime recordedAt; // توقيت التسجيل
  final int revisionVersion; // رقم المراجعة (1 للسجل الأصلي، 2+ للتصحيحات)
  final String? parentRecordId; // معرف السجل الأصلي في حال كان تصحيحاً
  final String? correctedBy; // معرف أو دور من قام بالتصحيح (المنسق)
  final String? correctionReason; // سبب التصحيح إن وجد

  const CoordinatorArmyRecord({
    required this.id,
    required this.playerUid,
    required this.castleName,
    this.kingdomNumber = 1205,
    this.allianceTag = 'VIP',
    this.combatPower = 0.0,
    required this.troops,
    required this.recordedAt,
    this.revisionVersion = 1,
    this.parentRecordId,
    this.correctedBy,
    this.correctionReason,
  });

  bool get isCorrection => revisionVersion > 1 || parentRecordId != null;

  CoordinatorArmyRecord copyWith({
    String? id,
    String? playerUid,
    String? castleName,
    int? kingdomNumber,
    String? allianceTag,
    double? combatPower,
    CastleTroopInventory? troops,
    DateTime? recordedAt,
    int? revisionVersion,
    String? parentRecordId,
    String? correctedBy,
    String? correctionReason,
  }) {
    return CoordinatorArmyRecord(
      id: id ?? this.id,
      playerUid: playerUid ?? this.playerUid,
      castleName: castleName ?? this.castleName,
      kingdomNumber: kingdomNumber ?? this.kingdomNumber,
      allianceTag: allianceTag ?? this.allianceTag,
      combatPower: combatPower ?? this.combatPower,
      troops: troops ?? this.troops,
      recordedAt: recordedAt ?? this.recordedAt,
      revisionVersion: revisionVersion ?? this.revisionVersion,
      parentRecordId: parentRecordId ?? this.parentRecordId,
      correctedBy: correctedBy ?? this.correctedBy,
      correctionReason: correctionReason ?? this.correctionReason,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'player_uid': playerUid,
    'castle_name': castleName,
    'kingdom_number': kingdomNumber,
    'alliance_tag': allianceTag,
    'combat_power': combatPower,
    'troops': troops.toMap(),
    'recorded_at': recordedAt.toIso8601String(),
    'revision_version': revisionVersion,
    'parent_record_id': parentRecordId,
    'corrected_by': correctedBy,
    'correction_reason': correctionReason,
  };

  factory CoordinatorArmyRecord.fromMap(Map<String, dynamic> map) {
    return CoordinatorArmyRecord(
      id: map['id']?.toString() ?? '',
      playerUid: map['player_uid']?.toString() ?? '',
      castleName: map['castle_name']?.toString() ?? 'قلعة غير معروفة',
      kingdomNumber: (map['kingdom_number'] as num?)?.toInt() ?? 1205,
      allianceTag: map['alliance_tag']?.toString() ?? '',
      combatPower: (map['combat_power'] as num?)?.toDouble() ?? 0.0,
      troops: CastleTroopInventory.fromMap(
        map['troops'] as Map<String, dynamic>?,
      ),
      recordedAt: map['recorded_at'] != null
          ? DateTime.tryParse(map['recorded_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      revisionVersion: (map['revision_version'] as num?)?.toInt() ?? 1,
      parentRecordId: map['parent_record_id']?.toString(),
      correctedBy: map['corrected_by']?.toString(),
      correctionReason: map['correction_reason']?.toString(),
    );
  }

  String toJson() => jsonEncode(toMap());
  factory CoordinatorArmyRecord.fromJson(String source) =>
      CoordinatorArmyRecord.fromMap(jsonDecode(source) as Map<String, dynamic>);
}

/// تفضيلات الأعمدة المرئية في جدول متابعة المنسق
class CoordinatorColumnPreferences {
  final bool showInfantry;
  final bool showArchers;
  final bool showCavalry;
  final bool showChariots;
  final bool showGold; // مذهب
  final bool showArmored; // مدرع
  final bool showSuper12; // خارق 12
  final bool showSuper11; // خارق 11
  final bool showTier10; // مستوى 10
  final bool showCombatPower;
  final bool showGrandTotal;

  const CoordinatorColumnPreferences({
    this.showInfantry = true,
    this.showArchers = true,
    this.showCavalry = true,
    this.showChariots = true,
    this.showGold = true,
    this.showArmored = true,
    this.showSuper12 = true,
    this.showSuper11 = true,
    this.showTier10 = true,
    this.showCombatPower = true,
    this.showGrandTotal = true,
  });

  CoordinatorColumnPreferences copyWith({
    bool? showInfantry,
    bool? showArchers,
    bool? showCavalry,
    bool? showChariots,
    bool? showGold,
    bool? showArmored,
    bool? showSuper12,
    bool? showSuper11,
    bool? showTier10,
    bool? showCombatPower,
    bool? showGrandTotal,
  }) {
    return CoordinatorColumnPreferences(
      showInfantry: showInfantry ?? this.showInfantry,
      showArchers: showArchers ?? this.showArchers,
      showCavalry: showCavalry ?? this.showCavalry,
      showChariots: showChariots ?? this.showChariots,
      showGold: showGold ?? this.showGold,
      showArmored: showArmored ?? this.showArmored,
      showSuper12: showSuper12 ?? this.showSuper12,
      showSuper11: showSuper11 ?? this.showSuper11,
      showTier10: showTier10 ?? this.showTier10,
      showCombatPower: showCombatPower ?? this.showCombatPower,
      showGrandTotal: showGrandTotal ?? this.showGrandTotal,
    );
  }

  Map<String, dynamic> toMap() => {
    'show_infantry': showInfantry,
    'show_archers': showArchers,
    'show_cavalry': showCavalry,
    'show_chariots': showChariots,
    'show_gold': showGold,
    'show_armored': showArmored,
    'show_super12': showSuper12,
    'show_super11': showSuper11,
    'show_tier10': showTier10,
    'show_combat_power': showCombatPower,
    'show_grand_total': showGrandTotal,
  };

  factory CoordinatorColumnPreferences.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const CoordinatorColumnPreferences();
    return CoordinatorColumnPreferences(
      showInfantry: map['show_infantry'] as bool? ?? true,
      showArchers: map['show_archers'] as bool? ?? true,
      showCavalry: map['show_cavalry'] as bool? ?? true,
      showChariots: map['show_chariots'] as bool? ?? true,
      showGold: map['show_gold'] as bool? ?? true,
      showArmored: map['show_armored'] as bool? ?? true,
      showSuper12: map['show_super12'] as bool? ?? true,
      showSuper11: map['show_super11'] as bool? ?? true,
      showTier10: map['show_tier10'] as bool? ?? true,
      showCombatPower: map['show_combat_power'] as bool? ?? true,
      showGrandTotal: map['show_grand_total'] as bool? ?? true,
    );
  }
}

/// إحصائيات جيش المملكة المجمعة
class KingdomArmySummary {
  final int totalTroops; // إجمالي الجنود في كافة القلاع
  final int totalInfantry;
  final int totalArchers;
  final int totalCavalry;
  final int totalChariots;
  final double totalCombatPower;
  final int castleCount; // عدد القلاع المحسوبة
  final int verifiedCount; // عدد القلاع المدققة

  const KingdomArmySummary({
    this.totalTroops = 0,
    this.totalInfantry = 0,
    this.totalArchers = 0,
    this.totalCavalry = 0,
    this.totalChariots = 0,
    this.totalCombatPower = 0.0,
    this.castleCount = 0,
    this.verifiedCount = 0,
  });
}
