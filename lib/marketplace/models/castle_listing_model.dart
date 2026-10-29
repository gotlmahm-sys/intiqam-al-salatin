/// حالات عرض القلعة في السوق والوساطة الآمنة [REQ-57]
enum ListingStatus {
  draft, // مسودة لدى المالك
  published, // معروضة في السوق
  inEscrow, // قيد الحجز الضامن (انتظار التحقق الخادمي)
  transferred, // تم نقل الملكية بنجاح بعد التحقق الخادمي
  cancelled, // تم إلغاء العرض
}

/// حالة التحقق من المعاملة المالية من قبل الخادم السحابي المحمي
enum PaymentVerificationStatus {
  none, // لا توجد معاملة
  pendingEscrow, // قيد انتظار تأكيد بوابة الدفع الرسمية
  verifiedByServer, // معتمدة وموثقة خادمياً بواسطة Webhook مشفر
  rejected, // مرفوضة من بوابة الدفع
  refunded, // مستردة
}

/// نموذج بيانات عرض القلعة في سوق القلاع
class CastleListing {
  final String id;
  final String sellerUserId;
  final int kingdomNumber;
  final int castleLevel; // مستوى القلعة (مثلاً 30، 35، 40)
  final int totalTroopPower; // القوة القتالية
  final double askingPriceUsd; // السعر المطلوب بالدولار
  final String titleArabic;
  final String descriptionArabic;
  final ListingStatus status;
  final PaymentVerificationStatus verificationStatus;
  final bool isServerVerified; // لا يمكن رفعها إلا بتوقيع الخادم السحابي
  final String? escrowTransactionId;
  final DateTime createdAt;

  const CastleListing({
    required this.id,
    required this.sellerUserId,
    required this.kingdomNumber,
    required this.castleLevel,
    required this.totalTroopPower,
    required this.askingPriceUsd,
    required this.titleArabic,
    required this.descriptionArabic,
    this.status = ListingStatus.draft,
    this.verificationStatus = PaymentVerificationStatus.none,
    this.isServerVerified = false,
    this.escrowTransactionId,
    required this.createdAt,
  });

  /// فحص الأهلية لنقل الملكية:
  /// يمنع منعاً باتاً نقل الملكية اعتماداً على حالة الواجهة وحدها؛
  /// يجب تحقق الخادم السحابي واعتماد الدفع الرسمي
  bool get canExecuteOwnershipTransfer =>
      isServerVerified &&
      verificationStatus == PaymentVerificationStatus.verifiedByServer &&
      status == ListingStatus.inEscrow;

  Map<String, dynamic> toMap() => {
        'id': id,
        'sellerUserId': sellerUserId,
        'kingdomNumber': kingdomNumber,
        'castleLevel': castleLevel,
        'totalTroopPower': totalTroopPower,
        'askingPriceUsd': askingPriceUsd,
        'titleArabic': titleArabic,
        'descriptionArabic': descriptionArabic,
        'status': status.name,
        'verificationStatus': verificationStatus.name,
        'isServerVerified': isServerVerified,
        'escrowTransactionId': escrowTransactionId,
        'createdAt': createdAt.toIso8601String(),
      };

  factory CastleListing.fromMap(Map<String, dynamic> map) {
    return CastleListing(
      id: map['id']?.toString() ?? '',
      sellerUserId: map['sellerUserId']?.toString() ?? '',
      kingdomNumber: (map['kingdomNumber'] as num?)?.toInt() ?? 0,
      castleLevel: (map['castleLevel'] as num?)?.toInt() ?? 1,
      totalTroopPower: (map['totalTroopPower'] as num?)?.toInt() ?? 0,
      askingPriceUsd: (map['askingPriceUsd'] as num?)?.toDouble() ?? 0.0,
      titleArabic: map['titleArabic']?.toString() ?? '',
      descriptionArabic: map['descriptionArabic']?.toString() ?? '',
      status: ListingStatus.values.firstWhere(
        (s) => s.name == map['status'],
        orElse: () => ListingStatus.draft,
      ),
      verificationStatus: PaymentVerificationStatus.values.firstWhere(
        (v) => v.name == map['verificationStatus'],
        orElse: () => PaymentVerificationStatus.none,
      ),
      isServerVerified: map['isServerVerified'] == true,
      escrowTransactionId: map['escrowTransactionId']?.toString(),
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}
