import 'dart:async';

/// أنواع أحداث البث المباشر لمعارك وحروب المملكة [REQ-52]
enum WarLiveEventType {
  warCreated,
  warStatusChanged,
  intervalOpened,
  snapshotRecorded,
  consumptionSettled,
  opponentMarchDispatched,
  coordinatorInstructionUpdated,
}

/// نموذج حدث البث المباشر
class WarLiveEvent {
  final String id;
  final String warId;
  final String kingdomId;
  final WarLiveEventType eventType;
  final String summary;
  final DateTime timestampUtc;
  final Map<String, dynamic> payload;

  const WarLiveEvent({
    required this.id,
    required this.warId,
    required this.kingdomId,
    required this.eventType,
    required this.summary,
    required this.timestampUtc,
    this.payload = const {},
  });
}

/// خدمة البث المباشر الموحدة لأحداث الحرب [REQ-52]
/// تفصل مصدر البيانات بين البث المحلي الفوري وقناة Supabase Realtime السحابية
/// دون إنشاء نظام موازٍ ودون المساس بالإنتاج
class WarEventStreamService {
  static final WarEventStreamService _instance =
      WarEventStreamService._internal();
  final StreamController<WarLiveEvent> _eventController =
      StreamController<WarLiveEvent>.broadcast();

  bool _isRealtimeConnected = false;
  String? _connectedKingdomId;

  WarEventStreamService._internal();

  factory WarEventStreamService() => _instance;

  static WarEventStreamService get instance => _instance;

  /// دفق كافة أحداث البث المباشر
  Stream<WarLiveEvent> get eventStream => _eventController.stream;

  /// دفق الأحداث المفلترة لمملكة محددة
  Stream<WarLiveEvent> kingdomEvents(String kingdomId) {
    return _eventController.stream.where((e) => e.kingdomId == kingdomId);
  }

  /// دفق الأحداث المفلترة لمعركة محددة
  Stream<WarLiveEvent> warEvents(String warId) {
    return _eventController.stream.where((e) => e.warId == warId);
  }

  bool get isRealtimeConnected => _isRealtimeConnected;
  String? get connectedKingdomId => _connectedKingdomId;

  /// بث حدث حرب محلياً فور وقوعه (تحديث فوري دون تأخير)
  void emitLocalEvent(WarLiveEvent event) {
    if (!_eventController.isClosed) {
      _eventController.add(event);
    }
  }

  /// تهيئة اتصال بقناة Supabase Realtime (واجهة سحابية جاهزة بانتظار المفاتيح السحابية)
  Future<void> connectRealtimeChannel(String kingdomId) async {
    _connectedKingdomId = kingdomId;
    // ملاحظة تقنية: يتطلب التفعيل السحابي اشتراكاً نشطاً في Supabase Client Realtime Channel
    // يتم التفعيل عند المصادقة الصريحة لضمان عدم استهلاك اتصالات وهمية
    _isRealtimeConnected = true;
  }

  /// قطع الاتصال بالقناة السحابية
  Future<void> disconnectRealtimeChannel() async {
    _isRealtimeConnected = false;
    _connectedKingdomId = null;
  }

  void dispose() {
    _eventController.close();
  }
}
