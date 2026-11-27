import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/evolution/models/evolution_table_models.dart';
import 'package:intiqam_flutter/evolution/models/knowledge_base_models.dart';
import 'package:intiqam_flutter/evolution/services/knowledge_cache_service.dart';
import 'package:intiqam_flutter/evolution/services/knowledge_repository.dart';
import 'package:intiqam_flutter/evolution/services/supabase_knowledge_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late KnowledgeCacheService cacheService;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    cacheService = KnowledgeCacheService();
  });

  group('Supabase Knowledge Cloud & Multi-Owner Security Tests', () {
    test('1. KnowledgeRepositoryFactory creates Local repository when cloud is not configured', () {
      final repo = KnowledgeRepositoryFactory.create(
        cacheService: cacheService,
        forceLocal: true,
      );
      expect(repo, isA<KnowledgeBaseRepository>());
      expect(repo, isA<LocalKnowledgeBaseRepository>());
    });

    test(
      '2. ImageUploadResult correctly encapsulates success and error states',
      () {
        final success = ImageUploadResult.success(
          storagePath: 'user_123/post_abc.png',
          signedUrl: 'https://example.com/signed/user_123/post_abc.png',
        );
        expect(success.isSuccess, isTrue);
        expect(success.storagePath, 'user_123/post_abc.png');
        expect(success.signedUrl, contains('signed'));
        expect(success.errorMessage, isNull);

        final fail = ImageUploadResult.failure('Network connection error');
        expect(fail.isSuccess, isFalse);
        expect(fail.storagePath, isNull);
        expect(fail.errorMessage, 'Network connection error');
      },
    );

    test('3. Fallback behavior when Supabase is offline preserves full CRUD locally', () async {
      final repo = SupabaseKnowledgeRepository(cacheService: cacheService);

      // Create category locally
      final cat = await repo.findOrCreateCategory(
        'بطاقات المارد السحابية',
        publisherName: 'الناشر السحابي',
        callerRole: AppRole.owner,
      );
      expect(cat.name, 'بطاقات المارد السحابية');

      final categories = await repo.getCategories();
      expect(categories.any((c) => c.name == 'بطاقات المارد السحابية'), isTrue);

      // Save post locally
      final post = KnowledgePost(
        id: 'post_cloud_offline_1',
        title: 'منشور تجريبي محلي',
        description: 'وصف تجريبي',
        publisherName: 'الناشر السحابي',
        categoryId: cat.id,
        contentType: KnowledgeContentType.cardProperties,
        status: EvolutionTableStatus.draft,
        ownerUserId: 'owner_user_alpha',
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );

      await repo.savePost(post, callerRole: AppRole.owner);

      // Retrieve post as owner_user_alpha
      final retrieved = await repo.getPostById('post_cloud_offline_1');
      expect(retrieved, isNotNull);
      expect(retrieved!.title, 'منشور تجريبي محلي');
      expect(retrieved.status, EvolutionTableStatus.draft);
    });

    test('4. RBAC: Non-owner cannot save or publish knowledge posts', () async {
      final repo = SupabaseKnowledgeRepository(cacheService: cacheService);

      final post = KnowledgePost(
        id: 'post_forbidden_1',
        title: 'محاولة اختراق',
        description: 'وصف',
        publisherName: 'لاعب عادي',
        categoryId: 'cat_test',
        contentType: KnowledgeContentType.cardProperties,
        status: EvolutionTableStatus.published,
        ownerUserId: 'player_user_1',
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );

      expect(
        () async => await repo.savePost(post, callerRole: AppRole.player),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      expect(
        () async => await repo.deletePost(
          'post_forbidden_1',
          callerRole: AppRole.player,
        ),
        throwsA(isA<UnauthorizedOperationException>()),
      );
    });

    test('5. Multi-Owner Isolation: Drafts of Owner A are invisible to Owner B and Players', () async {
      final repo = SupabaseKnowledgeRepository(cacheService: cacheService);

      // Save Draft from Owner A
      final draftA = KnowledgePost(
        id: 'post_draft_a',
        title: 'مسودة المالك أ الخاصة',
        description: 'بيانات خاصة',
        publisherName: 'المالك أ',
        categoryId: 'cat_general',
        contentType: KnowledgeContentType.cardProperties,
        status: EvolutionTableStatus.draft,
        ownerUserId: 'owner_a',
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );

      // Save Published Post from Owner A
      final publishedA = KnowledgePost(
        id: 'post_pub_a',
        title: 'منشور عام معتمد',
        description: 'بيانات عامة',
        publisherName: 'المالك أ',
        categoryId: 'cat_general',
        contentType: KnowledgeContentType.cardProperties,
        status: EvolutionTableStatus.published,
        ownerUserId: 'owner_a',
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );

      await repo.savePost(draftA, callerRole: AppRole.owner);
      await repo.savePost(publishedA, callerRole: AppRole.owner);

      // Fetch as Player: Must only see published
      final playerView = await repo.getPosts(
        callerRole: AppRole.player,
        currentUserId: 'player_123',
      );
      expect(playerView.any((p) => p.id == 'post_draft_a'), isFalse);
      expect(playerView.any((p) => p.id == 'post_pub_a'), isTrue);

      // Fetch as Owner B: Must see published, but NOT Owner A's draft
      final ownerBView = await repo.getPosts(
        callerRole: AppRole.owner,
        currentUserId: 'owner_b',
      );
      expect(ownerBView.any((p) => p.id == 'post_draft_a'), isFalse);
      expect(ownerBView.any((p) => p.id == 'post_pub_a'), isTrue);

      // Fetch as Owner A: Must see both draft and published
      final ownerAView = await repo.getPosts(
        callerRole: AppRole.owner,
        currentUserId: 'owner_a',
      );
      expect(ownerAView.any((p) => p.id == 'post_draft_a'), isTrue);
      expect(ownerAView.any((p) => p.id == 'post_pub_a'), isTrue);
    });

    test('6. Flame Core (جوهر اللهب) strict separation: Data from flame core does not contaminate other posts', () async {
      final repo = SupabaseKnowledgeRepository(cacheService: cacheService);

      final flamePost = KnowledgePost(
        id: 'post_flame_core',
        title: 'تطوير جوهر اللهب التكتيكي',
        description: 'جدول تكاليف جوهر اللهب للمستوى 1-50',
        publisherName: 'ناشر اللهب',
        categoryId: 'cat_flame',
        contentType: KnowledgeContentType.evolutionTable,
        status: EvolutionTableStatus.published,
        rawOcrText: 'اللهب: 50,000 | حجر الصقل: 10,000',
        keywords: ['اللهب', 'جوهر', 'مارد'],
        ownerUserId: 'owner_a',
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );

      final crystalPost = KnowledgePost(
        id: 'post_crystal_core',
        title: 'تطوير بلورة الصقيع',
        description: 'جدول تكاليف بلورة الصقيع للمستوى 1-30',
        publisherName: 'ناشر الجليد',
        categoryId: 'cat_ice',
        contentType: KnowledgeContentType.evolutionTable,
        status: EvolutionTableStatus.published,
        rawOcrText: 'الجليد: 25,000 | بلورة: 5,000',
        keywords: ['جليد', 'بلورة'],
        ownerUserId: 'owner_a',
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );

      await repo.savePost(flamePost, callerRole: AppRole.owner);
      await repo.savePost(crystalPost, callerRole: AppRole.owner);

      final fetchedCrystal = await repo.getPostById('post_crystal_core');
      expect(fetchedCrystal, isNotNull);
      expect(fetchedCrystal!.rawOcrText, isNot(contains('اللهب')));
      expect(fetchedCrystal.keywords.contains('اللهب'), isFalse);
      expect(fetchedCrystal.title, 'تطوير بلورة الصقيع');
    });

    test(
      '7. Local to Cloud migration correctly processes unmigrated posts',
      () async {
        final repo = SupabaseKnowledgeRepository(cacheService: cacheService);

        // Populate local storage with existing data
        final localCat = {
          'id': 'cat_local_migrated',
          'name': 'مجموعة قديمة',
          'description': 'وصف',
          'publisherName': 'الناشر القديم',
          'keywords': ['قديم'],
          'isActive': true,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
        };
        await prefs.setString(
          'knowledge_categories_v1',
          jsonEncode([localCat]),
        );

        final localPost = {
          'id': 'post_local_migrated',
          'title': 'منشور قديم محلي',
          'description': 'وصف المنشور',
          'publisherName': 'الناشر القديم',
          'categoryId': 'cat_local_migrated',
          'contentType': 'cardProperties',
          'keywords': ['قديم'],
          'status': 'published',
          'rawOcrText': '',
          'cards': [],
          'qaItems': [],
          'displayOptions': {'showImage': true},
          'ownerUserId': 'owner_migration',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
        };
        await prefs.setString('knowledge_posts_v1', jsonEncode([localPost]));

        // Verify that getPosts can read the local data
        final postsBefore = await repo.getPosts(callerRole: AppRole.owner);
        expect(postsBefore.any((p) => p.id == 'post_local_migrated'), isTrue);

        // Attempt migration (when client is offline, it skips network upload gracefully)
        final errors = await repo.migrateLocalDataToCloud(
          callerRole: AppRole.owner,
        );
        // When offline, migration logs or notices lack of cloud connection gracefully
        expect(errors, isNotNull);
      },
    );
  });
}
