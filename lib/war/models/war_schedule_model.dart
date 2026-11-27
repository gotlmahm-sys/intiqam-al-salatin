/// KingdomWarSchedule — نموذج جدول مواعيد حروب الممالك
///
/// يُنفّذ متطلب:
/// "3. جدول مواعيد حروب الممالك
/// نفّذ المتبقي من جدول مواعيد الحروب الدورية والمتباينة.
/// - راجع أنواع الحروب وآلية جدولة الأحداث الموجودة.
/// - افصل بين تعريف الجدول ومواعيد الحروب الفعلية عند الحاجة.
/// - حافظ على التوقيت المعتمد في النظام، وهو GMT في التخزين، مع العرض حسب توقيت المستخدم.
/// - تحقق من تداخل المواعيد والتكرار والعرض الزمني."
library;

import 'dart:convert';

import 'package:flutter/material.dart';

import 'war_models.dart';

/// أنماط تكرار مواعيد الحروب
enum WarRecurrence {
  weekly, // أسبوعي (نفس اليوم من كل أسبوع)
  biweekly, // كل أسبوعين
  monthly, // شهري
  oneTime, // موعد استثنائي لمرة واحدة
}

extension WarRecurrenceExt on WarRecurrence {
  String get label {
    switch (this) {
      case WarRecurrence.weekly:
        return 'أسبوعي';
      case WarRecurrence.biweekly:
        return 'كل أسبوعين';
      case WarRecurrence.monthly:
        return 'شهري';
      case WarRecurrence.oneTime:
        return 'مرة واحدة';
    }
  }
}

/// نموذج جدول مواعيد الحرب لمملكة معينة
class KingdomWarSchedule {
  final String id;
  final String kingdomId;
  final String title;
  final WarType warType;
  final WarRecurrence recurrence;

  /// اليوم من الأسبوع: 1 = الإثنين، 5 = الجمعة، 6 = السبت، 7 = الأحد (معيار DateTime)
  final int dayOfWeek;

  /// ساعة البداية بتوقيت GMT / UTC الصارم (0 إلى 23)
  final int startHourUtc;

  /// دقيقة البداية بتوقيت GMT / UTC الصارم (0 إلى 59)
  final int startMinuteUtc;

  /// مدة الحرب بالساعات
  final int durationHours;

  /// هل الجدول مفعل حالياً؟
  final bool isActive;

  /// ملاحظات تكتيكية للمملكة
  final String notes;

  /// تاريخ ووقت إنشاء الجدول
  final DateTime createdAt;

  /// تاريخ ووقت آخر تعديل
  final DateTime updatedAt;

  const KingdomWarSchedule({
    required this.id,
    required this.kingdomId,
    required this.title,
    this.warType = WarType.speedupsOnly,
    this.recurrence = WarRecurrence.weekly,
    this.dayOfWeek = 6, // السبت افتراضياً
    this.startHourUtc = 18, // 18:00 GMT
    this.startMinuteUtc = 0,
    this.durationHours = 2,
    this.isActive = true,
    this.notes = '',
    required this.createdAt,
    required this.updatedAt,
  });

  /// اسم اليوم بالعربية
  String get dayNameArabic {
    switch (dayOfWeek) {
      case DateTime.monday:
        return 'الإثنين';
      case DateTime.tuesday:
        return 'الثلاثاء';
      case DateTime.wednesday:
        return 'الأربعاء';
      case DateTime.thursday:
        return 'الخميس';
      case DateTime.friday:
        return 'الجمعة';
      case DateTime.saturday:
        return 'السبت';
      case DateTime.sunday:
        return 'الأحد';
      default:
        return 'يوم $dayOfWeek';
    }
  }

  /// الوقت المنسق المخزن بتوقيت GMT / UTC (دائماً GMT للتخزين المركزي)
  String get formattedUtcTime {
    final h = startHourUtc.toString().padLeft(2, '0');
    final m = startMinuteUtc.toString().padLeft(2, '0');
    return '$h:$m GMT';
  }

  /// وقت البداية بتوقيت جهاز المستخدم المحلي
  TimeOfDay get localStartTime {
    final now = DateTime.now().toUtc();
    final utcTime = DateTime.utc(
      now.year,
      now.month,
      now.day,
      startHourUtc,
      startMinuteUtc,
    );
    final local = utcTime.toLocal();
    return TimeOfDay(hour: local.hour, minute: local.minute);
  }

  /// نص وقت البداية بتوقيت المستخدم المحلي
  String get formattedLocalTime {
    final local = localStartTime;
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m (توقيت محلي)';
  }

  /// تاريخ الموعد القادم بالـ UTC
  DateTime nextOccurrenceUtc({DateTime? after}) {
    final base = (after ?? DateTime.now()).toUtc();
    DateTime candidate = DateTime.utc(
      base.year,
      base.month,
      base.day,
      startHourUtc,
      startMinuteUtc,
    );

    // البحث عن اليوم المناسب في الأسبوع
    int daysToAdd = (dayOfWeek - candidate.weekday) % 7;
    if (daysToAdd < 0) daysToAdd += 7;
    candidate = candidate.add(Duration(days: daysToAdd));

    // إذا كان الموعد اليوم ولكنه قد فات بالفعل، أضف دورة التكرار
    if (candidate.isBefore(base)) {
      final stepDays = recurrence == WarRecurrence.biweekly ? 14 : 7;
      candidate = candidate.add(Duration(days: stepDays));
    }

    return candidate;
  }

  /// فحص تداخل المواعيد مع جدول حرب آخر (Clash / Conflict Detection)
  /// يعيد true إذا كان هناك تداخل زمني بين فترتي الحربين في نفس اليوم
  bool hasClashWith(KingdomWarSchedule other) {
    if (!isActive || !other.isActive) return false;
    if (id == other.id) return false; // نفس الموعد
    if (dayOfWeek != other.dayOfWeek) return false; // أيام مختلفة

    // تحويل البداية والنهاية إلى دقائق من بداية اليوم GMT
    final myStartMin = (startHourUtc * 60) + startMinuteUtc;
    final myEndMin = myStartMin + (durationHours * 60);

    final otherStartMin = (other.startHourUtc * 60) + other.startMinuteUtc;
    final otherEndMin = otherStartMin + (other.durationHours * 60);

    // التحقق من التقاطع الزمني
    return myStartMin < otherEndMin && otherStartMin < myEndMin;
  }

  KingdomWarSchedule copyWith({
    String? id,
    String? kingdomId,
    String? title,
    WarType? warType,
    WarRecurrence? recurrence,
    int? dayOfWeek,
    int? startHourUtc,
    int? startMinuteUtc,
    int? durationHours,
    bool? isActive,
    String? notes,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return KingdomWarSchedule(
      id: id ?? this.id,
      kingdomId: kingdomId ?? this.kingdomId,
      title: title ?? this.title,
      warType: warType ?? this.warType,
      recurrence: recurrence ?? this.recurrence,
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      startHourUtc: startHourUtc ?? this.startHourUtc,
      startMinuteUtc: startMinuteUtc ?? this.startMinuteUtc,
      durationHours: durationHours ?? this.durationHours,
      isActive: isActive ?? this.isActive,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'kingdom_id': kingdomId,
    'title': title,
    'war_type': warType.name,
    'recurrence': recurrence.name,
    'day_of_week': dayOfWeek,
    'start_hour_utc': startHourUtc,
    'start_minute_utc': startMinuteUtc,
    'duration_hours': durationHours,
    'is_active': isActive,
    'notes': notes,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
  };

  factory KingdomWarSchedule.fromMap(Map<String, dynamic> map) {
    return KingdomWarSchedule(
      id: map['id']?.toString() ?? '',
      kingdomId: map['kingdom_id']?.toString() ?? '',
      title: map['title']?.toString() ?? 'جدول موعد حرب',
      warType: WarType.values.firstWhere(
        (e) => e.name == map['war_type'],
        orElse: () => WarType.speedupsOnly,
      ),
      recurrence: WarRecurrence.values.firstWhere(
        (e) => e.name == map['recurrence'],
        orElse: () => WarRecurrence.weekly,
      ),
      dayOfWeek: (map['day_of_week'] as num?)?.toInt() ?? 6,
      startHourUtc: (map['start_hour_utc'] as num?)?.toInt() ?? 18,
      startMinuteUtc: (map['start_minute_utc'] as num?)?.toInt() ?? 0,
      durationHours: (map['duration_hours'] as num?)?.toInt() ?? 2,
      isActive: map['is_active'] as bool? ?? true,
      notes: map['notes']?.toString() ?? '',
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString())?.toUtc() ??
                DateTime.now().toUtc()
          : DateTime.now().toUtc(),
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'].toString())?.toUtc() ??
                DateTime.now().toUtc()
          : DateTime.now().toUtc(),
    );
  }

  String toJson() => jsonEncode(toMap());
  factory KingdomWarSchedule.fromJson(String source) =>
      KingdomWarSchedule.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
