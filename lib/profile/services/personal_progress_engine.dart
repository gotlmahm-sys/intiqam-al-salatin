import 'player_data_audit_service.dart';

enum PersonalProgressRange { last7Days, last30Days, custom }

/// نتيجة تحليل التطور الشخصي لميزة محددة خلال فترة زمنية (تفصل العام عن الحرب ولا تفترض صفراً عند غياب البداية)
class PersonalProgressSummary {
  final String fieldKey;
  final double? initialKnownValue;
  final double? currentValue;
  final double totalObservedIncreases;
  final double totalObservedDecreases;
  final double? netChange;
  final List<PlayerDataChangeAuditEntry> entriesChronological;
  final bool hasKnownInitialValue;

  const PersonalProgressSummary({
    required this.fieldKey,
    required this.initialKnownValue,
    required this.currentValue,
    required this.totalObservedIncreases,
    required this.totalObservedDecreases,
    required this.netChange,
    required this.entriesChronological,
    required this.hasKnownInitialValue,
  });
}

/// محرك حساب التطور الشخصي من سجل التغييرات المعتمد (Pure Dart)
class PersonalProgressEngine {
  PersonalProgressEngine._();

  static const Map<String, String> trackableFeaturesArabic = {
    'combat_power': 'قوة القتال',
    'total_troops': 'إجمالي الجيش',
    'wheat': 'القمح',
    'wood': 'الخشب',
    'iron': 'الحديد',
    'silver': 'الفضة',
    'crystal': 'البلور',
    'meteor': 'النيزك',
    'elixir': 'الترياق',
    'universal_speedup_hours': 'التسريعات الحرة (ساعات)',
    'training_speedup_hours': 'تسريعات التدريب (ساعات)',
    'healing_speedup_hours': 'تسريعات العلاج (ساعات)',
  };

  /// حساب ملخص التطور من قائمة التغييرات لميزة معينة
  /// مثال: 10000 -> 15000 -> 3000 -> 5000:
  /// البداية: 10000، الحالية: 5000، الزيادات: 7000، الانخفاضات: 12000، الصافي: -5000
  static PersonalProgressSummary compute({
    required String fieldKey,
    required List<PlayerDataChangeAuditEntry> allAuditEntries,
    required DateTime fromUtc,
    required DateTime toUtc,
    bool excludeWarContext = true,
  }) {
    final matching = allAuditEntries.where((e) {
      if (e.fieldKey != fieldKey) return false;
      if (excludeWarContext && e.context == 'war') return false;
      final t = e.editedAtUtc.toUtc();
      return !t.isBefore(fromUtc.toUtc()) && !t.isAfter(toUtc.toUtc());
    }).toList()
      ..sort((a, b) => a.editedAtUtc.compareTo(b.editedAtUtc));

    if (matching.isEmpty) {
      return PersonalProgressSummary(
        fieldKey: fieldKey,
        initialKnownValue: null,
        currentValue: null,
        totalObservedIncreases: 0,
        totalObservedDecreases: 0,
        netChange: null,
        entriesChronological: const [],
        hasKnownInitialValue: false,
      );
    }

    final firstPrev = double.tryParse(matching.first.previousValue ?? '');
    final lastNew = double.tryParse(matching.last.newValue ?? '');

    var increases = 0.0;
    var decreases = 0.0;

    for (final entry in matching) {
      final prev = double.tryParse(entry.previousValue ?? '');
      final next = double.tryParse(entry.newValue ?? '');
      // لا يُحسب الانتقال من Null إلى قيمة رقماً مكتسباً بدون قيمة بداية معروفة
      if (prev == null || next == null) continue;
      final delta = next - prev;
      if (delta > 0) {
        increases += delta;
      } else if (delta < 0) {
        decreases += (-delta);
      }
    }

    final hasInitial = firstPrev != null;
    final net = (firstPrev != null && lastNew != null)
        ? (lastNew - firstPrev)
        : null;

    return PersonalProgressSummary(
      fieldKey: fieldKey,
      initialKnownValue: firstPrev,
      currentValue: lastNew,
      totalObservedIncreases: increases,
      totalObservedDecreases: decreases,
      netChange: net,
      entriesChronological: matching,
      hasKnownInitialValue: hasInitial,
    );
  }
}
