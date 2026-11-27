import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../theme.dart';

/// نتيجة عملية قص الصورة
@immutable
class ImageCropResult {
  final Uint8List croppedBytes;
  final int originalWidth;
  final int originalHeight;
  final int croppedWidth;
  final int croppedHeight;
  final Rect cropRectRatio; // النسب المئوية [0..1]

  const ImageCropResult({
    required this.croppedBytes,
    required this.originalWidth,
    required this.originalHeight,
    required this.croppedWidth,
    required this.croppedHeight,
    required this.cropRectRatio,
  });
}

/// نافذة قص الصور التفاعلية لمالك النظام لتحديد منطقة الجدول قبل الاستخراج
class ImageCropperDialog extends StatefulWidget {
  final Uint8List imageBytes;
  final String fileName;

  const ImageCropperDialog({
    super.key,
    required this.imageBytes,
    required this.fileName,
  });

  /// عرض النافذة واسترجاع بايتات الصورة المقصوصة
  static Future<ImageCropResult?> show(
    BuildContext context, {
    required Uint8List imageBytes,
    required String fileName,
  }) {
    return showDialog<ImageCropResult>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) =>
          ImageCropperDialog(imageBytes: imageBytes, fileName: fileName),
    );
  }

  /// دالة مساعدة لقص بايتات الصورة برمجياً وفق إحداثيات نسبية [0..1]
  static Future<Uint8List> cropBytes({
    required Uint8List bytes,
    required Rect cropRectRatio,
  }) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;

    final origW = image.width.toDouble();
    final origH = image.height.toDouble();

    final srcX = (cropRectRatio.left * origW).clamp(0.0, origW - 1.0);
    final srcY = (cropRectRatio.top * origH).clamp(0.0, origH - 1.0);
    final srcW = (cropRectRatio.width * origW).clamp(1.0, origW - srcX);
    final srcH = (cropRectRatio.height * origH).clamp(1.0, origH - srcY);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final srcRect = Rect.fromLTWH(srcX, srcY, srcW, srcH);
    final dstRect = Rect.fromLTWH(0, 0, srcW, srcH);

    canvas.drawImageRect(image, srcRect, dstRect, Paint()..isAntiAlias = true);

    final picture = recorder.endRecording();
    final croppedImg = await picture.toImage(srcW.toInt(), srcH.toInt());
    final byteData = await croppedImg.toByteData(
      format: ui.ImageByteFormat.png,
    );

    return byteData!.buffer.asUint8List();
  }

  @override
  State<ImageCropperDialog> createState() => _ImageCropperDialogState();
}

class _ImageCropperDialogState extends State<ImageCropperDialog> {
  ui.Image? _decodedImage;
  bool _isLoading = true;
  bool _isProcessingCrop = false;

  // نسب القص [0.0 .. 1.0]
  double _cropLeft = 0.0;
  double _cropTop = 0.0;
  double _cropRight = 1.0;
  double _cropBottom = 1.0;

  @override
  void initState() {
    super.initState();
    _decodeImage();
  }

  Future<void> _decodeImage() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.imageBytes);
      final frame = await codec.getNextFrame();
      if (mounted) {
        setState(() {
          _decodedImage = frame.image;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _applyPreset(double left, double top, double right, double bottom) {
    setState(() {
      _cropLeft = left.clamp(0.0, 0.8);
      _cropTop = top.clamp(0.0, 0.8);
      _cropRight = right.clamp(_cropLeft + 0.1, 1.0);
      _cropBottom = bottom.clamp(_cropTop + 0.1, 1.0);
    });
  }

  Future<void> _confirmCrop() async {
    if (_decodedImage == null) return;
    setState(() => _isProcessingCrop = true);

    try {
      final cropRatio = Rect.fromLTRB(
        _cropLeft,
        _cropTop,
        _cropRight,
        _cropBottom,
      );
      final croppedBytes = await ImageCropperDialog.cropBytes(
        bytes: widget.imageBytes,
        cropRectRatio: cropRatio,
      );

      final origW = _decodedImage!.width;
      final origH = _decodedImage!.height;
      final croppedW = (cropRatio.width * origW).toInt();
      final croppedH = (cropRatio.height * origH).toInt();

      if (mounted) {
        Navigator.of(context).pop(
          ImageCropResult(
            croppedBytes: croppedBytes,
            originalWidth: origW,
            originalHeight: origH,
            croppedWidth: croppedW,
            croppedHeight: croppedH,
            cropRectRatio: cropRatio,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessingCrop = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('فشل قص الصورة: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.crop_rounded, color: AppColors.primaryGold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'قص وتحديد منطقة الجدول (${widget.fileName})',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 620,
        child: _isLoading
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                ),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'حدد منطقة الجدول بدقة لاستبعاد الأزرار والإعلانات والنصوص الجانبية لتحقيق أعلى دقة استخراج OCR:',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 10),

                    // أزرار الضبط المسبق السريع
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          icon: const Icon(Icons.fullscreen, size: 14),
                          label: const Text(
                            'كامل الصورة (100%)',
                            style: TextStyle(fontSize: 11),
                          ),
                          onPressed: () => _applyPreset(0.0, 0.0, 1.0, 1.0),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.crop_square, size: 14),
                          label: const Text(
                            'استبعاد الحواف (10%)',
                            style: TextStyle(fontSize: 11),
                          ),
                          onPressed: () => _applyPreset(0.05, 0.05, 0.95, 0.95),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(
                            Icons.vertical_align_center,
                            size: 14,
                          ),
                          label: const Text(
                            'وسط الصورة (الجدول المركزي)',
                            style: TextStyle(fontSize: 11),
                          ),
                          onPressed: () => _applyPreset(0.05, 0.20, 0.95, 0.85),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.arrow_downward, size: 14),
                          label: const Text(
                            'النصف السفلي',
                            style: TextStyle(fontSize: 11),
                          ),
                          onPressed: () => _applyPreset(0.0, 0.40, 1.0, 1.0),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // منطقة المعاينة البصرية مع إطار القص المظلل
                    Container(
                      height: 260,
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white24),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: LayoutBuilder(
                        builder: (ctx, constraints) {
                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.memory(
                                widget.imageBytes,
                                fit: BoxFit.contain,
                              ),
                              // تظليل الأجزاء المستبعدة
                              CustomPaint(
                                painter: _CropOverlayPainter(
                                  cropLeft: _cropLeft,
                                  cropTop: _cropTop,
                                  cropRight: _cropRight,
                                  cropBottom: _cropBottom,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),

                    // عناصر التحكم بنسب القص (أعلى، أسفل، يمين، يسار)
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
                          const Text(
                            'ضبط حدود القص يدوياً:',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryGold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const SizedBox(
                                width: 70,
                                child: Text(
                                  'من الأعلى:',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                              Expanded(
                                child: Slider(
                                  value: _cropTop,
                                  min: 0.0,
                                  max: (_cropBottom - 0.05).clamp(0.0, 0.95),
                                  onChanged: (v) =>
                                      setState(() => _cropTop = v),
                                ),
                              ),
                              Text(
                                '${(_cropTop * 100).toInt()}%',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              const SizedBox(
                                width: 70,
                                child: Text(
                                  'من الأسفل:',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                              Expanded(
                                child: Slider(
                                  value: _cropBottom,
                                  min: (_cropTop + 0.05).clamp(0.05, 1.0),
                                  max: 1.0,
                                  onChanged: (v) =>
                                      setState(() => _cropBottom = v),
                                ),
                              ),
                              Text(
                                '${(_cropBottom * 100).toInt()}%',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              const SizedBox(
                                width: 70,
                                child: Text(
                                  'من اليمين:',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                              Expanded(
                                child: Slider(
                                  value: _cropRight,
                                  min: (_cropLeft + 0.05).clamp(0.05, 1.0),
                                  max: 1.0,
                                  onChanged: (v) =>
                                      setState(() => _cropRight = v),
                                ),
                              ),
                              Text(
                                '${(_cropRight * 100).toInt()}%',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              const SizedBox(
                                width: 70,
                                child: Text(
                                  'من اليسار:',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                              Expanded(
                                child: Slider(
                                  value: _cropLeft,
                                  min: 0.0,
                                  max: (_cropRight - 0.05).clamp(0.0, 0.95),
                                  onChanged: (v) =>
                                      setState(() => _cropLeft = v),
                                ),
                              ),
                              Text(
                                '${(_cropLeft * 100).toInt()}%',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: _isProcessingCrop
              ? null
              : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        ElevatedButton.icon(
          key: const Key('confirm_crop_btn'),
          icon: _isProcessingCrop
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check, size: 16),
          label: const Text('اعتماد القص واستخراج الجدول'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryGold,
            foregroundColor: Colors.black,
          ),
          onPressed: (_isLoading || _isProcessingCrop) ? null : _confirmCrop,
        ),
      ],
    );
  }
}

/// رسام تظليل الأجزاء المقصوصة من الصورة
class _CropOverlayPainter extends CustomPainter {
  final double cropLeft;
  final double cropTop;
  final double cropRight;
  final double cropBottom;

  _CropOverlayPainter({
    required this.cropLeft,
    required this.cropTop,
    required this.cropRight,
    required this.cropBottom,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final cropRect = Rect.fromLTRB(
      cropLeft * w,
      cropTop * h,
      cropRight * w,
      cropBottom * h,
    );

    final dimPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.55)
      ..style = PaintingStyle.fill;

    // تظليل 4 مناطق حول مستطيل القص
    canvas.drawRect(Rect.fromLTRB(0, 0, w, cropRect.top), dimPaint); // Top
    canvas.drawRect(
      Rect.fromLTRB(0, cropRect.bottom, w, h),
      dimPaint,
    ); // Bottom
    canvas.drawRect(
      Rect.fromLTRB(0, cropRect.top, cropRect.left, cropRect.bottom),
      dimPaint,
    ); // Left
    canvas.drawRect(
      Rect.fromLTRB(cropRect.right, cropRect.top, w, cropRect.bottom),
      dimPaint,
    ); // Right

    // إطار مستطيل القص المحدد
    final borderPaint = Paint()
      ..color = AppColors.primaryGold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawRect(cropRect, borderPaint);

    // زوايا توضيحية للمستطيل
    final cornerPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5;
    const cornerLen = 12.0;

    // Top-Left
    canvas.drawLine(
      cropRect.topLeft,
      cropRect.topLeft + const Offset(cornerLen, 0),
      cornerPaint,
    );
    canvas.drawLine(
      cropRect.topLeft,
      cropRect.topLeft + const Offset(0, cornerLen),
      cornerPaint,
    );

    // Top-Right
    canvas.drawLine(
      cropRect.topRight,
      cropRect.topRight + const Offset(-cornerLen, 0),
      cornerPaint,
    );
    canvas.drawLine(
      cropRect.topRight,
      cropRect.topRight + const Offset(0, cornerLen),
      cornerPaint,
    );

    // Bottom-Left
    canvas.drawLine(
      cropRect.bottomLeft,
      cropRect.bottomLeft + const Offset(cornerLen, 0),
      cornerPaint,
    );
    canvas.drawLine(
      cropRect.bottomLeft,
      cropRect.bottomLeft + const Offset(0, -cornerLen),
      cornerPaint,
    );

    // Bottom-Right
    canvas.drawLine(
      cropRect.bottomRight,
      cropRect.bottomRight + const Offset(-cornerLen, 0),
      cornerPaint,
    );
    canvas.drawLine(
      cropRect.bottomRight,
      cropRect.bottomRight + const Offset(0, -cornerLen),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CropOverlayPainter oldDelegate) {
    return oldDelegate.cropLeft != cropLeft ||
        oldDelegate.cropTop != cropTop ||
        oldDelegate.cropRight != cropRight ||
        oldDelegate.cropBottom != cropBottom;
  }
}
