import 'package:flutter/material.dart';

import '../../theme.dart';
import '../services/card_order_service.dart';

/// نافذة تخصيص وترتيب بطاقات الواجهة [REQ-53]
class CustomizeCardsOrderDialog extends StatefulWidget {
  final CardOrderService? cardOrderService;
  final VoidCallback? onOrderSaved;

  const CustomizeCardsOrderDialog({
    super.key,
    this.cardOrderService,
    this.onOrderSaved,
  });

  @override
  State<CustomizeCardsOrderDialog> createState() =>
      _CustomizeCardsOrderDialogState();
}

class _CustomizeCardsOrderDialogState extends State<CustomizeCardsOrderDialog> {
  late final CardOrderService _service;
  List<String> _currentOrder = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _service = widget.cardOrderService ?? CardOrderService();
    _loadOrder();
  }

  Future<void> _loadOrder() async {
    final order = await _service.getCardOrder();
    if (mounted) {
      setState(() {
        _currentOrder = order;
        _isLoading = false;
      });
    }
  }

  Future<void> _handleReorder(int oldIndex, int newIndex) async {
    setState(() {
      if (oldIndex < newIndex) {
        newIndex -= 1;
      }
      final item = _currentOrder.removeAt(oldIndex);
      _currentOrder.insert(newIndex, item);
    });
  }

  Future<void> _saveOrder() async {
    await _service.saveCardOrder(_currentOrder);
    widget.onOrderSaved?.call();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حفظ ترتيب البطاقات الجديد بنجاح'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
    }
  }

  Future<void> _resetToDefault() async {
    final defaultOrder = await _service.resetToDefault();
    setState(() {
      _currentOrder = defaultOrder;
    });
    widget.onOrderSaved?.call();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تمت استعادة الترتيب الافتراضي للبطاقات'),
          backgroundColor: Colors.blueGrey,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: AppColors.darkSurface,
        title: Row(
          children: const [
            Icon(Icons.swap_vert, color: AppColors.primaryGold),
            SizedBox(width: 8),
            Text(
              'تخصيص ترتيب البطاقات',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          height: 380,
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'اسحب وأفلت لإعادة ترتيب بطاقات قسم الحاسبات والتكتيك حسب أولوياتك:',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ReorderableListView.builder(
                        itemCount: _currentOrder.length,
                        // ignore: deprecated_member_use
                        onReorder: _handleReorder,
                        itemBuilder: (context, index) {
                          final cardId = _currentOrder[index];
                          final title = CalculatorsHubCards.getCardTitle(
                            cardId,
                          );
                          return Card(
                            key: ValueKey(cardId),
                            color: AppColors.darkSurfaceSubtle,
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: const BorderSide(
                                color: AppColors.darkBorder,
                              ),
                            ),
                            child: ListTile(
                              dense: true,
                              leading: Text(
                                '${index + 1}',
                                style: const TextStyle(
                                  color: AppColors.primaryGold,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              title: Text(
                                title,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                ),
                              ),
                              trailing: const Icon(
                                Icons.drag_handle,
                                color: Colors.white38,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
        ),
        actions: [
          TextButton.icon(
            key: const Key('reset_order_btn'),
            onPressed: _resetToDefault,
            icon: const Icon(Icons.restore, size: 16, color: Colors.white60),
            label: const Text(
              'الافتراضي',
              style: TextStyle(color: Colors.white60),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            key: const Key('save_order_btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryGold,
            ),
            onPressed: _saveOrder,
            child: const Text(
              'حفظ الترتيب',
              style: TextStyle(color: Colors.black),
            ),
          ),
        ],
      ),
    );
  }
}
