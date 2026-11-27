import 'package:flutter_test/flutter_test.dart';

import 'package:intiqam_flutter/war/services/war_event_stream_service.dart';

void main() {
  group('REQ-52: WarEventStreamService Live Broadcast Tests', () {
    late WarEventStreamService service;

    setUp(() {
      service = WarEventStreamService();
    });

    test('1. Emits local war events and receives them on the stream', () async {
      final event = WarLiveEvent(
        id: 'ev_1',
        warId: 'war_10',
        kingdomId: '1001',
        eventType: WarLiveEventType.snapshotRecorded,
        summary: 'تم تسجيل لقطة جديدة للقلعة',
        timestampUtc: DateTime.now().toUtc(),
      );

      final expectation = expectLater(
        service.eventStream,
        emits(
          predicate<WarLiveEvent>((e) => e.id == 'ev_1' && e.warId == 'war_10'),
        ),
      );

      service.emitLocalEvent(event);
      await expectation;
    });

    test('2. Filters events by kingdom ID accurately', () async {
      final eventKd1 = WarLiveEvent(
        id: 'ev_kd1',
        warId: 'war_kd1',
        kingdomId: '1001',
        eventType: WarLiveEventType.intervalOpened,
        summary: 'فتح فترة إدخال مملكة 1001',
        timestampUtc: DateTime.now().toUtc(),
      );

      final eventKd2 = WarLiveEvent(
        id: 'ev_kd2',
        warId: 'war_kd2',
        kingdomId: '2002',
        eventType: WarLiveEventType.intervalOpened,
        summary: 'فتح فترة إدخال مملكة 2002',
        timestampUtc: DateTime.now().toUtc(),
      );

      final receivedList = <WarLiveEvent>[];
      final subscription = service
          .kingdomEvents('1001')
          .listen(receivedList.add);

      service.emitLocalEvent(eventKd1);
      service.emitLocalEvent(eventKd2);

      await Future.delayed(const Duration(milliseconds: 10));
      await subscription.cancel();

      expect(receivedList.length, equals(1));
      expect(receivedList.first.kingdomId, equals('1001'));
      expect(receivedList.first.id, equals('ev_kd1'));
    });

    test('3. Connect and disconnect realtime channel lifecycle', () async {
      expect(service.isRealtimeConnected, isFalse);
      await service.connectRealtimeChannel('1001');
      expect(service.isRealtimeConnected, isTrue);
      expect(service.connectedKingdomId, equals('1001'));

      await service.disconnectRealtimeChannel();
      expect(service.isRealtimeConnected, isFalse);
      expect(service.connectedKingdomId, isNull);
    });
  });
}
