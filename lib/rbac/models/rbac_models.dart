/// الأدوار الأساسية المعتمدة في مشروع «انتقام السلاطين»
enum AppRole {
  owner, // مالك النظام
  kingdomOwner, // صاحب المملكة
  coordinator, // المنسق الميداني
  assistantCoordinator, // مساعد المنسق
  assistantKingdom, // مساعد المملكة
  player, // اللاعب
  temporaryPlayer, // لاعب مؤقت
  externalPlayer, // لاعب خارجي
  temporaryExternal, // متوافق مع الحسابات المؤقتة/الخارجية السابقة
}

extension AppRoleExtension on AppRole {
  String get label => titleArabic;

  String get titleArabic {
    switch (this) {
      case AppRole.owner:
        return 'مالك النظام';
      case AppRole.kingdomOwner:
        return 'صاحب المملكة';
      case AppRole.coordinator:
        return 'المنسق';
      case AppRole.assistantCoordinator:
        return 'مساعد المنسق';
      case AppRole.assistantKingdom:
        return 'مساعد المملكة';
      case AppRole.player:
        return 'لاعب';
      case AppRole.temporaryPlayer:
        return 'لاعب مؤقت';
      case AppRole.externalPlayer:
        return 'لاعب خارجي';
      case AppRole.temporaryExternal:
        return 'مؤقت خارجي';
    }
  }

  /// القيمة النصية المعيارية للدور المستخدمة في جداول وسياسات Supabase
  String get apiKey {
    switch (this) {
      case AppRole.owner:
        return 'owner';
      case AppRole.kingdomOwner:
        return 'kingdom_owner';
      case AppRole.coordinator:
        return 'coordinator';
      case AppRole.assistantCoordinator:
        return 'assistant';
      case AppRole.assistantKingdom:
        return 'assistant_kingdom';
      case AppRole.player:
        return 'player';
      case AppRole.temporaryPlayer:
        return 'temp_player';
      case AppRole.externalPlayer:
        return 'external_player';
      case AppRole.temporaryExternal:
        return 'temporary_external';
    }
  }

  static AppRole fromApiKey(String? raw) {
    final clean = (raw ?? '').trim().toLowerCase();
    for (final role in AppRole.values) {
      if (role.apiKey == clean) return role;
    }
    return AppRole.player;
  }
}

/// الصلاحيات التفصيلية لمساعد المنسق
enum AssistantPermission {
  viewPlayerProfiles, // عرض بيانات اللاعبين
  editWarMatrix, // تعديل مصفوفة وجداول الحرب
  inputOnBehalf, // إدخال البيانات نيابة عن لاعبين
  reviewAndApprove, // مراجعة واعتماد إدخالات اللقطات
  manageOpponentData, // إدارة وتعديل بيانات الخصوم
  openCloseIntervals, // فتح وإغلاق وتمديد فترات الإدخال
  exportWarReports, // تصدير تقارير المعارك
}

extension AssistantPermissionExtension on AssistantPermission {
  /// مفتاح الصلاحية الموحد المعتمد في قيود قاعدة البيانات وسياسات RLS السحابية (snake_case)
  String get apiKey {
    switch (this) {
      case AssistantPermission.viewPlayerProfiles:
        return 'view_player_profiles';
      case AssistantPermission.editWarMatrix:
        return 'edit_war_matrix';
      case AssistantPermission.inputOnBehalf:
        return 'input_on_behalf';
      case AssistantPermission.reviewAndApprove:
        return 'review_and_approve';
      case AssistantPermission.manageOpponentData:
        return 'manage_opponent_data';
      case AssistantPermission.openCloseIntervals:
        return 'open_close_intervals';
      case AssistantPermission.exportWarReports:
        return 'export_war_reports';
    }
  }

  /// الاسم المعروض للصلاحية باللغة العربية
  String get titleArabic {
    switch (this) {
      case AssistantPermission.viewPlayerProfiles:
        return 'عرض بيانات اللاعبين';
      case AssistantPermission.editWarMatrix:
        return 'تعديل مصفوفة وجداول الحرب';
      case AssistantPermission.inputOnBehalf:
        return 'إدخال البيانات نيابة عن لاعبين';
      case AssistantPermission.reviewAndApprove:
        return 'مراجعة واعتماد إدخالات اللقطات';
      case AssistantPermission.manageOpponentData:
        return 'إدارة وتعديل بيانات الخصوم';
      case AssistantPermission.openCloseIntervals:
        return 'فتح وإغلاق وتمديد فترات الإدخال';
      case AssistantPermission.exportWarReports:
        return 'تصدير تقارير المعارك';
    }
  }

  /// الوصف التوضيحي للصلاحية
  String get descriptionArabic {
    switch (this) {
      case AssistantPermission.viewPlayerProfiles:
        return 'الاطلاع على قلاع ومخزون اللاعبين غير المفعلين لخيار الخصوصية.';
      case AssistantPermission.editWarMatrix:
        return 'إضافة المشاركين وتعديل جداول وقطاعات الحرب التكتيكية.';
      case AssistantPermission.inputOnBehalf:
        return 'تسجيل إدخالات الجيش نيابة عن لاعبين متغيبين أو غير قادرين على الاتصال.';
      case AssistantPermission.reviewAndApprove:
        return 'مراجعة وتدقيق إدخالات اللقطات والفترات واعتمادها رسمياً.';
      case AssistantPermission.manageOpponentData:
        return 'إدخال وتحديث بيانات ممالك الخصوم، القادة، والمسيرات المعادية.';
      case AssistantPermission.openCloseIntervals:
        return 'فتح فترات الإدخال أو إغلاقها أو تمديد نوافذ السماح الزمنية.';
      case AssistantPermission.exportWarReports:
        return 'تصدير ومشاركة تقارير الحرب والإحصائيات النهائية.';
    }
  }

  /// تحويل آمن ومزدوج من النصوص سواء كانت بصيغة snake_case أو camelCase القديمة
  static AssistantPermission? fromKey(String? key) {
    if (key == null) return null;
    switch (key.trim()) {
      case 'view_player_profiles':
      case 'viewPlayerProfiles':
        return AssistantPermission.viewPlayerProfiles;
      case 'edit_war_matrix':
      case 'editWarMatrix':
        return AssistantPermission.editWarMatrix;
      case 'input_on_behalf':
      case 'inputOnBehalf':
        return AssistantPermission.inputOnBehalf;
      case 'review_and_approve':
      case 'reviewAndApprove':
        return AssistantPermission.reviewAndApprove;
      case 'manage_opponent_data':
      case 'manageOpponentData':
        return AssistantPermission.manageOpponentData;
      case 'open_close_intervals':
      case 'openCloseIntervals':
        return AssistantPermission.openCloseIntervals;
      case 'export_war_reports':
      case 'exportWarReports':
        return AssistantPermission.exportWarReports;
      default:
        return null;
    }
  }
}

/// كائن يمثل صلاحية مساعد نشطة مع تاريخ انتهائها (REQ-41)
class GrantedAssistantPermission {
  final AssistantPermission permission;
  final bool isGranted;
  final DateTime? grantedAt;
  final DateTime? expiresAt;
  final String? grantedBy;

  const GrantedAssistantPermission({
    required this.permission,
    this.isGranted = true,
    this.grantedAt,
    this.expiresAt,
    this.grantedBy,
  });

  bool get isExpired {
    if (!isGranted) return true;
    if (expiresAt == null) return false;
    return DateTime.now().isAfter(expiresAt!);
  }

  Map<String, dynamic> toMap() => {
    'permission_key': permission.apiKey,
    'is_granted': isGranted,
    'granted_at': grantedAt?.toIso8601String(),
    'expires_at': expiresAt?.toIso8601String(),
    'granted_by': grantedBy,
  };

  factory GrantedAssistantPermission.fromMap(Map<String, dynamic> map) {
    final perm = AssistantPermissionExtension.fromKey(
      map['permission_key']?.toString() ?? map['permission']?.toString(),
    );
    final expStr = map['expires_at']?.toString();
    final grStr = map['granted_at']?.toString();
    return GrantedAssistantPermission(
      permission: perm ?? AssistantPermission.viewPlayerProfiles,
      isGranted: map['is_granted'] == null || map['is_granted'] == true,
      grantedAt: grStr != null ? DateTime.tryParse(grStr) : null,
      expiresAt: expStr != null ? DateTime.tryParse(expStr) : null,
      grantedBy: map['granted_by']?.toString(),
    );
  }
}

/// سجل تدقيق العمليات الحساسة غير القابل للمحو (Append-Only Audit Log)
class AuditLogEntry {
  final String id;
  final String actorId; // معرف منفذ العملية
  final AppRole actorRole; // دور منفذ العملية
  final String
  actionType; // نوع العملية (update_army, freeze_war, grant_perm, etc.)
  final String targetEntity; // الكيان المستهدف (war_12, player_45)
  final String details; // التفاصيل والبيانات السابقة والجديدة
  final DateTime timestamp; // توقيت العملية (UTC)

  const AuditLogEntry({
    required this.id,
    required this.actorId,
    required this.actorRole,
    required this.actionType,
    required this.targetEntity,
    required this.details,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'actor_id': actorId,
    'actor_role': actorRole.name,
    'action_type': actionType,
    'target_entity': targetEntity,
    'details': details,
    'timestamp': timestamp.toIso8601String(),
  };

  factory AuditLogEntry.fromMap(Map<String, dynamic> map) {
    return AuditLogEntry(
      id: map['id']?.toString() ?? '',
      actorId: map['actor_id']?.toString() ?? '',
      actorRole: AppRole.values.firstWhere(
        (e) => e.name == map['actor_role'],
        orElse: () => AppRole.player,
      ),
      actionType:
          map['action']?.toString() ?? map['action_type']?.toString() ?? '',
      targetEntity: map['target_entity']?.toString() ?? '',
      details: map['details']?.toString() ?? '',
      timestamp: map['timestamp'] != null
          ? DateTime.tryParse(map['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

/// مصفوفة التحقق البرمجية من الصلاحيات وقاعدة عزل المالك
class RBACAuthorityManager {
  /// التحقق من صلاحية قراءة سجلات وتفاصيل اللاعب الخاصة
  /// - تطبق قاعدة خصوصية اللاعب (Player Privacy Toggle)
  /// - تطبق قاعدة عزل المالك (المالك لا يملك قراءة قلاع اللاعبين الخاصة دون سياق إداري)
  static bool canAccessPlayerTacticalRecords({
    required AppRole viewerRole,
    required String viewerId,
    required String targetPlayerId,
    required bool isPlayerPrivacyEnabled,
  }) {
    // اللاعب نفسه يملك دائماً الوصول لبياناته
    if (viewerId == targetPlayerId) {
      return true;
    }

    // قاعدة عزل المالك الصارمة: المالك مدير نظام ولا يقرأ سجلات اللاعبين الميدانية الخاصة
    if (viewerRole == AppRole.owner) {
      return false;
    }

    // إذا كان مفتاح الخصوصية مفعلاً (ON)، يُحظر على المنسق والمساعد الوصول
    if (isPlayerPrivacyEnabled) {
      return false;
    }

    // إذا كانت الخصوصية مطفأة (مسموح بالمشاركة)، يحق للمنسق وصاحب المملكة فقط الاطلاع
    return viewerRole == AppRole.kingdomOwner ||
        viewerRole == AppRole.coordinator;
  }

  /// التحقق من صلاحيات مساعد المنسق التفصيلية
  static bool hasAssistantPermission({
    required AppRole role,
    required Set<AssistantPermission> grantedPermissions,
    required AssistantPermission requiredPermission,
  }) {
    if (role == AppRole.kingdomOwner || role == AppRole.coordinator) {
      return true; // المنسق وصاحب المملكة يملكان الصلاحية الكاملة
    }

    if (role == AppRole.assistantCoordinator) {
      return grantedPermissions.contains(requiredPermission);
    }

    return false;
  }

  /// التحقق من صلاحيات مساعد المنسق مع فحص تاريخ الانتهاء الصارم (REQ-41)
  static bool hasAssistantPermissionWithExpiry({
    required AppRole role,
    required Iterable<GrantedAssistantPermission> grantedPermissions,
    required AssistantPermission requiredPermission,
    DateTime? checkTime,
  }) {
    if (role == AppRole.kingdomOwner || role == AppRole.coordinator) {
      return true; // المنسق وصاحب المملكة يملكان الصلاحية الكاملة دائماً
    }

    if (role == AppRole.assistantCoordinator) {
      final now = checkTime ?? DateTime.now();
      return grantedPermissions.any(
        (g) =>
            g.permission == requiredPermission &&
            (g.expiresAt == null || g.expiresAt!.isAfter(now)),
      );
    }

    return false;
  }

  /// إنشاء المعارك: صاحب المملكة والمنسق الميداني
  static bool canCreateWar(AppRole role) =>
      role == AppRole.kingdomOwner || role == AppRole.coordinator;

  /// إدارة وضبط المعارك: صاحب المملكة والمنسق الميداني
  static bool canManageWar(AppRole role) =>
      role == AppRole.kingdomOwner || role == AppRole.coordinator;

  /// إدارة وإضافة المشاركين ومصفوفة الجيش
  static bool canManageParticipants({
    required AppRole role,
    required Set<AssistantPermission> assistantPermissions,
  }) {
    if (role == AppRole.kingdomOwner || role == AppRole.coordinator) {
      return true;
    }
    if (role == AppRole.assistantCoordinator) {
      return assistantPermissions.contains(AssistantPermission.editWarMatrix);
    }
    return false;
  }

  /// إنشاء الممالك: محصور حصراً بمالك النظام
  static bool canCreateKingdom(AppRole role) => role == AppRole.owner;

  /// تعيين المنسقين: مالك النظام وصاحب المملكة
  static bool canAssignCoordinators(AppRole role) =>
      role == AppRole.owner || role == AppRole.kingdomOwner;

  /// تعيين المساعدين وتفويضهم: صاحب المملكة والمنسق
  static bool canAssignAssistants(AppRole role) =>
      role == AppRole.kingdomOwner || role == AppRole.coordinator;

  /// تجميد المعارك والاعتماد النهائي: صاحب المملكة والمنسق
  static bool canFreezeWar(AppRole role) =>
      role == AppRole.kingdomOwner || role == AppRole.coordinator;

  /// الإدخال بالنيابة عن لاعبين
  static bool canInputOnBehalf({
    required AppRole role,
    required Set<AssistantPermission> assistantPermissions,
  }) {
    if (role == AppRole.kingdomOwner || role == AppRole.coordinator) {
      return true;
    }
    if (role == AppRole.assistantCoordinator) {
      return assistantPermissions.contains(AssistantPermission.inputOnBehalf);
    }
    return false;
  }

  /// فتح وإغلاق وتمديد فترات الإدخال
  static bool canOpenCloseIntervals({
    required AppRole role,
    required Set<AssistantPermission> assistantPermissions,
  }) {
    if (role == AppRole.kingdomOwner || role == AppRole.coordinator) {
      return true;
    }
    if (role == AppRole.assistantCoordinator) {
      return assistantPermissions.contains(
        AssistantPermission.openCloseIntervals,
      );
    }
    return false;
  }

  /// تصدير ومشاركة تقارير الحرب
  static bool canExportWarReports({
    required AppRole role,
    required Set<AssistantPermission> assistantPermissions,
  }) {
    if (role == AppRole.kingdomOwner || role == AppRole.coordinator) {
      return true;
    }
    if (role == AppRole.assistantCoordinator) {
      return assistantPermissions.contains(
        AssistantPermission.exportWarReports,
      );
    }
    return false;
  }

  /// إدارة وتعديل بيانات الخصوم
  static bool canManageOpponents({
    required AppRole role,
    required Set<AssistantPermission> assistantPermissions,
  }) {
    if (role == AppRole.kingdomOwner || role == AppRole.coordinator) {
      return true;
    }
    if (role == AppRole.assistantCoordinator) {
      return assistantPermissions.contains(
        AssistantPermission.manageOpponentData,
      );
    }
    return false;
  }

  /// مراجعة واعتماد إدخالات اللقطات
  static bool canReviewAndApprove({
    required AppRole role,
    required Set<AssistantPermission> assistantPermissions,
  }) {
    if (role == AppRole.kingdomOwner || role == AppRole.coordinator) {
      return true;
    }
    if (role == AppRole.assistantCoordinator) {
      return assistantPermissions.contains(
        AssistantPermission.reviewAndApprove,
      );
    }
    return false;
  }
}
