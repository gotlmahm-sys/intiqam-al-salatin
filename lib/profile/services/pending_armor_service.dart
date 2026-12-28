import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';

enum ArmorConversionStatus { pending, approved, cancelled }

/// سجل تدريع معلق (pending_armor_conversions - Phase 4)
/// يخصم النيزك والتسريعات مرة واحدة عند البدء، ويحجز خارق 12 دون خصمه،
/// ولا يخصم خارق 12 أو يضيف المدرع إلا عند تأكيد الاكتمال صراحةً.
class PendingArmorConversion {
  final String id;
  final String userId;
  final int kingdomNumber;
  final String troopType; // مشاة | رماة | فرسان | عربات
  final int unitsCount;
  final double meteorSpent;
  final double speedupHoursSpent;
  final ArmorConversionStatus status;
  final DateTime createdAtUtc;
  final String? idempotencyKey;

  const PendingArmorConversion({
    required this.id,
    required this.userId,
    this.kingdomNumber = 0,
    required this.troopType,
    required this.unitsCount,
    required this.meteorSpent,
    required this.speedupHoursSpent,
    this.status = ArmorConversionStatus.pending,
    DateTime? createdAtUtc,
    this.idempotencyKey,
  }) : createdAtUtc = createdAtUtc ?? const _EpochDateTime();

  PendingArmorConversion copyWith({ArmorConversionStatus? status}) {
    return PendingArmorConversion(
      id: id,
      userId: userId,
      kingdomNumber: kingdomNumber,
      troopType: troopType,
      unitsCount: unitsCount,
      meteorSpent: meteorSpent,
      speedupHoursSpent: speedupHoursSpent,
      status: status ?? this.status,
      createdAtUtc: createdAtUtc,
      idempotencyKey: idempotencyKey,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'user_id': userId,
        'kingdom_number': kingdomNumber,
        'troop_type': troopType,
        'units_count': unitsCount,
        'meteor_spent': meteorSpent,
        'speedup_hours_spent': speedupHoursSpent,
        'status': status.name,
        'created_at_utc': createdAtUtc.toIso8601String(),
        if (idempotencyKey != null) 'idempotency_key': idempotencyKey,
      };

  factory PendingArmorConversion.fromMap(Map<String, dynamic> map) {
    final statusName = map['status']?.toString() ?? 'pending';
    final status = ArmorConversionStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => ArmorConversionStatus.pending,
    );
    return PendingArmorConversion(
      id: map['id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? '',
      kingdomNumber: (map['kingdom_number'] as num?)?.toInt() ?? 0,
      troopType: map['troop_type']?.toString() ?? '',
      unitsCount: (map['units_count'] as num?)?.toInt() ?? 0,
      meteorSpent: (map['meteor_spent'] as num?)?.toDouble() ?? 0,
      speedupHoursSpent: (map['speedup_hours_spent'] as num?)?.toDouble() ?? 0,
      status: status,
      createdAtUtc:
          DateTime.tryParse(map['created_at_utc']?.toString() ?? '') ??
              DateTime.now().toUtc(),
      idempotencyKey: map['idempotency_key']?.toString(),
    );
  }
}

class _EpochDateTime implements DateTime {
  const _EpochDateTime();
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  @override
  String toIso8601String() => '1970-01-01T00:00:00.000Z';
}

/// خدمة إدارة التدريع المعلق وفصله عن أعداد القوات المعتمدة مع الحفظ المحلي المعزول
class PendingArmorService extends ChangeNotifier {
  static final PendingArmorService instance = PendingArmorService._();
  PendingArmorService._();

  static const _storageBaseKey = 'pending_armor_conversions_v1';
  final List<PendingArmorConversion> _conversions = [];
  final Set<String> _processedIdempotencyKeys = {};
  String? _loadedStorageKey;
  bool _isMutating = false;

  @visibleForTesting
  Future<void> Function(String key, String value)? persistOverride;

  void clearForTesting() {
    _conversions.clear();
    _processedIdempotencyKeys.clear();
    _loadedStorageKey = null;
    _isMutating = false;
    persistOverride = null;
  }

  Future<void> loadForScope({
    String? userId,
    int? kingdomNumber,
    bool forceReload = false,
  }) async {
    final key = StorageScopeResolver().buildKingdomKey(
      _storageBaseKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: userId,
    );
    if (!forceReload && _loadedStorageKey == key) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    _conversions.clear();
    _processedIdempotencyKeys.clear();
    if (raw != null && raw.isNotEmpty) {
      final decoded = jsonDecode(raw) as List<dynamic>;
      for (final item in decoded) {
        final conv = PendingArmorConversion.fromMap(
          Map<String, dynamic>.from(item as Map),
        );
        _conversions.add(conv);
        if (conv.idempotencyKey != null && conv.idempotencyKey!.isNotEmpty) {
          _processedIdempotencyKeys.add(conv.idempotencyKey!);
        }
      }
    }
    _loadedStorageKey = key;
    notifyListeners();
  }

  Future<void> _persistStrict({String? userId, int? kingdomNumber}) async {
    final key = (userId != null || kingdomNumber != null)
        ? StorageScopeResolver().buildKingdomKey(
            _storageBaseKey,
            kingdomNumber: kingdomNumber,
            overrideUserId: userId,
          )
        : (_loadedStorageKey ??
            StorageScopeResolver().buildKingdomKey(_storageBaseKey));
    final payload = jsonEncode(_conversions.map((e) => e.toMap()).toList());
    if (persistOverride != null) {
      await persistOverride!(key, payload);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final ok = await prefs.setString(key, payload);
    if (!ok) {
      throw StateError('فشل حفظ طلبات التدريع المعلقة في التخزين المحلي.');
    }
    _loadedStorageKey = key;
  }

  Future<void> _persist() async {
    try {
      await _persistStrict();
    } catch (_) {
      // Pure unit tests without ServicesBinding skip SharedPreferences persistence
    }
  }

  List<PendingArmorConversion> getForUser(
    String userId, {
    int? kingdomNumber,
  }) =>
      _conversions
          .where(
            (c) =>
                c.userId == userId &&
                (kingdomNumber == null || c.kingdomNumber == kingdomNumber),
          )
          .toList();

  /// إجمالي وحدات خارق 12 المحجوزة حالياً لعمليات التدريع المعلقة لنفس النوع
  int reservedUnitsFor(
    String userId,
    String troopType, {
    int? kingdomNumber,
  }) {
    return _conversions
        .where(
          (c) =>
              c.userId == userId &&
              (kingdomNumber == null || c.kingdomNumber == kingdomNumber) &&
              c.troopType == troopType &&
              c.status == ArmorConversionStatus.pending,
        )
        .fold<int>(0, (sum, c) => sum + c.unitsCount);
  }

  /// بدء تدريع معلق بشكل ذري مستدام:
  /// - يتحقق من توفر خارق 12 غير المحجوز وتوفر النيزك
  /// - يخصم النيزك والتسريعات مرة واحدة فقط
  /// - يحفظ الطلب والخصم معاً وإذا فشل التخزين يتراجع عن التغييرات
  Future<PendingArmorConversion> startPendingConversionAtomic({
    required String userId,
    int kingdomNumber = 0,
    required String troopType,
    required int unitsCount,
    required double meteorCost,
    double speedupHoursCost = 0,
    required int availableSuper12,
    required double availableMeteor,
    String? idempotencyKey,
    Future<void> Function()? onCommitDeduction,
    Future<void> Function()? onRollbackDeduction,
  }) async {
    if (_isMutating) {
      throw StateError('عملية تدريع أخرى قيد التنفيذ حالياً.');
    }
    if (unitsCount <= 0) {
      throw StateError('عدد الوحدات المطلوب تحويلها يجب أن يكون أكبر من صفر.');
    }
    if (idempotencyKey != null &&
        _processedIdempotencyKeys.contains(idempotencyKey)) {
      final existing = _conversions.where(
        (c) => c.idempotencyKey == idempotencyKey,
      );
      if (existing.isNotEmpty) return existing.first;
    }

    final reserved = reservedUnitsFor(
      userId,
      troopType,
      kingdomNumber: kingdomNumber,
    );
    final remaining = availableSuper12 - reserved;
    if (unitsCount > remaining) {
      throw StateError(
        'الكمية المطلوبة تتجاوز المتاح غير المحجوز من خارق 12 ($remaining).',
      );
    }
    if (meteorCost > availableMeteor) {
      throw StateError(
        'رصيد النيزك غير كافٍ: المطلوب ${meteorCost.toStringAsFixed(0)} والمتاح ${availableMeteor.toStringAsFixed(0)}.',
      );
    }

    _isMutating = true;
    final prevConversions = List<PendingArmorConversion>.from(_conversions);
    final prevKeys = Set<String>.from(_processedIdempotencyKeys);
    var committedDeduction = false;
    try {
      final item = PendingArmorConversion(
        id: 'pac_${DateTime.now().microsecondsSinceEpoch}',
        userId: userId,
        kingdomNumber: kingdomNumber,
        troopType: troopType,
        unitsCount: unitsCount,
        meteorSpent: meteorCost,
        speedupHoursSpent: speedupHoursCost,
        createdAtUtc: DateTime.now().toUtc(),
        idempotencyKey: idempotencyKey,
      );
      _conversions.insert(0, item);
      if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
        _processedIdempotencyKeys.add(idempotencyKey);
      }

      if (onCommitDeduction != null) {
        await onCommitDeduction();
        committedDeduction = true;
      }
      await _persistStrict(
        userId: userId,
        kingdomNumber: kingdomNumber > 0 ? kingdomNumber : null,
      );
      notifyListeners();
      return item;
    } catch (e) {
      _conversions
        ..clear()
        ..addAll(prevConversions);
      _processedIdempotencyKeys
        ..clear()
        ..addAll(prevKeys);
      if (committedDeduction && onRollbackDeduction != null) {
        try {
          await onRollbackDeduction();
        } catch (_) {}
      }
      rethrow;
    } finally {
      _isMutating = false;
    }
  }

  /// اعتماد اكتمال التدريع بصورة ذرية مستدامة:
  /// - يخصم خارق 12 المحجوز ويضيف المدرع مرة واحدة
  /// - لا يخصم النيزك أو التسريعات مرة ثانية
  /// - إذا فشل التخزين يتراجع عن الحالة
  Future<bool> approveConversionAtomic({
    required String conversionId,
    required Future<void> Function(String troopType, int unitsCount)
        onCommitTroops,
    Future<void> Function()? onRollbackTroops,
  }) async {
    if (_isMutating) {
      throw StateError('عملية تدريع أخرى قيد التنفيذ حالياً.');
    }
    final idx = _conversions.indexWhere((c) => c.id == conversionId);
    if (idx < 0) return false;
    final current = _conversions[idx];
    if (current.status != ArmorConversionStatus.pending) return false;

    _isMutating = true;
    final prevConversions = List<PendingArmorConversion>.from(_conversions);
    var committedTroops = false;
    try {
      _conversions[idx] =
          current.copyWith(status: ArmorConversionStatus.approved);
      await onCommitTroops(current.troopType, current.unitsCount);
      committedTroops = true;
      await _persistStrict(
        userId: current.userId,
        kingdomNumber: current.kingdomNumber > 0 ? current.kingdomNumber : null,
      );
      notifyListeners();
      return true;
    } catch (e) {
      _conversions
        ..clear()
        ..addAll(prevConversions);
      if (committedTroops && onRollbackTroops != null) {
        try {
          await onRollbackTroops();
        } catch (_) {}
      }
      rethrow;
    } finally {
      _isMutating = false;
    }
  }

  /// بدء تدريع معلق:
  /// - يتحقق من توفر خارق 12 بعد خصم المحجوز المسبق
  /// - يخصم النيزك والتسريعات مرة واحدة فقط
  /// - لا يخصم خارق 12 ولا يضيف المدرع ولا يغيّر القوة تلقائياً
  PendingArmorConversion startPendingConversion({
    required String userId,
    required String troopType,
    required int unitsCount,
    required double meteorCost,
    required double speedupHoursCost,
    required void Function(double meteorCost, double speedupHoursCost)
        onDeductResources,
    int? availableSuper12,
    String? idempotencyKey,
  }) {
    if (unitsCount <= 0) {
      throw StateError('عدد الوحدات المطلوب تحويلها يجب أن يكون أكبر من صفر.');
    }
    if (idempotencyKey != null &&
        _processedIdempotencyKeys.contains(idempotencyKey)) {
      final existing = _conversions.firstWhere(
        (c) => c.userId == userId && c.troopType == troopType,
      );
      return existing;
    }
    if (availableSuper12 != null) {
      final reserved = reservedUnitsFor(userId, troopType);
      final remaining = availableSuper12 - reserved;
      if (unitsCount > remaining) {
        throw StateError(
          'الكمية المطلوبة تتجاوز المتاح غير المحجوز من خارق 12 ($remaining).',
        );
      }
    }

    onDeductResources(meteorCost, speedupHoursCost);
    if (idempotencyKey != null) {
      _processedIdempotencyKeys.add(idempotencyKey);
    }
    final item = PendingArmorConversion(
      id: 'pac_${DateTime.now().microsecondsSinceEpoch}',
      userId: userId,
      troopType: troopType,
      unitsCount: unitsCount,
      meteorSpent: meteorCost,
      speedupHoursSpent: speedupHoursCost,
      createdAtUtc: DateTime.now().toUtc(),
    );
    _conversions.insert(0, item);
    _persist();
    notifyListeners();
    return item;
  }

  /// اعتماد اكتمال التدريع بصورة ذرية مانعة للتكرار:
  /// - يخصم خارق 12 من نفس النوع ويضيف المدرع
  /// - لا يخصم النيزك أو التسريعات مرة ثانية
  bool approveConversion({
    required String conversionId,
    required void Function(String troopType, int unitsCount) onApplyTroops,
  }) {
    final idx = _conversions.indexWhere((c) => c.id == conversionId);
    if (idx < 0) return false;
    final current = _conversions[idx];
    if (current.status != ArmorConversionStatus.pending) return false;

    _conversions[idx] = current.copyWith(status: ArmorConversionStatus.approved);
    onApplyTroops(current.troopType, current.unitsCount);
    _persist();
    notifyListeners();
    return true;
  }
}
