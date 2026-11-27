import 'package:flutter/foundation.dart';

import '../../rbac/models/rbac_models.dart';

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

/// نموذج طلب اعتماد صاحب مملكة مع دعم وسائل التواصل الخارجية والمرفقات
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
  final String? notes; // حد أقصى 200 حرف
  final String? lineId; // معرف أو رابط LINE
  final String? whatsappNumber; // رقم أو معرف WhatsApp
  final String? qrCodeUrl; // رابط صورة QR
  final List<String> attachedImages; // صور مرفقة بحد أقصى 5 صور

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
    this.lineId,
    this.whatsappNumber,
    this.qrCodeUrl,
    this.attachedImages = const <String>[],
  });

  bool get isPending => status == ApprovalStatus.pendingApproval;
  bool get isApproved => status == ApprovalStatus.approved;
  bool get isRejected => status == ApprovalStatus.rejected;

  /// التحقق من قيود النموذج (حد أقصى 200 حرف للملاحظات، وحد أقصى 5 صور)
  static bool validateNotes(String? notes) {
    if (notes == null) return true;
    return notes.length <= 200;
  }

  static bool validateImages(List<String>? images) {
    if (images == null) return true;
    return images.length <= 5;
  }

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
    String? lineId,
    String? whatsappNumber,
    String? qrCodeUrl,
    List<String>? attachedImages,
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
      lineId: lineId ?? this.lineId,
      whatsappNumber: whatsappNumber ?? this.whatsappNumber,
      qrCodeUrl: qrCodeUrl ?? this.qrCodeUrl,
      attachedImages: attachedImages ?? this.attachedImages,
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
      'notes': notes != null && notes!.length > 200
          ? notes!.substring(0, 200)
          : notes,
      'line_id': lineId,
      'whatsapp_number': whatsappNumber,
      'qr_code_url': qrCodeUrl,
      'attached_images': attachedImages.take(5).toList(),
    };
  }

  factory KingdomOwnerApprovalRequest.fromMap(Map<String, dynamic> map) {
    final imgs =
        (map['attached_images'] as List?)
            ?.map((e) => e.toString())
            .take(5)
            .toList() ??
        <String>[];
    return KingdomOwnerApprovalRequest(
      id: map['id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? '',
      userEmail: map['user_email']?.toString() ?? '',
      userDisplayName: map['user_display_name']?.toString(),
      kingdomId: map['kingdom_id']?.toString() ?? '',
      status: ApprovalStatus.fromKey(map['status']?.toString()),
      requestedAt:
          DateTime.tryParse(map['requested_at']?.toString() ?? '') ??
          DateTime.now(),
      reviewedAt: map['reviewed_at'] != null
          ? DateTime.tryParse(map['reviewed_at'].toString())
          : null,
      reviewedBy: map['reviewed_by']?.toString(),
      rejectionReason: map['rejection_reason']?.toString(),
      notes: map['notes']?.toString(),
      lineId: map['line_id']?.toString(),
      whatsappNumber: map['whatsapp_number']?.toString(),
      qrCodeUrl: map['qr_code_url']?.toString(),
      attachedImages: imgs,
    );
  }
}

/// نموذج طلب انضمام لاعب إلى مملكة (REQ Section 4.3)
@immutable
class KingdomJoinRequest {
  final String id;
  final String userId;
  final String userEmail;
  final String? userDisplayName;
  final int kingdomNumber;
  final String? targetCoordinatorId;
  final ApprovalStatus status;
  final AppRole? assignedRole;
  final DateTime requestedAt;
  final DateTime? reviewedAt;
  final String? reviewedBy;
  final String? rejectionReason;
  final String? notes;

  const KingdomJoinRequest({
    required this.id,
    required this.userId,
    required this.userEmail,
    this.userDisplayName,
    required this.kingdomNumber,
    this.targetCoordinatorId,
    required this.status,
    this.assignedRole,
    required this.requestedAt,
    this.reviewedAt,
    this.reviewedBy,
    this.rejectionReason,
    this.notes,
  });

  bool get isPending => status == ApprovalStatus.pendingApproval;
  bool get isApproved => status == ApprovalStatus.approved;
  bool get isRejected => status == ApprovalStatus.rejected;

  KingdomJoinRequest copyWith({
    String? id,
    String? userId,
    String? userEmail,
    String? userDisplayName,
    int? kingdomNumber,
    String? targetCoordinatorId,
    ApprovalStatus? status,
    AppRole? assignedRole,
    DateTime? requestedAt,
    DateTime? reviewedAt,
    String? reviewedBy,
    String? rejectionReason,
    String? notes,
  }) {
    return KingdomJoinRequest(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      userEmail: userEmail ?? this.userEmail,
      userDisplayName: userDisplayName ?? this.userDisplayName,
      kingdomNumber: kingdomNumber ?? this.kingdomNumber,
      targetCoordinatorId: targetCoordinatorId ?? this.targetCoordinatorId,
      status: status ?? this.status,
      assignedRole: assignedRole ?? this.assignedRole,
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
      'kingdom_number': kingdomNumber,
      'target_coordinator_id': targetCoordinatorId,
      'status': status.key,
      'assigned_role': assignedRole?.name,
      'requested_at': requestedAt.toIso8601String(),
      'reviewed_at': reviewedAt?.toIso8601String(),
      'reviewed_by': reviewedBy,
      'rejection_reason': rejectionReason,
      'notes': notes,
    };
  }

  factory KingdomJoinRequest.fromMap(Map<String, dynamic> map) {
    return KingdomJoinRequest(
      id: map['id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? '',
      userEmail: map['user_email']?.toString() ?? '',
      userDisplayName: map['user_display_name']?.toString(),
      kingdomNumber: (map['kingdom_number'] as num?)?.toInt() ?? 0,
      targetCoordinatorId: map['target_coordinator_id']?.toString(),
      status: ApprovalStatus.fromKey(map['status']?.toString()),
      assignedRole: map['assigned_role'] != null
          ? AppRole.values.firstWhere(
              (r) => r.name == map['assigned_role'],
              orElse: () => AppRole.player,
            )
          : null,
      requestedAt:
          DateTime.tryParse(map['requested_at']?.toString() ?? '') ??
          DateTime.now(),
      reviewedAt: map['reviewed_at'] != null
          ? DateTime.tryParse(map['reviewed_at'].toString())
          : null,
      reviewedBy: map['reviewed_by']?.toString(),
      rejectionReason: map['rejection_reason']?.toString(),
      notes: map['notes']?.toString(),
    );
  }
}
