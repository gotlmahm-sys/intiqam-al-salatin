import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../services/data_request_repository.dart';
import '../widgets/coordinator_data_requests_panel.dart';

/// شاشة طلبات البيانات الميدانية للمنسق
class CoordinatorDataRequestsScreen extends StatelessWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final int? overrideKingdomNumber;
  final DataRequestRepository? repository;

  const CoordinatorDataRequestsScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.overrideKingdomNumber,
    this.repository,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveKingdom =
        overrideKingdomNumber ??
        ActiveKingdomService.instance.activeKingdomNumber ??
        1205;
    final session = SupabaseAuthService.instance.currentSession;
    final coordName = session.email.isNotEmpty
        ? session.email.split('@').first
        : 'المنسق';

    return Scaffold(
      appBar: AppBar(
        title: Text('طلبات البيانات الميدانية — مملكة $effectiveKingdom'),
        actions: [
          IconButton(
            tooltip: isDarkMode ? 'الوضع الفاتح' : 'الوضع الداكن',
            icon: Icon(
              isDarkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              size: 20,
            ),
            onPressed: onToggleTheme,
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: CoordinatorDataRequestsPanel(
          kingdomNumber: effectiveKingdom,
          coordinatorId: session.userId,
          coordinatorName: coordName,
          repository: repository,
        ),
      ),
    );
  }
}
