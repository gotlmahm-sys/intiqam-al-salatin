import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'storage_scope_resolver.dart';

/// بطاقات قسم الحاسبات القابلة للتخصيص [REQ-53]
class CalculatorsHubCards {
  static const String coordinatorArmy = 'coordinator_army';
  static const String trainingCalc = 'training_calculator';
  static const String healingCalc = 'healing_calculator';
  static const String speedupConverter = 'speedup_converter';
  static const String marchSpeedup = 'march_speedup';
  static const String monsterEnergy = 'monster_energy';
  static const String evolutionCalc = 'evolution_calculator';
  static const String formationAdvisor = 'formation_advisor';

  static const List<String> defaultOrder = [
    coordinatorArmy,
    trainingCalc,
    healingCalc,
    speedupConverter,
    marchSpeedup,
    monsterEnergy,
    evolutionCalc,
    formationAdvisor,
  ];

  static String getCardTitle(String cardId) {
    switch (cardId) {
      case coordinatorArmy:
        return 'متابعة جيوش المملكة (المنسق)';
      case trainingCalc:
        return 'حاسبة ساعات التدريب والتكتيك';
      case healingCalc:
        return 'حاسبة العلاج والمورد الحاكم';
      case speedupConverter:
        return 'محول وموزع التسريعات';
      case marchSpeedup:
        return 'حاسبة تسريعات المسيرة وضغطات 25% و 50%';
      case monsterEnergy:
        return 'حاسبة طاقة الوحوش والجرعات والخبرة';
      case evolutionCalc:
        return 'حاسبة التطور ورفع المستويات وOCR';
      case formationAdvisor:
        return 'مستشار التشكيلات المضادة لقوات الخصم';
      default:
        return cardId;
    }
  }
}

/// خدمة تخصيص وحفظ ترتيب واجهة المستخدم وبطاقات الحاسبات [REQ-53]
class CardOrderService {
  static const String baseKey = 'calculators_card_order_v1';

  final StorageScopeResolver _scopeResolver;
  final SharedPreferences Function()? prefsProvider;

  CardOrderService({StorageScopeResolver? scopeResolver, this.prefsProvider})
    : _scopeResolver = scopeResolver ?? StorageScopeResolver();

  Future<SharedPreferences> _getPrefs() async {
    final provider = prefsProvider;
    if (provider != null) {
      return provider();
    }
    return SharedPreferences.getInstance();
  }

  /// استرجاع الترتيب المخصص للمستخدم الحالي مع الحفاظ على الترتيب الافتراضي للبطاقات الجديدة
  Future<List<String>> getCardOrder({String? overrideUserId}) async {
    final prefs = await _getPrefs();
    final raw = await _scopeResolver.readScopedString(
      prefs,
      baseKey,
      overrideUserId: overrideUserId,
    );

    if (raw == null || raw.isEmpty) {
      return List<String>.from(CalculatorsHubCards.defaultOrder);
    }

    try {
      final decoded = (jsonDecode(raw) as List)
          .map((e) => e.toString())
          .toList();
      // ضمان تضمين أي بطاقات جديدة مضافة للنظام لم تكن موجودة في الترتيب المحفوظ
      for (final defaultCard in CalculatorsHubCards.defaultOrder) {
        if (!decoded.contains(defaultCard)) {
          decoded.add(defaultCard);
        }
      }
      return decoded;
    } catch (_) {
      return List<String>.from(CalculatorsHubCards.defaultOrder);
    }
  }

  /// حفظ ترتيب البطاقات الجديد بنطاق المستخدم
  Future<void> saveCardOrder(
    List<String> order, {
    String? overrideUserId,
  }) async {
    final prefs = await _getPrefs();
    final encoded = jsonEncode(order);
    await _scopeResolver.writeScopedString(
      prefs,
      baseKey,
      encoded,
      overrideUserId: overrideUserId,
    );
  }

  /// استعادة الترتيب الافتراضي
  Future<List<String>> resetToDefault({String? overrideUserId}) async {
    final prefs = await _getPrefs();
    await _scopeResolver.removeScopedKey(
      prefs,
      baseKey,
      overrideUserId: overrideUserId,
    );
    return List<String>.from(CalculatorsHubCards.defaultOrder);
  }
}
