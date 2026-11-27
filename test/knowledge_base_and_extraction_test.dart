import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/evolution/models/evolution_table_models.dart';
import 'package:intiqam_flutter/evolution/models/knowledge_base_models.dart';
import 'package:intiqam_flutter/evolution/screens/knowledge_library_screen.dart';
import 'package:intiqam_flutter/evolution/services/evolution_calculation_service.dart';
import 'package:intiqam_flutter/evolution/services/knowledge_cache_service.dart';
import 'package:intiqam_flutter/evolution/services/knowledge_extraction_engine.dart';
import 'package:intiqam_flutter/evolution/services/knowledge_repository.dart';
import 'package:intiqam_flutter/evolution/services/knowledge_image_picker_service.dart';
import 'package:intiqam_flutter/evolution/widgets/reference_image_viewer_dialog.dart';
import 'package:intiqam_flutter/owner/screens/owner_dashboard_screen.dart';
import 'package:intiqam_flutter/owner/screens/owner_knowledge_management_screen.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

class MockImagePickerService extends KnowledgeImagePickerService {
  final KnowledgeImagePickResult pickResult;
  MockImagePickerService(this.pickResult);

  @override
  Future<KnowledgeImagePickResult> pickImage({
    ImageSource source = ImageSource.gallery,
  }) async {
    return pickResult;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('مجموعة الاختبارات الـ 16 الشاملة لمكتبة الصور والمعلومات وحاسبة التطوير', () {
    // 1. استخراج جداول الأرقام
    test(
      '1. استخراج جداول الأرقام من الصورة بدقة للمستويات والتكاليف والموارد',
      () async {
        final engine = GeneralKnowledgeImageExtractionEngine();
        final result = await engine.extract(
          imageBytes: Uint8List.fromList([1, 2, 3]),
          fileName: 'evolution_levels_table.png',
          hintText: 'جدول تطوير القلعة للمستويات من 1 إلى 350',
          explicitType: KnowledgeContentType.evolutionTable,
        );

        expect(result.detectedContentType, KnowledgeContentType.evolutionTable);
        expect(result.extractedTable, isNotNull);
        expect(result.extractedTable!.extractedRows.isNotEmpty, isTrue);
        expect(
          result.extractedTable!.detectedResources.contains('اللهب'),
          isTrue,
        );
      },
    );

    // 2. استخراج أسماء البطاقات وخصائصها وتأثيراتها
    test('2. استخراج أسماء البطاقات وخصائصها وتأثيراتها («قمع الحرب» - 179.4 - نزع السلاح)', () async {
      final engine = GeneralKnowledgeImageExtractionEngine();
      final result = await engine.extract(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        fileName: 'titan_cards.jpg',
        hintText: 'بطاقات المارد التكتيكية',
      );

      expect(result.detectedContentType, KnowledgeContentType.cardProperties);
      expect(result.extractedCards.isNotEmpty, isTrue);

      final card1 = result.extractedCards.firstWhere(
        (c) => c.cardName == 'قمع الحرب',
      );
      expect(card1.cardOrder, 1);
      expect(card1.fullAttributes, '179.4');
      expect(
        card1.specialEffect,
        contains('احتمال 100% لنزع سلاح 10% من الجنود'),
      );
      // تمييز بعض السجلات كغير مؤكدة لإتاحة مراجعة المالك
      expect(result.extractedCards.any((c) => !c.isConfirmed), isTrue);
    });

    // 3. تصحيح النصوص والأرقام قبل الاعتماد
    test('3. تصحيح النصوص والأرقام قبل الاعتماد ومراجعة غير المؤكد', () {
      const unconfirmedCard = EvolutionCardRecord(
        id: 'card_tmp_1',
        cardOrder: 1,
        cardName: 'قمع الحزب', // خطأ في التعرف الضوئي
        fullAttributes: '170.0', // رقم تقريبي
        specialEffect: 'احتمال لنزع سلاح',
        rawExtractedText: '1 | قمع الحزب | 170.0',
        isConfirmed: false,
      );

      // المالك يقوم بتصحيح وتأكيد السجل
      final correctedCard = unconfirmedCard.copyWith(
        cardName: 'قمع الحرب',
        fullAttributes: '179.4',
        specialEffect: 'احتمال 100% لنزع سلاح 10% من الجنود',
        isConfirmed: true,
      );

      expect(correctedCard.cardName, 'قمع الحرب');
      expect(correctedCard.fullAttributes, '179.4');
      expect(correctedCard.isConfirmed, isTrue);
    });

    // 4. البحث عن صورة أو مجموعة أو بطاقة أو ناشر
    test('4. البحث المرن بالاسم أو المجموعة أو البطاقة أو الناشر أو الكلمات المفتاحية', () async {
      final repo = LocalKnowledgeBaseRepository();

      // البحث باسم الناشر
      final byPublisher = await repo.getPosts(query: 'الناشر الرسمي');
      expect(byPublisher.isNotEmpty, isTrue);

      // البحث باسم البطاقة
      final byCard = await repo.getPosts(query: 'قمع الحرب');
      expect(byCard.isNotEmpty, isTrue);
      expect(byCard.first.cards.any((c) => c.cardName == 'قمع الحرب'), isTrue);

      // البحث بكلمة مفتاحية وتطبيع الهمزات العربية
      final byKeyword = await repo.getPosts(query: 'المارد');
      expect(byKeyword.isNotEmpty, isTrue);
    });

    // 5. اختيار سؤال وإظهار الإجابة الصحيحة
    test(
      '5. اختيار سؤال وإظهار الإجابة الصحيحة ديناميكياً بناءً على الحقول',
      () async {
        final repo = LocalKnowledgeBaseRepository();
        final posts = await repo.getPosts();
        final titanPost = posts.firstWhere(
          (p) => p.title.contains('بطاقات المارد'),
        );

        final qa = titanPost.qaItems.firstWhere(
          (q) => q.question.contains('الخصائص الكاملة'),
        );
        expect(qa.answer, '179.4');

        final effectQa = titanPost.qaItems.firstWhere(
          (q) => q.question.contains('قمع الحرب'),
        );
        expect(
          effectQa.answer,
          contains('احتمال 100% لنزع سلاح 10% من الجنود'),
        );
      },
    );

    // 6. التعامل مع الأسئلة التي لا توجد لها إجابة معتمدة
    test('6. التعامل مع الأسئلة التي لا توجد لها إجابة معتمدة («لا توجد بيانات معتمدة لهذه المعلومة»)', () {
      const cardWithoutEffect = EvolutionCardRecord(
        id: 'c_empty',
        cardOrder: 99,
        cardName: 'بطاقة تجريبية',
        fullAttributes: '0.0',
        specialEffect: '',
        rawExtractedText: '',
        isConfirmed: false,
      );

      final answer =
          (cardWithoutEffect.isConfirmed &&
              cardWithoutEffect.specialEffect.trim().isNotEmpty)
          ? cardWithoutEffect.specialEffect
          : 'لا توجد بيانات معتمدة لهذه المعلومة';

      expect(answer, 'لا توجد بيانات معتمدة لهذه المعلومة');
    });

    // 7. فصل بيانات الصور والجداول دون خلط
    test(
      '7. فصل بيانات الصور والجداول دون خلط بين السجلات أو المجموعات',
      () async {
        final repo = LocalKnowledgeBaseRepository();
        final posts = await repo.getPosts();

        final cardPost = posts.firstWhere(
          (p) => p.contentType == KnowledgeContentType.cardProperties,
        );
        final imageOnlyPost = posts.firstWhere(
          (p) => p.contentType == KnowledgeContentType.imageOnly,
        );

        expect(cardPost.id, isNot(equals(imageOnlyPost.id)));
        expect(cardPost.cards.isNotEmpty, isTrue);
        expect(imageOnlyPost.cards.isEmpty, isTrue);
        expect(imageOnlyPost.contentType, KnowledgeContentType.imageOnly);
      },
    );

    // 8. استعادة التكلفة الأصلية من الخصم (700 بخصم 30% -> 1000) ومنع خصم 100%
    test('8. استعادة التكلفة الأصلية من الخصم (معادلة الخصم العكسية ومنع 100%)', () {
      final calcService = EvolutionCalculationService();

      // مثال المسألة: التكلفة الظاهرة: 700، الخصم: 30% -> التكلفة الأصلية: 1000
      final result = calcService.restoreOriginalCostDetails(
        visibleCost: 700,
        discountPercentage: 30,
      );

      expect(result.restoredOriginalCost, 1000.0);
      expect(result.visibleCost, 700.0);
      expect(result.originalDiscountPercentage, 30.0);

      // منع خصم 100% أو قيم سالبة/غير صالحة
      expect(
        () => calcService.restoreOriginalCostDetails(
          visibleCost: 700,
          discountPercentage: 100,
        ),
        throwsA(isA<EvolutionCalculationException>()),
      );

      expect(
        () => calcService.restoreOriginalCostDetails(
          visibleCost: 700,
          discountPercentage: -10,
        ),
        throwsA(isA<EvolutionCalculationException>()),
      );
    });

    // 9. منع تطبيق الخصم مرتين
    test('9. منع تطبيق الخصم مرتين على الجداول المخفضة مسبقاً', () {
      final calcService = EvolutionCalculationService();
      final now = DateTime.now();

      // جدول مخصوم بالفعل بنسبة 30%
      final discountedTable = EvolutionTable(
        id: 'tbl_discounted',
        categoryId: 'cat_war',
        tableName: 'جدول بخصم مسبق',
        evolutionType: 'تطوير حربي',
        description: 'مخصوم مسبقاً في الصورة',
        originalDiscountPercentage: 30,
        status: EvolutionTableStatus.published,
        createdAt: now,
        updatedAt: now,
        ownerUserId: 'owner_1',
        rates: const [
          EvolutionRate(
            id: 'rate_0',
            name: 'بدون خصم إضافي',
            discountPercentage: 0,
          ),
          EvolutionRate(
            id: 'rate_10',
            name: 'خصم إضافي 10%',
            discountPercentage: 10,
          ),
        ],
        rows: const [
          EvolutionTableRow(level: 1, costs: {'اللهب': 0}),
          EvolutionTableRow(
            level: 2,
            costs: {'اللهب': 700}, // القيمة الظاهرة المخفضة بـ 30%
          ),
        ],
      );

      final calcResult = calcService.calculate(
        table: discountedTable,
        fromLevel: 1,
        toLevel: 2,
        rate: discountedTable.rates.last,
      );

      // التكلفة الأصلية المستعادة 100% تكون 1000 لهب
      expect(calcResult.originalTotalCosts['اللهب'], 1000.0);
      // الحساب يمنع التخفيض المزدوج ويحتفظ بالقيمة الفعلية 700 دون تطبيق خصم متكرر
      expect(calcResult.totalCosts['اللهب'], 700);
      expect(calcResult.discountSource, contains('تجنب التخفيض المزدوج'));
    });

    // 10. استنتاج نسبة الخصم ومقارنة عدة مستويات للتحقق
    test('10. استنتاج نسبة الخصم من السعر الفعلي ومقارنة عدة مستويات للتحقق من الاتساق', () {
      final calcService = EvolutionCalculationService();

      // حساب نسبة مستوى واحد: ظاهر 700 وأصل 1000 -> خصم 30%
      final singleResult = calcService.deriveDiscountPercentage(
        visiblePrice: 700,
        referenceOriginalPrice: 1000,
        level: 10,
      );
      expect(singleResult.derivedDiscountPercentage, closeTo(30.0, 0.01));

      // مقارنة عدة مستويات متسقة
      final multiConsistent = calcService.compareMultiLevelDiscounts([
        const DerivedDiscountInput(
          level: 10,
          visiblePrice: 700,
          referenceOriginalPrice: 1000,
        ),
        const DerivedDiscountInput(
          level: 20,
          visiblePrice: 1400,
          referenceOriginalPrice: 2000,
        ),
        const DerivedDiscountInput(
          level: 30,
          visiblePrice: 2100,
          referenceOriginalPrice: 3000,
        ),
      ]);
      expect(multiConsistent.isConsistent, isTrue);
      expect(multiConsistent.averageDiscountPercentage, closeTo(30.0, 0.01));

      // مقارنة عدة مستويات غير متسقة
      final multiInconsistent = calcService.compareMultiLevelDiscounts([
        const DerivedDiscountInput(
          level: 10,
          visiblePrice: 700,
          referenceOriginalPrice: 1000,
        ), // 30%
        const DerivedDiscountInput(
          level: 20,
          visiblePrice: 1000,
          referenceOriginalPrice: 2000,
        ), // 50%
      ]);
      expect(multiInconsistent.isConsistent, isFalse);
    });

    // 11. اختيار المستويات المتاحة فقط في الحاسبة
    test(
      '11. اختيار المستويات المتاحة فقط ورفض المستويات غير المعرفة أو تخمينها',
      () {
        final calcService = EvolutionCalculationService();
        final now = DateTime.now();

        final table = EvolutionTable(
          id: 'tbl_fixed_levels',
          categoryId: 'cat_war',
          tableName: 'جدول محدد المستويات',
          evolutionType: 'تطوير حربي',
          description: 'مستويات من 1 إلى 3 فقط',
          status: EvolutionTableStatus.published,
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'owner_1',
          rates: const [
            EvolutionRate(id: 'r0', name: 'أساسي', discountPercentage: 0),
          ],
          rows: const [
            EvolutionTableRow(level: 1, costs: {'لهب': 0}),
            EvolutionTableRow(level: 2, costs: {'لهب': 100}),
            EvolutionTableRow(level: 3, costs: {'لهب': 200}),
          ],
        );

        // مستوى خارج النطاق (مثلاً مستوى 10)
        expect(
          () => calcService.calculate(
            table: table,
            fromLevel: 1,
            toLevel: 10,
            rate: table.rates.first,
          ),
          throwsA(isA<EvolutionCalculationException>()),
        );
      },
    );

    // 12. منع احتساب صفوف الإجماليات مرتين
    test('12. منع احتساب صفوف الإجماليات والمجاميع الفرعية مرتين في التكلفة التراكمية', () {
      final calcService = EvolutionCalculationService();
      final now = DateTime.now();

      final tableWithTotals = EvolutionTable(
        id: 'tbl_totals',
        categoryId: 'cat_war',
        tableName: 'جدول مع صف إجمالي',
        evolutionType: 'تطوير حربي',
        description: 'يحتوي على إجمالي فرعي',
        status: EvolutionTableStatus.published,
        createdAt: now,
        updatedAt: now,
        ownerUserId: 'owner_1',
        rates: const [
          EvolutionRate(id: 'r0', name: 'أساسي', discountPercentage: 0),
        ],
        rows: const [
          EvolutionTableRow(level: 1, costs: {'اللهب': 0}),
          EvolutionTableRow(level: 2, costs: {'اللهب': 50}),
          EvolutionTableRow(level: 3, costs: {'اللهب': 50}),
          EvolutionTableRow(
            level: 3,
            costs: {'اللهب': 100},
            isMilestone: true, // صف إجمالي لا يجب جمعه
          ),
        ],
      );

      final result = calcService.calculate(
        table: tableWithTotals,
        fromLevel: 1,
        toLevel: 3,
        rate: tableWithTotals.rates.first,
      );

      // التكلفة الصحيحة 50 + 50 = 100 (وليس 200 بمضاعفة صف الإجمالي)
      expect(result.totalCosts['اللهب'], 100);
      expect(result.transitionsCount, 2);
    });

    // 13. عرض الصورة وتكبيرها وتصغيرها وحفظ الكاش
    testWidgets(
      '13. عرض الصورة الأصلية في نافذة المعاينة والتحقق من حفظ واسترجاع الكاش',
      (tester) async {
        final cacheService = KnowledgeCacheService();
        final sampleBytes = Uint8List.fromList([10, 20, 30, 40]);

        // تخزين بايتات الصورة في الكاش
        cacheService.cacheImage(
          imageId: 'img_titan_1',
          bytes: sampleBytes,
          version: 1,
        );

        // استرجاع الكاش مع التحقق من الإصدار
        final cachedBytes = cacheService.getCachedImage(
          imageId: 'img_titan_1',
          expectedVersion: 1,
        );
        expect(cachedBytes, isNotNull);
        expect(cachedBytes!.length, 4);

        // إبطال الكاش عند تغير الإصدار
        final outdatedBytes = cacheService.getCachedImage(
          imageId: 'img_titan_1',
          expectedVersion: 2,
        );
        expect(outdatedBytes, isNull);

        // اختبار نافذة المعاينة الرسومية
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: ReferenceImageViewerDialog(
                title: 'معاينة صورة بطاقات المارد',
                imageFileName: 'titan.png',
              ),
            ),
          ),
        );

        expect(find.textContaining('معاينة صورة بطاقات المارد'), findsWidgets);
        expect(find.byType(InteractiveViewer), findsOneWidget);
      },
    );

    // 14. حماية بيانات المالك من تعديل اللاعبين
    test(
      '14. حماية بيانات المالك من تعديل اللاعبين وفرض الحماية في طبقة البيانات',
      () async {
        final repo = LocalKnowledgeBaseRepository();
        final now = DateTime.now();

        // محاولة إنشاء منشور من حساب لاعب عادي
        final newPost = KnowledgePost(
          id: 'hack_post',
          title: 'محاولة اختراق',
          description: 'منشور غير مصرح',
          publisherName: 'لاعب',
          categoryId: 'cat_test',
          contentType: KnowledgeContentType.cardProperties,
          status: EvolutionTableStatus.published,
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'player_123',
        );

        expect(
          () async => await repo.savePost(newPost, callerRole: AppRole.player),
          throwsA(isA<UnauthorizedOperationException>()),
        );

        expect(
          () async => await repo.deletePost(
            'post_titan_cards_1',
            callerRole: AppRole.player,
          ),
          throwsA(isA<UnauthorizedOperationException>()),
        );
      },
    );

    // 15. عدم إظهار المسودات أو العناصر المخفية للاعب
    test(
      '15. عدم إظهار المسودات أو العناصر المخفية للاعب وعرض المنشور فقط',
      () async {
        final repo = LocalKnowledgeBaseRepository();
        final now = DateTime.now();

        // حفظ منشور كمسودة بواسطة المالك
        final draftPost = KnowledgePost(
          id: 'post_draft_secret',
          title: 'مسودة سرية غير منشورة',
          description: 'بيانات غير معتمدة بعد',
          publisherName: 'الناشر الرسمي',
          categoryId: 'cat_titan_cards',
          contentType: KnowledgeContentType.cardProperties,
          status: EvolutionTableStatus.draft,
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'owner_user',
        );
        await repo.savePost(draftPost, callerRole: AppRole.owner);

        // حساب اللاعب يقرأ المنشورات
        final playerPosts = await repo.getPosts(callerRole: AppRole.player);

        // التحقق من أن المسودة لا تظهر للاعب مطلقاً
        expect(playerPosts.any((p) => p.id == 'post_draft_secret'), isFalse);
        // المنشور المعتمد يظهر بشكل طبيعي
        expect(playerPosts.any((p) => p.id == 'post_titan_cards_1'), isTrue);
      },
    );

    // 16. تقييد معدل طلبات اللاعب بحد أقصى 50 طلباً بالدقيقة
    test(
      '16. تقييد معدل طلبات اللاعب بحد أقصى 50 طلباً في الدقيقة وحظر الزيادة',
      () {
        final limiter = KnowledgeRateLimiter();
        const playerId = 'player_alpha_test_1';
        limiter.reset(playerId);

        // تنفيذ 50 طلباً مسموحاً
        for (int i = 0; i < 50; i++) {
          final status = limiter.checkAndRecord(playerId);
          expect(
            status.isAllowed,
            isTrue,
            reason: 'الطلب رقم ${i + 1} يجب أن يكون مسموحاً',
          );
        }

        // الطلب رقم 51 يجب رفضه مع رسالة تنبيه
        final blockedStatus = limiter.checkAndRecord(playerId);
        expect(blockedStatus.isAllowed, isFalse);
        expect(blockedStatus.remainingRequests, 0);
        expect(
          blockedStatus.messageArabic,
          contains('تم تجاوز الحد المسموح به للطلبات (50 طلباً/دقيقة)'),
        );
      },
    );
  });

  group('اختبارات الواجهات الرسومية لمكتبة المعرفة ولوحة المالك', () {
    testWidgets(
      'شاشة مكتبة المعرفة (KnowledgeLibraryScreen) تعرض البطاقات والبحث والأسئلة',
      (tester) async {
        final repo = LocalKnowledgeBaseRepository();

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

        // التأكد من ظهور عنوان الشاشة وقسم البحث
        expect(find.text('مكتبة المعلومات والخصائص'), findsOneWidget);
        expect(find.byKey(const Key('knowledge_search_input')), findsOneWidget);

        // التأكد من ظهور بطاقة «قمع الحرب»
        expect(find.text('قمع الحرب'), findsWidgets);

        // التأكد من وجود القائمة المنسدلة للأسئلة الديناميكية
        expect(
          find.byKey(const Key('dynamic_question_dropdown')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'شاشة إدارة مكتبة المعرفة للمالك (OwnerKnowledgeManagementScreen) تفتح بنجاح للمالك',
      (tester) async {
        final repo = LocalKnowledgeBaseRepository();

        await tester.pumpWidget(
          MaterialApp(
            home: OwnerKnowledgeManagementScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              repository: repo,
              overrideRole: AppRole.owner,
            ),
          ),
        );

        await tester.pumpAndSettle();

        // التحقق من ظهور عناصر الإدارة للمالك
        expect(
          find.textContaining('إدارة مكتبة الصور والمعلومات'),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('open_upload_post_dialog_btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('owner_upload_image_header_btn')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('owner_upload_image_fab')), findsOneWidget);
        expect(
          find.byKey(const Key('open_create_category_dialog_btn')),
          findsOneWidget,
        );
      },
    );
  });

  group(
    'اختبارات التحسينات الشاملة لزر الرفع والنماذج والبحث والشخص المرتبط',
    () {
      test('17. فحص خدمة اختيار الصور والتحقق من الصيغ المعتمدة ورفض غير المدعومة (PNG, JPG, WebP vs PDF, GIF)', () {
        expect(
          KnowledgeImagePickerService.isExtensionSupported('card_titan.png'),
          isTrue,
        );
        expect(
          KnowledgeImagePickerService.isExtensionSupported('photo.jpg'),
          isTrue,
        );
        expect(
          KnowledgeImagePickerService.isExtensionSupported('photo.jpeg'),
          isTrue,
        );
        expect(
          KnowledgeImagePickerService.isExtensionSupported('graphic.webp'),
          isTrue,
        );

        expect(
          KnowledgeImagePickerService.isExtensionSupported('document.pdf'),
          isFalse,
        );
        expect(
          KnowledgeImagePickerService.isExtensionSupported('animation.gif'),
          isFalse,
        );
        expect(
          KnowledgeImagePickerService.isExtensionSupported('data.txt'),
          isFalse,
        );

        final picker = KnowledgeImagePickerService();
        final validBytes = Uint8List.fromList([
          137,
          80,
          78,
          71,
          13,
          10,
          26,
          10,
        ]); // PNG header
        final successResult = picker.processImageBytes(
          bytes: validBytes,
          fileName: 'test_card.png',
        );
        expect(successResult.isSuccess, isTrue);
        expect(successResult.fileName, 'test_card.png');
        expect(successResult.extension, 'png');
        expect(successResult.base64Data, isNotEmpty);

        final invalidResult = picker.processImageBytes(
          bytes: validBytes,
          fileName: 'unsupported.pdf',
        );
        expect(invalidResult.isSuccess, isFalse);
        expect(
          invalidResult.errorMessageArabic,
          contains('صيغة الملف غير مدعومة'),
        );
      });

      test('18. التحقق من منع تكرار الأصناف وتطبيع النصوص والمسافات (findOrCreateCategory)', () async {
        final repo = LocalKnowledgeBaseRepository();

        // إنشاء صنف أول
        final cat1 = await repo.findOrCreateCategory(
          'بطاقات الحرب',
          callerRole: AppRole.owner,
          publisherName: 'الناشر الرسمي',
        );
        expect(cat1.name, 'بطاقات الحرب');

        // محاولة إنشاء نفس الصنف مع مسافات زائدة
        final cat2 = await repo.findOrCreateCategory(
          '  بطاقات الحرب   ',
          callerRole: AppRole.owner,
        );
        expect(cat2.id, cat1.id); // نفس الصنف تماماً لمنع التكرار

        // محاولة إنشاء صنف باختلاف همزة
        final cat3 = await repo.findOrCreateCategory(
          'إدارة القلاع',
          callerRole: AppRole.owner,
        );
        final cat4 = await repo.findOrCreateCategory(
          'ادارة القلاع', // بدون همزة
          callerRole: AppRole.owner,
        );
        expect(cat4.id, cat3.id); // تم اكتشاف التشابه ومنع التكرار
      });

      test('19. تجميع الصور والجداول تحت اسم الشخص والبحث والفلترة', () async {
        final repo = LocalKnowledgeBaseRepository();
        final now = DateTime.now();

        // إنشاء منشورين لشخص معين «أبو فهد»
        final post1 = KnowledgePost(
          id: 'post_person_1',
          title: 'بطاقات أبو فهد التكتيكية',
          description: 'مجموعة بطاقات خاصة',
          publisherName: 'الناشر الرسمي',
          categoryId: 'cat_war_cards',
          contentType: KnowledgeContentType.cardProperties,
          associatedPersonName: 'أبو فهد',
          status: EvolutionTableStatus.published,
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'owner_user',
        );
        await repo.savePost(post1, callerRole: AppRole.owner);

        final post2 = KnowledgePost(
          id: 'post_person_2',
          title: 'جدول تطوير قلعة أبو فهد',
          description: 'تطويرات القلعة',
          publisherName: 'الناشر الرسمي',
          categoryId: 'cat_castles',
          contentType: KnowledgeContentType.evolutionTable,
          associatedPersonName: 'أبو فهد',
          status: EvolutionTableStatus.published,
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'owner_user',
        );
        await repo.savePost(post2, callerRole: AppRole.owner);

        // البحث باسم الشخص عبر فلتر personName
        final personPosts = await repo.getPosts(personName: 'أبو فهد');
        expect(personPosts.length, 2);
        expect(personPosts.any((p) => p.id == 'post_person_1'), isTrue);
        expect(personPosts.any((p) => p.id == 'post_person_2'), isTrue);

        // البحث باسم الشخص عبر نص البحث العام query
        final queryPosts = await repo.getPosts(query: 'ابو فهد');
        expect(queryPosts.any((p) => p.id == 'post_person_1'), isTrue);
      });

      testWidgets(
        '20. التحقق من وجود التبويب الخامس وزر الرفع السريع في لوحة المالك (OwnerDashboardScreen)',
        (tester) async {
          await tester.pumpWidget(
            MaterialApp(
              home: OwnerDashboardScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                overrideRole: AppRole.owner,
              ),
            ),
          );

          await tester.pumpAndSettle();

          // التحقق من وجود التبويب الخامس «الصور والمعلومات»
          expect(
            find.byKey(const Key('owner_knowledge_library_tab')),
            findsOneWidget,
          );
          expect(find.text('الصور والمعلومات'), findsOneWidget);

          // التحقق من وجود زر الرفع السريع في واجهة المالك
          expect(
            find.byKey(const Key('owner_quick_upload_image_btn')),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        '21. شاشة المالك تعرض زر الرفع وتفتح نموذج إضافة الصورة مع الحقول المطلوبة',
        (tester) async {
          final repo = LocalKnowledgeBaseRepository();

          await tester.pumpWidget(
            MaterialApp(
              home: OwnerKnowledgeManagementScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                repository: repo,
                overrideRole: AppRole.owner,
              ),
            ),
          );

          await tester.pumpAndSettle();

          // الضغط على زر رفع صورة جديدة
          await tester.tap(
            find.byKey(const Key('owner_upload_image_header_btn')),
          );
          await tester.pumpAndSettle();

          // التحقق من ظهور حقول النموذج المطلوبة
          expect(
            find.byKey(const Key('select_image_file_btn')),
            findsOneWidget,
          );
          expect(find.byKey(const Key('post_title_input')), findsOneWidget);
          expect(
            find.byKey(const Key('associated_person_input')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('post_content_type_dropdown')),
            findsOneWidget,
          );
          expect(find.byKey(const Key('post_status_dropdown')), findsOneWidget);
          expect(
            find.byKey(const Key('save_post_as_draft_btn')),
            findsOneWidget,
          );
          expect(find.byKey(const Key('publish_post_btn')), findsOneWidget);

          // التحقق من ظهور تنبيه التخزين المحلي
          expect(find.textContaining('تخزين محلي'), findsOneWidget);
        },
      );
    },
  );

  group('الاختبارات العملية الإلزامية الستة (A إلى F) لمنع تكرار مشاكل الصور والبيانات وعزل الحسابات', () {
    // الاختبار A: صورة جوهر اللهب
    test('الاختبار A: إضافة صورة جوهر اللهب بعنوان مناسب وحفظها كمسودة غير معتمدة افتراضياً', () async {
      final repo = LocalKnowledgeBaseRepository();
      const flamePostId = 'post_flame_test_a';

      final flamePost = KnowledgePost(
        id: flamePostId,
        title: 'جوهر اللهب الملكي',
        description: 'بطاقة جوهر اللهب لتطوير العتاد',
        publisherName: 'الناشر الرسمي',
        categoryId: 'cat_flame',
        contentType: KnowledgeContentType.cardProperties,
        referenceImageBase64: 'base64_flame_test_data',
        imageFileName: 'flame_core.png',
        imageFingerprint: 'img_fp_flame_12345',
        status: EvolutionTableStatus.draft, // مسودة غير معتمدة افتراضياً
        cards: const [
          EvolutionCardRecord(
            id: 'card_flame_1',
            cardOrder: 1,
            cardName: 'جوهر اللهب',
            fullAttributes: '350.0',
            specialEffect: 'زيادة ضرر اللهب 25%',
            isConfirmed: false, // غير معتمدة افتراضياً
          ),
        ],
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
        ownerUserId: 'owner-admin',
      );

      await repo.savePost(flamePost, callerRole: AppRole.owner);

      final fetchedPosts = await repo.getPosts(callerRole: AppRole.owner);
      final saved = fetchedPosts.firstWhere((p) => p.id == flamePostId);

      expect(saved.title, 'جوهر اللهب الملكي');
      expect(saved.status, EvolutionTableStatus.draft);
      expect(saved.isPublished, isFalse);
      expect(saved.cards.first.isConfirmed, isFalse);
    });

    // الاختبار B: صورة مختلفة تماماً
    test('الاختبار B: صورة مختلفة تماماً لا تحتوي بيانات جوهر اللهب وتغيير العنوان لا يغير الصورة', () async {
      final engine = GeneralKnowledgeImageExtractionEngine();
      final repo = LocalKnowledgeBaseRepository();

      // استخراج لصورة أخرى بمحتوى مختلف تماماً
      final extractionResult = await engine.extract(
        imageBytes: Uint8List.fromList([10, 20, 30, 40]),
        fileName: 'iron_shield_infantry.png',
        hintText: 'درع المشاة الحديدي الدفاعي',
        explicitType: KnowledgeContentType.cardProperties,
      );

      // التحقق من أن بياناتها لا تحتوي تلقائياً على اسم جوهر اللهب أو خصائصه أو قمع الحرب
      expect(
        extractionResult.extractedCards.any(
          (c) => c.cardName.contains('اللهب'),
        ),
        isFalse,
      );
      expect(
        extractionResult.extractedCards.any((c) => c.cardName == 'قمع الحرب'),
        isFalse,
      );

      const shieldPostId = 'post_shield_test_b';
      final shieldPost = KnowledgePost(
        id: shieldPostId,
        title: 'درع المشاة الحديدي',
        description: 'خصائص درع المشاة الدفاعي',
        publisherName: 'الناشر الرسمي',
        categoryId: 'cat_defense',
        contentType: KnowledgeContentType.cardProperties,
        referenceImageBase64: 'base64_iron_shield_data',
        imageFileName: 'iron_shield_infantry.png',
        imageFingerprint: 'img_fp_iron_shield_98765',
        status: EvolutionTableStatus.draft,
        cards: const [
          EvolutionCardRecord(
            id: 'card_shield_1',
            cardOrder: 1,
            cardName: 'درع المشاة الحديدي',
            fullAttributes: '120.0',
            specialEffect: 'تقليل ضرر المشاة 15%',
            isConfirmed: false,
          ),
        ],
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
        ownerUserId: 'owner-admin',
      );

      await repo.savePost(shieldPost, callerRole: AppRole.owner);

      // تغيير عنوان المنشور
      final updatedPost = shieldPost.copyWith(
        title: 'درع المشاة المطور - الفئة الثانية',
        updatedAt: DateTime.now().toUtc(),
      );
      await repo.savePost(updatedPost, callerRole: AppRole.owner);

      final fetchedPosts = await repo.getPosts(callerRole: AppRole.owner);
      final fetched = fetchedPosts.firstWhere((p) => p.id == shieldPostId);

      // التحقق من أن تغيير العنوان لم يغير الصورة أو يجعلها جوهر اللهب
      expect(fetched.title, 'درع المشاة المطور - الفئة الثانية');
      expect(fetched.referenceImageBase64, 'base64_iron_shield_data');
      expect(fetched.imageFileName, 'iron_shield_infantry.png');
      expect(fetched.imageFingerprint, 'img_fp_iron_shield_98765');
      expect(fetched.cards.first.cardName, 'درع المشاة الحديدي');
      expect(fetched.cards.any((c) => c.cardName.contains('اللهب')), isFalse);
    });

    // الاختبار C: صورتان بعنوانين متشابهين
    test('الاختبار C: صورتان مختلفتان بعناوين متشابهة تبقيان مستقلتين تماماً في السجل والاعتماد', () async {
      final repo = LocalKnowledgeBaseRepository();

      final post1 = KnowledgePost(
        id: 'post_tactic_alpha',
        title: 'بطاقات التكتيك الحربي',
        description: 'النسخة الأولى من بطاقات التكتيك',
        publisherName: 'الناشر الرسمي',
        categoryId: 'cat_tactics',
        contentType: KnowledgeContentType.cardProperties,
        referenceImageBase64: 'base64_tactic_alpha',
        imageFileName: 'tactic_alpha.png',
        imageFingerprint: 'fp_alpha_111',
        status: EvolutionTableStatus.draft,
        cards: const [
          EvolutionCardRecord(
            id: 'card_alpha_1',
            cardOrder: 1,
            cardName: 'تكتيك الهجوم السريع',
            fullAttributes: '50.0',
            specialEffect: 'سرعة زحف 10%',
            isConfirmed: false,
          ),
        ],
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
        ownerUserId: 'owner-admin',
      );

      final post2 = KnowledgePost(
        id: 'post_tactic_beta',
        title: 'بطاقات التكتيك الحربي', // نفس العنوان المتشابه تماماً
        description: 'النسخة الثانية من بطاقات التكتيك',
        publisherName: 'الناشر الرسمي',
        categoryId: 'cat_tactics',
        contentType: KnowledgeContentType.cardProperties,
        referenceImageBase64: 'base64_tactic_beta', // صورة مختلفة
        imageFileName: 'tactic_beta.png',
        imageFingerprint: 'fp_beta_222',
        status: EvolutionTableStatus.published, // حالة اعتماد مختلفة
        cards: const [
          EvolutionCardRecord(
            id: 'card_beta_1',
            cardOrder: 1,
            cardName: 'تكتيك الحصار المتقدم',
            fullAttributes: '95.0',
            specialEffect: 'تخفيض دفاع العدو 20%',
            isConfirmed: true, // معتمدة
          ),
        ],
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
        ownerUserId: 'owner-admin',
      );

      await repo.savePost(post1, callerRole: AppRole.owner);
      await repo.savePost(post2, callerRole: AppRole.owner);

      final allPosts = await repo.getPosts(callerRole: AppRole.owner);
      final p1 = allPosts.firstWhere((p) => p.id == 'post_tactic_alpha');
      final p2 = allPosts.firstWhere((p) => p.id == 'post_tactic_beta');

      expect(p1.id != p2.id, isTrue);
      expect(p1.referenceImageBase64, 'base64_tactic_alpha');
      expect(p2.referenceImageBase64, 'base64_tactic_beta');
      expect(p1.cards.first.cardName, 'تكتيك الهجوم السريع');
      expect(p2.cards.first.cardName, 'تكتيك الحصار المتقدم');
      expect(p1.cards.first.isConfirmed, isFalse);
      expect(p2.cards.first.isConfirmed, isTrue);
      expect(p1.status, EvolutionTableStatus.draft);
      expect(p2.status, EvolutionTableStatus.published);
    });

    // الاختبار D: استبدال الصورة
    test('الاختبار D: استبدال صورة منشور بصورة جديدة يبطل نتيجة الاستخراج السابقة ويحدث البصمة', () async {
      final repo = LocalKnowledgeBaseRepository();

      const originalPostId = 'post_replaceable_image';
      final originalPost = KnowledgePost(
        id: originalPostId,
        title: 'منشور تجريبي للاستبدال',
        description: 'وصف أولي',
        publisherName: 'الناشر الرسمي',
        categoryId: 'cat_general',
        contentType: KnowledgeContentType.cardProperties,
        referenceImageBase64: 'base64_old_image',
        imageFileName: 'old_card.png',
        imageFingerprint: 'fp_old_image_001',
        status: EvolutionTableStatus.draft,
        cards: const [
          EvolutionCardRecord(
            id: 'card_old_1',
            cardOrder: 1,
            cardName: 'بطاقة قديمة',
            fullAttributes: '10.0',
            specialEffect: 'تأثير قديم',
            isConfirmed: true,
          ),
        ],
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
        ownerUserId: 'owner-admin',
      );

      await repo.savePost(originalPost, callerRole: AppRole.owner);

      // استبدال الصورة بصورة جديدة: إعادة ضبط البيانات وحالة الاعتماد
      final replacedPost = originalPost.copyWith(
        referenceImageBase64: 'base64_new_replacement_image',
        imageFileName: 'new_card.png',
        imageFingerprint: 'fp_new_image_002',
        cards: const [
          EvolutionCardRecord(
            id: 'card_new_1',
            cardOrder: 1,
            cardName: 'بطاقة مستخرجة جديدة',
            fullAttributes: '20.0',
            specialEffect: 'تأثير جديد',
            isConfirmed: false, // يعود كغير معتمد بعد استبدال الصورة
          ),
        ],
        updatedAt: DateTime.now().toUtc(),
      );

      await repo.savePost(replacedPost, callerRole: AppRole.owner);

      final fetched = (await repo.getPosts(callerRole: AppRole.owner))
          .firstWhere((p) => p.id == originalPostId);

      expect(fetched.imageFileName, 'new_card.png');
      expect(fetched.referenceImageBase64, 'base64_new_replacement_image');
      expect(fetched.imageFingerprint, 'fp_new_image_002');
      expect(fetched.cards.first.cardName, 'بطاقة مستخرجة جديدة');
      expect(fetched.cards.first.isConfirmed, isFalse);
    });

    // الاختبار E: الحسابات (Account Isolation)
    test('الاختبار E: عزل المسودات بين الحسابات وعدم تسرب بيانات المراجعة للمستخدمين الآخرين أو اللاعبين', () async {
      final repo = LocalKnowledgeBaseRepository();

      const owner1DraftId = 'post_owner_1_secret_draft';
      final owner1Draft = KnowledgePost(
        id: owner1DraftId,
        title: 'مسودة سرية للمالك الأول',
        description: 'بيانات غير معتمدة تخص المالك الأول',
        publisherName: 'المالك 1',
        categoryId: 'cat_secret',
        contentType: KnowledgeContentType.cardProperties,
        status: EvolutionTableStatus.draft, // مسودة
        ownerUserId: 'owner_user_uuid_1', // تخص المالك الأول فقط
        cards: const [],
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );

      await repo.savePost(owner1Draft, callerRole: AppRole.owner);

      // مالك ثانٍ (owner_user_uuid_2) يطلب المنشورات
      final owner2Posts = await repo.getPosts(
        callerRole: AppRole.owner,
        currentUserId: 'owner_user_uuid_2',
      );
      // يجب ألا تظهر مسودة المالك الأول للمالك الثاني
      expect(owner2Posts.any((p) => p.id == owner1DraftId), isFalse);

      // لاعب عادي يطلب المنشورات
      final playerPosts = await repo.getPosts(
        callerRole: AppRole.player,
        currentUserId: 'player_user_uuid_99',
      );
      // اللاعب لا يرى أي مسودات إطلاقاً
      expect(playerPosts.any((p) => p.id == owner1DraftId), isFalse);

      // المالك الأول صاحب المسودة يراها
      final owner1Posts = await repo.getPosts(
        callerRole: AppRole.owner,
        currentUserId: 'owner_user_uuid_1',
      );
      expect(owner1Posts.any((p) => p.id == owner1DraftId), isTrue);

      // الآن المالك الأول ينشر المسودة للجميع
      await repo.updatePostStatus(
        owner1DraftId,
        EvolutionTableStatus.published,
        callerRole: AppRole.owner,
      );

      // بعد النشر والاعتماد، تصبح مرئية للاعب والمالك الثاني
      final playerPostsAfterPublish = await repo.getPosts(
        callerRole: AppRole.player,
        currentUserId: 'player_user_uuid_99',
      );
      expect(playerPostsAfterPublish.any((p) => p.id == owner1DraftId), isTrue);
    });

    // الاختبار F: واجهة المستخدم (Desktop & Mobile)
    testWidgets(
      'الاختبار F: واجهة المستخدم - التحقق من زر الإضافة واختيار صورة حقيقية والمعاينة والإدخال اليدوي وشاشة الهاتف',
      (tester) async {
        final repo = LocalKnowledgeBaseRepository();

        // بكسل 1x1 بصيغة PNG صالحة ومكتملة تماماً
        final validPngBytes = Uint8List.fromList(const [
          0x89,
          0x50,
          0x4E,
          0x47,
          0x0D,
          0x0A,
          0x1A,
          0x0A,
          0x00,
          0x00,
          0x00,
          0x0D,
          0x49,
          0x48,
          0x44,
          0x52,
          0x00,
          0x00,
          0x00,
          0x01,
          0x00,
          0x00,
          0x00,
          0x01,
          0x08,
          0x06,
          0x00,
          0x00,
          0x00,
          0x1F,
          0x15,
          0xC4,
          0x89,
          0x00,
          0x00,
          0x00,
          0x0A,
          0x49,
          0x44,
          0x41,
          0x54,
          0x78,
          0x9C,
          0x63,
          0x00,
          0x01,
          0x00,
          0x00,
          0x05,
          0x00,
          0x01,
          0x0D,
          0x0A,
          0x2D,
          0xB4,
          0x00,
          0x00,
          0x00,
          0x00,
          0x49,
          0x45,
          0x4E,
          0x44,
          0xAE,
          0x42,
          0x60,
          0x82,
        ]);

        final mockPicker = MockImagePickerService(
          KnowledgeImagePickResult.success(
            bytes: validPngBytes,
            fileName: 'real_user_card.png',
            extension: 'png',
          ),
        );

        // 1. اختبار سطح المكتب
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: OwnerKnowledgeManagementScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              repository: repo,
              imagePickerService: mockPicker,
              overrideRole: AppRole.owner,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من وجود الزر الواضح «إضافة صورة لاستخراج البيانات»
        final addBtnFinder = find.byKey(
          const Key('owner_add_image_for_extraction_btn'),
        );
        expect(addBtnFinder, findsOneWidget);
        expect(find.text('إضافة صورة لاستخراج البيانات'), findsWidgets);

        // الضغط لفتح نافذة الإضافة
        await tester.tap(addBtnFinder);
        await tester.pumpAndSettle();

        // التحقق من حالة "لم يتم اختيار صورة"
        expect(
          find.byKey(const Key('extraction_status_no_image')),
          findsOneWidget,
        );

        // الضغط على اختيار صورة من الجهاز
        await tester.tap(find.byKey(const Key('select_image_file_btn')));
        await tester.pumpAndSettle();

        // التحقق من حالة "صورة مختارة" وظهور اسم الملف
        expect(
          find.byKey(const Key('extraction_status_image_selected')),
          findsOneWidget,
        );
        expect(find.text('real_user_card.png'), findsOneWidget);

        // الضغط على زر إضافة بطاقة يدوياً بعد التمرير إليه
        final addManualBtn = find.byKey(const Key('add_card_manually_btn'));
        await tester.ensureVisible(addManualBtn);
        await tester.tap(addManualBtn);
        await tester.pumpAndSettle();

        // التحقق من ظهور حقول مراجعة البطاقة وأن التأكيد معطل افتراضياً
        expect(find.byKey(const Key('review_card_name_input')), findsOneWidget);
        final checkboxFinder = find.byKey(
          const Key('confirm_card_item_checkbox'),
        );
        await tester.ensureVisible(checkboxFinder);
        expect(checkboxFinder, findsOneWidget);
        final checkboxWidget = tester.widget<Checkbox>(checkboxFinder);
        expect(checkboxWidget.value, isFalse); // مسودة غير معتمدة افتراضياً

        // تأكيد البطاقة صراحة من قبل المالك
        await tester.tap(checkboxFinder);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Checkbox>(
                find.byKey(const Key('confirm_card_item_checkbox')),
              )
              .value,
          isTrue,
        );

        // حفظ كمسودة
        final saveDraftBtn = find.byKey(const Key('save_post_as_draft_btn'));
        await tester.ensureVisible(saveDraftBtn);
        await tester.tap(saveDraftBtn);
        await tester.pumpAndSettle();

        // التحقق من ظهور المنشور في القائمة بحالة مسودة
        expect(find.text('real_user_card'), findsOneWidget);

        // 2. اختبار شاشة الهاتف (390px عرض) للتأكد من عدم حدوث تجاوز في المساحة (overflow)
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('owner_add_image_for_extraction_fab')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull); // لا يوجد أي خطأ overflow
      },
    );
  });
}
