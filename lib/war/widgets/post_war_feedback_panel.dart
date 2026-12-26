import 'package:flutter/material.dart';

import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../services/post_war_feedback_service.dart';

/// لوحة ملاحظات واعتراضات ما بعد الحرب
class PostWarFeedbackPanel extends StatefulWidget {
  final String warId;
  final int kingdomNumber;
  final String currentUserId;
  final String currentUserName;
  final AppRole currentRole;
  final Set<AssistantPermission> assistantPermissions;

  const PostWarFeedbackPanel({
    super.key,
    required this.warId,
    required this.kingdomNumber,
    required this.currentUserId,
    required this.currentUserName,
    required this.currentRole,
    this.assistantPermissions = const {},
  });

  @override
  State<PostWarFeedbackPanel> createState() => _PostWarFeedbackPanelState();
}

class _PostWarFeedbackPanelState extends State<PostWarFeedbackPanel> {
  final _service = PostWarFeedbackService.instance;
  final _contentCtrl = TextEditingController();
  PostWarFeedbackCategory _category = PostWarFeedbackCategory.note;
  bool _isAnonymous = false;

  @override
  void initState() {
    super.initState();
    _service.addListener(_onChanged);
  }

  @override
  void dispose() {
    _service.removeListener(_onChanged);
    _contentCtrl.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  bool get _canReview =>
      widget.currentRole == AppRole.coordinator ||
      widget.currentRole == AppRole.kingdomOwner ||
      (widget.currentRole == AppRole.assistantCoordinator &&
          widget.assistantPermissions.contains(
            AssistantPermission.reviewAndApprove,
          ));

  String _formatUtcGmt(DateTime dt) {
    final u = dt.toUtc();
    return '${u.year}-${u.month.toString().padLeft(2, '0')}-${u.day.toString().padLeft(2, '0')} '
        '${u.hour.toString().padLeft(2, '0')}:${u.minute.toString().padLeft(2, '0')} GMT';
  }

  Future<void> _submit() async {
    final text = _contentCtrl.text.trim();
    if (text.isEmpty) return;
    try {
      await _service.submitFeedback(
        warId: widget.warId,
        kingdomNumber: widget.kingdomNumber,
        category: _category,
        content: text,
        isAnonymous: _isAnonymous,
        authorUserId: widget.currentUserId,
        authorDisplayName: widget.currentUserName,
        authorRole: widget.currentRole,
      );
      _contentCtrl.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إرسال الملاحظة وحفظ وقت الإرسال.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر الإرسال: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.currentRole == AppRole.owner) {
      return const SizedBox.shrink();
    }

    final entries = _service.getFeedbackForWar(
      warId: widget.warId,
      viewerUserId: widget.currentUserId,
      viewerRole: widget.currentRole,
      assistantPermissions: widget.assistantPermissions,
    );

    return Card(
      key: const Key('post_war_feedback_panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.rate_review_outlined, color: AppColors.lightPrimary),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'ملاحظات واعتراضات ما بعد الحرب',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text('ملاحظة'),
                  selected: _category == PostWarFeedbackCategory.note,
                  onSelected: (_) =>
                      setState(() => _category = PostWarFeedbackCategory.note),
                ),
                ChoiceChip(
                  label: const Text('اعتراض'),
                  selected: _category == PostWarFeedbackCategory.objection,
                  onSelected: (_) => setState(
                    () => _category = PostWarFeedbackCategory.objection,
                  ),
                ),
                FilterChip(
                  key: const Key('feedback_anonymous_toggle'),
                  label: const Text('إرسال بصورة مجهولة'),
                  selected: _isAnonymous,
                  onSelected: (v) => setState(() => _isAnonymous = v),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('feedback_content_input'),
              controller: _contentCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'اكتب ملاحظتك أو اعتراضك بعد الحرب...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: ElevatedButton.icon(
                key: const Key('feedback_submit_btn'),
                onPressed: _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.lightPrimary,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.send, size: 16),
                label: const Text('إرسال'),
              ),
            ),
            const Divider(height: 20),
            if (entries.isEmpty)
              const Text(
                'لا توجد ملاحظات أو اعتراضات مسجلة حتى الآن.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: entries.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final item = entries[index];
                  final isObj =
                      item.category == PostWarFeedbackCategory.objection;
                  return Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: (isObj
                                ? AppColors.statusDanger
                                : AppColors.lightPrimary)
                            .withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              isObj ? 'اعتراض' : 'ملاحظة',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isObj
                                    ? AppColors.statusDanger
                                    : AppColors.lightPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                item.isAnonymous
                                    ? 'مجهول الهوية'
                                    : (item.authorDisplayName ?? 'عضو'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                _formatUtcGmt(item.submittedAtUtc),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(item.content, style: const TextStyle(fontSize: 13)),
                        if (_canReview &&
                            item.reviewStatus ==
                                PostWarFeedbackStatus.pending) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: OutlinedButton(
                              onPressed: () => _service.reviewFeedback(
                                feedbackId: item.id,
                                nextStatus: PostWarFeedbackStatus.reviewed,
                                reviewerUserId: widget.currentUserId,
                                reviewerRole: widget.currentRole,
                                assistantPermissions:
                                    widget.assistantPermissions,
                              ),
                              child: const Text(
                                'تأكيد المراجعة',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                        ] else if (item.reviewStatus !=
                            PostWarFeedbackStatus.pending) ...[
                          const SizedBox(height: 4),
                          const Text(
                            'الحالة: تمت المراجعة',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.lightPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
