import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../features/catalog/catalog_image_view.dart';
import '../../features/catalog/catalog_upload_session.dart';
import '../../features/catalog/catalog_image_content.dart';

/// Device images stay in the draft until the existing authorized save runs.
/// Cloud destinations remain HTTPS-only until a scoped upload contract exists.
String? validateImageReference(String? value, {required bool allowLocal}) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return null;
  if (allowLocal && text.startsWith('data:image/')) {
    try {
      if (text.length > catalogUploadMaxBytes * 4 ~/ 3 + 128) {
        return 'حجم الصورة أكبر من 4 ميجابايت.';
      }
      final match = RegExp(
        r'^data:(image/(?:png|jpeg|webp));base64,([A-Za-z0-9+/=]+)$',
      ).firstMatch(text);
      if (match == null) return 'اختر صورة PNG أو JPEG أو WebP.';
      validateCatalogImageBytes(base64Decode(match[2]!), match[1]!);
      return null;
    } on FormatException {
      return 'ملف الصورة غير صالح.';
    }
  }
  final uri = Uri.tryParse(text);
  return uri != null &&
          uri.scheme == 'https' &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty
      ? null
      : 'أدخل رابط HTTPS صالحاً.';
}

class ImageReferenceField extends StatefulWidget {
  const ImageReferenceField({
    super.key,
    required this.controller,
    required this.allowLocal,
    this.label = 'الأيقونة',
    this.selectFile,
    this.uploadImage,
  });
  final TextEditingController controller;
  final bool allowLocal;
  final String label;
  final Future<XFile?> Function()? selectFile;
  final Future<String> Function(Uint8List bytes, String mime, String name)?
  uploadImage;

  @override
  State<ImageReferenceField> createState() => _ImageReferenceFieldState();
}

class _ImageReferenceFieldState extends State<ImageReferenceField> {
  bool busy = false;
  String? error;
  Future<void> choose() async {
    final controller = widget.controller;
    final original = controller.text;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final file =
          await (widget.selectFile?.call() ??
              openFile(
                acceptedTypeGroups: const [
                  XTypeGroup(
                    label: 'صور',
                    extensions: ['png', 'jpg', 'jpeg', 'webp'],
                    mimeTypes: ['image/png', 'image/jpeg', 'image/webp'],
                  ),
                ],
              ));
      if (file == null) return;
      if (await file.length() > catalogUploadMaxBytes) {
        throw const FormatException('image_size');
      }
      final bytes = await file.readAsBytes();
      final mime = bytes.length >= 3 && bytes[0] == 255 && bytes[1] == 216
          ? 'image/jpeg'
          : bytes.isNotEmpty && bytes[0] == 137
          ? 'image/png'
          : 'image/webp';
      await verifyCatalogImageContent(bytes, mime);
      if (!mounted ||
          (!widget.allowLocal && widget.uploadImage == null) ||
          widget.controller != controller ||
          controller.text != original) {
        return;
      }
      final value = widget.allowLocal
          ? 'data:$mime;base64,${base64Encode(bytes)}'
          : await widget.uploadImage!(bytes, mime, file.name);
      if (!mounted ||
          widget.controller != controller ||
          controller.text != original) {
        return;
      }
      controller.text = value;
    } catch (_) {
      if (mounted) {
        setState(
          () => error = widget.allowLocal
              ? 'اختر صورة صالحة بحجم لا يتجاوز 4 ميجابايت.'
              : 'تعذر رفع الصورة. راجع الاتصال وخدمة التخزين المعتمدة.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: widget.controller,
        builder: (context, value, _) {
          final local = value.text.startsWith('data:image/');
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (value.text.isNotEmpty)
                Center(
                  child: SizedBox.square(
                    dimension: 64,
                    child: CatalogImageView(
                      url: value.text,
                      fit: BoxFit.contain,
                      fallback: const Icon(Icons.broken_image_outlined),
                      semanticLabel: widget.label,
                    ),
                  ),
                ),
              if (local)
                TextFormField(
                  key: const ValueKey('selected-image'),
                  readOnly: true,
                  initialValue: 'صورة مختارة من الجهاز',
                  decoration: InputDecoration(labelText: widget.label),
                  validator: (_) => validateImageReference(
                    value.text,
                    allowLocal: widget.allowLocal,
                  ),
                )
              else
                TextFormField(
                  controller: widget.controller,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: widget.label,
                    hintText: 'رابط HTTPS للصورة',
                  ),
                  validator: (v) =>
                      validateImageReference(v, allowLocal: widget.allowLocal),
                ),
              Wrap(
                spacing: 8,
                children: [
                  Tooltip(
                    message: widget.allowLocal || widget.uploadImage != null
                        ? 'اختيار صورة من الجهاز'
                        : 'رفع صور الشركة السحابية يحتاج خدمة تخزين معتمدة؛ استخدم الرابط.',
                    child: OutlinedButton.icon(
                      onPressed:
                          busy ||
                              (!widget.allowLocal && widget.uploadImage == null)
                          ? null
                          : choose,
                      icon: const Icon(Icons.folder_open),
                      label: Text(busy ? 'جارٍ الاختيار' : 'اختيار الأيقونة'),
                    ),
                  ),
                  if (value.text.isNotEmpty)
                    TextButton.icon(
                      onPressed: busy ? null : widget.controller.clear,
                      icon: const Icon(Icons.clear),
                      label: const Text('تغيير أو إزالة'),
                    ),
                ],
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          );
        },
      );
}
