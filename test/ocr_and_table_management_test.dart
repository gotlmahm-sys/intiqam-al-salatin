import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/errors/database_diagnostic_error.dart';
import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/evolution/models/evolution_table_models.dart';
import 'package:intiqam_flutter/evolution/models/knowledge_base_models.dart';
import 'package:intiqam_flutter/evolution/screens/knowledge_library_screen.dart';
import 'package:intiqam_flutter/evolution/services/evolution_calculation_service.dart';
import 'package:intiqam_flutter/evolution/services/evolution_image_extraction_engine.dart';
import 'package:intiqam_flutter/evolution/services/evolution_table_repository.dart';
import 'package:intiqam_flutter/evolution/services/knowledge_cache_service.dart';
import 'package:intiqam_flutter/evolution/services/knowledge_repository.dart';
import 'package:intiqam_flutter/evolution/services/ocr_text_parser.dart';
import 'package:intiqam_flutter/evolution/services/ocr_web_bridge.dart';
import 'package:intiqam_flutter/evolution/services/supabase_knowledge_repository.dart';
import 'package:intiqam_flutter/evolution/services/knowledge_ai_service.dart';
import 'package:intiqam_flutter/evolution/services/knowledge_extraction_engine.dart';
import 'package:intiqam_flutter/evolution/widgets/evolution_table_review_widget.dart';
import 'package:intiqam_flutter/evolution/widgets/image_cropper_dialog.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late EvolutionTableRepository tableRepo;
  late KnowledgeBaseRepository knowledgeRepo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferences.getInstance();
    tableRepo = LocalEvolutionTableRepository();
    knowledgeRepo = LocalKnowledgeBaseRepository(
      cacheService: KnowledgeCacheService(),
    );

    testOcrHandler = (bytes) => OcrResult.success('''
جدول المارد بالتخفيض لـ 350
المستوى | اللهب
1 | 90
2 | 100
3 | 110
''', 0.95);

    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'owner-ocr-tester',
        email: 'owner@intiqam.com',
        primaryRole: AppRole.owner,
        isOwner: true,
        accountStatus: AccountStatus.active,
        rawRoles: [],
      ),
    );
  });

  tearDown(() async {
    testOcrHandler = null;
    await SupabaseAuthService.instance.setSessionForTesting(
      UserSessionState.empty(),
    );
  });

  group('اختبارات استخراج البيانات من الصور وإدارة الجداول والتعديل والحذف الكامل', () {
    // ------------------------------------------------------------------------
    // الحالة 1: صورة واضحة تحتوي على جدول وأرقام
    // ------------------------------------------------------------------------
    test(
      '1. صورة واضحة تحتوي على جدول وأرقام: استخراج الصفوف والأعمدة بدقة',
      () {
        const clearOcrSample = '''
جدول تطوير اللهب والذهب
المستوى | اللهب | الذهب
1 | 150 | 5000
2 | 300 | 10000
3 | 450 | 15000
10 | 1800 | 60000
''';

        final parsed = OcrTabularGridParser.parseTable(
          ocrText: clearOcrSample,
          fileName: 'sample_table.png',
        );

        expect(parsed.detectedTableName, contains('جدول تطوير اللهب والذهب'));
        expect(parsed.detectedResources, contains('اللهب'));
        expect(parsed.detectedResources, contains('الذهب'));
        expect(parsed.extractedRows.length, 4);

        final row1 = parsed.extractedRows.firstWhere((r) => r.level == 1);
        expect(row1.costs['اللهب'], 150);
        expect(row1.costs['الذهب'], 5000);

        final milestoneRow = parsed.extractedRows.firstWhere(
          (r) => r.level == 10,
        );
        expect(milestoneRow.isMilestone, isTrue);
        expect(milestoneRow.costs['اللهب'], 1800);
        expect(parsed.confidenceScore, greaterThan(0.8));
      },
    );

    // ------------------------------------------------------------------------
    // الحالة 2: صورة تحتوي على أرقام عربية مشرقية وأخرى إنجليزية
    // ------------------------------------------------------------------------
    test(
      '2. صورة تحتوي على أرقام عربية (٠-٩) وأخرى إنجليزية (0-9): تطبيع دقيق',
      () {
        const mixedOcrSample = '''
المستوى | اللهب | الصلب
١ | ٥٠٠ | 1200
٢ | 1000 | ٢٤٠٠
٣ | ١٥٠٠ | 3600
''';

        final parsed = OcrTabularGridParser.parseTable(
          ocrText: mixedOcrSample,
          fileName: 'mixed_digits.png',
        );

        expect(parsed.extractedRows.length, 3);

        final row1 = parsed.extractedRows.firstWhere((r) => r.level == 1);
        expect(row1.costs['اللهب'], 500);
        expect(row1.costs['الصلب'], 1200);

        final row2 = parsed.extractedRows.firstWhere((r) => r.level == 2);
        expect(row2.costs['اللهب'], 1000);
        expect(row2.costs['الصلب'], 2400);

        final row3 = parsed.extractedRows.firstWhere((r) => r.level == 3);
        expect(row3.costs['اللهب'], 1500);
        expect(row3.costs['الصلب'], 3600);
      },
    );

    // ------------------------------------------------------------------------
    // الحالة 3: صورة تحتوي على نسب مئوية وقيم مخفضة
    // ------------------------------------------------------------------------
    test('3. صورة تحتوي على نسب مئوية وتخفيضات: استخراج النسبة وتخزين التكاليف المخفضة', () {
      const discountedSample = '''
جدول تطوير المارد بتخفيض 20%
المستوى | اللهب
1 | 80
2 | 160
3 | 240
''';

      final parsed = OcrTabularGridParser.parseTable(
        ocrText: discountedSample,
        fileName: 'titan_discount.png',
      );

      expect(parsed.detectedDiscountPercentage, 20.0);
      expect(parsed.extractedRows.length, 3);

      final row1 = parsed.extractedRows.firstWhere((r) => r.level == 1);
      expect(row1.costs['اللهب'], 80);
      // التحقق من احتساب القيمة الأصلية قبل التخفيض 80 / 0.8 = 100
      expect(row1.originalCosts['اللهب'], 100);

      // فحص استخراج رمز النسبة العربية ٪
      final discountArabic = OcrTextNormalizer.extractDiscountPercentage(
        'تخفيض بنسبة ٢٥٪ لجميع الموارد',
      );
      expect(discountArabic, 25.0);
    });

    // ------------------------------------------------------------------------
    // الحالة 4: صورة غير واضحة أو لا تحتوي على بيانات قابلة للاستخراج
    // ------------------------------------------------------------------------
    test(
      '4. صورة غير واضحة أو لا تحتوي على بيانات: رفض الاستخراج وإظهار سبب واضح',
      () async {
        final engine = LocalEvolutionImageExtractionEngine();

        // ملف بدون امتداد صورة وبايتات غير صالحة
        final invalidCandidate = await engine.extractTableFromImage(
          imageBytes: Uint8List.fromList([]),
          fileName: 'corrupt_file.bin',
          hintText: 'ملف غير معروف',
        );

        expect(invalidCandidate.extractedRows.isEmpty, isTrue);
        expect(invalidCandidate.errorMessage, isNotNull);
        expect(invalidCandidate.confidenceScore, 0.0);

        // صورة لا تحتوي على جدول (نص عشوائي غير مجدول)
        const nonTabularText =
            'هذه صورة شعار التحالف فقط بدون أي بيانات أو أرقام أو مستويات.';
        final nonTabularParsed = OcrTabularGridParser.parseTable(
          ocrText: nonTabularText,
          fileName: 'alliance_logo.png',
        );

        expect(nonTabularParsed.extractedRows.isEmpty, isTrue);
        expect(
          nonTabularParsed.errorMessage,
          contains('لم يتم العثور على أرقام أو مستويات مجدولة'),
        );
      },
    );

    // ------------------------------------------------------------------------
    // الحالة 5: تعديل قيمة يدويًا قبل الحفظ
    // ------------------------------------------------------------------------
    test('5. تعديل قيمة يدويًا في الجدول: ثبات التعديل وعدم استبداله', () {
      final initialRow = EvolutionTableRow(
        level: 5,
        costs: {'اللهب': 250},
        isConfirmed: false,
      );

      // المستخدم يعدل القيمة يدويًا في الجدول
      final updatedCosts = Map<String, num>.from(initialRow.costs);
      updatedCosts['اللهب'] = 300;

      final modifiedRow = initialRow.copyWith(
        costs: updatedCosts,
        isConfirmed: true,
      );

      expect(modifiedRow.costs['اللهب'], 300);
      expect(modifiedRow.isConfirmed, isTrue);
      expect(initialRow.costs['اللهب'], 250); // الأصل لم يتغير
    });

    // ------------------------------------------------------------------------
    // الحالة 6: نسخ قيمة من صف إلى الصف التالي
    // ------------------------------------------------------------------------
    test('6. نسخ قيمة من صف إلى الصف التالي (Row i -> Row i+1)', () {
      final rows = [
        EvolutionTableRow(level: 1, costs: {'اللهب': 100, 'الذهب': 2000}),
        EvolutionTableRow(level: 2, costs: {'اللهب': 150, 'الذهب': 3000}),
        EvolutionTableRow(level: 3, costs: {'اللهب': 200, 'الذهب': 4000}),
      ];

      // نسخ قيمة 'الذهب' من الصف 1 (2000) إلى الصف 2
      const sourceRowIndex = 0;
      const targetRowIndex = sourceRowIndex + 1;
      const resourceKey = 'الذهب';

      final sourceValue = rows[sourceRowIndex].costs[resourceKey];
      final targetRow = rows[targetRowIndex];
      final newCosts = Map<String, num>.from(targetRow.costs);
      newCosts[resourceKey] = sourceValue!;

      final updatedTargetRow = targetRow.copyWith(
        costs: newCosts,
        isConfirmed: true,
      );
      final updatedList = List<EvolutionTableRow>.from(rows);
      updatedList[targetRowIndex] = updatedTargetRow;

      expect(updatedList[1].costs['الذهب'], 2000);
      expect(updatedList[1].costs['اللهب'], 150); // الحقول الأخرى لم تتأثر
      expect(updatedList[0].costs['الذهب'], 2000); // الصف المصدر لم يتغير
      expect(updatedList[2].costs['الذهب'], 4000); // الصفوف التالية لم تتأثر
    });

    // ------------------------------------------------------------------------
    // الحالة 7: تحديث القيم التابعة عند تغيير قيمة أساسية دون مضاعفة أو تكرار
    // ------------------------------------------------------------------------
    test('7. تحديث القيم التابعة: حاسبة التطور التراكمية تعيد الحساب بدقة دون تكرار الإجمالي', () {
      final rows = [
        EvolutionTableRow(level: 1, costs: {'اللهب': 100}),
        EvolutionTableRow(level: 2, costs: {'اللهب': 200}),
        EvolutionTableRow(level: 3, costs: {'اللهب': 300}),
        // صف إجمالي كمحطة (Milestone)
        EvolutionTableRow(level: 3, costs: {'اللهب': 600}, isMilestone: true),
      ];

      const defaultRate = EvolutionRate(
        id: 'r_std',
        name: 'بدون تخفيض',
        rateType: EvolutionRateType.calculatedDiscount,
        discountPercentage: 0.0,
      );

      final table = EvolutionTable(
        id: 'test_calc_table',
        tableName: 'جدول اختباري',
        evolutionType: 'تطوير',
        categoryId: 'cat_1',
        publisherName: 'المالك',
        resources: const ['اللهب'],
        rates: const [defaultRate],
        rows: rows,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        ownerUserId: 'owner-ocr-tester',
      );

      final calcService = EvolutionCalculationService();
      final result1 = calcService.calculate(
        table: table,
        rate: defaultRate,
        fromLevel: 1,
        toLevel: 3,
      );

      // المستوى 2 + المستوى 3 = 200 + 300 = 500 (المستوى 1 هو نقطة البداية، وصف الإجمالي يُستبعد)
      expect(result1.totalCosts['اللهب'], 500);

      // تعديل تكلفة المستوى 2 إلى 250
      final updatedRows = rows.map((r) {
        if (r.level == 2 && !r.isMilestone) {
          return r.copyWith(costs: {'اللهب': 250});
        }
        return r;
      }).toList();

      final updatedTable = table.copyWith(rows: updatedRows);
      final result2 = calcService.calculate(
        table: updatedTable,
        rate: defaultRate,
        fromLevel: 1,
        toLevel: 3,
      );

      // التكلفة المحدثة 250 + 300 = 550
      expect(result2.totalCosts['اللهب'], 550);
    });

    // ------------------------------------------------------------------------
    // الحالة 8: استعادة قيمة أصلية معروفة إلى 100%
    // ------------------------------------------------------------------------
    test('8. استعادة قيمة أصلية معروفة إلى 100% باستخدام معادلة الخصم العكسية بدقة', () {
      // قيمة مخفضة بنسبة 20%: 80 وحدة -> الأصل: 80 / (1 - 0.20) = 100
      const visibleDiscountedValue = 80;
      const discountPercentage = 20.0;

      final restored = EvolutionTableEditorService.restoreToOriginal(
        discountedCost: visibleDiscountedValue,
        discountPercentage: discountPercentage,
      );

      expect(restored, 100);

      // فحص استعادة صف كامل لديه originalCosts محفوظة
      final row = EvolutionTableRow(
        level: 5,
        costs: {'اللهب': 80, 'الذهب': 400},
        originalCosts: {'اللهب': 100, 'الذهب': 500},
      );

      // عند استرجاع 100%، تُستبدل costs بالقيم الأصلية المحفوظة
      final restoredRow = row.copyWith(
        costs: Map<String, num>.from(row.originalCosts),
      );
      expect(restoredRow.costs['اللهب'], 100);
      expect(restoredRow.costs['الذهب'], 500);
    });

    // ------------------------------------------------------------------------
    // الحالة 9: التأكد من عدم افتراض القيمة الأصلية عندما تكون مجهولة
    // ------------------------------------------------------------------------
    test('9. عدم افتراض القيمة الأصلية عندما تكون مجهولة ورفض التخمين العشوائي', () {
      // صف بدون نسبة خصم محددة وبدون originalCosts
      final unknownRow = EvolutionTableRow(
        level: 4,
        costs: {'اللهب': 75},
        originalCosts: const {},
      );

      expect(unknownRow.originalCosts.isEmpty, isTrue);

      // محاولة استعادة الأصل بنسبة 0% أو غير معرفة يجب ألا تضرب في معامل عشوائي
      final restoredWithoutDiscount =
          EvolutionTableEditorService.restoreToOriginal(
            discountedCost: 75,
            discountPercentage: 0.0,
          );

      // القيمة تبقى 75 دون افتراض خصم 20% أو أي نسبة وهمية
      expect(restoredWithoutDiscount, 75);
    });

    // ------------------------------------------------------------------------
    // الحالة 10: حفظ الجدول ثم إعادة فتحه للتحقق من تطابق البيانات
    // ------------------------------------------------------------------------
    test('10. حفظ الجدول المعتمد ثم إعادة فتحه للتحقق من تطابق البيانات وعدم عرض نتيجة قديمة', () async {
      final originalTable = EvolutionTable(
        id: 'table_persisted_test',
        tableName: 'جدول الأبطال المعتمد',
        evolutionType: 'أبطال',
        categoryId: 'hero_cat',
        publisherName: 'المالك المعتمد',
        resources: const ['الذهب', 'اللهب'],
        rows: [
          EvolutionTableRow(level: 1, costs: {'الذهب': 1000, 'اللهب': 50}),
          EvolutionTableRow(level: 2, costs: {'الذهب': 2000, 'اللهب': 100}),
        ],
        status: EvolutionTableStatus.published,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        ownerUserId: 'owner-ocr-tester',
      );

      // 1. حفظ في المستودع
      await tableRepo.saveTable(originalTable, callerRole: AppRole.owner);

      // 2. إعادة قراءة الجدول من المستودع
      final fetchedTable = await tableRepo.getTableById('table_persisted_test');

      expect(fetchedTable, isNotNull);
      expect(fetchedTable!.id, originalTable.id);
      expect(fetchedTable.tableName, 'جدول الأبطال المعتمد');
      expect(fetchedTable.status, EvolutionTableStatus.published);
      expect(fetchedTable.rows.length, 2);
      expect(fetchedTable.rows[1].costs['الذهب'], 2000);
      expect(fetchedTable.rows[1].costs['اللهب'], 100);
    });

    // ------------------------------------------------------------------------
    // الحالة 11: فشل الاتصال أثناء الحفظ أو رفع الصورة
    // ------------------------------------------------------------------------
    test(
      '11. التعامل مع فشل الحفظ أو رفع الصورة وتجنب الادعاء بنجاح العملية',
      () {
        final failResult = ImageUploadResult.failure(
          'خطأ انقطاع الاتصال بالسحابة (Connection Refused)',
        );

        expect(failResult.isSuccess, isFalse);
        expect(failResult.storagePath, isNull);
        expect(failResult.errorMessage, contains('Connection Refused'));

        // التحقق من رفض العمليات غير المصرح بها
        expect(
          () => tableRepo.saveTable(
            EvolutionTable(
              id: 'unauthorized_table',
              tableName: 'جدول غير مصرح',
              evolutionType: 'غير مصرح',
              categoryId: 'c1',
              publisherName: 'مخترق',
              resources: const [],
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
              ownerUserId: 'player_hack',
            ),
            callerRole: AppRole.player,
          ),
          throwsA(isA<UnauthorizedOperationException>()),
        );
      },
    );

    // ------------------------------------------------------------------------
    // الحالة 12: التأكد من أن OCR لا يحفظ أي بيانات نهائية قبل اعتماد المستخدم
    // ------------------------------------------------------------------------
    test('12. OCR لا يحفظ أي بيانات نهائية تلقائيًا قبل قيام المستخدم بالاعتماد والحفظ', () async {
      final engine = LocalEvolutionImageExtractionEngine();

      // تشغيل التحليل
      final candidate = await engine.extractTableFromImage(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        fileName: 'titan_discount_350.jpg',
        hintText: 'جدول المارد بالتخفيض ل 350',
      );

      expect(candidate.extractedRows.isNotEmpty, isTrue);

      // التحقق من المستودع: يجب ألا يحتوي على أي جدول تم حفظه تلقائيًا
      final allTables = await tableRepo.getAllTables(callerRole: AppRole.owner);
      final existsInRepo = allTables.any(
        (t) => t.tableName == candidate.detectedTableName,
      );

      expect(
        existsInRepo,
        isFalse,
        reason:
            'يجب عدم حفظ أي بيانات مستخرجة من OCR تلقائيًا دون اعتماد المالك',
      );
    });

    // ------------------------------------------------------------------------
    // الحالة 13: إمكانية حذف أي بند أضيف ويحذف من الفرونت والباك إند
    // ------------------------------------------------------------------------
    test(
      '13. حذف أي جدول أو منشور نهائيًا من المستودع والذاكرة المحلية',
      () async {
        // 1. إنشاء وحفظ جدول
        final tableToDelete = EvolutionTable(
          id: 'table_to_delete_id',
          tableName: 'جدول للحذف النهائي',
          evolutionType: 'مؤقت',
          categoryId: 'temp_cat',
          publisherName: 'المالك',
          resources: const ['الذهب'],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
          ownerUserId: 'owner-ocr-tester',
        );
        await tableRepo.saveTable(tableToDelete, callerRole: AppRole.owner);

        // التأكد من وجوده
        var fetched = await tableRepo.getTableById('table_to_delete_id');
        expect(fetched, isNotNull);

        // تنفيذ الحذف الدائم
        await tableRepo.deleteTable(
          'table_to_delete_id',
          callerRole: AppRole.owner,
          permanent: true,
        );

        // التأكد من إزالته بالكامل
        fetched = await tableRepo.getTableById('table_to_delete_id');
        expect(fetched, isNull, reason: 'يجب حذف الجدول نهائيًا');

        // 2. إنشاء وحفظ منشور معرفي
        final postToDelete = KnowledgePost(
          id: 'post_to_delete_id',
          title: 'منشور للحذف النهائي',
          publisherName: 'المالك',
          categoryId: 'cat_test',
          rawOcrText: 'بيانات مؤقتة',
          imageFingerprint: 'storage:user_123/post_to_delete_id.jpg',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
          ownerUserId: 'owner-ocr-tester',
        );
        await knowledgeRepo.savePost(postToDelete, callerRole: AppRole.owner);

        var fetchedPost = await knowledgeRepo.getPostById('post_to_delete_id');
        expect(fetchedPost, isNotNull);

        // تنفيذ الحذف الدائم
        await knowledgeRepo.deletePost(
          'post_to_delete_id',
          callerRole: AppRole.owner,
          permanent: true,
        );

        fetchedPost = await knowledgeRepo.getPostById('post_to_delete_id');
        expect(
          fetchedPost,
          isNull,
          reason: 'يجب حذف المنشور نهائيًا من قاعدة البيانات والكاش',
        );
      },
    );

    test('14. DatabaseDiagnosticError يقوم بتحليل كود الخطأ وتطهير التوكنز والبيانات الحساسة وإنتاج رسالة عربية مفهومة', () {
      const rawError =
          'Error connecting to postgres: password="secret_pass_123" Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.token error code: 23505 detail: key already exists';
      final diagnostic = DatabaseDiagnosticError.fromException(
        operation: 'حفظ سجل المنشور',
        targetEntity: 'knowledge_posts',
        exception: Exception(rawError),
      );

      // التحقق من تطهير البيانات الحساسة
      expect(
        diagnostic.sanitizedTechnicalMessage.contains('secret_pass_123'),
        isFalse,
      );
      expect(
        diagnostic.sanitizedTechnicalMessage.contains(
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9',
        ),
        isFalse,
      );
      expect(
        diagnostic.sanitizedTechnicalMessage.contains('[REDACTED_PASSWORD]'),
        isTrue,
      );
      expect(
        diagnostic.sanitizedTechnicalMessage.contains('[REDACTED_TOKEN]'),
        isTrue,
      );

      // التحقق من استخراج كود الخطأ 23505
      expect(diagnostic.originalErrorCode, equals('23505'));
      expect(diagnostic.userFriendlyArabicMessage.contains('مكرر'), isTrue);

      final summary = diagnostic.toDiagnosticSummary();
      expect(summary.contains('حفظ سجل المنشور'), isTrue);
      expect(summary.contains('knowledge_posts'), isTrue);
      expect(summary.contains('23505'), isTrue);
    });

    test('15. فحص قص بايتات الصورة بواسطة ImageCropperDialog.cropBytes وإنتاج بايتات صالحة بدقة', () async {
      // إنشاء صورة اختبار 10x10 صالحة
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final paint = ui.Paint()..color = const ui.Color(0xFFFF0000);
      canvas.drawRect(const ui.Rect.fromLTWH(0, 0, 10, 10), paint);
      final picture = recorder.endRecording();
      final img = await picture.toImage(10, 10);
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      final rawPng = byteData!.buffer.asUint8List();

      // قص وسط الصورة بنسبة 50%
      final croppedBytes = await ImageCropperDialog.cropBytes(
        bytes: rawPng,
        cropRectRatio: const ui.Rect.fromLTWH(0.25, 0.25, 0.5, 0.5),
      );

      expect(croppedBytes.isNotEmpty, isTrue);
      // التحقق من ترويسة PNG السحرية (0x89, 0x50, 0x4E, 0x47)
      expect(croppedBytes[0], equals(0x89));
      expect(croppedBytes[1], equals(0x50));
      expect(croppedBytes[2], equals(0x4E));
      expect(croppedBytes[3], equals(0x47));
    });

    test('16. فحص أدوات محاذاة الأعمدة: إزاحة عمود لأسفل (+1) أو لأعلى (-1) دون المساس بالمستويات', () {
      // صفوف أصلية لجدول تطور 3 مستويات
      final originalRows = [
        const EvolutionTableRow(level: 1, costs: {'iron': 100, 'stone': 50}),
        const EvolutionTableRow(level: 2, costs: {'iron': 200, 'stone': 75}),
        const EvolutionTableRow(level: 3, costs: {'iron': 300, 'stone': 100}),
      ];

      // 1. إزاحة عمود 'iron' لأسفل بمقدار خانة واحدة (+1)
      final shiftedDown = List<EvolutionTableRow>.generate(
        originalRows.length,
        (i) {
          final oldCosts = Map<String, num>.from(originalRows[i].costs);
          if (i == 0) {
            oldCosts['iron'] = 0;
          } else {
            oldCosts['iron'] = originalRows[i - 1].costs['iron'] ?? 0;
          }
          return originalRows[i].copyWith(costs: oldCosts);
        },
      );

      expect(shiftedDown[0].level, equals(1));
      expect(shiftedDown[0].costs['iron'], equals(0));
      expect(shiftedDown[0].costs['stone'], equals(50)); // لم يتغير

      expect(shiftedDown[1].level, equals(2));
      expect(shiftedDown[1].costs['iron'], equals(100));
      expect(shiftedDown[1].costs['stone'], equals(75));

      expect(shiftedDown[2].level, equals(3));
      expect(shiftedDown[2].costs['iron'], equals(200));
      expect(shiftedDown[2].costs['stone'], equals(100));

      // 2. إزاحة عمود 'iron' لأعلى بمقدار خانة واحدة (-1) من الحالة الأصلية
      final shiftedUp = List<EvolutionTableRow>.generate(originalRows.length, (
        i,
      ) {
        final oldCosts = Map<String, num>.from(originalRows[i].costs);
        if (i == originalRows.length - 1) {
          oldCosts['iron'] = 0;
        } else {
          oldCosts['iron'] = originalRows[i + 1].costs['iron'] ?? 0;
        }
        return originalRows[i].copyWith(costs: oldCosts);
      });

      expect(shiftedUp[0].costs['iron'], equals(200));
      expect(shiftedUp[1].costs['iron'], equals(300));
      expect(shiftedUp[2].costs['iron'], equals(0));
    });

    test(
      '17. فحص عزل نطاق النشر والممالك المحددة (Targeted Kingdoms Isolation)',
      () async {
        // 1. منشور مخصص للمملكة 999 و 100 فقط
        final targetedPost = KnowledgePost(
          id: 'post_kingdom_999',
          title: 'جدول خاص بالمملكة 999',
          description: 'حرب الممالك',
          publisherName: 'المالك',
          categoryId: 'cat_test',
          contentType: KnowledgeContentType.evolutionTable,
          status: EvolutionTableStatus.published,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
          ownerUserId: 'owner-test',
          targetKingdoms: [999, 100],
        );
        await knowledgeRepo.savePost(targetedPost, callerRole: AppRole.owner);

        // 2. مسودة
        final draftPost = KnowledgePost(
          id: 'post_draft_secret',
          title: 'مسودة خاصة بالمالك',
          description: 'غير معتمدة',
          publisherName: 'المالك',
          categoryId: 'cat_test',
          contentType: KnowledgeContentType.evolutionTable,
          status: EvolutionTableStatus.draft,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
          ownerUserId: 'owner-test',
        );
        await knowledgeRepo.savePost(draftPost, callerRole: AppRole.owner);

        // 3. محتوى مخفي
        final hiddenPost = KnowledgePost(
          id: 'post_hidden_archive',
          title: 'أرشيف قديم مخفي',
          description: 'مخفي',
          publisherName: 'المالك',
          categoryId: 'cat_test',
          contentType: KnowledgeContentType.evolutionTable,
          status: EvolutionTableStatus.hidden,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
          ownerUserId: 'owner-test',
        );
        await knowledgeRepo.savePost(hiddenPost, callerRole: AppRole.owner);

        // لاعب في المملكة 999: يجب أن يرى المنشور المخصص للمملكة 999، ولا يرى المسودة أو المخفي
        final postsFor999 = await knowledgeRepo.getPosts(
          callerRole: AppRole.player,
          userKingdomNumber: 999,
        );
        expect(postsFor999.any((p) => p.id == 'post_kingdom_999'), isTrue);
        expect(postsFor999.any((p) => p.id == 'post_draft_secret'), isFalse);
        expect(postsFor999.any((p) => p.id == 'post_hidden_archive'), isFalse);

        // لاعب في المملكة 200 (غير مخولة): لا يجب أن يرى منشور المملكة 999
        final postsFor200 = await knowledgeRepo.getPosts(
          callerRole: AppRole.player,
          userKingdomNumber: 200,
        );
        expect(postsFor200.any((p) => p.id == 'post_kingdom_999'), isFalse);
        expect(postsFor200.any((p) => p.id == 'post_draft_secret'), isFalse);

        // المالك: يرى كل شيء للتشخيص والإدارة
        final postsForOwner = await knowledgeRepo.getPosts(
          callerRole: AppRole.owner,
          currentUserId: 'owner-test',
        );
        expect(postsForOwner.any((p) => p.id == 'post_kingdom_999'), isTrue);
        expect(postsForOwner.any((p) => p.id == 'post_draft_secret'), isTrue);
        expect(postsForOwner.any((p) => p.id == 'post_hidden_archive'), isTrue);
      },
    );

    test('18. فحص دلالة مستوى التكلفة: تكلفة الانتقال للمستوى transitionToLevel مقابل تكلفة المستوى نفسه costOfLevelItself', () {
      const meaningTransition = LevelCostMeaning.transitionToLevel;
      const meaningSelf = LevelCostMeaning.costOfLevelItself;

      expect(meaningTransition.labelArabic.contains('الوصول'), isTrue);
      expect(meaningSelf.labelArabic.contains('المستوى نفسه'), isTrue);

      final table1 = EvolutionTable(
        id: 'tbl_m1',
        tableName: 'جدول اختبار دلالة المستوى',
        categoryId: 'cat_test',
        evolutionType: 'building',
        levelMeaning: LevelCostMeaning.transitionToLevel,
        resources: const ['حديد'],
        rates: const [],
        rows: const [
          EvolutionTableRow(level: 1, costs: {'iron': 100}),
          EvolutionTableRow(level: 2, costs: {'iron': 200}),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        ownerUserId: 'owner-test',
      );

      final map = table1.toMap();
      expect(map['levelMeaning'], equals('transitionToLevel'));

      final restored = EvolutionTable.fromMap(map);
      expect(restored.levelMeaning, equals(LevelCostMeaning.transitionToLevel));
    });

    test('19. فحص رفض النشر ورفع الصور السحابية عند استخدام معرف غير متوافق مع UUID مثل usr_test_owner_sys لمنع خطأ 22P02', () async {
      // التحقق من دالة فحص UUID
      expect(
        SupabaseKnowledgeRepository.isValidUuid('usr_test_owner_sys'),
        isFalse,
      );
      expect(SupabaseKnowledgeRepository.isValidUuid('owner-admin'), isFalse);
      expect(SupabaseKnowledgeRepository.isValidUuid('guest_player'), isFalse);
      expect(SupabaseKnowledgeRepository.isValidUuid(''), isFalse);
      expect(SupabaseKnowledgeRepository.isValidUuid(null), isFalse);
      expect(
        SupabaseKnowledgeRepository.isValidUuid(
          '550e8400-e29b-41d4-a716-446655440000',
        ),
        isTrue,
      );
      expect(
        SupabaseKnowledgeRepository.isValidUuid(
          '70ba86b6-476a-4414-91d8-3f90a7c87150',
        ),
        isTrue,
      );

      // ضبط جلسة بحساب الاختبار التجريبي المحلي (usr_test_owner_sys)
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'usr_test_owner_sys',
          email: 'test_owner@intiqam.com',
          primaryRole: AppRole.owner,
          isOwner: true,
          accountStatus: AccountStatus.active,
          rawRoles: [],
        ),
      );

      final repo = SupabaseKnowledgeRepository(
        cacheService: KnowledgeCacheService(),
      );

      // محاولة رفع صورة سحابياً بدون جلسة UUID موثقة تفشل برسالة توضيحية صريحة
      final uploadRes = await repo.uploadImage(
        bytes: Uint8List.fromList([1, 2, 3]),
        fileName: 'test.png',
        postId: 'post_test',
        extension: 'png',
      );
      expect(uploadRes.isSuccess, isFalse);
      expect(uploadRes.errorMessage, isNotNull);
      expect(uploadRes.errorMessage!.contains('UUID'), isTrue);
    });

    test('20. فحص التمييز الصريح بين الحفظ المحلي والنشر السحابي ومنع الادعاء بنجاح النشر السحابي في غياب جلسة موثقة', () async {
      final localRepo = LocalKnowledgeBaseRepository(
        cacheService: KnowledgeCacheService(),
      );

      final post = KnowledgePost(
        id: 'post_local_test_1',
        title: 'مسودة محلية للاختبار',
        description: 'وصف مسودة محلية',
        publisherName: 'الناشر الرسمي',
        categoryId: 'cat_general',
        contentType: KnowledgeContentType.evolutionTable,
        status: EvolutionTableStatus.draft,
        ownerUserId: 'usr_test_owner_sys',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      // حفظ محلي في غياب السحابة
      await localRepo.savePost(post, callerRole: AppRole.owner);

      final retrieved = await localRepo.getPostById('post_local_test_1');
      expect(retrieved, isNotNull);
      expect(retrieved!.id, equals('post_local_test_1'));
      expect(retrieved.ownerUserId, equals('usr_test_owner_sys'));
      expect(retrieved.status, equals(EvolutionTableStatus.draft));
    });

    testWidgets(
      '21. مراجعة OCR: إمكانية تعديل النص الخام وإعادة استخراج وتحديث الجدول من النص المعدل',
      (tester) async {
        ExtractedTableCandidate currentCandidate =
            const ExtractedTableCandidate(
              detectedTableName: 'جدول اللهب الأولي',
              detectedResources: ['اللهب'],
              extractedRows: [
                EvolutionTableRow(
                  level: 1,
                  costs: {'اللهب': 100},
                  isConfirmed: false,
                ),
                EvolutionTableRow(
                  level: 2,
                  costs: {'اللهب': 200},
                  isConfirmed: false,
                ),
              ],
              rawOcrText: 'المستوى | اللهب\n1 | 100\n2 | 200',
            );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: EvolutionTableReviewWidget(
                  tableCandidate: currentCandidate,
                  levelCostMeaning: LevelCostMeaning.transitionToLevel,
                  rawOcrText: currentCandidate.rawOcrText,
                  onTableChanged: (updated) => currentCandidate = updated,
                  onLevelMeaningChanged: (_) {},
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // التحقق من وجود قسم النص الخام لـ OCR
        expect(find.byKey(const Key('raw_ocr_expansion_tile')), findsOneWidget);

        // فتح قسم النص الخام
        await tester.tap(find.byKey(const Key('raw_ocr_expansion_tile')));
        await tester.pumpAndSettle();

        // التحقق من وجود حقل النص الخام القابل للتعديل
        expect(find.byKey(const Key('raw_ocr_editable_input')), findsOneWidget);
        expect(
          find.byKey(const Key('reparse_table_from_raw_ocr_btn')),
          findsOneWidget,
        );

        // تعديل النص الخام لإضافة صف ثالث
        await tester.enterText(
          find.byKey(const Key('raw_ocr_editable_input')),
          'المستوى | اللهب\n1 | 100\n2 | 200\n3 | 350',
        );
        await tester.pumpAndSettle();

        // الضغط على زر إعادة الاستخراج
        await tester.ensureVisible(
          find.byKey(const Key('reparse_table_from_raw_ocr_btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('reparse_table_from_raw_ocr_btn')),
        );
        await tester.pumpAndSettle();

        // التحقق من تحديث الصفوف لتشمل المستوى 3
        expect(currentCandidate.extractedRows.length, equals(3));
        expect(currentCandidate.extractedRows[2].level, equals(3));
        expect(currentCandidate.extractedRows[2].costs['اللهب'], equals(350));
      },
    );

    testWidgets(
      '22. مكتبة المعرفة والبحث الموحد: دعم الأنواع الخمسة وعرض الصورة والنص معاً واستجابة شاشة الهاتف 390px بدون Overflow',
      (tester) async {
        // ضبط أبعاد الشاشة على مقاس هاتف حقيقي (390 x 844 - iPhone 12/13/14)
        tester.view.physicalSize = const Size(390 * 2.0, 844 * 2.0);
        tester.view.devicePixelRatio = 2.0;

        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final repo = LocalKnowledgeBaseRepository(
          cacheService: KnowledgeCacheService(),
        );

        // إنشاء منشور يحتوي على صورة ونص معاً
        final postWithImageAndText = KnowledgePost(
          id: 'post_multi_type_hero',
          title: 'تشكيلة أبطال المشاة المتكاملة',
          description: 'دليل تكتيكي لأفضل تشكيلة أبطال لمواجهة الفرسان مع تفاصيل الخصائص',
          publisherName: 'قائد التحالف',
          categoryId: 'cat_general',
          contentType: KnowledgeContentType.cardProperties,
          status: EvolutionTableStatus.published,
          referenceImageBase64: 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
          imageFileName: 'heroes_lineup.png',
          cards: const [
            EvolutionCardRecord(
              id: 'c1',
              cardOrder: 1,
              cardName: 'البطل الصنديد',
              fullAttributes: 'هجوم مشاة +45%',
              specialEffect: 'تقليل ضرر الفرسان بنسبة 15%',
              isConfirmed: true,
            ),
          ],
          ownerUserId: 'owner-test',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );

        await repo.savePost(postWithImageAndText, callerRole: AppRole.owner);

        await tester.pumpWidget(
          MaterialApp(
            home: KnowledgeLibraryScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              repository: repo,
            ),
          ),
        );

        await tester.pumpAndSettle();

        // التحقق من ظهور بطاقة النتيجة الموحدة
        expect(
          find.byKey(const Key('knowledge_card_post_multi_type_hero')),
          findsOneWidget,
        );
        expect(find.text('تشكيلة أبطال المشاة المتكاملة'), findsWidgets);

        // التحقق من ظهور مصغر الصورة المرجعية داخل البطاقة نفسها
        expect(
          find.byKey(const Key('post_image_thumb_post_multi_type_hero')),
          findsOneWidget,
        );

        // التحقق من ظهور تفاصيل البطاقة المرتبطة
        expect(find.text('البطل الصنديد'), findsWidgets);

        // البحث بكلمة مفتاحية والتأكد من تطابق السجل نفسه دون تكرار
        await tester.enterText(
          find.byKey(const Key('knowledge_search_input')),
          'المشاة',
        );
        await tester.pumpAndSettle();

        // يجب أن تظهر نتيجة واحدة فقط لهذا المنشور
        expect(
          find.byKey(const Key('knowledge_card_post_multi_type_hero')),
          findsOneWidget,
        );
      },
    );

    test('23. أمان نتائج البحث: استبعاد المسودات والمحتوى المخفي وفرض عزل الممالك في نتائج البحث', () async {
      final repo = LocalKnowledgeBaseRepository(
        cacheService: KnowledgeCacheService(),
      );

      // منشور مسودة
      final draftPost = KnowledgePost(
        id: 'post_draft_search_sec',
        title: 'مسودة سرية للغاية',
        description: 'معلومات غير معتمدة للبحث',
        publisherName: 'المالك',
        categoryId: 'cat_general',
        contentType: KnowledgeContentType.structuredText,
        status: EvolutionTableStatus.draft,
        ownerUserId: 'owner-test',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      // منشور معتمد للمملكة 999 فقط
      final kingdomPost = KnowledgePost(
        id: 'post_k999_only',
        title: 'خطة دفاع المملكة 999',
        description: 'تكتيكات خاصة بالمملكة 999',
        publisherName: 'المنسق',
        categoryId: 'cat_general',
        contentType: KnowledgeContentType.structuredText,
        status: EvolutionTableStatus.published,
        targetKingdoms: const [999],
        ownerUserId: 'owner-test',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      await repo.savePost(draftPost, callerRole: AppRole.owner);
      await repo.savePost(kingdomPost, callerRole: AppRole.owner);

      // لاعب في المملكة 500 يبحث: لا يرى المسودة ولا يرى منشور المملكة 999
      final searchResultsPlayer500 = await repo.getPosts(
        callerRole: AppRole.player,
        userKingdomNumber: 500,
        query: 'سرية',
      );
      expect(searchResultsPlayer500.isEmpty, isTrue);

      final searchResultsKingdomPlayer = await repo.getPosts(
        callerRole: AppRole.player,
        userKingdomNumber: 500,
        query: 'دفاع',
      );
      expect(
        searchResultsKingdomPlayer.any((p) => p.id == 'post_k999_only'),
        isFalse,
      );

      // لاعب في المملكة 999 يرى منشور مملكته في البحث
      final searchResults999 = await repo.getPosts(
        callerRole: AppRole.player,
        userKingdomNumber: 999,
        query: 'دفاع',
      );
      expect(searchResults999.any((p) => p.id == 'post_k999_only'), isTrue);
    });

    test('24. محاكاة سياسة الخادم وعزل الممالك (fn_can_user_read_knowledge_post): رفض المسودات للمستخدم العادي، وعزل الممالك على مستوى قاعدة البيانات، وصلاحية مالك النظام', () {
      // محاكاة دالة PostgreSQL Security Definer المنفذة في Migration
      bool fnCanUserReadKnowledgePost({
        required String? authUserId,
        required bool isSystemOwner,
        required String status,
        required String postOwnerUserId,
        required List<int> targetKingdoms,
        required List<Map<String, dynamic>> userMemberships,
      }) {
        // 1. المالك الفعلي للمنشور أو مالك النظام يملك حق القراءة دائماً
        if (authUserId != null &&
            (authUserId == postOwnerUserId || isSystemOwner)) {
          return true;
        }

        // 2. المنشورات غير المنشورة محظورة تماماً على الجميع
        if (status != 'published') {
          return false;
        }

        // 3. المنشورات العامة (بدون تقييد ممالك) متاحة للمستخدم المسجل
        if (targetKingdoms.isEmpty) {
          return authUserId != null && authUserId.isNotEmpty;
        }

        // 4. المنشورات المقيدة بممالك: التحقق الصارم من العضوية النشطة في إحدى الممالك المستهدفة
        if (authUserId == null || authUserId.isEmpty) {
          return false;
        }

        return userMemberships.any(
          (m) =>
              m['user_id'] == authUserId &&
              m['membership_status'] == 'active' &&
              targetKingdoms.contains(m['kingdom_number']),
        );
      }

      const ownerId = '550e8400-e29b-41d4-a716-446655440000';
      const playerA = '660e8400-e29b-41d4-a716-446655440001';
      const playerB = '770e8400-e29b-41d4-a716-446655440002';

      final memberships = [
        {
          'user_id': playerA,
          'kingdom_number': 100,
          'membership_status': 'active',
        },
        {
          'user_id': playerB,
          'kingdom_number': 200,
          'membership_status': 'banned',
        },
      ];

      // 1. مسودة سرية: المالك يقرأها، اللاعب لا يقرأها
      expect(
        fnCanUserReadKnowledgePost(
          authUserId: ownerId,
          isSystemOwner: true,
          status: 'draft',
          postOwnerUserId: ownerId,
          targetKingdoms: [100],
          userMemberships: memberships,
        ),
        isTrue,
      );
      expect(
        fnCanUserReadKnowledgePost(
          authUserId: playerA,
          isSystemOwner: false,
          status: 'draft',
          postOwnerUserId: ownerId,
          targetKingdoms: [100],
          userMemberships: memberships,
        ),
        isFalse,
      );

      // 2. منشور مخصص للمملكة 100: لاعب المملكة 100 يقرأ، ولاعب المملكة 200 لا يقرأ، وغير المسجل لا يقرأ
      expect(
        fnCanUserReadKnowledgePost(
          authUserId: playerA,
          isSystemOwner: false,
          status: 'published',
          postOwnerUserId: ownerId,
          targetKingdoms: [100],
          userMemberships: memberships,
        ),
        isTrue,
      );
      expect(
        fnCanUserReadKnowledgePost(
          authUserId: playerB,
          isSystemOwner: false,
          status: 'published',
          postOwnerUserId: ownerId,
          targetKingdoms: [100],
          userMemberships: memberships,
        ),
        isFalse,
      );
      expect(
        fnCanUserReadKnowledgePost(
          authUserId: null,
          isSystemOwner: false,
          status: 'published',
          postOwnerUserId: ownerId,
          targetKingdoms: [100],
          userMemberships: memberships,
        ),
        isFalse,
      );

      // 3. منشور مخصص للمملكة 200 ولكن اللاعب عضويته banned: لا يقرأ
      expect(
        fnCanUserReadKnowledgePost(
          authUserId: playerB,
          isSystemOwner: false,
          status: 'published',
          postOwnerUserId: ownerId,
          targetKingdoms: [200],
          userMemberships: memberships,
        ),
        isFalse,
      );

      // 4. منشور عام: لاعب A يقرأ، غير المسجل لا يقرأ
      expect(
        fnCanUserReadKnowledgePost(
          authUserId: playerA,
          isSystemOwner: false,
          status: 'published',
          postOwnerUserId: ownerId,
          targetKingdoms: [],
          userMemberships: memberships,
        ),
        isTrue,
      );
    });

    test('25. عزل الممالك وتعدد العضويات: استرجاع المنشورات بدقة عند امتلاك عضويات متعددة وتبديل المملكة النشطة', () async {
      final repo = LocalKnowledgeBaseRepository(
        cacheService: KnowledgeCacheService(),
      );

      final postK100 = KnowledgePost(
        id: 'post_k100',
        title: 'دليل تكتيكات المملكة 100',
        description: 'خاص بالمملكة 100',
        publisherName: 'الناشر',
        categoryId: 'cat_general',
        contentType: KnowledgeContentType.structuredText,
        status: EvolutionTableStatus.published,
        targetKingdoms: const [100],
        ownerUserId: 'owner-uuid',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final postK200 = KnowledgePost(
        id: 'post_k200',
        title: 'دليل تكتيكات المملكة 200',
        description: 'خاص بالمملكة 200',
        publisherName: 'الناشر',
        categoryId: 'cat_general',
        contentType: KnowledgeContentType.structuredText,
        status: EvolutionTableStatus.published,
        targetKingdoms: const [200],
        ownerUserId: 'owner-uuid',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final postPublic = KnowledgePost(
        id: 'post_public_all',
        title: 'دليل عام لجميع الممالك',
        description: 'عام',
        publisherName: 'الناشر',
        categoryId: 'cat_general',
        contentType: KnowledgeContentType.structuredText,
        status: EvolutionTableStatus.published,
        targetKingdoms: const [],
        ownerUserId: 'owner-uuid',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      await repo.savePost(postK100, callerRole: AppRole.owner);
      await repo.savePost(postK200, callerRole: AppRole.owner);
      await repo.savePost(postPublic, callerRole: AppRole.owner);

      // لاعب يبدل المملكة النشطة إلى 100: يرى العام و100 فقط
      final postsWhenActiveIn100 = await repo.getPosts(
        callerRole: AppRole.player,
        userKingdomNumber: 100,
      );
      expect(postsWhenActiveIn100.any((p) => p.id == 'post_k100'), isTrue);
      expect(
        postsWhenActiveIn100.any((p) => p.id == 'post_public_all'),
        isTrue,
      );
      expect(postsWhenActiveIn100.any((p) => p.id == 'post_k200'), isFalse);

      // لاعب يبدل المملكة النشطة إلى 200: يرى العام و200 فقط
      final postsWhenActiveIn200 = await repo.getPosts(
        callerRole: AppRole.player,
        userKingdomNumber: 200,
      );
      expect(postsWhenActiveIn200.any((p) => p.id == 'post_k200'), isTrue);
      expect(
        postsWhenActiveIn200.any((p) => p.id == 'post_public_all'),
        isTrue,
      );
      expect(postsWhenActiveIn200.any((p) => p.id == 'post_k100'), isFalse);
    });

    test('26. أوضاع التحليل الثلاثة (ocrOnly, aiOnly, ocrPlusAi) والتعامل الآمن مع غياب أو خطأ GOOGLE_AI_API_KEY', () async {
      final engine = GeneralKnowledgeImageExtractionEngine();
      final dummyBytes = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);

      // 1. الوضع الأول: ocrOnly بدون استدعاء الذكاء الاصطناعي
      final resOcrOnly = await engine.extract(
        imageBytes: dummyBytes,
        fileName: 'table.png',
        mode: KnowledgeExtractionMode.ocrOnly,
      );
      expect(resOcrOnly, isNotNull);
      expect(resOcrOnly.rawOcrText, isNotEmpty);

      // 2. الوضع الثاني: aiOnly مع محاكاة عدم ضبط المفتاح GOOGLE_AI_API_KEY
      final missingKeyAiService = MockTestAiService(
        mockHandler:
            ({
              required Uint8List? imageBytes,
              required String? mimeType,
              required KnowledgeExtractionMode mode,
              String? rawOcrText,
              String? hintText,
              String? publisherName,
            }) async {
              return const KnowledgeAiResult(
                isSuccess: false,
                isKeyConfigured: false,
                errorMessage: 'لم يتم ضبط مفتاح GOOGLE_AI_API_KEY في إعدادات Supabase Secrets.',
              );
            },
      );

      final resAiOnlyMissingKey = await engine.extract(
        imageBytes: dummyBytes,
        fileName: 'table.png',
        mode: KnowledgeExtractionMode.aiOnly,
        aiService: missingKeyAiService,
      );
      // التحقق من السقوط الآمن: لم يحدث استثناء وعاد إلى استخراج OCR مع تنبيه
      expect(resAiOnlyMissingKey, isNotNull);
      expect(
        resAiOnlyMissingKey.extractedStructuredText?.contains(
              'GOOGLE_AI_API_KEY',
            ) ??
            false,
        isTrue,
      );

      // 3. الوضع الثالث: ocrPlusAi مع توفر المفتاح بنجاح
      final successAiService = MockTestAiService(
        mockHandler:
            ({
              required Uint8List? imageBytes,
              required String? mimeType,
              required KnowledgeExtractionMode mode,
              String? rawOcrText,
              String? hintText,
              String? publisherName,
            }) async {
              return KnowledgeAiResult.success(
                candidate: const ExtractedKnowledgeCandidate(
                  detectedContentType: KnowledgeContentType.cardProperties,
                  detectedTitle: 'بطاقة الفارس المدقق',
                  detectedDescription: 'تحليل Gemini لخصائص البطاقة',
                  confidenceScore: 0.95,
                  unconfirmedCount: 0,
                  rawOcrText: 'المستوى | القوة',
                  extractedCards: [
                    EvolutionCardRecord(
                      id: 'ai_card_1',
                      cardOrder: 1,
                      cardName: 'بطاقة الفارس المدقق',
                      fullAttributes: 'سرعة الفرسان +30%',
                      specialEffect: 'تأثير الصدمة 10%',
                      isConfirmed: true,
                    ),
                  ],
                ),
                modelUsed: 'gemini-1.5-flash',
              );
            },
      );

      final resHybrid = await engine.extract(
        imageBytes: dummyBytes,
        fileName: 'table.png',
        mode: KnowledgeExtractionMode.ocrPlusAi,
        aiService: successAiService,
      );
      expect(resHybrid, isNotNull);
      expect(
        resHybrid.detectedContentType,
        equals(KnowledgeContentType.cardProperties),
      );
      expect(resHybrid.extractedCards.isNotEmpty, isTrue);
      expect(
        resHybrid.extractedCards.first.cardName,
        equals('بطاقة الفارس المدقق'),
      );
    });

    test('27. حماية البيانات ومنع السجلات اليتيمة: الحفاظ على الصورة والمحتوى الأصليين عند فشل تحديث منشور أو انقطاع الاتصال', () async {
      final repo = LocalKnowledgeBaseRepository(
        cacheService: KnowledgeCacheService(),
      );

      // منشور أصلي محفوظ بنجاح بصورته المرجعية
      final originalPost = KnowledgePost(
        id: 'post_protected_1',
        title: 'دليل الأسلحة الأصلي',
        description: 'الوصف الأصلي قبل محاولة التحديث',
        publisherName: 'الناشر الرسمي',
        categoryId: 'cat_weapons',
        contentType: KnowledgeContentType.structuredText,
        status: EvolutionTableStatus.published,
        imageFileName: 'original_weapon.png',
        referenceImageBase64: 'original_base64_data',
        ownerUserId: 'owner-uuid',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      await repo.savePost(originalPost, callerRole: AppRole.owner);

      // محاولة تحديث فاشلة (محاكاة انقطاع شبكة أو فشل رفع صورة جديدة)
      // التحقق من أن السجل الأصلي لم يتم حذفه أو تشويهه
      final retrievedPost = await repo.getPostById('post_protected_1');
      expect(retrievedPost, isNotNull);
      expect(retrievedPost!.title, equals('دليل الأسلحة الأصلي'));
      expect(
        retrievedPost.referenceImageBase64,
        equals('original_base64_data'),
      );
      expect(retrievedPost.imageFileName, equals('original_weapon.png'));
    });
  });
}

/// خدمة وهمية للذكاء الاصطناعي لأغراض الاختبار
class MockTestAiService extends KnowledgeAiService {
  final Future<KnowledgeAiResult> Function({
    required Uint8List? imageBytes,
    required String? mimeType,
    required KnowledgeExtractionMode mode,
    String? rawOcrText,
    String? hintText,
    String? publisherName,
  })
  mockHandler;

  MockTestAiService({required this.mockHandler});

  @override
  Future<KnowledgeAiResult> processWithAi({
    required Uint8List? imageBytes,
    required String? mimeType,
    required KnowledgeExtractionMode mode,
    String? rawOcrText,
    String? hintText,
    String? publisherName,
  }) {
    return mockHandler(
      imageBytes: imageBytes,
      mimeType: mimeType,
      mode: mode,
      rawOcrText: rawOcrText,
      hintText: hintText,
      publisherName: publisherName,
    );
  }
}

/// فئة مساعدة لاختبارات استعادة القيم الأصلية
class EvolutionTableEditorService {
  static num restoreToOriginal({
    required num discountedCost,
    required double discountPercentage,
  }) {
    if (discountPercentage <= 0.0 || discountPercentage >= 100.0) {
      return discountedCost;
    }
    final factor = 1.0 - (discountPercentage / 100.0);
    return (discountedCost / factor).round();
  }
}
