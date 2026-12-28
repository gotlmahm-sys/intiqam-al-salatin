import 'package:flutter/material.dart';

import '../../core/config/demo_mode_config.dart';
import '../../core/services/demo_data_seed_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';

/// شاشة الدخول التجريبي واختيار الأدوار الخمسة في وضع المعاينة (Demo Mode)
/// - مخصصة لتجربة الحسابات الخمسة والواجهات محلياً دون اتصال بقاعدة Live.
/// - ليست حماية أمنية حقيقية؛ بيانات المعاينة عامة واصطناعية.
class DemoRoleSelectorScreen extends StatefulWidget {
  final ValueChanged<int>? onPlayer;
  final ValueChanged<AppRole> onSelectRole;
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const DemoRoleSelectorScreen({
    super.key,
    required this.onSelectRole,
    this.onPlayer,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  static const List<
    ({AppRole role, String title, String subtitle, IconData icon})
  >
  demoRoles = [
    (
      role: AppRole.owner,
      title: 'Owner (مالك النظام)',
      subtitle: 'لوحة الرقابة العامة، الممالك والتراخيص، سجل التدقيق (معزول عن مخزون اللاعبين)',
      icon: Icons.admin_panel_settings_outlined,
    ),
    (
      role: AppRole.kingdomOwner,
      title: 'Kingdom Owner (قائد المملكة)',
      subtitle: 'إدارة المملكة، الأعضاء، طلبات الانضمام، وتعيين المنسقين',
      icon: Icons.castle_outlined,
    ),
    (
      role: AppRole.coordinator,
      title: 'Coordinator (المنسق)',
      subtitle: 'مساحة عمل المنسق، الحروب، الجداول، المجموعات، والمراجعات (كمبيوتر وهاتف)',
      icon: Icons.shield_outlined,
    ),
    (
      role: AppRole.assistantCoordinator,
      title: 'Assistant Coordinator (مساعد المنسق)',
      subtitle: 'مصفوفة الحرب المقيدة بالصلاحيات المفوضة فقط',
      icon: Icons.support_agent_outlined,
    ),
    (
      role: AppRole.player,
      title: 'Player (اللاعب)',
      subtitle: 'واجهة اللاعب Mobile-First: الرئيسية، الحرب، بيانات القلعة، والحاسبات',
      icon: Icons.person_outline,
    ),
  ];

  @override
  State<DemoRoleSelectorScreen> createState() => _DemoRoleSelectorScreenState();
}

class _DemoRoleSelectorScreenState extends State<DemoRoleSelectorScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isResettingData = false;
  String? _loginError;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submitDemoLogin() {
    final account = DemoModeConfig.authenticateDemoAccount(
      _emailController.text,
      _passwordController.text,
    );
    if (account == null) {
      setState(() {
        _loginError = 'بيانات الدخول التجريبية غير صحيحة. استخدم أحد حسابات المعاينة الخمسة.';
      });
      return;
    }
    setState(() => _loginError = null);
    widget.onSelectRole(account.role);
  }

  Future<void> _resetDemoData() async {
    setState(() => _isResettingData = true);
    try {
      await DemoDataSeedService.resetDemoData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تمت إعادة ضبط بيانات المعاينة المحلية بنجاح دون المساس بالبيانات الحقيقية.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isResettingData = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.isDarkMode
        ? AppColors.darkBackground
        : AppColors.lightBackground;
    final cardBg = widget.isDarkMode
        ? AppColors.darkSurface
        : AppColors.lightSurface;
    final inputBg = widget.isDarkMode
        ? AppColors.darkSurfaceSubtle
        : AppColors.lightSurfaceSubtle;
    final textPrimary = widget.isDarkMode
        ? const Color(0xFFE5E9F0)
        : AppColors.lightTextPrimary;
    final textMuted = widget.isDarkMode
        ? const Color(0xFF909BB0)
        : AppColors.lightTextSecondary;

    return Scaffold(
      key: const Key('demo_role_selector_screen'),
      backgroundColor: bg,
      appBar: AppBar(
        title: const Text(
          'انتقام السلاطين — الدخول التجريبي',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: AppColors.lightPrimary,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: widget.isDarkMode ? 'الوضع الفاتح' : 'الوضع الداكن',
            icon: Icon(
              widget.isDarkMode
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
            onPressed: widget.onToggleTheme,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  key: const Key('demo_selector_notice'),
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: AppColors.lightPrimarySoft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.lightPrimary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: AppColors.lightPrimary,
                            size: 18,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'وضع المعاينة المؤقت (Demo Mode): يعمل ببيانات محلية معزولة دون اتصال بقاعدة Supabase Live.',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.lightTextPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 4),
                      Text(
                        'تنبيه: شاشة الدخول التجريبية مخصصة للاختبار فقط وليست حماية أمنية حقيقية؛ بيانات المعاينة عامة واصطناعية.',
                        key: Key('demo_security_notice'),
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.lightTextSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  key: const Key('demo_login_form'),
                  color: cardBg,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.login,
                              size: 18,
                              color: AppColors.lightPrimary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'اختر دور المعاينة',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: textPrimary,
                                ),
                              ),
                            ),
                            TextButton.icon(
                              key: const Key('demo_reset_data_btn'),
                              onPressed: _isResettingData
                                  ? null
                                  : _resetDemoData,
                              icon: _isResettingData
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.restart_alt, size: 16),
                              label: const Text(
                                'إعادة ضبط البيانات',
                                style: TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: DemoModeConfig.demoAccounts.map((acc) {
                            return ActionChip(
                              key: Key('demo_quick_fill_${acc.role.apiKey}'),
                              avatar: const Icon(
                                Icons.person_pin_outlined,
                                size: 15,
                                color: AppColors.lightPrimary,
                              ),
                              label: Text(
                                acc.displayName.replaceFirst('معاينة: ', ''),
                                style: const TextStyle(fontSize: 11),
                              ),
                              onPressed: () => widget.onSelectRole(acc.role),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                        if (widget.onPlayer != null)
                          OutlinedButton.icon(
                            icon: const Icon(Icons.people_outline, size: 18),
                            label: const Text(
                              'اختيار لاعب أو تغيير عدد اللاعبين',
                            ),
                            onPressed: () async {
                              final n = await chooseDemoPlayer(
                                context,
                                resize: true,
                              );
                              if (n != null && mounted) widget.onPlayer!(n);
                            },
                          ),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: TextField(
                            key: const Key('demo_login_email_field'),
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: InputDecoration(
                              labelText: 'البريد التجريبي (Demo Email)',
                              filled: true,
                              fillColor: inputBg,
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              prefixIcon: const Icon(
                                Icons.email_outlined,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: TextField(
                            key: const Key('demo_login_password_field'),
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            onSubmitted: (_) => _submitDemoLogin(),
                            decoration: InputDecoration(
                              labelText:
                                  'كلمة المرور التجريبية (Demo Password)',
                              filled: true,
                              fillColor: inputBg,
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              prefixIcon: const Icon(
                                Icons.lock_outline,
                                size: 18,
                              ),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  size: 18,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _obscurePassword = !_obscurePassword;
                                  });
                                },
                              ),
                            ),
                          ),
                        ),
                        if (_loginError != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _loginError!,
                            key: const Key('demo_login_error'),
                            style: const TextStyle(
                              color: AppColors.statusDanger,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            key: const Key('demo_login_submit_btn'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.lightPrimary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 11),
                            ),
                            onPressed: _submitDemoLogin,
                            icon: const Icon(Icons.login, size: 18),
                            label: const Text(
                              'دخول تجريبي',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'صلاحيات كل دور',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                ...DemoRoleSelectorScreen.demoRoles.map(
                  (item) => Card(
                    color: cardBg,
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      key: Key('demo_role_card_${item.role.apiKey}'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      leading: CircleAvatar(
                        backgroundColor: AppColors.lightPrimarySoft,
                        child: Icon(
                          item.icon,
                          color: AppColors.lightPrimary,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        item.title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          item.subtitle,
                          style: TextStyle(fontSize: 11, color: textMuted),
                        ),
                      ),
                      trailing: const Icon(
                        Icons.arrow_forward_ios,
                        size: 15,
                        color: AppColors.lightPrimary,
                      ),
                      onTap: () => widget.onSelectRole(item.role),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<int?> chooseDemoPlayer(
  BuildContext context, {
  bool resize = false,
}) async {
  var players = await DemoDataSeedService.roster();
  if (!context.mounted) return null;
  String query = '';
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (context, refresh) {
        final matches = [
          for (int i = 0; i < players.length; i++)
            if (players[i].name.contains(query) ||
                DemoDataSeedService.uidFor(i + 1).contains(query.toUpperCase()))
              i,
        ];
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: FractionallySizedBox(
            heightFactor: 0.82,
            child: Column(
              children: [
                ListTile(
                  title: Text('لاعبو المملكة • ${players.length}'),
                  trailing: resize
                      ? PopupMenuButton<int>(
                          tooltip: 'عدد اللاعبين',
                          onSelected: (n) async {
                            await DemoDataSeedService.setCount(n);
                            players = await DemoDataSeedService.roster();
                            if (context.mounted) refresh(() {});
                          },
                          itemBuilder: (_) => [
                            for (final n in [3, 10, 30, 100, 300])
                              PopupMenuItem(value: n, child: Text('$n لاعب')),
                          ],
                          child: const Text('تغيير العدد ▾'),
                        )
                      : null,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    onChanged: (s) => refresh(() => query = s.trim()),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'الاسم أو المعرّف',
                    ),
                  ),
                ),
                Expanded(
                  child: matches.isEmpty
                      ? const Center(child: Text('لا توجد نتائج'))
                      : ListView.builder(
                          itemCount: matches.length,
                          itemBuilder: (_, j) {
                            final i = matches[j];
                            return ListTile(
                              dense: true,
                              title: Text(players[i].name),
                              trailing: Text(
                                DemoDataSeedService.uidFor(i + 1),
                                textDirection: TextDirection.ltr,
                              ),
                              onTap: () => Navigator.pop(ctx, i + 1),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
