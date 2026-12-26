import 'package:flutter/foundation.dart';

enum ArmorConversionStatus { pending, approved, cancelled }

/// سجل تدريع معلق (pending_armor_conversions - Phase 4)
/// يخصم النيزك والتسريعات فقط، ولا يعدّل Super12 أو Armored قبل الاعتماد الصريح.
class PendingArmorConversion {
  final String id;
  final String userId;
  final String troopType; // infantry | archers | cavalry | chariots
  final int unitsCount;
  final double meteorSpent;
  final double speedupHoursSpent;
  final ArmorConversionStatus status;

  const PendingArmorConversion({
    required this.id,
    required this.userId,
    required this.troopType,
    required this.unitsCount,
    required this.meteorSpent,
    required this.speedupHoursSpent,
    this.status = ArmorConversionStatus.pending,
  });

  PendingArmorConversion copyWith({ArmorConversionStatus? status}) {
    return PendingArmorConversion(
      id: id,
      userId: userId,
      troopType: troopType,
      unitsCount: unitsCount,
      meteorSpent: meteorSpent,
      speedupHoursSpent: speedupHoursSpent,
      status: status ?? this.status,
    );
  }
}

/// خدمة إدارة التدريع المعلق وفصله عن أعداد القوات المعتمدة (Phase 4)
class PendingArmorService extends ChangeNotifier {
  static final PendingArmorService instance = PendingArmorService._();
  PendingArmorService._();

  final List<PendingArmorConversion> _conversions = [];

  void clearForTesting() {
    _conversions.clear();
  }

  List<PendingArmorConversion> getForUser(String userId) =>
      _conversions.where((c) => c.userId == userId).toList();

  /// بدء تدريع معلق: يخصم النيزك والتسريعات فقط ولا يمس أعداد Super12 / Armored
  PendingArmorConversion startPendingConversion({
    required String userId,
    required String troopType,
    required int unitsCount,
    required double meteorCost,
    required double speedupHoursCost,
    required void Function(double meteorCost, double speedupHoursCost)
    onDeductResources,
  }) {
    onDeductResources(meteorCost, speedupHoursCost);
    final item = PendingArmorConversion(
      id: 'pac_${DateTime.now().microsecondsSinceEpoch}',
      userId: userId,
      troopType: troopType,
      unitsCount: unitsCount,
      meteorSpent: meteorCost,
      speedupHoursSpent: speedupHoursCost,
    );
    _conversions.insert(0, item);
    notifyListeners();
    return item;
  }

  /// اعتماد التدريع: هنا فقط تُنقل الوحدات من Super12 إلى Armored
  void approveConversion({
    required String conversionId,
    required void Function(String troopType, int unitsCount) onApplyTroops,
  }) {
    final idx = _conversions.indexWhere((c) => c.id == conversionId);
    if (idx < 0) return;
    final current = _conversions[idx];
    if (current.status != ArmorConversionStatus.pending) return;

    _conversions[idx] = current.copyWith(status: ArmorConversionStatus.approved);
    onApplyTroops(current.troopType, current.unitsCount);
    notifyListeners();
  }
}
