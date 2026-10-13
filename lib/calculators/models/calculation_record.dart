import 'dart:convert';

/// حالة مزامنة سجل الحساب
enum SyncStatus {
  /// مخزن محلياً فقط على الجهاز الحالي
  localOnly,

  /// بانتظار المزامنة عند توفر الاتصال السحابي
  pendingSync,

  /// تم تأكيد الحفظ والمزامنة السحابية بنجاح
  synced,
}

/// نموذج موحد لسجل نتائج الحسابات (CalculationRecord)
/// مصمم وفق مبادئ العزل ونظافة البيانات:
/// - يحمل تاريخ ووقت الحساب بدقة ISO-8601
/// - يحمل إصدار المعادلة المستخدمة
/// - يحمل المدخلات والنتائج بصيغ واضحة
/// - جاهز للمزامنة السحابية لاحقاً دون تعديل الهيكل
class CalculationRecord {
  final String id;
  final String calculatorType; // e.g. "training_calculator"
  final String engineVersion; // e.g. "v1.0.0"
  final DateTime calculatedAt;
  final SyncStatus syncStatus;
  final Map<String, dynamic> inputs;
  final Map<String, dynamic> outputs;
  final String? cloudRecordId; // المعرف السحابي إن وجد بعد المزامنة

  const CalculationRecord({
    required this.id,
    required this.calculatorType,
    required this.engineVersion,
    required this.calculatedAt,
    required this.syncStatus,
    required this.inputs,
    required this.outputs,
    this.cloudRecordId,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'calculator_type': calculatorType,
      'engine_version': engineVersion,
      'calculated_at': calculatedAt.toIso8601String(),
      'sync_status': syncStatus.name,
      'inputs': inputs,
      'outputs': outputs,
      'cloud_record_id': cloudRecordId,
    };
  }

  factory CalculationRecord.fromMap(Map<String, dynamic> map) {
    return CalculationRecord(
      id: map['id'] as String,
      calculatorType:
          map['calculator_type'] as String? ?? 'training_calculator',
      engineVersion: map['engine_version'] as String? ?? 'v1.0.0',
      calculatedAt:
          DateTime.tryParse(map['calculated_at'] as String? ?? '') ??
          DateTime.now(),
      syncStatus: SyncStatus.values.firstWhere(
        (s) => s.name == map['sync_status'],
        orElse: () => SyncStatus.localOnly,
      ),
      inputs: Map<String, dynamic>.from(map['inputs'] as Map? ?? {}),
      outputs: Map<String, dynamic>.from(map['outputs'] as Map? ?? {}),
      cloudRecordId: map['cloud_record_id'] as String?,
    );
  }

  String toJson() => jsonEncode(toMap());

  factory CalculationRecord.fromJson(String source) =>
      CalculationRecord.fromMap(jsonDecode(source) as Map<String, dynamic>);

  CalculationRecord copyWith({
    String? id,
    String? calculatorType,
    String? engineVersion,
    DateTime? calculatedAt,
    SyncStatus? syncStatus,
    Map<String, dynamic>? inputs,
    Map<String, dynamic>? outputs,
    String? cloudRecordId,
  }) {
    return CalculationRecord(
      id: id ?? this.id,
      calculatorType: calculatorType ?? this.calculatorType,
      engineVersion: engineVersion ?? this.engineVersion,
      calculatedAt: calculatedAt ?? this.calculatedAt,
      syncStatus: syncStatus ?? this.syncStatus,
      inputs: inputs ?? this.inputs,
      outputs: outputs ?? this.outputs,
      cloudRecordId: cloudRecordId ?? this.cloudRecordId,
    );
  }
}
