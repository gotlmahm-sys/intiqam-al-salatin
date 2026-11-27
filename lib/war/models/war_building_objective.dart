/// أنواع المباني والمعالم التكتيكية
enum ObjectiveType {
  palace, // القصر
  lighthouse, // المنارة
  throne, // العرش
  lion, // الأسد
  eagle, // النسر
  relicTarget, // أثر تكتيكي
  pyramidTarget, // هدف الهرم
  custom, // معلم تكتيكي مخصص
}

extension ObjectiveTypeExt on ObjectiveType {
  String get label {
    switch (this) {
      case ObjectiveType.palace:
        return 'القصر الملكي';
      case ObjectiveType.lighthouse:
        return 'المنارة';
      case ObjectiveType.throne:
        return 'العرش';
      case ObjectiveType.lion:
        return 'الأسد';
      case ObjectiveType.eagle:
        return 'النسر';
      case ObjectiveType.relicTarget:
        return 'الآثار';
      case ObjectiveType.pyramidTarget:
        return 'الهرم';
      case ObjectiveType.custom:
        return 'هدف مخصص';
    }
  }
}

/// الأدوار التكتيكية للمباني والمهام
enum ObjectiveRole {
  attack, // هجوم
  defense, // دفاع
  rally, // قيادة حشد
  reinforce, // تعزيز
  support, // إسناد
}

extension ObjectiveRoleExt on ObjectiveRole {
  String get label {
    switch (this) {
      case ObjectiveRole.attack:
        return 'قصر / هدف هجوم';
      case ObjectiveRole.defense:
        return 'قصر / هدف دفاع';
      case ObjectiveRole.rally:
        return 'قيادة حشد';
      case ObjectiveRole.reinforce:
        return 'كتيبة تعزيز';
      case ObjectiveRole.support:
        return 'إسناد تكتيكي';
    }
  }
}

/// حالة المعلم أو المهمة في المعركة
enum ObjectiveStatus {
  idle, // بانتظار بدء الاشتباك
  active, // قيد الاشتباك الميداني
  secured, // مؤمن تحت سيطرة المملكة
  contested, // متنازع عليه مع الخصم
  lost, // تحت سيطرة الخصم
}

extension ObjectiveStatusExt on ObjectiveStatus {
  String get label {
    switch (this) {
      case ObjectiveStatus.idle:
        return 'في الانتظار';
      case ObjectiveStatus.active:
        return 'قيد الاشتباك';
      case ObjectiveStatus.secured:
        return 'مؤمّن للمملكة';
      case ObjectiveStatus.contested:
        return 'متنازع عليه';
      case ObjectiveStatus.lost:
        return 'تحت سيطرة الخصم';
    }
  }
}

/// نموذج المعلم أو المبنى أو الهدف التكتيكي للحرب (WarBuildingObjective)
class WarBuildingObjective {
  final String id;
  final String warId;
  final String name;
  final ObjectiveType type;
  final ObjectiveRole role;
  final ObjectiveStatus status;
  final String? assignedCoordinatorId; // منسق متخصص لهذا الهدف
  final String? assignedCoordinatorName;
  final int? targetKingdomNumber;
  final String instructions;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const WarBuildingObjective({
    required this.id,
    required this.warId,
    required this.name,
    required this.type,
    this.role = ObjectiveRole.attack,
    this.status = ObjectiveStatus.idle,
    this.assignedCoordinatorId,
    this.assignedCoordinatorName,
    this.targetKingdomNumber,
    this.instructions = '',
    required this.createdAt,
    this.updatedAt,
  });

  WarBuildingObjective copyWith({
    String? id,
    String? warId,
    String? name,
    ObjectiveType? type,
    ObjectiveRole? role,
    ObjectiveStatus? status,
    String? assignedCoordinatorId,
    String? assignedCoordinatorName,
    int? targetKingdomNumber,
    String? instructions,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return WarBuildingObjective(
      id: id ?? this.id,
      warId: warId ?? this.warId,
      name: name ?? this.name,
      type: type ?? this.type,
      role: role ?? this.role,
      status: status ?? this.status,
      assignedCoordinatorId:
          assignedCoordinatorId ?? this.assignedCoordinatorId,
      assignedCoordinatorName:
          assignedCoordinatorName ?? this.assignedCoordinatorName,
      targetKingdomNumber: targetKingdomNumber ?? this.targetKingdomNumber,
      instructions: instructions ?? this.instructions,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'war_id': warId,
    'name': name,
    'type': type.name,
    'role': role.name,
    'status': status.name,
    'assigned_coordinator_id': assignedCoordinatorId,
    'assigned_coordinator_name': assignedCoordinatorName,
    'target_kingdom_number': targetKingdomNumber,
    'instructions': instructions,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt?.toUtc().toIso8601String(),
  };

  factory WarBuildingObjective.fromMap(Map<String, dynamic> map) {
    return WarBuildingObjective(
      id: map['id']?.toString() ?? '',
      warId: map['war_id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'معلم تكتيكي',
      type: ObjectiveType.values.firstWhere(
        (t) => t.name == map['type'],
        orElse: () => ObjectiveType.palace,
      ),
      role: ObjectiveRole.values.firstWhere(
        (r) => r.name == map['role'],
        orElse: () => ObjectiveRole.attack,
      ),
      status: ObjectiveStatus.values.firstWhere(
        (s) => s.name == map['status'],
        orElse: () => ObjectiveStatus.idle,
      ),
      assignedCoordinatorId: map['assigned_coordinator_id']?.toString(),
      assignedCoordinatorName: map['assigned_coordinator_name']?.toString(),
      targetKingdomNumber: (map['target_kingdom_number'] as num?)?.toInt(),
      instructions: map['instructions']?.toString() ?? '',
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'].toString())
          : null,
    );
  }
}

/// سجل تعيين اللاعب للمبنى أو الهدف مع الاحتفاظ بالتاريخ (Audit Trail)
/// يمنع مسح سجل التعيينات السابق عند تغيير التعيين
class PlayerObjectiveAssignment {
  final String id;
  final String warId;
  final String objectiveId;
  final String playerId;
  final String playerName;
  final String? playerGroup; // مثلا: كتيبة الصقور، صف أول، درع المملكة
  final ObjectiveRole assignedRole;
  final DateTime assignedAt;
  final String assignedBy; // المنسق الذي قام بالتعيين
  final bool isActive;
  final DateTime? reassignedAt;
  final String? reassignmentReason;

  const PlayerObjectiveAssignment({
    required this.id,
    required this.warId,
    required this.objectiveId,
    required this.playerId,
    required this.playerName,
    this.playerGroup,
    required this.assignedRole,
    required this.assignedAt,
    required this.assignedBy,
    this.isActive = true,
    this.reassignedAt,
    this.reassignmentReason,
  });

  PlayerObjectiveAssignment closeAssignment({
    required DateTime at,
    required String reason,
  }) {
    return PlayerObjectiveAssignment(
      id: id,
      warId: warId,
      objectiveId: objectiveId,
      playerId: playerId,
      playerName: playerName,
      playerGroup: playerGroup,
      assignedRole: assignedRole,
      assignedAt: assignedAt,
      assignedBy: assignedBy,
      isActive: false,
      reassignedAt: at,
      reassignmentReason: reason,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'war_id': warId,
    'objective_id': objectiveId,
    'player_id': playerId,
    'player_name': playerName,
    'player_group': playerGroup,
    'assigned_role': assignedRole.name,
    'assigned_at': assignedAt.toUtc().toIso8601String(),
    'assigned_by': assignedBy,
    'is_active': isActive,
    'reassigned_at': reassignedAt?.toUtc().toIso8601String(),
    'reassignment_reason': reassignmentReason,
  };

  factory PlayerObjectiveAssignment.fromMap(Map<String, dynamic> map) {
    return PlayerObjectiveAssignment(
      id: map['id']?.toString() ?? '',
      warId: map['war_id']?.toString() ?? '',
      objectiveId: map['objective_id']?.toString() ?? '',
      playerId: map['player_id']?.toString() ?? '',
      playerName: map['player_name']?.toString() ?? '',
      playerGroup: map['player_group']?.toString(),
      assignedRole: ObjectiveRole.values.firstWhere(
        (r) => r.name == map['assigned_role'],
        orElse: () => ObjectiveRole.attack,
      ),
      assignedAt: map['assigned_at'] != null
          ? DateTime.tryParse(map['assigned_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      assignedBy: map['assigned_by']?.toString() ?? '',
      isActive: map['is_active'] as bool? ?? true,
      reassignedAt: map['reassigned_at'] != null
          ? DateTime.tryParse(map['reassigned_at'].toString())
          : null,
      reassignmentReason: map['reassignment_reason']?.toString(),
    );
  }
}
