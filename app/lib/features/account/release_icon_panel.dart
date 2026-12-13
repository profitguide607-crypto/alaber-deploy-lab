import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/session_providers.dart';
import '../../core/widgets/image_reference_field.dart';
import 'release_icon_bundle.dart';
import 'package:app/core/widgets/status_snack.dart';

class ReleaseIconPanel extends ConsumerStatefulWidget {
  const ReleaseIconPanel({super.key});
  @override
  ConsumerState<ReleaseIconPanel> createState() => _ReleaseIconState();
}

class _ReleaseIconState extends ConsumerState<ReleaseIconPanel> {
  final icon = TextEditingController();
  bool busy = false;
  @override
  void dispose() {
    icon.dispose();
    super.dispose();
  }

  Future<void> export() async {
    final actor = ref.read(sessionProvider).asData?.value;
    bool current() =>
        mounted &&
        identical(actor, ref.read(sessionProvider).asData?.value) &&
        actor?.isWorkspaceOwner == true &&
        actor?.isActive == true &&
        actor?.mustChangePassword == false;
    if (!current()) return;
    setState(() => busy = true);
    try {
      final bytes = await buildReleaseIconBundle(icon.text);
      if (!current()) return;
      final location = await getSaveLocation(
        suggestedName: 'ALABER-release-icons.zip',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'ZIP', extensions: ['zip']),
        ],
      );
      if (location == null || !current()) return;
      await XFile.fromData(
        Uint8List.fromList(bytes),
        name: 'ALABER-release-icons.zip',
        mimeType: 'application/zip',
      ).saveTo(location.path);
      if (mounted && current()) {
        showAutoSnack(context, 'حُفظت أصول الأيقونة للمراجعة والبناء؛ لم يتغير التطبيق المثبّت.',);
      }
    } catch (_) {
      if (mounted && current()) {
        showAutoSnack(context, 'اختر صورة مربعة من الجهاز، من 512 إلى 4096 بكسل، ثم أعد التصدير.',);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final actor = ref.watch(sessionProvider).asData?.value;
    ref.listen(sessionProvider, (before, after) {
      if (!identical(before?.asData?.value, after.asData?.value)) icon.clear();
    });
    if (actor?.isWorkspaceOwner != true ||
        actor?.isActive != true ||
        actor?.mustChangePassword == true) {
      return const SizedBox.shrink();
    }
    return Card(
      child: ExpansionTile(
        title: const Text('أيقونة التطبيق — أصول الإصدار'),
        subtitle: const Text('مستقلة عن شعار الشركة وأيقونات الدفع'),
        childrenPadding: const EdgeInsets.all(16),
        children: [
          if (!busy)
            ImageReferenceField(
              controller: icon,
              allowLocal: true,
              label: 'أيقونة التطبيق',
            ),
          const Text(
            'تصدير أصول Android وiOS والويب وسطح المكتب؛ سطح المكتب يحتاج هيكل منصة مهيأ. التطبيق المثبّت يحتاج بناءً وتوقيعاً ونشراً معتمداً.',
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: busy ? null : export,
            icon: const Icon(Icons.download_outlined),
            label: Text(busy ? 'جارٍ تجهيز الأصول' : 'تصدير أصول الأيقونة'),
          ),
        ],
      ),
    );
  }
}
