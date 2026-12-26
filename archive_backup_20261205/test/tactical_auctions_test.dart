import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/auctions/models/auction_models.dart';
import 'package:intiqam_flutter/auctions/services/auction_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('REQ-56: Tactical Auctions Unit Tests', () {
    late TacticalAuctionService auctionService;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      auctionService = TacticalAuctionService(
        scopedUserId: 'user_coordinator_1',
      );
    });

    test('1. Validates starting parameters upon auction creation', () async {
      // Rejects 0 or negative starting bid
      expect(
        () => auctionService.createAuction(
          kingdomId: '1001',
          warId: 'war_1',
          titleArabic: 'مزاد صولجان المعركة',
          descriptionArabic: 'تعزيز تكتيكي',
          startingBidCoins: 0,
          duration: const Duration(hours: 2),
        ),
        throwsA(isA<AuctionValidationException>()),
      );

      // Successfully creates valid auction
      final auction = await auctionService.createAuction(
        kingdomId: '1001',
        warId: 'war_1',
        titleArabic: 'مزاد صولجان المعركة',
        descriptionArabic: 'تعزيز تكتيكي',
        startingBidCoins: 500.0,
        minimumBidIncrement: 50.0,
        duration: const Duration(hours: 2),
      );

      expect(auction.id, isNotEmpty);
      expect(auction.startingBidCoins, equals(500.0));
      expect(auction.nextMinimumBid, equals(500.0));
      expect(auction.status, equals(AuctionStatus.active));
    });

    test(
      '2. Enforces minimum bid increment and records bids sequentially',
      () async {
        final auction = await auctionService.createAuction(
          kingdomId: '1001',
          warId: 'war_1',
          titleArabic: 'درع الصمود',
          descriptionArabic: 'دفاع إضافي',
          startingBidCoins: 1000.0,
          minimumBidIncrement: 100.0,
          duration: const Duration(hours: 1),
        );

        // Player 1 bids 1000 (valid first bid)
        final afterBid1 = await auctionService.placeBid(
          kingdomId: '1001',
          auctionId: auction.id,
          bidderUserId: 'p1_id',
          bidderDisplayName: 'صقر قريش',
          amountCoins: 1000.0,
        );
        expect(afterBid1.currentHighestBidCoins, equals(1000.0));
        expect(afterBid1.highestBidderUserId, equals('p1_id'));
        expect(afterBid1.nextMinimumBid, equals(1100.0)); // 1000 + 100

        // Player 2 attempts to bid 1050 (less than 1100) -> should fail
        expect(
          () => auctionService.placeBid(
            kingdomId: '1001',
            auctionId: auction.id,
            bidderUserId: 'p2_id',
            bidderDisplayName: 'فارس الظلام',
            amountCoins: 1050.0,
          ),
          throwsA(
            isA<AuctionValidationException>().having(
              (e) => e.messageArabic,
              'message',
              contains('أقل من الحد الأدنى المقبول'),
            ),
          ),
        );

        // Player 2 bids 1200 (valid)
        final afterBid2 = await auctionService.placeBid(
          kingdomId: '1001',
          auctionId: auction.id,
          bidderUserId: 'p2_id',
          bidderDisplayName: 'فارس الظلام',
          amountCoins: 1200.0,
        );
        expect(afterBid2.currentHighestBidCoins, equals(1200.0));
        expect(afterBid2.highestBidderUserId, equals('p2_id'));
      },
    );

    test('3. Rejects bids on expired auctions', () async {
      final auction = await auctionService.createAuction(
        kingdomId: '1001',
        warId: 'war_1',
        titleArabic: 'سيف البرق',
        descriptionArabic: 'مضاعفة الهجوم',
        startingBidCoins: 500.0,
        duration: const Duration(minutes: 10),
      );

      final expiredTime = DateTime.now().toUtc().add(
        const Duration(minutes: 15),
      );

      expect(
        () => auctionService.placeBid(
          kingdomId: '1001',
          auctionId: auction.id,
          bidderUserId: 'p1_id',
          bidderDisplayName: 'الأسد',
          amountCoins: 600.0,
          testCurrentTime: expiredTime,
        ),
        throwsA(
          isA<AuctionValidationException>().having(
            (e) => e.messageArabic,
            'message',
            contains('منتهٍ أو مغلق'),
          ),
        ),
      );
    });

    test(
      '4. Closing an auction finalizes status to closed with winner',
      () async {
        final auction = await auctionService.createAuction(
          kingdomId: '1001',
          warId: 'war_1',
          titleArabic: 'تاج النصر',
          descriptionArabic: 'شرف تكتيكي',
          startingBidCoins: 2000.0,
          duration: const Duration(hours: 1),
        );

        await auctionService.placeBid(
          kingdomId: '1001',
          auctionId: auction.id,
          bidderUserId: 'winner_1',
          bidderDisplayName: 'الفاتح',
          amountCoins: 2500.0,
        );

        final closed = await auctionService.closeAuction(
          kingdomId: '1001',
          auctionId: auction.id,
        );

        expect(closed.status, equals(AuctionStatus.closed));
        expect(closed.highestBidderUserId, equals('winner_1'));
        expect(closed.currentHighestBidCoins, equals(2500.0));
      },
    );

    test('5. Kingdom Scoping: Auctions in Kingdom 1001 are isolated from Kingdom 1002', () async {
      await auctionService.createAuction(
        kingdomId: '1001',
        warId: 'war_1',
        titleArabic: 'راية 1001',
        descriptionArabic: '',
        startingBidCoins: 100.0,
        duration: const Duration(hours: 1),
      );

      final list1001 = await auctionService.getAuctions(kingdomId: '1001');
      final list1002 = await auctionService.getAuctions(kingdomId: '1002');

      expect(list1001.length, equals(1));
      expect(list1002.length, equals(0));
    });
  });
}
