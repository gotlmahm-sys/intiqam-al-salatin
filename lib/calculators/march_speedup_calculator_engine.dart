/// نموذج خطوة تسريع مسيرة
class MarchSpeedupStep {
  final String label;
  final double reductionFactor; // 0.25 for 25%, 0.50 for 50%
  final int beforeSeconds;
  final int afterSeconds;
  final DateTime timestamp;

  const MarchSpeedupStep({
    required this.label,
    required this.reductionFactor,
    required this.beforeSeconds,
    required this.afterSeconds,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() => {
    'label': label,
    'reductionFactor': reductionFactor,
    'beforeSeconds': beforeSeconds,
    'afterSeconds': afterSeconds,
    'timestamp': timestamp.toIso8601String(),
  };
}

/// نتيجة حساب المسيرة
class MarchCalculationResult {
  final int initialSeconds;
  final int currentSeconds;
  final List<MarchSpeedupStep> appliedSteps;
  final DateTime estimatedArrivalUtc;
  final double totalSavedPercent;

  const MarchCalculationResult({
    required this.initialSeconds,
    required this.currentSeconds,
    required this.appliedSteps,
    required this.estimatedArrivalUtc,
    required this.totalSavedPercent,
  });
}

/// نتيجة خطة تسريع المسيرة المثلى (50% فقط، 25% فقط، والمزيج الأفضل 50% ثم 25%)
class MarchSpeedupPlanResult {
  final int initialSeconds;
  final int targetSeconds;
  final int clicks50Only;
  final int finalSeconds50Only;
  final int clicks25Only;
  final int finalSeconds25Only;
  final int mixClicks50;
  final int mixClicks25;
  final int mixFinalSeconds;

  const MarchSpeedupPlanResult({
    required this.initialSeconds,
    required this.targetSeconds,
    required this.clicks50Only,
    required this.finalSeconds50Only,
    required this.clicks25Only,
    required this.finalSeconds25Only,
    required this.mixClicks50,
    required this.mixClicks25,
    required this.mixFinalSeconds,
  });

  int get mixWasteSeconds =>
      targetSeconds >= mixFinalSeconds ? (targetSeconds - mixFinalSeconds) : 0;

  int get mixTotalClicks => mixClicks50 + mixClicks25;
}

/// محرك حساب تسريعات المسيرة والوصول الدقيق
class MarchSpeedupCalculatorEngine {
  /// تطبيق ضغطة تسريع 25% على الثواني المتبقية (CF-02: تقريب لأسفل floor)
  static int apply25PercentBoost(int currentSeconds) {
    if (currentSeconds <= 0) return 0;
    return (currentSeconds * 0.75).floor();
  }

  /// تطبيق ضغطة تسريع 50% على الثواني المتبقية (CF-02: تقريب لأسفل floor)
  static int apply50PercentBoost(int currentSeconds) {
    if (currentSeconds <= 0) return 0;
    return (currentSeconds * 0.50).floor();
  }

  /// حساب وقت الوصول المتوقع بدقة بالثواني
  static DateTime calculateArrivalTime({
    required int secondsRemaining,
    DateTime? fromTimeUtc,
  }) {
    final baseTime = fromTimeUtc ?? DateTime.now().toUtc();
    return baseTime.add(Duration(seconds: secondsRemaining));
  }

  /// حساب خطة تسريع المسيرة للوصول إلى [targetSeconds] أو أقل:
  /// - عدد ضغطات 50% فقط
  /// - عدد ضغطات 25% فقط
  /// - المزيج الأفضل (50% أولاً ثم 25%) بأقل هدر زمني ثم أقل عدد ضغطات
  static MarchSpeedupPlanResult calculateOptimalPlan({
    required int currentSeconds,
    required int targetSeconds,
  }) {
    if (currentSeconds <= 0 || currentSeconds <= targetSeconds) {
      return MarchSpeedupPlanResult(
        initialSeconds: currentSeconds < 0 ? 0 : currentSeconds,
        targetSeconds: targetSeconds < 0 ? 0 : targetSeconds,
        clicks50Only: 0,
        finalSeconds50Only: currentSeconds < 0 ? 0 : currentSeconds,
        clicks25Only: 0,
        finalSeconds25Only: currentSeconds < 0 ? 0 : currentSeconds,
        mixClicks50: 0,
        mixClicks25: 0,
        mixFinalSeconds: currentSeconds < 0 ? 0 : currentSeconds,
      );
    }

    final safeTarget = targetSeconds < 0 ? 0 : targetSeconds;

    // 1) 50% فقط
    var t50 = currentSeconds;
    var c50 = 0;
    while (t50 > safeTarget && t50 > 0) {
      final next = apply50PercentBoost(t50);
      c50++;
      if (next == t50) break;
      t50 = next;
    }

    // 2) 25% فقط
    var t25 = currentSeconds;
    var c25 = 0;
    while (t25 > safeTarget && t25 > 0) {
      final next = apply25PercentBoost(t25);
      c25++;
      if (next == t25) break;
      t25 = next;
    }

    // 3) المزيج الأفضل: k50 من 50% أولاً ثم k25 من 25%
    var best50 = c50;
    var best25 = 0;
    var bestFinal = t50;
    var bestWaste = safeTarget >= bestFinal ? (safeTarget - bestFinal) : (1 << 30);

    var startAfter50 = currentSeconds;
    for (var k50 = 0; k50 <= c50; k50++) {
      var cur = startAfter50;
      var k25 = 0;
      while (cur > safeTarget && cur > 0) {
        final next = apply25PercentBoost(cur);
        k25++;
        if (next == cur) break;
        cur = next;
      }
      if (cur <= safeTarget) {
        final waste = safeTarget - cur;
        final totalClicks = k50 + k25;
        final bestTotal = best50 + best25;
        if (waste < bestWaste || (waste == bestWaste && totalClicks < bestTotal)) {
          bestWaste = waste;
          best50 = k50;
          best25 = k25;
          bestFinal = cur;
        }
      }
      final next50 = apply50PercentBoost(startAfter50);
      if (next50 == startAfter50) break;
      startAfter50 = next50;
    }

    return MarchSpeedupPlanResult(
      initialSeconds: currentSeconds,
      targetSeconds: safeTarget,
      clicks50Only: c50,
      finalSeconds50Only: t50,
      clicks25Only: c25,
      finalSeconds25Only: t25,
      mixClicks50: best50,
      mixClicks25: best25,
      mixFinalSeconds: bestFinal,
    );
  }

  /// تنسيق الثواني إلى صيغة وقت قياسية س:د:ث
  static String formatDuration(int totalSeconds) {
    if (totalSeconds <= 0) return '00:00:00';
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    final hStr = hours.toString().padLeft(2, '0');
    final mStr = minutes.toString().padLeft(2, '0');
    final sStr = seconds.toString().padLeft(2, '0');

    return '$hStr:$mStr:$sStr';
  }

  /// تنسيق عربي مختصر للعرض: إذا كانت الساعات = 0 لا نعرض "0 ساعة"، بل الدقائق والثواني فقط
  static String formatCompactArabic(int totalSeconds) {
    if (totalSeconds <= 0) return '00 د : 00 ث';
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mStr = minutes.toString().padLeft(2, '0');
    final sStr = seconds.toString().padLeft(2, '0');
    if (hours == 0) {
      return '$mStr د : $sStr ث';
    }
    return '$hours س : $mStr د : $sStr ث';
  }
}

enum MarchSpeedupSelectionMode { only50, only25, mix }

enum MarchMixPreference { prefer50, prefer25, balanced }

enum MarchTargetArrivalMode { exact, nearestAbove, nearestBelow }

/// خطوة واحدة في خطة الحساب العكسي
class MarchReverseStep {
  final int stepNumber;
  final int boostPercent; // 50 or 25
  final int beforeSeconds;
  final int afterSeconds;

  const MarchReverseStep({
    required this.stepNumber,
    required this.boostPercent,
    required this.beforeSeconds,
    required this.afterSeconds,
  });

  Map<String, dynamic> toMap() => {
    'step_number': stepNumber,
    'boost_percent': boostPercent,
    'before_seconds': beforeSeconds,
    'after_seconds': afterSeconds,
  };

  factory MarchReverseStep.fromMap(Map<String, dynamic> map) =>
      MarchReverseStep(
        stepNumber: (map['step_number'] as num?)?.toInt() ?? 0,
        boostPercent: (map['boost_percent'] as num?)?.toInt() ?? 50,
        beforeSeconds: (map['before_seconds'] as num?)?.toInt() ?? 0,
        afterSeconds: (map['after_seconds'] as num?)?.toInt() ?? 0,
      );
}

/// نتيجة الحساب العكسي الموحد للمسيرة (مع الانتظار الاختياري في المطابقة التامة فقط)
class MarchReverseSolution {
  final bool found;
  final bool searchBudgetExhausted;
  final int initialSeconds;
  final int targetSeconds;
  final int waitSeconds;
  final int startAfterWaitSeconds;
  final int finalSeconds;
  final int count50;
  final int count25;
  final List<MarchReverseStep> steps;
  final MarchSpeedupSelectionMode selectionMode;
  final MarchMixPreference mixPreference;
  final MarchTargetArrivalMode arrivalMode;
  final String? noteArabic;

  const MarchReverseSolution({
    required this.found,
    this.searchBudgetExhausted = false,
    required this.initialSeconds,
    required this.targetSeconds,
    required this.waitSeconds,
    required this.startAfterWaitSeconds,
    required this.finalSeconds,
    required this.count50,
    required this.count25,
    required this.steps,
    required this.selectionMode,
    required this.mixPreference,
    required this.arrivalMode,
    this.noteArabic,
  });

  int get totalClicks => count50 + count25;
  int get differenceFromTarget => finalSeconds - targetSeconds;
}

class _ReverseSearchNode {
  final int time;
  final int c50;
  final int c25;
  final _ReverseSearchNode? parent;
  final int? lastBoost;

  const _ReverseSearchNode({
    required this.time,
    required this.c50,
    required this.c25,
    this.parent,
    this.lastBoost,
  });

  int get total => c50 + c25;
}

/// محرك البحث العكسي للمسيرة (بدون أوزان عشوائية؛ قواعد ترتيب واضحة وقابلة للاختبار)
class MarchReverseSolver {
  MarchReverseSolver._();

  static const int defaultMaxWaitSeconds = 60;
  static const int hardMaxWaitSeconds = 120;
  static const int maxStatesPerRun = 15000;

  static MarchReverseSolution solve({
    required int currentSeconds,
    required int targetSeconds,
    required MarchSpeedupSelectionMode selectionMode,
    MarchMixPreference mixPreference = MarchMixPreference.balanced,
    required MarchTargetArrivalMode arrivalMode,
    int maxWaitSeconds = defaultMaxWaitSeconds,
  }) {
    final safeCurrent = currentSeconds < 0 ? 0 : currentSeconds;
    final safeTarget = targetSeconds < 0 ? 0 : targetSeconds;

    if (safeCurrent <= safeTarget) {
      if (arrivalMode == MarchTargetArrivalMode.exact &&
          safeCurrent == safeTarget) {
        return MarchReverseSolution(
          found: true,
          initialSeconds: safeCurrent,
          targetSeconds: safeTarget,
          waitSeconds: 0,
          startAfterWaitSeconds: safeCurrent,
          finalSeconds: safeCurrent,
          count50: 0,
          count25: 0,
          steps: const [],
          selectionMode: selectionMode,
          mixPreference: mixPreference,
          arrivalMode: arrivalMode,
        );
      }
      if (arrivalMode != MarchTargetArrivalMode.exact) {
        return MarchReverseSolution(
          found: true,
          initialSeconds: safeCurrent,
          targetSeconds: safeTarget,
          waitSeconds: 0,
          startAfterWaitSeconds: safeCurrent,
          finalSeconds: safeCurrent,
          count50: 0,
          count25: 0,
          steps: const [],
          selectionMode: selectionMode,
          mixPreference: mixPreference,
          arrivalMode: arrivalMode,
        );
      }
    }

    // 1. البحث المباشر دون انتظار (wait = 0)
    final direct = _searchFromStart(
      startSeconds: safeCurrent,
      initialSeconds: safeCurrent,
      targetSeconds: safeTarget,
      waitSeconds: 0,
      selectionMode: selectionMode,
      mixPreference: mixPreference,
      arrivalMode: arrivalMode,
    );

    if (direct.found || arrivalMode != MarchTargetArrivalMode.exact) {
      return direct;
    }

    // 2. في المطابقة التامة فقط: البحث عن انتظار عدد ثوانٍ قبل أول تسريع
    final clampedMaxWait = maxWaitSeconds.clamp(0, hardMaxWaitSeconds);
    var anyBudgetExhausted = direct.searchBudgetExhausted;
    for (var w = 1; w <= clampedMaxWait; w++) {
      final startAt = safeCurrent - w;
      if (startAt < safeTarget) break;
      final candidate = _searchFromStart(
        startSeconds: startAt,
        initialSeconds: safeCurrent,
        targetSeconds: safeTarget,
        waitSeconds: w,
        selectionMode: selectionMode,
        mixPreference: mixPreference,
        arrivalMode: MarchTargetArrivalMode.exact,
      );
      if (candidate.searchBudgetExhausted) {
        anyBudgetExhausted = true;
      }
      if (candidate.found) {
        return candidate;
      }
    }

    return MarchReverseSolution(
      found: false,
      searchBudgetExhausted: anyBudgetExhausted,
      initialSeconds: safeCurrent,
      targetSeconds: safeTarget,
      waitSeconds: 0,
      startAfterWaitSeconds: safeCurrent,
      finalSeconds: safeCurrent,
      count50: 0,
      count25: 0,
      steps: const [],
      selectionMode: selectionMode,
      mixPreference: mixPreference,
      arrivalMode: arrivalMode,
      noteArabic: anyBudgetExhausted
          ? 'توقف البحث عند حد الأمان ($maxStatesPerRun حالة)؛ لم تُثبت المطابقة التامة ضمن هذا النطاق.'
          : 'لم يتم العثور على تسلسل يحقق الوقت المستهدف بالضبط ضمن نطاق الانتظار المحدد ($clampedMaxWait ثانية).',
    );
  }

  static MarchReverseSolution _searchFromStart({
    required int startSeconds,
    required int initialSeconds,
    required int targetSeconds,
    required int waitSeconds,
    required MarchSpeedupSelectionMode selectionMode,
    required MarchMixPreference mixPreference,
    required MarchTargetArrivalMode arrivalMode,
  }) {
    final queue = <_ReverseSearchNode>[
      _ReverseSearchNode(time: startSeconds, c50: 0, c25: 0),
    ];
    final visited = <String>{};
    var qIndex = 0;
    var statesVisited = 0;
    var budgetExhausted = false;

    _ReverseSearchNode? bestNode;

    bool isBetter(_ReverseSearchNode a, _ReverseSearchNode b) {
      if (arrivalMode == MarchTargetArrivalMode.nearestAbove) {
        final da = a.time - targetSeconds;
        final db = b.time - targetSeconds;
        if (da != db) return da < db;
      } else if (arrivalMode == MarchTargetArrivalMode.nearestBelow) {
        final da = targetSeconds - a.time;
        final db = targetSeconds - b.time;
        if (da != db) return da < db;
      }
      if (a.total != b.total) return a.total < b.total;
      switch (mixPreference) {
        case MarchMixPreference.prefer50:
          return a.c50 > b.c50;
        case MarchMixPreference.prefer25:
          return a.c25 > b.c25;
        case MarchMixPreference.balanced:
          return (a.c50 - a.c25).abs() < (b.c50 - b.c25).abs();
      }
    }

    void consider(_ReverseSearchNode node) {
      final matches = switch (arrivalMode) {
        MarchTargetArrivalMode.exact => node.time == targetSeconds,
        MarchTargetArrivalMode.nearestAbove => node.time >= targetSeconds,
        MarchTargetArrivalMode.nearestBelow => node.time <= targetSeconds,
      };
      if (!matches) return;
      if (bestNode == null || isBetter(node, bestNode!)) {
        bestNode = node;
      }
    }

    while (qIndex < queue.length) {
      if (statesVisited >= maxStatesPerRun) {
        budgetExhausted = true;
        break;
      }
      final cur = queue[qIndex++];
      statesVisited++;

      consider(cur);

      // إذا وصلنا إلى أقل من أو يساوي المستهدف، لا حاجة لتسريع إضافي إلا في nearestBelow إذا لم نصل بعد
      if (cur.time <= 0) continue;
      if (cur.time < targetSeconds) continue;
      if (arrivalMode == MarchTargetArrivalMode.exact &&
          cur.time == targetSeconds &&
          bestNode != null) {
        continue;
      }

      final nextBoosts = switch (selectionMode) {
        MarchSpeedupSelectionMode.only50 => const [50],
        MarchSpeedupSelectionMode.only25 => const [25],
        MarchSpeedupSelectionMode.mix => switch (mixPreference) {
          MarchMixPreference.prefer50 => const [50, 25],
          MarchMixPreference.prefer25 => const [25, 50],
          MarchMixPreference.balanced =>
            cur.c50 <= cur.c25 ? const [50, 25] : const [25, 50],
        },
      };

      for (final boost in nextBoosts) {
        final nextTime = boost == 50
            ? MarchSpeedupCalculatorEngine.apply50PercentBoost(cur.time)
            : MarchSpeedupCalculatorEngine.apply25PercentBoost(cur.time);
        if (nextTime == cur.time) continue;

        final nc50 = cur.c50 + (boost == 50 ? 1 : 0);
        final nc25 = cur.c25 + (boost == 25 ? 1 : 0);
        // في وضع المزيج نحتفظ بحالة (الزمن، عدد 50%، عدد 25%) حتى لا يُحذف مسار يحقق تفضيل المستخدم
        final key = selectionMode == MarchSpeedupSelectionMode.mix
            ? '$nextTime:$nc50:$nc25'
            : '$nextTime';
        if (visited.contains(key)) continue;
        visited.add(key);

        queue.add(
          _ReverseSearchNode(
            time: nextTime,
            c50: nc50,
            c25: nc25,
            parent: cur,
            lastBoost: boost,
          ),
        );
      }
    }

    if (bestNode == null) {
      return MarchReverseSolution(
        found: false,
        searchBudgetExhausted: budgetExhausted,
        initialSeconds: initialSeconds,
        targetSeconds: targetSeconds,
        waitSeconds: waitSeconds,
        startAfterWaitSeconds: startSeconds,
        finalSeconds: startSeconds,
        count50: 0,
        count25: 0,
        steps: const [],
        selectionMode: selectionMode,
        mixPreference: mixPreference,
        arrivalMode: arrivalMode,
      );
    }

    final reversedSteps = <MarchReverseStep>[];
    var cursor = bestNode!;
    final chain = <_ReverseSearchNode>[];
    while (cursor.parent != null) {
      chain.add(cursor);
      cursor = cursor.parent!;
    }
    var stepNo = 1;
    for (var i = chain.length - 1; i >= 0; i--) {
      final node = chain[i];
      reversedSteps.add(
        MarchReverseStep(
          stepNumber: stepNo++,
          boostPercent: node.lastBoost ?? 50,
          beforeSeconds: node.parent!.time,
          afterSeconds: node.time,
        ),
      );
    }

    return MarchReverseSolution(
      found: true,
      searchBudgetExhausted: budgetExhausted,
      initialSeconds: initialSeconds,
      targetSeconds: targetSeconds,
      waitSeconds: waitSeconds,
      startAfterWaitSeconds: startSeconds,
      finalSeconds: bestNode!.time,
      count50: bestNode!.c50,
      count25: bestNode!.c25,
      steps: reversedSteps,
      selectionMode: selectionMode,
      mixPreference: mixPreference,
      arrivalMode: arrivalMode,
      noteArabic: waitSeconds > 0
          ? 'يُنصح بالانتظار $waitSeconds ثانية حتى يصل الوقت إلى ${MarchSpeedupCalculatorEngine.formatDuration(startSeconds)} ثم تنفيذ الضغطات.'
          : null,
    );
  }
}
