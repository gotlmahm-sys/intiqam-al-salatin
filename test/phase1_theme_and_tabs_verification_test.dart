import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/theme.dart';

void main() {
  group('Phase 1 OD-03 Visual Identity & Theme', () {
    test('AppColors matches mandatory Compact UI palette', () {
      expect(AppColors.lightPrimary, const Color(0xFF1746A2));
      expect(AppColors.lightPrimaryActive, const Color(0xFF145DE0));
      expect(AppColors.lightBackground, const Color(0xFFF5F6F9));
      expect(AppColors.lightSurface, const Color(0xFFFFFFFF));
      expect(AppColors.lightSurfaceSubtle, const Color(0xFFF1F3F7));
      expect(AppColors.lightTextPrimary, const Color(0xFF172033));
      expect(AppColors.lightTextSecondary, const Color(0xFF52607A));
    });

    test('AppTheme uses IBM Plex Sans Arabic and tabularFigures', () {
      expect(AppTheme.fontFamily, 'IBM Plex Sans Arabic');
      final light = AppTheme.lightTheme;
      expect(light.scaffoldBackgroundColor, const Color(0xFFF5F6F9));
      expect(light.colorScheme.primary, const Color(0xFF1746A2));
      expect(
        light.textTheme.bodyMedium?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      expect(
        light.textTheme.bodyLarge?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });
  });
}
