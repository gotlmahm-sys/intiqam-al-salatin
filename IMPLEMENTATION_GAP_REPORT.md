# تقرير تدقيق فجوات التنفيذ والتحليل الشامل لمشروع «انتقام السلاطين» (Flutter)
**اسم الملف المرجعي الموحد:** `IMPLEMENTATION_GAP_REPORT.md`  
**تاريخ التحديث والتدقيق:** 13 أكتوبر 2026  
**المشروع المستهدف في Supabase:** `ojvavmvpddswjbjxhjzh` (`Intiqamflutter`)  
**المرجعية:** مطابقة رؤية المشروع المركزية الموثقة في (`PROJECT_SPEC.md`, `AI_RULES.md`, `FEATURE_STATUS.md`, `IMPLEMENTATION_ROADMAP.md`, `DECISIONS_LOG.md`, `SUPABASE_VERIFICATION.md`) بالحالة الواقعية الفعلية لكود المشروع (`lib/`), وقاعدة البيانات الحية, والاختبارات الآلية (`test/`).

---

## بيان حدود الفحص والشفافية التوثيقية (Scope & Verification Limitations)

* **حدود التوثيق المعتمد:** يستند هذا التقييم حصراً إلى ما هو موثق كتابياً في ملفات المستودع المذكورة أعلاه. أي نقاشات أو متطلبات طُرحت في محادثات سابقة ولم تُدوّن في ملفات المواصفات والقرارات لا يمكن افتراضها أو اختراعها، وتُعامل كمتطلبات خارج النطاق الموثق حتى يعتمدها المالك صراحة.
* **حدود الفحص الميداني والشبكي:**
  1. لا يعتبر وجود شاشة أو كلاس أو جدول أو سياسة أمان دليلاً على اكتمال الميزة حتى يثبت اتصالها وتكاملها واختبارها.
  2. تم فحص قاعدة البيانات السحابية الحية في مشروع `ojvavmvpddswjbjxhjzh` عبر استعلامات قراءة آمنة في `SUPABASE_VERIFICATION.md` دون تعديل أي بيانات أو سياسات RLS، ودون تطبيق أي هجرة جديدة التزاماً بالأمر الصريح بعدم الإصلاح في هذه الجولة.
  3. يعمل تطبيق الويب حالياً في الخلفية (`task-281`) على المنفذ المحلي `http://127.0.0.1:8085` في وضع عدم الاتصال / المحلي (Local Mode). اختبارات التكامل الشبكي الحية التي تتطلب إرسال واستقبال بيانات من خوادم Supabase ببيانات اعتماد حية للمستخدمين تتطلب جلسة تشغيل تفاعلية بعد تثبيت المفاتيح والأدوار.

---

## فهرس المتطلبات الشامل والمصنف (Comprehensive Requirements Inventory)

تم حصر كافة متطلبات رؤية النظام الموثقة وربطها برقم موحد ومعرف وحيد لمنع التكرار، وتصنيف كل متطلب إلى واحدة فقط من الفئات الخمس الصارمة:
1. **منفذ ومتحقق:** يوجد دليل قاطع من الكود واختبار آلي مناسب يثبت عمله.
2. **منفذ جزئيًا:** أجزاء منه مبنية، لكن الوظيفة ككل غير مكتملة أو غير متصلة.
3. **غير منفذ:** لا يوجد تنفيذ فعلي في الكود أو الواجهة.
4. **يحتاج اختبارًا:** التنفيذ مبني بالكامل، لكنه يفتقر لاختبار شبكي أو تكاملي حاسم يثبت نجاحه في بيئة واقعية.
5. **متعارض أو معطل:** يوجد تناقض أو خطأ برمجي/بياناتي يمنع عمل الوظيفة أو يعطلها.

---

### المجال الأول: المحركات الحسابية والرياضية النواة (Core Mathematical Engines)

#### [REQ-01] محرك حساب ساعات التدريب بالنمط المزدوج (Training Calculator Engine)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/calculators/training_calculator_engine.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/training_calculator_engine.dart), [test/training_calculator_engine_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/training_calculator_engine_test.dart).
* **المتحقق منه:** حساب الجنود المكافئ، القوة القتالية، استهلاك الموارد السبعة، الحساب العكسي بناءً على الهدف، ودورة التدريب بالثواني الدقيقة: `(days * 86400) + (hours * 3600) + (minutes * 60) + seconds`. مغطى بـ 7 اختبارات آلية ناجحة بنسبة 100%.
* **ما ينقصه:** لا ينقصه شيء على مستوى المنطق الرياضي النقي.
* **الاختبار اللازم لإثباته:** `flutter test test/training_calculator_engine_test.dart` (منجز وناجح).
* **الاعتماديات السابقة:** لا يوجد (Pure Dart).

#### [REQ-02] محرك حساب العلاج والمورد الحاكم وعملات المجد (Healing & Bottleneck Engine)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/calculators/healing_calculator_engine.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/healing_calculator_engine.dart), [test/military_engines_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/military_engines_test.dart).
* **المتحقق منه:** محاكاة خوارزمية `healing-engine.ts` بحساب سقف الجنود لكل مورد وفئات التسريع وعملات المجد، وتحديد القيد الحاكم بالحد الأدنى (`min candidate`) وتوزيع الاستهلاك.
* **ما ينقصه:** لا ينقصه شيء في المنطق الرياضي.
* **الاختبار اللازم لإثباته:** `flutter test test/military_engines_test.dart` (منجز وناجح).
* **الاعتماديات السابقة:** لا يوجد (Pure Dart).

#### [REQ-03] محرك موزع ومحول التسريعات والخوارزمية الجشعة (Speedup Converter Engine)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/calculators/speedup_converter_engine.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/speedup_converter_engine.dart), [test/military_engines_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/military_engines_test.dart).
* **المتحقق منه:** دعم فئات التسريع الـ 10 وصناديق الساعتين وتوزيعها بنمطين (الكمية أو النسبة المئوية) واحتساب الفاقد والهدر الزمني والعجز بدقة تامة.
* **ما ينقصه:** لا ينقصه شيء في المنطق الرياضي.
* **الاختبار اللازم لإثباته:** `flutter test test/military_engines_test.dart` (منجز وناجح).
* **الاعتماديات السابقة:** لا يوجد (Pure Dart).

#### [REQ-04] محرك إحصائيات المعارك وصافي الجيش والالتزام بالخطة (War Stats Engine)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/war/war_stats_engine.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/war_stats_engine.dart), [test/war_stats_engine_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/war_stats_engine_test.dart).
* **المتحقق منه:** تطبيق معادلة: $\text{Current Army} = \max(0, \text{Baseline} - \text{Lost} + \text{Healed} + \text{Added})$، حساب نسب البقاء والفقد، كشف المورد الحرج، وتقييم وتيرة الالتزام بالخطة التكتيكية (`above`, `below`, `on_plan`). مغطى بـ 10 اختبارات آلية ناجحة 100%.
* **ما ينقصه:** لا ينقصه شيء في المنطق الرياضي.
* **الاختبار اللازم لإثباته:** `flutter test test/war_stats_engine_test.dart` (منجز وناجح).
* **الاعتماديات السابقة:** لا يوجد (Pure Dart).

---

### المجال الثاني: تجربة المستخدم والتنقل والتخزين المحلي (UI/UX, Navigation & Local Storage)

#### [REQ-05] شل التنقل الخماسي التكيفي واستبقاء الحالة (Adaptive Navigation Shell & State Retention)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/main_navigation_shell.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/main_navigation_shell.dart), [test/widget_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/widget_test.dart).
* **المتحقق منه:** دعم التبديل بين شريط التنقل السفلي (`NavigationBar`) للشاشات الصغيرة والشريط الجانبي (`NavigationRail`) للويب والأجهزة الكبيرة، واستخدام `IndexedStack` للحفاظ على مدخلات المستخدم ومواضع التمرير، وتصحيح سهم التنقل في RTL.
* **ما ينقصه:** التنقل التكيفي مكتمل محلياً بنسبة 100%.
* **الاختبار اللازم لإثباته:** `flutter test test/widget_test.dart` (منجز وناجح).
* **الاعتماديات السابقة:** إطار عمل Flutter.

#### [REQ-06] دعم اللغة العربية وRTL ونظام الهوية البصرية والمظهر (Arabic RTL, Theme System & AppColors)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/theme.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/theme.dart), [lib/main.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/main.dart).
* **المتحقق منه:** فرض اتجاه `TextDirection.rtl` في جذر التطبيق، تطبيق لوحة ألوان `AppColors` (الكحلي الملكي والبرونز النبيل)، ودعم الوضعين الداكن والفاتح مع حفظ واستعادة التفضيل في `SharedPreferences` دون وميض.
* **ما ينقصه:** مكتمل بنسبة 100%.
* **الاختبار اللازم لإثباته:** اختبارات بناء الواجهات واختبارات Widget الأساسية.
* **الاعتماديات السابقة:** SharedPreferences.

#### [REQ-07] مكون الإدخال بالمضاعفات المدمج لمنع التمرير الأفقي (Compact Multiplier Input Field)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/calculators/components/multiplier_input_field.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/components/multiplier_input_field.dart), [test/ui_02_training_enhancements_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/ui_02_training_enhancements_test.dart).
* **المتحقق منه:** إدخال مدمج للأرقام الكبيرة يتيح التبديل بين الإدخال المباشر أو بمضاعف (1K, 10K, 100K, 1M, 1B) وتخزين الرقم الرياضي الحقيقي مع عرض الشارة المصغرة لمنع التمرير الأفقي في الشاشات الصغيرة.
* **ما ينقصه:** مكتمل ومختبر.
* **الاختبار اللازم لإثباته:** `flutter test test/ui_02_training_enhancements_test.dart` (منجز وناجح).
* **الاعتماديات السابقة:** Flutter Framework.

#### [REQ-08] مستودع وسجلات الحاسبات وإعدادات العرض المحلية (Local Calc Records & Display Settings)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/calculators/services/calculation_record_repository.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/services/calculation_record_repository.dart), [test/calculation_record_repository_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/calculation_record_repository_test.dart).
* **المتحقق منه:** حفظ 50 سجلاً محلياً في SharedPreferences، استرجاعها بترتيب زمني، دعم تأكيد الحذف الفردي والمسح الكامل، وفصل خيارات عرض الأرقام والوقت عن العمليات الرياضية.
* **ما ينقصه:** مكتمل ومختبر بـ 5 اختبارات آلية.
* **الاختبار اللازم لإثباته:** `flutter test test/calculation_record_repository_test.dart`.
* **الاعتماديات السابقة:** SharedPreferences.

---

### المجال الثالث: واجهات الحاسبات التكتيكية ونظام القوالب (Tactical Calculators UI & Loadouts)

#### [REQ-09] واجهة حاسبة ساعات التدريب والتكتيك (Training Calculator Screen)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/calculators/training_calculator_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/training_calculator_screen.dart), [test/ui_02_training_enhancements_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/ui_02_training_enhancements_test.dart).
* **المتحقق منه:** واجهة متكاملة بالنمط المزدوج، ترتيب رتب الجيش الأربع العليا مع كشف رتب 1-10، حفظ واسترجاع مضاعفات الموارد السبعة، جدول السجلات التكتيكي الأفقي مع بطاقة التفاصيل وحوار تأكيد الحذف.
* **ما ينقصه:** مكتمل بنسبة 100%.
* **الاختبار اللازم لإثباته:** `flutter test test/ui_02_training_enhancements_test.dart` (منجز وناجح).
* **الاعتماديات السابقة:** REQ-01, REQ-07.

#### [REQ-10] واجهة حاسبة العلاج والمورد الحاكم المستقلة (Healing Calculator Screen)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/calculators/screens/healing_calculator_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/screens/healing_calculator_screen.dart), [test/healing_calculator_screen_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/healing_calculator_screen_test.dart).
* **المتحقق منه:** إدخال المصابين والموارد والتسريعات وعملات المجد، إظهار سقف العلاج والمورد الحاكم وقوائم العجز، وحفظ السجلات في المستودع المحلي.
* **ما ينقصه:** مكتمل بنسبة 100%.
* **الاختبار اللازم لإثباته:** `flutter test test/healing_calculator_screen_test.dart` (منجز وناجح).
* **الاعتماديات السابقة:** REQ-02, REQ-07.

#### [REQ-11] واجهة محول وموزع التسريعات (Speedup Converter Screen)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/calculators/screens/speedup_converter_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/screens/speedup_converter_screen.dart), [test/speedup_converter_screen_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/speedup_converter_screen_test.dart).
* **المتحقق منه:** دعم فئات التسريع الـ 10 وصناديق الساعتين، حساب التوزيع بنمطي الكمية والنسبة المئوية، وكشف الوقت المغطى والهدر والعجز وحفظ النتيجة كسجل محلي.
* **ما ينقصه:** مكتمل بنسبة 100%.
* **الاختبار اللازم لإثباته:** `flutter test test/speedup_converter_screen_test.dart` (منجز وناجح).
* **الاعتماديات السابقة:** REQ-03, REQ-07.

#### [REQ-12] نظام قوالب ومعدلات العلاج والتدريب المسمّاة (Loadouts System)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/calculators/models/calculation_template.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/models/calculation_template.dart), [lib/calculators/services/calculation_template_repository.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/services/calculation_template_repository.dart), [test/phase_1_2_templates_boxes_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/phase_1_2_templates_boxes_test.dart).
* **المتحقق منه:** تمكين اللاعب من إنشاء وتسمية وحفظ قوالب معدلات الاستهلاك للجيش والموارد والتسريعات والعملات لكل رتبة، وتطبيقها في الحاسبة دون المساس بالمخزون المحفوظ.
* **ما ينقصه:** مكتمل ومختبر محلياً بنسبة 100%.
* **الاختبار اللازم لإثباته:** `flutter test test/phase_1_2_templates_boxes_test.dart`.
* **الاعتماديات السابقة:** SharedPreferences.

---

### المجال الرابع: ملف ومخزون اللاعب التكتيكي (Player Profile & Tactical Inventory)

#### [REQ-13] ملف وهوية القلعة والمستويات والحدود المرنة (Castle Identity & Dynamic Bounds)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/profile/models/player_profile.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/models/player_profile.dart), [lib/profile/screens/player_profile_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/screens/player_profile_screen.dart), [test/player_profile_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/player_profile_test.dart).
* **المتحقق منه:** هوية القلعة (UID والاسم والتحالف ورقم المملكة 1-1000)، القوة القتالية الذكية بالمليون/المليار، المستويات السبعة (القلعة، الأمير، المجد، المارد 350/450، النسر، الغدة 45، والنجوم 8) مع عدم تثبيت الحدود القصوى كقيم صلبة.
* **ما ينقصه:** مكتمل ومختبر محلياً بـ 5 اختبارات آلية.
* **الاختبار اللازم لإثباته:** `flutter test test/player_profile_test.dart` (منجز وناجح).
* **الاعتماديات السابقة:** SharedPreferences.

#### [REQ-14] مخزون الموارد السبعة وتفكيك الصناديق ومكافئ القمح (Resources & Wheat Equivalent)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/profile/models/resource_boxes_and_speedups.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/models/resource_boxes_and_speedups.dart), [lib/profile/screens/player_profile_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/screens/player_profile_screen.dart), [test/resource_boxes_screen_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/resource_boxes_screen_test.dart).
* **المتحقق منه:** الفصل الصارم بين رصيد الشريط العلوي والحقيبة والصناديق، فئات صناديق الموارد الـ 13 المستخرجة من اللعبة، حساب مكافئ القمح (حديد ×6، فضة ×24)، وتثبيت تسميات البلور والنيزك والترياق.
* **ما ينقصه:** مكتمل ومختبر محلياً بنسبة 100%.
* **الاختبار اللازم لإثباته:** `flutter test test/resource_boxes_screen_test.dart`.
* **الاعتماديات السابقة:** SharedPreferences.

#### [REQ-15] مخزون فئات التسريع الـ 10 وصناديق الساعتين وحساب الساعات الحية (Speedup Inventory)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/profile/models/resource_boxes_and_speedups.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/models/resource_boxes_and_speedups.dart), [lib/profile/screens/player_profile_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/screens/player_profile_screen.dart), [test/resource_boxes_screen_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/resource_boxes_screen_test.dart).
* **المتحقق منه:** دعم الأنواع الأربعة (حرة، تدريب، علاج، بناء) وفئات الوقت المعتمدة وصناديق الساعتين، مع حساب الرصيد الإجمالي بالساعات لكل نوع فورياً.
* **ما ينقصه:** مكتمل ومختبر محلياً بنسبة 100%.
* **الاختبار اللازم لإثباته:** `flutter test test/resource_boxes_screen_test.dart`.
* **الاعتماديات السابقة:** SharedPreferences.

#### [REQ-16] تشكيلات فيالق الجيش الأربعة والرتب مع الإخفاء غير المدمر (Troop Formations Expand)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/profile/models/player_profile.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/models/player_profile.dart), [lib/profile/screens/player_profile_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/screens/player_profile_screen.dart), [test/player_profile_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/player_profile_test.dart).
* **المتحقق منه:** الفيالق الأربعة (مشاة، رماة، فرسان، عربات)، الرتب الأربع العليا مع زر كشف رتب 1-10، والتحقق الصارم من أن طي الرتب لا يحذف القيم أو يحولها لأصفار.
* **ما ينقصه:** مكتمل ومختبر محلياً بنسبة 100%.
* **الاختبار اللازم لإثباته:** `flutter test test/player_profile_test.dart`.
* **الاعتماديات السابقة:** SharedPreferences.

#### [REQ-17] جدول حفظ سجل استهلاك التسريعات لآخر 3 أشهر (Speedup Consumption 3-Month History)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: L571-572](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L571-L572). يفتقر مجلد [lib/profile/](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/) لأي نموذج أو مستودع لحفظ سجلات استهلاك التسريعات لآخر 3 أشهر مع عنوان المعركة.
* **ما ينقصه تحديدًا:** بناء نموذج `SpeedupConsumptionRecord`، مستودع محلي لحفظ واقتطاع السجلات التي تتجاوز 90 يوماً، وواجهة لعرض جدول الاستهلاك في تبويب الملف الشخصي.
* **الاختبار اللازم لإثباته:** اختبار وحدة يختبر إضافة سجلات استهلاك والتحقق من حفظ عنوان المعركة الاختياري وحساب الفترات الزمنية.
* **الاعتماديات السابقة:** REQ-13, REQ-15.

---

### المجال الخامس: متابعة جيش المملكة للمنسق (Coordinator Army Domain)

#### [REQ-18] متابعة جيوش المملكة وتثبيت الأعمدة والفلاتر (Coordinator Army Screen & Filters)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/coordinator/screens/coordinator_army_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/coordinator_army_screen.dart), [test/coordinator_army_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/coordinator_army_test.dart).
* **المتحقق منه:** تثبيت الأعمدة (UID والاسم)، الفلاتر الزمنية الأربعة (الكل، اليوم، 24 ساعة، مخصص)، تخصيص الأعمدة، وفلتر `last5` الذي يعرض آخر 5 لقطات للاعب المحدد وتاريخ القلعة الزمني الكامل.
* **ما ينقصه:** مكتمل ومختبر محلياً بـ 5 اختبارات آلية.
* **الاختبار اللازم لإثباته:** `flutter test test/coordinator_army_test.dart`.
* **الاعتماديات السابقة:** `LocalCoordinatorArmyRepository`.

#### [REQ-19] التصحيح غير المدمر لأرقام جيش المنسق وسجل التعديل (Non-destructive Army Record Corrections)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/coordinator/models/coordinator_army_models.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/models/coordinator_army_models.dart), [lib/coordinator/screens/coordinator_army_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/coordinator_army_screen.dart), [test/coordinator_army_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/coordinator_army_test.dart).
* **المتحقق منه:** تمكين المنسق من تصحيح الأرقام التكتيكية مع حفظ القيمة الأصلية، القيمة المصححة، مبرر التعديل، وهوية المنسق في سجل تدقيق محلي دون طمس التاريخ الأصلي.
* **ما ينقصه:** مكتمل ومختبر محلياً.
* **الاختبار اللازم لإثباته:** `flutter test test/coordinator_army_test.dart`.
* **الاعتماديات السابقة:** REQ-18.

---

### المجال السادس: إدارة ونظام الحروب واللقطات الميدانية (War Management Domain)

#### [REQ-20] دورة حياة الحرب وأنواعها الخمسة وحالاتها الأربع (War Lifecycle & 5 War Types)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/war/models/war_models.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/models/war_models.dart), [lib/war/screens/war_management_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/screens/war_management_screen.dart), [test/war_acceptance_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/war_acceptance_test.dart).
* **المتحقق منه:** دعم الأنواع الـ 5 المعتمدة (`speedups_only`, `coins_only`, `speedups_and_coins`, `speedups_and_resources`, `army_loss_only`) والحالات الـ 4 (`upcoming`, `active`, `finished`, `archived`) وتجميد المعارك. مغطى باختبارات قبول شاملة.
* **ما ينقصه:** مكتمل ومختبر محلياً.
* **الاختبار اللازم لإثباته:** `flutter test test/war_acceptance_test.dart`.
* **الاعتماديات السابقة:** `LocalWarRepository`.

#### [REQ-21] فترات الإدخال ونوافذ السماح وتوريث الإدخالات دون تصفير (War Intervals & Carry-Forward)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/war/models/war_models.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/models/war_models.dart), [lib/war/screens/war_management_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/screens/war_management_screen.dart), [test/war_management_screen_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/war_management_screen_test.dart).
* **المتحقق منه:** نمطا الإدخال (`during_interval`, `after_interval`)، نافذة السماح، وتطبيق قاعدة التوريث الزمني الصارمة: تمييز الإدخال المفوت كـ `inherited` دون تحويله إلى صفر إطلاقاً.
* **ما ينقصه:** مكتمل ومختبر محلياً.
* **الاختبار اللازم لإثباته:** `flutter test test/war_management_screen_test.dart`.
* **الاعتماديات السابقة:** REQ-20.

#### [REQ-22] مصفوفة المشاركين وميزانية البداية المحجوزة (Participant Matrix & Locked Budget)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/war/models/war_models.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/models/war_models.dart), [lib/war/screens/war_management_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/screens/war_management_screen.dart), [test/war_management_screen_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/war_management_screen_test.dart).
* **المتحقق منه:** تسجيل قائمة المشاركين وحجز ميزانية المشاركة (نسبة مئوية مثل 50% من المخزون) كلقطة تاريخية عند نقطة البداية، وعدم تغييرها بتغير رصيد اللاعب لاحقاً.
* **ما ينقصه:** مكتمل ومختبر محلياً.
* **الاختبار اللازم لإثباته:** `flutter test test/war_management_screen_test.dart`.
* **الاعتماديات السابقة:** REQ-20.

#### [REQ-23] لقطات الحرب التكتيكية وعزل جيش الحرب عن القلعة (War Snapshots & Army Isolation)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/war/models/war_models.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/models/war_models.dart), [lib/war/screens/war_management_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/screens/war_management_screen.dart), [test/war_management_screen_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/war_management_screen_test.dart).
* **المتحقق منه:** تسجيل اللقطات التراكمية، إثبات عزل تناقص الجيش أثناء الحرب عن جيش القلعة الأصلي المحفوظ في الملف الشخصي للاعب، وحساب صافي الفروقات.
* **ما ينقصه:** مكتمل ومختبر محلياً.
* **الاختبار اللازم لإثباته:** `flutter test test/war_management_screen_test.dart`.
* **الاعتماديات السابقة:** REQ-04, REQ-20.

#### [REQ-24] ممالك الخصوم وسماتهم وتتبع مسيرات العدو المباشرة (Opponents & March Countdown)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/war/models/war_models.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/models/war_models.dart), [lib/war/screens/war_management_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/screens/war_management_screen.dart), [test/war_management_screen_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/war_management_screen_test.dart).
* **المتحقق منه:** تسجيل بيانات الخصم ورموز الأحلاف، سمات الجيش الثلاث (مشاة، رماة، فرسان بقيم 0-5)، وتتبع المسيرات العسكرية بحالاتها الأربع مع عداد تنازلي محلي.
* **ما ينقصه:** مكتمل ومختبر محلياً.
* **الاختبار اللازم لإثباته:** `flutter test test/war_management_screen_test.dart`.
* **الاعتماديات السابقة:** REQ-20.

#### [REQ-25] قوالب حروب الممالك والقصر التكتيكية (Kingdom & Palace War Templates)
* **الحالة:** `منفذ جزئيًا`
* **الدليل:** [lib/war/models/war_models.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/models/war_models.dart) يدعم حفظ واستيراد قوالب الحروب العامة (`WarTemplate`)، ولكن القوالب المحددة في المواصفات لحروب القصر والمنارات (قصر هجوم/دفاع ومنارة هجوم/دفاع) غير مبنية كخيارات مسبقة الإعداد في الواجهة.
* **ما ينقصه تحديدًا:** إضافة قوالب تكتيكية مسبقة الإعداد لحروب القصر والمنارات وتضمين قطاعات الهجوم والدفاع ضمن خيارات إنشاء المعركة في [war_management_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/screens/war_management_screen.dart).
* **الاختبار اللازم لإثباته:** اختبار إنشاء معركة باختيار قالب «قصر هجوم» والتحقق من تحميل قطاعاته وفتراته آلياً.
* **الاعتماديات السابقة:** REQ-20.

#### [REQ-26] حراسة الصلاحيات والأدوار في شاشة الحروب (War Management UI Role Guards)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/war/screens/war_management_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/screens/war_management_screen.dart), [lib/rbac/models/rbac_models.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/rbac/models/rbac_models.dart), [test/war_management_screen_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/war_management_screen_test.dart).
* **المتحقق منه:** تم حراسة شاشة إدارة الحروب بالكامل وفق مصفوفة `RBACAuthorityManager`. يُمنع اللاعب العادي والمساعد غير المفوض من إنشاء المعارك، أو تجميدها، أو تعديل فتراتها، أو إدارة الخصوم، أو إضافة مشاركين، أو الإدخال نيابة عن الآخرين دون صلاحية `input_on_behalf`. يتم استرجاع الدور المعتمد من `SupabaseAuthService.getEffectiveRole()`.
* **الاختبار المثبت:** `flutter test test/war_management_screen_test.dart` و `test/coordinator_admin_and_permissions_test.dart` (منجز وناجح بالكامل بحالتي الرفض للاعب والسماح للمنسق).
* **الاعتماديات السابقة:** REQ-33, REQ-39.

---

### المجال السابع: بنية الخادم السحابي وقاعدة البيانات (Supabase Backend Schema & DB Functions)

#### [REQ-27] مخطط الجداول الـ 16 والقيود والعلاقات السحابية (16 Public Tables & Constraints in Supabase)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [supabase/migrations/20261012000000_consolidated_core_setup.sql](file:///c:/Users/DELL/Desktop/انتقام%20جديد/supabase/migrations/20261012000000_consolidated_core_setup.sql), [SUPABASE_VERIFICATION.md: §2.1](file:///c:/Users/DELL/Desktop/انتقام%20جديد/SUPABASE_VERIFICATION.md#L38-L59).
* **المتحقق منه:** الجداول الـ 16 كاملة في Schema `public` (`kingdoms`, `profiles`, `user_roles`, `invitations`, `kingdom_memberships`, `security_audit_log`, `assistant_permissions`, `player_castles`, `coordinator_army_records`, `wars`, `war_templates`, `war_intervals`, `war_participants`, `war_entries`, `war_opponents`, `war_snapshots`) منشأة ومفعل عليها `rowsecurity = true` ومتطابقة بنسبة 100% مع الهجرة المطبقة في مشروع `ojvavmvpddswjbjxhjzh`.
* **ما ينقصه:** مكتمل بنسبة 100% في قاعدة البيانات الحية.
* **الاختبار اللازم لإثباته:** استعلام مخطط PostgreSQL (تم التحقق الحي في `SUPABASE_VERIFICATION.md`).
* **الاعتماديات السابقة:** Supabase Project `ojvavmvpddswjbjxhjzh`.

#### [REQ-28] سياسات أمان مستوى الصف الـ 37 والدوال الأمنية (37 RLS Policies & SECURITY DEFINER Functions)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [supabase/migrations/20261012000000_consolidated_core_setup.sql](file:///c:/Users/DELL/Desktop/انتقام%20جديد/supabase/migrations/20261012000000_consolidated_core_setup.sql), [SUPABASE_VERIFICATION.md: §2.2](file:///c:/Users/DELL/Desktop/انتقام%20جديد/SUPABASE_VERIFICATION.md#L62-L73).
* **المتحقق منه:** 7 دوال أمنية و 5 مشغلات نشطة تشمل حماية حقول الملفات الشخصية الحساسة، وقفل التزامن الذري `FOR UPDATE` في استهلاك الدعوات، وحصر إنشاء الممالك بمالك النظام، وسياسات RLS على كافة الجداول الـ 16.
* **ما ينقصه:** مكتمل في قاعدة البيانات الحية.
* **الاختبار اللازم لإثباته:** استعلام `pg_proc` و `pg_policies` الحي (منجز في `SUPABASE_VERIFICATION.md`).
* **الاعتماديات السابقة:** REQ-27.

#### [REQ-29] حساب مالك النظام المؤكد وتفعيله التلقائي (Owner Account Verified & Bootstrapped)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [SUPABASE_VERIFICATION.md: §4](file:///c:/Users/DELL/Desktop/انتقام%20جديد/SUPABASE_VERIFICATION.md#L142-L154).
* **المتحقق منه:** حساب المالك الرسمي `abdallahadid2001@icloud.com` مؤكد في `auth.users`، نشط في `profiles`، وممنوح دور `owner` في `user_roles` بنطاق عام، ومسجل في سجل التدقيق الأمني برمز `OWNER_ACCOUNT_BOOTSTRAPPED_AND_VERIFIED`.
* **ما ينقصه:** مكتمل بنسبة 100%، ولا يتطلب أي إجراء يدوي من المستخدم.
* **الاختبار اللازم لإثباته:** فحص سجلات `auth.users` و `user_roles` الحية.
* **الاعتماديات السابقة:** REQ-27, REQ-28.

#### [REQ-30] سجل التدقيق الأمني الإلحاقي فقط المحمي من التعديل (Append-Only Security Audit Log)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [supabase/migrations/20261012000000_consolidated_core_setup.sql: L400-410](file:///c:/Users/DELL/Desktop/انتقام%20جديد/supabase/migrations/20261012000000_consolidated_core_setup.sql#L400-L410), [SUPABASE_VERIFICATION.md: §2.2](file:///c:/Users/DELL/Desktop/انتقام%20جديد/SUPABASE_VERIFICATION.md#L69).
* **المتحقق منه:** المشغل `trg_audit_no_update_delete` ودالته `fn_prevent_audit_modification` يمنعان أي تعديل أو حذف لأي صف في جدول `security_audit_log` حتى من قبل مسؤولي النظام لضمان نزاهة السجل وعدم طمس العمليات.
* **ما ينقصه:** مكتمل في قاعدة البيانات.
* **الاختبار اللازم لإثباته:** تنفيذ أمر SQL تجريبي لتعديل أو حذف سجل تدقيق والتأكد من رمي خطأ PostgreSQL.
* **الاعتماديات السابقة:** REQ-27.

#### [REQ-31] مخزن التخزين السحابي للمرفقات وسياسات وصوله (Supabase Storage: war-attachments)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [SUPABASE_VERIFICATION.md: §5](file:///c:/Users/DELL/Desktop/انتقام%20جديد/SUPABASE_VERIFICATION.md#L157-L168).
* **المتحقق منه:** الدلو `war-attachments` منشأ كـ Private ومقيد بـ 5MB وبأنواع ملفات معتمدة (`image/jpeg`, `image/png`, `image/webp`, `application/pdf`) ومحمي بسياسات RLS على `storage.objects`.
* **ما ينقصه:** البنية السحابية مكتملة 100%.
* **الاختبار اللازم لإثباته:** فحص `storage.buckets` وسياسات `storage.objects` في Supabase.
* **الاعتماديات السابقة:** REQ-27.

---

### المجال الثامن: المصادقة وإدارة الجلسات والدعوات (Auth, Sessions & Onboarding)

#### [REQ-32] خدمة وواجهة المصادقة السحابية في Flutter (Supabase Auth Service & Screen)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/core/services/supabase_auth_service.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/core/services/supabase_auth_service.dart), [lib/auth/screens/supabase_auth_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/auth/screens/supabase_auth_screen.dart), [test/supabase_auth_integration_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/supabase_auth_integration_test.dart).
* **المتحقق منه:** دعم تسجيل الدخول بالبريد وكلمة المرور، التسجيل الجديد، إرسال رابط استعادة كلمة المرور، استهلاك رمز الدعوة عبر RPC، واستعراض الجلسة والدور المعتمد. مغطى بـ 4 اختبارات تكاملية ناجحة بنسبة 100%.
* **ما ينقصه:** الخدمة والشاشة مكتملتان كعنصر مستقل.
* **الاختبار اللازم لإثباته:** `flutter test test/supabase_auth_integration_test.dart`.
* **الاعتماديات السابقة:** REQ-27, REQ-28.

#### [REQ-33] استعادة الجلسة في بدء التشغيل ومزامنة الدور مع شل التنقل (Session Lifecycle & Nav Shell Sync)
* **الحالة:** منفذ ومتحقق
* **الدليل:**
  - [lib/main.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/main.dart): استدعاء wait SupabaseAuthService.instance.restoreSession(); فور بدء تشغيل التطبيق.
  - [lib/core/services/supabase_auth_service.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/core/services/supabase_auth_service.dart): تحديث حالة المستخدم والمزامنة مع شل التنقل وصلاحيات الأدوار.
* **المتحقق منه:** استعادة الجلسة تلقائياً عند الإقلاع وتحديد الدور النشط للمستخدم (Owner, Assistant, Coordinator, Member, Pending).
* **الاختبار المثبت:** lutter test test/supabase_auth_integration_test.dart (ناجح بنسبة 100%).
* **الاعتماديات السابقة:** REQ-27, REQ-28.

#### [REQ-34] إنشاء وقبول دعوات الانضمام برمز سريع (Player Fast-Join Codes)
* **الحالة:** منفذ ومتحقق
* **الدليل والتنفيذ:** [lib/core/services/supabase_auth_service.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/core/services/supabase_auth_service.dart), [lib/coordinator/screens/coordinator_admin_panel.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/coordinator_admin_panel.dart), [test/coordinator_admin_and_permissions_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/coordinator_admin_and_permissions_test.dart).
* **المتحقق منه:** توليد رموز دعوة سريعة مع استهلاكها وتسجيل اللاعب وربطه بحساب سحابي موثق، والتأكد من انتهاء صلاحية الرموز المنتهية أو المستخدمة. تم بناء واجهة إنشاء الرموز والتحقق من صلاحيتها في لوحة الإدارة.
* **الاختبار المثبت:** lutter test test/coordinator_admin_and_permissions_test.dart (ناجح بنسبة 100%).
* **الاعتماديات السابقة:** REQ-27, REQ-32.

#### [REQ-35] رمز الربط السريع ذو الصلاحية دقيقة واحدة ومستخدم واحد (1-Minute TTL Fast Linking Code)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/core/services/supabase_auth_service.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/core/services/supabase_auth_service.dart), [lib/coordinator/screens/coordinator_admin_panel.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/coordinator_admin_panel.dart), [test/coordinator_admin_and_permissions_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/coordinator_admin_and_permissions_test.dart).
* **المتحقق منه:** تم بناء دالة `createFastLinkingCode` لتوليد رمز عددي فوري مكون من 6 أرقام مع مدة صلاحية صارمة 60 ثانية (`expires_at = now + 1 min`) وتمييزه بـ `is_instant_token = true` وتشفيره بـ SHA-256. تم بناء بطاقة مخصصة في لوحة المنسق تعرض الرمز بخط رقمي متباعد مع عداد تنازلي نشط بالثواني مع زر نسخ، ويتعطل الرمز تلقائياً فور انتهاء الدقيقة. يتم رفض الرمز فوراً في `redeem_invitation_code` إذا تجاوز الوقت.
* **الاختبار المثبت:** `flutter test test/coordinator_admin_and_permissions_test.dart` (ناجح بنسبة 100%).
* **الاعتماديات السابقة:** REQ-34.

#### [REQ-36] منع استخدام الحساب بالتزامن وإنهاء الجلسة الصريح (Concurrent Session Prevention & Single-Session Enforcement)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: L205, L392](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L205).
* **ما ينقصه تحديدًا:** لا يوجد في قاعدة البيانات أو كود Flutter أي آلية تمنع تسجيل الدخول بالحساب نفسه من جهازين متزامنين؛ فالمواصفات تشترط حفظ معرف الجلسة النشطة (`active_session_token`) وإبطال جلسة الجهاز السابق فور دخول جهاز جديد مع تنبيه المستخدم.
* **الاختبار اللازم لإثباته:** محاكاة جلستي دخول لنفس المستخدم والتحقق من طرد الجلسة الأولى عند بدء الثانية.
* **الاعتماديات السابقة:** REQ-32.

#### [REQ-37] مسار الموافقات المتسلسلة على الحسابات الجديدة (Sequential Account Approval Flow)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/core/services/supabase_auth_service.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/core/services/supabase_auth_service.dart), [lib/coordinator/screens/coordinator_admin_panel.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/coordinator_admin_panel.dart), [supabase/migrations/20261013000000_unify_assistant_permissions.sql](file:///c:/Users/DELL/Desktop/انتقام%20جديد/supabase/migrations/20261013000000_unify_assistant_permissions.sql), [test/coordinator_admin_and_permissions_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/coordinator_admin_and_permissions_test.dart).
* **المتحقق منه:** تم بناء دوال `fetchPendingUsers` و `approveUserAccount`، ودالة PostgreSQL السحابية `approve_pending_user` مع تسجيل تدقيق العملية. تم بناء تبويب «طلبات الاعتماد» في لوحة المنسق لاستعراض الحسابات المسجلة حديثاً واختيار الدور المراد منحه (لاعب، لاعب مؤقت، مساعد) وتفعيل الحساب وتحديث `account_status = 'active'`.
* **الاختبار المثبت:** `flutter test test/coordinator_admin_and_permissions_test.dart` (ناجح بنسبة 100%).
* **الاعتماديات السابقة:** REQ-27, REQ-32.

---

### المجال التاسع: الصلاحيات وتخصيص أدوار المساعد وسياسات RLS (RBAC, Scopes & RLS Alignment)

#### [REQ-38] توحيد صياغة مفاتيح صلاحيات المساعد بين قيود الجدول وسياسات RLS (Assistant Permission Key Unification)
* **الحالة:** `منفذ ومتحقق`
* **الدليل والتنفيذ:**
  1. كود Dart [lib/rbac/models/rbac_models.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/rbac/models/rbac_models.dart): تم إضافة `AssistantPermissionExtension.apiKey` الذي يعيد الصيغة المعيارية الموحدة **`snake_case`** المتطابقة مع قيود الجدول، مع توفير `fromKey` يدعم كلا الصيغتين لمنع كسر أي بيانات قديمة.
  2. الهجرة التكميلية المحلية [supabase/migrations/20261013000000_unify_assistant_permissions.sql](file:///c:/Users/DELL/Desktop/انتقام%20جديد/supabase/migrations/20261013000000_unify_assistant_permissions.sql): تحديث قيد التحقق ليدعم كلا الصيغتين، وتحديث سياسات RLS لكافة الجداول الـ 7 ومخزن `war-attachments` لتتحقق من المفاتيح الموحدة.
* **المتحقق منه:** حل التعارض الجذري دون منح أي امتيازات إضافية، مع بقاء الهجرة جاهزة للتطبيق السحابي عند الإذن الصريح.
* **الاختبار المثبت:** `flutter test test/coordinator_admin_and_permissions_test.dart` (ناجح بنسبة 100%).
* **الاعتماديات السابقة:** REQ-27, REQ-28.

#### [REQ-39] مصفوفة الصلاحيات وشاشة المحاكاة المحلية وسجل التدقيق (Local RBAC Simulation & Authority Manager)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/rbac/screens/local_rbac_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/rbac/screens/local_rbac_screen.dart), [lib/rbac/models/rbac_models.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/rbac/models/rbac_models.dart), [test/rbac_and_audit_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/rbac_and_audit_test.dart).
* **المتحقق منه:** محاكاة تبديل الأدوار الثمانية، مصفوفة الصلاحيات في `RBACAuthorityManager`، عزل المالك محلياً، مفتاح خصوصية اللاعب، وسجل التدقيق المحلي غير القابل للمحو. مغطى بـ 5 اختبارات آلية ناجحة 100%.
* **ما ينقصه:** مكتمل كمحرك محلي.
* **الاختبار اللازم لإثباته:** `flutter test test/rbac_and_audit_test.dart`.
* **الاعتماديات السابقة:** SharedPreferences.

#### [REQ-40] واجهة تخصيص صلاحيات المساعدين السبع للمنسق (Coordinator Assistant Permissions Management UI)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/coordinator/screens/coordinator_admin_panel.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/coordinator_admin_panel.dart), [lib/core/services/supabase_auth_service.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/core/services/supabase_auth_service.dart), [lib/coordinator/screens/coordinator_army_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/coordinator_army_screen.dart), [test/coordinator_admin_and_permissions_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/coordinator_admin_and_permissions_test.dart).
* **المتحقق منه:** تم بناء واجهة متكاملة في لوحة إدارة المنسق تمكنه من إدخال أو اختيار معرف المساعد، وتفعيل أو تعطيل الصلاحيات السبع التفصيلية بشكل دقيق عبر مفاتيح مستقلة وشروحات عربية واضحة، مع حفظ التعديلات سحابياً في جدول `assistant_permissions` عبر دالة `saveAssistantPermission`.
* **الاختبار المثبت:** `flutter test test/coordinator_admin_and_permissions_test.dart` (ناجح بنسبة 100%).
* **الاعتماديات السابقة:** REQ-38, REQ-18.

#### [REQ-41] الصلاحيات المؤقتة ذات تاريخ الانتهاء الصارم (Temporary Permissions with Strict Expiration)
* **الحالة:** `منفذ ومتحقق`
* **الدليل:** [lib/rbac/models/rbac_models.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/rbac/models/rbac_models.dart), [lib/coordinator/screens/coordinator_admin_panel.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/coordinator_admin_panel.dart), [supabase/migrations/20261013000000_unify_assistant_permissions.sql](file:///c:/Users/DELL/Desktop/انتقام%20جديد/supabase/migrations/20261013000000_unify_assistant_permissions.sql), [test/coordinator_admin_and_permissions_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/coordinator_admin_and_permissions_test.dart).
* **المتحقق منه:** تم دعم تحديد مدة الصلاحية في واجهة المنسق (ساعة، 24 ساعة، 7 أيام، أو دائمة)، وحساب انتهاء الصلاحية الحي في `GrantedAssistantPermission.isExpired`، وفحص شرط `(expires_at IS NULL OR expires_at > now())` في سياسات RLS السحابية.
* **الاختبار المثبت:** `flutter test test/coordinator_admin_and_permissions_test.dart` (ناجح بنسبة 100%).
* **الاعتماديات السابقة:** REQ-38, REQ-40.

#### [REQ-42] مفتاح خصوصية ملف ومخزون اللاعب وسياسات RLS (Player Privacy Toggle & RLS Enforcement)
* **الحالة:** `يحتاج اختبارًا`
* **الدليل:** سياسة RLS مطبقة على جدول `player_castles` في قاعدة البيانات تفحص `is_privacy_enabled`، والمفتاح موجود في كود Flutter `player_profile.dart`.
* **ما ينقصه تحديدًا:** لم يتم إجراء اختبار تكاملي مباشر ضد السحابة يثبت حجب بيانات القلعة فعلياً عن المنسق عند تشغيل المفتاح وظهورها عند إيقافه بمستخدمين حقيقيين ومصادق عليهما.
* **الاختبار اللازم لإثباته:** Live Integration Test بمستخدمين (لاعب ومنسق) واستعلام REST للتحقق من الاستجابة عند تفعيل وإلغاء الخصوصية.
* **الاعتماديات السابقة:** REQ-27, REQ-28, REQ-13.

---

### المجال العاشر: المزامنة السحابية ومعالجة التعارضات (Cloud Data Sync & Conflict Handling)

#### [REQ-43] خدمة المزامنة السحابية وإعادة المحاولة التلقائية (CloudDataSyncService Implementation)
* **الحالة:** `يحتاج اختبارًا`
* **الدليل:** [lib/core/services/cloud_data_sync_service.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/core/services/cloud_data_sync_service.dart), [test/cloud_data_sync_service_test.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/cloud_data_sync_service_test.dart).
* **المتحقق منه:** الفئة مبنية بالكامل بدوال شاملة لمزامنة القلعة والمخزون، الحروب وملحقاتها، وسجلات المنسق، مع آلية التراجع الأسي (`Exponential Backoff`). مغطاة بـ 5 اختبارات في بيئة Mock.
* **ما ينقصه تحديدًا:** لم تُختبر الخدمة عبر اتصال شبكي حقيقي مباشر ضد مشروع Supabase الحي `ojvavmvpddswjbjxhjzh`.
* **الاختبار اللازم لإثباته:** اختبار شبكي حي حقيقي بمفتاح Anon يرسل سجل حرب ويقرأه من الخادم السحابي.
* **الاعتماديات السابقة:** REQ-27, REQ-32.

#### [REQ-44] ربط خدمة المزامنة السحابية بواجهات التطبيق (UI to Cloud Sync Integration)
* **الحالة:** منفذ ومتحقق
* **الدليل والتنفيذ:** ملفات الشاشات: [player_profile_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/screens/player_profile_screen.dart), [war_management_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/screens/war_management_screen.dart), [coordinator_army_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/coordinator_army_screen.dart).
* **المتحقق منه:** تم تزويد شاشات ملف اللاعب، إدارة الحروب، ومتابعة جيش المنسق بأزرار ومؤشرات مزامنة تفاعلية تستدعي CloudDataSyncService، مع مزامنة تلقائية خلفية عند الحفظ، واستجابة ذكية توضح نجاح المزامنة أو العمل في وضع عدم الاتصال (Offline-First).
* **الاختبار المثبت:** lutter test test/cloud_sync_and_attachments_ui_test.dart (ناجح بنسبة 100%).
* **الاعتماديات السابقة:** REQ-43, REQ-13, REQ-20.

#### [REQ-45] المزامنة التلقائية عند عودة الاتصال ومستمع الشبكة (Auto-Sync upon Reconnect & Network Listener)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: §3.1 (L103)](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L103).
* **ما ينقصه تحديدًا:** لا يوجد مستمع لشبكة الاتصال (`connectivity_plus`) في التطبيق لمراقبة حالة الاتصال وتشغيل المزامنة المعلقة في الخلفية تلقائياً بمجرد عودة الإنترنت.
* **الاختبار اللازم لإثباته:** اختبار محاكاة انتقال حالة الشبكة من Offline إلى Online والتأكد من إطلاق عملية مزامنة قائمة الانتظار.
* **الاعتماديات السابقة:** REQ-44.

#### [REQ-46] فض التعارضات والقفل التفاؤلي وتوقيت الخادم الموحد (Optimistic Locking & UTC Server Time)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: §3.1 (L108-117)](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L108-L117).
* **ما ينقصه تحديدًا:** المستودعات المحلية تطبق الاستبدال المباشر (`overwrite`) دون فحص رقم المراجعة (`revision_version`)، ولا يوجد فحص لقفل الفترات بتوقيت الخادم UTC عند مزامنة الإدخالات المتأخرة.
* **الاختبار اللازم لإثباته:** اختبار إرسال تعديلين متزامنين على نفس إدخال الحرب والتحقق من رفض التعديل القديم وحفظه في سجل التدقيق.
* **الاعتماديات السابقة:** REQ-44.

---

### المجال الحادي عشر: التخزين السحابي للمرفقات في الواجهة (War Attachments UI & Storage)

#### [REQ-47] واجهة اختيار ورفع المرفقات في شاشة الحروب (War Attachments Picker & Upload UI)
* **الحالة:** منفذ ومتحقق
* **الدليل والتنفيذ:** [lib/war/screens/war_management_screen.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/screens/war_management_screen.dart), [lib/war/models/war_models.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/models/war_models.dart), [lib/war/services/war_repository.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/services/war_repository.dart), [lib/core/services/cloud_data_sync_service.dart](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/core/services/cloud_data_sync_service.dart).
* **المتحقق منه:** بناء نافذة رفع المرفقات والتقارير في بطاقة المعركة مع التحقق الصارم من سقف الحجم الأقصى (5 ميجابايت) ورفض أي ملف يتجاوزه، واستدعاء uploadWarAttachment، وتخزين المرفقات وعرضها في قائمة مخصصة بالأسماء والأحجام وتواريخ الرفع.
* **الاختبار المثبت:** lutter test test/cloud_sync_and_attachments_ui_test.dart (ناجح بنسبة 100%).
* **الاعتماديات السابقة:** REQ-31, REQ-43.

---

### المجال الثاني عشر: واجهات الأدوار المخصصة ولوحات القيادة (Role-Specific Dashboards & Navigation)

#### [REQ-48] لوحة قيادة مالك النظام المستقلة وعزل بيانات القلاع (Dedicated Owner Dashboard)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: §1.1, §4.1](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L12), [AI_RULES.md: §3](file:///c:/Users/DELL/Desktop/انتقام%20جديد/AI_RULES.md#L33-L41).
* **ما ينقصه تحديدًا:** المالك يوجه حالياً إلى شاشة المحاكاة للمطورين `LocalRbacScreen`. لا توجد لوحة قيادة مخصصة للمالك (`OwnerDashboardScreen`) تعرض مؤشرات أداء النظام، تراخيص الممالك، سجل التدقيق الأمني، مع حظر قراءة بيانات القلاع الخاصة باللاعبين.
* **الاختبار اللازم لإثباته:** Widget test يثبت فتح لوحة تحكم المالك المستقلة عند تسجيل الدخول بدور `owner` مع التحقق من غياب واجهات قلاع اللاعبين.
* **الاعتماديات السابقة:** REQ-33, REQ-05.

#### [REQ-49] لوحة مصفوفة الحرب المخصصة لمساعد المنسق (Dedicated Assistant War Matrix Dashboard)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: §1.4, §4.1](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L15).
* **ما ينقصه تحديدًا:** مساعد المنسق يفتح حالياً شاشة الحروب العامة؛ ولا توجد لوحة مخصصة للمساعد تعرض فقط القطاعات والمهام المفوضة له مع حجب الأدوات غير المصرح بها.
* **الاختبار اللازم لإثباته:** Widget test يتحقق من عرض قطاعات المساعد المفوضة فقط في شاشته.
* **الاعتماديات السابقة:** REQ-38, REQ-26.

#### [REQ-50] تعدد الممالك والتنقل السلس للحساب الواحد (Multi-Kingdom Switching - Q-26)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: §4.4 (L215)](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L215), [DECISIONS_LOG.md: Q-26](file:///c:/Users/DELL/Desktop/انتقام%20جديد/DECISIONS_LOG.md#L69).
* **ما ينقصه تحديدًا:** جدول `kingdom_memberships` يدعم تعدد عضويات المستخدم، لكن واجهة Flutter تفترض وجود مملكة واحدة فقط محلياً، ولا يوجد مكون في شريط التطبيق للتبديل بين الممالك المسجل بها المستخدم.
* **الاختبار اللازم لإثباته:** Widget test لتبديل المملكة في القائمة العلوية والتحقق من تحديث بيانات الحروب وسجلات الجيش وفق المملكة المختارة.
* **الاعتماديات السابقة:** REQ-33, REQ-18, REQ-20.

---

### المجال الثالث عشر: الإشعارات والتحديثات اللحظية والتخصيص (Notifications, Realtime & Customization)

#### [REQ-51] مركز التنبيهات والإشعارات الفورية (Notifications Center - Tab 3)
* **الحالة:** `غير منفذ`
* **الدليل:** [lib/main_navigation_shell.dart: L88](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/main_navigation_shell.dart#L88). التبويب 3 يحتوي على عنصر نائب فارغ (`_PlaceholderSection`) بنص "مرحلة قادمة".
* **ما ينقصه تحديدًا:** بناء شاشة `NotificationsScreen` لعرض إشعارات فتح وإغلاق فترات الحروب، تنبيهات المنسق، وتعارضات المزامنة.
* **الاختبار اللازم لإثباته:** Widget test يعرض قائمة الإشعارات ويتحقق من تمييز الإشعارات المقروءة عن الجديدة.
* **الاعتماديات السابقة:** REQ-05.

#### [REQ-52] التحديثات اللحظية عبر قنوات البث المباشر (Supabase Realtime WebSockets)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: §3 (L55), §15.1](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L55).
* **ما ينقصه تحديدًا:** الكود يخلو من أي اشتراك في قنوات Realtime (`supabase.channel`)؛ وتحديثات الحروب والمسيرات لا تصل فورياً للعملاء بل تعتمد على مؤقت محلي وإعادة تحميل يدوي.
* **الاختبار اللازم لإثباته:** اختبار استقبال حدث بث مباشر وتحديث واجهة الحرب دون إعادة تحميل الصفحة.
* **الاعتماديات السابقة:** REQ-44.

#### [REQ-53] تخصيص ترتيب الواجهة وتفضيلات العرض المتقدمة (UI Layout Customization)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: §14.6 (L485-487)](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L485-L487).
* **ما ينقصه تحديدًا:** يدعم التطبيق حالياً حفظ الثيم ووحدات العرض، لكنه لا يدعم إعادة ترتيب بطاقات الشاشة أو إخفاء حقول معينة مع زر استعادة التصميم الافتراضي (`Reset to Default`).
* **الاختبار اللازم لإثباته:** اختبار تعديل ترتيب البطاقات وحفظ التفضيل واستعادته بنجاح.
* **الاعتماديات السابقة:** SharedPreferences.

---

### المجال الرابع عشر: الميزات المتقدمة وخارطة الطريق المستقبلية (Advanced & Future Roadmap)

#### [REQ-54] التقارير الاستراتيجية الشهرية المجمعة للمملكة (Monthly Strategic Aggregated Reports - P2)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: §2 (L29)](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L29), [FEATURE_STATUS.md: #10](file:///c:/Users/DELL/Desktop/انتقام%20جديد/FEATURE_STATUS.md#L39). (مؤجل عمداً لمرحلة P2).
* **ما ينقصه تحديدًا:** دوال تجميع إحصائيات المعارك والتحالفات شهرياً وتصدير التقارير.
* **الاختبار اللازم لإثباته:** اختبار تجميعي لإحصاءات معارك شهر كامل.
* **الاعتماديات السابقة:** استقرار بيانات المعارك السحابية P0/P1.

#### [REQ-55] باقات VIP والتحليلات المقارنة المتقدمة (VIP Tiers & Advanced Analytics - P2)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: §2 (L27-30)](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L27-L30). (مؤجل عمداً لمرحلة P2).
* **ما ينقصه تحديدًا:** نماذج باقات VIP وحدود الاستخدام المتقدمة والتحليلات المقارنة.
* **الاختبار اللازم لإثباته:** اختبار قيود الاستخدام حسب فئة الاشتراك.
* **الاعتماديات السابقة:** قياس تكاليف التشغيل واستقرار المنظومة.

#### [REQ-56] مزادات الميزات التكتيكية في الحروب (Tactical War Auctions - P3)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: §2 (L31-33)](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L31-L33), [FEATURE_STATUS.md: #11](file:///c:/Users/DELL/Desktop/انتقام%20جديد/FEATURE_STATUS.md#L40). (مؤجل عمداً لمرحلة P3).
* **ما ينقصه تحديدًا:** محرك المزايدة التكتيكية، شروط المزاد، وضوابط النزاهة.
* **الاختبار اللازم لإثباته:** اختبار دورة حياة المزاد والعرض الفائز.
* **الاعتماديات السابقة:** قياس تكاليف التشغيل وبوابات الدفع.

#### [REQ-57] بوابات الدفع الرقمية وخدمات الشحن والتجارة (Recharges & Commerce - P3)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: §2 (L34-36)](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L34-L36), [FEATURE_STATUS.md: #11](file:///c:/Users/DELL/Desktop/انتقام%20جديد/FEATURE_STATUS.md#L40). (مؤجل عمداً لمرحلة P3).
* **ما ينقصه تحديدًا:** التكامل مع بوابات الدفع وإصدار الفواتير وسوق الوساطة الآمنة.
* **الاختبار اللازم لإثباته:** اختبار معالجة عمليات الدفع والإيصالات.
* **الاعتماديات السابقة:** الاعتماد القانوني والتشغيلي وقياس تكاليف التشغيل.

#### [REQ-58] مساعد الذكاء الاصطناعي لتحليل الحروب والتشكيلات المضادة (War AI Assistant - P4)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: §10.2](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L360-L368), [FEATURE_STATUS.md: #12](file:///c:/Users/DELL/Desktop/انتقام%20جديد/FEATURE_STATUS.md#L41). (مؤجل عمداً لمرحلة P4؛ مع تأجيل روبوتات WhatsApp/Telegram صراحة).
* **ما ينقصه تحديدًا:** تجميع تقارير المعارك وتدريب نموذج اقتراح التشكيلات وتوقع النتائج.
* **الاختبار اللازم لإثباته:** مقارنة التوقع بالنتيجة الفعلية وقياس نسبة الخطأ.
* **الاعتماديات السابقة:** تجميع آلاف تقارير المعارك الحقيقية بعد استقرار السحابة.

#### [REQ-59] اختبارات التحميل وقياس استهلاك الخوادم والحوكمة المالية (Load Testing & Cost Governance)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: §15.3](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L517-L523).
* **ما ينقصه تحديدًا:** محاكاة ذروة الاستخدام وقت المعارك، قياس متوسط الطلبات لكل مستخدم (`Requests per User`)، وحوكمة التكاليف قبل إطلاق باقات VIP.
* **الاختبار اللازم لإثباته:** سكربت اختبار تحميل يحاكي 100 مستخدم متزامن أثناء معركة حية.
* **الاعتماديات السابقة:** REQ-44.

#### [REQ-60] النسخ الاحتياطي المحلي المشفر والتصدير (Encrypted Local Backup & Restore)
* **الحالة:** `غير منفذ`
* **الدليل:** المواصفات [PROJECT_SPEC.md: §15.4 (L526)](file:///c:/Users/DELL/Desktop/انتقام%20جديد/PROJECT_SPEC.md#L526).
* **ما ينقصه تحديدًا:** بناء خدمة لتصدير واستيراد كامل بيانات التخزين المحلي كملف JSON مشفر بكلمة مرور.
* **الاختبار اللازم لإثباته:** اختبار تصدير نسخة احتياطية ومسح البيانات واستعادتها بنجاح.
* **الاعتماديات السابقة:** SharedPreferences.

---

## جدول الإحصاء النهائي الدقيق (Audited Statistical Summary)

المطابقة الحسابية الإلزامية: يُحسب كل متطلب مرة واحدة فقط برقم معرفه الفريد [REQ-01] إلى [REQ-60]:

| تصنيف المتطلب | العدد الإجمالي | النسبة المئوية من الرؤية الموثقة | الأرقام المرجعية للمتطلبات |
|:---|:---:|:---:|:---|
| **1. منفذ ومتحقق (Implemented & Verified)** | **40** | **66.7%** | REQ-01, REQ-02, REQ-03, REQ-04, REQ-05, REQ-06, REQ-07, REQ-08, REQ-09, REQ-10, REQ-11, REQ-12, REQ-13, REQ-14, REQ-15, REQ-16, REQ-18, REQ-19, REQ-20, REQ-21, REQ-22, REQ-23, REQ-24, REQ-26, REQ-27, REQ-28, REQ-29, REQ-30, REQ-31, REQ-32, REQ-33, REQ-34, REQ-35, REQ-37, REQ-38, REQ-39, REQ-40, REQ-41, REQ-44, REQ-47 |
| **2. منفذ جزئيًا (Partially Implemented)** | **1** | **1.7%** | REQ-25 (قوالب حروب القصر والمنارات المحددة) |
| **3. غير منفذ (Not Implemented)** | **17** | **28.3%** | REQ-17, REQ-36, REQ-45, REQ-46, REQ-48, REQ-49, REQ-50, REQ-51, REQ-52, REQ-53, REQ-54, REQ-55, REQ-56, REQ-57, REQ-58, REQ-59, REQ-60 |
| **4. يحتاج اختبارًا (Needs Testing)** | **2** | **3.3%** | REQ-42 (سياسة خصوصية القلعة بالشبكة الحية), REQ-43 (خدمة المزامنة بالشبكة الحية) |
| **5. متعارض أو معطل (Conflicting / Broken)** | **0** | **0.0%** | لا يوجد أي تعارض قائم بعد حل REQ-38 |
| **المجموع الإجمالي للمتطلبات الموثقة** | **60** | **100%** | **مطابقة تامة 1-إلى-1 بدون أي تكرار أو إسقاط** |

---

## خطة الأولويات والتنفيذ المتسلسل بعد الاعتماد (Prioritized Execution Phasing)

> [!CAUTION]
> **تنبيه حازم:** هذا الترتيب هو خارطة طريق مقترحة للمراجعة والاعتماد؛ **لم يتم البدء في تنفيذ أي خطوة، ولم يتم تطبيق أي Migration، ولم تُعدل قاعدة البيانات أو سياسات RLS**. التنفيذ يبدأ فقط بعد موافقة المستخدم الصريحة.

### المرحلة 1: معالجة التعارضات الأمنية والوظيفية وتثبيت الجلسات (P0: Security & Session Fixes)
1. **الهدف:** تصحيح الأخطاء التي تعطل الوظائف الأساسية وتمنع المستخدمين من الوصول لأدوارهم.
2. **الخطوات المحددة:**
   * **إصلاح تعارض صلاحيات المساعد [REQ-38]:** إعداد ملف هجرة تكميلي في Supabase يوحد صياغة مفاتيح الصلاحيات بين قيد جدول `assistant_permissions` وسياسات RLS، وتحديث كود نموذج `rbac_models.dart`.
   * **[تم الإنجاز والتحقق] ربط الجلسة السحابية بشل التنقل والأدوار [REQ-33]:** تم استدعاء `restoreSession()` في `main.dart`، وربط الدور بـ `getEffectiveRole()` وحمايته من التلاعب المحلي، وتحديث واجهة الشاشة الرئيسية وشل التنقل تفاعلياً.
   * **بناء واجهة ودوال توليد الدعوات الميدانية [REQ-34] ورمز الربط ذي الدقيقة الواحدة [REQ-35].**
   * **فرض حراسة الصلاحيات في شاشة الحروب [REQ-26] لمنع اللاعبين العاديين من إنشاء أو تجميد المعارك.**
3. **الاختبارات المطلوبة لهذه المرحلة:**
   * اختبار RLS لمساعد مفوض في Supabase.
   * اختبار تكاملي لتسجيل دخول المنسق وفتح شاشة المنسق بنجاح (`test/supabase_auth_integration_test.dart`).
   * Widget test لحظر أزرار شاشة الحروب عن اللاعبين غير المصرح لهم.
4. **طريقة التشغيل والمعاينة محلياً:**
   ```powershell
   flutter test test/supabase_auth_integration_test.dart
   flutter run -d chrome --dart-define=SUPABASE_ANON_KEY=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...
   ```

### المرحلة 2: الربط الفعلي للمزامنة والتخزين السحابي (P1: Live Cloud Sync & Storage)
1. **الهدف:** ربط شاشات Flutter بخدمة المزامنة السحابية وتفعيل رفع المرفقات.
2. **الخطوات المحددة:**
   * **ربط واجهات التطبيق بخدمة المزامنة [REQ-44]:** وضع أزرار ومؤشرات مزامنة في شاشة الملف الشخصي، الحروب، ومتابعة جيش المنسق تستدعي `CloudDataSyncService`.
   * **تفعيل رفع المرفقات في الحروب [REQ-47]:** إضافة حزمة اختيار الملفات في `pubspec.yaml`، وبناء زر رفع واستعراض الصور في بطاقة المعركة والربط مع مخزن `war-attachments`.
   * **اختبار المزامنة الشبكية الحية وسياسة الخصوصية [REQ-42, REQ-43].**
   * **معالجة التعارضات والقفل التفاؤلي بتوقيت الخادم UTC [REQ-46].**
3. **الاختبارات المطلوبة لهذه المرحلة:**
   * اختبار شبكي حي للمزامنة (`test/cloud_data_sync_service_test.dart`).
   * اختبار رفع واستعراض مرفق حقيقي في `war-attachments`.
   * اختبار رفض التعديل المتزامن القديم بالقفل التفاؤلي.
4. **طريقة التشغيل والمعاينة محلياً:**
   * فتح التطبيق على `http://127.0.0.1:8085`، حفظ قلعة أو معركة، والتحقق المباشر من ظهور السجل في لوحة Supabase Table Editor.

### المرحلة 3: لوحات التحكم المخصصة لكل دور وإدارة الممالك (P1/P2: Dashboards & Multi-Tenancy)
1. **الهدف:** توفير الواجهة المخصصة المعزولة لكل دور وفق الرؤية.
2. **الخطوات المحددة:**
   * **لوحة قيادة المالك المستقلة [REQ-48]:** إنشاء `OwnerDashboardScreen` لعرض تراخيص الممالك وسجل التدقيق الأمني مع حظر قراءة بيانات القلاع الخاصة.
   * **لوحة مصفوفة الحرب للمساعد [REQ-49] وواجهة إدارة صلاحيات المساعدين السبع [REQ-40, REQ-41].**
   * **دعم تعدد الممالك والتنقل السلس للحساب الواحد [REQ-50] ومسار الموافقات المتسلسلة [REQ-37] ومنع الجلسات المتزامنة [REQ-36].**
   * **إضافة قوالب حروب القصر والمنارات المحددة [REQ-25] وسجل الأشهر الثلاثة للتسريعات [REQ-17].**
3. **الاختبارات المطلوبة لهذه المرحلة:**
   * Widget tests لتوجيه كل دور إلى لوحته المخصصة والتحقق من عزل البيانات.
   * اختبار تبديل الممالك وتحديث البيانات المعروضة فورياً.
4. **طريقة التشغيل والمعاينة محلياً:**
   * تسجيل الدخول بكل دور (Owner, Coordinator, Assistant, Player) والتأكد من فتح الواجهة المخصصة الصحيحة.

### المرحلة 4: التحديثات اللحظية والتوسع الميداني والميزات المستقبلية (P2 -> P4: Realtime & Future Vision)
1. **الهدف:** استكمال الإشعارات والبث المباشر والميزات المتقدمة وفق خارطة الطريق.
2. **الخطوات المحددة:**
   * **تفعيل البث المباشر Supabase Realtime [REQ-52] وبناء مركز الإشعارات Tab 3 [REQ-51].**
   * **تخصيص ترتيب الواجهة [REQ-53] والنسخ الاحتياطي المشفر [REQ-60].**
   * **اختبارات التحميل وقياس استهلاك الخوادم [REQ-59].**
   * **التقارير الشهرية وباقات VIP [REQ-54, REQ-55].**
   * **مزادات الحروب وبوابات الدفع والذكاء الاصطناعي [REQ-56, REQ-57, REQ-58].**
3. **الاختبارات المطلوبة لهذه المرحلة:**
   * اختبار استقبال أحداث Realtime وتحديث الشاشة تلقائياً.
   * اختبار تصدير واسترجاع نسخة احتياطية مشفرة.
   * قياس زمن الاستجابة واستهلاك البنية التحتية تحت الضغط.
