import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/errors/database_diagnostic_error.dart';
import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../evolution/models/evolution_table_models.dart';
import '../../evolution/models/knowledge_base_models.dart';
import '../../evolution/services/evolution_image_extraction_engine.dart';
import '../../evolution/services/evolution_table_repository.dart';
import '../../evolution/services/knowledge_ai_service.dart';
import '../../evolution/services/knowledge_extraction_engine.dart';
import '../../evolution/services/knowledge_image_picker_service.dart';
import '../../evolution/services/knowledge_repository.dart';
import '../../evolution/services/supabase_knowledge_repository.dart';
import '../../evolution/widgets/evolution_table_review_widget.dart';
import '../../evolution/widgets/image_cropper_dialog.dart';
import '../../evolution/widgets/reference_image_viewer_dialog.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import 'evolution_table_editor_screen.dart';

/// حالات دورة عمل استخراج البيانات من الصور (Process States)
enum ImageExtractionProcessState {
  noImage, // لم يتم اختيار صورة
  imageSelected, // صورة مختارة
  analyzing, // جارٍ التحليل
  completed, // اكتمل التحليل
  failed, // تعذر التحليل
}

/// نطاق وحالة النشر للمحتوى (Publishing Scope)
enum PublishingScope {
  draft, // مسودة
  hidden, // مخفي
  publicAll, // منشور للجميع
  selectedKingdoms, // منشور لممالك محددة
}

extension PublishingScopeExt on PublishingScope {
  String get labelArabic {
    switch (this) {
      case PublishingScope.draft:
        return 'مسودة (Draft)';
      case PublishingScope.hidden:
        return 'مخفي (Hidden)';
      case PublishingScope.publicAll:
        return 'منشور للجميع (Public)';
      case PublishingScope.selectedKingdoms:
        return 'منشور لممالك محددة (Selected Kingdoms)';
    }
  }
}

/// الشاشة الإدارية الشاملة لإدارة مكتبة الصور والمعلومات واستخراج البيانات لمالك النظام (Owner Knowledge Management)
class OwnerKnowledgeManagementScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final KnowledgeBaseRepository? repository;
  final KnowledgeImagePickerService? imagePickerService;
  final KnowledgeAiService? aiService;
  final AppRole? overrideRole;

  const OwnerKnowledgeManagementScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.repository,
    this.imagePickerService,
    this.aiService,
    this.overrideRole,
  });

  @override
  State<OwnerKnowledgeManagementScreen> createState() =>
      _OwnerKnowledgeManagementScreenState();
}

class _OwnerKnowledgeManagementScreenState
    extends State<OwnerKnowledgeManagementScreen> {
  late final KnowledgeBaseRepository _repo;
  late final KnowledgeImagePickerService _imagePickerService;
  late final KnowledgeAiService _aiService;
  final _extractionEngine = GeneralKnowledgeImageExtractionEngine();

  bool _isLoading = true;
  bool _isAuthorized = false;

  List<EvolutionCategory> _categories = [];
  List<KnowledgePost> _posts = [];
  String? _selectedCategoryId;

  @override
  void initState() {
    super.initState();
    // استخدام المصنع الذكي: Supabase عند توفر الاتصال والمفاتيح، محلي كاحتياط
    _repo = widget.repository ?? KnowledgeRepositoryFactory.create();
    _imagePickerService =
        widget.imagePickerService ?? KnowledgeImagePickerService();
    _aiService = widget.aiService ?? KnowledgeAiService();
    _verifyAccessAndLoad();
  }

  Future<void> _verifyAccessAndLoad() async {
    setState(() => _isLoading = true);

    try {
      final role =
          widget.overrideRole ??
          await SupabaseAuthService.instance.getEffectiveRole();
      if (role != AppRole.owner) {
        setState(() {
          _isAuthorized = false;
          _isLoading = false;
        });
        return;
      }

      final cats = await _repo.getCategories(includeInactive: true);
      final posts = await _repo.getPosts(callerRole: AppRole.owner);

      setState(() {
        _isAuthorized = true;
        _categories = cats;
        _posts = posts;
        if (_selectedCategoryId == null && cats.isNotEmpty) {
          _selectedCategoryId = cats.first.id;
        }
        _isLoading = false;
      });
    } catch (e) {
      if (e is UnauthorizedOperationException) {
        setState(() {
          _isAuthorized = false;
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    }
  }

  // --- نافذة إنشاء أو تعديل مجموعة جديدة مع اسم الناشر ---
  void _showCreateCategoryDialog({EvolutionCategory? category}) {
    final nameCtrl = TextEditingController(text: category?.name ?? '');
    final descCtrl = TextEditingController(text: category?.description ?? '');
    final pubCtrl = TextEditingController(
      text: category?.publisherName ?? 'الناشر الرسمي',
    );

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(
            category == null ? 'إنشاء مجموعة جديدة' : 'تعديل المجموعة',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('category_name_input'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم المجموعة *',
                    hintText: 'مثل: بطاقات المارد، تطوير القلاع...',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('category_publisher_input'),
                  controller: pubCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم الناشر المعتمد *',
                    hintText: 'مثل: الناشر الرسمي، إدارة التحالف...',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('category_desc_input'),
                  controller: descCtrl,
                  decoration: const InputDecoration(labelText: 'الوصف'),
                  maxLines: 2,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              key: const Key('confirm_save_category_btn'),
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final pub = pubCtrl.text.trim();
                if (name.isEmpty) return;

                final newCat = EvolutionCategory(
                  id:
                      category?.id ??
                      'cat_${DateTime.now().millisecondsSinceEpoch}',
                  name: name,
                  publisherName: pub.isNotEmpty ? pub : 'الناشر الرسمي',
                  description: descCtrl.text.trim(),
                  createdAt: category?.createdAt ?? DateTime.now().toUtc(),
                  updatedAt: DateTime.now().toUtc(),
                );

                await _repo.saveCategory(newCat, callerRole: AppRole.owner);
                if (ctx.mounted) Navigator.of(ctx).pop();
                _verifyAccessAndLoad();
              },
              child: const Text('حفظ المجموعة'),
            ),
          ],
        );
      },
    );
  }

  // --- نافذة نقل المنشور بين المجموعات ---
  void _showTransferPostDialog(KnowledgePost post) {
    String selectedCatId = _categories.first.id;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('نقل «${post.title}» إلى مجموعة أخرى'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('اختر المجموعة الهدف للنقل دون تكرار البيانات:'),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const Key('target_category_dropdown'),
                    // ignore: deprecated_member_use
                    value: selectedCatId,
                    items: _categories.map((c) {
                      return DropdownMenuItem(
                        value: c.id,
                        child: Text('${c.name} (${c.publisherName})'),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedCatId = val);
                      }
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('إلغاء'),
                ),
                ElevatedButton(
                  key: const Key('confirm_transfer_post_btn'),
                  onPressed: () async {
                    await _repo.transferPost(
                      postId: post.id,
                      targetCategoryId: selectedCatId,
                      callerRole: AppRole.owner,
                    );
                    if (ctx.mounted) Navigator.of(ctx).pop();
                    _verifyAccessAndLoad();
                  },
                  child: const Text('تأكيد النقل'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // --- نافذة رفع صورة جديدة واستخراج البيانات ومراجعتها ---
  void _showUploadAndExtractDialog() {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final pubCtrl = TextEditingController(text: 'الناشر الرسمي');
    final keywordsCtrl = TextEditingController();
    final newCategoryCtrl = TextEditingController();
    final associatedPersonCtrl = TextEditingController();
    final customContentTypeCtrl = TextEditingController();
    final customKingdomCtrl = TextEditingController();

    bool isNewCategoryMode = false;
    bool isCustomContentType = false;
    bool publisherIsAssociatedPerson =
        false; // تفعيل التوحيد اختياري بالخانة لإزالة التكرار
    bool useDescriptionAsKeywords = true; // استخدام وصف المحتوى ككلمات مفتاحية
    String selectedCat = _categories.isNotEmpty
        ? _categories.first.id
        : 'cat_general';
    KnowledgeContentType selectedType = KnowledgeContentType.evolutionTable;
    PublishingScope publishingScope = PublishingScope.draft; // مسودة افتراضية
    KnowledgeExtractionMode extractionMode = KnowledgeExtractionMode.ocrOnly;
    final Set<int> selectedKingdoms = {};

    // بايتات وبيانات الصورة الأصلية
    Uint8List? pickedImageBytes;
    String? pickedFileName;
    String? pickedBase64;
    double? pickedFileSizeKb;
    String? pickerErrorMessage;

    // الصورة المقصوصة بعد تحديد منطقة الجدول
    Uint8List? croppedImageBytes;
    String? croppedBase64;

    // مسار التخزين السحابي المحفوظ لتجنب تكرار الرفع عند إعادة المحاولة
    String? alreadyUploadedStoragePath;

    // حالة مراحل العملية
    ImageExtractionProcessState processState =
        ImageExtractionProcessState.noImage;

    // بيانات الاستخراج المراجعة
    ExtractedKnowledgeCandidate? extractedCandidate;
    ExtractedTableCandidate? workingTable;
    LevelCostMeaning levelCostMeaning = LevelCostMeaning.transitionToLevel;
    List<EvolutionCardRecord> workingCards = [];
    int currentCardReviewIndex = 0;
    bool isExtracting = false;
    final displayOptions = <String, bool>{
      'showImage': true,
      'showAttributes': true,
      'showSpecialEffect': true,
      'showOrder': true,
      'showQA': true,
    };

    final availableKingdoms = <int>{
      if (ActiveKingdomService.instance.activeKingdomNumber != null)
        ActiveKingdomService.instance.activeKingdomNumber!,
      ...ActiveKingdomService.instance.availableMemberships.map(
        (m) => m.kingdomNumber,
      ),
      999,
      100,
      200,
      300,
    }.toList()..sort();

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            Future<void> pickImage() async {
              try {
                final res = await _imagePickerService.pickImage();
                if (res.isSuccess) {
                  setModalState(() {
                    pickedImageBytes = res.bytes;
                    pickedFileName = res.fileName;
                    pickedBase64 = res.base64Data;
                    pickedFileSizeKb = res.fileSizeKb;
                    pickerErrorMessage = null;
                    croppedImageBytes = null;
                    croppedBase64 = null;
                    alreadyUploadedStoragePath = null;
                    extractedCandidate = null;
                    workingCards = [];
                    workingTable = null;
                    currentCardReviewIndex = 0;
                    processState = ImageExtractionProcessState.imageSelected;

                    if (titleCtrl.text.isEmpty && res.fileName != null) {
                      final dotIdx = res.fileName!.lastIndexOf('.');
                      final baseName = dotIdx > 0
                          ? res.fileName!.substring(0, dotIdx)
                          : res.fileName!;
                      titleCtrl.text = baseName;
                    }
                  });
                } else if (res.errorMessageArabic != null &&
                    !res.errorMessageArabic!.contains('إلغاء')) {
                  setModalState(() {
                    pickerErrorMessage = res.errorMessageArabic;
                  });
                }
              } catch (e) {
                setModalState(() {
                  pickerErrorMessage = 'خطأ أثناء اختيار الصورة: $e';
                });
              }
            }

            Future<void> performSave(
              EvolutionTableStatus targetStatus,
              List<int> targetKingdoms,
            ) async {
              final effectivePub = pubCtrl.text.trim().isNotEmpty
                  ? pubCtrl.text.trim()
                  : 'الناشر الرسمي';
              final effectiveAssociated = publisherIsAssociatedPerson
                  ? effectivePub
                  : associatedPersonCtrl.text.trim();

              String effectiveCategoryId = selectedCat;
              if (isNewCategoryMode && newCategoryCtrl.text.trim().isNotEmpty) {
                final newCat = await _repo.findOrCreateCategory(
                  newCategoryCtrl.text.trim(),
                  callerRole: AppRole.owner,
                  publisherName: effectivePub,
                );
                effectiveCategoryId = newCat.id;
              }

              final effectiveKeywords = useDescriptionAsKeywords
                  ? descCtrl.text
                        .split(RegExp(r'[\s,]+'))
                        .where((e) => e.isNotEmpty)
                        .toList()
                  : keywordsCtrl.text
                        .split(',')
                        .map((e) => e.trim())
                        .where((e) => e.isNotEmpty)
                        .toList();

              try {
                final savedStoragePath = await _savePostToRepository(
                  title: titleCtrl.text.trim(),
                  description: descCtrl.text.trim(),
                  publisher: effectivePub,
                  categoryId: effectiveCategoryId,
                  contentType: selectedType,
                  keywords: effectiveKeywords,
                  cards: workingCards,
                  qaItems: extractedCandidate?.extractedQA ?? [],
                  status: targetStatus,
                  displayOptions: displayOptions,
                  targetKingdoms: targetKingdoms,
                  tableCandidate: workingTable,
                  levelCostMeaning: levelCostMeaning,
                  imageBytes: croppedImageBytes ?? pickedImageBytes,
                  referenceImageBase64: croppedBase64 ?? pickedBase64,
                  imageFileName: pickedFileName,
                  associatedPersonName: effectiveAssociated,
                  rawOcrText:
                      workingTable?.rawOcrText ??
                      extractedCandidate?.rawOcrText,
                  existingStoragePath: alreadyUploadedStoragePath,
                );
                if (savedStoragePath != null &&
                    alreadyUploadedStoragePath == null) {
                  alreadyUploadedStoragePath = savedStoragePath;
                }

                if (ctx.mounted) Navigator.of(ctx).pop();
                _verifyAccessAndLoad();

                if (mounted) {
                  final sessionUser =
                      SupabaseAuthService.instance.currentSession.userId;
                  final isCloudSuccess =
                      _repo is SupabaseKnowledgeRepository &&
                      _repo.isCloudAvailable &&
                      SupabaseKnowledgeRepository.isValidUuid(sessionUser) &&
                      targetStatus != EvolutionTableStatus.draft;
                  final msg = isCloudSuccess
                      ? (targetStatus == EvolutionTableStatus.hidden
                            ? 'تم حفظ المحتوى كمخفي في Supabase بنجاح.'
                            : (targetKingdoms.isNotEmpty
                                  ? 'تم رفع الصورة ونشر المحتوى سحابياً في Supabase للممالك (${targetKingdoms.join(", ")}) بنجاح.'
                                  : 'تم رفع الصورة ونشر المحتوى سحابياً في Supabase للجميع بنجاح.'))
                      : (targetStatus == EvolutionTableStatus.draft
                            ? 'تم حفظ المسودة محلياً بنجاح (المسودات لا تُنشر سحابياً حتى اعتمادها).'
                            : 'تم حفظ المحتوى محلياً على هذا الجهاز فقط (لم يتم النشر السحابي لعدم توفر جلسة سحابية موثقة).');
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(msg),
                      backgroundColor: AppColors.statusSuccess,
                    ),
                  );
                }
              } catch (e) {
                setModalState(() {});
                if (!mounted || !context.mounted) return;
                if (e is DatabaseDiagnosticError) {
                  showDialog(
                    context: context,
                    builder: (errCtx) => AlertDialog(
                      title: const Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.orangeAccent,
                          ),
                          SizedBox(width: 8),
                          Text('تشخيص خطأ قاعدة البيانات'),
                        ],
                      ),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.userFriendlyMessage,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.black26,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.white12),
                            ),
                            child: Text(
                              e.toDiagnosticSummary(),
                              style: const TextStyle(
                                fontSize: 11,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                        ],
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(errCtx).pop(),
                          child: const Text('إغلاق'),
                        ),
                      ],
                    ),
                  );
                } else {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('فشل الحفظ: $e'),
                      backgroundColor: Colors.redAccent,
                    ),
                  );
                }
              }
            }

            final activeImageBytes = croppedImageBytes ?? pickedImageBytes;
            final activeBase64 = croppedBase64 ?? pickedBase64;

            return AlertDialog(
              title: const Row(
                children: [
                  Icon(
                    Icons.add_photo_alternate_rounded,
                    color: AppColors.primaryGold,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'إضافة صورة واستخراج الجداول والبيانات',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              content: Container(
                constraints: const BoxConstraints(maxWidth: 680),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // شريط التوجيه المباشر إلى مركز استيراد البيانات الموحد
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.primaryGold.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AppColors.primaryGold.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.input_rounded,
                              color: AppColors.primaryGold,
                              size: 22,
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'هل تريد استيراد جداول التطوير من نص مجدول أو JSON أو OCR المتقدم؟',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton.icon(
                              key: const Key(
                                'open_unified_import_from_knowledge_dialog_btn',
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryGold,
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                              ),
                              onPressed: () {
                                Navigator.of(ctx).pop();
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => EvolutionTableEditorScreen(
                                      categories: const [],
                                      repository:
                                          LocalEvolutionTableRepository(),
                                      onSaved: _verifyAccessAndLoad,
                                      openUnifiedImportOnStart: true,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.open_in_new, size: 14),
                              label: const Text(
                                'فتح مركز الاستيراد الموحد',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // 0. منطقة رفع واختيار ملف الصورة وقصها ومعاينتها
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: activeImageBytes != null
                                ? AppColors.primaryGold.withValues(alpha: 0.6)
                                : Colors.grey.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.image,
                                  size: 18,
                                  color: AppColors.primaryGold,
                                ),
                                const SizedBox(width: 6),
                                const Text(
                                  'ملف الصورة (PNG, JPG, JPEG, WebP):',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                                const Spacer(),
                                if (croppedImageBytes != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.green.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(
                                        color: Colors.greenAccent,
                                      ),
                                    ),
                                    child: const Text(
                                      'تم قص وتحديد الجدول',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.greenAccent,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            if (pickedImageBytes == null) ...[
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  key: const Key('select_image_file_btn'),
                                  icon: const Icon(Icons.file_upload, size: 20),
                                  label: const Text(
                                    'اختيار صورة من الجهاز (PNG, JPG, WebP)',
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primaryBronze,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                  ),
                                  onPressed: () => pickImage(),
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'الحد الأقصى للأبعاد 2560px والجودة 90%. يتم فحص الصيغ المدعومة بدقة.',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                            ] else ...[
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.memory(
                                      activeImageBytes!,
                                      width: 80,
                                      height: 80,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          pickedFileName ?? 'صورة محددة',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          'الحجم: ${pickedFileSizeKb?.toStringAsFixed(1) ?? "0"} KB | الاستخراج: ${croppedImageBytes != null ? "على الجزء المقصوص" : "على الصورة كاملة"}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          children: [
                                            TextButton.icon(
                                              key: const Key(
                                                'change_selected_image_btn',
                                              ),
                                              icon: const Icon(
                                                Icons.refresh,
                                                size: 16,
                                              ),
                                              label: const Text(
                                                'استبدال',
                                                style: TextStyle(fontSize: 12),
                                              ),
                                              onPressed: () => pickImage(),
                                            ),
                                            OutlinedButton.icon(
                                              key: const Key(
                                                'crop_table_area_btn',
                                              ),
                                              icon: const Icon(
                                                Icons.crop,
                                                size: 16,
                                                color: AppColors.primaryGold,
                                              ),
                                              label: const Text(
                                                'قص وتحديد الجدول',
                                                style: TextStyle(fontSize: 12),
                                              ),
                                              onPressed: () async {
                                                final cropped =
                                                    await ImageCropperDialog.show(
                                                      context,
                                                      imageBytes:
                                                          croppedImageBytes ??
                                                          pickedImageBytes!,
                                                      fileName:
                                                          pickedFileName ??
                                                          'image.png',
                                                    );
                                                if (cropped != null) {
                                                  setModalState(() {
                                                    croppedImageBytes =
                                                        cropped.croppedBytes;
                                                    croppedBase64 =
                                                        base64Encode(
                                                          cropped.croppedBytes,
                                                        );
                                                    extractedCandidate = null;
                                                    workingCards = [];
                                                    workingTable = null;
                                                    processState =
                                                        ImageExtractionProcessState
                                                            .imageSelected;
                                                  });
                                                }
                                              },
                                            ),
                                            if (croppedImageBytes != null)
                                              TextButton.icon(
                                                key: const Key(
                                                  'reset_crop_btn',
                                                ),
                                                icon: const Icon(
                                                  Icons.undo,
                                                  size: 16,
                                                  color: Colors.orangeAccent,
                                                ),
                                                label: const Text(
                                                  'إلغاء القص',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                  ),
                                                ),
                                                onPressed: () {
                                                  setModalState(() {
                                                    croppedImageBytes = null;
                                                    croppedBase64 = null;
                                                    extractedCandidate = null;
                                                    workingCards = [];
                                                    workingTable = null;
                                                  });
                                                },
                                              ),
                                            TextButton.icon(
                                              key: const Key(
                                                'preview_selected_image_full_btn',
                                              ),
                                              icon: const Icon(
                                                Icons.zoom_in,
                                                size: 16,
                                              ),
                                              label: const Text(
                                                'معاينة مكبرة',
                                                style: TextStyle(fontSize: 12),
                                              ),
                                              onPressed: () {
                                                ReferenceImageViewerDialog.show(
                                                  context,
                                                  title:
                                                      titleCtrl.text.isNotEmpty
                                                      ? titleCtrl.text
                                                      : 'معاينة الصورة المحددة',
                                                  imageBytes: activeImageBytes,
                                                  imageBase64: activeBase64,
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],

                            if (pickerErrorMessage != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.red.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.redAccent),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.error_outline,
                                      size: 16,
                                      color: Colors.redAccent,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        pickerErrorMessage!,
                                        style: const TextStyle(
                                          color: Colors.redAccent,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      // مؤشر حالات العملية الخمس
                      const SizedBox(height: 8),
                      _buildProcessStatusIndicator(processState),
                      const SizedBox(height: 8),

                      // تنبيه توضيح التخزين الفعلي (Local vs Cloud)
                      Builder(
                        builder: (context) {
                          final isCloud = _repo is SupabaseKnowledgeRepository;
                          return Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isCloud
                                  ? Colors.green.withValues(alpha: 0.1)
                                  : Colors.amber.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: isCloud
                                    ? Colors.green.withValues(alpha: 0.4)
                                    : Colors.amber.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isCloud
                                      ? Icons.cloud_done_outlined
                                      : Icons.shield_outlined,
                                  size: 16,
                                  color: isCloud ? Colors.green : Colors.amber,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    isCloud
                                        ? 'تخزين سحابي: الصور تُرفع إلى Supabase Storage والبيانات تُحفظ في قاعدة بيانات سحابية — متاح على جميع الأجهزة.'
                                        : 'تخزين محلي: يتم حفظ البيانات في هذا المتصفح فقط. قم بتوصيل Supabase لتفعيل المزامنة السحابية.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isCloud
                                          ? Colors.green
                                          : Colors.amber,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),

                      const SizedBox(height: 6),

                      // 1. اسم الصورة أو المنشور (مطلوب)
                      TextField(
                        key: const Key('post_title_input'),
                        controller: titleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'اسم الصورة أو المنشور *',
                          hintText: 'مثل: بطاقات المارد، جدول المارد 350، قلاع الممالك...',
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 2. الصنف أو القسم: اختيار من القائمة أو كتابة اسم صنف جديد
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.black12,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                const Text(
                                  'الصنف أو القسم *',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ChoiceChip(
                                      label: const Text(
                                        'صنف موجود',
                                        style: TextStyle(fontSize: 11),
                                      ),
                                      selected: !isNewCategoryMode,
                                      onSelected: (val) {
                                        if (val)
                                          setModalState(
                                            () => isNewCategoryMode = false,
                                          );
                                      },
                                    ),
                                    const SizedBox(width: 6),
                                    ChoiceChip(
                                      label: const Text(
                                        'كتابة صنف جديد',
                                        style: TextStyle(fontSize: 11),
                                      ),
                                      selected: isNewCategoryMode,
                                      onSelected: (val) {
                                        if (val)
                                          setModalState(
                                            () => isNewCategoryMode = true,
                                          );
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            if (!isNewCategoryMode) ...[
                              DropdownButtonFormField<String>(
                                key: const Key('post_category_dropdown'),
                                initialValue: selectedCat,
                                decoration: const InputDecoration(
                                  labelText: 'اختر الصنف من القائمة المتاحة',
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                ),
                                items: _categories.map((c) {
                                  return DropdownMenuItem(
                                    value: c.id,
                                    child: Text(c.name),
                                  );
                                }).toList(),
                                onChanged: (val) {
                                  if (val != null)
                                    setModalState(() => selectedCat = val);
                                },
                              ),
                            ] else ...[
                              TextField(
                                key: const Key('new_category_name_input'),
                                controller: newCategoryCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'اسم الصنف الجديد *',
                                  hintText: 'مثل: بطاقات المارد، بطاقات الحرب، معلومات القلاع...',
                                  helperText: 'يتم منع التكرار تلقائياً بتطبيع المسافات والهمزات العربية.',
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      // 3. الناشر والشخص المرتبط بالمحتوى (توحيد الحقل لمنع التكرار)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'الناشر المعتمد هو صاحب ومصدر المحتوى نفسه (حقل موحد بدون تكرار)',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: publisherIsAssociatedPerson,
                        onChanged: (val) {
                          setModalState(() {
                            publisherIsAssociatedPerson = val == true;
                          });
                        },
                      ),
                      if (publisherIsAssociatedPerson) ...[
                        TextField(
                          key: const Key('post_publisher_input'),
                          controller: pubCtrl,
                          decoration: const InputDecoration(
                            labelText: 'اسم الناشر / صاحب المحتوى *',
                            helperText:
                                'يمثل الناشر الرسمي وصاحب المحتوى في حقل واحد.',
                          ),
                        ),
                        Offstage(
                          offstage: true,
                          child: TextField(
                            key: const Key('associated_person_input'),
                            controller: associatedPersonCtrl,
                          ),
                        ),
                      ] else ...[
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                key: const Key('post_publisher_input'),
                                controller: pubCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'اسم الناشر المعتمد *',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                key: const Key('associated_person_input'),
                                controller: associatedPersonCtrl,
                                decoration: const InputDecoration(
                                  labelText:
                                      'اسم الشخص المرتبط بالمحتوى (اختياري)',
                                  hintText: 'لتجميع صور وجداول شخص بعينه للبحث',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),

                      // 4. نوع المحتوى (دعم الأنواع الحالية والنوع المخصص)
                      Row(
                        children: [
                          Expanded(
                            child:
                                DropdownButtonFormField<KnowledgeContentType>(
                                  key: const Key('post_content_type_dropdown'),
                                  initialValue: selectedType,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'نوع المحتوى *',
                                  ),
                                  items: KnowledgeContentType.values.map((t) {
                                    return DropdownMenuItem(
                                      value: t,
                                      child: Text(
                                        t.labelArabic,
                                        style: const TextStyle(fontSize: 12),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setModalState(() {
                                        selectedType = val;
                                        if (val !=
                                            KnowledgeContentType.custom) {
                                          isCustomContentType = false;
                                        }
                                      });
                                    }
                                  },
                                ),
                          ),
                          const SizedBox(width: 8),
                          FilterChip(
                            label: const Text('نوع مخصص'),
                            selected:
                                isCustomContentType ||
                                selectedType == KnowledgeContentType.custom,
                            onSelected: (val) {
                              setModalState(() {
                                isCustomContentType = val;
                                if (val)
                                  selectedType = KnowledgeContentType.custom;
                              });
                            },
                          ),
                        ],
                      ),
                      if (isCustomContentType ||
                          selectedType == KnowledgeContentType.custom) ...[
                        const SizedBox(height: 6),
                        TextField(
                          controller: customContentTypeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'اسم نوع المحتوى المخصص *',
                            hintText: 'مثل: إحصائيات معارك، مخطط دفاع...',
                            isDense: true,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),

                      // 5. الوصف والكلمات المفتاحية
                      TextField(
                        key: const Key('post_description_input'),
                        controller: descCtrl,
                        decoration: const InputDecoration(
                          labelText: 'وصف المحتوى للبحث والوصول *',
                          hintText: 'وصف مختصر يوضح محتوى الصورة أو البطاقة أو الجدول...',
                        ),
                        onChanged: (val) {
                          if (useDescriptionAsKeywords) {
                            keywordsCtrl.text = val;
                          }
                        },
                      ),
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'استخدام وصف المحتوى نفسه بوصفه الكلمات المفتاحية للبحث تلقائياً',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: useDescriptionAsKeywords,
                        onChanged: (val) {
                          setModalState(() {
                            useDescriptionAsKeywords = val == true;
                            if (useDescriptionAsKeywords) {
                              keywordsCtrl.text = descCtrl.text;
                            }
                          });
                        },
                      ),
                      if (!useDescriptionAsKeywords) ...[
                        TextField(
                          key: const Key('post_keywords_input'),
                          controller: keywordsCtrl,
                          decoration: const InputDecoration(
                            labelText:
                                'الكلمات المفتاحية للبحث (مفصولة بفواصل)',
                            hintText: 'قمع الحرب, بطاقات, هجوم, دفاع, تخفيض',
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),

                      // 6. نطاق وحالة النشر (Draft, Hidden, Public, Selected Kingdoms)
                      KeyedSubtree(
                        key: const Key('post_status_dropdown'),
                        child: DropdownButtonFormField<PublishingScope>(
                          key: const Key('post_publishing_scope_dropdown'),
                          initialValue: publishingScope,
                          decoration: const InputDecoration(
                            labelText: 'نطاق وحالة النشر *',
                            helperText: 'الافتراضي هو مسودة لحين مراجعة المالك وتأكيده الصريح.',
                          ),
                          items: PublishingScope.values.map((s) {
                            return DropdownMenuItem(
                              value: s,
                              child: Text(s.labelArabic),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() => publishingScope = val);
                            }
                          },
                        ),
                      ),

                      if (publishingScope ==
                          PublishingScope.selectedKingdoms) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.amber.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'حدد الممالك المخولة بالاطلاع على هذا المحتوى:',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: availableKingdoms.map((k) {
                                  final isSelected = selectedKingdoms.contains(
                                    k,
                                  );
                                  return FilterChip(
                                    key: Key('kingdom_chip_$k'),
                                    label: Text('المملكة $k'),
                                    selected: isSelected,
                                    selectedColor: AppColors.primaryGold
                                        .withValues(alpha: 0.3),
                                    onSelected: (selected) {
                                      setModalState(() {
                                        if (selected) {
                                          selectedKingdoms.add(k);
                                        } else {
                                          selectedKingdoms.remove(k);
                                        }
                                      });
                                    },
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      key: const Key('custom_kingdom_input'),
                                      controller: customKingdomCtrl,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                        labelText: 'إضافة رقم مملكة أخرى',
                                        hintText: 'مثال: 555',
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    key: const Key('add_custom_kingdom_btn'),
                                    icon: const Icon(
                                      Icons.add_circle,
                                      color: AppColors.primaryGold,
                                    ),
                                    tooltip: 'إضافة المملكة',
                                    onPressed: () {
                                      final k = int.tryParse(
                                        customKingdomCtrl.text.trim(),
                                      );
                                      if (k != null && k > 0) {
                                        setModalState(() {
                                          selectedKingdoms.add(k);
                                          if (!availableKingdoms.contains(k)) {
                                            availableKingdoms.add(k);
                                            availableKingdoms.sort();
                                          }
                                          customKingdomCtrl.clear();
                                        });
                                      }
                                    },
                                  ),
                                ],
                              ),
                              if (selectedKingdoms.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    'الممالك المحددة حالياً: ${selectedKingdoms.join(", ")}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.primaryGold,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),

                      // اختيار وضع المعالجة (OCR فقط / AI فقط / هجين OCR + AI)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.blueGrey.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.blueGrey.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.auto_awesome,
                                  size: 16,
                                  color: AppColors.primaryGold,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'وضع المعالجة والتحليل:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: KnowledgeExtractionMode.values.map((m) {
                                final isSel = extractionMode == m;
                                return ChoiceChip(
                                  key: Key('extraction_mode_chip_${m.name}'),
                                  label: Text(
                                    m.labelArabic,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  selected: isSel,
                                  selectedColor: AppColors.primaryGold
                                      .withValues(alpha: 0.3),
                                  onSelected: (selected) {
                                    if (selected) {
                                      setModalState(() => extractionMode = m);
                                    }
                                  },
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              extractionMode.descriptionArabic,
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 7. أزرار بدء الاستخراج والتعرف على الجدول والإدخال اليدوي
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              key: const Key('trigger_image_extraction_btn'),
                              icon: isExtracting
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.psychology),
                              label: Text(
                                croppedImageBytes != null
                                    ? 'استخراج الجدول من الجزء المقصوص'
                                    : 'استخراج المحتوى والجداول من الصورة',
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryBronze,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: isExtracting
                                  ? null
                                  : () async {
                                      if (activeImageBytes == null) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'يرجى اختيار صورة من جهازك أولاً لبدء التحليل والاستخراج.',
                                                ),
                                                backgroundColor:
                                                    Colors.orangeAccent,
                                              ),
                                            );
                                        return;
                                      }

                                      setModalState(() {
                                        isExtracting = true;
                                        processState =
                                            ImageExtractionProcessState
                                                .analyzing;
                                      });
                                      try {
                                        final cand = await _extractionEngine
                                            .extract(
                                              imageBytes: activeImageBytes,
                                              fileName:
                                                  pickedFileName ??
                                                  'image_upload.jpg',
                                              hintText: titleCtrl.text.trim(),
                                              publisherName: pubCtrl.text
                                                  .trim(),
                                              explicitType: selectedType,
                                              mode: extractionMode,
                                              aiService: _aiService,
                                            );

                                        setModalState(() {
                                          extractedCandidate = cand;
                                          workingCards = List.from(
                                            cand.extractedCards,
                                          );
                                          workingTable = cand.extractedTable;
                                          currentCardReviewIndex = 0;
                                          isExtracting = false;

                                          if (cand.detectedContentType !=
                                                  selectedType &&
                                              (cand.isHighConfidence ||
                                                  cand.extractedTable != null ||
                                                  cand
                                                      .extractedCards
                                                      .isNotEmpty ||
                                                  cand.detectedContentType ==
                                                      KnowledgeContentType
                                                          .imageOnly)) {
                                            selectedType =
                                                cand.detectedContentType;
                                          }

                                          if (titleCtrl.text.isEmpty &&
                                              cand.detectedTitle.isNotEmpty) {
                                            titleCtrl.text = cand.detectedTitle;
                                          }
                                          if (descCtrl.text.isEmpty &&
                                              cand
                                                  .detectedDescription
                                                  .isNotEmpty) {
                                            descCtrl.text =
                                                cand.detectedDescription;
                                            if (useDescriptionAsKeywords) {
                                              keywordsCtrl.text =
                                                  cand.detectedDescription;
                                            }
                                          }

                                          if (workingCards.isNotEmpty ||
                                              workingTable != null ||
                                              cand.extractedQA.isNotEmpty ||
                                              (cand.rawOcrText
                                                      .trim()
                                                      .isNotEmpty &&
                                                  !cand.rawOcrText.contains(
                                                    'ملف الصورة غير صالح',
                                                  ))) {
                                            processState =
                                                ImageExtractionProcessState
                                                    .completed;
                                          } else {
                                            processState =
                                                ImageExtractionProcessState
                                                    .failed;
                                          }
                                        });
                                      } catch (_) {
                                        setModalState(() {
                                          isExtracting = false;
                                          processState =
                                              ImageExtractionProcessState
                                                  .failed;
                                        });
                                      }
                                    },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              key: const Key('add_table_manually_btn'),
                              icon: const Icon(
                                Icons.table_chart_outlined,
                                size: 18,
                              ),
                              label: const Text('إدخال جدول يدويًا'),
                              onPressed: () {
                                setModalState(() {
                                  workingTable = ExtractedTableCandidate(
                                    detectedTableName: titleCtrl.text.isNotEmpty
                                        ? titleCtrl.text
                                        : 'جدول تطوير جديد',
                                    detectedResources: const ['حديد', 'حجر'],
                                    extractedRows: const [
                                      EvolutionTableRow(
                                        level: 1,
                                        costs: {'حديد': 1000, 'حجر': 500},
                                        isConfirmed: true,
                                      ),
                                    ],
                                    rawOcrText: 'إدخال يدوي بواسطة المالك',
                                  );
                                  selectedType =
                                      KnowledgeContentType.evolutionTable;
                                  processState =
                                      ImageExtractionProcessState.completed;
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              key: const Key('add_card_manually_btn'),
                              icon: const Icon(
                                Icons.add_circle_outline,
                                size: 18,
                              ),
                              label: const Text('إضافة بطاقة يدويًا'),
                              onPressed: () {
                                setModalState(() {
                                  final newCard = EvolutionCardRecord(
                                    id: 'card_man_${DateTime.now().microsecondsSinceEpoch}_${workingCards.length + 1}',
                                    cardOrder: workingCards.length + 1,
                                    cardName:
                                        'بطاقة جديدة ${workingCards.length + 1}',
                                    fullAttributes: '',
                                    specialEffect: '',
                                    isConfirmed: false,
                                  );
                                  workingCards.add(newCard);
                                  currentCardReviewIndex =
                                      workingCards.length - 1;
                                  selectedType =
                                      KnowledgeContentType.cardProperties;
                                  processState =
                                      ImageExtractionProcessState.completed;
                                });
                              },
                            ),
                          ),
                        ],
                      ),

                      // 8. مراجعة وتعديل الجدول المستخرج أو البطاقات
                      if (workingTable != null) ...[
                        const Divider(height: 24),
                        EvolutionTableReviewWidget(
                          tableCandidate: workingTable!,
                          levelCostMeaning: levelCostMeaning,
                          onTableChanged: (updatedCand) {
                            setModalState(() {
                              workingTable = updatedCand;
                            });
                          },
                          onLevelMeaningChanged: (newMeaning) {
                            setModalState(() {
                              levelCostMeaning = newMeaning;
                            });
                          },
                          rawOcrText: workingTable!.rawOcrText,
                        ),
                      ],

                      if (workingCards.isNotEmpty) ...[
                        const Divider(height: 24),
                        const Text(
                          'مراجعة وتأكيد البطاقات المستخرجة:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryGold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.black12,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'البطاقة ${currentCardReviewIndex + 1} من ${workingCards.length}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.arrow_forward),
                                        tooltip: 'السابق',
                                        onPressed: currentCardReviewIndex > 0
                                            ? () => setModalState(
                                                () => currentCardReviewIndex--,
                                              )
                                            : null,
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.arrow_back),
                                        tooltip: 'التالي',
                                        onPressed:
                                            currentCardReviewIndex <
                                                workingCards.length - 1
                                            ? () => setModalState(
                                                () => currentCardReviewIndex++,
                                              )
                                            : null,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Builder(
                                builder: (_) {
                                  final card =
                                      workingCards[currentCardReviewIndex];
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      TextFormField(
                                        key: const Key(
                                          'review_card_name_input',
                                        ),
                                        initialValue: card.cardName,
                                        decoration: const InputDecoration(
                                          labelText: 'اسم البطاقة',
                                        ),
                                        onChanged: (val) {
                                          workingCards[currentCardReviewIndex] =
                                              card.copyWith(cardName: val);
                                        },
                                      ),
                                      const SizedBox(height: 6),
                                      TextFormField(
                                        key: const Key(
                                          'review_card_attributes_input',
                                        ),
                                        initialValue: card.fullAttributes,
                                        decoration: const InputDecoration(
                                          labelText: 'الخصائص الكاملة',
                                        ),
                                        onChanged: (val) {
                                          workingCards[currentCardReviewIndex] =
                                              card.copyWith(
                                                fullAttributes: val,
                                              );
                                        },
                                      ),
                                      const SizedBox(height: 6),
                                      TextFormField(
                                        key: const Key(
                                          'review_card_effect_input',
                                        ),
                                        initialValue: card.specialEffect,
                                        decoration: const InputDecoration(
                                          labelText: 'التأثير الخاص',
                                        ),
                                        onChanged: (val) {
                                          workingCards[currentCardReviewIndex] =
                                              card.copyWith(specialEffect: val);
                                        },
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          KeyedSubtree(
                                            key: const Key(
                                              'confirm_card_checkbox',
                                            ),
                                            child: Checkbox(
                                              key: const Key(
                                                'confirm_card_item_checkbox',
                                              ),
                                              value: card.isConfirmed,
                                              onChanged: (val) {
                                                setModalState(() {
                                                  workingCards[currentCardReviewIndex] =
                                                      card.copyWith(
                                                        isConfirmed:
                                                            val == true,
                                                      );
                                                });
                                              },
                                            ),
                                          ),
                                          const Text(
                                            'تأكيد صحة هذا السجل بعد المراجعة الصريحة',
                                          ),
                                          const Spacer(),
                                          IconButton(
                                            key: const Key(
                                              'delete_current_card_btn',
                                            ),
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              size: 18,
                                              color: Colors.redAccent,
                                            ),
                                            tooltip: 'حذف هذه البطاقة',
                                            onPressed: () {
                                              setModalState(() {
                                                workingCards.removeAt(
                                                  currentCardReviewIndex,
                                                );
                                                if (currentCardReviewIndex >=
                                                        workingCards.length &&
                                                    currentCardReviewIndex >
                                                        0) {
                                                  currentCardReviewIndex--;
                                                }
                                              });
                                            },
                                          ),
                                        ],
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 12),

                      // خيارات ما سيظهر للاعبين قبل الاعتماد
                      const Text(
                        'خيارات ما سيظهر للاعبين:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      CheckboxListTile(
                        dense: true,
                        title: const Text('إظهار الصورة المرجعية'),
                        value: displayOptions['showImage'],
                        onChanged: (v) => setModalState(
                          () => displayOptions['showImage'] = v == true,
                        ),
                      ),
                      CheckboxListTile(
                        dense: true,
                        title: const Text('إظهار الخصائص والتأثيرات'),
                        value: displayOptions['showAttributes'],
                        onChanged: (v) => setModalState(
                          () => displayOptions['showAttributes'] = v == true,
                        ),
                      ),
                      CheckboxListTile(
                        dense: true,
                        title: const Text('إظهار الأسئلة والأجوبة التفاعلية'),
                        value: displayOptions['showQA'],
                        onChanged: (v) => setModalState(
                          () => displayOptions['showQA'] = v == true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('إلغاء'),
                ),
                OutlinedButton(
                  key: const Key('save_post_as_draft_btn'),
                  onPressed: () =>
                      performSave(EvolutionTableStatus.draft, const []),
                  child: const Text('حفظ كمسودة'),
                ),
                OutlinedButton(
                  key: const Key('save_post_as_hidden_btn'),
                  onPressed: () =>
                      performSave(EvolutionTableStatus.hidden, const []),
                  child: const Text('حفظ كمخفي'),
                ),
                if (publishingScope == PublishingScope.selectedKingdoms)
                  ElevatedButton(
                    key: const Key('publish_selected_kingdoms_btn'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryGold,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: selectedKingdoms.isEmpty
                        ? null
                        : () => performSave(
                            EvolutionTableStatus.published,
                            selectedKingdoms.toList(),
                          ),
                    child: Text(
                      selectedKingdoms.isEmpty
                          ? 'اختر ممالك للنشر'
                          : 'نشر للممالك (${selectedKingdoms.join(", ")})',
                    ),
                  )
                else
                  ElevatedButton(
                    key: const Key('publish_post_btn'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.statusSuccess,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () =>
                        performSave(EvolutionTableStatus.published, const []),
                    child: const Text('اعتماد ونشر للجميع'),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildProcessStatusIndicator(ImageExtractionProcessState state) {
    switch (state) {
      case ImageExtractionProcessState.noImage:
        return Container(
          key: const Key('extraction_status_no_image'),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.grey.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
          ),
          child: const Row(
            children: [
              Icon(Icons.info_outline, size: 16, color: Colors.grey),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'الحالة: لم يتم اختيار صورة',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      case ImageExtractionProcessState.imageSelected:
        return Container(
          key: const Key('extraction_status_image_selected'),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.blue.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.blueAccent.withValues(alpha: 0.5)),
          ),
          child: const Row(
            children: [
              Icon(Icons.image_outlined, size: 16, color: Colors.blueAccent),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'الحالة: صورة مختارة - اضغط «استخراج المحتوى» أو أدخل البيانات يدوياً',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.blueAccent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      case ImageExtractionProcessState.analyzing:
        return Container(
          key: const Key('extraction_status_analyzing'),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.amber.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
          ),
          child: const Row(
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.amber,
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'الحالة: جارٍ التحليل واستخراج البيانات من الصورة...',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.amber,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      case ImageExtractionProcessState.completed:
        return Container(
          key: const Key('extraction_status_completed'),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.green.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.green.withValues(alpha: 0.5)),
          ),
          child: const Row(
            children: [
              Icon(Icons.check_circle_outline, size: 16, color: Colors.green),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'الحالة: اكتمل التحليل - يرجى مراجعة وتأكيد البيانات المستخرجة',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.green,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      case ImageExtractionProcessState.failed:
        return Container(
          key: const Key('extraction_status_failed'),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.red.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 16,
                color: Colors.redAccent,
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'الحالة: تعذر استخراج بيانات واضحة من هذه الصورة تلقائياً. تم توفير خيار الإدخال اليدوي أدناه لتسجيل بيانات البطاقات أو المحتوى بدقة.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.redAccent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
    }
  }

  Future<String?> _savePostToRepository({
    required String title,
    required String description,
    required String publisher,
    required String categoryId,
    required KnowledgeContentType contentType,
    required List<String> keywords,
    required List<EvolutionCardRecord> cards,
    required List<KnowledgeQAItem> qaItems,
    required EvolutionTableStatus status,
    required Map<String, bool> displayOptions,
    List<int> targetKingdoms = const [],
    ExtractedTableCandidate? tableCandidate,
    LevelCostMeaning levelCostMeaning = LevelCostMeaning.transitionToLevel,
    Uint8List? imageBytes,
    String? referenceImageBase64,
    String? imageFileName,
    String? associatedPersonName,
    String? tableId,
    String? rawOcrText,
    String? existingStoragePath,
  }) async {
    final effectiveTitle = title.isNotEmpty ? title : 'منشور مستخرج';
    final effectivePublisher = publisher.isNotEmpty
        ? publisher
        : 'الناشر الرسمي';
    final sessionUserId = SupabaseAuthService.instance.currentSession.userId;
    final isCloudRepo =
        _repo is SupabaseKnowledgeRepository && _repo.isCloudAvailable;
    final hasValidUuid = SupabaseKnowledgeRepository.isValidUuid(sessionUserId);

    // 0. التحقق الصارم من هوية المالك للنشر السحابي
    if (isCloudRepo &&
        (status == EvolutionTableStatus.published ||
            status == EvolutionTableStatus.hidden)) {
      if (!hasValidUuid) {
        throw UnauthorizedOperationException(
          message:
              'تعذر النشر السحابي: لا توجد جلسة موثقة لمالك النظام بمعرّف UUID صالح في Supabase. '
              'الجلسة الحالية (${sessionUserId.isNotEmpty ? sessionUserId : "غير مسجل"}) محددة كحساب محلي أو تجريبي. '
              'يجب تسجيل الدخول الفعلي بحساب المالك السحابي للنشر في السحابة، ولا يُسمح باستخدام معرّفات وهمية أو بديلة.',
          operation: 'cloud_publish_knowledge_post',
          role: AppRole.owner,
        );
      }
    }

    final currentOwnerId = sessionUserId.isNotEmpty
        ? sessionUserId
        : 'local_owner';
    final postId = 'post_${DateTime.now().microsecondsSinceEpoch}';

    // 1. إدارة الصورة السحابية: إعادة استخدام المسار المرفوع مسبقاً أو رفع الصورة الجديدة
    String? storageFingerprint;
    String? effectiveBase64 = referenceImageBase64;
    String? uploadedStoragePath = existingStoragePath;

    if (existingStoragePath != null && existingStoragePath.isNotEmpty) {
      storageFingerprint = 'storage:$existingStoragePath';
      effectiveBase64 = null;
    } else if (imageBytes != null &&
        imageBytes.isNotEmpty &&
        imageFileName != null &&
        isCloudRepo &&
        hasValidUuid) {
      final cloudRepo = _repo;
      try {
        final ext = imageFileName.contains('.')
            ? imageFileName.split('.').last.toLowerCase()
            : 'jpg';
        final uploadResult = await cloudRepo.uploadImage(
          bytes: imageBytes,
          fileName: imageFileName,
          postId: postId,
          extension: ext,
        );
        if (uploadResult.isSuccess && uploadResult.storagePath != null) {
          storageFingerprint = 'storage:${uploadResult.storagePath!}';
          uploadedStoragePath = uploadResult.storagePath;
          effectiveBase64 = null;
          debugPrint(
            '[KnowledgeScreen] Image uploaded to Storage: ${uploadResult.storagePath}',
          );
        } else {
          if (uploadResult.diagnosticError != null) {
            throw uploadResult.diagnosticError!;
          }
          throw Exception(
            uploadResult.errorMessage ?? 'فشل رفع الصورة إلى Supabase Storage',
          );
        }
      } catch (e) {
        debugPrint('[KnowledgeScreen] Storage upload exception: $e');
        rethrow;
      }
    }

    final fingerprint =
        storageFingerprint ??
        (referenceImageBase64 != null
            ? 'img_fp_${referenceImageBase64.hashCode.abs()}_${referenceImageBase64.length}'
            : null);

    // 2. إذا كان هناك جدول مستخرج (evolutionTable)، حفظه وربطه في قاعدة الجداول
    String? effectiveTableId = tableId;
    if (tableCandidate != null &&
        (contentType == KnowledgeContentType.evolutionTable ||
            tableCandidate.extractedRows.isNotEmpty)) {
      effectiveTableId ??= 'tbl_${DateTime.now().microsecondsSinceEpoch}';
      try {
        final evoTable = EvolutionTable(
          id: effectiveTableId,
          tableName: tableCandidate.detectedTableName,
          categoryId: categoryId,
          evolutionType: 'building',
          levelMeaning: levelCostMeaning,
          resources: tableCandidate.detectedResources,
          rates: [
            const EvolutionRate(
              id: 'r_std',
              name: 'بدون تخفيض',
              rateType: EvolutionRateType.calculatedDiscount,
              discountPercentage: 0.0,
            ),
          ],
          rows: tableCandidate.extractedRows,
          status: status,
          imageFileName: imageFileName ?? 'table.png',
          referenceImageBase64: effectiveBase64,
          createdAt: DateTime.now().toUtc(),
          updatedAt: DateTime.now().toUtc(),
          ownerUserId: currentOwnerId,
        );
        await LocalEvolutionTableRepository().saveTable(
          evoTable,
          callerRole: AppRole.owner,
        );
      } catch (e) {
        debugPrint(
          '[KnowledgeScreen] Note: local evolution table save fallback: $e',
        );
      }
    }

    final post = KnowledgePost(
      id: postId,
      title: effectiveTitle,
      description: description,
      publisherName: effectivePublisher,
      categoryId: categoryId,
      contentType: contentType,
      referenceImageBase64: effectiveBase64,
      imageFileName: imageFileName,
      imageFingerprint: fingerprint,
      associatedPersonName: associatedPersonName?.trim().isNotEmpty == true
          ? associatedPersonName!.trim()
          : null,
      keywords: keywords,
      status: status,
      cards: cards,
      qaItems: qaItems,
      displayOptions: displayOptions,
      targetKingdoms: targetKingdoms,
      tableId: effectiveTableId,
      rawOcrText: rawOcrText ?? '',
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
      ownerUserId: currentOwnerId,
    );

    await _repo.savePost(post, callerRole: AppRole.owner);
    return uploadedStoragePath;
  }

  /// ترحيل البيانات المحلية إلى Supabase (يظهر فقط عند الاتصال السحابي)
  Future<void> _runCloudMigration() async {
    if (_repo is! SupabaseKnowledgeRepository) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'الترحيل السحابي يتطلب اتصال Supabase. يعمل النظام حالياً بوضع محلي.',
            ),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    setState(() => _isLoading = true);
    try {
      final errors = await _repo.migrateLocalDataToCloud(
        callerRole: AppRole.owner,
      );
      await _verifyAccessAndLoad();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              errors.isEmpty
                  ? '✓ اكتمل الترحيل السحابي بنجاح — جميع البيانات المحلية مزامنة الآن.'
                  : 'اكتمل الترحيل مع ${errors.length} تحذير — راجع السجل للتفاصيل.',
            ),
            backgroundColor: errors.isEmpty ? Colors.green : Colors.orange,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطأ أثناء الترحيل السحابي: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (!_isAuthorized) {
      return Scaffold(
        appBar: AppBar(title: const Text('الوصول محجوب')),
        body: const Center(
          child: Text('عذراً: هذه الشاشة مخصصة لمالك النظام فقط.'),
        ),
      );
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة مكتبة الصور والمعلومات (مالك النظام)'),
        actions: [
          if (_repo is SupabaseKnowledgeRepository)
            IconButton(
              key: const Key('owner_cloud_migration_btn'),
              tooltip: 'ترحيل البيانات المحلية إلى Supabase',
              icon: const Icon(Icons.cloud_sync_rounded),
              onPressed: _runCloudMigration,
            ),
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
      floatingActionButton: KeyedSubtree(
        key: const Key('owner_upload_image_fab'),
        child: FloatingActionButton.extended(
          key: const Key('owner_add_image_for_extraction_fab'),
          icon: const Icon(Icons.add_photo_alternate_rounded),
          label: const Text('إضافة صورة لاستخراج البيانات'),
          backgroundColor: AppColors.primaryBronze,
          foregroundColor: Colors.white,
          onPressed: _showUploadAndExtractDialog,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // بطاقة الترويسة الرئيسية البارزة لإضافة الصور واستخراج البيانات
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.primaryBronze.withValues(alpha: 0.25),
                  isDark ? AppColors.darkSurface : AppColors.lightSurface,
                ],
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.primaryGold.withValues(alpha: 0.4),
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final textColumn = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'إدارة ومكتبة الصور والمعلومات',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryGold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'ارفع صور بطاقات الحرب، جداول التطوير، أو الأسئلة والأجوبة مع دعم PNG, JPG, WebP وحفظ المسودات.',
                      style: TextStyle(fontSize: 12, color: textMuted),
                    ),
                  ],
                );

                final actionButton = Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      key: const Key('knowledge_open_unified_import_btn'),
                      icon: const Icon(Icons.input_rounded, size: 18),
                      label: const Text(
                        'مركز استيراد البيانات (نص / JSON / صورة)',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.teal.shade800,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => EvolutionTableEditorScreen(
                              categories: const [],
                              repository: LocalEvolutionTableRepository(),
                              onSaved: _verifyAccessAndLoad,
                              openUnifiedImportOnStart: true,
                            ),
                          ),
                        );
                      },
                    ),
                    KeyedSubtree(
                      key: const Key('owner_upload_image_header_btn'),
                      child: ElevatedButton.icon(
                        key: const Key('owner_add_image_for_extraction_btn'),
                        icon: const Icon(Icons.add_photo_alternate_rounded),
                        label: const Text(
                          'إضافة صورة لاستخراج البيانات',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryGold,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                        ),
                        onPressed: _showUploadAndExtractDialog,
                      ),
                    ),
                  ],
                );

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.add_photo_alternate_rounded,
                          size: 36,
                          color: AppColors.primaryGold,
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: textColumn),
                      ],
                    ),
                    const SizedBox(height: 12),
                    actionButton,
                  ],
                );
              },
            ),
          ),

          // شريط الأزرار الرئيسية
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              KeyedSubtree(
                key: const Key('owner_add_image_for_extraction_row_btn'),
                child: ElevatedButton.icon(
                  key: const Key('open_upload_post_dialog_btn'),
                  icon: const Icon(Icons.add_photo_alternate_rounded),
                  label: const Text('إضافة صورة لاستخراج البيانات'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBronze,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _showUploadAndExtractDialog,
                ),
              ),
              OutlinedButton.icon(
                key: const Key('open_create_category_dialog_btn'),
                icon: const Icon(Icons.create_new_folder),
                label: const Text('إنشاء مجموعة'),
                onPressed: () => _showCreateCategoryDialog(),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // قائمة المنشورات الحالية
          const Text(
            'المنشورات والصور المعتمدة والمسودات:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 10),

          ..._posts.map((p) {
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: p.isPublished
                      ? AppColors.statusSuccess.withValues(alpha: 0.5)
                      : Colors.grey.withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          p.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: p.isPublished
                              ? AppColors.statusSuccess.withValues(alpha: 0.2)
                              : Colors.amber.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          p.status.labelArabic,
                          style: TextStyle(
                            color: p.isPublished
                                ? AppColors.statusSuccess
                                : Colors.amber,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'الناشر: ${p.publisherName} | النوع: ${p.contentType.labelArabic}',
                    style: TextStyle(color: textMuted, fontSize: 12),
                  ),
                  if (p.associatedPersonName != null &&
                      p.associatedPersonName!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.person,
                          size: 14,
                          color: AppColors.primaryGold,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            'الشخص المرتبط: ${p.associatedPersonName}',
                            style: const TextStyle(
                              color: AppColors.primaryGold,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (p.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      p.description,
                      style: TextStyle(color: textMuted, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 10),

                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TextButton.icon(
                        icon: const Icon(
                          Icons.drive_file_move_outlined,
                          size: 16,
                        ),
                        label: const Text('نقل لمجموعة أخرى'),
                        onPressed: () => _showTransferPostDialog(p),
                      ),
                      if ((p.referenceImageBase64 != null &&
                              p.referenceImageBase64!.isNotEmpty) ||
                          (p.imageUrl != null && p.imageUrl!.isNotEmpty)) ...[
                        TextButton.icon(
                          icon: const Icon(Icons.photo_outlined, size: 16),
                          label: const Text('معاينة الصورة الأصلية'),
                          onPressed: () {
                            ReferenceImageViewerDialog.show(
                              context,
                              title: p.title,
                              imageFileName: p.imageFileName,
                              imageBase64: p.referenceImageBase64,
                              imageUrl: p.imageUrl,
                            );
                          },
                        ),
                      ],
                      if (p.status != EvolutionTableStatus.hidden)
                        TextButton(
                          child: const Text(
                            'إخفاء',
                            style: TextStyle(color: Colors.redAccent),
                          ),
                          onPressed: () async {
                            await _repo.updatePostStatus(
                              p.id,
                              EvolutionTableStatus.hidden,
                              callerRole: AppRole.owner,
                            );
                            _verifyAccessAndLoad();
                          },
                        ),
                      if (p.status == EvolutionTableStatus.draft ||
                          p.status == EvolutionTableStatus.hidden)
                        ElevatedButton(
                          child: const Text('نشر للجميع'),
                          onPressed: () async {
                            await _repo.updatePostStatus(
                              p.id,
                              EvolutionTableStatus.published,
                              callerRole: AppRole.owner,
                            );
                            _verifyAccessAndLoad();
                          },
                        ),
                      IconButton(
                        key: Key('delete_post_btn_${p.id}'),
                        icon: const Icon(
                          Icons.delete_forever,
                          color: Colors.redAccent,
                          size: 20,
                        ),
                        tooltip:
                            'حذف المنشور نهائياً من الفرونت إند والباك إند',
                        onPressed: () => _confirmDeletePost(p),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Future<void> _confirmDeletePost(KnowledgePost post) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('حذف المنشور نهائياً'),
          ],
        ),
        content: Text(
          'هل أنت متأكد من حذف منشور "${post.title}" نهائياً؟ سيتم حذفه من الواجهة ومن قاعدة بيانات Supabase والتخزين السحابي.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف نهائي'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _repo.deletePost(
        post.id,
        callerRole: AppRole.owner,
        permanent: true,
      );
      setState(() {
        _posts.removeWhere((p) => p.id == post.id);
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم حذف منشور "${post.title}" نهائياً من الفرونت والباك إند.',
            ),
            backgroundColor: AppColors.statusSuccess,
          ),
        );
      }
    }
  }
}
