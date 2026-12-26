import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/auth/models/approval_models.dart';
import 'package:intiqam_flutter/auth/services/kingdom_approval_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  group('KingdomOwnerApprovalService & Anti-Flood Tests', () {
    late KingdomApprovalService approvalService;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      approvalService = KingdomApprovalService();
      approvalService.clearForTesting();
    });

    test(
      '1. Submits kingdom owner approval request with pending state',
      () async {
        final req = await approvalService.submitKingdomOwnerRequest(
          userId: 'usr-applicant-1',
          userEmail: 'applicant1@game.com',
          displayName: 'المتقدم الأول',
          kingdomId: '1005',
          notes: 'طلب اعتماد إدارة المملكة 1005',
        );

        expect(req.id.isNotEmpty, isTrue);
        expect(req.kingdomId, '1005');
        expect(req.status, ApprovalStatus.pendingApproval);
        expect(req.isPending, isTrue);

        final pendingList = await approvalService.fetchPendingRequests();
        expect(pendingList.length, 1);
        expect(pendingList.first.id, req.id);
      },
    );

    test('2. Anti-Duplicate: Submitting duplicate pending request for same user and kingdom throws', () async {
      await approvalService.submitKingdomOwnerRequest(
        userId: 'usr-dup',
        userEmail: 'dup@game.com',
        kingdomId: '1008',
      );

      // تقديم نفس الطلب مجدداً بينما الطلب الأول ما زال معلقاً
      expect(
        () => approvalService.submitKingdomOwnerRequest(
          userId: 'usr-dup',
          userEmail: 'dup@game.com',
          kingdomId: '1008',
        ),
        throwsA(isA<DuplicateApprovalRequestException>()),
      );
    });

    test('3. Rate Limiting: More than 3 requests within 1 hour throws ApprovalRateLimitException', () async {
      for (int i = 1; i <= 3; i++) {
        await approvalService.submitKingdomOwnerRequest(
          userId: 'usr-spammer',
          userEmail: 'spammer@game.com',
          kingdomId: '200$i',
        );
      }

      // الطلب الرابع خلال الساعة ذاتها يُرفض فوراً
      expect(
        () => approvalService.submitKingdomOwnerRequest(
          userId: 'usr-spammer',
          userEmail: 'spammer@game.com',
          kingdomId: '2004',
        ),
        throwsA(isA<ApprovalRateLimitException>()),
      );
    });

    test('4. Approving request marks approved and grants kingdom owner membership in ActiveKingdomService', () async {
      final req = await approvalService.submitKingdomOwnerRequest(
        userId: 'usr-approved-leader',
        userEmail: 'leader@game.com',
        kingdomId: '1010',
      );

      final approvedReq = await approvalService.approveRequest(
        requestId: req.id,
        reviewerId: 'system-owner',
      );

      expect(approvedReq.status, ApprovalStatus.approved);
      expect(approvedReq.isApproved, isTrue);
      expect(approvedReq.reviewedBy, 'system-owner');
      expect(approvedReq.reviewedAt, isNotNull);

      // التحقق من منح العضوية في سياق المملكة النشطة
      final memberships = ActiveKingdomService.instance.availableMemberships;
      expect(
        memberships.any(
          (m) =>
              m.kingdomNumber == 1010 &&
              m.roleInKingdom == AppRole.kingdomOwner,
        ),
        isTrue,
      );
    });

    test('5. Rejecting request records rejection reason and denies role assignment', () async {
      final req = await approvalService.submitKingdomOwnerRequest(
        userId: 'usr-rejected',
        userEmail: 'rejected@game.com',
        kingdomId: '1099',
      );

      final rejectedReq = await approvalService.rejectRequest(
        requestId: req.id,
        reviewerId: 'system-owner',
        reason: 'عدم تطابق شروط الأهلية والخبرة الميدانية',
      );

      expect(rejectedReq.status, ApprovalStatus.rejected);
      expect(rejectedReq.isRejected, isTrue);
      expect(rejectedReq.rejectionReason, contains('عدم تطابق شروط'));

      final pendingAfter = await approvalService.fetchPendingRequests();
      expect(pendingAfter.isEmpty, isTrue);
    });
  });

  group('Single-Use Code System & Fast Linking Tests', () {
    late SupabaseAuthService authService;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      SupabaseAuthService.resetForTesting();
      authService = SupabaseAuthService.instance;
    });

    test(
      '6. Creates standard invitation and redeems once successfully',
      () async {
        final invite = await authService.createInvitation(
          targetRole: 'player',
          kingdomId: '1001',
        );

        expect(invite.rawCode, isNotNull);
        expect(invite.rawCode!.length, 8);
        expect(invite.isUsed, isFalse);

        // استهلاك الرمز لأول مرة
        final result1 = await authService.redeemInvitationCode(invite.rawCode!);
        expect(result1.success, isTrue);
        expect(result1.role, 'player');
        expect(result1.kingdomId, '1001');

        // محاولة استهلاك الرمز مرة ثانية تفشل فوراً
        final result2 = await authService.redeemInvitationCode(invite.rawCode!);
        expect(result2.success, isFalse);
        expect(result2.errorMessage, contains('مسبقاً'));
      },
    );

    test(
      '7. Fast 1-minute linking code is instant and respects expiration',
      () async {
        final fastToken = await authService.createFastLinkingCode(
          kingdomId: '1002',
          targetRole: 'coordinator',
        );

        expect(fastToken.isInstantToken, isTrue);
        expect(fastToken.rawCode, isNotNull);
        expect(fastToken.rawCode!.length, 6); // 6-digit fast token
        expect(
          fastToken.expiresAt.difference(fastToken.createdAt).inMinutes,
          1,
        );

        // استهلاك صالح قبل انتهاء الدقيقة
        final res = await authService.redeemInvitationCode(fastToken.rawCode!);
        expect(res.success, isTrue);
        expect(res.role, 'coordinator');
      },
    );
  });
}
