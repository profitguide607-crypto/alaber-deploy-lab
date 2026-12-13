import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:file_selector/file_selector.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/localization/app_strings.dart';
import 'catalog_image_view.dart';
import 'catalog_admin_repository.dart';
import 'package:app/core/widgets/status_snack.dart';

class CatalogImagePanel extends StatefulWidget {
  const CatalogImagePanel({
    required this.companyId,
    required this.productId,
    required this.repository,
    super.key,
  });
  final String companyId;
  final String productId;
  final CatalogAdminRepository repository;

  @override
  State<CatalogImagePanel> createState() => _CatalogImagePanelState();
}

class _CatalogImagePanelState extends State<CatalogImagePanel> {
  late Future<List<dynamic>> _images;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() =>
      _images = widget.repository.images(widget.companyId, widget.productId);

  Future<void> _add() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _ImageFormDialog(),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      if (result['_localPath'] != null) {
        final path = result['_localPath'].toString();
        final clean = {...result}..remove('_localPath');
        await widget.repository.uploadImage(
          widget.companyId,
          widget.productId,
          path,
          _mimeTypeFor(path),
          clean,
        );
      } else {
        await widget.repository.addImage(
          widget.companyId,
          widget.productId,
          result,
        );
      }
      if (!mounted) return;
      setState(() => _reload());
      _message(context.strings.imageRegistered);
    } catch (_) {
      _message(context.strings.networkError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(String imageId) async {
    setState(() => _busy = true);
    try {
      await widget.repository.removeImage(
        widget.companyId,
        widget.productId,
        imageId,
      );
      if (mounted) setState(() => _reload());
    } catch (_) {
      if (mounted) _message(context.strings.networkError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) =>
      showAutoSnack(context, value);

  String _mimeTypeFor(String path) {
    final extension = path.split('.').last.toLowerCase();
    return switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      _ => 'image/jpeg',
    };
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(top: 16),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: FutureBuilder<List<dynamic>>(
        future: _images,
        builder: (context, snapshot) {
          final values = snapshot.data ?? const [];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.strings.productImages,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: context.strings.retry,
                    onPressed: _busy ? null : () => setState(_reload),
                    icon: const Icon(Icons.refresh),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : _add,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(context.strings.addImage),
                  ),
                ],
              ),
              Text(
                context.strings.imageStoragePending,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (snapshot.connectionState == ConnectionState.waiting)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: LinearProgressIndicator(),
                )
              else if (snapshot.hasError)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(context.strings.networkError),
                )
              else if (values.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(context.strings.empty),
                )
              else
                ...values.map(
                  (item) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: _Preview(
                      url: item['url']?.toString(),
                      semanticLabel: item['alt_text']?.toString(),
                    ),
                    title: Text(
                      item['alt_text']?.toString().trim().isNotEmpty == true
                          ? item['alt_text'].toString().trim()
                          : context.strings.imageUrl,
                    ),
                    subtitle: Text(
                      item['is_primary'] == 1
                          ? context.strings.primaryImage
                          : 'Order ${item['sort_order'] ?? 0}',
                    ),
                    trailing: IconButton(
                      tooltip: context.strings.removeImage,
                      onPressed: _busy
                          ? null
                          : () => _remove(item['id'].toString()),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _Preview extends StatelessWidget {
  const _Preview({required this.url, this.semanticLabel});
  final String? url;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: SizedBox.square(
      dimension: 56,
      child: CatalogImageView(
        url: url,
        fit: BoxFit.contain,
        cacheWidth: 112,
        cacheHeight: 112,
        semanticLabel: semanticLabel,
        fallback: const Icon(Icons.broken_image_outlined),
      ),
    ),
  );
}

class CatalogAdminImagePreview extends StatelessWidget {
  const CatalogAdminImagePreview({required this.url, super.key});
  final String url;

  @override
  Widget build(BuildContext context) => CatalogImageView(
    url: url,
    fit: BoxFit.contain,
    cacheWidth: 720,
    cacheHeight: 720,
    semanticLabel: 'Product image',
    fallback: const Icon(Icons.broken_image_outlined),
  );
}

class _ImageFormDialog extends StatefulWidget {
  const _ImageFormDialog();
  @override
  State<_ImageFormDialog> createState() => _ImageFormDialogState();
}

class _ImageFormDialogState extends State<_ImageFormDialog> {
  final _form = GlobalKey<FormState>();
  final _url = TextEditingController();
  final _alt = TextEditingController();
  bool _primary = false;
  String? _localPath;
  bool _selecting = false;
  bool get _desktop =>
      !kIsWeb &&
      const {
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.macOS,
      }.contains(defaultTargetPlatform);

  @override
  void dispose() {
    _url.dispose();
    _alt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.strings.addImage),
    content: Form(
      key: _form,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OutlinedButton.icon(
              onPressed: _selecting ? null : _chooseLocalImage,
              icon: const Icon(Icons.folder_open),
              label: Text(
                _selecting
                    ? 'جارٍ تجهيز الصورة...'
                    : (_desktop
                          ? 'استعراض ملف الصورة دون قص'
                          : 'استعراض ملف وقص الصورة'),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _selecting || _desktop ? null : _chooseCameraImage,
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(
                context.strings.isArabic
                    ? 'التقاط بالكاميرا'
                    : 'Take with camera',
              ),
            ),
            if (_localPath != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'تم تجهيز صورة محلية',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            TextFormField(
              controller: _url,
              decoration: InputDecoration(labelText: context.strings.imageUrl),
              keyboardType: TextInputType.url,
              validator: (value) {
                if (_localPath != null) return null;
                final uri = Uri.tryParse(value?.trim() ?? '');
                return uri != null &&
                        uri.scheme == 'https' &&
                        uri.host.isNotEmpty
                    ? null
                    : context.strings.invalidField;
              },
            ),
            TextFormField(
              controller: _alt,
              decoration: InputDecoration(labelText: context.strings.altText),
              maxLength: 240,
            ),
            CheckboxListTile(
              value: _primary,
              onChanged: (value) => setState(() => _primary = value ?? false),
              title: Text(context.strings.primaryImage),
              contentPadding: EdgeInsets.zero,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.strings.cancel),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(context, {
            'url': _url.text.trim(),
            if (_localPath != null) '_localPath': _localPath,
            if (_alt.text.trim().isNotEmpty) 'altText': _alt.text.trim(),
            if (_primary) 'isPrimary': true,
          });
        },
        child: Text(context.strings.save),
      ),
    ],
  );

  Future<void> _chooseLocalImage() async {
    await _chooseImage(
      () async => (await openFile(
        acceptedTypeGroups: [
          XTypeGroup(
            label: 'Images',
            extensions: ['jpg', 'jpeg', 'png', 'webp'],
          ),
        ],
      ))?.path,
    );
  }

  Future<void> _chooseCameraImage() async {
    await _chooseImage(
      () async =>
          (await ImagePicker().pickImage(source: ImageSource.camera))?.path,
    );
  }

  Future<void> _chooseImage(Future<String?> Function() pick) async {
    setState(() => _selecting = true);
    try {
      final path = await pick();
      if (path == null || !mounted) return;
      if (_desktop) {
        // Keep desktop selection on the supported file-selector path. The
        // repository still decodes/bounds the file before local save or upload.
        setState(() {
          _localPath = path;
          _url.clear();
        });
        return;
      }
      final cropped = await ImageCropper().cropImage(
        sourcePath: path,
        maxWidth: 1200,
        maxHeight: 1200,
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 88,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'قص صورة الصنف',
            lockAspectRatio: false,
          ),
          IOSUiSettings(title: 'قص صورة الصنف'),
        ],
      );
      if (cropped == null || !mounted) return;
      setState(() {
        _localPath = cropped.path;
        _url.clear();
      });
    } finally {
      if (mounted) setState(() => _selecting = false);
    }
  }
}
