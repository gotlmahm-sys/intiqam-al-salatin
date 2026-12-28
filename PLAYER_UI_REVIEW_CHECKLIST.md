# قائمة مراجعة وتنفيذ واجهة اللاعب — PLAYER_UI_REVIEW_CHECKLIST

> آخر تحديث: 2026-12-28
> نقطة الاستعادة الآمنة: `backup-pre-player-ui-20261228` (`069155435f0e75046770097e0aeed0dbab27c5e4`)
> آخر Commit قبل التنفيذ: `e38bf23`
> معرف البناء الجديد: `e38bf23-player-ui-20261228`
> الوضع الحالي: `DEMO_MODE=true` (لم تُمس Supabase Live أو Firebase Live)

| # | القسم / المتطلب | الحالة | الملفات المعدلة | الاختبار الإثباتي | النتيجة | ملاحظات / قيود |
|---|----------------|--------|----------------|-------------------|---------|----------------|
| 1.1 | فحص المشروع وحالة Git وآخر Commit | منفذ ومختبر | Git workspace | `git status`, `git log -n 5` | ناجح | آخر Commit: `e38bf23`، حُفظت كل تعديلات المستخدم |
| 1.2 | فحص الخوادم المحلية وIP الشبكة | منفذ ومختبر | `build/web`, `build/web_preview`, `8080/8899` | `Get-NetTCPConnection`, `Get-NetIPAddress` | ناجح | IPv4 الحالي: `192.168.1.6` |
| 1.3 | إنشاء نقطة استعادة آمنة | منفذ ومختبر | branch `backup-pre-player-ui-20261228` | `git stash create` + `git branch` | ناجح | لم يُمس مجلد العمل |
| 2.1 | القيود الإلزامية (لا Live DB / لا Live Deploy / حفظ تبويب أخرى) | منفذ ومختبر | كل الملفات | مراجعة diff | ناجح | لم يُعدل `player_others_section.dart` |
| 3.1 | توحيد أزرار الحفظ والتأكيد بلون أخضر واضح + مكون مشترك | منفذ ومختبر | `lib/theme.dart`, `lib/core/widgets/unified_form_fields.dart` | `UnifiedSaveConfirmButton يستخدم اللون الأخضر الواضح` | ناجح | `AppColors.confirmGreen` (`#15803D`) |
| 3.2 | تنسيق الأرقام والوحدة على يسار الرقم في RTL (`450 ألف`, `1.5 مليون`, `2.4 مليار`, `150 ساعة`) | منفذ ومختبر | `lib/core/widgets/unified_arabic_number.dart` | `formatParts`, `formatHoursParts`, `UnifiedQuantityDisplay` | ناجح | `unitDx < numDx` متحقق في الاختبار |
| 3.3 | منع اعتبار الحقل الفارغ صفراً في الحقول الموحدة | منفذ ومختبر | `lib/core/widgets/keyboard_accessory_bar.dart` | `UnifiedDecimalField يعيد null عند الفراغ وليس 0` | ناجح | يعيد `null` بدل `0.0` |
| 3.4 | علامة صح لإغلاق لوحة المفاتيح وتأكيد الإدخال على iPhone Safari | منفذ ويحتاج اختبارًا يدويًا | `lib/core/widgets/keyboard_accessory_bar.dart` | إعادة تفعيل `KeyboardAwareFormScope` | منفذ | يلزم اختبار فعلي على جهاز iPhone Safari |
| 5.1 | إزالة علامة `#` بجوار رقم المملكة + تمييز القوة القتالية الكاملة | منفذ ومختبر | `lib/home_screen.dart` | مراجعة الكود + `formatFullNumber` | ناجح | `AppColors.powerAccent` للقوة القتالية دون اختصار |
| 6.1 | بيانات القلعة الأساسية + زر حفظ أخضر موحد | منفذ ومختبر | `lib/profile/widgets/player_castle_section.dart` | `UnifiedSaveConfirmButton` | ناجح | فرض عدم تكرار UID من الباك إند يحتاج ربطاً لاحقاً |
| 6.2 | حجم الفيالق والحشد في جدول مدمج (الحالة / حجم الفيالق / حجم الحشد) | منفذ ومختبر | `lib/profile/widgets/player_castle_section.dart` | `PlayerProfileScreen` (320-430px) | ناجح | تم إزالة `_legionFieldLabels` غير المستخدمة وإصلاح overflow على 320px |
| 6.4 | درع الحماية: اختيارات سريعة (8 ساعات، 24 ساعة، 3 أيام) وحساب من UTC | منفذ ومختبر | `lib/profile/widgets/player_castle_section.dart` | `_ProtectionTimerWidget` | ناجح | لا يُدّعى إشعار خلفية للهاتف |
| 7.1-7.5 | الجيش: زر حفظ أخضر موحد وإزالة عنوان «المحفوظة» الزائد | منفذ ومختبر | `lib/profile/widgets/player_army_section.dart` | مراجعة + `dart analyze` | ناجح | تم تغيير التسمية إلى «القوالب» واستخدام `UnifiedSaveConfirmButton` |
| 8.1 | الموارد: إخفاء حقل «أسطوري» من العرض دون حذف البيانات القديمة + زر حفظ أخضر | منفذ ومختبر | `lib/profile/widgets/player_resources_section.dart` | مراجعة + `dart analyze` | ناجح | حُفظت بنية البيانات القديمة |
| 9.3-9.4 | صناديق الموارد: توحيد مصدر نسب التحويل (`ResourceConversionRates`) + توزيع تتابعي + زر حفظ أخضر | منفذ ومختبر | `lib/profile/models/resource_boxes_and_speedups.dart`, `lib/profile/widgets/safe_unsafe_boxes_panel.dart` | اختبار 240M -> 10M حديد -> 5M فضة -> 60M متبقي | ناجح | أُزيل تكرار `_wheatFactor` |
| 10.1 | التسريعات: 5 تبويبات في صف واحد دون تمرير أفقي مع أرقام سوداء كبيرة ووحدة يسار الرقم | منفذ ومختبر | `lib/profile/widgets/player_speedups_section.dart` | اختبارات 320/375/390/430px | ناجح | 0 أخطاء overflow |
| 10.4-10.5 | فئات العلاج الإضافية (مستقلة + حساب العادي/بالاسم/شامل المختارة) | منفذ ومختبر | `lib/profile/models/resource_boxes_and_speedups.dart`, `lib/profile/widgets/player_speedups_section.dart` | اختبار 100/40/10/140/110/150 ساعة | ناجح | مستبعدة من إجمالي العلاج الافتراضي |
| 11.1 | شريط الإجراءات المشترك أسفل الأقسام (ترتيب المملكة / الإحصائيات / المشاركة والصلاحيات) | منفذ ومختبر | `lib/core/widgets/unified_form_fields.dart`, `lib/profile/screens/player_profile_screen.dart` | اختبارات 320/375/390/430px | ناجح | أُضيف للقلعة أيضاً مع إطار واضح للمشاركة |
| 12.1-12.2 | واجهة الحروب للاعب | منفذ محليًا ويحتاج ربط الباك إند | `lib/war/widgets/player_war_view.dart` | محفوظ كما كان | — | يعمل محلياً في `DEMO_MODE` |
| 14.1 | `flutter analyze` + `flutter test` + `flutter build web --release` | منفذ ومختبر | المشروع | CLI | ناجح | 17/17 اختبارات جديدة نجحت، والبناء نجح (`--no-tree-shake-icons`) |
| 15.1 | إعادة تشغيل الخادم على localhost وLAN وإظهار معرف البناء في الإعدادات | منفذ ومختبر | `build/web`, `APP_BUILD_TAG` | HTTP check | ناجح | `http://127.0.0.1:8899` و `http://192.168.1.6:8899` مع منع الكاش (`no-store`) |

## نقاط تحتاج اختباراً يدوياً أو ربطاً لاحقاً بالباك إند
- **اختبار iPhone Safari الفعلي**: لم تتوفر بيئة iOS حقيقية داخل الجلسة للتحقق اليدوي من زر «تم» أعلى لوحة المفاتيح الرقمية وتحديث الصفحة.
- **الباك إند (Supabase Live)**: قفل UID ورقم المملكة ومنع التكرار، وحفظ اللقطات المتعددة للحروب ومشاركة الصلاحيات تعمل محلياً في `DEMO_MODE` وتحتاج تفعيل/مراجعة السياسات في مرحلة ربط البيئة الحية لاحقاً.
- **اختبارات قديمة**: بعض اختبارات الانحدار السابقة (`player_ui_final_polish_test.dart`) تبحث عن تسمية قديمة `"القوة"` بينما الواجهة تعرض `"قوة القتال"`.
