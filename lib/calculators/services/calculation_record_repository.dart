import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../models/calculation_record.dart';

/// واجهة تجريد لمستودع سجلات الحسابات (Repository Pattern)
/// تفصل الحفظ المحلي عن الحفظ السحابي تماماً لمنع أي اعتمادية مباشرة
abstract class CalculationRecordRepository {
  Future<List<CalculationRecord>> getRecords({
    String? calculatorType,
    String? userId,
  });
  Future<void> saveRecord(CalculationRecord record, {String? userId});
  Future<void> deleteRecord(
    String id, {
    String? calculatorType,
    String? userId,
  });
  Future<void> clearAll({String? calculatorType, String? userId});
}

/// التنفيذ المحلي الدائم لمستودع السجلات باستخدام SharedPreferences المقسم بالمستخدم
class LocalCalculationRecordRepository implements CalculationRecordRepository {
  static const String _baseKeyPrefix = 'calc_records_';
  static const String _legacyKeyPrefix = 'intiqam_calc_records_';

  final StorageScopeResolver _scopeResolver;

  LocalCalculationRecordRepository({
    StorageScopeResolver? scopeResolver,
    String? scopedUserId,
    SupabaseAuthService? authService,
  }) : _scopeResolver =
           scopeResolver ??
           StorageScopeResolver(
             fixedUserId: scopedUserId,
             authService: authService ?? SupabaseAuthService.instance,
           );

  String _getBaseKey(String? calculatorType) {
    if (calculatorType == null || calculatorType.isEmpty) {
      return '${_baseKeyPrefix}all';
    }
    return '$_baseKeyPrefix$calculatorType';
  }

  String _getLegacyKey(String? calculatorType) {
    if (calculatorType == null || calculatorType.isEmpty) {
      return '${_legacyKeyPrefix}all';
    }
    return '$_legacyKeyPrefix$calculatorType';
  }

  @override
  Future<List<CalculationRecord>> getRecords({
    String? calculatorType,
    String? userId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = _getBaseKey(calculatorType);
    final legacyKey = _getLegacyKey(calculatorType);

    final rawJsonList =
        await _scopeResolver.readScopedStringList(
          prefs,
          baseKey,
          overrideUserId: userId,
          legacyKey: legacyKey,
        ) ??
        [];

    final records = <CalculationRecord>[];
    for (final raw in rawJsonList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        records.add(CalculationRecord.fromMap(map));
      } catch (_) {
        // تجاهل أي سجل تالف دون إيقاف باقي السجلات
      }
    }

    // ترتيب السجلات من الأحدث إلى الأقدم
    records.sort((a, b) => b.calculatedAt.compareTo(a.calculatedAt));
    return records;
  }

  @override
  Future<void> saveRecord(CalculationRecord record, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = _getBaseKey(record.calculatorType);
    final existing = await getRecords(
      calculatorType: record.calculatorType,
      userId: userId,
    );

    // منع التكرار بناءً على الـ ID
    final filtered = existing.where((r) => r.id != record.id).toList();
    filtered.insert(0, record);

    // حفظ حتى 50 سجلاً محلياً بحد أقصى لمنع استهلاك الذاكرة
    final toSave = filtered.take(50).map((r) => jsonEncode(r.toMap())).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      toSave,
      overrideUserId: userId,
    );
  }

  @override
  Future<void> deleteRecord(
    String id, {
    String? calculatorType,
    String? userId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = _getBaseKey(calculatorType);
    final existing = await getRecords(
      calculatorType: calculatorType,
      userId: userId,
    );

    final filtered = existing.where((r) => r.id != id).toList();
    final toSave = filtered.map((r) => jsonEncode(r.toMap())).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      toSave,
      overrideUserId: userId,
    );
  }

  @override
  Future<void> clearAll({String? calculatorType, String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = _getBaseKey(calculatorType);
    await _scopeResolver.removeScopedKey(
      prefs,
      baseKey,
      overrideUserId: userId,
    );
  }
}
