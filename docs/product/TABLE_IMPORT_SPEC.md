# TABLE_IMPORT_SPEC.md — مواصفات تفريغ واستيراد الجداول والمعلومات الخارجية

> **الغرض:** مرجع قياسي لإرسال التعليمات إلى **Google AI Studio / Gemini** لتفريغ وترجمة وتصنيف صور الجداول والمعلومات (~250 صورة) وإخراجها بصيغة متوافقة مباشرة مع `OwnerDynamicTablesService` في مشروع **انتقام السلاطين – انتقام جديد**.  
> **تنبيه إلزامي:** جميع الأمثلة الواردة في هذا الملف وفي مجلد `docs/product/import_templates/` هي **أمثلة تجريبية (`[تجريبي]`)** لشرح البنية فقط وليست بيانات حقيقية من اللعبة.

---

## 1. قواعد التفريغ والاستيراد الأساسية
1. **المفاتيح الثابتة (`column_key`):** لا تستخدم الأسماء العربية كمفاتيح داخلية؛ استخدم معرفات إنجليزية ثابتة مثل `col_level`, `col_mat_1`, `col_condition`.
2. **القيم المفقودة vs الصفر الصريح:**
   - الخلية الفارغة أو غير الموجودة في الصورة تُكتب `null` (ولا تُحوّل إلى `0` أبداً).
   - الصفر المكتوب صراحةً في الصورة يُكتب `0`.
3. **الخلايا غير المؤكدة (`uncertain_cells`):** أي خلية غير واضحة في الصورة تُسجّل بصيغة `"<row_id>:<column_key>"` في مصفوفة `uncertain_cells` ليراجعها المالك قبل النشر.
4. **الحالة الافتراضية:** كل جدول مستورد يدخل بحالة `"status": "draft"` ولا يُنشر للاعبين تلقائياً.
5. **المصادر المعتمدة:** `src_haboub_alnoor` (حبوب النور)، `src_ayoush` (عيوش)، `src_amoula` (أمولة)، `src_malak` (ملك)، أو أي مصدر يضيفه المالك.
6. **توثيق الأصل:** احتفظ دائماً بـ `original_text`، و`translated_text`، و`original_image_ref`.

---

## 2. أنواع المحتوى (`table_type`)
| القيمة | المعنى | الاستخدام |
| :--- | :--- | :--- |
| `referenceInfo` | جدول مرجعي ومعلوماتي | عرض فقط (بدون أزرار حاسبة) |
| `evolutionCost` | جدول تكاليف التطوير | مستويات + مواد + كميات + شروط |
| `tierTransition` | جدول الانتقال بين الرتب | رتبة بداية + رتبة نهاية + متطلبات |
| `levelUnlock` | جدول فتح الميزات حسب المستوى | مستوى + عنصر مفتوح |
| `requirementsConditions` | جدول المتطلبات والشروط | شروط فتح أو ترقية |
| `ratesAndDiscounts` | جدول المعدلات والخصومات المرجعية | معدلات/نسب مرجعية |
| `textGuide` | معلومة / شرح نصي | نص إرشادي في `text_body` |
| `referenceImage` | صورة مرجعية | مرجع صورة في `original_image_ref` |
| `mixed` | محتوى مختلط | جداول + نصوص + شروط |

---

## 3. أنواع بيانات الأعمدة (`data_type`) وأدوار الحساب (`role_in_calculation`)
* **`data_type`:** `integer`, `decimal`, `text`, `level`, `tier`, `percentage`, `duration`, `choice`, `boolean`, `imageRef`, `conditionalReq`
* **`role_in_calculation`:** `none`, `levelOrTier`, `cost`, `material`, `condition`, `referenceValue`, `percentage`, `time`

---

## 4. ملفات القوالب والنماذج المرفقة
* **JSON Schema:** [`docs/product/import_templates/table_import.schema.json`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/import_templates/table_import.schema.json)
* **حزمة JSON نموذجية (تشمل 4 أمثلة تجريبية):** [`docs/product/import_templates/sample_import_bundle.json`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/import_templates/sample_import_bundle.json)
* **قالب CSV نموذجي:** [`docs/product/import_templates/sample_import_template.csv`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/import_templates/sample_import_template.csv)
* **قالب Excel XML نموذجي:** [`docs/product/import_templates/sample_import_excel_template.xml`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/import_templates/sample_import_excel_template.xml)

---

## 5. Prompt مقترح لـ Google AI Studio
> «فرّغ الصورة المرفقة إلى JSON متوافق تماماً مع `table_import.schema.json`. احتفظ بالنص الأصلي في `original_text` والترجمة العربية في `translated_text` واسم الصورة في `original_image_ref`. اجعل الخلايا الفارغة `null` ولا تحولها إلى `0`، وسجل أي خلية غير واضحة في `uncertain_cells` بصيغة `row_id:column_key`، واضبط `status` على `draft`.»
