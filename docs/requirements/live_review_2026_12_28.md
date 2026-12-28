# مراجعة الموقع المباشرة — 28 ديسمبر 2026

> هذا الملف يوثّق المتطلبات والتصحيحات الناتجة عن المراجعة المباشرة بتاريخ 2026-12-28، وحالة كل بند بأمانة دون ادعاء اكتمال أي بند غير متحقق منه.

## 1. ملخص البوابات (Gates)

- **المرحلة A (التشغيل والتنقل):** مكتملة محليًا. تم تحديد عنوان Wi-Fi الحقيقي (`192.168.1.6`) واستبعاد عنوان WSL الوهمي (`172.18.208.1`).
- **المرحلة B (نظام التصميم والمكونات المشتركة):** منفذة جزئيًا ومتحققة للمكونات الأساسية (`UnifiedSaveConfirmButton` أخضر ومدمج في المنتصف، `CompactPopupMenu` مدمج).
- **المرحلة C (الرئيسية):** مكتملة ومختبرة محليًا (إزالة الشريط الأزرق، إزالة أيقونة الحساب المحفوظ، قوة القتال باللون الأسود الداكن `#111827` وحجم أكبر، حالة زر البحث النشط بالأزرق).
- **المرحلة D (بياناتي):** نُفّذت التصحيحات الأساسية للقلعة والموارد والتسريعات والجيش وأخرى، ورُبط محرك الصناديق الاختيارية بواجهة `OptionalBoxesCalculatorView`. **متوقف هنا بانتظار اعتماد المستخدم قبل بدء حاسبتي التدريب والعلاج.**
- **المرحلة E (الإحصائيات والترتيب والمشاركة):** التحقق من منطق الزيادات/النقصانات في `UnifiedFeatureService`. فرض الصلاحيات الحقيقي على مستوى الخادم يحتاج `Supabase Staging`.
- **المراحل F–I (صفحة التطوير، حاسبة التدريب، حاسبة العلاج، معلومات التطوير):** **معلقة** بانتظار اعتماد المستخدم لنتائج إصلاح **بياناتي** وفق بند 03.

## 2. سجل المتطلبات

| Requirement ID | المتطلب / التصحيح | الملفات المسؤولة | الحالة |
|---|---|---|---|
| RUN-001 | فتح الموقع من متصفح جديد دون شاشة سوداء | `web/index.html`, `lib/auth/widgets/auth_gate.dart` | IMPLEMENTED_UNVERIFIED (محليًا يعمل؛ Safari على iPhone فعلي لم يُختبر) |
| RUN-002 | الضغط على دور اللاعب ينتقل إلى الرئيسية | `lib/auth/widgets/auth_gate.dart` | VERIFIED (Unit/Widget) |
| RUN-003 | اختبار الأدوار الخمسة | `lib/auth/widgets/auth_gate.dart` | IMPLEMENTED_UNVERIFIED |
| RUN-005 | الخطوط والأيقونات دون مربعات مفقودة | `build/web` | PARTIALLY_IMPLEMENTED (تم البناء بـ `--no-tree-shake-icons` بسبب مسار عربي) |
| UI-001 | قوائم منبثقة مدمجة | `lib/core/widgets/compact_popup_menu.dart` | VERIFIED (Widget Test) |
| UI-002 | زر حفظ/تأكيد أخضر مدمج وفي المنتصف | `lib/core/widgets/unified_form_fields.dart` | VERIFIED (Widget Test) |
| HOME-001 | قوة القتال باللون الأسود الداكن `#111827` وحجم أكبر | `lib/home_screen.dart` | VERIFIED (Widget Test) |
| HOME-002 | أزرار آخر عمليات البحث والأكثر بحثًا تتحول للأزرق عند الفتح | `lib/home_screen.dart` | VERIFIED (Widget Test) |
| HOME-003 | إزالة الشريط الأزرق العلوي وأيقونة الحساب المحفوظ من واجهة اللاعب | `lib/auth/widgets/auth_gate.dart`, `lib/home_screen.dart` | VERIFIED (Widget Test) |
| CASTLE-001 | حذف الاسم المؤقت من الواجهة والإعدادات دون حذف تاريخه من القاعدة | `lib/profile/widgets/player_castle_section.dart` | IMPLEMENTED_UNVERIFIED |
| CASTLE-002 | التحكم المستقل في إظهار/إخفاء حقول البيانات الأساسية | `lib/profile/widgets/player_castle_section.dart` | IMPLEMENTED_UNVERIFIED |
| CASTLE-003 | إزالة مضاعف الفيالق من العنوان وربطه بالإعدادات | `lib/profile/widgets/player_castle_section.dart` | IMPLEMENTED_UNVERIFIED |
| CASTLE-004 | الدرع ومضاد التجسس يظهر `غير مفعل` فقط عند عدم التفعيل | `lib/profile/widgets/player_castle_section.dart` | IMPLEMENTED_UNVERIFIED |
| CASTLE-005 | ملاحظة `أحمر 25%` ضمن فئات تسريع المسيرة | `lib/profile/widgets/player_castle_section.dart` | BLOCKED (بانتظار حسم المستخدم) |
| RES-001 | جدول واحد مدمج: `المورد | المباشر | الحقيبة | الإجمالي` | `lib/profile/widgets/player_resources_section.dart` | IMPLEMENTED_UNVERIFIED |
| RES-002 | إزالة زر السجل المستقل من أعلى الموارد | `lib/profile/widgets/player_resources_section.dart` | IMPLEMENTED_UNVERIFIED |
| SPD-001 | تسميات عربية للمدد بدل `1M/5M/1H` وصف إجمالي أزرق بنص أبيض | `lib/profile/widgets/player_speedups_section.dart` | IMPLEMENTED_UNVERIFIED |
| SPD-002 | إزالة الإطار الداخلي المزدوج لخلايا التسريعات | `lib/profile/widgets/player_speedups_section.dart` | IMPLEMENTED_UNVERIFIED |
| ARMY-001 | إزالة أزرار السجل والقوالب المكررة من الجيش الشخصي | `lib/profile/widgets/player_army_section.dart` | IMPLEMENTED_UNVERIFIED |
| OTHER-001 | تصحيح `اللفافات المعتمدة` إلى `لفافات التعزيز` | `lib/profile/widgets/player_others_section.dart` | IMPLEMENTED_UNVERIFIED |
| OTHER-002 | `قطرات ممالك = الماء السحري + floor(دمعة البطل / 500)` | `lib/profile/widgets/player_others_section.dart` | VERIFIED (Unit Check) |
| OPT-001 | محرك الصناديق الاختيارية + واجهة `OptionalBoxesCalculatorView` | `lib/profile/services/optional_box_engine.dart`, `lib/profile/widgets/optional_boxes_calculator_view.dart` | VERIFIED (Unit + Widget) |
| OPT-002 | معاملات بقية الصناديق الاختيارية غير صندوق المصباح | — | BLOCKED (مطلوب معاملات مؤكدة من المالك) |
| TR-CALC / HEAL-CALC | حاسبتا التدريب والعلاج (المراحل G و H) | `lib/calculators/` | NOT_IMPLEMENTED (معلّق بانتظار اعتماد بياناتي) |
| DEV-INFO | معلومات التطوير والأبطال والبطاقات والأسلحة (المرحلة I) | `lib/evolution/` | NOT_IMPLEMENTED (معلّق بانتظار اعتماد بياناتي وبيانات المصدر الأصلية) |
