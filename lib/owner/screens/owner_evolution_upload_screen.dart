import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../calculators/models/evolution_models.dart';
import '../../calculators/services/evolution_lookup_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/widgets/workflow_back_button.dart';
import '../../theme.dart';

/// شاشة رفع واعتماد صور معدلات ومراحل التطور لمالك النظام (Owner Evolution Upload & Verification)
class OwnerEvolutionUploadScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const OwnerEvolutionUploadScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  @override
  State<OwnerEvolutionUploadScreen> createState() =>
      _OwnerEvolutionUploadScreenState();
}

class _OwnerEvolutionUploadScreenState
    extends State<OwnerEvolutionUploadScreen> {
  final _lookupService = EvolutionLookupService();
  final _hintController = TextEditingController(text: 'مستوى: 6 هجوم الفرسان');

  EvolutionType _selectedType = EvolutionType.cavalryAttack;
  final _levelController = TextEditingController(text: '6');
  final _woodController = TextEditingController(text: '900000');
  final _stoneController = TextEditingController(text: '720000');

  bool get _hasUnsavedChanges =>
      _selectedImageBytes != null || _statusMessage != null;
  final _ironController = TextEditingController(text: '480000');
  final _goldController = TextEditingController(text: '150000');
  final _timeHoursController = TextEditingController(text: '24');
  final _bonusController = TextEditingController(text: '9.0');

  Uint8List? _selectedImageBytes;
  final String _selectedFileName = 'sample_evolution_stage_6.png';
  bool _isProcessingOcr = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    _lookupService.init();
    // تجهيز بايتات صورة وهمية مبدئية للمعالجة
    _selectedImageBytes = Uint8List.fromList(
      List.generate(1024 * 16, (i) => i % 256),
    );
  }

  @override
  void dispose() {
    _hintController.dispose();
    _levelController.dispose();
    _woodController.dispose();
    _stoneController.dispose();
    _ironController.dispose();
    _goldController.dispose();
    _timeHoursController.dispose();
    _bonusController.dispose();
    super.dispose();
  }

  Future<void> _processImage() async {
    if (_selectedImageBytes == null) {
      setState(() {
        _statusMessage = 'يرجى اختيار صورة أولاً';
        _isError = true;
      });
      return;
    }

    setState(() {
      _isProcessingOcr = true;
      _statusMessage = 'جارٍ معالجة الصورة واستخراج البيانات...';
      _isError = false;
    });

    try {
      final candidate = await _lookupService.extractDataFromImage(
        imageBytes: _selectedImageBytes!,
        fileName: _selectedFileName,
        hintDescription: _hintController.text,
      );

      setState(() {
        _selectedType = candidate.evolutionType;
        _levelController.text = candidate.stageLevel.toString();
        _woodController.text = candidate.woodCost.toString();
        _stoneController.text = candidate.stoneCost.toString();
        _ironController.text = candidate.ironCost.toString();
        _goldController.text = candidate.goldCost.toString();
        _timeHoursController.text = (candidate.timeSeconds ~/ 3600).toString();
        _bonusController.text = candidate.bonusPercent.toString();
        _statusMessage = candidate.isHighConfidence
            ? 'تم استخراج البيانات بنجاح بدرجة ثقة عالية (${(candidate.confidence * 100).toInt()}%).'
            : 'تم استخراج البيانات بدرجة ثقة متوسطة، يرجى مراجعة وتصحيح الحقول يدوياً.';
      });
    } catch (e) {
      setState(() {
        _statusMessage = 'فشل استخراج البيانات: $e';
        _isError = true;
      });
    } finally {
      if (mounted) setState(() => _isProcessingOcr = false);
    }
  }

  Future<void> _publishRecord() async {
    final level = int.tryParse(_levelController.text.trim()) ?? 1;
    final wood = int.tryParse(_woodController.text.trim()) ?? 0;
    final stone = int.tryParse(_stoneController.text.trim()) ?? 0;
    final iron = int.tryParse(_ironController.text.trim()) ?? 0;
    final gold = int.tryParse(_goldController.text.trim()) ?? 0;
    final hours = int.tryParse(_timeHoursController.text.trim()) ?? 1;
    final bonus = double.tryParse(_bonusController.text.trim()) ?? 0.0;

    final currentUserId =
        SupabaseAuthService.instance.currentAuthUser?.id ?? 'system_owner';

    try {
      await _lookupService.publishVerifiedRecord(
        type: _selectedType,
        stageLevel: level,
        woodCost: wood,
        stoneCost: stone,
        ironCost: iron,
        goldCost: gold,
        timeSeconds: hours * 3600,
        bonusPercent: bonus,
        verifiedBy: currentUserId,
        sourceImageDescription: _selectedFileName,
      );

      setState(() {
        _statusMessage =
            'تم اعتماد وتثبيت بيانات المستوى $level لمسار ${_selectedType.label} في جدول اللعبة بنجاح!';
        _isError = false;
      });
    } catch (e) {
      setState(() {
        _statusMessage = 'فشل نشر البيانات المعتمدة: $e';
        _isError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDarkMode;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return WorkflowPopScope(
      hasUnsavedChanges: _hasUnsavedChanges,
      child: Scaffold(
        appBar: AppBar(
          leading: WorkflowBackButton(hasUnsavedChanges: _hasUnsavedChanges),
          title: const Text('رفع واعتماد صور التطور والمعدلات'),
          actions: [
            IconButton(
              tooltip: isDark ? 'الوضع الفاتح' : 'الوضع الداكن',
              icon: Icon(
                isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              ),
              onPressed: widget.onToggleTheme,
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // بطاقة التنبيه الخاصة بالمالك
              Card(
                color: Colors.amber.withValues(alpha: 0.12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Icon(Icons.verified, color: Colors.amber, size: 28),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'تتيح هذه اللوحة للمالك رفع لقطات الشاشة لمراحل البحث والتطور، ومراجعة البيانات المستخرجة بدقة، ثم اعتمادها لتصبح متاحة فوراً لجميع اللاعبين في حاسبة التطور.',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // بطاقة اختيار ومعاينة الصورة
              Card(
                color: cardBg,
                shape: RoundedRectangleBorder(
                  side: BorderSide(color: borderColor),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '1. معاينة الصورة ومصدر البيانات',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        height: 140,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1E293B)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: borderColor, width: 1.5),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.image,
                              size: 48,
                              color: AppColors.primaryBronze,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _selectedFileName,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'الحجم: ${(_selectedImageBytes?.lengthInBytes ?? 0) ~/ 1024} KB | PNG/JPEG مدعوم',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _hintController,
                        decoration: const InputDecoration(
                          labelText:
                              'وصف الصورة أو الكلمات المفتاحية لمسار التطور',
                          hintText: 'مثال: مستوى 6 هجوم الفرسان',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        key: const Key('extract_evolution_image_btn'),
                        onPressed: _isProcessingOcr ? null : _processImage,
                        icon: _isProcessingOcr
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.document_scanner),
                        label: Text(
                          _isProcessingOcr
                              ? 'جارٍ الاستخراج...'
                              : 'استخراج البيانات من الصورة (OCR)',
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryBronze,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // رسالة الحالة
              if (_statusMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _isError
                        ? Colors.red.withValues(alpha: 0.1)
                        : Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _isError ? Colors.red : Colors.green,
                    ),
                  ),
                  child: Text(
                    _statusMessage!,
                    style: TextStyle(
                      color: _isError ? Colors.red : Colors.green,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // بطاقة مراجعة وتعديل الحقول يدويًا قبل الاعتماد
              Card(
                color: cardBg,
                shape: RoundedRectangleBorder(
                  side: BorderSide(color: borderColor),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '2. مراجعة وتصحيح القيم المستخرجة (قبل الاعتماد النهائي)',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<EvolutionType>(
                        initialValue: _selectedType,
                        decoration: const InputDecoration(
                          labelText: 'مسار التطور / البحث',
                          border: OutlineInputBorder(),
                        ),
                        items: EvolutionType.values
                            .map(
                              (t) => DropdownMenuItem(
                                value: t,
                                child: Text(t.label),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedType = val);
                        },
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('evolution_level_input'),
                              controller: _levelController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'المستوى',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              key: const Key('evolution_hours_input'),
                              controller: _timeHoursController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'المدة (ساعات)',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('evolution_wood_input'),
                              controller: _woodController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'الخشب المطلوب',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              key: const Key('evolution_stone_input'),
                              controller: _stoneController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'الحجر المطلوب',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('evolution_iron_input'),
                              controller: _ironController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'الحديد المطلوب',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              key: const Key('evolution_gold_input'),
                              controller: _goldController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'الذهب المطلوب',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('evolution_bonus_input'),
                        controller: _bonusController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'نسبة المكافأة / العلاوة (%)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton.icon(
                        key: const Key('publish_verified_record_btn'),
                        onPressed: _publishRecord,
                        icon: const Icon(Icons.check_circle),
                        label: const Text('اعتماد وحفظ في جدول اللعبة المعتمد'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green[700],
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
