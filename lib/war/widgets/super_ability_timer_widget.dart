/// SuperAbilityTimerWidget — ويدجت عداد تفعيل السوبر
///
/// يُتتبع ساعة كاملة من لحظة تفعيل السوبر لكل لاعب
/// مع عرض ما تبقى للانتهاء وتمييز الحالة بالألوان
library;

import 'dart:async';

import 'package:flutter/material.dart';

/// حالة سوبر اللاعب
enum SuperAbilityState {
  inactive, // لم يُفعَّل بعد
  active, // نشط (60 دقيقة تعدّ)
  cooldown, // فترة الانتظار (بعد انتهاء الساعة)
  depleted, // انتهت خصائصه
}

/// بيانات سوبر لاعب واحد
class SuperAbilityEntry {
  final String playerId;
  final String playerName;
  final int
  initialAttributes; // عدد الخصائص الابتدائي (عادة 5 مشاه + 5 رماه + 5 فرسان)
  int remainingAttributes; // الخصائص المتبقية
  SuperAbilityState state;
  DateTime? activatedAt; // وقت تفعيل السوبر (UTC)

  static const int superDurationSeconds = 3600; // ساعة كاملة

  SuperAbilityEntry({
    required this.playerId,
    required this.playerName,
    this.initialAttributes = 15,
  }) : remainingAttributes = 15,
       state = SuperAbilityState.inactive;

  /// يُفعّل السوبر الآن
  void activate() {
    activatedAt = DateTime.now().toUtc();
    state = SuperAbilityState.active;
  }

  /// الثواني المتبقية لانتهاء السوبر
  int get remainingSeconds {
    if (state != SuperAbilityState.active || activatedAt == null) return 0;
    final elapsed = DateTime.now().toUtc().difference(activatedAt!).inSeconds;
    return (superDurationSeconds - elapsed).clamp(0, superDurationSeconds);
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

  /// يُقلّل عدد الخصائص المستخدمة
  void useAttribute(int count) {
    remainingAttributes = (remainingAttributes - count).clamp(
      0,
      initialAttributes,
    );
    if (remainingAttributes <= 0) {
      state = SuperAbilityState.depleted;
    }
  }
}

/// ويدجت يعرض سوبر لاعب واحد مع عداد تنازلي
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
          // تحديث الحالة إذا انتهى السوبر
          if (widget.entry.isExpired) {
            widget.entry.state = SuperAbilityState.cooldown;
          }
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
        return const Color(0xFF00E5FF);
      case SuperAbilityState.depleted:
        return Colors.red;
      case SuperAbilityState.cooldown:
        return Colors.orange;
      case SuperAbilityState.inactive:
        return Colors.white38;
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2035),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _stateColor.withAlpha(128)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // اسم اللاعب والحالة
          Row(
            children: [
              Icon(Icons.electric_bolt, color: _stateColor, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  entry.playerName,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _buildStateBadge(entry.state),
            ],
          ),

          const SizedBox(height: 8),

          // العداد التنازلي + الخصائص
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // العداد
              if (entry.state == SuperAbilityState.active) ...[
                Text(
                  entry.formattedRemaining,
                  style: TextStyle(
                    color: _stateColor,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
              ] else ...[
                Text(
                  entry.state == SuperAbilityState.inactive
                      ? 'لم يُفعَّل'
                      : 'انتهى',
                  style: TextStyle(color: _stateColor, fontSize: 14),
                ),
              ],

              // الخصائص المتبقية
              Row(
                children: [
                  const Icon(Icons.star, color: Colors.amber, size: 14),
                  const SizedBox(width: 4),
                  Text(
                    '${entry.remainingAttributes}/${entry.initialAttributes}',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ],
          ),

          // زر التفعيل (للمنسق فقط)
          if (widget.canEdit && entry.state == SuperAbilityState.inactive) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00E5FF),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                ),
                onPressed: () {
                  setState(() => entry.activate());
                  widget.onActivate?.call();
                },
                child: const Text(
                  'تفعيل السوبر',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStateBadge(SuperAbilityState state) {
    String label;
    Color bgColor;

    switch (state) {
      case SuperAbilityState.active:
        label = 'نشط';
        bgColor = const Color(0xFF00E5FF);
        break;
      case SuperAbilityState.depleted:
        label = 'منتهي';
        bgColor = Colors.red;
        break;
      case SuperAbilityState.cooldown:
        label = 'انتهى';
        bgColor = Colors.orange;
        break;
      case SuperAbilityState.inactive:
        label = 'غير مفعل';
        bgColor = Colors.white24;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor.withAlpha(51),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: bgColor.withAlpha(128)),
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
