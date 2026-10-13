import 'dart:async';

/// واجهة تجريد لمراقبة حالة الاتصال بالشبكة (Network Connectivity Monitor Pattern)
abstract class NetworkConnectivityMonitor {
  /// تدفق أحداث تغير حالة الاتصال (true = متصل، false = غير متصل)
  Stream<bool> get onConnectivityChanged;

  /// فحص الحالة الراهنة للاتصال
  bool get isConnected;

  /// تحرير الموارد وإغلاق التدفق
  void dispose();
}

/// تنفيذ افتراضي ومرن لمراقبة الاتصال يدعم المحاكاة والتحكم البرمجي
class SimpleNetworkConnectivityMonitor implements NetworkConnectivityMonitor {
  bool _isConnected;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  SimpleNetworkConnectivityMonitor({bool initialConnected = true})
      : _isConnected = initialConnected;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  @override
  bool get isConnected => _isConnected;

  /// تغيير حالة الاتصال برمجياً وإشعار المستمعين
  void setConnected(bool connected) {
    if (_isConnected != connected) {
      _isConnected = connected;
      if (!_controller.isClosed) {
        _controller.add(connected);
      }
    }
  }

  @override
  void dispose() {
    _controller.close();
  }
}
