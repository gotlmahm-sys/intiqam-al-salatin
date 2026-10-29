/// حالات المزاد التكتيكي [REQ-56]
enum AuctionStatus {
  active, // نشط ومفتوح للمزايدة
  closed, // منتهي وتم إغلاقه واعتماد الفائز
  cancelled, // ملغى من قبل المنسق
  expiredNoBids, // انتهى وقته دون تقديم أي مزايدات
}

/// نموذج المزاد التكتيكي
class TacticalAuctionItem {
  final String id;
  final String kingdomId;
  final String warId;
  final String titleArabic;
  final String descriptionArabic;
  final double startingBidCoins;
  final double minimumBidIncrement;
  final double currentHighestBidCoins;
  final String? highestBidderUserId;
  final String? highestBidderDisplayName;
  final AuctionStatus status;
  final DateTime createdAt;
  final DateTime expiresAt;

  const TacticalAuctionItem({
    required this.id,
    required this.kingdomId,
    required this.warId,
    required this.titleArabic,
    required this.descriptionArabic,
    required this.startingBidCoins,
    this.minimumBidIncrement = 100.0,
    required this.currentHighestBidCoins,
    this.highestBidderUserId,
    this.highestBidderDisplayName,
    this.status = AuctionStatus.active,
    required this.createdAt,
    required this.expiresAt,
  });

  /// هل المزاد منتهي بالوقت؟
  bool isExpiredAt(DateTime currentTime) =>
      currentTime.isAfter(expiresAt) || currentTime.isAtSameMomentAs(expiresAt);

  /// الحد الأدنى للمزايدة القادمة المقبولة
  double get nextMinimumBid {
    if (highestBidderUserId == null) {
      return startingBidCoins;
    }
    return currentHighestBidCoins + minimumBidIncrement;
  }

  TacticalAuctionItem copyWith({
    String? id,
    String? kingdomId,
    String? warId,
    String? titleArabic,
    String? descriptionArabic,
    double? startingBidCoins,
    double? minimumBidIncrement,
    double? currentHighestBidCoins,
    String? highestBidderUserId,
    String? highestBidderDisplayName,
    AuctionStatus? status,
    DateTime? createdAt,
    DateTime? expiresAt,
  }) {
    return TacticalAuctionItem(
      id: id ?? this.id,
      kingdomId: kingdomId ?? this.kingdomId,
      warId: warId ?? this.warId,
      titleArabic: titleArabic ?? this.titleArabic,
      descriptionArabic: descriptionArabic ?? this.descriptionArabic,
      startingBidCoins: startingBidCoins ?? this.startingBidCoins,
      minimumBidIncrement: minimumBidIncrement ?? this.minimumBidIncrement,
      currentHighestBidCoins: currentHighestBidCoins ?? this.currentHighestBidCoins,
      highestBidderUserId: highestBidderUserId ?? this.highestBidderUserId,
      highestBidderDisplayName:
          highestBidderDisplayName ?? this.highestBidderDisplayName,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'kingdomId': kingdomId,
        'warId': warId,
        'titleArabic': titleArabic,
        'descriptionArabic': descriptionArabic,
        'startingBidCoins': startingBidCoins,
        'minimumBidIncrement': minimumBidIncrement,
        'currentHighestBidCoins': currentHighestBidCoins,
        'highestBidderUserId': highestBidderUserId,
        'highestBidderDisplayName': highestBidderDisplayName,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
        'expiresAt': expiresAt.toIso8601String(),
      };

  factory TacticalAuctionItem.fromMap(Map<String, dynamic> map) {
    return TacticalAuctionItem(
      id: map['id']?.toString() ?? '',
      kingdomId: map['kingdomId']?.toString() ?? '',
      warId: map['warId']?.toString() ?? '',
      titleArabic: map['titleArabic']?.toString() ?? '',
      descriptionArabic: map['descriptionArabic']?.toString() ?? '',
      startingBidCoins: (map['startingBidCoins'] as num?)?.toDouble() ?? 0.0,
      minimumBidIncrement:
          (map['minimumBidIncrement'] as num?)?.toDouble() ?? 100.0,
      currentHighestBidCoins:
          (map['currentHighestBidCoins'] as num?)?.toDouble() ?? 0.0,
      highestBidderUserId: map['highestBidderUserId']?.toString(),
      highestBidderDisplayName: map['highestBidderDisplayName']?.toString(),
      status: AuctionStatus.values.firstWhere(
        (s) => s.name == map['status'],
        orElse: () => AuctionStatus.active,
      ),
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      expiresAt: DateTime.tryParse(map['expiresAt']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

/// سجل مزايدة فردية
class AuctionBid {
  final String id;
  final String auctionId;
  final String bidderUserId;
  final String bidderDisplayName;
  final double amountCoins;
  final DateTime timestamp;

  const AuctionBid({
    required this.id,
    required this.auctionId,
    required this.bidderUserId,
    required this.bidderDisplayName,
    required this.amountCoins,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'auctionId': auctionId,
        'bidderUserId': bidderUserId,
        'bidderDisplayName': bidderDisplayName,
        'amountCoins': amountCoins,
        'timestamp': timestamp.toIso8601String(),
      };

  factory AuctionBid.fromMap(Map<String, dynamic> map) {
    return AuctionBid(
      id: map['id']?.toString() ?? '',
      auctionId: map['auctionId']?.toString() ?? '',
      bidderUserId: map['bidderUserId']?.toString() ?? '',
      bidderDisplayName: map['bidderDisplayName']?.toString() ?? '',
      amountCoins: (map['amountCoins'] as num?)?.toDouble() ?? 0.0,
      timestamp: DateTime.tryParse(map['timestamp']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}
