import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import 'package:app/core/widgets/status_snack.dart';

/// Owner-editable public share target for the app. Stored in local database
/// metadata so it survives restarts and stays separate from tenant settings.
final appShareLinkProvider = FutureProvider<String?>((ref) async {
  final db = await ref.watch(localDatabaseProvider.future);
  final value = db.syncMetadata('app_share_url');
  return value == null || value.trim().isEmpty ? null : value.trim();
});

String? normalizeShareLink(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri.toString();
}

class AppShareLinkPanel extends ConsumerStatefulWidget {
  const AppShareLinkPanel({super.key});
  @override
  ConsumerState<AppShareLinkPanel> createState() => _AppShareLinkPanelState();
}

class _AppShareLinkPanelState extends ConsumerState<AppShareLinkPanel> {
  final _controller = TextEditingController();
  bool _loaded = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = 'اكتب رابطاً يبدأ بـ https://');
      return;
    }
    final normalized = normalizeShareLink(value);
    if (normalized == null) {
      setState(() => _error = 'رابط غير صالح: يلزم https:// واسم موقع.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final db = await ref.read(localDatabaseProvider.future);
      db.setSyncMetadata('app_share_url', normalized);
      final readBack = db.syncMetadata('app_share_url');
      if (readBack != normalized) {
        throw StateError('share_link_not_saved');
      }
      ref.invalidate(appShareLinkProvider);
      if (mounted) {
        setState(() => _controller.text = normalized);
        showAutoSnack(context, 'تم حفظ رابط المشاركة');
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر حفظ الرابط');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(appShareLinkProvider);
    final existing = current.asData?.value;
    if (!_loaded && !current.isLoading) {
      _loaded = true;
      if (existing != null) _controller.text = existing;
    }
    return Card(
      key: const Key('app-share-link-panel'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'رابط مشاركة التطبيق',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'يُستخدم في زر «مشاركة التطبيق» لكل المستخدمين. اتركه فارغاً '
              'لاستخدام رابط التنزيل الافتراضي.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('app-share-link-field'),
              controller: _controller,
              enabled: !_busy,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'https://…',
                prefixIcon: Icon(Icons.link),
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton.icon(
                key: const Key('app-share-link-save'),
                onPressed: _busy ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(_busy ? 'جارٍ الحفظ…' : 'حفظ الرابط'),
              ),
            ),
            if (existing != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'المحفوظ الآن: $existing',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
