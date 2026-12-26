# CHANGE_IMPACT_MAP.md — آلية تحليل أثر التغيير (Change Impact Analysis)

> **الهدف:** ضمان ألا يؤدي أي تعديل في ميزة أو جدول أو صلاحية إلى كسر أجزاء أخرى أو ترك التوثيق متأخراً عن الكود.

---

## 1. قائمة الفحص الإلزامية قبل أي تعديل
1. **الوثائق:** راجع السطر المرتبط في `FEATURES_MAP.md` و`docs/architecture/FEATURE_WORKFLOW_REGISTRY.md`.
2. **الملفات المشتركة الحساسة (High-Blast-Radius Files):**
   - `lib/features/models/unified_feature_models.dart`
   - `lib/features/services/unified_feature_service.dart`
   - `lib/features/services/dynamic_war_tables_service.dart`
   - `lib/features/widgets/workflow_action_menu.dart`
   - `lib/core/services/storage_scope_resolver.dart`
   - `lib/core/services/supabase_auth_service.dart`
   - `lib/kingdom/services/active_kingdom_service.dart`
   - `lib/war/services/offline_first_war_repository.dart`
3. **قاعدة البيانات والـ RLS:** أي تغيير في أعمدة أو علاقات يتطلب فحص `supabase/migrations/` وسياسات RLS المرتبطة (دون تعديل السحابة الحية مباشرة).
4. **الاختبارات:** تحديد ملفات `test/*_test.dart` التي تغطي الميزة والملفات المشتركة وتشغيلها بعد التعديل.

---

## 2. مصفوفة أثر تعديل الجداول والقوالب (Tables & Templates Impact Checklist)
عند تعديل جدول بيانات أو قالب مخصص، يجب فحص البنود الـ 12 التالية:
1. تعريفات الأعمدة (`column_key`, `field_type`, `is_required`).
2. مصادر البيانات (`player_feature_values`, `war_entries`, `war_opponent_entries`).
3. الاستعلامات والـ RPCs (`upsert_feature_value`, `submit_opponent_cell_entry`).
4. الفلاتر والترتيب والبحث.
5. الإجماليات والحسابات (`Totals`, `Bottleneck`, `Net Diff`).
6. صلاحيات العرض والتعديل على مستوى العمود والدور (`assistant_permissions`, `RLS`).
7. إصدار القالب (`schema_version`) وقابلية القراءة للبيانات القديمة.
8. التمييز بين `null` (غير مدخل) و`0` (صفر) و`inherited` (مرحّل).
9. عرض الكمبيوتر (جدول متعدد الأعمدة + تثبيت رؤوس/أعمدة).
10. عرض الموبايل (بطاقات/صفوف مختصرة + تفاصيل عند الطلب + إدخال سريع).
11. التقارير والإحصائيات المعتمدة على الجدول.
12. الاختبارات المرتبطة (`dynamic_evolution_and_custom_tables_test.dart`, `war_unification_and_dynamic_tables_phase4_5_test.dart`).
