import '../../core/config/supabase_config.dart';
import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/services/supabase_service.dart';
import '../../features/services/unified_feature_service.dart';
import '../../profile/models/player_profile.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../rbac/models/rbac_models.dart';

enum ProtectionItemType { peaceShield, antiSpy }

enum ProtectionStatus { active, expired, notEntered, hidden }

class KingdomProtectionRankEntry {
  final String userId;
  final String displayName;
  final int kingdomNumber;
  final ProtectionItemType itemType;
  final DateTime? expiresAtUtc;
  final ProtectionStatus status;
  final bool isLiveBackend;
  final DateTime? updatedAtUtc;

  const KingdomProtectionRankEntry({
    required this.userId,
    required this.displayName,
    required this.kingdomNumber,
    required this.itemType,
    required this.expiresAtUtc,
    required this.status,
    required this.isLiveBackend,
    this.updatedAtUtc,
  });

  Duration? remainingAt(DateTime nowUtc) {
    if (status != ProtectionStatus.active || expiresAtUtc == null) return null;
    final diff = expiresAtUtc!.difference(nowUtc.toUtc());
    return diff.isNegative ? Duration.zero : diff;
  }

  String get statusLabel {
    switch (status) {
      case ProtectionStatus.active:
        return 'نشط';
      case ProtectionStatus.expired:
        return 'منتهي';
      case ProtectionStatus.notEntered:
        return 'غير مدخل';
      case ProtectionStatus.hidden:
        return 'محجوب';
    }
  }
}

/// خدمة الربط الحي لترتيب درع الحماية ومضاد التجسس لجميع أعضاء المملكة (المرحلة الرابعة).
/// - تقرأ من Backend (جدول player_castles) عند توفر الاتصال.
/// - تحترم عزل Owner (D-05) وخصوصية اللاعب وموافقات الصلاحيات.
/// - تميّز صراحة بين "غير مدخل" (null) و"منتهي" و"محجوب".
/// - لا تعرض البيانات المحلية على أنها بيانات حية (isLiveBackend = false).
class KingdomProtectionRankingService {
  KingdomProtectionRankingService({
    PlayerProfileRepository? localProfileRepo,
    UnifiedFeatureService? featureService,
  }) : _localProfileRepo = localProfileRepo ?? LocalPlayerProfileRepository(),
       _featureService = featureService ?? UnifiedFeatureService.instance;

  final PlayerProfileRepository _localProfileRepo;
  final UnifiedFeatureService _featureService;

  /// جلب وترتيب درع الحماية أو مضاد التجسس لأعضاء المملكة
  Future<List<KingdomProtectionRankEntry>> fetchRanking({
    required String viewerUserId,
    required AppRole viewerRole,
    required int kingdomNumber,
    String? kingdomId,
    required ProtectionItemType itemType,
    DateTime? nowUtc,
    List<PlayerProfile>? offlineProfilesOverride,
  }) async {
    final now = (nowUtc ?? DateTime.now()).toUtc();

    // عزل Owner عن بيانات قلاع اللاعبين الخاصة (D-05 & Phase 2 RLS)
    if (viewerRole == AppRole.owner) {
      throw UnauthorizedOperationException(
        operation: 'view_kingdom_protection_ranking',
        message: 'حساب المالك معزول عن بيانات الدروع ومضاد التجسس الخاصة بالقلاع.',
      );
    }

    // التحقق من الصلاحية الدنيا للعرض
    final isManager =
        viewerRole == AppRole.coordinator ||
        viewerRole == AppRole.kingdomOwner ||
        viewerRole == AppRole.assistantCoordinator;

    if (SupabaseConfig.isConfigured &&
        SupabaseService.client != null &&
        kingdomId != null &&
        kingdomId.isNotEmpty &&
        offlineProfilesOverride == null) {
      return _fetchFromBackend(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        isManager: isManager,
        kingdomNumber: kingdomNumber,
        kingdomId: kingdomId,
        itemType: itemType,
        nowUtc: now,
      );
    }

    // في الوضع المحلي / الاختبار: لا نختلق بيانات حية؛ نوسمها isLiveBackend: false
    final profiles =
        offlineProfilesOverride ??
        [await _localProfileRepo.getProfile(kingdomNumber: kingdomNumber)];

    return buildSortedEntries(
      profiles: profiles,
      viewerUserId: viewerUserId,
      viewerRole: viewerRole,
      isManager: isManager,
      kingdomNumber: kingdomNumber,
      itemType: itemType,
      nowUtc: now,
      isLiveBackend: false,
    );
  }

  Future<List<KingdomProtectionRankEntry>> _fetchFromBackend({
    required String viewerUserId,
    required AppRole viewerRole,
    required bool isManager,
    required int kingdomNumber,
    required String kingdomId,
    required ProtectionItemType itemType,
    required DateTime nowUtc,
  }) async {
    final client = SupabaseService.client!;
    final rows = await client
        .from('player_castles')
        .select(
          'user_id, kingdom_id, castle_name, is_privacy_enabled, '
          'peace_shield_expires_at, anti_spy_expires_at, updated_at',
        )
        .eq('kingdom_id', kingdomId)
        .limit(300);

    final list = List<Map<String, dynamic>>.from(rows);
    final entries = <KingdomProtectionRankEntry>[];

    for (final row in list) {
      final ownerId = row['user_id']?.toString() ?? '';
      if (ownerId.isEmpty) continue;
      final castleName = row['castle_name']?.toString().trim();
      final displayName = (castleName != null && castleName.isNotEmpty)
          ? castleName
          : ownerId;
      final isPrivacyEnabled = (row['is_privacy_enabled'] as bool?) ?? true;

      final canSee = _canViewerSeePlayer(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        isManager: isManager,
        ownerUserId: ownerId,
        isPrivacyEnabled: isPrivacyEnabled,
        kingdomNumber: kingdomNumber,
        itemType: itemType,
        nowUtc: nowUtc,
      );

      if (!canSee) {
        entries.add(
          KingdomProtectionRankEntry(
            userId: ownerId,
            displayName: displayName,
            kingdomNumber: kingdomNumber,
            itemType: itemType,
            expiresAtUtc: null,
            status: ProtectionStatus.hidden,
            isLiveBackend: true,
          ),
        );
        continue;
      }

      final rawCol = itemType == ProtectionItemType.peaceShield
          ? row['peace_shield_expires_at']
          : row['anti_spy_expires_at'];
      final expiresAt = rawCol != null
          ? DateTime.tryParse(rawCol.toString())?.toUtc()
          : null;
      final updatedAt = row['updated_at'] != null
          ? DateTime.tryParse(row['updated_at'].toString())?.toUtc()
          : null;

      entries.add(
        _buildEntryFromExpiry(
          userId: ownerId,
          displayName: displayName,
          kingdomNumber: kingdomNumber,
          itemType: itemType,
          expiresAtUtc: expiresAt,
          updatedAtUtc: updatedAt,
          nowUtc: nowUtc,
          isLiveBackend: true,
        ),
      );
    }

    return _sortEntries(entries);
  }

  /// بناء وترتيب القائمة من نماذج PlayerProfile (مفيدة أيضاً للاختبارات المباشرة)
  List<KingdomProtectionRankEntry> buildSortedEntries({
    required List<PlayerProfile> profiles,
    required String viewerUserId,
    required AppRole viewerRole,
    required bool isManager,
    required int kingdomNumber,
    required ProtectionItemType itemType,
    required DateTime nowUtc,
    required bool isLiveBackend,
  }) {
    final entries = <KingdomProtectionRankEntry>[];

    for (final p in profiles) {
      if (p.kingdomNumber != kingdomNumber) continue;
      final ownerId = p.playerUid.isNotEmpty ? p.playerUid : p.playerName;
      final displayName = p.playerName.trim().isNotEmpty
          ? p.playerName.trim()
          : ownerId;

      final canSee = _canViewerSeePlayer(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        isManager: isManager,
        ownerUserId: ownerId,
        isPrivacyEnabled: p.isPrivacyEnabled,
        kingdomNumber: kingdomNumber,
        itemType: itemType,
        nowUtc: nowUtc,
      );

      if (!canSee) {
        entries.add(
          KingdomProtectionRankEntry(
            userId: ownerId,
            displayName: displayName,
            kingdomNumber: kingdomNumber,
            itemType: itemType,
            expiresAtUtc: null,
            status: ProtectionStatus.hidden,
            isLiveBackend: isLiveBackend,
          ),
        );
        continue;
      }

      final expiresAt = itemType == ProtectionItemType.peaceShield
          ? p.peaceShieldExpiresAt?.toUtc()
          : p.antiSpyExpiresAt?.toUtc();

      entries.add(
        _buildEntryFromExpiry(
          userId: ownerId,
          displayName: displayName,
          kingdomNumber: kingdomNumber,
          itemType: itemType,
          expiresAtUtc: expiresAt,
          updatedAtUtc: p.updatedAt.toUtc(),
          nowUtc: nowUtc,
          isLiveBackend: isLiveBackend,
        ),
      );
    }

    return _sortEntries(entries);
  }

  bool _canViewerSeePlayer({
    required String viewerUserId,
    required AppRole viewerRole,
    required bool isManager,
    required String ownerUserId,
    required bool isPrivacyEnabled,
    required int kingdomNumber,
    required ProtectionItemType itemType,
    required DateTime nowUtc,
  }) {
    if (viewerRole == AppRole.owner) return false;
    if (viewerUserId == ownerUserId) return true;

    // إذا فعّل اللاعب الخصوصية، يجب وجود موافقة صريحة في UnifiedFeatureService
    if (isPrivacyEnabled) {
      final featureKey = itemType == ProtectionItemType.peaceShield
          ? 'peace_shield'
          : 'anti_spy';
      final access = _featureService.resolveAccess(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        viewerKingdomNumber: kingdomNumber,
        ownerUserId: ownerUserId,
        ownerKingdomNumber: kingdomNumber,
        featureKey: featureKey,
        nowUtc: nowUtc,
      );
      return access.canView;
    }

    // إذا أطفأ اللاعب الخصوصية، يراه مديرو المملكة أو أعضاء المملكة المصرح لهم
    return isManager || viewerRole == AppRole.player;
  }

  KingdomProtectionRankEntry _buildEntryFromExpiry({
    required String userId,
    required String displayName,
    required int kingdomNumber,
    required ProtectionItemType itemType,
    required DateTime? expiresAtUtc,
    required DateTime? updatedAtUtc,
    required DateTime nowUtc,
    required bool isLiveBackend,
  }) {
    final ProtectionStatus status;
    if (expiresAtUtc == null) {
      status = ProtectionStatus.notEntered;
    } else if (expiresAtUtc.isAfter(nowUtc)) {
      status = ProtectionStatus.active;
    } else {
      status = ProtectionStatus.expired;
    }

    return KingdomProtectionRankEntry(
      userId: userId,
      displayName: displayName,
      kingdomNumber: kingdomNumber,
      itemType: itemType,
      expiresAtUtc: expiresAtUtc,
      status: status,
      isLiveBackend: isLiveBackend,
      updatedAtUtc: updatedAtUtc,
    );
  }

  List<KingdomProtectionRankEntry> _sortEntries(
    List<KingdomProtectionRankEntry> entries,
  ) {
    final sorted = List<KingdomProtectionRankEntry>.from(entries);
    sorted.sort((a, b) {
      final rankA = _statusSortWeight(a.status);
      final rankB = _statusSortWeight(b.status);
      if (rankA != rankB) return rankA.compareTo(rankB);

      if (a.status == ProtectionStatus.active &&
          b.status == ProtectionStatus.active) {
        return a.expiresAtUtc!.compareTo(b.expiresAtUtc!); // الأقرب انتهاءً أولاً
      }
      if (a.status == ProtectionStatus.expired &&
          b.status == ProtectionStatus.expired) {
        return b.expiresAtUtc!.compareTo(a.expiresAtUtc!); // الأحدث انتهاءً أولاً
      }
      return a.displayName.compareTo(b.displayName);
    });
    return sorted;
  }

  int _statusSortWeight(ProtectionStatus s) {
    switch (s) {
      case ProtectionStatus.active:
        return 0;
      case ProtectionStatus.expired:
        return 1;
      case ProtectionStatus.notEntered:
        return 2;
      case ProtectionStatus.hidden:
        return 3;
    }
  }
}
