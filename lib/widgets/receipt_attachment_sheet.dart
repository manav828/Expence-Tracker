import 'package:expense_tracker/widgets/walkthrough.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import '../services/cloudflare_r2_service.dart';
import '../services/file_picker_service.dart';
import '../services/app_permission_service.dart';
import '../core/theme/app_colors.dart';

class ReceiptAttachmentSheet extends StatefulWidget {
  final String? initialUrl;

  final String? groupId;
  const ReceiptAttachmentSheet({super.key, this.initialUrl, this.groupId});

  @override
  State<ReceiptAttachmentSheet> createState() => _ReceiptAttachmentSheetState();
}

class _ReceiptAttachmentSheetState extends State<ReceiptAttachmentSheet> {
  bool _isUploading = false;
  String? _previewUrl;

  static const _primaryColor = AppColors.primary;

  @override
  void initState() {
    super.initState();
    _previewUrl = widget.initialUrl;
  }

  Future<void> _pickAndUploadReceipt({bool useCamera = false}) async {
    final bool hasPermission;
    if (useCamera) {
      hasPermission = await AppPermissionService.requestCameraPermission(
        context,
        reason: 'take a photo of your receipt',
      );
    } else {
      hasPermission = await AppPermissionService.requestPhotosPermission(
        context,
        reason: 'select a receipt photo from your gallery',
      );
    }

    if (!hasPermission || !mounted) return;

    setState(() => _isUploading = true);
    try {
      final picked = await pickImageFile(useCamera: useCamera);
      if (picked == null) {
        if (mounted) {
          setState(() => _isUploading = false);
        }
        return;
      }

      final url = await CloudflareR2Service.instance.uploadImage(
        bytes: picked.bytes,
        folder:
            widget.groupId == null
                ? 'receipts'
                : 'private-split-receipts/${widget.groupId}',
        extension: picked.extension,
      );

      if (mounted) {
        if (url != null) {
          setState(() {
            _previewUrl = url;
            _isUploading = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Receipt uploaded successfully!'),
              backgroundColor: _primaryColor,
            ),
          );
        } else {
          setState(() => _isUploading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to upload receipt. Please try again.'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Upload failed. Please try again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 44,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            Row(
              children: [
                Icon(
                  Icons.receipt_long,
                  color: AppPalette.adapt(
                    context,
                    AppColors.primary,
                    AppColorRole.accent,
                  ),
                  size: 22,
                ),
                const SizedBox(width: 10),
                Text(
                  'Attach Bill & Receipt',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF212510),
                      AppColorRole.text,
                    ),
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Upload an image or take a photo of your receipt.',
              style: TextStyle(
                fontSize: 13,
                color: AppPalette.adapt(
                  context,
                  Color(0xFF64748B),
                  AppColorRole.muted,
                ),
              ),
            ),
            const SizedBox(height: 20),

            if (_isUploading) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 36),
                decoration: BoxDecoration(
                  color: AppPalette.adapt(
                    context,
                    const Color(0xFFF8FAFC),
                    AppColorRole.subtle,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppPalette.adapt(
                      context,
                      const Color(0xFFE2E8F0),
                      AppColorRole.subtle,
                    ),
                  ),
                ),
                child: Column(
                  children: [
                    SizedBox(
                      width: 32,
                      height: 32,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: _primaryColor,
                      ),
                    ),
                    SizedBox(height: 14),
                    Text(
                      'Uploading receipt...',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF212510),
                          AppColorRole.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              // Action Buttons Row: Take Photo + Upload from Device
              Row(
                children: [
                  // Option 1: Take Photo
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _pickAndUploadReceipt(useCamera: true),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 20,
                          horizontal: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.adapt(
                            context,
                            const Color(0xFFF4F3DF),
                            AppColorRole.subtle,
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppPalette.adapt(
                              context,
                              const Color(0xFFC6D99B),
                              AppColorRole.accentFill,
                            ),
                            width: 1.2,
                          ),
                        ),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFFEFF0D8),
                                  AppColorRole.accentFill,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.camera_alt_rounded,
                                color: AppPalette.adapt(
                                  context,
                                  AppColors.primary,
                                  AppColorRole.accent,
                                ),
                                size: 26,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Take Photo',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFF212510),
                                  AppColorRole.text,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Use camera',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFF64748B),
                                  AppColorRole.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  // Option 2: Upload from Device
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _pickAndUploadReceipt(useCamera: false),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 20,
                          horizontal: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.adapt(
                            context,
                            const Color(0xFFF8FAFC),
                            AppColorRole.subtle,
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppPalette.adapt(
                              context,
                              const Color(0xFFE2E8F0),
                              AppColorRole.subtle,
                            ),
                            width: 1.2,
                          ),
                        ),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFFF1F5F9),
                                  AppColorRole.subtle,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.file_upload_outlined,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFF0F172A),
                                  AppColorRole.text,
                                ),
                                size: 26,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Upload File',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFF212510),
                                  AppColorRole.text,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Gallery / files',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFF64748B),
                                  AppColorRole.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],

            // Preview Section
            if (_previewUrl != null && _previewUrl!.isNotEmpty) ...[
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Receipt Preview',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF64748B),
                        AppColorRole.muted,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _previewUrl = null),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'Change',
                      style: TextStyle(
                        color: Colors.red,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: 180,
                  width: double.infinity,
                  color: AppPalette.adapt(
                    context,
                    const Color(0xFFF1F5F9),
                    AppColorRole.subtle,
                  ),
                  child: ReceiptImage(
                    _previewUrl!,
                    fit: BoxFit.contain,
                    errorBuilder:
                        (_, __, ___) => const Center(
                          child: Text(
                            'Failed to load image preview',
                            style: TextStyle(color: Colors.red, fontSize: 13),
                          ),
                        ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => Navigator.pop(context, _previewUrl),
                  child: const Text(
                    'Attach This Receipt',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Full screen interactive zoomable image viewer for receipts
class FullScreenReceiptViewer extends StatelessWidget {
  final String imageUrl;
  final String title;

  const FullScreenReceiptViewer({
    super.key,
    required this.imageUrl,
    this.title = 'Bill / Receipt',
  });

  static void show(
    BuildContext context, {
    required String imageUrl,
    String title = 'Bill / Receipt',
  }) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.9),
      builder: (_) => FullScreenReceiptViewer(imageUrl: imageUrl, title: title),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Walkthrough('receipt', child: Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(12),
      child: Stack(
        fit: StackFit.loose,
        children: [
          Center(
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: ReceiptImage(
                  imageUrl,
                  fit: BoxFit.contain,
                  loadingBuilder: (_, child, progress) {
                    if (progress == null) return child;
                    return const SizedBox(
                      width: 100,
                      height: 100,
                      child: Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      ),
                    );
                  },
                  errorBuilder:
                      (_, __, ___) => Container(
                        padding: const EdgeInsets.all(32),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade900,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.broken_image,
                              color: Colors.white70,
                              size: 48,
                            ),
                            SizedBox(height: 12),
                            Text(
                              'Could not load receipt photo',
                              style: TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                ),
              ),
            ),
          ),

          // Top Header Bar
          Positioned(
            top: 10,
            left: 10,
            right: 10,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.receipt_long,
                        color: Colors.white,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                TourTip(1, 'Review your receipt', 'Pinch to zoom and drag to inspect the details. Close the receipt here when you finish.', child: IconButton(
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.6),
                  ),
                  icon: const Icon(Icons.close, color: Colors.white, size: 20),
                  onPressed: () => Navigator.pop(context),
                )),
              ],
            ),
          ),
        ],
      ),
    ));
  }
}

class ReceiptImage extends StatefulWidget {
  const ReceiptImage(
    this.reference, {
    super.key,
    required this.fit,
    required this.errorBuilder,
    this.loadingBuilder,
  });
  final String reference;
  final BoxFit fit;
  final ImageErrorWidgetBuilder errorBuilder;
  final ImageLoadingBuilder? loadingBuilder;
  @override
  State<ReceiptImage> createState() => _ReceiptImageState();
}

class _ReceiptImageState extends State<ReceiptImage> {
  late Future<String> _url = _resolve();
  Future<String> _resolve() async {
    final ref = widget.reference;
    if (ref.startsWith('r2-private:'))
      return CloudflareR2Service.instance.receiptUrl(ref);
    if (Uri.tryParse(ref)?.scheme == 'https') return ref; // legacy links
    throw StateError('Invalid receipt');
  }

  @override
  void didUpdateWidget(ReceiptImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reference != widget.reference) _url = _resolve();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _url,
    builder: (context, state) {
      if (state.connectionState != ConnectionState.done)
        return const Center(child: CircularProgressIndicator());
      if (!state.hasData)
        return widget.errorBuilder(
          context,
          StateError('Receipt unavailable'),
          null,
        );
      return Image.network(
        state.requireData,
        fit: widget.fit,
        loadingBuilder: widget.loadingBuilder,
        errorBuilder: widget.errorBuilder,
      );
    },
  );
}
