import 'package:device_preview/device_preview.dart';
import 'package:flutter/foundation.dart';

/// تكوين أجهزة المعاينة المخصصة
class AppDevicePreview {
  static final DeviceInfo iPhone17ProMax = Devices.ios.iPhone16ProMax.copyWith(
    name: 'iPhone 17 Pro Max',
    identifier: const DeviceIdentifier(
      TargetPlatform.iOS,
      DeviceType.phone,
      'iphone_17_pro_max',
    ),
  );

  static final DeviceInfo samsungS24Ultra = Devices
      .android
      .samsungGalaxyNote20Ultra
      .copyWith(
        name: 'Samsung Galaxy S24 Ultra',
        identifier: const DeviceIdentifier(
          TargetPlatform.android,
          DeviceType.phone,
          'samsung_s24_ultra',
        ),
      );

  static final DeviceInfo xiaomiRedmiNote12 = Devices.android.samsungGalaxyA50
      .copyWith(
        name: 'Xiaomi Redmi Note 12',
        identifier: const DeviceIdentifier(
          TargetPlatform.android,
          DeviceType.phone,
          'xiaomi_redmi_note_12',
        ),
      );

  /// قائمة الأجهزة المتاحة للاختيار المباشر
  static List<DeviceInfo> get supportedDevices => [
    iPhone17ProMax,
    samsungS24Ultra,
    xiaomiRedmiNote12,
    Devices.ios.iPhone16ProMax,
    Devices.ios.iPhone15Pro,
    Devices.android.googlePixel9ProXL,
    Devices.android.samsungGalaxyS25,
    Devices.ios.iPadPro11Inches,
  ];
}
