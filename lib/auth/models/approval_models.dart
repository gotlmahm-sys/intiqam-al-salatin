import 'package:flutter/foundation.dart';

/// حالات طلب اعتماد صاحب المملكة
enum ApprovalStatus {
  draft('draft', 'مسودة'),
  pendingApproval('pending_approval', 'بانتظار موافقة المالك'),
  approved('approved', 'معتمد'),
  rejected('rejected', 'مرفوض'),
  expired('expired', 'منتهي'),
  suspended('suspended', 'موقوف');

  final String key;
  final String label;
  const ApprovalStatus(this.key, this.label);

  static ApprovalStatus fromKey(String? key) {
    return ApprovalStatus.values.firstWhere(
      (s) => s.key == key,
      orElse: () => ApprovalStatus.pendingApproval,
    );
  }
}

/// نموذج طلب اعتماد صاحب مملكة
@immutable
class KingdomOwnerApprovalRequest {
  final String id;
  final String userId;
  final String userEmail;
  final String? userDisplayName;
  final String kingdomId;
  final ApprovalStatus status;
  final DateTime requestedAt;
  final DateTime? reviewedAt;
  final String? reviewedBy;
  final String? rejectionReason;
  final String? notes;

  const KingdomOwnerApprovalRequest({
    required this.id,
    required this.userId,
    required this.userEmail,
    this.userDisplayName,
    required this.kingdomId,
    required this.status,
    required this.requestedAt,
    this.reviewedAt,
    this.reviewedBy,
    this.rejectionReason,
    this.notes,
  });

  bool get isPending => status == ApprovalStatus.pendingApproval;
  bool get isApproved => status == ApprovalStatus.approved;
  bool get isRejected => status == ApprovalStatus.rejected;

  KingdomOwnerApprovalRequest copyWith({
    String? id,
    String? userId,
    String? userEmail,
    String? userDisplayName,
    String? kingdomId,
    ApprovalStatus? status,
    DateTime? requestedAt,
    DateTime? reviewedAt,
    String? reviewedBy,
    String? rejectionReason,
    String? notes,
  }) {
    return KingdomOwnerApprovalRequest(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      userEmail: userEmail ?? this.userEmail,
      userDisplayName: userDisplayName ?? this.userDisplayName,
      kingdomId: kingdomId ?? this.kingdomId,
      status: status ?? this.status,
      requestedAt: requestedAt ?? this.requestedAt,
      reviewedAt: reviewedAt ?? this.reviewedAt,
      reviewedBy: reviewedBy ?? this.reviewedBy,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'user_email': userEmail,
      'user_display_name': userDisplayName,
      'kingdom_id': kingdomId,
      'status': status.key,
      'requested_at': requestedAt.toIso8601String(),
      'reviewed_at': reviewedAt?.toIso8601String(),
      'reviewed_by': reviewedBy,
      'rejection_reason': rejectionReason,
      'notes': notes,
    };
  }

  factory KingdomOwnerApprovalRequest.fromMap(Map<String, dynamic> map) {
    return KingdomOwnerApprovalRequest(
      id: map['id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? '',
      userEmail: map['user_email']?.toString() ?? '',
      userDisplayName: map['user_display_name']?.toString(),
      kingdomId: map['kingdom_id']?.toString() ?? '',
      status: ApprovalStatus.fromKey(map['status']?.toString()),
      requestedAt: DateTime.tryParse(map['requested_at']?.toString() ?? '') ?? DateTime.now(),
      reviewedAt: map['reviewed_at'] != null ? DateTime.tryParse(map['reviewed_at'].toString()) : null,
      reviewedBy: map['reviewed_by']?.toString(),
      rejectionReason: map['rejection_reason']?.toString(),
      notes: map['notes']?.toString(),
    );
  }
}
