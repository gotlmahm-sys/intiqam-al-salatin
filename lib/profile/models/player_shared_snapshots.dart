import 'dart:convert';

import 'player_profile.dart';

/// لقطة استجابة الموارد المشتركة مع المنسق أو المملكة
class PlayerSharedResourceRecord {
  final String id;
  final String playerUid;
  final String castleName;
  final int kingdomNumber;
  final CastleResourceInventory resources;
  final DateTime sharedAt;
  final String? requestId;

  const PlayerSharedResourceRecord({
    required this.id,
    required this.playerUid,
    required this.castleName,
    required this.kingdomNumber,
    required this.resources,
    required this.sharedAt,
    this.requestId,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'player_uid': playerUid,
    'castle_name': castleName,
    'kingdom_number': kingdomNumber,
    'resources': resources.toMap(),
    'shared_at': sharedAt.toUtc().toIso8601String(),
    'request_id': requestId,
  };

  factory PlayerSharedResourceRecord.fromMap(Map<String, dynamic> map) {
    return PlayerSharedResourceRecord(
      id: map['id']?.toString() ?? '',
      playerUid: map['player_uid']?.toString() ?? '',
      castleName: map['castle_name']?.toString() ?? '',
      kingdomNumber: (map['kingdom_number'] as num?)?.toInt() ?? 1205,
      resources: CastleResourceInventory.fromMap(
        map['resources'] as Map<String, dynamic>?,
      ),
      sharedAt: map['shared_at'] != null
          ? DateTime.tryParse(map['shared_at'].toString())?.toUtc() ??
                DateTime.now().toUtc()
          : DateTime.now().toUtc(),
      requestId: map['request_id']?.toString(),
    );
  }

  String toJson() => jsonEncode(toMap());
  factory PlayerSharedResourceRecord.fromJson(String source) =>
      PlayerSharedResourceRecord.fromMap(
        jsonDecode(source) as Map<String, dynamic>,
      );
}

/// لقطة استجابة التسريعات المشتركة مع المنسق أو المملكة
class PlayerSharedSpeedupRecord {
  final String id;
  final String playerUid;
  final String castleName;
  final int kingdomNumber;
  final CastleSpeedupInventory speedups;
  final double totalHours;
  final DateTime sharedAt;
  final String? requestId;

  const PlayerSharedSpeedupRecord({
    required this.id,
    required this.playerUid,
    required this.castleName,
    required this.kingdomNumber,
    required this.speedups,
    required this.totalHours,
    required this.sharedAt,
    this.requestId,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'player_uid': playerUid,
    'castle_name': castleName,
    'kingdom_number': kingdomNumber,
    'speedups': speedups.toMap(),
    'total_hours': totalHours,
    'shared_at': sharedAt.toUtc().toIso8601String(),
    'request_id': requestId,
  };

  factory PlayerSharedSpeedupRecord.fromMap(Map<String, dynamic> map) {
    return PlayerSharedSpeedupRecord(
      id: map['id']?.toString() ?? '',
      playerUid: map['player_uid']?.toString() ?? '',
      castleName: map['castle_name']?.toString() ?? '',
      kingdomNumber: (map['kingdom_number'] as num?)?.toInt() ?? 1205,
      speedups: CastleSpeedupInventory.fromMap(
        map['speedups'] as Map<String, dynamic>?,
      ),
      totalHours: (map['total_hours'] as num?)?.toDouble() ?? 0.0,
      sharedAt: map['shared_at'] != null
          ? DateTime.tryParse(map['shared_at'].toString())?.toUtc() ??
                DateTime.now().toUtc()
          : DateTime.now().toUtc(),
      requestId: map['request_id']?.toString(),
    );
  }

  String toJson() => jsonEncode(toMap());
  factory PlayerSharedSpeedupRecord.fromJson(String source) =>
      PlayerSharedSpeedupRecord.fromMap(
        jsonDecode(source) as Map<String, dynamic>,
      );
}

/// نتيجة عملية مشاركة البيانات
class SharingResult {
  final bool isSuccess;
  final String message;
  final String? sharedRecordId;
  final DateTime timestamp;

  bool get success => isSuccess;

  const SharingResult({
    required this.isSuccess,
    required this.message,
    this.sharedRecordId,
    required this.timestamp,
  });
}
