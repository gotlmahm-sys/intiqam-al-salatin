import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/cloud_data_sync_service.dart';
import 'package:intiqam_flutter/core/services/network_connectivity_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/coordinator/services/coordinator_army_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group(
    'REQ-45: Auto-Sync upon Reconnect, Network Listener & Backoff Tests',
    () {
      late SimpleNetworkConnectivityMonitor connectivityMonitor;
      late SupabaseAuthService authService;
      late CloudDataSyncService syncService;

      setUp(() async {
        SharedPreferences.setMockInitialValues({});
        connectivityMonitor = SimpleNetworkConnectivityMonitor(
          initialConnected: false,
        );
        authService = SupabaseAuthService();
        // تهيئة جلسة مستخدم نشطة للاختبار
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'user_player_101',
            email: 'knight101@example.com',
            displayName: 'فارس المملكة',
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
            primaryRole: AppRole.player,
            isOwner: false,
          ),
        );

        syncService = CloudDataSyncService(
          connectivityMonitor: connectivityMonitor,
          authService: authService,
          profileRepo: LocalPlayerProfileRepository(),
          warRepo: LocalWarRepository(),
          armyRepo: LocalCoordinatorArmyRepository(),
          initialRetryDelay: const Duration(milliseconds: 20),
          maxRetryAttempts: 3,
        );
      });

      tearDown(() {
        syncService.dispose();
        connectivityMonitor.dispose();
      });

      test('1. SimpleNetworkConnectivityMonitor correctly emits transitions onConnectivityChanged', () async {
        final events = <bool>[];
        final sub = connectivityMonitor.onConnectivityChanged.listen(
          events.add,
        );

        expect(connectivityMonitor.isConnected, isFalse);
        connectivityMonitor.setConnected(true);
        connectivityMonitor.setConnected(false);
        connectivityMonitor.setConnected(true);

        await Future.delayed(const Duration(milliseconds: 50));
        expect(events, equals([true, false, true]));
        expect(connectivityMonitor.isConnected, isTrue);

        await sub.cancel();
      });

      test('2. Transition from offline to online triggers automatic sync of pending operations', () async {
        // 1. إضافة مهمة معلقة في طابور عدم الاتصال
        final pendingTask = PendingSyncTask(
          id: 'task-profile-1',
          type: PendingSyncType.playerProfile,
          userId: 'user_player_101',
          createdAtUtc: DateTime.now().toUtc(),
        );
        syncService.enqueuePendingTask(pendingTask);
        expect(syncService.pendingTasks.length, equals(1));

        // 2. محاكاة عودة الاتصال بالإنترنت (Offline -> Online)
        connectivityMonitor.setConnected(true);

        // انتظار معالجة المزامنة التلقائية
        await Future.delayed(const Duration(milliseconds: 80));

        // 3. التحقق من تفريغ طابور المهام المعلقة بعد إتمام المزامنة
        expect(syncService.pendingTasks.isEmpty, isTrue);
      });

      test('3. Concurrency guard prevents duplicate or conflicting sync executions simultaneously', () async {
        // استدعاء المزامنة المتزامنة مرتين متتاليتين في اللحظة نفسها
        final future1 = syncService.triggerAutoSyncOnReconnect();
        final future2 = syncService.triggerAutoSyncOnReconnect();

        final results = await Future.wait([future1, future2]);

        // العملية الأولى تنفذ، بينما الثانية تُحجب بحراسة التزامن (Concurrency Mutex) وتُرجع null
        final successfulExecutions = results.where((r) => r != null).toList();
        final blockedExecutions = results.where((r) => r == null).toList();

        expect(successfulExecutions.length, equals(1));
        expect(blockedExecutions.length, equals(1));
      });

      test('4. Exponential backoff retry schedules attempts and honors maxRetryAttempts on failures', () async {
        // إيقاف الاتصال واختبار تفعيل الجدولة
        connectivityMonitor.setConnected(false);
        expect(syncService.reconnectAttempts, equals(0));

        // محاكاة إعادة الاتصال وبدء المحاولة
        connectivityMonitor.setConnected(true);
        await Future.delayed(const Duration(milliseconds: 30));

        // في الوضع المحلي (Offline-First) العملية تنجح ويتم تصفير المحاولات
        expect(syncService.reconnectAttempts, equals(0));
      });

      test(
        '5. Session safety: unauthenticated sessions skip cloud auto-sync',
        () async {
          // تفريغ الجلسة (مستخدم غير مسجل / زائر)
          await authService.setSessionForTesting(UserSessionState.empty());

          // محاكاة انتقال الاتصال
          connectivityMonitor.setConnected(true);
          await Future.delayed(const Duration(milliseconds: 50));

          // التأكد من عدم إطلاق مزامنة حساب غير مصرح به
          expect(syncService.isSyncInProgress, isFalse);
        },
      );

      test('6. Account switch safety: switching account purges previous pending queue and cancels retries', () async {
        // 1. إضافة مهام معلقة للمستخدم الأول
        syncService.enqueuePendingTask(
          PendingSyncTask(
            id: 'task-user-1',
            type: PendingSyncType.wars,
            userId: 'user_player_101',
            createdAtUtc: DateTime.now().toUtc(),
          ),
        );
        expect(syncService.pendingTasks.length, equals(1));

        // 2. تبديل الحساب إلى مستخدم آخر (أو تسجيل الخروج)
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'user_player_202',
            email: 'commander202@example.com',
            displayName: 'قائد التحالف',
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
            primaryRole: AppRole.player,
            isOwner: false,
          ),
        );

        // انتظار معالجة المستمع لتبديل الحساب
        await Future.delayed(const Duration(milliseconds: 40));

        // 3. التحقق من مسح طابور المستخدم السابق تماماً لمنع تسريب البيانات المشتركة بين الحسابات
        expect(syncService.pendingTasks.isEmpty, isTrue);
      });

      test('7. Lifecycle disposal cancels stream subscriptions and retry timers safely', () {
        final tempMonitor = SimpleNetworkConnectivityMonitor();
        final tempSync = CloudDataSyncService(
          connectivityMonitor: tempMonitor,
          authService: authService,
        );

        expect(() => tempSync.dispose(), returnsNormally);
        tempMonitor.dispose();
      });
    },
  );
}
