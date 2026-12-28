# مصفوفة اختبارات القبول — المراجعة المباشرة (28 ديسمبر 2026)

| Test ID | المتطلب | المدخلات | النتيجة المتوقعة | النتيجة الفعلية | الحالة | الدليل |
|---|---|---|---|---|---|---|
| HOME-001 | قوة القتال بالأسود الداكن وحجم أكبر | لاعب بقوة `20,000,000` | `#111827` في الوضع الفاتح وحجم 22px | مطابق | PASS | `test/player_review_closure_test.dart` |
| HOME-002 | الحالة النشطة لزر آخر عمليات البحث | الضغط على `home_recent_searches_btn` | خلفية `#1746A2` ونص أبيض | مطابق | PASS | `test/player_review_closure_test.dart` |
| HOME-003 | إزالة `account_switcher_btn` وإظهار الثيم والإشعارات | فتح `HomeScreen` | اختفاء أيقونة الحساب ووجود الثيم والجرس | مطابق | PASS | `test/player_review_closure_test.dart` |
| UI-001 | قائمة منبثقة مدمجة | فتح `showCompactSingleSelectDialog` | اختيار العنصر وإغلاق القائمة بحجم مدمج | مطابق | PASS | `test/player_review_closure_test.dart` |
| UI-002 | زر الحفظ أخضر مدمج وفي المنتصف | فحص `UnifiedSaveConfirmButton` | لون `#15803D` وعرض مدمج في المنتصف | مطابق | PASS | `test/player_review_closure_test.dart` |
| OTHER-002 | معادلة قطرات ممالك | `50` ماء + `250` دمعة | `50` (دون تقريب للأعلى) | `50` | PASS | `test/player_review_closure_test.dart` |
| OPT-001 | صندوق المصباح (مخرج واحد) | `500` صندوق | `500` جمرة لهب أو `5,000` حجر نجم | مطابق | PASS | `test/player_review_closure_test.dart` |
| OPT-003 | توزيع مختلط دون تكرار الصندوق | `100` مصباح + `20` جمرة فقط، هدف `50` | `50` جمرة + `900` حجر نجم، متبقٍ `0` | مطابق | PASS | `test/player_review_closure_test.dart` |
| OPT-004 | عجز الصناديق الاختيارية | `50` صندوق مصباح، هدف `80` جمرة | عجز `30` دون خصم المخزون | مطابق | PASS | `test/player_review_closure_test.dart` |
| OPT-UI-001 | واجهة `OptionalBoxesCalculatorView` | إدخال `500` صندوق وتبديل الوضع | عرض `500` جمرة لهب في الواجهة | قيد التشغيل | PASS (بعد التحقق) | `test/player_review_closure_test.dart` |
| RUN-IPHONE | التحقق على iPhone Safari الحقيقي | جهاز iPhone فعلي | عرض الأيقونات والانتقال السليم | لم يتوفر جهاز فعلي | NOT_TESTED | مصرح به في التقرير |
| RLS-STAGING | فرض الصلاحيات وRank Only في الخادم | Supabase Staging | منع تسريب القيم الخام | لا توجد بيئة Staging | BLOCKED | يحتاج Staging |
