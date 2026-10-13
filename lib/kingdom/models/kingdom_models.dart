import 'dart:convert';

import '../../rbac/models/rbac_models.dart';

/// حالة عضوية المستخدم في المملكة وفق قيود قاعدة البيانات السحابية
enum MembershipStatus {
  active, // عضوية نشطة
  inactive, // عضوية غير نشطة
  banned, // عضوية محظورة
}

extension MembershipStatusExtension on MembershipStatus {
  String get apiKey {
    switch (this) {
      case MembershipStatus.active:
        return 'active';
      case MembershipStatus.inactive:
        return 'inactive';
      case MembershipStatus.banned:
        return 'banned';
    }
  }

  static MembershipStatus fromString(String? val) {
    switch (val?.trim().toLowerCase()) {
      case 'active':
        return MembershipStatus.active;
      case 'inactive':
        return MembershipStatus.inactive;
      case 'banned':
        return MembershipStatus.banned;
      default:
        return MembershipStatus.active;
    }
  }
}

/// ملخص بيانات المملكة الأساسية
class KingdomSummary {
  final String id;
  final int kingdomNumber;
  final String name;
  final String? ownerId;

  const KingdomSummary({
    required this.id,
    required this.kingdomNumber,
    required this.name,
    this.ownerId,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'kingdom_number': kingdomNumber,
        'name': name,
        'owner_id': ownerId,
      };

  factory KingdomSummary.fromMap(Map<String, dynamic> map) {
    return KingdomSummary(
      id: map['id']?.toString() ?? '',
      kingdomNumber: (map['kingdom_number'] as num?)?.toInt() ?? 0,
      name: map['name']?.toString() ?? '',
      ownerId: map['owner_id']?.toString(),
    );
  }
}

/// نموذج عضوية المستخدم الصريحة في المملكة (User Kingdom Membership)
/// يتيح للحساب الواحد الانتماء لأكثر من مملكة مع أدوار وصلاحيات منفصلة ومعزولة تماماً في كل مملكة (Q-26 / REQ-50)
class KingdomMembership {
  final String id;
  final String kingdomId;
  final String userId;
  final int kingdomNumber;
  final String kingdomName;
  final AppRole roleInKingdom;
  final Set<AssistantPermission> grantedPermissions;
  final MembershipStatus membershipStatus;
  final String? coordinatorId;
  final DateTime joinedAt;

  const KingdomMembership({
    required this.id,
    required this.kingdomId,
    required this.userId,
    required this.kingdomNumber,
    required this.kingdomName,
    required this.roleInKingdom,
    this.grantedPermissions = const <AssistantPermission>{},
    this.membershipStatus = MembershipStatus.active,
    this.coordinatorId,
    required this.joinedAt,
  });

  bool get isActive => membershipStatus == MembershipStatus.active;
  bool get isBanned => membershipStatus == MembershipStatus.banned;

  bool get isCoordinator =>
      isActive &&
      (roleInKingdom == AppRole.coordinator ||
          roleInKingdom == AppRole.kingdomOwner);

  bool get isAssistant =>
      isActive && roleInKingdom == AppRole.assistantCoordinator;

  bool get isPlayer =>
      isActive &&
      (roleInKingdom == AppRole.player ||
          roleInKingdom == AppRole.temporaryPlayer ||
          roleInKingdom == AppRole.externalPlayer ||
          roleInKingdom == AppRole.temporaryExternal);

  KingdomMembership copyWith({
    String? id,
    String? kingdomId,
    String? userId,
    int? kingdomNumber,
    String? kingdomName,
    AppRole? roleInKingdom,
    Set<AssistantPermission>? grantedPermissions,
    MembershipStatus? membershipStatus,
    String? coordinatorId,
    DateTime? joinedAt,
  }) {
    return KingdomMembership(
      id: id ?? this.id,
      kingdomId: kingdomId ?? this.kingdomId,
      userId: userId ?? this.userId,
      kingdomNumber: kingdomNumber ?? this.kingdomNumber,
      kingdomName: kingdomName ?? this.kingdomName,
      roleInKingdom: roleInKingdom ?? this.roleInKingdom,
      grantedPermissions: grantedPermissions ?? this.grantedPermissions,
      membershipStatus: membershipStatus ?? this.membershipStatus,
      coordinatorId: coordinatorId ?? this.coordinatorId,
      joinedAt: joinedAt ?? this.joinedAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'kingdom_id': kingdomId,
        'user_id': userId,
        'kingdom_number': kingdomNumber,
        'kingdom_name': kingdomName,
        'role_in_kingdom': roleInKingdom.apiKey,
        'granted_permissions':
            grantedPermissions.map((p) => p.apiKey).toList(),
        'membership_status': membershipStatus.apiKey,
        'coordinator_id': coordinatorId,
        'joined_at': joinedAt.toIso8601String(),
      };

  String toJson() => jsonEncode(toMap());

  factory KingdomMembership.fromMap(Map<String, dynamic> map) {
    final rawRole = map['role_in_kingdom']?.toString();
    final role = AppRole.values.firstWhere(
      (r) => r.apiKey == rawRole || r.name == rawRole,
      orElse: () => AppRole.player,
    );

    final rawPerms = map['granted_permissions'] as List<dynamic>?;
    final perms = <AssistantPermission>{};
    if (rawPerms != null) {
      for (final p in rawPerms) {
        final parsed = AssistantPermissionExtension.fromKey(p?.toString());
        if (parsed != null) perms.add(parsed);
      }
    }

    return KingdomMembership(
      id: map['id']?.toString() ?? '',
      kingdomId: map['kingdom_id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? '',
      kingdomNumber: (map['kingdom_number'] as num?)?.toInt() ?? 0,
      kingdomName: map['kingdom_name']?.toString() ?? '',
      roleInKingdom: role,
      grantedPermissions: perms,
      membershipStatus: MembershipStatusExtension.fromString(
        map['membership_status']?.toString(),
      ),
      coordinatorId: map['coordinator_id']?.toString(),
      joinedAt: map['joined_at'] != null
          ? DateTime.tryParse(map['joined_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  factory KingdomMembership.fromJson(String source) =>
      KingdomMembership.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
