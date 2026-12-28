import 'package:flutter/material.dart';

import '../../theme.dart';

/// عنصر خيار داخل القائمة المنبثقة الموحدة المدمجة
class CompactPopupOption<T> {
  final T value;
  final String label;
  final String? subtitle;
  final IconData? icon;
  final bool isNumeric;

  const CompactPopupOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.icon,
    this.isNumeric = false,
  });
}

/// قائمة منبثقة موحدة ومدمجة للاستخدام عبر كامل المنصة:
/// - عرض محدود ومناسب للمحتوى (لا تملأ عرض الشاشة بالكامل دون داعٍ)
/// - ارتفاع محدود مع تمرير داخلي للقوائم الطويلة
/// - فواصل واضحة بين الخيارات وتمييز الخيار المحدد بالأزرق الملكي
/// - دعم الاختيار الفردي والمتعدد
/// - دعم البحث السريع داخل القوائم الطويلة
/// - لا تعيد بناء الصفحة الخلفية عند الفتح
Future<T?> showCompactSingleSelectDialog<T>({
  required BuildContext context,
  required String title,
  required List<CompactPopupOption<T>> options,
  T? selectedValue,
  bool? enableSearch,
  String searchHint = 'ابحث...',
  double maxWidth = 300,
  double maxHeight = 340,
}) {
  final showSearch = enableSearch ?? options.length >= 12;
  return showDialog<T>(
    context: context,
    barrierColor: Colors.black26,
    builder: (ctx) => _CompactSelectDialogBody<T>(
      title: title,
      options: options,
      selectedValues: selectedValue == null ? const [] : [selectedValue],
      multiSelect: false,
      showSearch: showSearch,
      searchHint: searchHint,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    ),
  );
}

Future<List<T>?> showCompactMultiSelectDialog<T>({
  required BuildContext context,
  required String title,
  required List<CompactPopupOption<T>> options,
  List<T> selectedValues = const [],
  bool? enableSearch,
  String searchHint = 'ابحث...',
  double maxWidth = 320,
  double maxHeight = 380,
}) {
  final showSearch = enableSearch ?? options.length >= 10;
  return showDialog<List<T>>(
    context: context,
    barrierColor: Colors.black26,
    builder: (ctx) => _CompactSelectDialogBody<T>(
      title: title,
      options: options,
      selectedValues: selectedValues,
      multiSelect: true,
      showSearch: showSearch,
      searchHint: searchHint,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    ),
  );
}

/// قائمة منبثقة صغيرة تظهر بالقرب من زر/حقل عند النقر (مناسبة للأرقام أو الخيارات القصيرة)
Future<T?> showCompactAnchoredMenu<T>({
  required BuildContext context,
  required List<CompactPopupOption<T>> options,
  T? selectedValue,
  double maxWidth = 240,
  double maxHeight = 280,
}) async {
  final renderBox = context.findRenderObject() as RenderBox?;
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  if (renderBox == null || overlay == null) {
    return showCompactSingleSelectDialog<T>(
      context: context,
      title: 'اختر',
      options: options,
      selectedValue: selectedValue,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    );
  }

  final offset = renderBox.localToGlobal(Offset.zero, ancestor: overlay);
  final position = RelativeRect.fromLTRB(
    offset.dx,
    offset.dy + renderBox.size.height + 2,
    overlay.size.width - offset.dx - renderBox.size.width,
    overlay.size.height - offset.dy,
  );

  final isDark = Theme.of(context).brightness == Brightness.dark;
  final primary = isDark ? const Color(0xFF5A9DF2) : AppColors.lightPrimary;
  final dividerColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;

  return showMenu<T>(
    context: context,
    position: position,
    constraints: BoxConstraints(
      minWidth: 110,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    ),
    elevation: 4,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(color: dividerColor),
    ),
    items: [
      for (var i = 0; i < options.length; i++) ...[
        PopupMenuItem<T>(
          value: options[i].value,
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (options[i].icon != null) ...[
                Icon(
                  options[i].icon,
                  size: 16,
                  color: options[i].value == selectedValue ? primary : null,
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: options[i].isNumeric
                    ? Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          options[i].label,
                          style: AppTheme.numericStyle(
                            context,
                            fontSize: 13.5,
                            fontWeight: options[i].value == selectedValue
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ).copyWith(
                            color: options[i].value == selectedValue
                                ? primary
                                : null,
                          ),
                        ),
                      )
                    : Text(
                        options[i].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: options[i].value == selectedValue
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: options[i].value == selectedValue
                              ? primary
                              : null,
                        ),
                      ),
              ),
              if (options[i].value == selectedValue) ...[
                const SizedBox(width: 8),
                Icon(Icons.check, size: 15, color: primary),
              ],
            ],
          ),
        ),
        if (i < options.length - 1) const PopupMenuDivider(height: 1),
      ],
    ],
  );
}

class _CompactSelectDialogBody<T> extends StatefulWidget {
  final String title;
  final List<CompactPopupOption<T>> options;
  final List<T> selectedValues;
  final bool multiSelect;
  final bool showSearch;
  final String searchHint;
  final double maxWidth;
  final double maxHeight;

  const _CompactSelectDialogBody({
    required this.title,
    required this.options,
    required this.selectedValues,
    required this.multiSelect,
    required this.showSearch,
    required this.searchHint,
    required this.maxWidth,
    required this.maxHeight,
  });

  @override
  State<_CompactSelectDialogBody<T>> createState() =>
      _CompactSelectDialogBodyState<T>();
}

class _CompactSelectDialogBodyState<T>
    extends State<_CompactSelectDialogBody<T>> {
  late final Set<T> _selected = Set<T>.from(widget.selectedValues);
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<CompactPopupOption<T>> get _filtered {
    if (_query.isEmpty) return widget.options;
    final q = _query.toLowerCase();
    return widget.options
        .where(
          (o) =>
              o.label.toLowerCase().contains(q) ||
              (o.subtitle?.toLowerCase().contains(q) ?? false),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? const Color(0xFF5A9DF2) : AppColors.lightPrimary;
    final softBg = isDark ? const Color(0xFF1A2D4A) : AppColors.lightPrimarySoft;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final items = _filtered;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: borderColor),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: widget.maxWidth,
            maxHeight: widget.maxHeight,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 14, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints.tightFor(
                        width: 32,
                        height: 32,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              if (widget.showSearch)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _query = v.trim()),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: widget.searchHint,
                      isDense: true,
                      prefixIcon: const Icon(Icons.search, size: 17),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
              Divider(height: 1, color: borderColor),
              Flexible(
                child: items.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(18),
                        child: Text(
                          'لا توجد خيارات مطابقة',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12.5),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: items.length,
                        separatorBuilder: (_, _) =>
                            Divider(height: 1, color: borderColor),
                        itemBuilder: (_, index) {
                          final opt = items[index];
                          final isSelected = _selected.contains(opt.value);
                          return InkWell(
                            onTap: () {
                              if (widget.multiSelect) {
                                setState(() {
                                  if (isSelected) {
                                    _selected.remove(opt.value);
                                  } else {
                                    _selected.add(opt.value);
                                  }
                                });
                              } else {
                                Navigator.of(context).pop(opt.value);
                              }
                            },
                            child: Container(
                              color: isSelected ? softBg : Colors.transparent,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              child: Row(
                                children: [
                                  if (widget.multiSelect) ...[
                                    Icon(
                                      isSelected
                                          ? Icons.check_box
                                          : Icons.check_box_outline_blank,
                                      size: 18,
                                      color: isSelected ? primary : null,
                                    ),
                                    const SizedBox(width: 8),
                                  ] else if (opt.icon != null) ...[
                                    Icon(
                                      opt.icon,
                                      size: 16,
                                      color: isSelected ? primary : null,
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        opt.isNumeric
                                            ? Directionality(
                                                textDirection:
                                                    TextDirection.ltr,
                                                child: Text(
                                                  opt.label,
                                                  style: AppTheme.numericStyle(
                                                    context,
                                                    fontSize: 13.5,
                                                    fontWeight: isSelected
                                                        ? FontWeight.w700
                                                        : FontWeight.w500,
                                                  ).copyWith(
                                                    color: isSelected
                                                        ? primary
                                                        : null,
                                                  ),
                                                ),
                                              )
                                            : Text(
                                                opt.label,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: isSelected
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: isSelected
                                                      ? primary
                                                      : null,
                                                ),
                                              ),
                                        if (opt.subtitle != null &&
                                            opt.subtitle!.isNotEmpty)
                                          Text(
                                            opt.subtitle!,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: isDark
                                                  ? AppColors.darkTextSecondary
                                                  : AppColors
                                                      .lightTextSecondary,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (!widget.multiSelect && isSelected)
                                    Icon(
                                      Icons.check,
                                      size: 16,
                                      color: primary,
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
              if (widget.multiSelect) ...[
                Divider(height: 1, color: borderColor),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('إلغاء'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () =>
                            Navigator.of(context).pop(_selected.toList()),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.lightPrimary,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(72, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        child: Text('تأكيد (${_selected.length})'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
