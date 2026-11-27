import 'dart:convert';

/// فئات وأنواع التسريع المعتمدة في اللعبة وسجلات الاستهلاك
class SpeedupConsumptionRecord {
  final String id;
  final String? userId;
  final int? kingdomNumber;
  final String
  speedupType; // 'universal', 'training', 'healing', 'building', 'boxes2h'
  final String tierKey; // 'm1', 'm5', 'm15', 'm30', 'h1', 'h2', 'h8', 'h12', 'h24', 'boxes2h'
  final int minutesPerUnit;
  final int quantity; // يجب أن تكون قيمة موجبة > 0
  final String battleTitle; // اختياري، فارغ افتراضياً
  final DateTime timestamp; // بتوقيت UTC
  final String? notes;
  final String? warId; // معرف الحرب المرتبطة إن وجدت
  final bool isSettled; // هل تم اعتماد وخصم الاستهلاك من المخزون الأساسي
  final String? settlementId; // معرف عملية الاعتماد لمنع التكرار
  final DateTime? settledAt; // توقيت الاعتماد

  SpeedupConsumptionRecord({
    required this.id,
    this.userId,
    this.kingdomNumber,
    required this.speedupType,
    required this.tierKey,
    int? minutesPerUnit,
    required this.quantity,
    this.battleTitle = '',
    DateTime? timestamp,
    this.notes,
    this.warId,
    bool? isSettled,
    this.settlementId,
    this.settledAt,
  }) : minutesPerUnit = minutesPerUnit ?? _resolveMinutesFromTier(tierKey),
       timestamp = timestamp ?? DateTime.now().toUtc(),
       isSettled = isSettled ?? (warId == null) {
    if (quantity <= 0) {
      throw ArgumentError(
        'كمية التسريع المستهلكة يجب أن تكون أكبر من صفر (القيمة المدخلة: $quantity)',
      );
    }
  }

  /// إجمالي الدقائق المستهلكة
  int get totalMinutes => quantity * minutesPerUnit;

  /// إجمالي الساعات المستهلكة
  double get totalHours => totalMinutes / 60.0;

  /// التسمية العربية لنوع التسريع
  String get speedupTypeLabel {
    switch (speedupType) {
      case 'universal':
        return 'تسريع حر';
      case 'training':
        return 'تسريع تدريب';
      case 'healing':
        return 'تسريع علاج';
      case 'building':
        return 'تسريع مباني ومعهد';
      case 'boxes2h':
        return 'صناديق 2س';
      default:
        return speedupType;
    }
  }

  /// التسمية العربية للفئة الزمنية
  String get tierLabel {
    switch (tierKey) {
      case 'm1':
        return '1 دقيقة';
      case 'm5':
        return '5 دقائق';
      case 'm15':
        return '15 دقيقة';
      case 'm30':
        return '30 دقيقة';
      case 'h1':
        return '1 ساعة';
      case 'h2':
        return '2 ساعة';
      case 'h8':
        return '8 ساعات';
      case 'h12':
        return '12 ساعة';
      case 'h24':
        return '24 ساعة';
      case 'boxes2h':
        return 'صندوق 2س (120 د)';
      default:
        return '$minutesPerUnit دقيقة';
    }
  }

  static int _resolveMinutesFromTier(String tierKey) {
    switch (tierKey) {
      case 'm1':
        return 1;
      case 'm5':
        return 5;
      case 'm15':
        return 15;
      case 'm30':
        return 30;
      case 'h1':
        return 60;
      case 'h2':
        return 120;
      case 'h8':
        return 480;
      case 'h12':
        return 720;
      case 'h24':
        return 1440;
      case 'boxes2h':
        return 120;
      default:
        return 60;
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'kingdomNumber': kingdomNumber,
      'speedupType': speedupType,
      'tierKey': tierKey,
      'minutesPerUnit': minutesPerUnit,
      'quantity': quantity,
      'battleTitle': battleTitle,
      'timestamp': timestamp.toUtc().toIso8601String(),
      'notes': notes,
      'warId': warId,
      'isSettled': isSettled,
      'settlementId': settlementId,
      'settledAt': settledAt?.toIso8601String(),
    };
  }

  factory SpeedupConsumptionRecord.fromMap(Map<String, dynamic> map) {
    final rawQty = (map['quantity'] as num?)?.toInt() ?? 0;
    final validQty = rawQty > 0
        ? rawQty
        : 1; // حماية ضد البيانات التالفة القديمة
    final warIdVal = map['warId']?.toString();
    final isSettledVal = map['isSettled'] as bool? ?? (warIdVal == null);
    return SpeedupConsumptionRecord(
      id:
          map['id']?.toString() ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      userId: map['userId']?.toString(),
      kingdomNumber: (map['kingdomNumber'] as num?)?.toInt(),
      speedupType: map['speedupType']?.toString() ?? 'universal',
      tierKey: map['tierKey']?.toString() ?? 'h1',
      minutesPerUnit: (map['minutesPerUnit'] as num?)?.toInt(),
      quantity: validQty,
      battleTitle: map['battleTitle']?.toString() ?? '',
      timestamp: map['timestamp'] != null
          ? DateTime.tryParse(map['timestamp'].toString())?.toUtc() ??
                DateTime.now().toUtc()
          : DateTime.now().toUtc(),
      notes: map['notes']?.toString(),
      warId: warIdVal,
      isSettled: isSettledVal,
      settlementId: map['settlementId']?.toString(),
      settledAt: map['settledAt'] != null
          ? DateTime.tryParse(map['settledAt'].toString())?.toUtc()
          : null,
    );
  }

  String toJson() => json.encode(toMap());

  factory SpeedupConsumptionRecord.fromJson(String source) =>
      SpeedupConsumptionRecord.fromMap(
        json.decode(source) as Map<String, dynamic>,
      );

  SpeedupConsumptionRecord copyWith({
    String? id,
    String? userId,
    int? kingdomNumber,
    String? speedupType,
    String? tierKey,
    int? minutesPerUnit,
    int? quantity,
    String? battleTitle,
    DateTime? timestamp,
    String? notes,
    String? warId,
    bool? isSettled,
    String? settlementId,
    DateTime? settledAt,
  }) {
    return SpeedupConsumptionRecord(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      kingdomNumber: kingdomNumber ?? this.kingdomNumber,
      speedupType: speedupType ?? this.speedupType,
      tierKey: tierKey ?? this.tierKey,
      minutesPerUnit: minutesPerUnit ?? this.minutesPerUnit,
      quantity: quantity ?? this.quantity,
      battleTitle: battleTitle ?? this.battleTitle,
      timestamp: timestamp ?? this.timestamp,
      notes: notes ?? this.notes,
      warId: warId ?? this.warId,
      isSettled: isSettled ?? this.isSettled,
      settlementId: settlementId ?? this.settlementId,
      settledAt: settledAt ?? this.settledAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpeedupConsumptionRecord &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
