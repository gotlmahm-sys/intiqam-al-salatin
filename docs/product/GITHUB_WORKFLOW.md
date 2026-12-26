# نظام العمل الدائم والمزامنة الآمنة مع GitHub (`intiqam-al-salatin`)

- **المستودع المعتمد:** `https://github.com/gotlmahm-sys/intiqam-al-salatin.git`
- **الفرع الرئيسي:** `main`
- **المشروع المحلي:** `C:\Users\DELL\Desktop\انتقام جديد` (مستقل عن `Legendary`)

---

## 1. القرار الدائم من صاحب المشروع

كل مهمة تنفيذية معتمدة داخل مشروع «انتقام جديد» (تطوير ميزات، إصلاح أخطاء، تحسين واجهات/خدمات/عمارة، تحديث اختبارات، مهارات، وثائق، أو ترحيلات معتمدة) **تنتهي تلقائياً** بمزامنة التغييرات الآمنة إلى فرع `main` في المستودع البعيد بعد اجتياز الفحص الأمني والاختبارات، دون الحاجة لطلب إذن منفصل على `git commit` و`git push`.

### العمليات المحظورة دون موافقة صريحة من صاحب المشروع
- `git push --force` أو إعادة كتابة تاريخ Git (`rebase`/`filter-repo` على المرفوع).
- حذف الفروع الرئيسية أو حذف المستودع أو تغيير `Visibility`.
- النشر إلى Firebase Production أو تنفيذ ترحيلات على Supabase Live.
- كشف أو تضمين أي أسرار في الكود أو الوثائق أو التاريخ.

---

## 2. إجراءات بداية كل مهمة

1. فحص `git status -s` والفرع الحالي (`git branch --show-current`).
2. التحقق من `git remote -v` (`origin -> intiqam-al-salatin.git`) وآخر Commit (`git log -n 5 --oneline`).
3. التأكد من عدم الكتابة فوق تعديلات محلية غير محفوظة للمستخدم.

---

## 3. دورة إغلاق كل مهمة تنفيذية (11 خطوة إلزامية)

1. تشغيل الاختبارات المناسبة (`flutter test`) و`dart analyze` (`0 issues`).
2. إصلاح أي أخطاء ناتجة عن التنفيذ.
3. تحديث الوثائق المركزية المرتبطة (Doc-as-Code).
4. تحديث سجل نقطة التوقف (`docs/product/PREVIEW_CHECKPOINT_*.md`).
5. تشغيل الفحص الأمني للأسرار: `node scripts/secret_scan.mjs`.
6. مراجعة `git diff` والتأكد من عدم وجود ملفات حساسة أو مؤقتة.
7. مراجعة قائمة الملفات المراد إضافتها (عدم استخدام `git add .` بصورة عمياء إذا وُجدت ملفات غير مرتبطة).
8. إنشاء Commit واضح يصف التغييرات الفعلية.
9. تنفيذ `git push origin main` (إذا فشل أي اختبار أو فحص أسرار يُمنع الرفع ويُبلغ المستخدم فوراً).
10. التحقق من تطابق SHA المحلي والبعيد (`git rev-parse HEAD` vs `git rev-parse origin/main`).
11. إرسال رابط المستودع ورابط آخر Commit في التقرير النهائي.

---

## 4. الحماية التلقائية على أجهزة التطوير وCI

- **تفعيل Git Hooks محلياً:**
  ```bash
  git config core.hooksPath .githooks
  ```
  حيث يشغّل `pre-commit` و`pre-push` سكربت `node scripts/secret_scan.mjs --staged` / `--all` ويمنعان الرفع عند وجود أي سر.
- **GitHub Actions (`.github/workflows/ci.yml`):** يفحص تلقائياً عند كل Push/PR على `main`:
  - `flutter pub get`
  - `dart analyze`
  - `flutter test`
  - فحص الأسرار عبر `node scripts/secret_scan.mjs`
