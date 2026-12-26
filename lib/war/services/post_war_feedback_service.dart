import 'package:flutter/foundation.dart';

import '../../core/config/supabase_config.dart';
import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/services/supabase_service.dart';
import '../../rbac/models/rbac_models.dart';

enum PostWarFeedbackCategory { note, objection }

enum PostWarFeedbackStatus { pending, reviewed, resolved }

class PostWarFeedbackEntry {
  final String id;
  final String warId;
  final int kingdomNumber;
  final PostWarFeedbackCategory category;
  final String content;
  final bool isAnonymous;
  final String? authorUserId;
  final String? authorDisplayName;
  final DateTime submittedAtUtc;
  final PostWarFeedbackStatus reviewStatus;
  final String? reviewerUserId;
  final String? reviewerNote;
  final DateTime? reviewedAtUtc;

  const PostWarFeedbackEntry({
    required this.id,
    required this.warId,
    required this.kingdomNumber,
    required this.category,
    required this.content,
    required this.isAnonymous,
    this.authorUserId,
    this.authorDisplayName,
    required this.submittedAtUtc,
    this.reviewStatus = PostWarFeedbackStatus.pending,
    this.reviewerUserId,
    this.reviewerNote,
    this.reviewedAtUtc,
  });

  /// إرجاع نسخة آمنة حسب هوية وصلاحية المشاهد:
  /// عند تفعيل الإرسال المجهول، تُحجب هوية الكاتب عن كل مستخدم غير مخوّل (ولا تُكشف إلا للكاتب نفسه).
  PostWarFeedbackEntry redactedForViewer({
    required String viewerUserId,
    required AppRole viewerRole,
  }) {
    if (!isAnonymous || viewerUserId == authorUserId) {
      return this;
    }
    return PostWarFeedbackEntry(
      id: id,
      warId: warId,
      kingdomNumber: kingdomNumber,
      category: category,
      content: content,
      isAnonymous: true,
      authorUserId: null,
      authorDisplayName: 'مجهول الهوية',
      submittedAtUtc: submittedAtUtc,
      reviewStatus: reviewStatus,
      reviewerUserId: reviewerUserId,
      reviewerNote: reviewerNote,
      reviewedAtUtc: reviewedAtUtc,
    );
  }

  PostWarFeedbackEntry copyWith({
    PostWarFeedbackStatus? reviewStatus,
    String? reviewerUserId,
    String? reviewerNote,
    DateTime? reviewedAtUtc,
  }) {
    return PostWarFeedbackEntry(
      id: id,
      warId: warId,
      kingdomNumber: kingdomNumber,
      category: category,
      content: content,
      isAnonymous: isAnonymous,
      authorUserId: authorUserId,
      authorDisplayName: authorDisplayName,
      submittedAtUtc: submittedAtUtc,
      reviewStatus: reviewStatus ?? this.reviewStatus,
      reviewerUserId: reviewerUserId ?? this.reviewerUserId,
      reviewerNote: reviewerNote ?? this.reviewerNote,
      reviewedAtUtc: reviewedAtUtc ?? this.reviewedAtUtc,
    );
  }
}

/// خدمة ملاحظات واعتراضات ما بعد الحرب:
/// - تدعم الإرسال بالاسم أو بصورة مجهولة.
/// - تحفظ تاريخ ووقت الإرسال بتوقيت UTC.
/// - تحجب هوية المرسل المجهول عن غير المصرح لهم.
/// - تفرض صلاحيات المراجعة حسب الدور (Coordinator / KingdomOwner / AssistantCoordinator المفوض).
class PostWarFeedbackService extends ChangeNotifier {
  static final PostWarFeedbackService instance = PostWarFeedbackService._();
  PostWarFeedbackService._();

  final List<PostWarFeedbackEntry> _entries = [];

  void clearForTesting() {
    _entries.clear();
  }

  Future<PostWarFeedbackEntry> submitFeedback({
    required String warId,
    required int kingdomNumber,
    required PostWarFeedbackCategory category,
    required String content,
    required bool isAnonymous,
    required String authorUserId,
    required String authorDisplayName,
    required AppRole authorRole,
    DateTime? nowUtc,
  }) async {
    if (authorRole == AppRole.owner) {
      throw UnauthorizedOperationException(
        operation: 'submit_post_war_feedback',
        message: 'حساب المالك معزول عن ملاحظات الحرب الداخلية.',
      );
    }
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('يرجى كتابة نص الملاحظة أو الاعتراض.');
    }

    final now = (nowUtc ?? DateTime.now()).toUtc();
    final entry = PostWarFeedbackEntry(
      id: 'pwf_${now.microsecondsSinceEpoch}',
      warId: warId,
      kingdomNumber: kingdomNumber,
      category: category,
      content: trimmed,
      isAnonymous: isAnonymous,
      authorUserId: authorUserId,
      authorDisplayName: isAnonymous ? 'مجهول الهوية' : authorDisplayName,
      submittedAtUtc: now,
    );
    _entries.insert(0, entry);

    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      try {
        await SupabaseService.client!.from('war_post_feedback').insert({
          'id': entry.id,
          'war_id': warId,
          'kingdom_number': kingdomNumber,
          'category': category.name,
          'content': trimmed,
          'is_anonymous': isAnonymous,
          'author_user_id': authorUserId,
          'submitted_at_utc': now.toIso8601String(),
          'review_status': 'pending',
        });
      } catch (_) {
        // الحفظ المحلي يظل متاحاً إذا لم تُطبق الهجرة السحابية بعد
      }
    }

    notifyListeners();
    return entry.redactedForViewer(
      viewerUserId: authorUserId,
      viewerRole: authorRole,
    );
  }

  List<PostWarFeedbackEntry> getFeedbackForWar({
    required String warId,
    required String viewerUserId,
    required AppRole viewerRole,
    Set<AssistantPermission> assistantPermissions = const {},
  }) {
    if (viewerRole == AppRole.owner) {
      throw UnauthorizedOperationException(
        operation: 'view_post_war_feedback',
        message: 'حساب المالك معزول عن ملاحظات واعتراضات الحروب.',
      );
    }

    final canReviewAll =
        viewerRole == AppRole.coordinator ||
        viewerRole == AppRole.kingdomOwner ||
        (viewerRole == AppRole.assistantCoordinator &&
            assistantPermissions.contains(AssistantPermission.reviewAndApprove));

    return _entries
        .where((e) {
          if (e.warId != warId) return false;
          if (canReviewAll) return true;
          // اللاعب العادي يرى ملاحظاته فقط أو الملاحظات غير المجهولة بعد المراجعة
          return e.authorUserId == viewerUserId;
        })
        .map(
          (e) => e.redactedForViewer(
            viewerUserId: viewerUserId,
            viewerRole: viewerRole,
          ),
        )
        .toList();
  }

  Future<PostWarFeedbackEntry> reviewFeedback({
    required String feedbackId,
    required PostWarFeedbackStatus nextStatus,
    required String reviewerUserId,
    required AppRole reviewerRole,
    Set<AssistantPermission> assistantPermissions = const {},
    String? reviewerNote,
    DateTime? nowUtc,
  }) async {
    final canReview =
        reviewerRole == AppRole.coordinator ||
        reviewerRole == AppRole.kingdomOwner ||
        (reviewerRole == AppRole.assistantCoordinator &&
            assistantPermissions.contains(AssistantPermission.reviewAndApprove));
    if (!canReview) {
      throw UnauthorizedOperationException(
        operation: 'review_post_war_feedback',
        message: 'غير مصرح لك بمراجعة ملاحظات واعتراضات ما بعد الحرب.',
      );
    }

    final idx = _entries.indexWhere((e) => e.id == feedbackId);
    if (idx < 0) {
      throw ArgumentError('الملاحظة غير موجودة.');
    }

    final now = (nowUtc ?? DateTime.now()).toUtc();
    final updated = _entries[idx].copyWith(
      reviewStatus: nextStatus,
      reviewerUserId: reviewerUserId,
      reviewerNote: reviewerNote?.trim(),
      reviewedAtUtc: now,
    );
    _entries[idx] = updated;
    notifyListeners();
    return updated.redactedForViewer(
      viewerUserId: reviewerUserId,
      viewerRole: reviewerRole,
    );
  }
}
