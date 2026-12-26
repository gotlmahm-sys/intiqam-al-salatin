import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/local_backup_service.dart';
import '../../theme.dart';

/// شاشة النسخ الاحتياطي المحلي المشفر والاستعادة [REQ-60]
class BackupRestoreScreen extends StatefulWidget {
  final LocalBackupService? backupService;

  const BackupRestoreScreen({super.key, this.backupService});

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final LocalBackupService _backupService;

  // عناصر التصدير
  final TextEditingController _exportPasswordController =
      TextEditingController();
  final TextEditingController _exportConfirmPasswordController =
      TextEditingController();
  bool _hideExportPassword = true;
  String? _exportedBackupString;
  bool _isExporting = false;

  // عناصر الاستعادة
  final TextEditingController _importJsonController = TextEditingController();
  final TextEditingController _importPasswordController =
      TextEditingController();
  bool _hideImportPassword = true;
  bool _confirmOverwrite = false;
  BackupInspectionResult? _inspectionResult;
  bool _isInspecting = false;
  bool _isRestoring = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _backupService = widget.backupService ?? LocalBackupService();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _exportPasswordController.dispose();
    _exportConfirmPasswordController.dispose();
    _importJsonController.dispose();
    _importPasswordController.dispose();
    super.dispose();
  }

  void _showMessage(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade800 : Colors.green.shade800,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _handleExport() async {
    final password = _exportPasswordController.text;
    final confirm = _exportConfirmPasswordController.text;

    if (password.length < 6) {
      _showMessage(
        'كلمة المرور يجب أن تتكون من 6 خانات على الأقل',
        isError: true,
      );
      return;
    }
    if (password != confirm) {
      _showMessage('كلمتا المرور غير متطابقتين', isError: true);
      return;
    }

    setState(() => _isExporting = true);
    try {
      final backup = await _backupService.exportEncryptedBackup(
        password: password,
      );
      setState(() {
        _exportedBackupString = backup;
      });
      _showMessage('تم تشفير واستخراج النسخة الاحتياطية بنجاح!');
    } catch (e) {
      _showMessage('حدث خطأ أثناء التصدير: $e', isError: true);
    } finally {
      setState(() => _isExporting = false);
    }
  }

  Future<void> _handleInspect() async {
    final json = _importJsonController.text.trim();
    final password = _importPasswordController.text;

    if (json.isEmpty) {
      _showMessage('يرجى لصق نص النسخة الاحتياطية المشفرة', isError: true);
      return;
    }
    if (password.isEmpty) {
      _showMessage('يرجى إدخال كلمة المرور لفك التشفير', isError: true);
      return;
    }

    setState(() => _isInspecting = true);
    try {
      final result = await _backupService.inspectBackup(
        json,
        password: password,
      );
      setState(() {
        _inspectionResult = result;
      });
      _showMessage(
        'تم فك التشفير والتحقق من صحة النسخة (${result.totalKeys} سجلاً)',
      );
    } catch (e) {
      setState(() => _inspectionResult = null);
      _showMessage('فشل فحص النسخة: $e', isError: true);
    } finally {
      setState(() => _isInspecting = false);
    }
  }

  Future<void> _handleRestore() async {
    if (_inspectionResult == null) {
      await _handleInspect();
      if (_inspectionResult == null) return;
    }

    if (!_confirmOverwrite) {
      _showMessage(
        'يجب الموافقة وتحديد مربع تأكيد استبدال البيانات المحلية',
        isError: true,
      );
      return;
    }

    // حوار تأكيد نهائي
    if (!mounted) return;
    final shouldProceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.darkSurface,
        title: const Text(
          '⚠️ تأكيد استعادة البيانات المحلية',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          'سيتم استبدال البيانات التكتيكية الحالية على هذا الجهاز بعدد ${_inspectionResult!.totalKeys} سجلاً من النسخة الاحتياطية المؤرخة في ${_inspectionResult!.createdAt.toLocal().toString().split('.').first}.\n\nهل ترغب بالاستمرار؟',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'نعم، استبدل الآن',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (shouldProceed != true) return;

    setState(() => _isRestoring = true);
    try {
      final report = await _backupService.restoreEncryptedBackup(
        _importJsonController.text.trim(),
        password: _importPasswordController.text,
        confirmOverwrite: true,
      );
      _showMessage(
        'تمت استعادة ${report.restoredKeysCount} سجلاً بنجاح إلى التخزين المحلي!',
      );
      setState(() {
        _inspectionResult = null;
        _confirmOverwrite = false;
        _importJsonController.clear();
        _importPasswordController.clear();
      });
    } catch (e) {
      _showMessage('فشلت الاستعادة: $e', isError: true);
    } finally {
      setState(() => _isRestoring = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.darkBackground,
        appBar: AppBar(
          title: const Text('النسخ الاحتياطي المشفر والاستعادة'),
          backgroundColor: AppColors.darkSurface,
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: AppColors.primaryGold,
            labelColor: AppColors.primaryGold,
            unselectedLabelColor: Colors.white70,
            tabs: const [
              Tab(
                icon: Icon(Icons.cloud_upload_outlined),
                text: 'تصدير نسخة مشفرة',
              ),
              Tab(
                icon: Icon(Icons.cloud_download_outlined),
                text: 'استعادة نسخة احتياطية',
              ),
            ],
          ),
        ),
        body: TabBarView(
          physics: const NeverScrollableScrollPhysics(),
          controller: _tabController,
          children: [_buildExportTab(), _buildImportTab()],
        ),
      ),
    );
  }

  Widget _buildExportTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            color: AppColors.darkSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Row(
                    children: [
                      Icon(Icons.shield_outlined, color: AppColors.primaryGold),
                      SizedBox(width: 8),
                      Text(
                        'حماية وتشفير AES-256',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text(
                    'يتم تشفير كافة بيانات القلعة، الموارد، التسريعات، معدلات التدريب، والمعارك محلياً بكلمة مرورك الخاصة. لا يتم تضمين كلمات المرور أو رموز الجلسات إطلاقاً.',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _exportPasswordController,
            obscureText: _hideExportPassword,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: 'كلمة مرور التشفير (6 خانات على الأقل)',
              labelStyle: const TextStyle(color: Colors.white70),
              filled: true,
              fillColor: AppColors.darkSurface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _hideExportPassword ? Icons.visibility_off : Icons.visibility,
                  color: Colors.white60,
                ),
                onPressed: () =>
                    setState(() => _hideExportPassword = !_hideExportPassword),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _exportConfirmPasswordController,
            obscureText: _hideExportPassword,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: 'تأكيد كلمة المرور',
              labelStyle: const TextStyle(color: Colors.white70),
              filled: true,
              fillColor: AppColors.darkSurface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            key: const Key('export_backup_btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryGold,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: _isExporting ? null : _handleExport,
            icon: _isExporting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.lock_outline),
            label: Text(
              _isExporting
                  ? 'جاري التشفير والتصدير...'
                  : 'تصدير النسخة الاحتياطية المشفرة',
            ),
          ),
          if (_exportedBackupString != null) ...[
            const SizedBox(height: 20),
            Card(
              color: AppColors.darkSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'ملف النسخة المشفرة جاهز:',
                          style: TextStyle(
                            color: Colors.greenAccent,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.copy,
                            color: AppColors.primaryGold,
                          ),
                          tooltip: 'نسخ المحتوى المشفر',
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: _exportedBackupString!),
                            );
                            _showMessage('تم نسخ النص المشفر إلى الحافظة');
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 120,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black38,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: SingleChildScrollView(
                        child: Text(
                          _exportedBackupString!,
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 11,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildImportTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _importJsonController,
            maxLines: 4,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontFamily: 'monospace',
            ),
            decoration: InputDecoration(
              labelText: 'الصق نص النسخة الاحتياطية المشفرة هنا',
              labelStyle: const TextStyle(color: Colors.white70),
              filled: true,
              fillColor: AppColors.darkSurface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _importPasswordController,
            obscureText: _hideImportPassword,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: 'كلمة مرور فك التشفير',
              labelStyle: const TextStyle(color: Colors.white70),
              filled: true,
              fillColor: AppColors.darkSurface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _hideImportPassword ? Icons.visibility_off : Icons.visibility,
                  color: Colors.white60,
                ),
                onPressed: () =>
                    setState(() => _hideImportPassword = !_hideImportPassword),
              ),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            key: const Key('inspect_backup_btn'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primaryGold,
              side: const BorderSide(color: AppColors.primaryGold),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _isInspecting ? null : _handleInspect,
            icon: _isInspecting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.verified_outlined),
            label: Text(
              _isInspecting ? 'جاري الفحص...' : 'فحص محتويات النسخة أولاً',
            ),
          ),
          if (_inspectionResult != null) ...[
            const SizedBox(height: 16),
            Card(
              color: AppColors.darkSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'بيانات النسخة الاحتياطية المفحوصة:',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const Divider(color: Colors.white24),
                    _buildInfoRow('إصدار التنسيق:', _inspectionResult!.format),
                    _buildInfoRow(
                      'تاريخ التصدير:',
                      _inspectionResult!.createdAt
                          .toLocal()
                          .toString()
                          .split('.')
                          .first,
                    ),
                    _buildInfoRow('النطاق المصدر:', _inspectionResult!.scope),
                    _buildInfoRow(
                      'عدد السجلات التكتيكية:',
                      '${_inspectionResult!.totalKeys} سجلاً',
                    ),
                    const SizedBox(height: 12),
                    CheckboxListTile(
                      key: const Key('confirm_overwrite_checkbox'),
                      value: _confirmOverwrite,
                      onChanged: (val) =>
                          setState(() => _confirmOverwrite = val ?? false),
                      title: const Text(
                        'أؤكد رغبتي في استبدال البيانات التكتيكية المحلية الحالية بهذه النسخة',
                        style: TextStyle(
                          color: AppColors.statusWarning,
                          fontSize: 13,
                        ),
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      key: const Key('confirm_restore_btn'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: (_isRestoring || !_confirmOverwrite)
                          ? null
                          : _handleRestore,
                      icon: _isRestoring
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.settings_backup_restore),
                      label: Text(
                        _isRestoring
                            ? 'جاري الاستعادة...'
                            : 'استعادة البيانات الآن',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInfoRow(String title, String val) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          Text(
            val,
            style: const TextStyle(
              color: AppColors.primaryGold,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}
