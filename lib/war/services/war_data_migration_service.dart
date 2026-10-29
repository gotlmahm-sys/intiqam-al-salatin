import 'dart:convert';
import 'package:intiqam_flutter/war/models/war_models.dart';

/// خدمة ترحيل وتوافق البيانات المحلية القديمة والجديدة لمعارك «انتقام السلاطين»
/// تضمن قراءة البيانات التاريخية دون فقدان أو تعديل غير مقصود
/// وتدعم الترقية التدريجية لسياق الممالك والتواريخ (Backward-Compatible Migration)
/// وتحقق شرط التكرار الآمن دون تغيير القيم (Idempotency)
class WarDataMigrationService {
  /// التحقق مما إذا كانت الخريطة تنتمي للنسخة القديمة (Legacy)
  static bool isLegacyWarMap(Map<String, dynamic> map) {
    return !map.containsKey('updated_at') ||
        !map.containsKey('created_at') ||
        !map.containsKey('version') ||
        !map.containsKey('kingdom_number');
  }

  /// التحقق مما إذا كان إدخال الفترة ينتمي للنسخة القديمة
  static bool isLegacyEntryMap(Map<String, dynamic> map) {
    return !map.containsKey('updated_at') ||
        !map.containsKey('created_at') ||
        !map.containsKey('kingdom_number');
  }

  /// التحقق مما إذا كان المشارك ينتمي للنسخة القديمة
  static bool isLegacyParticipantMap(Map<String, dynamic> map) {
    return !map.containsKey('updated_at') ||
        !map.containsKey('created_at') ||
        !map.containsKey('version');
  }

  /// التحقق مما إذا كانت الفترة تنتمي للنسخة القديمة
  static bool isLegacyIntervalMap(Map<String, dynamic> map) {
    return !map.containsKey('updated_at') || !map.containsKey('created_at');
  }

  /// ترحيل وترقية كائن WarEntity من خريطة خام (سواء كانت قديمة أو جديدة)
  /// لا يفترض وجود kingdomId لكل سجل قديم، ويحافظ على القيم كما هي (Idempotent)
  static WarEntity migrateWarMap(
    Map<String, dynamic> map, {
    int? fallbackKingdomNumber,
    String? fallbackKingdomId,
  }) {
    final base = WarEntity.fromMap(map);

    // إذا كانت الخريطة حديثة بالفعل، نحافظ على تواريخها وإصدارها بالضبط دون تعديل
    if (!isLegacyWarMap(map)) {
      return base.copyWith(
        kingdomNumber: base.kingdomNumber ?? fallbackKingdomNumber,
        kingdomId: base.kingdomId ?? fallbackKingdomId,
      );
    }

    // اشتقاق التواريخ القديمة من تاريخ البدء الأصلي لضمان ثبات الترتيب
    final derivedCreatedAt = base.createdAt ?? base.startTime.toUtc();
    final derivedUpdatedAt = base.updatedAt ?? derivedCreatedAt;

    // السجلات التي لا يمكن تحديد مملكتها تظل غير محسومة بدلًا من إسنادها تخمينيًا
    final effectiveKingdomNumber = base.kingdomNumber ?? fallbackKingdomNumber;
    final effectiveKingdomId = base.kingdomId ?? fallbackKingdomId;

    return base.copyWith(
      kingdomNumber: effectiveKingdomNumber,
      kingdomId: effectiveKingdomId,
      createdAt: derivedCreatedAt,
      updatedAt: derivedUpdatedAt,
      version: base.version > 0 ? base.version : 1,
    );
  }

  /// ترحيل وترقية قائمة معارك مخزنة في JSON String List محلياً
  static List<WarEntity> migrateWarJsonList(
    List<String> rawJsonList, {
    int? fallbackKingdomNumber,
    String? fallbackKingdomId,
  }) {
    final result = <WarEntity>[];
    for (final raw in rawJsonList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        result.add(
          migrateWarMap(
            map,
            fallbackKingdomNumber: fallbackKingdomNumber,
            fallbackKingdomId: fallbackKingdomId,
          ),
        );
      } catch (_) {
        // تجاهل السجلات التالفة دون إسقاط بقية السجلات الصالحة
      }
    }
    return result;
  }

  /// ترحيل وترقية كائن WarEntry من خريطة خام
  static WarEntry migrateEntryMap(
    Map<String, dynamic> map, {
    int? fallbackKingdomNumber,
    String? fallbackKingdomId,
  }) {
    final base = WarEntry.fromMap(map);

    if (!isLegacyEntryMap(map)) {
      return base.copyWith(
        kingdomNumber: base.kingdomNumber ?? fallbackKingdomNumber,
        kingdomId: base.kingdomId ?? fallbackKingdomId,
      );
    }

    final derivedCreatedAt = base.createdAt ?? base.recordedAt.toUtc();
    final derivedUpdatedAt = base.updatedAt ?? derivedCreatedAt;

    final effectiveKingdomNumber = base.kingdomNumber ?? fallbackKingdomNumber;
    final effectiveKingdomId = base.kingdomId ?? fallbackKingdomId;

    return base.copyWith(
      kingdomNumber: effectiveKingdomNumber,
      kingdomId: effectiveKingdomId,
      createdAt: derivedCreatedAt,
      updatedAt: derivedUpdatedAt,
      revisionVersion: base.revisionVersion > 0 ? base.revisionVersion : 1,
    );
  }

  /// ترحيل وترقية قائمة إدخالات الفترات
  static List<WarEntry> migrateEntryJsonList(
    List<String> rawJsonList, {
    int? fallbackKingdomNumber,
    String? fallbackKingdomId,
  }) {
    final result = <WarEntry>[];
    for (final raw in rawJsonList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        result.add(
          migrateEntryMap(
            map,
            fallbackKingdomNumber: fallbackKingdomNumber,
            fallbackKingdomId: fallbackKingdomId,
          ),
        );
      } catch (_) {}
    }
    return result;
  }

  /// ترحيل وترقية كائن WarParticipant من خريطة خام
  static WarParticipant migrateParticipantMap(
    Map<String, dynamic> map, {
    DateTime? defaultWarTime,
  }) {
    final base = WarParticipant.fromMap(map);

    if (!isLegacyParticipantMap(map)) {
      return base;
    }

    final derivedCreatedAt = base.createdAt ?? (defaultWarTime ?? DateTime.now()).toUtc();
    final derivedUpdatedAt = base.updatedAt ?? derivedCreatedAt;

    return base.copyWith(
      createdAt: derivedCreatedAt,
      updatedAt: derivedUpdatedAt,
      version: base.version > 0 ? base.version : 1,
    );
  }

  /// ترحيل وترقية قائمة المشاركين
  static List<WarParticipant> migrateParticipantJsonList(
    List<String> rawJsonList, {
    DateTime? defaultWarTime,
  }) {
    final result = <WarParticipant>[];
    for (final raw in rawJsonList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        result.add(
          migrateParticipantMap(map, defaultWarTime: defaultWarTime),
        );
      } catch (_) {}
    }
    return result;
  }

  /// ترحيل وترقية كائن WarInterval من خريطة خام
  static WarInterval migrateIntervalMap(Map<String, dynamic> map) {
    final base = WarInterval.fromMap(map);

    if (!isLegacyIntervalMap(map)) {
      return base;
    }

    final derivedCreatedAt = base.createdAt ?? base.openTime.toUtc();
    final derivedUpdatedAt = base.updatedAt ?? derivedCreatedAt;

    return WarInterval(
      id: base.id,
      warId: base.warId,
      intervalNumber: base.intervalNumber,
      openTime: base.openTime,
      closeTime: base.closeTime,
      graceCloseTime: base.graceCloseTime,
      createdAt: derivedCreatedAt,
      updatedAt: derivedUpdatedAt,
    );
  }

  /// ترحيل وترقية قائمة الفترات
  static List<WarInterval> migrateIntervalJsonList(List<String> rawJsonList) {
    final result = <WarInterval>[];
    for (final raw in rawJsonList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        result.add(migrateIntervalMap(map));
      } catch (_) {}
    }
    return result;
  }

  /// التحقق من اتساق حزمة الحرب وعلاقات المعرفات الأجنبية (Referential Integrity Check)
  static bool validateWarBundleConsistency({
    required WarEntity war,
    List<WarInterval> intervals = const [],
    List<WarParticipant> participants = const [],
    List<WarEntry> entries = const [],
  }) {
    if (war.id.isEmpty) return false;

    for (final itv in intervals) {
      if (itv.warId != war.id) return false;
    }

    for (final p in participants) {
      if (p.warId != war.id) return false;
    }

    for (final e in entries) {
      if (e.warId != war.id) return false;
    }

    return true;
  }
}
