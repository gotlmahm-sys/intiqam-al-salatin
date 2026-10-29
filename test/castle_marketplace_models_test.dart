import 'package:flutter_test/flutter_test.dart';

import 'package:intiqam_flutter/marketplace/models/castle_listing_model.dart';

void main() {
  group('REQ-57: Castle Marketplace Models and Escrow Safety Guard Tests', () {
    test('1. Serializes and deserializes CastleListing correctly', () {
      final listing = CastleListing(
        id: 'c_101',
        sellerUserId: 'seller_alpha',
        kingdomNumber: 1001,
        castleLevel: 35,
        totalTroopPower: 50000000,
        askingPriceUsd: 250.0,
        titleArabic: 'قلعة هيبة الملوك',
        descriptionArabic: 'قلعة كاملة العتاد والموارد',
        status: ListingStatus.published,
        createdAt: DateTime.utc(2026, 10, 20),
      );

      final map = listing.toMap();
      final fromMap = CastleListing.fromMap(map);

      expect(fromMap.id, equals('c_101'));
      expect(fromMap.sellerUserId, equals('seller_alpha'));
      expect(fromMap.castleLevel, equals(35));
      expect(fromMap.totalTroopPower, equals(50000000));
      expect(fromMap.askingPriceUsd, equals(250.0));
      expect(fromMap.status, equals(ListingStatus.published));
      expect(fromMap.isServerVerified, isFalse);
      expect(fromMap.canExecuteOwnershipTransfer, isFalse);
    });

    test('2. Safety Guard: Denies ownership transfer if not server-verified (Client-side protection)', () {
      // In escrow, but isServerVerified is false
      final clientAttempt = CastleListing(
        id: 'c_102',
        sellerUserId: 'seller_beta',
        kingdomNumber: 1001,
        castleLevel: 38,
        totalTroopPower: 80000000,
        askingPriceUsd: 500.0,
        titleArabic: 'قلعة الفارس',
        descriptionArabic: '',
        status: ListingStatus.inEscrow,
        verificationStatus: PaymentVerificationStatus.pendingEscrow,
        isServerVerified: false,
        createdAt: DateTime.utc(2026, 10, 21),
      );

      expect(clientAttempt.canExecuteOwnershipTransfer, isFalse);
    });

    test('3. Safety Guard: Allows transfer execution only upon authoritative server verification', () {
      final serverVerified = CastleListing(
        id: 'c_103',
        sellerUserId: 'seller_gamma',
        kingdomNumber: 1001,
        castleLevel: 40,
        totalTroopPower: 120000000,
        askingPriceUsd: 1200.0,
        titleArabic: 'قلعة النخبة الملكية',
        descriptionArabic: '',
        status: ListingStatus.inEscrow,
        verificationStatus: PaymentVerificationStatus.verifiedByServer,
        isServerVerified: true,
        escrowTransactionId: 'txn_stripe_escrow_9921',
        createdAt: DateTime.utc(2026, 10, 22),
      );

      expect(serverVerified.canExecuteOwnershipTransfer, isTrue);
    });
  });
}
