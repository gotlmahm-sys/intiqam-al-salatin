import 'package:flutter/foundation.dart';

/// نوع مسار التطور أو البحث
enum EvolutionType {
  infantryDefense('infantry_defense', 'دفاع المشاة'),
  infantryAttack('infantry_attack', 'هجوم المشاة'),
  cavalryAttack('cavalry_attack', 'هجوم الفرسان'),
  cavalryDefense('cavalry_defense', 'دفاع الفرسان'),
  archersAttack('archers_attack', 'هجوم الرماة'),
  archersDefense('archers_defense', 'دفاع الرماة'),
  siegeEngine('siege_engine', 'عتاد الحصار'),
  militaryHospital('military_hospital', 'السعة الطبية والمشافي');

  final String key;
  final String label;
  const EvolutionType(this.key, this.label);

  static EvolutionType fromKey(String? key) {
    return EvolutionType.values.firstWhere(
      (e) => e.key == key,
      orElse: () => EvolutionType.infantryDefense,
    );
  }
}

/// سجل مرحلة التطور المعتمد في جدول الحسابات
@immutable
class EvolutionStageRecord {
  final String id;
  final EvolutionType evolutionType;
  final int stageLevel;
  final int woodCost;
  final int stoneCost;
  final int ironCost;
  final int goldCost;
  final int timeSeconds;
  final double bonusPercent;
  final bool isVerified;
  final String? verifiedBy;
  final DateTime? verifiedAt;
  final String? sourceImageDescription;

  const EvolutionStageRecord({
    required this.id,
    required this.evolutionType,
    required this.stageLevel,
    this.woodCost = 0,
    this.stoneCost = 0,
    this.ironCost = 0,
    this.goldCost = 0,
    this.timeSeconds = 0,
    this.bonusPercent = 0.0,
    this.isVerified = false,
    this.verifiedBy,
    this.verifiedAt,
    this.sourceImageDescription,
  });

  EvolutionStageRecord copyWith({
    String? id,
    EvolutionType? evolutionType,
    int? stageLevel,
    int? woodCost,
    int? stoneCost,
    int? ironCost,
    int? goldCost,
    int? timeSeconds,
    double? bonusPercent,
    bool? isVerified,
    String? verifiedBy,
    DateTime? verifiedAt,
    String? sourceImageDescription,
  }) {
    return EvolutionStageRecord(
      id: id ?? this.id,
      evolutionType: evolutionType ?? this.evolutionType,
      stageLevel: stageLevel ?? this.stageLevel,
      woodCost: woodCost ?? this.woodCost,
      stoneCost: stoneCost ?? this.stoneCost,
      ironCost: ironCost ?? this.ironCost,
      goldCost: goldCost ?? this.goldCost,
      timeSeconds: timeSeconds ?? this.timeSeconds,
      bonusPercent: bonusPercent ?? this.bonusPercent,
      isVerified: isVerified ?? this.isVerified,
      verifiedBy: verifiedBy ?? this.verifiedBy,
      verifiedAt: verifiedAt ?? this.verifiedAt,
      sourceImageDescription:
          sourceImageDescription ?? this.sourceImageDescription,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'evolution_type': evolutionType.key,
      'stage_level': stageLevel,
      'wood_cost': woodCost,
      'stone_cost': stoneCost,
      'iron_cost': ironCost,
      'gold_cost': goldCost,
      'time_seconds': timeSeconds,
      'bonus_percent': bonusPercent,
      'is_verified': isVerified,
      'verified_by': verifiedBy,
      'verified_at': verifiedAt?.toIso8601String(),
      'source_image_description': sourceImageDescription,
    };
  }

  factory EvolutionStageRecord.fromMap(Map<String, dynamic> map) {
    return EvolutionStageRecord(
      id: map['id']?.toString() ?? '',
      evolutionType: EvolutionType.fromKey(map['evolution_type']?.toString()),
      stageLevel: (map['stage_level'] as num?)?.toInt() ?? 1,
      woodCost: (map['wood_cost'] as num?)?.toInt() ?? 0,
      stoneCost: (map['stone_cost'] as num?)?.toInt() ?? 0,
      ironCost: (map['iron_cost'] as num?)?.toInt() ?? 0,
      goldCost: (map['gold_cost'] as num?)?.toInt() ?? 0,
      timeSeconds: (map['time_seconds'] as num?)?.toInt() ?? 0,
      bonusPercent: (map['bonus_percent'] as num?)?.toDouble() ?? 0.0,
      isVerified: map['is_verified'] == true,
      verifiedBy: map['verified_by']?.toString(),
      verifiedAt: map['verified_at'] != null
          ? DateTime.tryParse(map['verified_at'].toString())
          : null,
      sourceImageDescription: map['source_image_description']?.toString(),
    );
  }
}

/// نتيجة استخراج OCR المرشحة للمراجعة اليدوية بواسطة المالك
class EvolutionExtractionCandidate {
  final EvolutionType evolutionType;
  final int stageLevel;
  final int woodCost;
  final int stoneCost;
  final int ironCost;
  final int goldCost;
  final int timeSeconds;
  final double bonusPercent;
  final double confidence; // 0.0 to 1.0
  final List<String> detectedLabels;
  final String? rawOcrText;

  const EvolutionExtractionCandidate({
    required this.evolutionType,
    required this.stageLevel,
    this.woodCost = 0,
    this.stoneCost = 0,
    this.ironCost = 0,
    this.goldCost = 0,
    this.timeSeconds = 0,
    this.bonusPercent = 0.0,
    this.confidence = 0.85,
    this.detectedLabels = const [],
    this.rawOcrText,
  });

  bool get isHighConfidence => confidence >= 0.80;
}

/// موجه ومحرك استخراج البيانات من الصور (Pluggable OCR Interface)
abstract class EvolutionImageExtractor {
  Future<EvolutionExtractionCandidate> extractFromImage({
    required Uint8List imageBytes,
    required String fileName,
    String? hintDescription,
  });
}
