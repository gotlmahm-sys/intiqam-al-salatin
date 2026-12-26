import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/cloud_data_sync_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

class _StubCloudSyncService extends CloudDataSyncService {
  final PlayerProfileSyncOutcome? outcome;
  final bool shouldThrow;

  _StubCloudSyncService({this.outcome, this.shouldThrow = false});

  @override
  Future<PlayerProfileSyncOutcome> syncCurrentPlayerProfileWithStatus({
    String? targetUserId,
    int? targetKingdomNumber,
  }) async {
    if (shouldThrow) {
      throw Exception('Simulated network error');
    }
    return outcome ?? PlayerProfileSyncOutcome.localOnlyOffline;
  }
}

class _FailingLocalProfileRepository extends LocalPlayerProfileRepository {
  @override
  Future<void> saveProfile(
    PlayerProfile profile, {
    String? userId,
    int? kingdomNumber,
  }) async {
    throw Exception('Disk write failed');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SupabaseAuthService().setSessionForTesting(
      const UserSessionState(
        userId: 'sync-test-user',
        email: 'sync@intiqam.app',
        displayName: 'لاعب اختبار المزامنة',
        primaryRole: AppRole.player,
        isOwner: false,
        accountStatus: AccountStatus.active,
        rawRoles: ['player'],
      ),
    );
  });

  Future<void> pumpAndSaveCastle(
    WidgetTester tester, {
    required PlayerProfileRepository repo,
    required CloudDataSyncService syncService,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerProfileScreen(
          onToggleTheme: () {},
          isDarkMode: false,
          repository: repo,
          syncService: syncService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('castle_name_field')),
      'قلعة الصدق',
    );
    await tester.enterText(
      find.byKey(const Key('castle_uid_field')),
      'UID-SYNC-1',
    );
    final saveBtn = find.byKey(const Key('save_castle_btn'));
    await tester.ensureVisible(saveBtn);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();
  }

  group('PlayerProfileScreen truthful local vs cloud sync feedback', () {
    testWidgets('1. Shows cloud-synced message only when backend sync succeeds', (
      tester,
    ) async {
      final repo = LocalPlayerProfileRepository();
      await pumpAndSaveCastle(
        tester,
        repo: repo,
        syncService: _StubCloudSyncService(
          outcome: PlayerProfileSyncOutcome.synced,
        ),
      );

      expect(
        find.text('تم حفظ بيانات القلعة ومزامنتها سحابياً بنجاح.'),
        findsOneWidget,
      );
      final saved = await repo.getProfile();
      expect(saved.castleName, 'قلعة الصدق');
    });

    testWidgets('2. Shows pending offline message when offline', (
      tester,
    ) async {
      final repo = LocalPlayerProfileRepository();
      await pumpAndSaveCastle(
        tester,
        repo: repo,
        syncService: _StubCloudSyncService(
          outcome: PlayerProfileSyncOutcome.localOnlyOffline,
        ),
      );

      expect(
        find.text(
          'تم حفظ بيانات القلعة محلياً، والمزامنة السحابية معلقة لحين توفر الاتصال.',
        ),
        findsOneWidget,
      );
      final saved = await repo.getProfile();
      expect(saved.castleName, 'قلعة الصدق');
    });

    testWidgets('3. Shows local-only message when cloud sync is disabled', (
      tester,
    ) async {
      final repo = LocalPlayerProfileRepository();
      await pumpAndSaveCastle(
        tester,
        repo: repo,
        syncService: _StubCloudSyncService(
          outcome: PlayerProfileSyncOutcome.localOnlyDisabled,
        ),
      );

      expect(
        find.text(
          'تم حفظ بيانات القلعة محلياً فقط (المزامنة السحابية غير مفعلة).',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      '4. Preserves local data and reports failure when cloud sync fails or throws',
      (tester) async {
        final repo = LocalPlayerProfileRepository();
        await pumpAndSaveCastle(
          tester,
          repo: repo,
          syncService: _StubCloudSyncService(shouldThrow: true),
        );

        expect(
          find.text('تم حفظ بيانات القلعة محلياً، لكن تعذرت المزامنة السحابية.'),
          findsOneWidget,
        );
        final saved = await repo.getProfile();
        expect(saved.castleName, 'قلعة الصدق');
        expect(saved.playerUid, 'UID-SYNC-1');
      },
    );

    testWidgets('5. Reports local save error when local repository throws', (
      tester,
    ) async {
      final repo = _FailingLocalProfileRepository();
      await pumpAndSaveCastle(
        tester,
        repo: repo,
        syncService: _StubCloudSyncService(
          outcome: PlayerProfileSyncOutcome.synced,
        ),
      );

      expect(find.text('تعذر حفظ بيانات القلعة محلياً.'), findsOneWidget);
    });
  });
}
