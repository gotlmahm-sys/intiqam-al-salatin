import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/supabase_service.dart';
import '../../evolution/models/evolution_table_models.dart';
import '../models/war_building_objective.dart';
import '../models/war_models.dart';

/// مستودع سحابي لحروب ومشاركي وإدخالات انتقام السلاطين عبر Supabase (Remote Supabase War Repository)
/// يتعامل مباشرة مع جداول قاعدة البيانات:
/// - public.wars
/// - public.war_intervals
/// - public.war_participants
/// - public.war_entries
/// - public.war_opponents
/// - public.war_snapshots
///
/// ينفذ عمليات الجلب والرفع الصارم مع مراعاة عقود المزامنة وعزل الممالك.
class SupabaseWarRepository {
  final SupabaseClient? client;

  SupabaseWarRepository({this.client});

  SupabaseClient get _client {
    final c = client ?? SupabaseService.client;
    if (c == null) {
      throw StateError('SupabaseClient غير مهيأ في SupabaseWarRepository');
    }
    return c;
  }

  // ==========================================
  // 1. الحروب (Wars)
  // ==========================================

  /// جلب الحروب التابعة للمملكة المضيفة (سواء بمعرف UUID أو رقم المملكة)
  /// يمنع تماماً الاستعلامات غير المقيدة بمملكة لمنع تسريب بيانات الممالك الأخرى.
  Future<List<WarEntity>> fetchWars({
    String? kingdomId,
    int? kingdomNumber,
    bool asOpponent = false,
  }) async {
    try {
      if ((kingdomId == null || kingdomId.isEmpty) && kingdomNumber == null) {
        throw ArgumentError(
          'لا يمكن تنفيذ استعلام حروب غير مقيد بمملكة محددة (Unscoped War Query). يجب تمرير kingdomId أو kingdomNumber لحماية عزل البيانات.',
        );
      }

      if (asOpponent) {
        if (kingdomNumber == null) {
          throw ArgumentError(
            'يتطلب استعلام حروب الخصوم تمرير رقم المملكة الخصم (kingdomNumber).',
          );
        }
        final response = await _client
            .from('wars')
            .select()
            .eq('opponent_kingdom', kingdomNumber)
            .order('start_time', ascending: false);
        final List<dynamic> rows = response as List<dynamic>;
        return rows
            .map((row) => _mapRowToWarEntity(row as Map<String, dynamic>))
            .toList();
      }

      String? targetKingdomId = kingdomId;
      if (targetKingdomId == null || targetKingdomId.isEmpty) {
        // حل kingdom_id المقابل عبر جدول kingdoms
        final kingdomRow = await _client
            .from('kingdoms')
            .select('id')
            .eq('kingdom_number', kingdomNumber!)
            .maybeSingle();

        if (kingdomRow != null && kingdomRow['id'] != null) {
          targetKingdomId = kingdomRow['id'].toString();
        } else {
          return [];
        }
      }

      final response = await _client
          .from('wars')
          .select()
          .eq('kingdom_id', targetKingdomId)
          .order('start_time', ascending: false);

      final List<dynamic> rows = response as List<dynamic>;
      return rows
          .map((row) => _mapRowToWarEntity(row as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل جلب الحروب سحابياً: $e');
      rethrow;
    }
  }

  /// جلب الحروب التي تظهر فيها المملكة المحددة كخصم (Opponent Wars)
  Future<List<WarEntity>> fetchOpponentWars(int kingdomNumber) {
    return fetchWars(kingdomNumber: kingdomNumber, asOpponent: true);
  }

  /// رفع أو تحديث معركة في جدول wars
  Future<void> upsertWar(WarEntity war, {String? kingdomId}) async {
    try {
      if (war.graceMinutes < 0) {
        throw ArgumentError(
          'مدة السماح لا يمكن أن تكون سالبة (${war.graceMinutes} دقيقة).',
        );
      }
      if (war.updateCount > 1 && war.durationHours > 0) {
        final intervalMinutes = (war.durationHours * 60) ~/ war.updateCount;
        if (war.graceMinutes > intervalMinutes) {
          throw ArgumentError(
            'مدة السماح (${war.graceMinutes} دقيقة) لا يجوز أن تتجاوز المسافة الزمنية بين الفترات ($intervalMinutes دقيقة).',
          );
        }
      }

      final effectiveKingdomId = kingdomId ?? war.kingdomId;
      final isValidUuid =
          effectiveKingdomId != null &&
          RegExp(
            r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
          ).hasMatch(effectiveKingdomId);

      if (war.status == WarStatus.active && isValidUuid) {
        final existingActive = await _client
            .from('wars')
            .select('id, title')
            .eq('kingdom_id', effectiveKingdomId)
            .eq('status', 'active')
            .neq('id', war.id);
        if (existingActive.isNotEmpty) {
          final first = existingActive.first;
          throw SingleActiveWarException(
            message:
                'لا يُسمح بتشغيل أكثر من حرب نشطة في نفس الوقت داخل المملكة سحابياً. حرب نشطة حالية: "${first['title']}"',
            activeWarId: first['id']?.toString() ?? '',
            attemptedWarId: war.id,
          );
        }
      }
      final payload = <String, dynamic>{
        'id': war.id,
        if (isValidUuid) 'kingdom_id': effectiveKingdomId,
        if (war.kingdomNumber != null) 'kingdom_number': war.kingdomNumber,
        'title': war.title,
        'category': war.category.name,
        'war_type': war.warType.name,
        'status': war.status.name,
        'opponent_kingdom': war.opponentKingdomNumber,
        'start_time': war.startTime.toUtc().toIso8601String(),
        'end_time': war.endTime?.toUtc().toIso8601String(),
        'entry_mode': war.entryMode.name,
        'baseline_army_total': war.baselineArmyTotal,
        'coordinator_id': war.coordinatorId,
        'template_id': war.templateId,
        'duration_hours': war.durationHours,
        'update_count': war.updateCount,
        'grace_minutes': war.graceMinutes,
        'coordinator_instructions': war.coordinatorInstructions,
        'is_frozen':
            war.status == WarStatus.finished ||
            war.status == WarStatus.archived,
        'is_settled': war.isSettled,
        if (war.settlementId != null) 'settlement_id': war.settlementId,
        if (war.settledAt != null)
          'settled_at': war.settledAt!.toUtc().toIso8601String(),
        if (war.settledBy != null) 'settled_by': war.settledBy,
        if (war.status == WarStatus.archived)
          'archived_at': (war.updatedAt ?? DateTime.now())
              .toUtc()
              .toIso8601String(),
        'version': war.version,
        'required_fields': war.requiredFields,
        'optional_fields': war.optionalFields,
        'submission_frequency': war.submissionFrequency.name,
        'lifecycle_stage': war.lifecycleStage.apiKey,
        'entry_field_definitions':
            war.entryFieldDefinitions.map((f) => f.toMap()).toList(),
        'required_inputs_spec': war.requiredInputsSpec,
        if (war.approvedBy != null) 'approved_by': war.approvedBy,
        if (war.approvedAt != null)
          'approved_at': war.approvedAt!.toUtc().toIso8601String(),
        if (war.publishedAt != null)
          'published_at': war.publishedAt!.toUtc().toIso8601String(),
        'updated_at': (war.updatedAt ?? DateTime.now())
            .toUtc()
            .toIso8601String(),
      };

      await _client.from('wars').upsert(payload);
    } catch (e) {
      debugPrint(
        '⚠️ [SupabaseWarRepo] فشل رفع المعركة (${war.id}) سحابياً: $e',
      );
      rethrow;
    }
  }

  /// حذف معركة سحابياً
  Future<void> deleteWar(String warId) async {
    try {
      await _client.from('wars').delete().eq('id', warId);
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل حذف المعركة ($warId) سحابياً: $e');
      rethrow;
    }
  }

  // ==========================================
  // 2. الفترات الزمنية (War Intervals)
  // ==========================================

  Future<List<WarInterval>> fetchIntervals(String warId) async {
    try {
      final response = await _client
          .from('war_intervals')
          .select()
          .eq('war_id', warId)
          .order('interval_number', ascending: true);
      final List<dynamic> rows = response as List<dynamic>;

      return rows
          .map((r) => _mapRowToWarInterval(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل جلب فترات المعركة ($warId): $e');
      rethrow;
    }
  }

  Future<void> upsertInterval(WarInterval interval) async {
    try {
      await _client.from('war_intervals').upsert({
        'id': interval.id,
        'war_id': interval.warId,
        'interval_number': interval.intervalNumber,
        'open_time': interval.openTime.toUtc().toIso8601String(),
        'close_time': interval.closeTime.toUtc().toIso8601String(),
        'grace_close_time': interval.graceCloseTime.toUtc().toIso8601String(),
        if (interval.manualStatus != null)
          'manual_status': interval.manualStatus,
        if (interval.closedBy != null) 'closed_by': interval.closedBy,
        if (interval.closedAt != null)
          'closed_at': interval.closedAt!.toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل رفع الفترة (${interval.id}): $e');
      rethrow;
    }
  }

  // ==========================================
  // 3. المشاركون (War Participants)
  // ==========================================

  Future<List<WarParticipant>> fetchParticipants(String warId) async {
    try {
      final response = await _client
          .from('war_participants')
          .select()
          .eq('war_id', warId);
      final List<dynamic> rows = response as List<dynamic>;

      return rows
          .map((r) => _mapRowToWarParticipant(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل جلب مشاركي المعركة ($warId): $e');
      rethrow;
    }
  }

  Future<void> upsertParticipant(WarParticipant participant) async {
    try {
      await _client.from('war_participants').upsert({
        'id': participant.id,
        'war_id': participant.warId,
        'player_id': participant.playerId,
        'player_name': participant.playerName,
        'baseline_army': participant.baselineArmy,
        'participation_budget_pct': participant.participationBudgetPct,
        'locked_baseline_speedups': participant.lockedBaselineSpeedups,
        'locked_baseline_coins': participant.lockedBaselineCoins,
        'locked_baseline_resources': participant.lockedBaselineResources,
        'is_external': participant.isExternal,
        'coordinator_notes': participant.coordinatorNotes,
      });
    } catch (e) {
      debugPrint(
        '⚠️ [SupabaseWarRepo] فشل رفع المشارك (${participant.id}): $e',
      );
      rethrow;
    }
  }

  // ==========================================
  // 4. إدخالات الفترات (War Entries)
  // ==========================================

  Future<List<WarEntry>> fetchEntries(String warId) async {
    try {
      final response = await _client
          .from('war_entries')
          .select()
          .eq('war_id', warId)
          .order('recorded_at', ascending: true);
      final List<dynamic> rows = response as List<dynamic>;

      return rows
          .map((r) => _mapRowToWarEntry(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل جلب إدخالات المعركة ($warId): $e');
      rethrow;
    }
  }

  Future<void> upsertEntry(WarEntry entry) async {
    try {
      await _client.from('war_entries').upsert({
        'id': entry.id,
        'war_id': entry.warId,
        'interval_id': entry.intervalId,
        'segment_id': entry.segmentId,
        'player_id': entry.playerId,
        'interval_number': entry.intervalNumber,
        'recorded_at': entry.recordedAt.toUtc().toIso8601String(),
        'entry_source': entry.entrySource.name,
        'army_lost': entry.armyLost,
        'army_healed': entry.armyHealed,
        'army_added': entry.armyAdded,
        'speedups_used': entry.speedupsUsed,
        'coins_used': entry.coinsUsed,
        'resources_used': entry.resourcesUsed,
        'override_reason': entry.overrideReason,
        'coordinator_id': entry.coordinatorId,
        'version': entry.revisionVersion,
        'sync_status': entry.syncStatus.name,
        'review_status': entry.reviewStatus.name,
        if (entry.rejectionReason != null)
          'rejection_reason': entry.rejectionReason,
        if (entry.rejectedBy != null) 'rejected_by': entry.rejectedBy,
        if (entry.rejectedAt != null)
          'rejected_at': entry.rejectedAt!.toUtc().toIso8601String(),
        if (entry.idempotencyKey != null)
          'idempotency_key': entry.idempotencyKey,
        'entered_on_behalf': entry.enteredOnBehalf,
        if (entry.enteredByUserId != null)
          'entered_by_user_id': entry.enteredByUserId,
        'custom_field_values': entry.customFieldValues,
        if (entry.kingdomNumber != null) 'kingdom_number': entry.kingdomNumber,
        if (entry.conflictLog != null) 'conflict_log': entry.conflictLog,
        'is_approved':
            entry.isApproved ||
            entry.syncStatus == EntrySyncStatus.authoritativeApproved,
        'approved_by':
            entry.approvedBy ?? (entry.isApproved ? entry.coordinatorId : null),
        'approved_at':
            entry.approvedAt?.toUtc().toIso8601String() ??
            (entry.isApproved
                ? DateTime.now().toUtc().toIso8601String()
                : null),
      });
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل رفع الإدخال (${entry.id}): $e');
      rethrow;
    }
  }

  // ==========================================
  // 5. الخصوم والمسيرات (War Opponents)
  // ==========================================

  Future<List<WarOpponentKingdom>> fetchOpponents(String warId) async {
    try {
      final response = await _client
          .from('war_opponents')
          .select()
          .eq('war_id', warId);
      final List<dynamic> rows = response as List<dynamic>;

      return rows
          .map((r) => _mapRowToWarOpponent(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل جلب خصوم المعركة ($warId): $e');
      rethrow;
    }
  }

  Future<void> upsertOpponent(WarOpponentKingdom opponent) async {
    try {
      await _client.from('war_opponents').upsert({
        'id': opponent.id,
        'war_id': opponent.warId,
        'kingdom_number': opponent.kingdomNumber,
        'leader_name': opponent.leaderName,
        'alliance_tag': opponent.allianceTag,
        'initial_traits': opponent.initialTraits.toMap(),
        'current_traits': opponent.currentTraits.toMap(),
        'march_status': opponent.marchStatus.name,
        'march_duration_seconds': opponent.marchDurationSeconds,
        'march_start_time': opponent.marchStartTime?.toUtc().toIso8601String(),
        'march_arrival_time': opponent.marchArrivalTime
            ?.toUtc()
            .toIso8601String(),
        'coordinator_notes': opponent.coordinatorNotes,
      });
    } catch (e) {
      debugPrint(
        '⚠️ [SupabaseWarRepo] فشل رفع بيانات الخصم (${opponent.id}): $e',
      );
      rethrow;
    }
  }

  // ==========================================
  // 6. اللقطات المجمدة (War Snapshots)
  // ==========================================

  Future<List<WarSnapshot>> fetchSnapshots(String warId) async {
    try {
      final response = await _client
          .from('war_snapshots')
          .select()
          .eq('war_id', warId);
      final List<dynamic> rows = response as List<dynamic>;

      return rows
          .map((r) => _mapRowToWarSnapshot(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل جلب لقطات المعركة ($warId): $e');
      rethrow;
    }
  }

  Future<void> upsertSnapshot(WarSnapshot snapshot) async {
    try {
      await _client.from('war_snapshots').upsert({
        'id': snapshot.id,
        'war_id': snapshot.warId,
        'player_id': snapshot.playerId,
        'baseline_army': snapshot.baselineArmy,
        'army_lost': snapshot.armyLost,
        'army_healed': snapshot.armyHealed,
        'army_added': snapshot.armyAdded,
        'recorded_at': snapshot.recordedAt.toUtc().toIso8601String(),
        'is_verified': snapshot.isVerified,
      });
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل رفع اللقطة (${snapshot.id}): $e');
      rethrow;
    }
  }

  // ==========================================
  // دوال التحويل بين JSON السحابي ونماذج الدومين
  // ==========================================

  WarEntity _mapRowToWarEntity(Map<String, dynamic> row) {
    WarType warType = WarType.speedupsOnly;
    try {
      warType = WarType.values.byName(
        row['war_type'] as String? ?? 'speedupsOnly',
      );
    } catch (_) {}

    WarStatus status = WarStatus.upcoming;
    final rawStatus = row['status'] as String?;
    if (rawStatus != null && rawStatus.isNotEmpty) {
      status = WarStatus.values.firstWhere(
        (e) => e.name == rawStatus,
        orElse: () => (row['is_frozen'] == true)
            ? WarStatus.finished
            : WarStatus.upcoming,
      );
    } else if (row['is_frozen'] == true) {
      status = WarStatus.finished;
    }

    EntryMode entryMode = EntryMode.afterInterval;
    try {
      entryMode = EntryMode.values.byName(
        row['entry_mode'] as String? ?? 'afterInterval',
      );
    } catch (_) {}

    WarCategory category = WarCategory.kingdomWar;
    try {
      category = WarCategory.values.byName(
        row['category'] as String? ?? 'kingdomWar',
      );
    } catch (_) {}

    WarSubmissionFrequency submissionFrequency =
        WarSubmissionFrequency.perInterval;
    try {
      submissionFrequency = WarSubmissionFrequency.values.byName(
        row['submission_frequency'] as String? ?? 'perInterval',
      );
    } catch (_) {}

    final requiredFields =
        (row['required_fields'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const ['army_lost', 'army_healed', 'speedups'];
    final optionalFields =
        (row['optional_fields'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const ['army_added', 'coins', 'resources'];

    final createdAt = row['created_at'] != null
        ? DateTime.parse(row['created_at'] as String).toUtc()
        : DateTime.now().toUtc();
    final updatedAt = row['updated_at'] != null
        ? DateTime.parse(row['updated_at'] as String).toUtc()
        : createdAt;

    return WarEntity(
      id: row['id'] as String,
      kingdomId: row['kingdom_id'] as String?,
      kingdomNumber: row['kingdom_number'] != null
          ? (row['kingdom_number'] as num).toInt()
          : null,
      title: row['title'] as String? ?? 'معركة',
      category: category,
      warType: warType,
      status: status,
      opponentKingdomNumber: (row['opponent_kingdom'] as num?)?.toInt() ?? 0,
      startTime: DateTime.parse(row['start_time'] as String).toUtc(),
      endTime: row['end_time'] != null
          ? DateTime.parse(row['end_time'] as String).toUtc()
          : null,
      entryMode: entryMode,
      baselineArmyTotal: row['baseline_army_total'] != null
          ? (row['baseline_army_total'] as num).toInt()
          : null,
      coordinatorId: row['coordinator_id'] as String? ?? 'coordinator_admin',
      templateId: row['template_id'] as String?,
      durationHours: (row['duration_hours'] as num?)?.toInt() ?? 2,
      updateCount: (row['update_count'] as num?)?.toInt() ?? 4,
      graceMinutes: (row['grace_minutes'] as num?)?.toInt() ?? 10,
      coordinatorInstructions: row['coordinator_instructions'] as String? ?? '',
      createdAt: createdAt,
      updatedAt: updatedAt,
      version: (row['version'] as num?)?.toInt() ?? 1,
      requiredFields: requiredFields,
      optionalFields: optionalFields,
      submissionFrequency: submissionFrequency,
      isSettled: row['is_settled'] as bool? ?? false,
      settlementId: row['settlement_id'] as String?,
      settledAt: row['settled_at'] != null
          ? DateTime.parse(row['settled_at'] as String).toUtc()
          : null,
      settledBy: row['settled_by'] as String?,
      lifecycleStage: WarLifecycleStageExt.fromApiKey(
        row['lifecycle_stage']?.toString(),
        fallbackStatus: status,
        isSettled: row['is_settled'] as bool? ?? false,
      ),
      entryFieldDefinitions:
          (row['entry_field_definitions'] as List<dynamic>?)
              ?.whereType<Map>()
              .map(
                (e) => TableFieldDefinition.fromMap(
                  Map<String, dynamic>.from(e),
                ),
              )
              .toList() ??
          const [],
      requiredInputsSpec: row['required_inputs_spec'] is Map
          ? Map<String, dynamic>.from(row['required_inputs_spec'] as Map)
          : const {},
      approvedBy: row['approved_by']?.toString(),
      approvedAt: row['approved_at'] != null
          ? DateTime.tryParse(row['approved_at'].toString())?.toUtc()
          : null,
      publishedAt: row['published_at'] != null
          ? DateTime.tryParse(row['published_at'].toString())?.toUtc()
          : null,
    );
  }

  WarInterval _mapRowToWarInterval(Map<String, dynamic> row) {
    return WarInterval(
      id: row['id'] as String,
      warId: row['war_id'] as String,
      intervalNumber: (row['interval_number'] as num).toInt(),
      openTime: DateTime.parse(row['open_time'] as String).toUtc(),
      closeTime: DateTime.parse(row['close_time'] as String).toUtc(),
      graceCloseTime: DateTime.parse(row['grace_close_time'] as String).toUtc(),
      manualStatus: row['manual_status'] as String?,
      closedBy: row['closed_by'] as String?,
      closedAt: row['closed_at'] != null
          ? DateTime.parse(row['closed_at'] as String).toUtc()
          : null,
    );
  }

  WarParticipant _mapRowToWarParticipant(Map<String, dynamic> row) {
    return WarParticipant(
      id: row['id'] as String,
      warId: row['war_id'] as String,
      playerId: row['player_id'] as String,
      playerName: row['player_name'] as String? ?? '',
      baselineArmy: (row['baseline_army'] as num?)?.toInt() ?? 0,
      participationBudgetPct:
          (row['participation_budget_pct'] as num?)?.toDouble() ?? 100.0,
      lockedBaselineSpeedups:
          (row['locked_baseline_speedups'] as num?)?.toDouble() ?? 0.0,
      lockedBaselineCoins:
          (row['locked_baseline_coins'] as num?)?.toDouble() ?? 0.0,
      lockedBaselineResources:
          (row['locked_baseline_resources'] as num?)?.toDouble() ?? 0.0,
      isExternal: row['is_external'] as bool? ?? false,
      coordinatorNotes: row['coordinator_notes'] as String? ?? '',
    );
  }

  WarEntry _mapRowToWarEntry(Map<String, dynamic> row) {
    EntrySource source = EntrySource.onTime;
    try {
      source = EntrySource.values.byName(
        row['entry_source'] as String? ?? 'onTime',
      );
    } catch (_) {}

    final recordedAt = DateTime.parse(row['recorded_at'] as String).toUtc();
    final updatedAt = row['updated_at'] != null
        ? DateTime.parse(row['updated_at'] as String).toUtc()
        : recordedAt;

    final isApproved =
        row['is_approved'] as bool? ??
        (row['sync_status'] == 'authoritativeApproved');
    final approvedBy = row['approved_by'] as String?;
    final approvedAt = row['approved_at'] != null
        ? DateTime.parse(row['approved_at'] as String).toUtc()
        : null;
    final revisionVersion = (row['version'] as num?)?.toInt() ?? 1;

    EntrySyncStatus syncStatus = EntrySyncStatus.synced;
    if (isApproved) {
      syncStatus = EntrySyncStatus.authoritativeApproved;
    } else if (row['sync_status'] != null) {
      try {
        syncStatus = EntrySyncStatus.values.byName(
          row['sync_status'] as String,
        );
      } catch (_) {}
    }

    EntryReviewStatus reviewStatus = isApproved
        ? EntryReviewStatus.approved
        : EntryReviewStatus.submitted;
    if (row['review_status'] != null) {
      try {
        reviewStatus = EntryReviewStatus.values.byName(
          row['review_status'] as String,
        );
      } catch (_) {}
    }

    return WarEntry(
      id: row['id'] as String,
      warId: row['war_id'] as String,
      intervalId: row['interval_id'] as String,
      segmentId: row['segment_id'] as String?,
      playerId: row['player_id'] as String,
      intervalNumber: (row['interval_number'] as num).toInt(),
      recordedAt: recordedAt,
      entrySource: source,
      armyLost: (row['army_lost'] as num?)?.toInt() ?? 0,
      armyHealed: (row['army_healed'] as num?)?.toInt() ?? 0,
      armyAdded: (row['army_added'] as num?)?.toInt() ?? 0,
      speedupsUsed: (row['speedups_used'] as num?)?.toDouble() ?? 0.0,
      coinsUsed: (row['coins_used'] as num?)?.toDouble() ?? 0.0,
      resourcesUsed: (row['resources_used'] as num?)?.toDouble() ?? 0.0,
      overrideReason: row['override_reason'] as String?,
      coordinatorId: row['coordinator_id'] as String?,
      updatedAt: updatedAt,
      syncStatus: syncStatus,
      reviewStatus: reviewStatus,
      rejectionReason: row['rejection_reason'] as String?,
      rejectedBy: row['rejected_by'] as String?,
      rejectedAt: row['rejected_at'] != null
          ? DateTime.parse(row['rejected_at'] as String).toUtc()
          : null,
      idempotencyKey: row['idempotency_key'] as String?,
      enteredOnBehalf: row['entered_on_behalf'] as bool? ?? false,
      enteredByUserId: row['entered_by_user_id'] as String?,
      kingdomId: row['kingdom_id'] as String?,
      kingdomNumber: (row['kingdom_number'] as num?)?.toInt(),
      conflictLog: row['conflict_log'] as Map<String, dynamic>?,
      isApproved: isApproved,
      approvedBy: approvedBy,
      approvedAt: approvedAt,
      revisionVersion: revisionVersion,
      customFieldValues: row['custom_field_values'] is Map
          ? Map<String, dynamic>.from(row['custom_field_values'] as Map)
          : const {},
    );
  }

  WarOpponentKingdom _mapRowToWarOpponent(Map<String, dynamic> row) {
    MarchStatus status = MarchStatus.idle;
    try {
      status = MarchStatus.values.byName(
        row['march_status'] as String? ?? 'idle',
      );
    } catch (_) {}

    return WarOpponentKingdom(
      id: row['id'] as String,
      warId: row['war_id'] as String,
      kingdomNumber: (row['kingdom_number'] as num).toInt(),
      leaderName: row['leader_name'] as String? ?? '',
      allianceTag: row['alliance_tag'] as String?,
      initialTraits: OpponentTraits.fromMap(
        row['initial_traits'] as Map<String, dynamic>? ?? {},
      ),
      currentTraits: OpponentTraits.fromMap(
        row['current_traits'] as Map<String, dynamic>? ?? {},
      ),
      marchStatus: status,
      marchDurationSeconds: (row['march_duration_seconds'] as num?)?.toInt(),
      marchStartTime: row['march_start_time'] != null
          ? DateTime.parse(row['march_start_time'] as String).toUtc()
          : null,
      marchArrivalTime: row['march_arrival_time'] != null
          ? DateTime.parse(row['march_arrival_time'] as String).toUtc()
          : null,
      coordinatorNotes: row['coordinator_notes'] as String? ?? '',
    );
  }

  WarSnapshot _mapRowToWarSnapshot(Map<String, dynamic> row) {
    return WarSnapshot(
      id: row['id'] as String,
      warId: row['war_id'] as String,
      playerId: row['player_id'] as String,
      baselineArmy: (row['baseline_army'] as num?)?.toInt() ?? 0,
      armyLost: (row['army_lost'] as num?)?.toInt() ?? 0,
      armyHealed: (row['army_healed'] as num?)?.toInt() ?? 0,
      armyAdded: (row['army_added'] as num?)?.toInt() ?? 0,
      recordedAt: DateTime.parse(row['recorded_at'] as String).toUtc(),
      isVerified: row['is_verified'] as bool? ?? false,
    );
  }

  // ==========================================
  // 7. الأهداف والمباني التكتيكية (War Objectives)
  // ==========================================

  Future<List<WarBuildingObjective>> fetchObjectives(String warId) async {
    try {
      final response = await _client
          .from('war_objectives')
          .select()
          .eq('war_id', warId);
      final List<dynamic> rows = response as List<dynamic>;
      return rows
          .map((r) => _mapRowToWarObjective(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل جلب أهداف المعركة ($warId): $e');
      rethrow;
    }
  }

  Future<void> upsertObjective(WarBuildingObjective objective) async {
    try {
      await _client.from('war_objectives').upsert({
        'id': objective.id,
        'war_id': objective.warId,
        'name': objective.name,
        'type': objective.type.name,
        'role': objective.role.name,
        'status': objective.status.name,
        'assigned_coordinator_id': objective.assignedCoordinatorId,
        'assigned_coordinator_name': objective.assignedCoordinatorName,
        'target_kingdom_number': objective.targetKingdomNumber,
        'instructions': objective.instructions,
        'created_at': objective.createdAt.toUtc().toIso8601String(),
        'updated_at': objective.updatedAt?.toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل رفع الهدف (${objective.id}): $e');
      rethrow;
    }
  }

  Future<void> deleteObjective(String objectiveId) async {
    try {
      await _client.from('war_objectives').delete().eq('id', objectiveId);
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل حذف الهدف ($objectiveId): $e');
      rethrow;
    }
  }

  // ==========================================
  // 8. تعيينات اللاعبين للأهداف (Objective Assignments)
  // ==========================================

  Future<List<PlayerObjectiveAssignment>> fetchAssignments(String warId) async {
    try {
      final response = await _client
          .from('war_objective_assignments')
          .select()
          .eq('war_id', warId);
      final List<dynamic> rows = response as List<dynamic>;
      return rows
          .map((r) => _mapRowToWarAssignment(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل جلب تعيينات المعركة ($warId): $e');
      rethrow;
    }
  }

  Future<void> upsertAssignment(PlayerObjectiveAssignment assignment) async {
    try {
      await _client.from('war_objective_assignments').upsert({
        'id': assignment.id,
        'war_id': assignment.warId,
        'objective_id': assignment.objectiveId,
        'player_id': assignment.playerId,
        'player_name': assignment.playerName,
        'player_group': assignment.playerGroup,
        'assigned_role': assignment.assignedRole.name,
        'assigned_at': assignment.assignedAt.toUtc().toIso8601String(),
        'assigned_by': assignment.assignedBy,
        'is_active': assignment.isActive,
        'reassigned_at': assignment.reassignedAt?.toUtc().toIso8601String(),
        'reassignment_reason': assignment.reassignmentReason,
      });
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل رفع التعيين (${assignment.id}): $e');
      rethrow;
    }
  }

  WarBuildingObjective _mapRowToWarObjective(Map<String, dynamic> row) {
    ObjectiveType type = ObjectiveType.custom;
    try {
      type = ObjectiveType.values.byName(row['type'] as String? ?? 'custom');
    } catch (_) {}

    ObjectiveRole role = ObjectiveRole.attack;
    try {
      role = ObjectiveRole.values.byName(row['role'] as String? ?? 'attack');
    } catch (_) {}

    ObjectiveStatus status = ObjectiveStatus.idle;
    try {
      status = ObjectiveStatus.values.byName(
        row['status'] as String? ?? 'idle',
      );
    } catch (_) {}

    return WarBuildingObjective(
      id: row['id'] as String,
      warId: row['war_id'] as String,
      name: row['name'] as String? ?? '',
      type: type,
      role: role,
      status: status,
      assignedCoordinatorId: row['assigned_coordinator_id'] as String?,
      assignedCoordinatorName: row['assigned_coordinator_name'] as String?,
      targetKingdomNumber: (row['target_kingdom_number'] as num?)?.toInt(),
      instructions: row['instructions'] as String? ?? '',
      createdAt: DateTime.parse(row['created_at'] as String).toUtc(),
      updatedAt: row['updated_at'] != null
          ? DateTime.parse(row['updated_at'] as String).toUtc()
          : null,
    );
  }

  PlayerObjectiveAssignment _mapRowToWarAssignment(Map<String, dynamic> row) {
    ObjectiveRole role = ObjectiveRole.attack;
    try {
      role = ObjectiveRole.values.byName(
        row['assigned_role'] as String? ?? 'attack',
      );
    } catch (_) {}

    return PlayerObjectiveAssignment(
      id: row['id'] as String,
      warId: row['war_id'] as String,
      objectiveId: row['objective_id'] as String,
      playerId: row['player_id'] as String,
      playerName: row['player_name'] as String? ?? '',
      playerGroup: row['player_group'] as String?,
      assignedRole: role,
      assignedAt: DateTime.parse(row['assigned_at'] as String).toUtc(),
      assignedBy: row['assigned_by'] as String? ?? '',
      isActive: row['is_active'] as bool? ?? true,
      reassignedAt: row['reassigned_at'] != null
          ? DateTime.parse(row['reassigned_at'] as String).toUtc()
          : null,
      reassignmentReason: row['reassignment_reason'] as String?,
    );
  }

  // ==========================================
  // 9. تسويات الحرب وسجل التدقيق (Settlements & Audit Logs)
  // ==========================================

  Future<void> upsertSettlement(WarSettlementRecord record) async {
    try {
      await _client.from('war_settlements').upsert({
        'war_id': record.warId,
        'settlement_id': record.id,
        'settled_by': record.settledBy,
        'settled_at': record.settledAt.toUtc().toIso8601String(),
        'total_speedup_hours': record.totalSpeedupHours,
        'total_resources_millions': record.totalResourcesMillions,
        'participant_details': record.participantDetails
            .map((d) => d.toMap())
            .toList(),
        'notes': record.notes,
      });
    } catch (e) {
      debugPrint(
        '⚠️ [SupabaseWarRepo] فشل رفع إيصال تسوية الحرب (${record.warId}): $e',
      );
      rethrow;
    }
  }

  Future<void> insertAuditLog(CoordinatorAuditLog log) async {
    try {
      await _client.from('coordinator_audit_logs').upsert({
        'id': log.id,
        'war_id': log.warId,
        'actor_id': log.coordinatorId,
        'actor_role': 'coordinator',
        'action': log.action,
        'details':
            '${log.fieldChanged}: ${log.oldValue} -> ${log.newValue} (${log.reason})',
        'created_at': log.timestamp.toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('⚠️ [SupabaseWarRepo] فشل رفع سجل التدقيق (${log.id}): $e');
    }
  }
}
