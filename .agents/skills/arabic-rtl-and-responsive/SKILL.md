---
name: arabic-rtl-and-responsive
description: >-
  Use when building or fixing any UI layout to ensure native Arabic RTL directionality,
  BiDi isolation (LTR for numbers, UID, Email, timestamps), logical directional spacing,
  and device-specific responsive information architecture across mobile, tablet, and desktop.
---

# التوافق العربي RTL/BiDi والاستجابة للأجهزة (Arabic RTL & Responsive Architecture)

- **اسم التخصص:** التوطين العربي الأصيل، معالجة BiDi، والهندسة المتجاوبة حسب الجهاز.
- **نطاق المسؤولية:** اتجاه الواجهة RTL افتراضياً، عزل النصوص ثنائية الاتجاه (LTR للأرقام، `game_uid`, `Email`, أوقات GMT 24h)، واستخدام خصائص التباعد المنطقية، وتكييف معمارية المعلومات بين الموبايل والتابلت والكمبيوتر.
- **متى يُستدعى:** عند بناء أو تعديل أي شاشة، جدول، نموذج إدخال، شريط تنقل، أو إصلاح مشاكل التخطيط/Overflow.
- **متى لا يُستدعى:** في المهام الخلفية البحتة (SQL/RLS/Pure Dart Engines).
- **المدخلات المطلوبة:** محتوى الشاشة، أنواع الحقول (أرقام/معرفات/نصوص عربية)، الأجهزة المستهدفة.
- **الوثائق المركزية للقراءة:** `.project/SPEC_INDEX.md` (بند 9، 22)، `ARCHITECTURE.md` (§1.1, §1.4).
- **خطوات العمل:**
  1. فرض `Directionality(textDirection: TextDirection.rtl)` على مستوى الجذر، واستخدام `EdgeInsetsDirectional` و`AlignmentDirectional` بدل `left/right`.
  2. تغليف الأرقام، `game_uid`، البريد الإلكتروني، وتوقيت `GMT 24h` بـ `Directionality(textDirection: TextDirection.ltr)` أو عزل BiDi (`\u2066...\u2069`) لمنع انقلاب العلامات والأرقام.
  3. عكس أيقونات الاتجاه (الأسهم) في RTL دون عكس أيقونات المعنى الثابت.
  4. تطبيق نقاط التوقف (Breakpoints) مع **تغيير تنظيم المعلومات حسب الجهاز** لا مجرد تصغير الأبعاد (خاصة في شاشات المنسق والجداول).
- **معايير القبول والاختبارات:** اختبارات Widget على مقاسات Mobile (`360x800`) وDesktop (`1280x800`) مع التحقق من خلو الشاشات من `RenderFlex overflow` وصحة اتجاه الأرقام والـ UID.
- **التنسيق مع:** `ui-ux-design-system`, `war-operations-and-coordinator-ux`, `data-tables-and-custom-templates`.
- **المراجع الموثوقة:** `haithem-rtibi/antigravity-arabic-rtl` و`ibadwi/arabic-rtl-fixer-ai-skill` (مكيفة لـ Flutter `EdgeInsetsDirectional` وUnicode BiDi).
