import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../models/speedup_consumption_record.dart';

/// واجهة تجريد لمستودع سجل استهلاك التسريعات (REQ-17)
abstract class SpeedupConsumptionRepository {
  /// جلب سجلات الاستهلاك خلال فترة الاحتفاظ المحددة (افتراضياً آخر 90 يوماً)، مرتبة تنازلياً حسب التاريخ
  Future<List<SpeedupConsumptionRecord>> getConsumptionRecords({
    String? userId,
    int? kingdomNumber,
    Duration? retentionPeriod,
  });

  /// إضافة سجل استهلاك تسريع جديد مع التحقق وتطبيق اقتطاع الـ 90 يوماً على السجل التشغيلي
  Future<void> addConsumptionRecord(
    SpeedupConsumptionRecord record, {
    String? userId,
    int? kingdomNumber,
    Duration? retentionPeriod,
  });

  /// حساب إجمالي الساعات المستهلكة خلال آخر 90 يوماً (مع فلترة اختيارية حسب نوع التسريع)
  Future<double> getTotalHoursConsumed({
    String? userId,
    int? kingdomNumber,
    Duration? retentionPeriod,
    String? speedupType,
  });

  /// جلب سجلات استهلاك التسريعات المرتبطة بحرب محددة
  Future<List<SpeedupConsumptionRecord>> getWarConsumptionRecords(
    String warId, {
    String? userId,
    int? kingdomNumber,
  });

  /// اعتماد وتحديث السجلات المرتبطة بحرب بعد اعتمادها نهائياً
  Future<void> markWarRecordsSettled(
    String warId, {
    required String settlementId,
    required DateTime settledAt,
    String? userId,
    int? kingdomNumber,
  });

  /// مسح سجلات الاختبار الخاصة بالنطاق الحالي
  Future<void> clearRecordsForTesting({String? userId, int? kingdomNumber});
}

/// التنفيذ المحلي لمستودع سجل استهلاك التسريعات عبر SharedPreferences المقسم بنطاق الحساب والمملكة
class LocalSpeedupConsumptionRepository
    implements SpeedupConsumptionRepository {
  static const String _baseKey = 'speedup_consumption_v1';
  static const Duration defaultRetention = Duration(days: 90);

  final StorageScopeResolver _scopeResolver;
  final ActiveKingdomService _kingdomService;

  LocalSpeedupConsumptionRepository({
    StorageScopeResolver? scopeResolver,
    String? scopedUserId,
    SupabaseAuthService? authService,
    ActiveKingdomService? kingdomService,
  }) : _kingdomService = kingdomService ?? ActiveKingdomService.instance,
       _scopeResolver =
           scopeResolver ??
           StorageScopeResolver(
             fixedUserId: scopedUserId,
             authService: authService,
           );

  int? _resolveKingdom(int? kingdomNumber) {
    return kingdomNumber ?? _kingdomService.activeKingdomNumber;
  }

  @override
  Future<List<SpeedupConsumptionRecord>> getConsumptionRecords({
    String? userId,
    int? kingdomNumber,
    Duration? retentionPeriod,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = await _scopeResolver.readScopedKingdomString(
      prefs,
      _baseKey,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );

    if (jsonStr == null || jsonStr.trim().isEmpty) {
      return [];
    }

    try {
      final List<dynamic> rawList = json.decode(jsonStr) as List<dynamic>;
      final retention = retentionPeriod ?? defaultRetention;
      final cutoff = DateTime.now().toUtc().subtract(retention);

      final records = rawList
          .map(
            (item) =>
                SpeedupConsumptionRecord.fromMap(item as Map<String, dynamic>),
          )
          .where(
            (record) =>
                record.timestamp.isAfter(cutoff) ||
                record.timestamp.isAtSameMomentAs(cutoff),
          )
          .toList();

      // ترتيب تنازلي: الأحدث أولاً
      records.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return records;
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> addConsumptionRecord(
    SpeedupConsumptionRecord record, {
    String? userId,
    int? kingdomNumber,
    Duration? retentionPeriod,
  }) async {
    if (record.quantity <= 0) {
      throw ArgumentError(
        'الكمية يجب أن تكون أكبر من صفر (القيمة: ${record.quantity})',
      );
    }

    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();

    // جلب السجلات الحالية
    final existingRecords = await getConsumptionRecords(
      userId: userId,
      kingdomNumber: effectiveKingdom,
      retentionPeriod: retentionPeriod,
    );

    // تطبيق الاحتفاظ لمدة 90 يوماً على السجل التشغيلي فقط دون المساس بأي سجلات تدقيق
    final retention = retentionPeriod ?? defaultRetention;
    final cutoff = DateTime.now().toUtc().subtract(retention);

    final prunedRecords = existingRecords
        .where(
          (r) =>
              r.timestamp.isAfter(cutoff) ||
              r.timestamp.isAtSameMomentAs(cutoff),
        )
        .toList();

    // إدراج السجل الجديد في البداية
    prunedRecords.insert(0, record);

    // ترتيب تنازلي
    prunedRecords.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    final serialized = json.encode(
      prunedRecords.map((r) => r.toMap()).toList(),
    );
    await _scopeResolver.writeScopedKingdomString(
      prefs,
      _baseKey,
      serialized,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );
  }

  @override
  Future<double> getTotalHoursConsumed({
    String? userId,
    int? kingdomNumber,
    Duration? retentionPeriod,
    String? speedupType,
  }) async {
    final records = await getConsumptionRecords(
      userId: userId,
      kingdomNumber: kingdomNumber,
      retentionPeriod: retentionPeriod,
    );

    var total = 0.0;
    for (final r in records) {
      if (speedupType == null || r.speedupType == speedupType) {
        total += r.totalHours;
      }
    }
    return total;
  }

  @override
  Future<List<SpeedupConsumptionRecord>> getWarConsumptionRecords(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final all = await getConsumptionRecords(
      userId: userId,
      kingdomNumber: kingdomNumber,
      retentionPeriod: const Duration(days: 365), // استرجاع حتى عام كامل للحروب
    );
    return all.where((r) => r.warId == warId).toList();
  }

  @override
  Future<void> markWarRecordsSettled(
    String warId, {
    required String settlementId,
    required DateTime settledAt,
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = await _scopeResolver.readScopedKingdomString(
      prefs,
      _baseKey,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );
    if (jsonStr == null || jsonStr.trim().isEmpty) return;

    try {
      final List<dynamic> rawList = json.decode(jsonStr) as List<dynamic>;
      final updatedList = rawList.map((item) {
        final record = SpeedupConsumptionRecord.fromMap(
          item as Map<String, dynamic>,
        );
        if (record.warId == warId && !record.isSettled) {
          return record
              .copyWith(
                isSettled: true,
                settlementId: settlementId,
                settledAt: settledAt,
              )
              .toMap();
        }
        return record.toMap();
      }).toList();

      final serialized = json.encode(updatedList);
      await _scopeResolver.writeScopedKingdomString(
        prefs,
        _baseKey,
        serialized,
        kingdomNumber: effectiveKingdom,
        overrideUserId: userId,
      );
    } catch (_) {}
  }

  @override
  Future<void> clearRecordsForTesting({
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    await _scopeResolver.removeScopedKingdomKey(
      prefs,
      _baseKey,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );
  }
}
