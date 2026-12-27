import 'package:flutter/material.dart';

import '../../theme.dart';

/// تعريف عمود في الجدول الموحد القابل للتمرير وتثبيت العمود الأول ودعم الأعمدة المتفرعة
class UnifiedTableColumn<T> {
  final String id;
  final String label;
  final String? groupLabel;
  final double width;
  final bool isNumeric;
  final Comparable? Function(T item)? sortValue;
  final Widget Function(BuildContext context, T item) cellBuilder;
  final String? footerText;

  const UnifiedTableColumn({
    required this.id,
    required this.label,
    this.groupLabel,
    this.width = 110,
    this.isNumeric = false,
    this.sortValue,
    required this.cellBuilder,
    this.footerText,
  });
}

/// جدول بيانات موحد مضغوط يدعم:
/// - تثبيت العمود الأول (مثل عمود الاسم) على الهاتف والشاشات الضيقة
/// - التمرير الأفقي لبقية الأعمدة
/// - الأعمدة المتفرعة (Group Headers)
/// - الفرز والبحث المدمج وصف الإجماليات
/// - أرقام سوداء Tabular Figures في الوضع الفاتح وتباين عالٍ في الداكن
class UnifiedDataTable<T> extends StatefulWidget {
  final List<T> items;
  final List<UnifiedTableColumn<T>> columns;
  final bool pinFirstColumn;
  final bool searchable;
  final String searchHint;
  final bool Function(T item, String normalizedQuery)? searchMatcher;
  final bool showTotalsRow;
  final String emptyMessage;
  final void Function(T item)? onRowTap;
  final bool allowColumnReorder;

  const UnifiedDataTable({
    super.key,
    required this.items,
    required this.columns,
    this.pinFirstColumn = true,
    this.searchable = false,
    this.searchHint = 'ابحث في الجدول...',
    this.searchMatcher,
    this.showTotalsRow = false,
    this.emptyMessage = 'لا توجد بيانات للعرض',
    this.onRowTap,
    this.allowColumnReorder = false,
  });

  @override
  State<UnifiedDataTable<T>> createState() => _UnifiedDataTableState<T>();
}

class _UnifiedDataTableState<T> extends State<UnifiedDataTable<T>> {
  final _fixed = ScrollController();
  final _body = ScrollController();
  bool _linking = false;
  void _mirror(ScrollController from, ScrollController to) {
    if (_linking ||
        !from.hasClients ||
        !to.hasClients ||
        !to.position.hasContentDimensions) {
      return;
    }
    final y = from.offset.clamp(0.0, to.position.maxScrollExtent);
    if (y == to.offset) return;
    _linking = true;
    try {
      to.jumpTo(y);
    } finally {
      _linking = false;
    }
  }

  @override
  void dispose() {
    _fixed.dispose();
    _body.dispose();
    super.dispose();
  }

  String _searchQuery = '';
  String? _sortColumnId;
  bool _sortAscending = true;
  late List<String> _columnOrder;

  @override
  void initState() {
    super.initState();
    _fixed.addListener(() => _mirror(_fixed, _body));
    _body.addListener(() => _mirror(_body, _fixed));
    _columnOrder = widget.columns.map((c) => c.id).toList();
  }

  @override
  void didUpdateWidget(covariant UnifiedDataTable<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.columns.length != widget.columns.length) {
      _columnOrder = widget.columns.map((c) => c.id).toList();
    }
  }

  List<UnifiedTableColumn<T>> get _orderedColumns {
    final byId = {for (final c in widget.columns) c.id: c};
    final result = <UnifiedTableColumn<T>>[];
    for (final id in _columnOrder) {
      final col = byId.remove(id);
      if (col != null) result.add(col);
    }
    result.addAll(byId.values);
    return result;
  }

  void _moveScrollColumn(int indexInScrollCols, int delta) {
    final cols = _orderedColumns;
    final hasPinned = widget.pinFirstColumn && cols.length > 1;
    final globalIdx = hasPinned ? indexInScrollCols + 1 : indexInScrollCols;
    final targetIdx = globalIdx + delta;
    final minIdx = hasPinned ? 1 : 0;
    if (targetIdx < minIdx || targetIdx >= cols.length) return;
    setState(() {
      _columnOrder = cols.map((c) => c.id).toList();
      final item = _columnOrder.removeAt(globalIdx);
      _columnOrder.insert(targetIdx, item);
    });
  }

  List<T> get _processedItems {
    var list = List<T>.from(widget.items);
    if (widget.searchable &&
        _searchQuery.trim().isNotEmpty &&
        widget.searchMatcher != null) {
      final q = _searchQuery.trim().toLowerCase();
      list = list.where((item) => widget.searchMatcher!(item, q)).toList();
    }
    if (_sortColumnId != null) {
      final col = widget.columns
          .where((c) => c.id == _sortColumnId)
          .firstOrNull;
      if (col != null && col.sortValue != null) {
        list.sort((a, b) {
          final va = col.sortValue!(a);
          final vb = col.sortValue!(b);
          if (va == null && vb == null) return 0;
          if (va == null) return 1;
          if (vb == null) return -1;
          final cmp = Comparable.compare(va, vb);
          return _sortAscending ? cmp : -cmp;
        });
      }
    }
    return list;
  }

  void _toggleSort(UnifiedTableColumn<T> col) {
    if (col.sortValue == null) return;
    setState(() {
      if (_sortColumnId == col.id) {
        _sortAscending = !_sortAscending;
      } else {
        _sortColumnId = col.id;
        _sortAscending = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final headerBg = isDark
        ? AppColors.darkSurfaceSubtle
        : AppColors.lightSurfaceSubtle;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final textMuted = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final rows = _processedItems;
    final bodyHeight = (rows.length * 44.0).clamp(
      0.0,
      MediaQuery.sizeOf(context).height * 0.52,
    );
    final orderedCols = _orderedColumns;
    final hasGroups = orderedCols.any((c) => c.groupLabel != null);
    final hasPinned = widget.pinFirstColumn && orderedCols.length > 1;
    final pinnedCol = hasPinned ? orderedCols.first : null;
    final scrollCols = hasPinned ? orderedCols.sublist(1) : orderedCols;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.searchable) ...[
          TextField(
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              hintText: widget.searchHint,
              prefixIcon: const Icon(Icons.search, size: 18),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 10,
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (widget.allowColumnReorder && scrollCols.length > 1) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(scrollCols.length, (i) {
                final col = scrollCols[i];
                return Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6, bottom: 6),
                  child: Chip(
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    label: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (i > 0)
                          InkWell(
                            onTap: () => _moveScrollColumn(i, -1),
                            child: const Icon(Icons.chevron_left, size: 16),
                          ),
                        Text(col.label, style: const TextStyle(fontSize: 11)),
                        if (i < scrollCols.length - 1)
                          InkWell(
                            onTap: () => _moveScrollColumn(i, 1),
                            child: const Icon(Icons.chevron_right, size: 16),
                          ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
        if (rows.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border),
            ),
            child: Text(
              widget.emptyMessage,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: textMuted),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (pinnedCol != null)
                  Container(
                    width: pinnedCol.width,
                    decoration: BoxDecoration(
                      border: BorderDirectional(
                        end: BorderSide(color: border, width: 1.5),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (hasGroups)
                          _buildGroupHeaderCell(
                            pinnedCol.groupLabel ?? '',
                            pinnedCol.width,
                            headerBg,
                            border,
                            textMuted,
                          ),
                        _buildHeaderCell(
                          pinnedCol,
                          headerBg,
                          border,
                          textPrimary,
                        ),
                        SizedBox(
                          key: ValueKey(rows.length),
                          height: bodyHeight,
                          child: ListView.builder(
                            primary: false,
                            controller: _fixed,
                            itemExtent: 44,
                            itemCount: rows.length,
                            itemBuilder: (context, i) => _buildDataCell(
                              context,
                              pinnedCol,
                              rows[i],
                              border,
                              onTap: widget.onRowTap == null
                                  ? null
                                  : () => widget.onRowTap!(rows[i]),
                            ),
                          ),
                        ),
                        if (widget.showTotalsRow)
                          _buildFooterCell(
                            pinnedCol,
                            headerBg,
                            border,
                            textPrimary,
                          ),
                      ],
                    ),
                  ),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (hasGroups)
                          Row(
                            children: scrollCols
                                .map(
                                  (col) => _buildGroupHeaderCell(
                                    col.groupLabel ?? '',
                                    col.width,
                                    headerBg,
                                    border,
                                    textMuted,
                                  ),
                                )
                                .toList(),
                          ),
                        Row(
                          children: scrollCols
                              .map(
                                (col) => _buildHeaderCell(
                                  col,
                                  headerBg,
                                  border,
                                  textPrimary,
                                ),
                              )
                              .toList(),
                        ),
                        SizedBox(
                          width: scrollCols.fold<double>(
                            0,
                            (sum, col) => sum + col.width,
                          ),
                          key: ValueKey(rows.length),
                          height: bodyHeight,
                          child: ListView.builder(
                            key: const Key('unified_table_rows'),
                            primary: false,
                            controller: _body,
                            itemExtent: 44,
                            itemCount: rows.length,
                            itemBuilder: (context, i) {
                              final item = rows[i];
                              return InkWell(
                                onTap: widget.onRowTap == null
                                    ? null
                                    : () => widget.onRowTap!(item),
                                child: Row(
                                  children: [
                                    for (final col in scrollCols)
                                      _buildDataCell(
                                        context,
                                        col,
                                        item,
                                        border,
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        if (widget.showTotalsRow)
                          Row(
                            children: scrollCols
                                .map(
                                  (col) => _buildFooterCell(
                                    col,
                                    headerBg,
                                    border,
                                    textPrimary,
                                  ),
                                )
                                .toList(),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildGroupHeaderCell(
    String label,
    double width,
    Color bg,
    Color border,
    Color textColor,
  ) {
    return Container(
      width: width,
      height: 28,
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          bottom: BorderSide(color: border),
          left: BorderSide(color: border.withValues(alpha: 0.5)),
        ),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
      ),
    );
  }

  Widget _buildHeaderCell(
    UnifiedTableColumn<T> col,
    Color bg,
    Color border,
    Color textColor,
  ) {
    final isSorted = _sortColumnId == col.id;
    return InkWell(
      onTap: col.sortValue != null ? () => _toggleSort(col) : null,
      child: Container(
        width: col.width,
        height: 38,
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: bg,
          border: Border(
            bottom: BorderSide(color: border),
            left: BorderSide(color: border.withValues(alpha: 0.5)),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                col.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ),
            if (col.sortValue != null)
              Icon(
                isSorted
                    ? (_sortAscending
                          ? Icons.arrow_upward
                          : Icons.arrow_downward)
                    : Icons.unfold_more,
                size: 14,
                color: isSorted
                    ? AppColors.lightPrimary
                    : textColor.withValues(alpha: 0.5),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDataCell(
    BuildContext context,
    UnifiedTableColumn<T> col,
    T item,
    Color border, {
    VoidCallback? onTap,
  }) {
    final cell = Container(
      width: col.width,
      height: 44,
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: border.withValues(alpha: 0.6)),
          left: BorderSide(color: border.withValues(alpha: 0.3)),
        ),
      ),
      child: col.isNumeric
          ? Directionality(
              textDirection: TextDirection.ltr,
              child: DefaultTextStyle.merge(
                style: AppTheme.numericStyle(context, fontSize: 13),
                child: col.cellBuilder(context, item),
              ),
            )
          : col.cellBuilder(context, item),
    );
    if (onTap != null) {
      return InkWell(onTap: onTap, child: cell);
    }
    return cell;
  }

  Widget _buildFooterCell(
    UnifiedTableColumn<T> col,
    Color bg,
    Color border,
    Color textColor,
  ) {
    return Container(
      width: col.width,
      height: 36,
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          top: BorderSide(color: border),
          left: BorderSide(color: border.withValues(alpha: 0.5)),
        ),
      ),
      child: Directionality(
        textDirection: col.isNumeric ? TextDirection.ltr : TextDirection.rtl,
        child: Text(
          col.footerText ?? '—',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: col.isNumeric
              ? AppTheme.numericStyle(
                  context,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                )
              : TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
        ),
      ),
    );
  }
}
