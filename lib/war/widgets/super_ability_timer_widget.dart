/// SuperAbilityTimerWidget — ويدجت عداد تفعيل السوبر والخاصيات الـ 15 اليومية
///
/// - مدة تفعيل السوبر المعتمدة: ساعة واحدة (3600 ثانية)
/// - دورة التجدد المعتمدة: كل 16 ساعة
/// - الخاصيات اليومية: 15 خاصية (5 مشاة + 5 رماة + 5 فرسان) تتجدد عند 00:00 GMT
/// - منع احتساب نفس الطلب مرتين عبر idempotencyKey
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme.dart';

/// حالة سوبر اللاعب
enum SuperAbilityState {
  inactive, // لم يُفعَّل بعد
  active, // نشط (60 دقيقة تعدّ)
  cooldown, // فترة التجدد (كل 16 ساعة)
  depleted, // انتهت خصائصه
}

/// فئات الخاصيات اليومية الثلاث (5 لكل فئة = 15 يومياً)
enum TraitCategory { infantry, archers, cavalry }

extension TraitCategoryExt on TraitCategory {
  String get label {
    switch (this) {
      case TraitCategory.infantry:
        return 'مشاة';
      case TraitCategory.archers:
        return 'رماة';
      case TraitCategory.cavalry:
        return 'فرسان';
    }
  }
}

class TraitUsageLogEntry {
  final String eventType; // super_activated | super_ended | trait_used | daily_reset
  final TraitCategory? category;
  final int count;
  final DateTime occurredAtUtc;
  final String? idempotencyKey;

  const TraitUsageLogEntry({
    required this.eventType,
    this.category,
    this.count = 0,
    required this.occurredAtUtc,
    this.idempotencyKey,
  });
}

/// بيانات سوبر وخاصيات لاعب واحد
class SuperAbilityEntry {
  final String playerId;
  final String playerName;
  final int initialAttributes; // 15 افتراضياً (5 مشاة + 5 رماة + 5 فرسان)
  int infantryRemaining;
  int archersRemaining;
  int cavalryRemaining;
  SuperAbilityState state;
  DateTime? activatedAt; // وقت تفعيل السوبر (UTC)
  DateTime? endedAt; // وقت انتهاء السوبر (UTC)
  DateTime? nextRegenerationAtUtc; // موعد التجدد القادم (دورة 16 ساعة)
  DateTime lastTraitsResetUtc;

  final Set<String> _processedIdempotencyKeys = {};
  final List<TraitUsageLogEntry> usageLogs = [];

  static const int superDurationSeconds = 3600; // ساعة كاملة
  static const int regenerationCycleHours = 16; // دورة التجدد المعتمدة: كل 16 ساعة
  static const int dailyPerCategoryLimit = 5;

  SuperAbilityEntry({
    required this.playerId,
    required this.playerName,
    this.initialAttributes = 15,
    DateTime? nowUtc,
  }) : infantryRemaining = dailyPerCategoryLimit,
       archersRemaining = dailyPerCategoryLimit,
       cavalryRemaining = dailyPerCategoryLimit,
       state = SuperAbilityState.inactive,
       lastTraitsResetUtc = _utcDayStart((nowUtc ?? DateTime.now()).toUtc());

  static DateTime _utcDayStart(DateTime utc) =>
      DateTime.utc(utc.year, utc.month, utc.day);

  int get remainingAttributes =>
      infantryRemaining + archersRemaining + cavalryRemaining;

  /// يُفعّل السوبر الآن (ساعة واحدة + تسجيل دورة التجدد 16 ساعة)
  void activate({DateTime? nowUtc}) {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    activatedAt = now;
    endedAt = now.add(const Duration(seconds: superDurationSeconds));
    nextRegenerationAtUtc = now.add(
      const Duration(hours: regenerationCycleHours),
    );
    state = SuperAbilityState.active;
    usageLogs.add(
      TraitUsageLogEntry(eventType: 'super_activated', occurredAtUtc: now),
    );
  }

  /// تحديث الحالة تلقائياً مع مرور الوقت (انتهاء الساعة -> cooldown، ثم انتهاء 16 ساعة -> inactive)
  void syncState({DateTime? nowUtc}) {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    resetTraitsIfNewGmtDay(nowUtc: now);

    if (state == SuperAbilityState.active &&
        endedAt != null &&
        !now.isBefore(endedAt!)) {
      state = SuperAbilityState.cooldown;
      usageLogs.add(
        TraitUsageLogEntry(eventType: 'super_ended', occurredAtUtc: endedAt!),
      );
    }
    if (state == SuperAbilityState.cooldown &&
        nextRegenerationAtUtc != null &&
        !now.isBefore(nextRegenerationAtUtc!)) {
      state = SuperAbilityState.inactive;
    }
  }

  /// تجديد الخاصيات الـ 15 تلقائياً عند 00:00 GMT
  bool resetTraitsIfNewGmtDay({DateTime? nowUtc}) {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    final todayStart = _utcDayStart(now);
    if (todayStart.isAfter(lastTraitsResetUtc)) {
      infantryRemaining = dailyPerCategoryLimit;
      archersRemaining = dailyPerCategoryLimit;
      cavalryRemaining = dailyPerCategoryLimit;
      lastTraitsResetUtc = todayStart;
      if (state == SuperAbilityState.depleted) {
        state = SuperAbilityState.inactive;
      }
      usageLogs.add(
        TraitUsageLogEntry(
          eventType: 'daily_reset',
          count: 15,
          occurredAtUtc: now,
        ),
      );
      return true;
    }
    return false;
  }

  /// الثواني المتبقية لانتهاء السوبر
  int get remainingSeconds {
    if (state != SuperAbilityState.active || activatedAt == null) return 0;
    final elapsed = DateTime.now().toUtc().difference(activatedAt!).inSeconds;
    return (superDurationSeconds - elapsed).clamp(0, superDurationSeconds);
  }

  /// الوقت المتبققي لدورة التجدد (16 ساعة)
  Duration regenerationRemainingAt(DateTime nowUtc) {
    if (nextRegenerationAtUtc == null) return Duration.zero;
    final diff = nextRegenerationAtUtc!.difference(nowUtc.toUtc());
    return diff.isNegative ? Duration.zero : diff;
  }

  /// الوقت المتبقي كنص
  String get formattedRemaining {
    final secs = remainingSeconds;
    if (secs <= 0) return '00:00';
    final mins = secs ~/ 60;
    final s = secs % 60;
    return '${mins.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  /// اكتمال السوبر
  bool get isExpired =>
      state == SuperAbilityState.active && remainingSeconds <= 0;

  /// استخدام خاصية بفئة محددة مع منع التكرار عبر idempotencyKey
  bool useTrait({
    required TraitCategory category,
    int count = 1,
    String? idempotencyKey,
    DateTime? nowUtc,
  }) {
    if (count <= 0) return false;
    final now = (nowUtc ?? DateTime.now()).toUtc();
    resetTraitsIfNewGmtDay(nowUtc: now);

    if (idempotencyKey != null &&
        _processedIdempotencyKeys.contains(idempotencyKey)) {
      return false; // منع احتساب نفس الطلب مرتين
    }

    int current;
    switch (category) {
      case TraitCategory.infantry:
        current = infantryRemaining;
      case TraitCategory.archers:
        current = archersRemaining;
      case TraitCategory.cavalry:
        current = cavalryRemaining;
    }
    if (current < count) return false;

    switch (category) {
      case TraitCategory.infantry:
        infantryRemaining -= count;
      case TraitCategory.archers:
        archersRemaining -= count;
      case TraitCategory.cavalry:
        cavalryRemaining -= count;
    }

    if (idempotencyKey != null) {
      _processedIdempotencyKeys.add(idempotencyKey);
    }
    usageLogs.add(
      TraitUsageLogEntry(
        eventType: 'trait_used',
        category: category,
        count: count,
        occurredAtUtc: now,
        idempotencyKey: idempotencyKey,
      ),
    );

    if (remainingAttributes <= 0) {
      state = SuperAbilityState.depleted;
    }
    return true;
  }

  /// واجهة متوافقة مع الاستدعاءات السابقة (تستهلك من الفئات المتاحة بالتسلسل)
  void useAttribute(int count) {
    var rem = count;
    for (final cat in TraitCategory.values) {
      if (rem <= 0) break;
      final avail = switch (cat) {
        TraitCategory.infantry => infantryRemaining,
        TraitCategory.archers => archersRemaining,
        TraitCategory.cavalry => cavalryRemaining,
      };
      if (avail > 0) {
        final take = rem > avail ? avail : rem;
        useTrait(category: cat, count: take);
        rem -= take;
      }
    }
    if (remainingAttributes <= 0) {
      state = SuperAbilityState.depleted;
    }
  }
}

/// ويدجت يعرض سوبر لاعب واحد مع عداد تنازلي وتوزيع الخاصيات الـ 15
class SuperAbilityTimerWidget extends StatefulWidget {
  final SuperAbilityEntry entry;
  final bool canEdit;
  final VoidCallback? onActivate;
  final Function(int)? onUseAttributes;

  const SuperAbilityTimerWidget({
    super.key,
    required this.entry,
    this.canEdit = false,
    this.onActivate,
    this.onUseAttributes,
  });

  @override
  State<SuperAbilityTimerWidget> createState() =>
      _SuperAbilityTimerWidgetState();
}

class _SuperAbilityTimerWidgetState extends State<SuperAbilityTimerWidget> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _startTicker();
  }

  void _startTicker() {
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          widget.entry.syncState();
        });
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Color get _stateColor {
    switch (widget.entry.state) {
      case SuperAbilityState.active:
        return AppColors.lightPrimary;
      case SuperAbilityState.depleted:
        return AppColors.statusDanger;
      case SuperAbilityState.cooldown:
        return AppColors.statusWarning;
      case SuperAbilityState.inactive:
        return AppColors.lightTextSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _stateColor.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.electric_bolt, color: _stateColor, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  entry.playerName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _buildStateBadge(entry.state),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (entry.state == SuperAbilityState.active)
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    entry.formattedRemaining,
                    style: TextStyle(
                      color: _stateColor,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                )
              else
                Text(
                  entry.state == SuperAbilityState.inactive
                      ? 'جاهز للتفعيل (ساعة واحدة)'
                      : entry.state == SuperAbilityState.cooldown
                      ? 'دورة التجدد (16 ساعة)'
                      : 'انتهت الخاصيات',
                  style: TextStyle(color: _stateColor, fontSize: 12),
                ),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  '${entry.remainingAttributes}/${entry.initialAttributes}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _traitChip('مشاة', entry.infantryRemaining),
              _traitChip('رماة', entry.archersRemaining),
              _traitChip('فرسان', entry.cavalryRemaining),
            ],
          ),
          if (widget.canEdit && entry.state == SuperAbilityState.inactive) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.lightPrimary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                ),
                onPressed: () {
                  setState(() => entry.activate());
                  widget.onActivate?.call();
                },
                child: const Text(
                  'تفعيل السوبر',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _traitChip(String label, int remaining) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.lightPrimary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$label: $remaining/5',
        style: const TextStyle(
          fontSize: 11,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  Widget _buildStateBadge(SuperAbilityState state) {
    String label;
    Color bgColor;

    switch (state) {
      case SuperAbilityState.active:
        label = 'نشط';
        bgColor = AppColors.lightPrimary;
      case SuperAbilityState.depleted:
        label = 'مستنفد';
        bgColor = AppColors.statusDanger;
      case SuperAbilityState.cooldown:
        label = 'تجدد (16س)';
        bgColor = AppColors.statusWarning;
      case SuperAbilityState.inactive:
        label = 'غير مفعل';
        bgColor = AppColors.lightTextSecondary;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: bgColor.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: bgColor,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
