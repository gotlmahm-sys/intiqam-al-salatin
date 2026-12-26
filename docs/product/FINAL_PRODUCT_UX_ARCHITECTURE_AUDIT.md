# التقرير المركزي الشامل: تدقيق المنتج وتجربة المستخدم والمعمارية وتدفقات العمل + التصور النهائي + خطة الإغلاق

**المشروع:** انتقام السلاطين – انتقام جديد (`intiqam_flutter`)  
**التاريخ:** 2026-12-26  
**نقطة التوقف المرجعية:** [`PREVIEW_CHECKPOINT_2026_12_26.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/PREVIEW_CHECKPOINT_2026_12_26.md)  
**إصدار Firebase Preview المرجعي:** `8494722e40d9b4d4`  
**نتائج الاختبارات المرجعية:** `668/668` اختباراً، `dart analyze: No issues found`  
**نطاق المهمة:** تحليل وتصميم وتخطيط فقط (دون تعديل الكود أو الترحيلات أو القواعد أو الاتصال بـ Supabase Live).

---

## A. الملخص التنفيذي (Executive Summary)

رغم اكتمال المراحل الخمس البرمجية واجتياز `668/668` اختباراً و`dart analyze` بدون أخطاء، إلا أن الفحص الفعلي للكود والبنية والواجهات يثبت أن **النجاح التقني للاختبارات لم يُترجم إلى منتج نهائي متماسك بصرياً ووظيفياً** للأسباب الجذرية التالية:

1. **فجوة التصميم البصري والكثافة:** لا يزال التطبيق يحتفظ ببقايا التصميم القديم (مثل `AppTheme.threeDBlueInputBox` بتدرج أزرق وحدود `#3B82F6` وظلال، وحدود زرقاء حول أزرار وبطاقات، وتلميح `hintText: '0'` في حقول فارغة، وأيقونات `darkTheme` بلون `lightTextPrimary` الداكن `#172033` على خلفية داكنة).
2. **فجوة الصدق في Demo Mode:** تعرض `HomeScreen` نص `"حساب سحابي نشط ومفعل"` باللون الأخضر لأنها تفحص `session.userId.isNotEmpty` فقط، رغم أن `SupabaseService.client == null` في Demo Mode.
3. **تضخم الملفات الأحادية (Monolithic Screens):** شاشات مثل `EvolutionCalculatorScreen` (3,726 سطراً)، `TrainingCalculatorScreen` (>2,389 سطراً)، `MainNavigationShell` (1,662 سطراً)، `PlayerWarView` (1,645 سطراً)، و`OwnerDashboardScreen` (1,479 سطراً) تخلط العرض بالمنطق وتجعل التوسع وصيانة الهوية البصرية مكلفين.
4. **عدم تمايز Desktop vs Mobile في معظم لوحات الإدارة:** باستثناء `MainNavigationShell` و`CoordinatorWorkspaceScreen` (للتنقل) و`war_participants_and_entries_part.dart`, لا توجد بنية معلومات مستقلة للكمبيوتر مقابل الهاتف في `CoordinatorFeatureOverviewPanel` و`KingdomProtectionRankingPanel` و`DynamicTableDesignerScreen` و`AssistantWarMatrixScreen` و`KingdomOwnerDashboardScreen` و`OwnerDashboardScreen`.
5. **فجوات مرجعية بين الوثائق والكود:**
   - تشير `CURRENT_IMPLEMENTATION_REFERENCE.md` إلى شاشات غير موجودة فعلياً في `lib/` (`OwnerEvolutionManagementScreen`, `EvolutionTableEditorScreen`, `MonsterEnergyScreen`, `coordinator_army_screen.dart`).
   - تأجيل واجهة `Owner` لإدارة جداول التطوير يمنع صاحب المشروع عملياً من إضافة أو تعديل الجداول دون تعديل ملفات Dart (`seed_titan_*.dart`) أو استيراد JSON/SQL يدوياً.
   - تعارض إعدادات **مجد القلعة**: `CoordinatorLevelBounds()` الافتراضي يضع `maxGloryLevel = 5` بينما `player_castle_section.dart` و`kingdom_owner_dashboard_screen.dart` يستخدمان `1–70`، ولم يظهر `1–50` في الكود الحالي (قد يكون من لقطات قديمة أو مملكة مخصصة).

---

## B. خريطة وجرد جميع الشاشات الفعلية (Screen Inventory)

> تم الجرد بفحص جميع ملفات `lib/` الفعلية (`Select-String` + قراءة الملفات). الشاشات المذكورة في وثائق سابقة وغير موجودة في `lib/` موثقة في القسم J.

### B.1 شاشات المصادقة والدخول والتنقل العام

| الشاشة | المسار | الدور | طريقة الوصول | حالة الاكتمال | مشكلات التصميم والوظيفة | التعديل المقترح |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `AuthGate` | [`auth_gate.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/auth/widgets/auth_gate.dart) | الجميع | نقطة الدخول الرئيسية | مكتمل مع ملاحظة | يعزل `assistantKingdom` و`temporary/external` في `_buildDeferredRoleScreen`؛ يحتاج ربطاً نظيفاً عند التحول من Demo إلى Live | الإبقاء مع تفعيل مسارات Staging/Live في الحزمة 4 |
| `DemoRoleSelectorScreen` | [`demo_role_selector_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/auth/screens/demo_role_selector_screen.dart) | المعاينة (5 أدوار) | تلقائي عند `DEMO_MODE=true` | مكتمل (للمعاينة) | بطاقات اختيار طويلة متكررة؛ نموذج دخول تقليدي + قائمة أدوار مزدوجة | تبسيط بصري لشاشة اختيار الدور في المعاينة |
| `SupabaseAuthScreen` | [`supabase_auth_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/auth/screens/supabase_auth_screen.dart) | الجميع (Live) | `AuthGate` عند `DEMO_MODE=false` | مكتمل وظيفياً | غير قابل للاختبار الكامل بدون مشروع Staging/Live | الحفاظ عليه واختباره في الحزمة 4 |
| `AccountSwitcherDialog` | [`account_switcher_dialog.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/auth/widgets/account_switcher_dialog.dart) | الجميع | أيقونة تبديل الحساب في الهيدر | مكتمل | مكرر في عدة ترويسات مع زر تسجيل الخروج | توحيد نقطة الوصول في الترويسة/الإعدادات |
| `MainNavigationShell` | [`main_navigation_shell.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/main_navigation_shell.dart) | `Player` (وفتحها من المنسق) | `AuthGate` | مكتمل جزئياً | ملف ضخم (1,662 سطراً) يضم تبويب `تطوير القلعة` و`الإعدادات` مضمّنين داخله ببطاقات كبيرة وحدود زرقاء `1.8px` | تفكيك `_buildCastleEvolutionHub` و`_buildSettingsTab` إلى شاشات مستقلة مضغوطة |

### B.2 شاشات اللاعب (`Player`)

| الشاشة / القسم | المسار | طريقة الوصول | مصدر البيانات والخدمات | حالة الحفظ | الاكتمال | المشكلات الرئيسية | التعديل المقترح |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `HomeScreen` | [`home_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/home_screen.dart) | تبويب الرئيسية (Index 2) | `LocalPlayerProfileRepository`, `LocalWarRepository`, `LocalDataRequestRepository`, `NotificationService` | قراءة فقط | جزئي | تعرض "حساب سحابي نشط ومفعل" في Demo Mode؛ تفتقر لملخص الدرع والموارد والتسريعات والنشاطات؛ تعتمد على 4 بطاقات اختصار متكررة | تحويلها إلى لوحة قيادة شخصية حقيقية + إزالة إعلان السحابة الوهمي في Demo Mode |
| `PlayerProfileScreen` | [`player_profile_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/screens/player_profile_screen.dart) | تبويب بياناتي (Index 3) | `PlayerProfileRepository`, `CloudDataSyncService`, `UnifiedFeatureService` | محلي + سحابي اختياري | مكتمل جزئياً | تقتصر على 4 أقسام ثابتة فقط (قلعة، موارد، تسريعات، جيش) دون بنية دليل فئات قابل للتوسع | تحويلها إلى دليل فئات قابل للتوسع يحفظ الفئات الأربع + الفئات المعتمدة الإضافية |
| `PlayerCastleSection` | [`player_castle_section.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_castle_section.dart) | داخل `PlayerProfileScreen` | `PlayerProfileRepository`, `ActiveKingdomService` | حفظ صريح | جزئي | ملف كبير (1,278 سطراً)؛ عرض طويل؛ تضارب `CoordinatorLevelBounds.maxGloryLevel` الافتراضي (`5`) مع واجهة `1–70` | تقسيم إلى مجموعات مترابطة (الهوية، المستويات، الحماية، السمات، المملكة) وتوحيد حدود المجد |
| `PlayerResourcesSection` | [`player_resources_section.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_resources_section.dart) | داخل `PlayerProfileScreen` | `PlayerProfilePreferencesService`, `PlayerProfileRepository` | حفظ صريح + سجل | مكتمل | تكرار بطاقات الإدخال واختلاط عرض الإجمالي المباشر مع الشامل عند الضغط على المساحة الصغيرة | استبدال البطاقات بجدول مضغوط (`المورد \| مباشر \| الحقيبة \| الإجمالي`) وفصل الإجماليين بوضوح |
| `PlayerResourceChestsView` | [`player_resource_chests_view.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_resource_chests_view.dart) | زر الصناديق داخل الموارد | `PlayerProfilePreferencesService` | حفظ صريح | جزئي (`#2`) | يعتمد على القرار المفتوح `#2` (4 أم 7 فئات)؛ عرض مطوّل | دمجه في جدول مضغوط مع تبويب واضح للصناديق |
| `PlayerSpeedupsSection` | [`player_speedups_section.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_speedups_section.dart) | داخل `PlayerProfileScreen` | `SpeedupConsumptionRepository`, `PlayerProfilePreferencesService` | حفظ صريح + سجل | مكتمل | يضع `hintText: '0'` في الحقول الفارغة؛ توزيع الشبكة `Wrap` يحتاج ضبطاً أدق للوحدات والإجمالي | إزالة `hintText: '0'`، تحسين شبكة الفئات للهاتف، وإبراز الإجمالي وأزرار السجل/الإخفاء |
| `PlayerArmySection` | [`player_army_section.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_army_section.dart) | داخل `PlayerProfileScreen` | `PendingArmorService`, `PlayerProfilePreferencesService` | حفظ صريح + سجل | مكتمل | يجمع جدول الإدخال والتفاصيل بدون وضعين واضحين؛ حجم 1,152 سطراً | توفير وضعين (جدول شامل + تفصيلي حسب النوع) من نفس المصدر مع حفظ الرتب المعتمدة |
| `PlayerInventoryCatalogCard` | [`player_inventory_catalog_card.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_inventory_catalog_card.dart) | داخل `PlayerCastleSection` | `PlayerInventoryCatalog` | حفظ ضمن القلعة | جزئي (`OD-01`) | مدفونة داخل قسم القلعة رغم أنها تمثل 22 فئة حقيبة/أبطال/أسلحة | فصلها إلى فئة مستقلة في دليل بيانات اللاعب حسب قرار `OD-01` |
| `PlayerWarView` | [`player_war_view.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/widgets/player_war_view.dart) | تبويب الحرب (Index 0) | `OfflineFirstWarRepository` عبر `WarManagementScreen` | حفظ صريح للفترة | مكتمل جزئياً | ملف ضخم (1,645 سطراً)؛ كثافة بصرية غير متوازنة؛ تداخل في بطاقات الفترات والنتائج | تبسيط التخطيط إلى: ملخص الحرب + بطاقة الفترة النشطة + نتائج/سجل الفترة |
| `GoldCountFeatureScreen` | [`gold_count_feature_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/features/screens/gold_count_feature_screen.dart) | تبويب التطوير/الحاسبات | `UnifiedFeatureService` | حفظ + سجل + ترتيب | مكتمل | يستخدم `FeatureShellScaffold`؛ مكرر نوعاً ما كمدخل مستقل | الإبقاء وتوحيده ضمن دليل الميزات/البيانات |
| `ActiveMarchesFeatureScreen` | [`active_marches_feature_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/features/screens/active_marches_feature_screen.dart) | تبويب التطوير/الحاسبات | `UnifiedFeatureService` | حفظ + سجل | مكتمل | بنفس نمط `FeatureShellScaffold` | الإبقاء ضمن دليل الميزات |
| `TrainingCalculatorScreen` | [`training_calculator_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/training_calculator_screen.dart) | تبويب تطوير القلعة | `TrainingCalculatorEngine`, `CalculationRecordRepository` | حفظ سجل محلي | مكتمل | ملف ضخم (>2,389 سطراً)؛ يستخدم `threeDBlueInputBox`؛ رحلة إدخال ونتائج طويلة | إعادة هيكلة حسب الرحلة الموحدة الـ 6 وفصل الاعتماد الاختياري عن الحساب |
| `HealingCalculatorScreen` | [`healing_calculator_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/screens/healing_calculator_screen.dart) | تبويب تطوير القلعة | `HealingCalculatorEngine`, `CalculationRecordRepository` | حفظ سجل محلي | مكتمل | رحلة مطولة، عرض النتائج ببطاقات ونصوص طويلة بدل جداول ملخصة | توحيد الرحلة الـ 6 وعرض النتائج في جدول ملخص |
| `MarchSpeedupScreen` | [`march_speedup_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/screens/march_speedup_screen.dart) | تبويب تطوير القلعة | `MarchSpeedupCalculatorEngine` | حفظ سجل محلي | مكتمل (`#5` مفتوح) | معيار الخطة المثلى في الوضع العكسي ينتظر `#5` | توحيد الرحلة الـ 6 وإبراز خطط الضغطات في جدول |
| `EvolutionCalculatorScreen` | [`evolution_calculator_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/screens/evolution_calculator_screen.dart) | تبويب تطوير القلعة | `EvolutionTableRepository`, `EvolutionCalculationService` | محلي + سجل | جزئي | أضخم ملف في المشروع (3,726 سطراً)؛ يدمج اختيار الجدول + الحاسبة + اكتشاف الخصم + التخطيط معاً | تقسيمه إلى: مستعرض الجداول + حاسبة التطوير الموحدة + صفحة/وضع اكتشاف الخصم |
| `CalculationRecordsScreen` | [`calculation_records_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/screens/calculation_records_screen.dart) | من الحاسبات | `CalculationRecordRepository` | قراءة/حذف محلي | مكتمل | عرض السجلات ببطاقات متباعدة | ضغط البطاقات وعرض القيم الرقمية بجدول/صفوف مضغوطة |
| `PermissionCenterScreen` | [`permission_center_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/features/screens/permission_center_screen.dart) | تبويب الإعدادات | `UnifiedFeatureService` | حفظ فوري + سجل تدقيق | مكتمل | واجهة صالحة لكنها مبعثرة عن `PermissionSummaryScreen` | ربط أو توحيد مسار الدخول من الإعدادات |
| `PermissionSummaryScreen` | [`permission_summary_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/features/screens/permission_summary_screen.dart) | تبويب الإعدادات | `UnifiedFeatureService` | قراءة فقط | مكتمل | تكرار جزئي مع `PermissionCenterScreen` | دمجهما في شاشة واحدة بتبويبين (المركز + الملخص) |
| `BackupRestoreScreen` | [`backup_restore_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/screens/backup_restore_screen.dart) | تبويب الإعدادات | `LocalBackupService` | تصدير/استيراد JSON | مكتمل | `TabBarView` مقفل جيداً، لكن واجهة التصدير والاستيراد مطولة | تبسيط التخطيط وتحسين رسائل التحقق |
| `NotificationCenterScreen` | [`notification_center_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/notifications/screens/notification_center_screen.dart) | أيقونة الجرس في الهيدر | `NotificationService`, `UnifiedFeatureService` | تحديث حالة القراءة/الموافقة | مكتمل | — | تحسين كثافة البطاقات فقط |

### B.3 شاشات المنسق والمساعد وصاحب المملكة ومالك النظام

| الشاشة / اللوحة | المسار | الدور | طريقة الوصول | الاكتمال | مشكلات التصميم والوظيفة | التعديل المقترح |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `CoordinatorWorkspaceScreen` | [`coordinator_workspace_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/coordinator_workspace_screen.dart) | `Coordinator` | `AuthGate` | مكتمل جزئياً | `_buildWorkspaceHome` متطابقة بين Desktop وMobile (`maxWidth: 760` عمودي) ولا تستغل شاشة Desktop | تصميم لوحة قيادة Desktop متعددة الأعمدة مقابل بطاقات أولوية على Mobile |
| `CoordinatorFeatureOverviewPanel` | [`coordinator_feature_overview_panel.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/widgets/coordinator_feature_overview_panel.dart) | `Coordinator` | تبويب اللاعبون والطلبات | مكتمل | لا تفرق بين Desktop (جدول مقارنة متعدد الأعمدة) وMobile (بطاقات) | إضافة تخطيطين متمايزين باستخدام `LayoutBuilder >= 768` |
| `KingdomProtectionRankingPanel` | [`kingdom_protection_ranking_panel.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/widgets/kingdom_protection_ranking_panel.dart) | `Coordinator`, `Kingdom Owner` | تبويب اللاعبون والطلبات | جزئي (محلي في Demo) | الترتيب يعتمد على التخزين المحلي إن لم يتصل بـ Supabase؛ يحتاج جدولاً مضغوطاً على Desktop | ربط البيانات الحية في الحزمة 4 وتكييف العرض |
| `CoordinatorDataRequestsPanel` / `Screen` | [`coordinator_data_requests_panel.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/widgets/coordinator_data_requests_panel.dart) | `Coordinator`, `Kingdom Owner` | تبويب اللاعبون والطلبات | مكتمل | تكرار جزئي بين `CoordinatorDataRequestsScreen` و`CoordinatorDataRequestsPanel` | اعتماد اللوحة كمصدر واحد وإزالة الغلاف الزائد عند التوحيد |
| `WarManagementScreen` (+ 5 parts) | [`war_management_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/screens/war_management_screen.dart) | `Coordinator`, `Player` | تبويب الحروب / `MainNavigationShell` | مكتمل جزئياً | يعرض `PlayerWarView` للاعب و6 تبويبات للمنسق؛ التمييز بين Desktop وMobile موجود في `war_participants_and_entries_part` فقط؛ تسوية `war_settlements` معلقة (`OD-02`) | تعميم التمييز Desktop/Mobile على بقية التبويبات وحسم `OD-02` |
| `DynamicTableDesignerScreen` | [`dynamic_table_designer_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/dynamic_table_designer_screen.dart) | `Coordinator` | من إدارة الحروب | مكتمل جزئياً | ملف كبير (983 سطراً)؛ لا يميز Desktop vs Mobile؛ ينتظر `OD-05` و`OD-06` | فصل منطق بناء الجدول عن عرض Desktop/Mobile |
| `AssistantWarMatrixScreen` | [`assistant_war_matrix_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/screens/assistant_war_matrix_screen.dart) | `Assistant Coordinator` | `AuthGate` | مكتمل جزئياً | ملف ضخم (1,284 سطراً)؛ 3 تبويبات دون تكييف Desktop vs Mobile؛ فحص الصلاحيات سليم لكن يحتاج إخفاء/تعطيل أدق للأقسام غير المفوضة | إعادة تنظيمه بشريط أدوات مضغوط وتكييف Desktop/Mobile |
| `KingdomOwnerDashboardScreen` | [`kingdom_owner_dashboard_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/kingdom/screens/kingdom_owner_dashboard_screen.dart) | `Kingdom Owner` | `AuthGate` | مكتمل جزئياً | 4 تبويبات بـ `TabBarView`؛ تفتقر لقسم موحد للترتيب والمعدلات والمجموعات على مستوى المملكة؛ `maxGloryLevel` في الحوار مضبوط `1–70` | تقسيم واضح للوحة القيادة (نظرة عامة، الأعضاء والمنسقون، الطلبات والدرع، الإعدادات والمعدلات) |
| `OwnerDashboardScreen` | [`owner_dashboard_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/owner/screens/owner_dashboard_screen.dart) | `Owner` | `AuthGate` | مكتمل جزئياً | 3 تبويبات فقط (الممالك، الموافقات، التدقيق)؛ **لا توجد واجهة لإدارة جداول التطوير والمعدلات العامة أو القوالب الأساسية أو تعريف الفئات** | إضافة تبويب/شاشة لإدارة جداول التطوير والقوالب العامة في MVP (أو حسمها مع المالك) |

### B.4 النوافذ المنبثقة واللوحات المساندة (Dialogs, Sheets & Panels)

- `CoordinatorReviewQueuePanel` (`lib/war/widgets/coordinator_review_queue_panel.dart`) — مراجعة واعتماد/رفض إدخالات الحرب.
- `CoordinatorPlayerDetailSheet` (`lib/profile/widgets/coordinator_player_detail_sheet.dart`) — عرض تفاصيل اللاعب المصرح بها للمنسق.
- `FeatureStatisticsSheet` (`lib/features/widgets/feature_statistics_sheet.dart`) — إحصائيات الميزة.
- `PlayerFeatureComparisonDialog` (`lib/features/widgets/player_feature_comparison_dialog.dart`) — مقارنة لاعبين جنباً إلى جنب.
- `LiveEnemyRadarSheet` (`lib/war/widgets/live_enemy_radar_sheet.dart`) + `OpponentTacticalAlertsCard` — متابعة الخصوم والتنبيهات.
- `PostWarFeedbackPanel` (`lib/war/widgets/post_war_feedback_panel.dart`) — تقييم وملاحظات ما بعد الحرب.
- `SafeUnsafeBoxesPanel` (`lib/profile/widgets/safe_unsafe_boxes_panel.dart`) — تقسيم صناديق الموارد الآمنة وغير الآمنة.
- `CustomizeCardsOrderDialog` (`lib/core/widgets/customize_cards_order_dialog.dart`) — إعادة ترتيب بطاقات تبويب التطوير.
- `AppLogoutDialog` (`lib/core/widgets/app_logout_dialog.dart`) — تأكيد تسجيل الخروج.

---

## C. خريطة التنقل لكل دور (Navigation Map per Role)

```mermaid
flowchart TD
    Gate["AuthGate / DemoRoleSelectorScreen"]
    Gate -->|Owner| Own["OwnerDashboardScreen (3 Tabs: الممالك، الموافقات، التدقيق)"]
    Gate -->|Kingdom Owner| KO["KingdomOwnerDashboardScreen (4 Tabs: النظرة، المنسقون، الطلبات، الإعدادات)"]
    Gate -->|Coordinator| Coord["CoordinatorWorkspaceScreen (3 Main Tabs: القيادة، اللاعبون والطلبات، الحروب)"]
    Coord -->|Shortcut| MainShell["MainNavigationShell (معاينة واجهة اللاعب)"]
    Coord -->|Sub-route| TableDes["DynamicTableDesignerScreen"]
    Gate -->|Assistant Coordinator| Assist["AssistantWarMatrixScreen (3 Tabs مقيدة بالصلاحيات)"]
    Gate -->|Player| Player["MainNavigationShell (5 Tabs)"]
    Player --> T0["0: الحرب (WarManagementScreen -> PlayerWarView)"]
    Player --> T1["1: تطوير القلعة (الحاسبات + جداول التطوير + ميزات)"]
    Player --> T2["2: الرئيسية (HomeScreen)"]
    Player --> T3["3: بياناتي (PlayerProfileScreen: قلعة، موارد، تسريعات، جيش)"]
    Player --> T4["4: الإعدادات (الصلاحيات، النسخ الاحتياطي، المظهر، الخروج)"]
```

**ملاحظات التنقل الحرجة:**
- جميع `TabBarView` الستة في المشروع أصبحت تستخدم `NeverScrollableScrollPhysics()` (تحققنا من وجودها في `coordinator_workspace_screen.dart` وباقي الشاشات)، مما يعالج تعارض `CF-05` تقنياً.
- **ازدواجية أزرار الترويسة:** `PlatformTopHeader` يضع زر الرجوع + الرئيسية العامة + تبديل الحساب + الإشعارات + تسجيل الخروج في كل شاشة تقريباً، مما يزحم الشاشات الصغيرة (`360px`).

---

## D. نتائج الفحص البصري الفعلي (Visual Inspection Status)

- **حالة الخادم المحلي:** تم تشغيل خادم محلي لـ `build/web` (المبني بـ `DEMO_MODE=true`) على المنفذ المتاح `http://127.0.0.1:8099` دون المساس بالمنفذ `8085`.
- **نتيجة الفحص عبر المتصفح (`chrome_devtools` MCP):** **تعذر التنفيذ** بسبب خطأ تقني موثق:
  > `Could not find DevToolsActivePort for chrome at C:\Users\DELL\AppData\Local\Google\Chrome\User Data\DevToolsActivePort (ENOENT)`
  حيث أن عمليات Chrome المفتوحة على الجهاز لا تفعل منفذ التصحيح البعيد (`chrome://inspect/#remote-debugging`)، وبموجب القيود الصارمة لم يتم تعديل ملفات Chrome الشخصية أو إيقاف عمليات المستخدم، ولا يُدّعى أي فحص بصري لم يحدث.
- **المقاسات التي يتعين فحصها بصرياً فور تفعيل Remote Debugging في Chrome:** `360x800`, `390x844`, `430x932`, `768x1024`, `1280x800`, `1440x900` عبر الأدوار الخمسة.

---

## E. تقييم الشاشات الحرج (تحديد العيوب والأدلة من الكود)

1. **`lib/theme.dart` (الأسطر 218-241, 315, 406-435):**
   - `AppTheme.darkTheme` يضبط `iconTheme: const IconThemeData(size: 18, color: AppColors.lightTextPrimary)` — أيقونات داكنة على خلفية داكنة!
   - وجود `threeDBlueInputBox()` بتدرج أزرق وحد `#3B82F6` وظلال، مستخدمة في `TrainingCalculatorScreen:2389` و`KeyboardAccessoryBar:370`.
   - `ElevatedButton` و`FilledButton` لهما `side: BorderSide(color: AppColors.lightPrimaryActive)` مما يخلق حدوداً زرقاء دائمة.
2. **`lib/home_screen.dart` (الأسطر 575-620):**
   - يعرض `"حساب سحابي نشط ومفعل"` اعتماداً على `session.userId.isNotEmpty` فقط، وهو غير صحيح في Demo Mode.
   - لا يعرض ملخص الدرع/الحماية أو ملخص الموارد والتسريعات أو آخر النشاطات.
3. **`lib/profile/widgets/player_speedups_section.dart` (السطر 696):**
   - يمرر `hintText: '0'` لـ `UnifiedDecimalField`، مما يظهر صفراً بصرياً في الخانات الفارغة المخالفة لقاعدة `null != 0`.
4. **`lib/profile/models/player_profile.dart` (الأسطر 8, 19, 69) مقابل `player_castle_section.dart` (السطر 72):**
   - `CoordinatorLevelBounds()` الافتراضي يحدد `maxGloryLevel = 5` بينما `player_castle_section.dart` و`kingdom_owner_dashboard_screen.dart` يحددان الحد الأقصى `70`. ولم يُعثر في الكود الحالي على `1–50` (ما يعني أن `1–50` مصدرها لقطات سابقة قبل رفع الحد إلى `70`).

---

## F. تقييم مقترحات ChatGPT للتصميم والبدائل المقترحة

| # | المجال | التقييم | التفصيل والمقارنة بالواقع الفعلي والبديل المقترح |
| :-: | :--- | :---: | :--- |
| **1** | **الهوية البصرية** | **موافق** | الألوان المعتمدة (`#1746A2`, `#145DE0`, `#F5F6F9`, `#FFFFFF`, `#F1F3F7`, `#172033`) موجودة جزئياً في `lib/theme.dart`، لكن يجب حذف `threeDBlueInputBox`، إزالة الحدود الزرقاء الدائمة على الأزرار/البطاقات، إصلاح لون أيقونات Dark Mode، وإزالة `hintText: '0'`. |
| **2** | **كثافة العرض** | **موافق مع تعديل** | المقاسات المقترحة مطابقة لـ `AppTheme._tabularTextTheme` (`11–19px`). **التعديل:** الحفاظ الصارم على حد اللمس `>= 44x44px` لكل الأزرار التفاعلية وحقول الإدخال (`44–48px`) دون تصغير يضر اللمس في الجداول المضغوطة على الهاتف. |
| **3** | **الصفحة الرئيسية للاعب** | **موافق مع تعديل** | تحويل `HomeScreen` من بطاقات اختصار إلى Dashboard شخصي ضروري جداً. **التعديل:** عرض ملخص القلعة + الدرع + الموارد/التسريعات + المهام + الحروب النشطة + حاسبات سريعة؛ مع استبدال عبارة السحابة في Demo Mode بشعار واضح `"وضع المعاينة المحلي — غير متصل بالسحابة"`. |
| **4** | **بيانات اللاعب** | **موافق** | الإبقاء على الفئات الأربع الأساسية في شريط علوي سريع (القلعة، الموارد، التسريعات، الجيش)، وإخراج الفئات الإضافية المعتمدة (مثل الحقيبة 22 فئة في `PlayerInventoryCatalogCard` وغيرها حسب قرار `OD-01`) إلى دليل فئات قابل للتوسع (`FeatureDefinition` / بطاقات دليل) دون تعديل شاشة القلعة عند إضافة فئة جديدة. |
| **5** | **الموارد** | **موافق مع تعديل** | جدول مضغوط (`المورد \| مباشر \| الحقيبة \| الإجمالي`) أفضل بكثير من البطاقات المتكررة على الهاتف والكمبيوتر. **التعديل:** وضع صفوف الصناديق المستقلة في تبويب/قسم فرعي واضح مع شريط ملخص علوي يفصل بصرياً بين **(الإجمالي المباشر + الحقيبة)** و**(الإجمالي الشامل للصناديق)** في خانتين منفصلتين تماماً لمنع الخلط. |
| **6** | **التسريعات** | **موافق** | شبكة مضغوطة من 3 أعمدة على الهاتف (`360–430px`) ومكون `Wrap`/Grid منضبط مع شريط أدوات علوي مدمج (نوع التسريع، الإجمالي، إخفاء/إظهار الفئات، السجل، الحفظ) وإزالة `hintText: '0'`. |
| **7** | **الجيش** | **موافق** | توفير وضعين (جدول شامل للمقارنة والإدخال السريع + عرض تفصيلي حسب نوع الجيش الـ 4) يقرآن من نفس الحالة ومصدر البيانات (`PlayerArmySection`)، مع الحفاظ الصارم على الرتب المعتمدة وعدم تفعيل الرتب المعطلة. |
| **8** | **القلعة** | **موافق** | إعادة التنظيم في مجموعات مترابطة واضحة (الهوية والثابت، المتغيرات والمستويات، الحماية والدرع، السمات والوحوش، المملكة والتحالف). **تحقق تعارض المجد:** الكود الحالي (`player_castle_section.dart` و`kingdom_owner_dashboard_screen.dart`) يعتمد `1–70`، بينما الافتراضي في `CoordinatorLevelBounds()` هو `5`؛ و`1–50` لم يعد موجوداً بالكود (من صور قديمة). يجب توحيد الافتراضي إلى `70` بعد تأكيد المالك. |
| **9** | **الحاسبات** | **موافق** | توحيد الرحلة الـ 6 خطوات (الهدف -> مصدر البيانات -> المعدل -> الحساب -> النتائج الجدولية -> حفظ السجل / اعتماد اختياري للمخزون) يحل تضخم `Training/Healing/Evolution` ويمنع تعديل المخزون تلقائياً قبل الاعتماد الصريح. |
| **10** | **جداول التطوير والخبراء** | **يوجد بديل أفضل** | **تقييم التأجيل:** نعم، تأجيل واجهة `Owner` لإدارة جداول التطوير يمنع صاحب المشروع عملياً من إضافة أو تحديث الجداول بنفسه دون تعديل الكود (`seed_titan_*.dart`). **التوصية في MVP:** إدراج شاشة إدارة جداول مبسطة لـ `Owner` (إضافة/تعديل/استيراد JSON-TSV/نشر نسخة `vN`) بدلاً من تأجيلها بالكامل، وفصل مستعرض الجداول والخبراء عن حاسبة التطوير. |

---

## G. ما سنحافظ عليه

- البنية المعيارية النقية للمحركات (`TrainingCalculatorEngine`, `HealingCalculatorEngine`, `MarchSpeedupCalculatorEngine`, `EvolutionCalculationService`, `WarStatsEngine`).
- عزل النيزك والتدريع (`PendingArmorService`) ومنع تدريب `armored`.
- عزل التخزين المحلي (`StorageScopeResolver`) وسياق المملكة النشطة (`ActiveKingdomService`).
- سياسات `RBAC` و`RLS` و`Default Deny` و`Explicit Deny` وقفل `TabBarView` (`NeverScrollableScrollPhysics`).
- قاعدة `null != 0` والتوقيت الموحد (`UTC` خادماً، `GMT 24h` عرضاً).

## H. ما سنعيد تصميمه

- `lib/theme.dart`: إزالة `threeDBlueInputBox`، إزالة الحدود الزرقاء الدائمة، إصلاح `darkTheme.iconTheme`.
- `HomeScreen`: تحويلها إلى لوحة قيادة شخصية متكاملة وصادقة في Demo Mode.
- `PlayerProfileScreen` وأقسامها: دليل فئات قابل للتوسع، جدول موارد مضغوط، شبكة تسريعات بدون `hintText: '0'`، وضعان للجيش، ومجموعات قلعة مترابطة.
- شاشات الحاسبات (`Evolution`, `Training`, `Healing`, `March`): تفكيك الملفات الضخمة وتطبيق الرحلة الموحدة ذات الـ 6 خطوات وجداول النتائج.
- واجهات `Coordinator` و`KingdomOwner` و`Assistant` و`Owner`: تكييف Desktop متعدد الأعمدة مقابل Mobile بطاقات الأولوية.

## I. ما سنضيفه

- واجهة `Owner` مبسطة لإدارة جداول التطوير والإصدارات (مستحسن بشدة ضمن MVP).
- ويدجت/حالة `Demo Mode Banner` صريحة تمنع أي التباس مع الاتصال السحابي.
- مكون موحد لحالات الواجهة الخمس (`AppStateView`: Loading / Empty / Error / Offline / Success).
- خطوة/زر صريح ومفصول لـ **"اعتماد العملية وتحديث المخزون"** في الحاسبات بعد عرض النتيجة.

## J. ما سندمجه أو نحذفه بعد التحقق

- **دمج:** `PermissionCenterScreen` + `PermissionSummaryScreen` في شاشة صلاحيات واحدة بتبويبين.
- **دمج:** `CoordinatorDataRequestsScreen` + `CoordinatorDataRequestsPanel` في نقطة عرض واحدة.
- **تنظيف مرجعي:** إزالة الإشارات الوثائقية لشاشات غير موجودة في `lib/` (`OwnerEvolutionManagementScreen`, `EvolutionTableEditorScreen`, `coordinator_army_screen.dart`, `MonsterEnergyScreen`) أو حسم مصيرها.
- **مراجعة الاستخدام:** `PlayerCoordinatorSharingService` (إن وُجدت بقايا) وتوحيد المسار عبر `UnifiedFeatureService`.

## K. ما سنؤجله (Post-MVP)

- `Kingdom Assistant` و`Temporary/External Player` (معزولة حالياً في `AuthGate`).
- تعدد القلاع (`Farms` - `D-112`).
- المزادات وبوابات الدفع (`D-107`) والذكاء الاصطناعي و`OCR` (`D-108` / `knowledge-ai-assistant`).
- السيطرة التراكمية في حرب الـ 12 ساعة (`#6`) لحين تزويد قواعدها.

---

## L. خريطة مصادر البيانات والخدمات (Architecture & Data Sources)

| الخدمة / المستودع | الدور المعماري | الحالة والملاحظات |
| :--- | :--- | :--- |
| `UnifiedFeatureService` | المصدر الموحد لقيم الميزات، الخصوصية، والترتيب | مستخدم فعلياً؛ يحتاج ربطاً أوضح بدليل فئات اللاعب |
| `PlayerProfileRepository` | حفظ وقراءة ملف القلعة والموارد والتسريعات محلياً | مستقر مع `StorageScopeResolver` |
| `CloudDataSyncService` | المزامنة الاختيارية بين المحلي وSupabase | يجب تعطيل رسائل النجاح السحابي الوهمية في Demo Mode |
| `DynamicWarTablesService` | القوالب الديناميكية للمنسق وجداول الخصوم | محلي + سحابي؛ يحتاج ضبط `OD-05` و`OD-06` |
| `OfflineFirstWarRepository` / `WarRepository` | مستودع الحروب والفترات والإدخالات | جيد في الحروب؛ يحتاج حسم `#12` (Offline Queue) و`#8` (Optimistic Lock UI) |
| `PlayerDataAuditService` | تدقيق تغييرات بيانات اللاعب | مراجعة تفعيل العرض في سجل اللاعب |
| `EvolutionTableRepository` | جداول التطوير وإصداراتها (`vN`) | يفتقر لواجهة `Owner` للتحرير والنشر المباشر |
| `BootstrapContextService` | تجميع سياق البدء عند تسجيل الدخول | مخصص لـ Live/Staging؛ معطل في Demo Mode |

---

## M. الفجوات الوظيفية الحقيقية

1. **موجودة فعلياً:** الدخول التجريبي، إدارة بيانات القلعة/الموارد/التسريعات/الجيش، النيزك والتدريع، الحاسبات النقية، جداول التطوير للقراءة، إدارة الحرب والفترات والمراجعة، المصادقة السحابية ككود.
2. **موجودة جزئياً:** تجربة المنسق المتمايزة Desktop vs Mobile (في المشاركين فقط)، دليل فئات اللاعب القابل للتوسع، فصل اعتماد الحاسبات عن الحساب، لوحة القيادة الشخصية في `HomeScreen`.
3. **مخطط لها (ناقص التنفيذ):** واجهة `Owner` لإدارة جداول التطوير، توحيد مكونات الحالات الخمس والجداول المضغوطة، التحقق البصري الفعلي في المتصفح.
4. **مؤجلة:** تعدد القلاع، `Kingdom Assistant`، المزادات، AI/OCR، السيطرة التراكمية الـ 12 ساعة.
5. **تحتاج قرار صاحب المشروع:** البنود المدرجة في القسم N.

---

## N. القرارات المطلوبة من صاحب المشروع

1. **إدراج واجهة `Owner` لإدارة جداول التطوير في MVP:** هل نضيف شاشة إدارة مبسطة للمالك الآن ليتمكن من إضافة/نشر الجداول بنفسه؟
2. **حد مجد القلعة (`gloryLevel`):** تأكيد اعتماد `1–70` وتصحيح القيمة الافتراضية `5` في `CoordinatorLevelBounds()`.
3. **القرارات المفتوحة السابقة المؤثرة على الإغلاق:**
   - `#2`: فئات صناديق الموارد (4 أم 7 فئات).
   - `#3`: قاعدة تقريب كسور 100%.
   - `#4`: سياسة سجل التسريعات والتصفير.
   - `#5`: معيار الخطة المثلى في حاسبة المسيرة.
   - `#7`: صلاحية رؤية «أسرع معدل في المملكة».
   - `#8`, `#9`, `#10`, `#11`, `#12`: التعديل المتزامن، سحب الموافقة أثناء الحرب، نقل اللاعب، تحديث الجداول، وOffline Queue.
   - `OD-01`: عمق حقول الأبطال/الأختام/الحقيبة في MVP.
   - `OD-02 (Q-36)`: آلية تسوية الحرب (`war_settlements`).
   - `OD-05`, `OD-06`: حقل `Date/Time` وتوافق `schema_version` في القوالب.

---

## O. التصور النهائي لكل دور (Target Experience)

- **Owner:** إدارة الممالك والتراخيص + الموافقات + **إدارة جداول التطوير والقوالب العامة** + سجل التدقيق والقياسات (معزول تماماً عن مخزون اللاعبين).
- **Kingdom Owner:** لوحة إدارة المملكة `#` + الأعضاء والتحالفات + تعيين المنسقين والمساعدين + طلبات الانضمام + ترتيب الدروع والمعدلات والمجموعات.
- **Coordinator:**
  - **Desktop (`>= 768px`):** شريط جانبي + لوحة قيادة متعددة الأعمدة + جداول مقارنة واسعة بتثبيت الرأس وعمود اللاعب + إجراءات مراجعة جماعية.
  - **Mobile (`< 768px`):** شريط سفلي + بطاقات أولوية (المعلق والناقص أولاً) + `BottomSheet` للتفاصيل والإدخال بالنيابة بأهداف لمس `>= 44px`.
- **Assistant Coordinator:** واجهة مطابقة في البساطة لموبايل/كمبيوتر المنسق لكنها تعرض **فقط** المجموعات والميزات والأعمدة المفوضة ضمن `expires_at` وتخفي ما عدا ذلك.
- **Player:** لوحة قيادة حقيقية في `HomeScreen` + دليل فئات مرن في `بياناتي` + رحلة حاسبات وجداول تطوير موحدة + واجهة حرب ميدانية مبسطة.

---

## P. المكونات المشتركة المستهدفة (Unified Shared Components)

| المكون | الموجود حالياً | القرار | الشاشات المستفيدة |
| :--- | :--- | :--- | :--- |
| `AppStateView` (حالات 5) | مكرر يدوياً في كل شاشة | **إضافة/توحيد** | جميع الشاشات |
| `UnifiedDecimalField` / `MultiplierInputField` | موجود مع `hintText: '0'` في أماكن | **تعديل وتعميم** | الموارد، التسريعات، الجيش، الحاسبات |
| `CompactInputTable` | `DataTable` مبعثرة | **توحيد** | الموارد، الجيش، الجداول الديناميكية |
| `PlatformTopHeader` / `SubPageHeader` | موجودان مع تداخل أزرار | **تعديل وتخفيف** | جميع الشاشات |
| `CloudSyncStatusBadge` | يعطي حالة متفائلة في Demo | **تعديل** (دعم Demo Mode) | الهيدر والرئيسية |
| `CalculatorJourneyScaffold` | غير موجود (كل حاسبة منفردة) | **إضافة** | التدريب، العلاج، المسيرة، التطوير |

---

## Q. تقييم المهارات السابقة وخطة التنفيذ المجمعة (4 حزم عمل)

### لماذا لم تُنتج المهارات السابقة واجهة نهائية؟
1. **غياب الفحص البصري الفعلي في البوابات:** الاعتماد على `dart analyze` وWidget Tests (التي تتحقق من وجود الـ Key لا من جودة التخطيط والكثافة).
2. **تطبيق القواعد جزئياً:** حُدّثت الألوان في `theme.dart` وبقيت `threeDBlueInputBox` والبطاقات الضخمة داخل الشاشات.
3. **غياب مكون الرحلات الموحدة:** كل شاشة بُنيت كوحدة معزولة بمئات الأسطر دون فرض مكونات مشتركة مضغوطة.
*(التحسين المقترح للمهارات لاحقاً: إضافة بوابة تحقق بصري فعلي وتجربة رحلة مستخدم كاملة في `testing-and-quality-gates` و`ui-ux-design-system`).*

### خطة الإغلاق عبر 4 مجموعات عمل (4 برومبتات تنفيذية فقط)

| المجموعة | النطاق | الملفات والخدمات المتأثرة | الاعتماديات | المهارات المطلوبة | معايير القبول والاختبارات |
| :---: | :--- | :--- | :--- | :--- | :--- |
| **1** | **التصميم المشترك ومنظومة اللاعب والحاسبات والتطوير** | `lib/theme.dart`, `HomeScreen`, `PlayerProfileScreen` وأقسامها، الحاسبات الـ 4، `EvolutionCalculatorScreen`، المكونات المشتركة | اعتماد القرارات `#2,#3,#4,#5,#7`, `OD-01`, حد المجد | `ui-ux-design-system`, `arabic-rtl-and-responsive`, `flutter-architecture-and-state` | إزالة `threeDBlueInputBox` و`hintText:'0'` ورسالة السحابة في Demo؛ توحيد رحلة الحاسبات؛ اختبارات Widget/Unit + فحص بصري |
| **2** | **منظومة Owner وKingdom Owner وCoordinator وAssistant** | `OwnerDashboardScreen`, `KingdomOwnerDashboardScreen`, `CoordinatorWorkspaceScreen`, `AssistantWarMatrixScreen`, `WarManagementScreen`, `DynamicTableDesignerScreen` | المجموعة 1 + حسم واجهة Owner للجداول و`OD-02`, `OD-05`, `OD-06` | `war-operations-and-coordinator-ux`, `data-tables-and-custom-templates`, `auth-rbac-and-rls-security` | فصل فعلي Desktop vs Mobile في جميع لوحات الإدارة؛ عزل صلاحيات المساعد؛ اختبارات Responsive وRBAC |
| **3** | **التكامل الوظيفي وترابط البيانات وتجربة الاستخدام** | ربط المخزون بالحاسبات (الاعتماد الاختياري)، السجلات الموحدة، المجموعات والحروب، وتنظيف الشاشات المدمجة | المجموعتان 1 و2 | `testing-and-quality-gates`, `flutter-architecture-and-state` | نجاح رحلات المستخدم الكاملة E2E (`موارد -> حاسبة -> سجل -> اعتماد اختياري -> منسق`) + `flutter test` كامل |
| **4** | **Supabase Staging والمصادقة الفعلية والصلاحيات والمزامنة** | `AuthGate`, `SupabaseAuthScreen`, `CloudDataSyncService`, `BootstrapContextService`, `RLS` على Staging | المجموعة 3 + مشروع Supabase Staging معزول | `auth-rbac-and-rls-security`, `supabase-postgres-and-data`, `performance-and-operations` | اختبارات RLS والمصادقة الفعلية وتجديد الجلسة كل 12 ساعة وجاهزية الإطلاق |

---

## R. معايير القبول الوظيفية والبصرية النهائية

- `dart analyze` = `0 issues` ونجاح 100% من `flutter test` دون تخطي.
- تطابق الألوان مع `#1746A2` و`#F5F6F9` و`IBM Plex Sans Arabic` في الوضعين الفاتح والداكن دون أي أيقونة منخفضة التباين.
- عدم ظهور `0` في الخانات الفارغة، وعدم ظهور أي حالة اتصال سحابي ناجح في Demo Mode.
- خلو الشاشات من Overflow على جميع المقاسات (`360x800` حتى `1440x900`) وأهداف لمس `>= 44x44px`.
- فحص بصري فعلي موثق بالصور عبر المتصفح للأدوار الخمسة قبل اعتماد الإطلاق.

## S. المخاطر والاعتماديات

1. **خطر تأخر حسم القرارات المفتوحة:** يوقف أجزاء من الحاسبات (`#5`) والصناديق (`#2`) وتسوية الحرب (`OD-02`).
2. **خطر تعديل الملفات الضخمة دفعة واحدة:** يُعالج بالتفكيك التدريجي داخل كل مجموعة عمل مع الحفاظ على الواجهات والاختبارات الحالية.
3. **خطر غياب الفحص البصري:** يجب تفعيل Chrome Remote Debugging قبل بدء تنفيذ المجموعة 1 لضمان التحقق البصري الفعلي.
