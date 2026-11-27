import 'dart:convert';

import '../../profile/models/player_profile.dart';

/// أنواع طلبات البيانات المعتمدة في MVP
enum DataRequestType {
  /// 1. تحديث تشكيلات الجيش T1-T12
  armyFormations,

  /// 2. رصيد التسريعات
  speedupsBalance,

  /// 3. الموارد ومصابي المستشفى
  resourcesAndHospital,
}

extension DataRequestTypeExtension on DataRequestType {
  String get key {
    switch (this) {
      case DataRequestType.armyFormations:
        return 'army_formations';
      case DataRequestType.speedupsBalance:
        return 'speedups_balance';
      case DataRequestType.resourcesAndHospital:
        return 'resources_and_hospital';
    }
  }

  String get labelArabic {
    switch (this) {
      case DataRequestType.armyFormations:
        return 'تحديث تشكيلات الجيش (T1 - T12)';
      case DataRequestType.speedupsBalance:
        return 'رصيد التسريعات المتاحة';
      case DataRequestType.resourcesAndHospital:
        return 'الموارد ومصابي المستشفى';
    }
  }

  static DataRequestType fromKey(String key) {
    switch (key) {
      case 'army_formations':
      case 'armyFormations':
        return DataRequestType.armyFormations;
      case 'speedups_balance':
      case 'speedupsBalance':
        return DataRequestType.speedupsBalance;
      case 'resources_and_hospital':
      case 'resourcesAndHospital':
      default:
        return DataRequestType.resourcesAndHospital;
    }
  }
}

/// حالة طلب البيانات
enum DataRequestStatus { active, completed, expired, cancelled }

extension DataRequestStatusExtension on DataRequestStatus {
  String get labelArabic {
    switch (this) {
      case DataRequestStatus.active:
        return 'نشط';
      case DataRequestStatus.completed:
        return 'مكتمل';
      case DataRequestStatus.expired:
        return 'منتهي الصلاحية';
      case DataRequestStatus.cancelled:
        return 'ملغي';
    }
  }
}

/// نموذج طلب إدخال البيانات المنشأ من المنسق
class CoordinatorDataRequest {
  final String id;
  final int kingdomNumber;
  final String coordinatorId;
  final String coordinatorName;
  final DataRequestType type;
  final String title;
  final String instructions;
  final List<String> targetPlayerUids; // فارغة = جميع لاعبي المملكة
  final DateTime createdAt;
  final DateTime? deadline;
  final DataRequestStatus status;

  const CoordinatorDataRequest({
    required this.id,
    required this.kingdomNumber,
    required this.coordinatorId,
    required this.coordinatorName,
    required this.type,
    required this.title,
    required this.instructions,
    this.targetPlayerUids = const [],
    required this.createdAt,
    this.deadline,
    this.status = DataRequestStatus.active,
  });

  bool get isExpired {
    if (deadline == null) return false;
    return DateTime.now().toUtc().isAfter(deadline!.toUtc());
  }

  bool isTargeting(String playerUid) {
    if (targetPlayerUids.isEmpty) return true;
    final clean = playerUid.trim();
    return targetPlayerUids.any((u) => u.trim() == clean);
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'kingdom_number': kingdomNumber,
      'coordinator_id': coordinatorId,
      'coordinator_name': coordinatorName,
      'type': type.key,
      'title': title,
      'instructions': instructions,
      'target_player_uids': targetPlayerUids,
      'created_at': createdAt.toIso8601String(),
      'deadline': deadline?.toIso8601String(),
      'status': status.name,
    };
  }

  factory CoordinatorDataRequest.fromMap(Map<String, dynamic> map) {
    return CoordinatorDataRequest(
      id:
          map['id'] as String? ??
          'req_${DateTime.now().millisecondsSinceEpoch}',
      kingdomNumber: map['kingdom_number'] as int? ?? 1205,
      coordinatorId: map['coordinator_id'] as String? ?? '',
      coordinatorName: map['coordinator_name'] as String? ?? 'المنسق',
      type: DataRequestTypeExtension.fromKey(
        map['type'] as String? ?? 'army_formations',
      ),
      title: map['title'] as String? ?? 'طلب إدخال بيانات',
      instructions: map['instructions'] as String? ?? '',
      targetPlayerUids:
          (map['target_player_uids'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      createdAt: map['created_at'] != null
          ? DateTime.parse(map['created_at'] as String).toLocal()
          : DateTime.now(),
      deadline: map['deadline'] != null
          ? DateTime.parse(map['deadline'] as String).toLocal()
          : null,
      status: DataRequestStatus.values.firstWhere(
        (s) => s.name == (map['status'] as String? ?? 'active'),
        orElse: () => DataRequestStatus.active,
      ),
    );
  }

  String toJson() => jsonEncode(toMap());
  factory CoordinatorDataRequest.fromJson(String source) =>
      CoordinatorDataRequest.fromMap(
        jsonDecode(source) as Map<String, dynamic>,
      );
}

/// استجابة اللاعب على طلب البيانات
class PlayerDataResponse {
  final String id;
  final String requestId;
  final String playerUid;
  final String playerName;
  final String castleName;
  final int kingdomNumber;
  final DataRequestType type;
  final DateTime submittedAt;
  final bool isLate;
  final CastleTroopInventory? troopsData;
  final CastleSpeedupInventory? speedupsData;
  final CastleResourceInventory? resourcesData;
  final int? hospitalWounded;
  final double combatPower;

  const PlayerDataResponse({
    required this.id,
    required this.requestId,
    required this.playerUid,
    required this.playerName,
    required this.castleName,
    required this.kingdomNumber,
    required this.type,
    required this.submittedAt,
    this.isLate = false,
    this.troopsData,
    this.speedupsData,
    this.resourcesData,
    this.hospitalWounded,
    this.combatPower = 0.0,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'request_id': requestId,
      'player_uid': playerUid,
      'player_name': playerName,
      'castle_name': castleName,
      'kingdom_number': kingdomNumber,
      'type': type.key,
      'submitted_at': submittedAt.toIso8601String(),
      'is_late': isLate,
      'troops_data': troopsData?.toMap(),
      'speedups_data': speedupsData?.toMap(),
      'resources_data': resourcesData?.toMap(),
      'hospital_wounded': hospitalWounded,
      'combat_power': combatPower,
    };
  }

  factory PlayerDataResponse.fromMap(Map<String, dynamic> map) {
    return PlayerDataResponse(
      id:
          map['id'] as String? ??
          'resp_${DateTime.now().millisecondsSinceEpoch}',
      requestId: map['request_id'] as String? ?? '',
      playerUid: map['player_uid'] as String? ?? '',
      playerName: map['player_name'] as String? ?? '',
      castleName: map['castle_name'] as String? ?? '',
      kingdomNumber: map['kingdom_number'] as int? ?? 1205,
      type: DataRequestTypeExtension.fromKey(
        map['type'] as String? ?? 'army_formations',
      ),
      submittedAt: map['submitted_at'] != null
          ? DateTime.parse(map['submitted_at'] as String).toLocal()
          : DateTime.now(),
      isLate: map['is_late'] as bool? ?? false,
      troopsData: map['troops_data'] != null
          ? CastleTroopInventory.fromMap(
              map['troops_data'] as Map<String, dynamic>,
            )
          : null,
      speedupsData: map['speedups_data'] != null
          ? CastleSpeedupInventory.fromMap(
              map['speedups_data'] as Map<String, dynamic>,
            )
          : null,
      resourcesData: map['resources_data'] != null
          ? CastleResourceInventory.fromMap(
              map['resources_data'] as Map<String, dynamic>,
            )
          : null,
      hospitalWounded: map['hospital_wounded'] as int?,
      combatPower: (map['combat_power'] as num?)?.toDouble() ?? 0.0,
    );
  }

  String toJson() => jsonEncode(toMap());
  factory PlayerDataResponse.fromJson(String source) =>
      PlayerDataResponse.fromMap(jsonDecode(source) as Map<String, dynamic>);
}

/// تقرير إحصائي مجمع لطلب محدد
class RequestAggregatedSummary {
  final CoordinatorDataRequest request;
  final int targetCount;
  final int respondedCount;
  final int pendingCount;
  final int lateCount;
  final DateTime? lastUpdated;
  final List<PlayerDataResponse> responses;
  final List<String> unrespondedPlayerUids;

  const RequestAggregatedSummary({
    required this.request,
    required this.targetCount,
    required this.respondedCount,
    required this.pendingCount,
    required this.lateCount,
    this.lastUpdated,
    required this.responses,
    required this.unrespondedPlayerUids,
  });

  double get responsePercentage =>
      targetCount > 0 ? (respondedCount / targetCount) * 100 : 0.0;
}
