import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/vip/models/vip_tier_model.dart';
import 'package:intiqam_flutter/vip/services/vip_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('REQ-55: VIP Tiers and Usage Limits Unit Tests', () {
    late VipService vipService;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      vipService = VipService(scopedUserId: 'user_regular_1');
    });

    test(
      '1. Defaults strictly to VipTier.standard for new/unassigned users',
      () async {
        final tier = await vipService.getVipTier();
        expect(tier, equals(VipTier.standard));
        expect(tier.labelArabic, equals('الأساسية'));
        expect(tier.maxSavedPresets, equals(3));
        expect(tier.maxWarTemplates, equals(2));
        expect(tier.canExportMonthlyReports, isFalse);
        expect(tier.canAccessTacticalAuctions, isFalse);
        expect(tier.canAccessAiAdvisor, isFalse);
      },
    );

    test('2. Enforces saved presets limit and throws VipLimitExceededException on standard tier', () async {
      // 0, 1, 2 presets should pass
      await expectLater(vipService.enforcePresetsLimit(0), completes);
      await expectLater(vipService.enforcePresetsLimit(2), completes);

      // Attempting to add when already at 3 presets should throw
      expect(
        () => vipService.enforcePresetsLimit(3),
        throwsA(
          isA<VipLimitExceededException>().having(
            (e) => e.messageArabic,
            'message',
            contains('لقد وصلت إلى الحد الأقصى للتشكيلات المحفوظة (3)'),
          ),
        ),
      );
    });

    test(
      '3. Enforces war templates limit and throws VipLimitExceededException',
      () async {
        await expectLater(vipService.enforceWarTemplatesLimit(1), completes);

        expect(
          () => vipService.enforceWarTemplatesLimit(2),
          throwsA(
            isA<VipLimitExceededException>().having(
              (e) => e.maxAllowed,
              'maxAllowed',
              equals(2),
            ),
          ),
        );
      },
    );

    test(
      '4. Higher tier (Gold) increases limits and grants advanced capabilities',
      () async {
        await vipService.setVipTierForTesting(VipTier.gold);

        final tier = await vipService.getVipTier();
        expect(tier, equals(VipTier.gold));
        expect(tier.maxSavedPresets, equals(50));
        expect(tier.maxWarTemplates, equals(50));
        expect(tier.canExportMonthlyReports, isTrue);
        expect(tier.canAccessTacticalAuctions, isTrue);
        expect(tier.canAccessAiAdvisor, isTrue);

        // Can save up to 49 presets without error
        await expectLater(vipService.enforcePresetsLimit(10), completes);
        await expectLater(vipService.enforcePresetsLimit(49), completes);
      },
    );

    test('5. User and Kingdom Scoping: VIP status of User A does not leak to User B', () async {
      await vipService.setVipTierForTesting(
        VipTier.royal,
        userId: 'user_vip_king',
      );

      final userVipTier = await vipService.getVipTier(userId: 'user_vip_king');
      final otherUserTier = await vipService.getVipTier(
        userId: 'user_free_player',
      );

      expect(userVipTier, equals(VipTier.royal));
      expect(otherUserTier, equals(VipTier.standard));
    });
  });
}
