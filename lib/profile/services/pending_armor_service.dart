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
  final String troopType; // مشاة | رماة | فرسان | عربات
  final int unitsCount;
  final double meteorSpent;
  final double speedupHoursSpent;
  final ArmorConversionStatus status;
  final DateTime createdAtUtc;

  const PendingArmorConversion({
    required this.id,
    required this.userId,
    required this.troopType,
    required this.unitsCount,
    required this.meteorSpent,
    required this.speedupHoursSpent,
    this.status = ArmorConversionStatus.pending,
    DateTime? createdAtUtc,
  }) : createdAtUtc = createdAtUtc ?? const _EpochDateTime();

  PendingArmorConversion copyWith({ArmorConversionStatus? status}) {
    return PendingArmorConversion(
      id: id,
      userId: userId,
      troopType: troopType,
      unitsCount: unitsCount,
      meteorSpent: meteorSpent,
      speedupHoursSpent: speedupHoursSpent,
      status: status ?? this.status,
      createdAtUtc: createdAtUtc,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'user_id': userId,
        'troop_type': troopType,
        'units_count': unitsCount,
        'meteor_spent': meteorSpent,
        'speedup_hours_spent': speedupHoursSpent,
        'status': status.name,
        'created_at_utc': createdAtUtc.toIso8601String(),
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
      troopType: map['troop_type']?.toString() ?? '',
      unitsCount: (map['units_count'] as num?)?.toInt() ?? 0,
      meteorSpent: (map['meteor_spent'] as num?)?.toDouble() ?? 0,
      speedupHoursSpent: (map['speedup_hours_spent'] as num?)?.toDouble() ?? 0,
      status: status,
      createdAtUtc:
          DateTime.tryParse(map['created_at_utc']?.toString() ?? '') ??
              DateTime.now().toUtc(),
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

  void clearForTesting() {
    _conversions.clear();
    _processedIdempotencyKeys.clear();
    _loadedStorageKey = null;
  }

  Future<void> loadForScope({
    String? userId,
    int? kingdomNumber,
  }) async {
    final key = StorageScopeResolver().buildKingdomKey(
      _storageBaseKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: userId,
    );
    if (_loadedStorageKey == key) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    _conversions.clear();
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        for (final item in decoded) {
          _conversions.add(
            PendingArmorConversion.fromMap(
              Map<String, dynamic>.from(item as Map),
            ),
          );
        }
      } catch (_) {}
    }
    _loadedStorageKey = key;
    notifyListeners();
  }

  Future<void> _persist() async {
    try {
      final key = _loadedStorageKey ??
          StorageScopeResolver().buildKingdomKey(_storageBaseKey);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        key,
        jsonEncode(_conversions.map((e) => e.toMap()).toList()),
      );
    } catch (_) {
      // Pure unit tests without ServicesBinding skip SharedPreferences persistence
    }
  }

  List<PendingArmorConversion> getForUser(String userId) =>
      _conversions.where((c) => c.userId == userId).toList();

  /// إجمالي وحدات خارق 12 المحجوزة حالياً لعمليات التدريع المعلقة لنفس النوع
  int reservedUnitsFor(String userId, String troopType) {
    return _conversions
        .where(
          (c) =>
              c.userId == userId &&
              c.troopType == troopType &&
              c.status == ArmorConversionStatus.pending,
        )
        .fold<int>(0, (sum, c) => sum + c.unitsCount);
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
