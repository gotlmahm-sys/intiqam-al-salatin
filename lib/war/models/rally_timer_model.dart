/// RallyTimerModel — نموذج عداد الحشد التنازلي
///
/// يُنفّذ متطلب:
/// "ميزة الحشد يضع المنسق مده معينه للحشد سواء 5 دقايق او دقيقه او دقيقتين"
/// "يتم تقليل هذه المدة تدريجيا بدقائق الثواني حتى تصل لنقطة الصفر"
/// "ممكن تحديد وقت معين غير هذه المدة المحددة مثال إذا اخترنا أن مدة الحشد من الحين 3 دقائق وعشرين ثانية"
/// "يتم ظهور + أو ناقص بين الرقم ويفيد بزيادة أو نقصان الثواني المختارة"
/// "عند الوصول وقت معين من الصفر يحدد المنسق مثلا عند وصول مثلا 10 ثواني يتغير لونها للون الأحمر"
library;

import 'package:flutter/material.dart';

/// حالات العداد التنازلي
enum RallyTimerState {
  idle,       // لا يعمل بعد
  running,    // يعمل ويعدّ تنازلياً
  warning,    // اقترب من الصفر (يحدد المنسق العتبة)
  expired,    // وصل للصفر
  renewed,    // تم التجديد للدورة التالية
}

/// تصنيفات ومباني الحرب التكتيكية المعتمدة
class RallyTacticalClassification {
  // أدوار القصور التكتيكية
  static const String attackPalace = 'قصر هجوم';
  static const String defensePalace = 'قصر دفاع';
  static const List<String> castleRoles = [attackPalace, defensePalace];

  // المباني الحربية الرسمية
  static const String lighthouse = 'المنارة';
  static const String throne = 'العرش';
  static const String lion = 'الأسد';
  static const String eagle = 'النسر';
  static const List<String> officialBuildings = [lighthouse, throne, lion, eagle];
}

/// نموذج بيانات عداد حشد واحد (لاعب واحد)
class RallyTimer {
  /// معرف اللاعب الخارجي / الخصم
  final String playerId;

  /// اسم اللاعب كما يظهر في الواجهة
  final String playerName;

  /// التصنيف (صف أول، صف ثاني، ...)
  final String? classification;

  /// تصنيف القصر التكتيكي (قصر هجوم، قصر دفاع)
  final String? castleRole;

  /// المدة الافتراضية للحشد بالثواني (يحددها المنسق)
  final int defaultDurationSeconds;

  /// الوقت المتبقي الحالي بالثواني
  int remainingSeconds;

  /// حالة العداد
  RallyTimerState state;

  /// عتبة التحذير بالثواني (عند الوصول إليها يتغير اللون)
  final int warningThresholdSeconds;

  /// معدل التعديل بالثواني عند الضغط على + أو -
  int adjustmentStep;

  /// هل العداد منتهٍ ويُعيد العد للدورة التالية؟
  bool isAutoRenewing;

  /// المبنى الذي يُهاجم عليه هذا اللاعب (المنارة، العرش، الأسد، النسر، أو دفاع/هجوم)
  String? assignedBuilding;

  /// وقت آخر تحديث (لحساب الانجراف عند استعادة البيانات)
  DateTime? lastUpdatedAt;

  RallyTimer({
    required this.playerId,
    required this.playerName,
    this.classification,
    this.castleRole,
    required this.defaultDurationSeconds,
    required this.warningThresholdSeconds,
    this.adjustmentStep = 1,
    this.isAutoRenewing = false,
    this.assignedBuilding,
  })  : remainingSeconds = defaultDurationSeconds,
        state = RallyTimerState.idle,
        lastUpdatedAt = DateTime.now().toUtc();

  /// هل الوقت أقل من عتبة التحذير؟
  bool get isInWarningZone => remainingSeconds <= warningThresholdSeconds && remainingSeconds > 0;

  /// هل الوقت انتهى؟
  bool get isExpired => remainingSeconds <= 0;

  /// الوقت المتبقي كنص منسّق "دق:ثا"
  String get formattedTime {
    final abs = remainingSeconds.abs();
    final minutes = abs ~/ 60;
    final seconds = abs % 60;
    final sign = remainingSeconds < 0 ? '-' : '';
    return '$sign${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  /// لون العداد حسب الحالة
  Color get timerColor {
    if (isExpired || state == RallyTimerState.expired) return Colors.red.shade700;
    if (isInWarningZone || state == RallyTimerState.warning) return Colors.orange.shade700;
    if (state == RallyTimerState.renewed) return Colors.blue.shade600;
    return Colors.green.shade700;
  }

  /// يُقلّل الوقت بمقدار ثانية واحدة (يُستدعى كل ثانية من Timer)
  void tick() {
    if (state == RallyTimerState.idle) return;

    remainingSeconds--;
    lastUpdatedAt = DateTime.now().toUtc();

    if (remainingSeconds <= 0) {
      if (isAutoRenewing) {
        // تجديد تلقائي — يُضاف 5 دقائق افتراضياً للدورة التالية
        remainingSeconds = defaultDurationSeconds;
        state = RallyTimerState.renewed;
      } else {
        state = RallyTimerState.expired;
      }
    } else if (remainingSeconds <= warningThresholdSeconds) {
      state = RallyTimerState.warning;
    } else {
      state = RallyTimerState.running;
    }
  }

  /// يضيف أو يطرح ثواني (الضغط على + أو -)
  void adjustSeconds(int delta) {
    remainingSeconds = (remainingSeconds + delta).clamp(-9999, 99999);
    lastUpdatedAt = DateTime.now().toUtc();

    // تحديث الحالة بعد التعديل
    if (remainingSeconds <= 0 && !isAutoRenewing) {
      state = RallyTimerState.expired;
    } else if (remainingSeconds <= warningThresholdSeconds) {
      state = RallyTimerState.warning;
    } else if (state != RallyTimerState.idle) {
      state = RallyTimerState.running;
    }
  }

  /// يبدأ العداد من الوقت المحدد
  void start({int? customSeconds}) {
    remainingSeconds = customSeconds ?? defaultDurationSeconds;
    state = RallyTimerState.running;
    lastUpdatedAt = DateTime.now().toUtc();
  }

  /// إيقاف مؤقت
  void pause() {
    state = RallyTimerState.idle;
  }

  /// إعادة تعيين للمدة الافتراضية
  void reset() {
    remainingSeconds = defaultDurationSeconds;
    state = RallyTimerState.idle;
    lastUpdatedAt = DateTime.now().toUtc();
  }

  /// تحويل لخريطة للتخزين المحلي
  Map<String, dynamic> toJson() => {
        'playerId': playerId,
        'playerName': playerName,
        'classification': classification,
        'castleRole': castleRole,
        'defaultDurationSeconds': defaultDurationSeconds,
        'remainingSeconds': remainingSeconds,
        'state': state.name,
        'warningThresholdSeconds': warningThresholdSeconds,
        'adjustmentStep': adjustmentStep,
        'isAutoRenewing': isAutoRenewing,
        'assignedBuilding': assignedBuilding,
        'lastUpdatedAt': lastUpdatedAt?.toIso8601String(),
      };

  /// استعادة من خريطة محفوظة مع تصحيح الانجراف الزمني
  factory RallyTimer.fromJson(Map<String, dynamic> json) {
    final timer = RallyTimer(
      playerId: json['playerId'] as String,
      playerName: json['playerName'] as String,
      classification: json['classification'] as String?,
      castleRole: json['castleRole'] as String?,
      defaultDurationSeconds: json['defaultDurationSeconds'] as int,
      warningThresholdSeconds: json['warningThresholdSeconds'] as int? ?? 10,
      adjustmentStep: json['adjustmentStep'] as int? ?? 1,
      isAutoRenewing: json['isAutoRenewing'] as bool? ?? false,
      assignedBuilding: json['assignedBuilding'] as String?,
    );

    timer.remainingSeconds = json['remainingSeconds'] as int;
    timer.state = RallyTimerState.values.firstWhere(
      (s) => s.name == json['state'],
      orElse: () => RallyTimerState.idle,
    );

    // تصحيح الانجراف الزمني: إذا كان العداد يعمل وتوقف التطبيق
    if (timer.state == RallyTimerState.running ||
        timer.state == RallyTimerState.warning) {
      final lastUpdatedStr = json['lastUpdatedAt'] as String?;
      if (lastUpdatedStr != null) {
        final lastUpdated = DateTime.tryParse(lastUpdatedStr);
        if (lastUpdated != null) {
          final elapsed = DateTime.now().toUtc().difference(lastUpdated).inSeconds;
          timer.remainingSeconds -= elapsed;

          if (timer.remainingSeconds <= 0 && !timer.isAutoRenewing) {
            timer.state = RallyTimerState.expired;
          } else if (timer.remainingSeconds <= timer.warningThresholdSeconds) {
            timer.state = RallyTimerState.warning;
          }
        }
      }
    }

    timer.lastUpdatedAt = DateTime.now().toUtc();
    return timer;
  }

  @override
  String toString() =>
      'RallyTimer($playerName: $formattedTime [${state.name}])';
}

/// إعدادات العداد التنازلي على مستوى الحرب كاملاً (يحددها المنسق)
class RallyTimerSettings {
  /// المدة الافتراضية لجميع الحشود بالثواني
  final int defaultDurationSeconds;

  /// عتبة التحذير بالثواني (عند الوصول إليها يتغير اللون للأحمر)
  final int warningThresholdSeconds;

  /// معدل التعديل الافتراضي بالثواني
  final int defaultAdjustmentStep;

  /// هل يتجدد الحشد تلقائياً بعد انتهاء المدة؟
  final bool autoRenew;

  /// ترتيب العرض: تصاعدي (الأقل وقتاً أولاً) أو تنازلي
  final bool sortAscending;

  const RallyTimerSettings({
    this.defaultDurationSeconds = 300, // 5 دقائق
    this.warningThresholdSeconds = 10, // 10 ثواني
    this.defaultAdjustmentStep = 1,
    this.autoRenew = false,
    this.sortAscending = true,
  });

  RallyTimerSettings copyWith({
    int? defaultDurationSeconds,
    int? warningThresholdSeconds,
    int? defaultAdjustmentStep,
    bool? autoRenew,
    bool? sortAscending,
  }) =>
      RallyTimerSettings(
        defaultDurationSeconds: defaultDurationSeconds ?? this.defaultDurationSeconds,
        warningThresholdSeconds: warningThresholdSeconds ?? this.warningThresholdSeconds,
        defaultAdjustmentStep: defaultAdjustmentStep ?? this.defaultAdjustmentStep,
        autoRenew: autoRenew ?? this.autoRenew,
        sortAscending: sortAscending ?? this.sortAscending,
      );

  Map<String, dynamic> toJson() => {
        'defaultDurationSeconds': defaultDurationSeconds,
        'warningThresholdSeconds': warningThresholdSeconds,
        'defaultAdjustmentStep': defaultAdjustmentStep,
        'autoRenew': autoRenew,
        'sortAscending': sortAscending,
      };

  factory RallyTimerSettings.fromJson(Map<String, dynamic> json) =>
      RallyTimerSettings(
        defaultDurationSeconds: json['defaultDurationSeconds'] as int? ?? 300,
        warningThresholdSeconds: json['warningThresholdSeconds'] as int? ?? 10,
        defaultAdjustmentStep: json['defaultAdjustmentStep'] as int? ?? 1,
        autoRenew: json['autoRenew'] as bool? ?? false,
        sortAscending: json['sortAscending'] as bool? ?? true,
      );
}
