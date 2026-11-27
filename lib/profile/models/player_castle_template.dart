import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import 'player_profile.dart';

/// نموذج القالب التكتيكي للقلعة والجيش (PlayerCastleTemplate)
/// يتيح للاعب حفظ إعدادات وتشكيلات القلعة كقوالب واسترجاعها وتعديلها وحذفها،
/// مع عزل تام بالحساب النشط عبر StorageScopeResolver لمنع تداخل القوالب بين المستخدمين.
class PlayerCastleTemplate {
  final String id;
  final String name;
  final String description;
  final String userId;
  final bool isBuiltin;
  final DateTime createdAt;

  // مستويات وتشكيلات القالب
  final int castleLevel;
  final int princeLevel;
  final int gloryLevel;
  final double combatPower;

  // تشكيلات الجيش
  final Map<String, int> infantryTiers;
  final Map<String, int> archersTiers;
  final Map<String, int> cavalryTiers;
  final Map<String, int> chariotsTiers;

  // الخصائص التكتيكية
  final double infantryAttributeAttack;
  final double infantryAttributeDefense;
  final double infantryAttributeHp;
  final double archersAttributeAttack;
  final double archersAttributeDefense;
  final double archersAttributeHp;
  final double cavalryAttributeAttack;
  final double cavalryAttributeDefense;
  final double cavalryAttributeHp;

  // العلاج والتدريب
  final int hospitalWounded;
  final int hospitalCapacity;
  final int trainingCapacity;

  const PlayerCastleTemplate({
    required this.id,
    required this.name,
    this.description = '',
    this.userId = '',
    this.isBuiltin = false,
    required this.createdAt,
    this.castleLevel = 30,
    this.princeLevel = 45,
    this.gloryLevel = 1,
    this.combatPower = 0.0,
    this.infantryTiers = const {},
    this.archersTiers = const {},
    this.cavalryTiers = const {},
    this.chariotsTiers = const {},
    this.infantryAttributeAttack = 0.0,
    this.infantryAttributeDefense = 0.0,
    this.infantryAttributeHp = 0.0,
    this.archersAttributeAttack = 0.0,
    this.archersAttributeDefense = 0.0,
    this.archersAttributeHp = 0.0,
    this.cavalryAttributeAttack = 0.0,
    this.cavalryAttributeDefense = 0.0,
    this.cavalryAttributeHp = 0.0,
    this.hospitalWounded = 0,
    this.hospitalCapacity = 0,
    this.trainingCapacity = 0,
  });

  /// إنشاء قالب مشتق من ملف لاعب فعلي
  factory PlayerCastleTemplate.fromProfile({
    required String id,
    required String name,
    String description = '',
    String userId = '',
    required PlayerProfile profile,
  }) {
    return PlayerCastleTemplate(
      id: id,
      name: name,
      description: description,
      userId: userId,
      isBuiltin: false,
      createdAt: DateTime.now(),
      castleLevel: profile.castleLevel,
      princeLevel: profile.princeLevel,
      gloryLevel: profile.gloryLevel,
      combatPower: profile.combatPower,
      infantryTiers: Map.from(profile.troops.infantryByTier),
      archersTiers: Map.from(profile.troops.archersByTier),
      cavalryTiers: Map.from(profile.troops.cavalryByTier),
      chariotsTiers: Map.from(profile.troops.chariotsByTier),
      infantryAttributeAttack: profile.infantryAttributeAttack,
      infantryAttributeDefense: profile.infantryAttributeDefense,
      infantryAttributeHp: profile.infantryAttributeHp,
      archersAttributeAttack: profile.archersAttributeAttack,
      archersAttributeDefense: profile.archersAttributeDefense,
      archersAttributeHp: profile.archersAttributeHp,
      cavalryAttributeAttack: profile.cavalryAttributeAttack,
      cavalryAttributeDefense: profile.cavalryAttributeDefense,
      cavalryAttributeHp: profile.cavalryAttributeHp,
      hospitalWounded: profile.hospitalWounded,
      hospitalCapacity: profile.hospitalCapacity,
      trainingCapacity: profile.trainingCapacity,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'description': description,
    'user_id': userId,
    'is_builtin': isBuiltin,
    'created_at': createdAt.toIso8601String(),
    'castle_level': castleLevel,
    'prince_level': princeLevel,
    'glory_level': gloryLevel,
    'combat_power': combatPower,
    'infantry_tiers': infantryTiers,
    'archers_tiers': archersTiers,
    'cavalry_tiers': cavalryTiers,
    'chariots_tiers': chariotsTiers,
    'infantry_attribute_attack': infantryAttributeAttack,
    'infantry_attribute_defense': infantryAttributeDefense,
    'infantry_attribute_hp': infantryAttributeHp,
    'archers_attribute_attack': archersAttributeAttack,
    'archers_attribute_defense': archersAttributeDefense,
    'archers_attribute_hp': archersAttributeHp,
    'cavalry_attribute_attack': cavalryAttributeAttack,
    'cavalry_attribute_defense': cavalryAttributeDefense,
    'cavalry_attribute_hp': cavalryAttributeHp,
    'hospital_wounded': hospitalWounded,
    'hospital_capacity': hospitalCapacity,
    'training_capacity': trainingCapacity,
  };

  factory PlayerCastleTemplate.fromMap(Map<String, dynamic> map) {
    Map<String, int> parseTierMap(dynamic m) {
      if (m is Map) {
        return m.map(
          (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
        );
      }
      return const {};
    }

    return PlayerCastleTemplate(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'قالب غير مسمى',
      description: map['description']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? '',
      isBuiltin: (map['is_builtin'] as bool?) ?? false,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      castleLevel: (map['castle_level'] as num?)?.toInt() ?? 30,
      princeLevel: (map['prince_level'] as num?)?.toInt() ?? 45,
      gloryLevel: (map['glory_level'] as num?)?.toInt() ?? 1,
      combatPower: (map['combat_power'] as num?)?.toDouble() ?? 0.0,
      infantryTiers: parseTierMap(map['infantry_tiers']),
      archersTiers: parseTierMap(map['archers_tiers']),
      cavalryTiers: parseTierMap(map['cavalry_tiers']),
      chariotsTiers: parseTierMap(map['chariots_tiers']),
      infantryAttributeAttack:
          (map['infantry_attribute_attack'] as num?)?.toDouble() ?? 0.0,
      infantryAttributeDefense:
          (map['infantry_attribute_defense'] as num?)?.toDouble() ?? 0.0,
      infantryAttributeHp:
          (map['infantry_attribute_hp'] as num?)?.toDouble() ?? 0.0,
      archersAttributeAttack:
          (map['archers_attribute_attack'] as num?)?.toDouble() ?? 0.0,
      archersAttributeDefense:
          (map['archers_attribute_defense'] as num?)?.toDouble() ?? 0.0,
      archersAttributeHp:
          (map['archers_attribute_hp'] as num?)?.toDouble() ?? 0.0,
      cavalryAttributeAttack:
          (map['cavalry_attribute_attack'] as num?)?.toDouble() ?? 0.0,
      cavalryAttributeDefense:
          (map['cavalry_attribute_defense'] as num?)?.toDouble() ?? 0.0,
      cavalryAttributeHp:
          (map['cavalry_attribute_hp'] as num?)?.toDouble() ?? 0.0,
      hospitalWounded: (map['hospital_wounded'] as num?)?.toInt() ?? 0,
      hospitalCapacity: (map['hospital_capacity'] as num?)?.toInt() ?? 0,
      trainingCapacity: (map['training_capacity'] as num?)?.toInt() ?? 0,
    );
  }

  String toJson() => jsonEncode(toMap());
  factory PlayerCastleTemplate.fromJson(String source) =>
      PlayerCastleTemplate.fromMap(jsonDecode(source) as Map<String, dynamic>);

  // القوالب الافتراضية الجاهزة في النظام
  static List<PlayerCastleTemplate> get builtinPresets => [
    PlayerCastleTemplate(
      id: 'preset_c40_offensive',
      name: 'قلعة هجومية متقدمة (المستوى 40)',
      description: 'مستوى 40، أمير 60، مجد 5، جيش مذهب ومدرع وخارق 12 بخصائص قتالية هجومية عالية',
      isBuiltin: true,
      createdAt: DateTime(2026, 1, 1),
      castleLevel: 40,
      princeLevel: 60,
      gloryLevel: 5,
      combatPower: 120000000,
      infantryTiers: {'مذهب': 300000, 'مدرع': 400000, 'خارق 12': 350000, 'خارق 11': 200000},
      archersTiers: {'مذهب': 300000, 'مدرع': 400000, 'خارق 12': 350000, 'خارق 11': 200000},
      cavalryTiers: {'مذهب': 300000, 'مدرع': 400000, 'خارق 12': 350000, 'خارق 11': 200000},
      chariotsTiers: {'مذهب': 300000, 'مدرع': 400000, 'خارق 12': 350000, 'خارق 11': 200000},
      infantryAttributeAttack: 450.0,
      infantryAttributeDefense: 400.0,
      infantryAttributeHp: 380.0,
      archersAttributeAttack: 480.0,
      archersAttributeDefense: 390.0,
      archersAttributeHp: 350.0,
      cavalryAttributeAttack: 520.0,
      cavalryAttributeDefense: 410.0,
      cavalryAttributeHp: 390.0,
      hospitalCapacity: 250000,
      trainingCapacity: 15000,
    ),
    PlayerCastleTemplate(
      id: 'preset_c35_defensive',
      name: 'قلعة دفاعية قياسية (C35 - دعم)',
      description: 'مستوى 35، أمير 50، مجد 2، تشكيلات متوازنة وخصائص دفاعية لمساندة التحالف',
      isBuiltin: true,
      createdAt: DateTime(2026, 1, 1),
      castleLevel: 35,
      princeLevel: 50,
      gloryLevel: 2,
      combatPower: 65000000,
      infantryTiers: {'مذهب': 100000, 'مدرع': 200000, 'خارق 12': 150000, 'خارق 11': 100000},
      archersTiers: {'مذهب': 100000, 'مدرع': 200000, 'خارق 12': 150000, 'خارق 11': 100000},
      cavalryTiers: {'مذهب': 100000, 'مدرع': 200000, 'خارق 12': 150000, 'خارق 11': 100000},
      chariotsTiers: {'مذهب': 100000, 'مدرع': 200000, 'خارق 12': 150000, 'خارق 11': 100000},
      infantryAttributeAttack: 300.0,
      infantryAttributeDefense: 350.0,
      infantryAttributeHp: 320.0,
      archersAttributeAttack: 310.0,
      archersAttributeDefense: 300.0,
      archersAttributeHp: 280.0,
      cavalryAttributeAttack: 320.0,
      cavalryAttributeDefense: 310.0,
      cavalryAttributeHp: 290.0,
      hospitalCapacity: 180000,
      trainingCapacity: 10000,
    ),
  ];

  // إدارة التخزين المحلي للقوالب بحسب المستخدم النشط
  static const String _templateBaseKey = 'castle_custom_templates_v1';

  static Future<List<PlayerCastleTemplate>> getUserTemplates({
    String? userId,
    StorageScopeResolver? scopeResolver,
  }) async {
    final resolver = scopeResolver ?? StorageScopeResolver(
      authService: SupabaseAuthService.instance,
    );
    final prefs = await SharedPreferences.getInstance();
    final raw = await resolver.readScopedString(
      prefs,
      _templateBaseKey,
      overrideUserId: userId,
    );

    final userTemplates = <PlayerCastleTemplate>[];
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List;
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            userTemplates.add(PlayerCastleTemplate.fromMap(item));
          }
        }
      } catch (_) {}
    }

    // الدمج: القوالب الجاهزة أولاً ثم قوالب المستخدم الخاصة
    return [...builtinPresets, ...userTemplates];
  }

  static Future<void> saveUserTemplate(
    PlayerCastleTemplate template, {
    String? userId,
    StorageScopeResolver? scopeResolver,
  }) async {
    final resolver = scopeResolver ?? StorageScopeResolver(
      authService: SupabaseAuthService.instance,
    );
    final prefs = await SharedPreferences.getInstance();
    final all = await getUserTemplates(userId: userId, scopeResolver: resolver);
    final userOnly = all.where((t) => !t.isBuiltin && t.id != template.id).toList();
    userOnly.insert(0, template);

    final encoded = jsonEncode(userOnly.map((t) => t.toMap()).toList());
    await resolver.writeScopedString(
      prefs,
      _templateBaseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  static Future<void> deleteUserTemplate(
    String templateId, {
    String? userId,
    StorageScopeResolver? scopeResolver,
  }) async {
    final resolver = scopeResolver ?? StorageScopeResolver(
      authService: SupabaseAuthService.instance,
    );
    final prefs = await SharedPreferences.getInstance();
    final all = await getUserTemplates(userId: userId, scopeResolver: resolver);
    final userOnly = all.where((t) => !t.isBuiltin && t.id != templateId).toList();

    final encoded = jsonEncode(userOnly.map((t) => t.toMap()).toList());
    await resolver.writeScopedString(
      prefs,
      _templateBaseKey,
      encoded,
      overrideUserId: userId,
    );
  }
}
