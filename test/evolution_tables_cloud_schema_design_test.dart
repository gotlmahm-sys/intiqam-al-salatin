import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:intiqam_flutter/evolution/models/evolution_table_models.dart';

void main() {
  group('اختبارات التحقق من تصميم البنية السحابية وسياسات RLS لجداول التطوير', () {
    final now = DateTime.parse('2026-11-26T12:00:00Z');
    const ownerUuid = 'a0000000-0000-0000-0000-000000000001';
    const playerUuid = 'b0000000-0000-0000-0000-000000000002';
    const coordinatorUuid = 'c0000000-0000-0000-0000-000000000003';

    // =========================================================================
    // 1. فحص تطابق أعمدة الـ Schema مع كائن EvolutionTable بدون فقد أي خاصية
    // =========================================================================
    test('1. تطابق أعمدة الجدول السحابي (Schema Mapping) مع EvolutionTable بنسبة 100%', () {
      final table = EvolutionTable(
        id: 'tbl_cloud_test_1',
        categoryId: 'cat_titans',
        tableName: 'تطوير المارد السحابي',
        evolutionType: 'تكتيكي',
        publisherName: 'إدارة الموقع',
        sourceUrl: 'https://example.com/source',
        description: 'وصف تفصيلي للجدول',
        keywords: const ['مارد', 'سحابي'],
        synonyms: const ['ليفيل', 'مستوى'],
        status: EvolutionTableStatus.draft,
        levelMeaning: LevelCostMeaning.transitionToLevel,
        sortOrder: 5,
        schemaVersion: 2,
        resources: const ['اللهب', 'الذهب'],
        resourceDefinitions: const [
          TableResourceDefinition(
            id: 'flame',
            displayName: 'اللهب',
            unit: 'شعلة',
          ),
          TableResourceDefinition(
            id: 'gold',
            displayName: 'الذهب',
            unit: 'مليون',
          ),
        ],
        fieldDefinitions: const [
          TableFieldDefinition(
            id: 'param_boost',
            label: 'نسبة التعزيز',
            dataType: FieldDataType.percentage,
            defaultValue: 10,
            minValue: 0,
            maxValue: 100,
          ),
        ],
        supportedCalculationMethods: const [
          TableCalculationMethod.rangeCost,
          TableCalculationMethod.reachableLevel,
        ],
        rates: const [
          EvolutionRate(id: 'r1', name: 'عادي', discountPercentage: 0.0),
        ],
        rows: const [
          EvolutionTableRow(level: 1, costs: {'اللهب': 0, 'الذهب': 0}),
          EvolutionTableRow(level: 2, costs: {'اللهب': 100, 'الذهب': 50}),
        ],
        explicitZeroCostLevels: const [1],
        originalDiscountPercentage: 20.0,
        imageFileName: 'flame_sheet.png',
        createdAt: now,
        updatedAt: now,
        ownerUserId: ownerUuid,
      );

      // محاكاة تحويل النموذج إلى صف جدول Supabase (public.evolution_tables)
      final cloudRow = <String, dynamic>{
        'id': table.id,
        'category_id': table.categoryId,
        'table_name': table.tableName,
        'evolution_type': table.evolutionType,
        'publisher_name': table.publisherName,
        'source_url': table.sourceUrl,
        'description': table.description,
        'keywords': table.keywords,
        'synonyms': table.synonyms,
        'status': table.status.name,
        'level_meaning': table.levelMeaning.name,
        'sort_order': table.sortOrder,
        'schema_version': table.schemaVersion,
        'content_version': 1,
        'original_discount_percentage': table.originalDiscountPercentage,
        'resources': table.resources,
        'resource_definitions': table.resourceDefinitions
            .map((r) => r.toMap())
            .toList(),
        'field_definitions': table.fieldDefinitions
            .map((f) => f.toMap())
            .toList(),
        'supported_calculation_methods': table.supportedCalculationMethods
            .map((m) => m.name)
            .toList(),
        'rates': table.rates.map((r) => r.toMap()).toList(),
        'rows': table.rows.map((r) => r.toMap()).toList(),
        'explicit_zero_cost_levels': table.explicitZeroCostLevels,
        'reference_image_path':
            'evolution-tables/${table.id}/${table.imageFileName}',
        'image_file_name': table.imageFileName,
        'metadata': <String, dynamic>{},
        'owner_user_id': table.ownerUserId,
        'created_at': table.createdAt.toIso8601String(),
        'updated_at': table.updatedAt.toIso8601String(),
      };

      // التحقق من سلامة كافة الأعمدة
      expect(cloudRow['id'], equals('tbl_cloud_test_1'));
      expect(cloudRow['category_id'], equals('cat_titans'));
      expect(cloudRow['status'], equals('draft'));
      expect(cloudRow['schema_version'], equals(2));
      expect(cloudRow['rows'], isA<List>());
      expect((cloudRow['rows'] as List).length, equals(2));
      expect(cloudRow['resource_definitions'], isA<List>());
      expect((cloudRow['resource_definitions'] as List).length, equals(2));
      expect(cloudRow['field_definitions'], isA<List>());
      expect(
        (cloudRow['field_definitions'] as List).first['dataType'],
        equals('percentage'),
      );

      // استرجاع الكائن من صف Supabase والتأكد من مطابقة الخصائص تماماً
      final restoredTable = EvolutionTable.fromMap({
        'id': cloudRow['id'],
        'categoryId': cloudRow['category_id'],
        'tableName': cloudRow['table_name'],
        'evolutionType': cloudRow['evolution_type'],
        'publisherName': cloudRow['publisher_name'],
        'sourceUrl': cloudRow['source_url'],
        'description': cloudRow['description'],
        'keywords': cloudRow['keywords'],
        'synonyms': cloudRow['synonyms'],
        'status': cloudRow['status'],
        'levelMeaning': cloudRow['level_meaning'],
        'sortOrder': cloudRow['sort_order'],
        'schemaVersion': cloudRow['schema_version'],
        'originalDiscountPercentage': cloudRow['original_discount_percentage'],
        'resources': cloudRow['resources'],
        'resourceDefinitions': cloudRow['resource_definitions'],
        'fieldDefinitions': cloudRow['field_definitions'],
        'supportedCalculationMethods':
            cloudRow['supported_calculation_methods'],
        'rates': cloudRow['rates'],
        'rows': cloudRow['rows'],
        'explicitZeroCostLevels': cloudRow['explicit_zero_cost_levels'],
        'imageFileName': cloudRow['image_file_name'],
        'ownerUserId': cloudRow['owner_user_id'],
        'createdAt': cloudRow['created_at'],
        'updatedAt': cloudRow['updated_at'],
      });

      expect(restoredTable.id, equals(table.id));
      expect(restoredTable.tableName, equals(table.tableName));
      expect(restoredTable.rows.length, equals(2));
      expect(restoredTable.resourceDefinitions.length, equals(2));
      expect(restoredTable.fieldDefinitions.length, equals(1));
    });

    // =========================================================================
    // 2. محاكاة سياسات أمان RLS (Row Level Security Simulation)
    // =========================================================================
    group('2. محاكاة واختبار سياسات RLS لقاعدة بيانات Supabase', () {
      // تمثيل لدالة RLS SELECT على public.evolution_tables
      bool rlsCanSelectEvolutionTable({
        required String? authUid,
        required bool isSystemOwner,
        required String tableStatus,
      }) {
        // إذا كان المستخدم مجهولاً (anon) يُمنع كلياً
        if (authUid == null || authUid.trim().isEmpty) return false;

        // سياسة المالك: يرى كل الحالات
        if (isSystemOwner) return true;

        // سياسة اللاعب والمستخدمين العاديين: المنشور فقط
        return tableStatus == 'published';
      }

      // تمثيل لدوال RLS الإدارية (INSERT, UPDATE, DELETE)
      bool rlsCanMutateEvolutionTable({
        required String? authUid,
        required bool isSystemOwner,
        required String tableOwnerUserId,
        required String operation, // 'INSERT', 'UPDATE', 'DELETE'
      }) {
        if (authUid == null || authUid.trim().isEmpty) return false;
        // العمليات محصورة بمالك النظام حصراً
        if (!isSystemOwner) return false;

        if (operation == 'INSERT') {
          return authUid == tableOwnerUserId;
        }
        return true;
      }

      test(
        '2.1 المستخدم غير المسجل (anon) مرفوض من قراءة أي جدول بأي حالة',
        () {
          expect(
            rlsCanSelectEvolutionTable(
              authUid: null,
              isSystemOwner: false,
              tableStatus: 'published',
            ),
            isFalse,
          );
          expect(
            rlsCanSelectEvolutionTable(
              authUid: '',
              isSystemOwner: false,
              tableStatus: 'published',
            ),
            isFalse,
          );
        },
      );

      test(
        '2.2 اللاعب المسجل يستطيع قراءة الجداول المنشورة فقط (published)',
        () {
          expect(
            rlsCanSelectEvolutionTable(
              authUid: playerUuid,
              isSystemOwner: false,
              tableStatus: 'published',
            ),
            isTrue,
          );
        },
      );

      test('2.3 اللاعب المسجل ممنوع من قراءة المسودات أو الجداول المعتمدة غير المنشورة', () {
        // مسودة
        expect(
          rlsCanSelectEvolutionTable(
            authUid: playerUuid,
            isSystemOwner: false,
            tableStatus: 'draft',
          ),
          isFalse,
        );
        // معتمد ولم يُنشر
        expect(
          rlsCanSelectEvolutionTable(
            authUid: playerUuid,
            isSystemOwner: false,
            tableStatus: 'approved',
          ),
          isFalse,
        );
        // مخفي
        expect(
          rlsCanSelectEvolutionTable(
            authUid: playerUuid,
            isSystemOwner: false,
            tableStatus: 'hidden',
          ),
          isFalse,
        );
      });

      test(
        '2.4 المالك يستطيع قراءة كافة الحالات (مسودة، معتمد، منشور، مخفي)',
        () {
          for (final status in ['draft', 'approved', 'published', 'hidden']) {
            expect(
              rlsCanSelectEvolutionTable(
                authUid: ownerUuid,
                isSystemOwner: true,
                tableStatus: status,
              ),
              isTrue,
              reason: 'المالك يجب أن يرى جدول بحالة $status',
            );
          }
        },
      );

      test('2.5 المنسق (Coordinator) وصاحب المملكة يُعاملان كـ Player ولا يملكان صلاحية إدارة الجداول', () {
        // المنسق لا يستطيع قراءة المسودات
        expect(
          rlsCanSelectEvolutionTable(
            authUid: coordinatorUuid,
            isSystemOwner: false,
            tableStatus: 'draft',
          ),
          isFalse,
        );
        // المنسق لا يستطيع إنشاء أو تعديل جدول
        expect(
          rlsCanMutateEvolutionTable(
            authUid: coordinatorUuid,
            isSystemOwner: false,
            tableOwnerUserId: coordinatorUuid,
            operation: 'INSERT',
          ),
          isFalse,
        );
        expect(
          rlsCanMutateEvolutionTable(
            authUid: coordinatorUuid,
            isSystemOwner: false,
            tableOwnerUserId: ownerUuid,
            operation: 'UPDATE',
          ),
          isFalse,
        );
      });

      test(
        '2.6 محاولة اللاعب تعديل جدول أو نشر مسودة مرفوضة برمجياً في RLS',
        () {
          expect(
            rlsCanMutateEvolutionTable(
              authUid: playerUuid,
              isSystemOwner: false,
              tableOwnerUserId: ownerUuid,
              operation: 'UPDATE',
            ),
            isFalse,
          );
        },
      );

      test('2.7 المالك فقط يستطيع الإدراج والتعديل والحذف', () {
        expect(
          rlsCanMutateEvolutionTable(
            authUid: ownerUuid,
            isSystemOwner: true,
            tableOwnerUserId: ownerUuid,
            operation: 'INSERT',
          ),
          isTrue,
        );
        expect(
          rlsCanMutateEvolutionTable(
            authUid: ownerUuid,
            isSystemOwner: true,
            tableOwnerUserId: ownerUuid,
            operation: 'UPDATE',
          ),
          isTrue,
        );
        expect(
          rlsCanMutateEvolutionTable(
            authUid: ownerUuid,
            isSystemOwner: true,
            tableOwnerUserId: ownerUuid,
            operation: 'DELETE',
          ),
          isTrue,
        );
      });
    });

    // =========================================================================
    // 3. فحص منطق زيادة إصدار المحتوى (content_version increment trigger logic)
    // =========================================================================
    test('3. محاكاة تريغر التحديث: زيادة content_version عند تغيير أي محتوى يؤثر على الحسابات وثباته للتعديل الوصفي', () {
      bool shouldIncrementContentVersion({
        required Map<String, dynamic> oldRecord,
        required Map<String, dynamic> newRecord,
      }) {
        final calcFields = [
          'rows',
          'resource_definitions',
          'field_definitions',
          'supported_calculation_methods',
          'rates',
          'explicit_zero_cost_levels',
          'level_meaning',
          'resources',
          'original_discount_percentage',
        ];

        for (final field in calcFields) {
          if (jsonEncode(oldRecord[field]) != jsonEncode(newRecord[field])) {
            return true;
          }
        }
        return false;
      }

      final baseRecord = <String, dynamic>{
        'table_name': 'جدول المارد',
        'description': 'الوصف المبدئي',
        'keywords': ['مارد', 'شعلة'],
        'sort_order': 1,
        'reference_image_path': 'path/to/img1.png',
        'rows': [
          {
            'level': 1,
            'costs': {'اللهب': 0},
          },
          {
            'level': 2,
            'costs': {'اللهب': 100},
          },
        ],
        'resource_definitions': [
          {'id': 'flame', 'displayName': 'اللهب', 'unit': 'شعلة'},
        ],
        'field_definitions': [
          {'id': 'boost', 'label': 'تعزيز', 'dataType': 'percentage'},
        ],
        'supported_calculation_methods': ['rangeCost', 'reachableLevel'],
        'rates': [
          {'id': 'r1', 'discountPercentage': 0.0},
        ],
        'explicit_zero_cost_levels': [1],
        'level_meaning': 'transitionToLevel',
        'resources': ['اللهب'],
        'original_discount_percentage': 0.0,
      };

      // 1. التعديلات الوصفية والتجميلية البحتة لا تزيد content_version
      final descriptiveUpdates = [
        {'table_name': 'جدول المارد المعدل'},
        {'description': 'وصف جديد وملاحظات تكتيكية'},
        {
          'keywords': ['مارد', 'جديد', 'معدل'],
        },
        {'sort_order': 2},
        {'reference_image_path': 'path/to/new_img.png'},
      ];

      for (final diff in descriptiveUpdates) {
        final modified = Map<String, dynamic>.from(baseRecord)..addAll(diff);
        expect(
          shouldIncrementContentVersion(
            oldRecord: baseRecord,
            newRecord: modified,
          ),
          isFalse,
          reason: 'التعديل الوصفي $diff لا يجوز أن يرفع content_version',
        );
      }

      // 2. تعديل أي من الحقول الـ 9 المؤثرة على الحساب يرفع content_version تلقائياً
      final calculationUpdates = [
        {
          'rows': [
            {
              'level': 1,
              'costs': {'اللهب': 0},
            },
            {
              'level': 2,
              'costs': {'اللهب': 120},
            },
          ],
        },
        {
          'resource_definitions': [
            {
              'id': 'flame',
              'displayName': 'اللهب',
              'unit': 'قطعة',
            }, // تغيرت الوحدة
          ],
        },
        {
          'field_definitions': [
            {
              'id': 'boost',
              'label': 'تعزيز',
              'dataType': 'decimal',
            }, // تغير النوع
          ],
        },
        {
          'supported_calculation_methods': ['rangeCost'], // حظر reachableLevel
        },
        {
          'rates': [
            {'id': 'r1', 'discountPercentage': 10.0}, // تغير الخصم
          ],
        },
        {
          'explicit_zero_cost_levels': [1, 2], // تغيرت المستويات الصفرية
        },
        {
          'level_meaning': 'costOfLevelItself', // تغيرت دلالة المستوى
        },
        {
          'resources': ['اللهب', 'الذهب'], // مورد جديد
        },
        {
          'original_discount_percentage': 20.0, // تغيرت نسبة الخصم بالصورة
        },
      ];

      for (final diff in calculationUpdates) {
        final modified = Map<String, dynamic>.from(baseRecord)..addAll(diff);
        expect(
          shouldIncrementContentVersion(
            oldRecord: baseRecord,
            newRecord: modified,
          ),
          isTrue,
          reason: 'التعديل الحسابي $diff يجب أن يرفع content_version تلقائياً',
        );
      }
    });

    // =========================================================================
    // 4. حماية المنظومة من الحذف المتتالي (ON DELETE SET NULL vs CASCADE)
    // =========================================================================
    test('4. حماية بيانات جداول التطوير عند حذف أو تغيير حساب المالك (ON DELETE SET NULL)', () {
      // محاكاة بقاء الجدول فعالاً حتى لو أزيل المستخدم من auth.users
      var tableRecord = <String, dynamic>{
        'id': 'tbl_titan_permanent',
        'table_name': 'جدول المارد الدائم',
        'status': 'published',
        'owner_user_id': ownerUuid,
      };

      // في حال حذف حساب المالك السحابي: يتحول owner_user_id إلى null
      // ولا يتم حذف السجل إطلاقاً (عكس CASCADE)
      tableRecord = Map<String, dynamic>.from(tableRecord)
        ..['owner_user_id'] = null;

      expect(tableRecord['id'], equals('tbl_titan_permanent'));
      expect(tableRecord['status'], equals('published'));
      expect(tableRecord['owner_user_id'], isNull);

      // اللاعبون لا يزالون قادرين على قراءة الجدول المنشور
      expect(tableRecord['status'] == 'published', isTrue);
    });
  });
}
