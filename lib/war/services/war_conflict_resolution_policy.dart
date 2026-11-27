import 'package:intiqam_flutter/war/models/war_models.dart';

/// استثناء عدم تطابق سياق المملكة
class KingdomMismatchException implements Exception {
  final String message;
  final int? existingKingdomNumber;
  final int? incomingKingdomNumber;
  final String? existingKingdomId;
  final String? incomingKingdomId;

  KingdomMismatchException({
    required this.message,
    this.existingKingdomNumber,
    this.incomingKingdomNumber,
    this.existingKingdomId,
    this.incomingKingdomId,
  });

  @override
  String toString() =>
      'KingdomMismatchException: $message (Existing: k$existingKingdomNumber [$existingKingdomId], Incoming: k$incomingKingdomNumber [$incomingKingdomId])';
}

/// استثناء محاولة تعديل أو إلغاء تسوية معتمدة بصورة غير مصرح بها
class UnauthorizedSettlementMutationException implements Exception {
  final String message;
  final String warId;
  final String? settlementId;

  UnauthorizedSettlementMutationException({
    required this.message,
    required this.warId,
    this.settlementId,
  });

  @override
  String toString() =>
      'UnauthorizedSettlementMutationException: $message (War: $warId, Settlement: $settlementId)';
}

/// استراتيجيات فض التعارض المطبقة
enum ConflictResolutionStrategy {
  cleanMerge, // دمج نقي: حقول مختلفة غير متضاربة
  fieldLevelMergeWithSupersededLog, // دمج على مستوى الحقول مع توثيق القيمة المستبدلة في سجل التعارض
  coordinatorPrecedence, // أولوية المنسق الصارمة على مدخلات اللاعبين
  staleRejected, // رفض النسخة القديمة الصريحة
  settlementImmutable, // حماية السجل المعتمد والمسوّى نهائياً
}

/// سجل تدقيق تفصيلي لكل حقل تعرض لتعارض متزامن لمنع الحذف الصامت
class OverriddenFieldAudit {
  final String fieldName;
  final dynamic oldValue;
  final dynamic newValue;
  final String reason;
  final DateTime timestamp;
  final String? operatorRole;

  OverriddenFieldAudit({
    required this.fieldName,
    required this.oldValue,
    required this.newValue,
    required this.reason,
    required this.timestamp,
    this.operatorRole,
  });

  Map<String, dynamic> toMap() => {
    'field_name': fieldName,
    'old_value': oldValue,
    'new_value': newValue,
    'reason': reason,
    'timestamp': timestamp.toUtc().toIso8601String(),
    if (operatorRole != null) 'operator_role': operatorRole,
  };

  factory OverriddenFieldAudit.fromMap(Map<String, dynamic> map) {
    return OverriddenFieldAudit(
      fieldName: map['field_name']?.toString() ?? '',
      oldValue: map['old_value'],
      newValue: map['new_value'],
      reason: map['reason']?.toString() ?? '',
      timestamp: map['timestamp'] != null
          ? (DateTime.tryParse(map['timestamp'].toString()) ?? DateTime.now())
                .toUtc()
          : DateTime.now().toUtc(),
      operatorRole: map['operator_role']?.toString(),
    );
  }
}

/// نتيجة عملية فض التعارض المحمية
class ConflictResolutionResult<T> {
  final T resolved;
  final bool hasConflicts;
  final List<OverriddenFieldAudit> overriddenFields;
  final ConflictResolutionStrategy strategy;
  final String summary;

  ConflictResolutionResult({
    required this.resolved,
    this.hasConflicts = false,
    this.overriddenFields = const [],
    required this.strategy,
    this.summary = '',
  });

  /// حقول مرادفة لتيسير التوافق مع نداءات المستودعات والاختبارات
  T get mergedRecord => resolved;
  T get resolvedRecord => resolved;
  bool get hadConflict => hasConflicts;
}

/// سياسة فض التعارض الحبيبية الدقيقة لمعارك «انتقام السلاطين»
/// 1. دمج التعديلات المستقلة دون إسقاط أي منها (3-Way Field Merge).
/// 2. عدم الاعتماد الأعمى على ساعة العميل؛ الاعتماد على أرقام المراجعات (Optimistic Revisions) وأولوية الأدوار.
/// 3. استمرارية سجلات التعارض عبر عمليات الحفظ والدمج المتكررة (Persistent History).
/// 4. حصانة تامة لتعديلات المنسق المعتمدة والتسويات المقفلة.
/// 5. عزل سياق الممالك ومنع تسرب أو دمج بيانات مملكتين مختلفتين.
class WarConflictResolutionPolicy {
  const WarConflictResolutionPolicy();

  /// تفويض كنسخة instance للدوال الثابتة
  ConflictResolutionResult<WarEntry> resolveEntryConflictInstance({
    required WarEntry existing,
    required WarEntry incoming,
    int? activeKingdomContext,
  }) => resolveEntryConflict(
    existing: existing,
    incoming: incoming,
    activeKingdomContext: activeKingdomContext,
  );

  ConflictResolutionResult<WarEntity> resolveWarConflictInstance({
    required WarEntity existing,
    required WarEntity incoming,
    int? activeKingdomContext,
  }) => resolveWarConflict(
    existing: existing,
    incoming: incoming,
    activeKingdomContext: activeKingdomContext,
  );

  /// التحقق الصارم من سياق المملكة
  static void validateKingdomContext({
    int? existingKingdomNumber,
    int? incomingKingdomNumber,
    String? existingKingdomId,
    String? incomingKingdomId,
    int? activeKingdomContext,
  }) {
    if (existingKingdomNumber != null &&
        incomingKingdomNumber != null &&
        existingKingdomNumber != incomingKingdomNumber) {
      throw KingdomMismatchException(
        message: 'رفض المزامنة: تعارض صريح بين رقم مملكة السجل القائم ورقم مملكة السجل الوارد.',
        existingKingdomNumber: existingKingdomNumber,
        incomingKingdomNumber: incomingKingdomNumber,
      );
    }

    if (existingKingdomId != null &&
        incomingKingdomId != null &&
        existingKingdomId.isNotEmpty &&
        incomingKingdomId.isNotEmpty &&
        existingKingdomId != incomingKingdomId) {
      throw KingdomMismatchException(
        message:
            'رفض المزامنة: تعارض صريح بين معرف UUID للمملكة القائمة والواردة.',
        existingKingdomId: existingKingdomId,
        incomingKingdomId: incomingKingdomId,
      );
    }

    if (activeKingdomContext != null) {
      if (incomingKingdomNumber != null &&
          incomingKingdomNumber != activeKingdomContext) {
        throw KingdomMismatchException(
          message:
              'رفض العملية: محاولة حفظ سجل يخص المملكة $incomingKingdomNumber في سياق المملكة النشطة $activeKingdomContext.',
          existingKingdomNumber: existingKingdomNumber,
          incomingKingdomNumber: incomingKingdomNumber,
        );
      }
    }
  }

  /// دمج تراكمي لسجلات التعارض يضمن عدم محو أي سجل سابق بتكرار عمليات الدمج (History Preserving)
  static Map<String, dynamic>? mergeAuditHistories({
    Map<String, dynamic>? existingLog,
    Map<String, dynamic>? incomingLog,
    List<OverriddenFieldAudit> newAudits = const [],
    required DateTime nowUtc,
  }) {
    final mergedMap = <String, dynamic>{};

    if (existingLog != null) {
      mergedMap.addAll(existingLog);
    }

    // استخراج القائمة التاريخية الحالية
    final existingHistory = List<dynamic>.from(
      mergedMap['audit_history'] as List? ?? [],
    );

    // دمج السجلات الآتية من النسخة الواردة دون تكرار
    if (incomingLog != null && incomingLog.containsKey('audit_history')) {
      final incomingHistory = incomingLog['audit_history'] as List? ?? [];
      for (final item in incomingHistory) {
        if (item is Map) {
          final isDuplicate = existingHistory.any(
            (e) =>
                e is Map &&
                e['field_name'] == item['field_name'] &&
                e['timestamp'] == item['timestamp'],
          );
          if (!isDuplicate) {
            existingHistory.add(item);
          }
        }
      }
    }

    // إضافة التعارضات المكتشفة في العملية الحالية
    for (final audit in newAudits) {
      existingHistory.add(audit.toMap());
    }

    if (existingHistory.isNotEmpty) {
      mergedMap['audit_history'] = existingHistory;
      mergedMap['last_conflict_at'] = nowUtc.toIso8601String();
      mergedMap['total_conflicts_resolved'] = existingHistory.length;
      return mergedMap;
    }

    return mergedMap.isNotEmpty ? mergedMap : null;
  }

  /// فض التعارض لإدخال الفترة (WarEntry) بطريقة الدمج الحبيبي
  static ConflictResolutionResult<WarEntry> resolveEntryConflict({
    required WarEntry existing,
    required WarEntry incoming,
    int? activeKingdomContext,
  }) {
    validateKingdomContext(
      existingKingdomNumber: existing.kingdomNumber,
      incomingKingdomNumber: incoming.kingdomNumber,
      existingKingdomId: existing.kingdomId,
      incomingKingdomId: incoming.kingdomId,
      activeKingdomContext: activeKingdomContext,
    );

    final resolvedKingdomNumber =
        incoming.kingdomNumber ??
        existing.kingdomNumber ??
        activeKingdomContext;
    final resolvedKingdomId = incoming.kingdomId ?? existing.kingdomId;
    final nowUtc = DateTime.now().toUtc();

    // 1. فحص النسخة القديمة الصريحة
    if (incoming.revisionVersion < existing.revisionVersion) {
      final audit = OverriddenFieldAudit(
        fieldName: 'revisionVersion',
        oldValue: 'v${existing.revisionVersion}',
        newValue: 'v${incoming.revisionVersion}',
        reason: 'رفض النسخة القديمة: السجل الحالي يحمل مراجعة أحدث ولا يمكن الكتابة فوقه.',
        timestamp: nowUtc,
      );

      final updatedConflictLog = mergeAuditHistories(
        existingLog: existing.conflictLog,
        incomingLog: incoming.conflictLog,
        newAudits: [audit],
        nowUtc: nowUtc,
      );

      return ConflictResolutionResult<WarEntry>(
        resolved: existing.copyWith(
          kingdomNumber: resolvedKingdomNumber,
          kingdomId: resolvedKingdomId,
          conflictLog: updatedConflictLog,
        ),
        hasConflicts: true,
        strategy: ConflictResolutionStrategy.staleRejected,
        overriddenFields: [audit],
        summary: 'تم رفض النسخة الواردة لأنها أقدم مراجعة من السجل المحلي.',
      );
    }

    // 2. التعديل المتسلسل المشروع (Sequential Revision Advancement)
    if (incoming.revisionVersion > existing.revisionVersion) {
      final updatedConflictLog = mergeAuditHistories(
        existingLog: existing.conflictLog,
        incomingLog: incoming.conflictLog,
        nowUtc: nowUtc,
      );

      return ConflictResolutionResult<WarEntry>(
        resolved: incoming.copyWith(
          kingdomNumber: resolvedKingdomNumber,
          kingdomId: resolvedKingdomId,
          createdAt: existing.createdAt ?? incoming.createdAt,
          updatedAt: incoming.updatedAt ?? nowUtc,
          conflictLog: updatedConflictLog,
        ),
        hasConflicts: false,
        strategy: ConflictResolutionStrategy.cleanMerge,
        summary: 'ترقية المراجعة بتعديل تسلسلي مشروع.',
      );
    }

    // 3. فحص أولوية اعتماد المنسق عند تساوي المراجعة
    final isExistingCoordinator =
        existing.entrySource == EntrySource.coordinatorOverride ||
        (existing.coordinatorId != null && existing.coordinatorId!.isNotEmpty);
    final isIncomingCoordinator =
        incoming.entrySource == EntrySource.coordinatorOverride ||
        (incoming.coordinatorId != null && incoming.coordinatorId!.isNotEmpty);
    final isIncomingPlayer = !isIncomingCoordinator;

    if (isExistingCoordinator && isIncomingPlayer) {
      final audit = OverriddenFieldAudit(
        fieldName: 'coordinatorAuthority',
        oldValue: 'معتمد منسق (${existing.coordinatorId})',
        newValue: 'تعديل لاعب متزامن',
        reason: 'الأولوية الصارمة لاعتماد المنسق الموثق في الحرب، وحفظ محاولة اللاعب دون تطبيقها.',
        timestamp: nowUtc,
        operatorRole: 'coordinator',
      );

      final updatedConflictLog = mergeAuditHistories(
        existingLog: existing.conflictLog,
        incomingLog: incoming.conflictLog,
        newAudits: [audit],
        nowUtc: nowUtc,
      );

      return ConflictResolutionResult<WarEntry>(
        resolved: existing.copyWith(
          kingdomNumber: resolvedKingdomNumber,
          kingdomId: resolvedKingdomId,
          conflictLog: updatedConflictLog,
        ),
        hasConflicts: true,
        strategy: ConflictResolutionStrategy.coordinatorPrecedence,
        overriddenFields: [audit],
        summary: 'أولوية المنسق: تم رفض تعديل اللاعب المتزامن لأن السجل معتمد رسمياً من المنسق.',
      );
    }

    if (isIncomingCoordinator && !isExistingCoordinator) {
      final updatedConflictLog = mergeAuditHistories(
        existingLog: existing.conflictLog,
        incomingLog: incoming.conflictLog,
        nowUtc: nowUtc,
      );

      return ConflictResolutionResult<WarEntry>(
        resolved: incoming.copyWith(
          kingdomNumber: resolvedKingdomNumber,
          kingdomId: resolvedKingdomId,
          revisionVersion: existing.revisionVersion + 1,
          createdAt: existing.createdAt ?? incoming.createdAt,
          updatedAt: nowUtc,
          conflictLog: updatedConflictLog,
        ),
        hasConflicts: false,
        strategy: ConflictResolutionStrategy.coordinatorPrecedence,
        summary: 'اعتماد المنسق: استبدال تعديل اللاعب بقرار المنسق المعتمد وترقية المراجعة.',
      );
    }

    // 4. دمج حبيبي للحقول (Field-Level 3-Way Merge)
    final overridden = <OverriddenFieldAudit>[];
    final incomingTime = incoming.updatedAt ?? incoming.recordedAt;
    final existingTime = existing.updatedAt ?? existing.recordedAt;
    final isIncomingNewer = !incomingTime.isBefore(existingTime);

    // دمج الحسابات العسكرية
    int resolvedArmyLost = existing.armyLost;
    if (incoming.armyLost != existing.armyLost) {
      if (existing.armyLost == 0 && incoming.armyLost > 0) {
        resolvedArmyLost = incoming.armyLost;
      } else if (incoming.armyLost == 0 && existing.armyLost > 0) {
        resolvedArmyLost = existing.armyLost;
      } else {
        if (isIncomingNewer) {
          overridden.add(
            OverriddenFieldAudit(
              fieldName: 'armyLost',
              oldValue: existing.armyLost,
              newValue: incoming.armyLost,
              reason: 'تحديث خسائر الجيش بالقيمة الأحدث زمنياً عند تنافس قيمتين غير صفريتين',
              timestamp: nowUtc,
            ),
          );
          resolvedArmyLost = incoming.armyLost;
        } else {
          overridden.add(
            OverriddenFieldAudit(
              fieldName: 'armyLost',
              oldValue: incoming.armyLost,
              newValue: existing.armyLost,
              reason:
                  'الاحتفاظ بخسائر الجيش القائمة الأحدث زمنياً وتوثيق الواردة',
              timestamp: nowUtc,
            ),
          );
        }
      }
    }

    int resolvedArmyHealed = existing.armyHealed;
    if (incoming.armyHealed != existing.armyHealed) {
      if (existing.armyHealed == 0 && incoming.armyHealed > 0) {
        resolvedArmyHealed = incoming.armyHealed;
      } else if (incoming.armyHealed == 0 && existing.armyHealed > 0) {
        resolvedArmyHealed = existing.armyHealed;
      } else {
        if (isIncomingNewer) {
          overridden.add(
            OverriddenFieldAudit(
              fieldName: 'armyHealed',
              oldValue: existing.armyHealed,
              newValue: incoming.armyHealed,
              reason: 'تحديث معالجة الجيش بالقيمة الأحدث زمنياً',
              timestamp: nowUtc,
            ),
          );
          resolvedArmyHealed = incoming.armyHealed;
        } else {
          overridden.add(
            OverriddenFieldAudit(
              fieldName: 'armyHealed',
              oldValue: incoming.armyHealed,
              newValue: existing.armyHealed,
              reason: 'الاحتفاظ بمعالجة الجيش القائمة وتوثيق الواردة',
              timestamp: nowUtc,
            ),
          );
        }
      }
    }

    int resolvedArmyAdded = existing.armyAdded;
    if (incoming.armyAdded != existing.armyAdded) {
      if (existing.armyAdded == 0 && incoming.armyAdded > 0) {
        resolvedArmyAdded = incoming.armyAdded;
      } else if (incoming.armyAdded == 0 && existing.armyAdded > 0) {
        resolvedArmyAdded = existing.armyAdded;
      } else {
        if (isIncomingNewer) {
          overridden.add(
            OverriddenFieldAudit(
              fieldName: 'armyAdded',
              oldValue: existing.armyAdded,
              newValue: incoming.armyAdded,
              reason: 'تحديث إضافات الجيش بالقيمة الأحدث زمنياً',
              timestamp: nowUtc,
            ),
          );
          resolvedArmyAdded = incoming.armyAdded;
        } else {
          overridden.add(
            OverriddenFieldAudit(
              fieldName: 'armyAdded',
              oldValue: incoming.armyAdded,
              newValue: existing.armyAdded,
              reason: 'الاحتفاظ بإضافات الجيش القائمة وتوثيق الواردة',
              timestamp: nowUtc,
            ),
          );
        }
      }
    }

    // دمج الاستهلاك
    double resolvedSpeedups = existing.speedupsUsed;
    if (incoming.speedupsUsed != existing.speedupsUsed) {
      if (existing.speedupsUsed == 0.0 && incoming.speedupsUsed > 0.0) {
        resolvedSpeedups = incoming.speedupsUsed;
      } else if (incoming.speedupsUsed == 0.0 && existing.speedupsUsed > 0.0) {
        resolvedSpeedups = existing.speedupsUsed;
      } else {
        if (isIncomingNewer) {
          overridden.add(
            OverriddenFieldAudit(
              fieldName: 'speedupsUsed',
              oldValue: existing.speedupsUsed,
              newValue: incoming.speedupsUsed,
              reason: 'تحديث استهلاك التسريعات بالقيمة الأحدث زمنياً',
              timestamp: nowUtc,
            ),
          );
          resolvedSpeedups = incoming.speedupsUsed;
        } else {
          overridden.add(
            OverriddenFieldAudit(
              fieldName: 'speedupsUsed',
              oldValue: incoming.speedupsUsed,
              newValue: existing.speedupsUsed,
              reason: 'الاحتفاظ باستهلاك التسريعات القائم وتوثيق الوارد',
              timestamp: nowUtc,
            ),
          );
        }
      }
    }

    double resolvedCoins = existing.coinsUsed;
    if (incoming.coinsUsed != existing.coinsUsed) {
      if (existing.coinsUsed == 0.0 && incoming.coinsUsed > 0.0) {
        resolvedCoins = incoming.coinsUsed;
      } else if (incoming.coinsUsed == 0.0 && existing.coinsUsed > 0.0) {
        resolvedCoins = existing.coinsUsed;
      } else {
        if (isIncomingNewer) {
          overridden.add(
            OverriddenFieldAudit(
              fieldName: 'coinsUsed',
              oldValue: existing.coinsUsed,
              newValue: incoming.coinsUsed,
              reason: 'تحديث استهلاك العملات بالقيمة الأحدث زمنياً',
              timestamp: nowUtc,
            ),
          );
          resolvedCoins = incoming.coinsUsed;
        } else {
          overridden.add(
            OverriddenFieldAudit(
              fieldName: 'coinsUsed',
              oldValue: incoming.coinsUsed,
              newValue: existing.coinsUsed,
              reason: 'الاحتفاظ باستهلاك العملات القائم وتوثيق الوارد',
              timestamp: nowUtc,
            ),
          );
        }
      }
    }

    double resolvedResources = existing.resourcesUsed;
    if (incoming.resourcesUsed != existing.resourcesUsed) {
      if (existing.resourcesUsed == 0.0 && incoming.resourcesUsed > 0.0) {
        resolvedResources = incoming.resourcesUsed;
      } else if (incoming.resourcesUsed == 0.0 &&
          existing.resourcesUsed > 0.0) {
        resolvedResources = existing.resourcesUsed;
      } else {
        if (isIncomingNewer) {
          overridden.add(
            OverriddenFieldAudit(
              fieldName: 'resourcesUsed',
              oldValue: existing.resourcesUsed,
              newValue: incoming.resourcesUsed,
              reason: 'تحديث استهلاك الموارد بالقيمة الأحدث زمنياً',
              timestamp: nowUtc,
            ),
          );
          resolvedResources = incoming.resourcesUsed;
        } else {
          overridden.add(
            OverriddenFieldAudit(
              fieldName: 'resourcesUsed',
              oldValue: incoming.resourcesUsed,
              newValue: existing.resourcesUsed,
              reason: 'الاحتفاظ باستهلاك الموارد القائم وتوثيق الوارد',
              timestamp: nowUtc,
            ),
          );
        }
      }
    }

    // دمج السجلات التاريخية للتعارض
    final persistentConflictMap = mergeAuditHistories(
      existingLog: existing.conflictLog,
      incomingLog: incoming.conflictLog,
      newAudits: overridden,
      nowUtc: nowUtc,
    );

    final nextRevision = existing.revisionVersion + 1;

    final resolvedEntry = WarEntry(
      id: existing.id,
      warId: existing.warId,
      intervalId: existing.intervalId,
      segmentId: incoming.segmentId ?? existing.segmentId,
      playerId: existing.playerId,
      intervalNumber: existing.intervalNumber,
      recordedAt: isIncomingNewer ? incoming.recordedAt : existing.recordedAt,
      entrySource: incoming.entrySource == EntrySource.coordinatorOverride
          ? EntrySource.coordinatorOverride
          : existing.entrySource,
      armyLost: resolvedArmyLost,
      armyHealed: resolvedArmyHealed,
      armyAdded: resolvedArmyAdded,
      speedupsUsed: resolvedSpeedups,
      coinsUsed: resolvedCoins,
      resourcesUsed: resolvedResources,
      overrideReason: incoming.overrideReason ?? existing.overrideReason,
      coordinatorId: incoming.coordinatorId ?? existing.coordinatorId,
      revisionVersion: nextRevision,
      syncStatus: incoming.syncStatus != EntrySyncStatus.localOnly
          ? incoming.syncStatus
          : existing.syncStatus,
      idempotencyKey: incoming.idempotencyKey ?? existing.idempotencyKey,
      kingdomId: resolvedKingdomId,
      kingdomNumber: resolvedKingdomNumber,
      createdAt: existing.createdAt ?? incoming.createdAt ?? nowUtc,
      updatedAt: nowUtc,
      conflictLog: persistentConflictMap,
    );

    return ConflictResolutionResult<WarEntry>(
      resolved: resolvedEntry,
      hasConflicts: overridden.isNotEmpty,
      overriddenFields: overridden,
      strategy: overridden.isEmpty
          ? ConflictResolutionStrategy.cleanMerge
          : ConflictResolutionStrategy.fieldLevelMergeWithSupersededLog,
      summary: overridden.isEmpty
          ? 'تم دمج الحقول المستقلة بنجاح دون أي تضارب.'
          : 'تم دمج الحقول وتوثيق ${overridden.length} حقول متنافسة في سجل التدقيق.',
    );
  }

  /// فض التعارض لكائن الحرب (WarEntity) مع حماية التسوية المعتمدة
  static ConflictResolutionResult<WarEntity> resolveWarConflict({
    required WarEntity existing,
    required WarEntity incoming,
    int? activeKingdomContext,
  }) {
    validateKingdomContext(
      existingKingdomNumber: existing.kingdomNumber,
      incomingKingdomNumber: incoming.kingdomNumber,
      existingKingdomId: existing.kingdomId,
      incomingKingdomId: incoming.kingdomId,
      activeKingdomContext: activeKingdomContext,
    );

    final resolvedKingdomNumber =
        incoming.kingdomNumber ??
        existing.kingdomNumber ??
        activeKingdomContext;
    final resolvedKingdomId = incoming.kingdomId ?? existing.kingdomId;
    final nowUtc = DateTime.now().toUtc();

    // حماية الاعتماد: الحرب المعتمدة لا يمكن إلغاء اعتمادها من نسخة قادمة
    if (existing.isSettled && !incoming.isSettled) {
      return ConflictResolutionResult<WarEntity>(
        resolved: existing.copyWith(
          kingdomNumber: resolvedKingdomNumber,
          kingdomId: resolvedKingdomId,
        ),
        hasConflicts: true,
        strategy: ConflictResolutionStrategy.settlementImmutable,
        overriddenFields: [
          OverriddenFieldAudit(
            fieldName: 'isSettled',
            oldValue: true,
            newValue: false,
            reason: 'حماية الاعتماد: الحرب معتمدة رسمياً ومقفلة استهلاكياً ولا يمكن إلغاء الاعتماد بالتزامن.',
            timestamp: nowUtc,
          ),
        ],
        summary: 'الحرب معتمدة ومقفلة؛ تم رفض محاولة إلغاء الاعتماد بالتزامن.',
      );
    }

    final nextVersion = incoming.version >= existing.version
        ? incoming.version + 1
        : existing.version + 1;

    final resolvedWar = existing.copyWith(
      title: incoming.title.isNotEmpty ? incoming.title : existing.title,
      warType: incoming.warType,
      status: incoming.status,
      opponentKingdomNumber: incoming.opponentKingdomNumber > 0
          ? incoming.opponentKingdomNumber
          : existing.opponentKingdomNumber,
      startTime: incoming.startTime,
      endTime: incoming.endTime ?? existing.endTime,
      entryMode: incoming.entryMode,
      baselineArmyTotal:
          incoming.baselineArmyTotal ?? existing.baselineArmyTotal,
      coordinatorId: incoming.coordinatorId.isNotEmpty
          ? incoming.coordinatorId
          : existing.coordinatorId,
      templateId: incoming.templateId ?? existing.templateId,
      durationHours: incoming.durationHours,
      updateCount: incoming.updateCount,
      graceMinutes: incoming.graceMinutes,
      coordinatorInstructions: incoming.coordinatorInstructions.isNotEmpty
          ? incoming.coordinatorInstructions
          : existing.coordinatorInstructions,
      isSettled: existing.isSettled || incoming.isSettled,
      settlementId: existing.settlementId ?? incoming.settlementId,
      settledAt: existing.settledAt ?? incoming.settledAt,
      settledBy: existing.settledBy ?? incoming.settledBy,
      kingdomId: resolvedKingdomId,
      kingdomNumber: resolvedKingdomNumber,
      createdAt: existing.createdAt ?? incoming.createdAt ?? nowUtc,
      updatedAt: nowUtc,
      version: nextVersion,
    );

    return ConflictResolutionResult<WarEntity>(
      resolved: resolvedWar,
      hasConflicts: false,
      strategy: ConflictResolutionStrategy.cleanMerge,
      summary: 'تم تحديث بيانات المعركة ودمجها بسلام.',
    );
  }
}
