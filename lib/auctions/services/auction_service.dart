import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../models/auction_models.dart';

class AuctionValidationException implements Exception {
  final String messageArabic;
  const AuctionValidationException(this.messageArabic);

  @override
  String toString() => 'AuctionValidationException: $messageArabic';
}

/// خدمة إدارة المزادات التكتيكية المستقلة [REQ-56]
/// تطبق قواعد المزايدة والتزامن وعزل الممالك محلياً
class TacticalAuctionService {
  static const String _auctionsKeyPrefix = 'tactical_auctions_v1';
  static const String _bidsKeyPrefix = 'tactical_bids_v1';

  final StorageScopeResolver _scopeResolver;

  TacticalAuctionService({
    StorageScopeResolver? scopeResolver,
    SupabaseAuthService? authService,
    String? scopedUserId,
  }) : _scopeResolver =
           scopeResolver ??
           StorageScopeResolver(
             authService: authService,
             fixedUserId: scopedUserId,
           );

  /// إنشاء مزاد تكتيكي جديد مع التحقق
  Future<TacticalAuctionItem> createAuction({
    required String kingdomId,
    required String warId,
    required String titleArabic,
    required String descriptionArabic,
    required double startingBidCoins,
    double minimumBidIncrement = 100.0,
    required Duration duration,
    String? overrideUserId,
  }) async {
    if (startingBidCoins <= 0) {
      throw const AuctionValidationException(
        'قيمة بداية المزاد يجب أن تكون أكبر من صفر.',
      );
    }
    if (duration.inSeconds <= 0) {
      throw const AuctionValidationException(
        'مدة المزاد يجب أن تكون في المستقبل.',
      );
    }

    final now = DateTime.now().toUtc();
    final auction = TacticalAuctionItem(
      id: 'auc_${now.millisecondsSinceEpoch}_${(startingBidCoins).toInt()}',
      kingdomId: kingdomId,
      warId: warId,
      titleArabic: titleArabic,
      descriptionArabic: descriptionArabic,
      startingBidCoins: startingBidCoins,
      minimumBidIncrement: minimumBidIncrement,
      currentHighestBidCoins: 0.0,
      createdAt: now,
      expiresAt: now.add(duration),
    );

    final prefs = await SharedPreferences.getInstance();
    final all = await getAuctions(
      kingdomId: kingdomId,
      overrideUserId: overrideUserId,
    );
    all.add(auction);

    final encoded = jsonEncode(all.map((a) => a.toMap()).toList());
    await _scopeResolver.writeScopedKingdomString(
      prefs,
      _auctionsKeyPrefix,
      encoded,
      kingdomNumber: int.tryParse(kingdomId),
      overrideUserId: overrideUserId,
    );

    return auction;
  }

  /// جلب مزادات المملكة
  Future<List<TacticalAuctionItem>> getAuctions({
    required String kingdomId,
    String? overrideUserId,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = await _scopeResolver.readScopedKingdomString(
        prefs,
        _auctionsKeyPrefix,
        kingdomNumber: int.tryParse(kingdomId),
        overrideUserId: overrideUserId,
      );

      if (str == null || str.trim().isEmpty) {
        return [];
      }

      final decoded = jsonDecode(str) as List<dynamic>;
      return decoded
          .map((m) => TacticalAuctionItem.fromMap(m as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('⚠️ [TacticalAuctionService] خطأ في جلب المزادات: $e');
      return [];
    }
  }

  /// تقديم مزايدة جديدة مع التحقق الصارم من القواعد والتوقيت
  Future<TacticalAuctionItem> placeBid({
    required String kingdomId,
    required String auctionId,
    required String bidderUserId,
    required String bidderDisplayName,
    required double amountCoins,
    DateTime? testCurrentTime,
    String? overrideUserId,
  }) async {
    final auctions = await getAuctions(
      kingdomId: kingdomId,
      overrideUserId: overrideUserId,
    );
    final index = auctions.indexWhere((a) => a.id == auctionId);
    if (index == -1) {
      throw const AuctionValidationException('المزاد المطلوب غير موجود.');
    }

    final auction = auctions[index];
    final now = testCurrentTime ?? DateTime.now().toUtc();

    // فحص انتهاء الوقت
    if (auction.isExpiredAt(now) || auction.status != AuctionStatus.active) {
      throw const AuctionValidationException(
        'هذا المزاد منتهٍ أو مغلق، لا يمكن المزايدة عليه.',
      );
    }

    // فحص الحد الأدنى للمزايدة
    if (amountCoins < auction.nextMinimumBid) {
      throw AuctionValidationException(
        'المبلغ المدخل ($amountCoins) أقل من الحد الأدنى المقبول (${auction.nextMinimumBid}).',
      );
    }

    // إنشاء وحفظ سجل المزايدة
    final bid = AuctionBid(
      id: 'bid_${now.millisecondsSinceEpoch}',
      auctionId: auctionId,
      bidderUserId: bidderUserId,
      bidderDisplayName: bidderDisplayName,
      amountCoins: amountCoins,
      timestamp: now,
    );

    final updatedAuction = auction.copyWith(
      currentHighestBidCoins: amountCoins,
      highestBidderUserId: bidderUserId,
      highestBidderDisplayName: bidderDisplayName,
    );

    auctions[index] = updatedAuction;

    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(auctions.map((a) => a.toMap()).toList());
    await _scopeResolver.writeScopedKingdomString(
      prefs,
      _auctionsKeyPrefix,
      encoded,
      kingdomNumber: int.tryParse(kingdomId),
      overrideUserId: overrideUserId,
    );

    // حفظ سجل المزايدات التراكمي للمزاد
    await _appendBidRecord(
      prefs,
      kingdomId,
      bid,
      overrideUserId: overrideUserId,
    );

    return updatedAuction;
  }

  Future<void> _appendBidRecord(
    SharedPreferences prefs,
    String kingdomId,
    AuctionBid bid, {
    String? overrideUserId,
  }) async {
    try {
      final key = '${_bidsKeyPrefix}_${bid.auctionId}';
      final existingStr = await _scopeResolver.readScopedKingdomString(
        prefs,
        key,
        kingdomNumber: int.tryParse(kingdomId),
        overrideUserId: overrideUserId,
      );

      final list = <Map<String, dynamic>>[];
      if (existingStr != null && existingStr.trim().isNotEmpty) {
        final decoded = jsonDecode(existingStr) as List<dynamic>;
        list.addAll(decoded.cast<Map<String, dynamic>>());
      }
      list.add(bid.toMap());

      await _scopeResolver.writeScopedKingdomString(
        prefs,
        key,
        jsonEncode(list),
        kingdomNumber: int.tryParse(kingdomId),
        overrideUserId: overrideUserId,
      );
    } catch (_) {}
  }

  /// إغلاق المزاد واعتماد النتيجة
  Future<TacticalAuctionItem> closeAuction({
    required String kingdomId,
    required String auctionId,
    String? overrideUserId,
  }) async {
    final auctions = await getAuctions(
      kingdomId: kingdomId,
      overrideUserId: overrideUserId,
    );
    final index = auctions.indexWhere((a) => a.id == auctionId);
    if (index == -1) {
      throw const AuctionValidationException('المزاد المطلوب غير موجود.');
    }

    final auction = auctions[index];
    final newStatus = auction.highestBidderUserId != null
        ? AuctionStatus.closed
        : AuctionStatus.expiredNoBids;

    final updated = auction.copyWith(status: newStatus);
    auctions[index] = updated;

    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(auctions.map((a) => a.toMap()).toList());
    await _scopeResolver.writeScopedKingdomString(
      prefs,
      _auctionsKeyPrefix,
      encoded,
      kingdomNumber: int.tryParse(kingdomId),
      overrideUserId: overrideUserId,
    );

    return updated;
  }
}
