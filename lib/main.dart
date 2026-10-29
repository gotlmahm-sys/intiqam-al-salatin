import 'dart:convert';

import 'package:device_preview/device_preview.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth/widgets/auth_gate.dart';
import 'core/preview/app_device_preview.dart';
import 'core/services/supabase_service.dart';
import 'theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await SupabaseService.initialize();
  } catch (e) {
    debugPrint('⚠️ [main] SupabaseService initialization error: $e');
  }

  final prefs = await SharedPreferences.getInstance();
  final isDark = prefs.getBool('app_theme_is_dark') ?? true;
  runApp(
    DevicePreview(
      enabled: kIsWeb && !kReleaseMode,
      devices: AppDevicePreview.supportedDevices,
      defaultDevice: AppDevicePreview.iPhone17ProMax,
      builder: (context) => IntiqamApp(initialIsDark: isDark),
    ),
  );
}

class IntiqamApp extends StatefulWidget {
  final bool initialIsDark;
  final Widget? home;

  const IntiqamApp({
    super.key,
    this.initialIsDark = true,
    this.home,
  });

  @override
  State<IntiqamApp> createState() => _IntiqamAppState();
}

class _IntiqamAppState extends State<IntiqamApp> {
  late ThemeMode _themeMode;
  double _textScale = 1.0;

  @override
  void initState() {
    super.initState();
    _themeMode = widget.initialIsDark ? ThemeMode.dark : ThemeMode.light;
    _loadTextScale();
  }

  Future<void> _loadTextScale() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('intiqam_calc_display_settings');
    if (raw != null) {
      try {
        final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        if (map['text_scale_factor'] is num) {
          setState(() {
            _textScale = (map['text_scale_factor'] as num).toDouble();
          });
        }
      } catch (_) {}
    }
  }

  Future<void> _toggleTheme() async {
    final newMode = _themeMode == ThemeMode.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    setState(() {
      _themeMode = newMode;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('app_theme_is_dark', newMode == ThemeMode.dark);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'انتقام السلاطين',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: _themeMode,
      // تفعيل RTL واللغة العربية على كامل مستوى التطبيق مع دعم محاكي الأجهزة
      locale: DevicePreview.locale(context) ?? const Locale('ar', 'SA'),
      builder: (context, child) {
        final inner = MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(_textScale)),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
        );
        return DevicePreview.appBuilder(context, inner);
      },
      home: widget.home ??
          AuthGate(
            onToggleTheme: _toggleTheme,
            isDarkMode: _themeMode == ThemeMode.dark,
          ),
    );
  }
}

