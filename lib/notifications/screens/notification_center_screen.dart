import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../features/services/unified_feature_service.dart';
import '../../kingdom/widgets/kingdom_selector_widget.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../theme.dart';
import '../../war/services/war_repository.dart';
import '../models/app_notification_model.dart';
import '../services/notification_service.dart';

/// شاشة مركز الإشعارات والتنبيهات الميدانية [REQ-51]
class NotificationCenterScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final NotificationService? notificationService;
  final PlayerProfileRepository? profileRepository;
  final WarRepository? warRepository;

  const NotificationCenterScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.notificationService,
    this.profileRepository,
    this.warRepository,
  });

  @override
  State<NotificationCenterScreen> createState() =>
      _NotificationCenterScreenState();
}

class _NotificationCenterScreenState extends State<NotificationCenterScreen> {
  late final NotificationService _service;
  late final PlayerProfileRepository _profileRepo;
  late final WarRepository _warRepo;

  List<AppNotification> _notifications = [];
  bool _isLoading = true;
  String _selectedFilter = 'all'; // all, unread, war, shield

  @override
  void initState() {
    super.initState();
    _service = widget.notificationService ?? NotificationService();
    _profileRepo = widget.profileRepository ?? LocalPlayerProfileRepository();
    _warRepo = widget.warRepository ?? LocalWarRepository();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    setState(() => _isLoading = true);
    try {
      final profile = await _profileRepo.getProfile();
      final schedules = await _warRepo.getWarSchedules();
      final items = await _service.getNotifications(
        activeProfile: profile,
        schedules: schedules,
      );
      if (mounted) {
        setState(() {
          _notifications = items;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _markAsRead(String id) async {
    await _service.markAsRead(id);
    await _loadNotifications();
  }

  Future<void> _markAllAsRead() async {
    await _service.markAllAsRead();
    await _loadNotifications();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تحديد كافة الإشعارات كمقروءة'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _dismiss(String id) async {
    await _service.dismissNotification(id);
    await _loadNotifications();
  }

  List<AppNotification> get _filteredNotifications {
    switch (_selectedFilter) {
      case 'unread':
        return _notifications.where((n) => !n.isRead).toList();
      case 'war':
        return _notifications
            .where((n) => n.category == NotificationCategory.war)
            .toList();
      case 'shield':
        return _notifications
            .where((n) => n.category == NotificationCategory.shield)
            .toList();
      default:
        return _notifications;
    }
  }

  String _formatRelativeTime(DateTime timeUtc) {
    final diff = DateTime.now().toUtc().difference(timeUtc);
    if (diff.inSeconds < 60) return 'الآن';
    if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
    return 'منذ ${diff.inDays} يوم';
  }

  IconData _getCategoryIcon(NotificationCategory cat) {
    switch (cat) {
      case NotificationCategory.war:
        return Icons.military_tech_outlined;
      case NotificationCategory.shield:
        return Icons.shield_outlined;
      case NotificationCategory.coordinator:
        return Icons.campaign_outlined;
      case NotificationCategory.system:
        return Icons.info_outline;
    }
  }

  Color _getCategoryColor(NotificationCategory cat) {
    switch (cat) {
      case NotificationCategory.war:
        return Colors.orangeAccent;
      case NotificationCategory.shield:
        return Colors.cyanAccent;
      case NotificationCategory.coordinator:
        return AppColors.primaryGold;
      case NotificationCategory.system:
        return Colors.blueAccent;
    }
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = _notifications.where((n) => !n.isRead).length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.darkBackground,
        appBar: AppBar(
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Flexible(
                child: Text('مركز الإشعارات', overflow: TextOverflow.ellipsis),
              ),
              if (unreadCount > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red.shade700,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$unreadCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
          backgroundColor: AppColors.darkSurface,
          actions: [
            const KingdomSelectorWidget(),
            IconButton(
              key: const Key('mark_all_read_btn'),
              tooltip: 'تحديد الكل كمقروء',
              icon: const Icon(Icons.done_all),
              onPressed: _notifications.isEmpty ? null : _markAllAsRead,
            ),
            IconButton(
              key: const Key('refresh_notifications_btn'),
              tooltip: 'تحديث التنبيهات',
              icon: const Icon(Icons.refresh),
              onPressed: _loadNotifications,
            ),
            IconButton(
              tooltip: widget.isDarkMode ? 'الوضع الفاتح' : 'الوضع الداكن',
              icon: Icon(
                widget.isDarkMode
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
                size: 20,
              ),
              onPressed: widget.onToggleTheme,
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Column(
          children: [
            _buildFiltersBar(unreadCount),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _filteredNotifications.isEmpty
                  ? _buildEmptyState()
                  : _buildNotificationsList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFiltersBar(int unreadCount) {
    final uid = SupabaseAuthService.instance.currentSession.userId;
    final unifiedPendingReqs = uid.isNotEmpty
        ? UnifiedFeatureService.instance.requests
            .where((r) => r.targetUserId == uid && r.status == 'pending')
            .toList()
        : const [];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (unifiedPendingReqs.isNotEmpty)
          Container(
            color: AppColors.lightPrimary.withValues(alpha: 0.1),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              children: unifiedPendingReqs.map((req) {
                final spec = UnifiedFeatureService.instance.getSpec(req.featureKey);
                return Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    title: Text(
                      'طلب صلاحية: ${spec?.displayName ?? req.featureKey}',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      'من: ${req.requesterName} • المستوى: ${req.requestedLevel == "edit" ? "تعديل" : "مشاهدة"}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () async {
                            await UnifiedFeatureService.instance.respondToShareRequest(
                              requestId: req.id,
                              responderUserId: uid,
                              approve: false,
                            );
                            if (mounted) setState(() {});
                          },
                          child: const Text('رفض', style: TextStyle(color: AppColors.statusDanger)),
                        ),
                        ElevatedButton(
                          onPressed: () async {
                            await UnifiedFeatureService.instance.respondToShareRequest(
                              requestId: req.id,
                              responderUserId: uid,
                              approve: true,
                            );
                            if (mounted) setState(() {});
                          },
                          child: const Text('موافقة'),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        Container(
          color: AppColors.darkSurface,
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFilterChip('all', 'الكل (${_notifications.length})'),
                const SizedBox(width: 8),
                _buildFilterChip('unread', 'غير مقروء ($unreadCount)'),
                const SizedBox(width: 8),
                _buildFilterChip('war', 'الحروب'),
                const SizedBox(width: 8),
                _buildFilterChip('shield', 'درع السلام'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String value, String label) {
    final isSelected = _selectedFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => setState(() => _selectedFilter = value),
      selectedColor: AppColors.primaryGold,
      backgroundColor: AppColors.darkSurfaceSubtle,
      labelStyle: TextStyle(
        color: isSelected ? Colors.black : Colors.white70,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        fontSize: 12,
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: const [
          Icon(
            Icons.notifications_off_outlined,
            size: 64,
            color: Colors.white24,
          ),
          SizedBox(height: 16),
          Text(
            'لا توجد تنبيهات حالياً',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 8),
          Text(
            'سيتم إشعارك هنا عند اقتراب مواعيد الحروب أو انتهاء درع السلام أو صدور تعليمات تكتيكية.',
            style: TextStyle(color: Colors.white38, fontSize: 12),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationsList() {
    final items = _filteredNotifications;
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = items[index];
        final catColor = _getCategoryColor(item.category);
        final catIcon = _getCategoryIcon(item.category);

        return Card(
          color: item.isRead
              ? AppColors.darkSurface
              : AppColors.darkSurfaceSubtle,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color: item.isRead
                  ? AppColors.darkBorder
                  : catColor.withValues(alpha: 0.5),
              width: item.isRead ? 1 : 1.5,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              if (!item.isRead) {
                _markAsRead(item.id);
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: catColor.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(catIcon, color: catColor, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: item.isRead
                                      ? FontWeight.normal
                                      : FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            if (!item.isRead)
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: AppColors.primaryGold,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.message,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _formatRelativeTime(item.createdAt),
                              style: const TextStyle(
                                color: Colors.white38,
                                fontSize: 11,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.close,
                                size: 16,
                                color: Colors.white38,
                              ),
                              tooltip: 'مسح التنبيه',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () => _dismiss(item.id),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
