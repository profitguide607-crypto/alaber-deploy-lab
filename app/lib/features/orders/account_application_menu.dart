import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../account/app_share_link.dart';
import '../account/developer_contact_panel.dart';
import 'package:app/core/widgets/status_snack.dart';

/// Product-wide links stay separate from tenant shipping/contact settings.
class AccountApplicationMenu extends ConsumerWidget {
  const AccountApplicationMenu({super.key});
  static const _download = String.fromEnvironment('APP_DISTRIBUTION_URL');

  Uri? _https(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
            uri.scheme == 'https' &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty &&
            !uri.hasQuery &&
            !uri.hasFragment
        ? uri
        : null;
  }

  Future<void> _share(BuildContext context, WidgetRef ref) async {
    final saved = await ref.read(appShareLinkProvider.future);
    final target =
        _https(saved ?? '') ??
        _https(_download) ??
        (kIsWeb ? _https(Uri.base.origin) : null);
    if (target == null) return;
    if (!context.mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: 'Yemen fast B2B\n$target',
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (context.mounted) {
        showAutoSnack(context, 'تعذرت المشاركة على هذا الجهاز.');
      }
    }
  }

  void _contact(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('التواصل مع الشركة المطوّرة'),
        content: SingleChildScrollView(
          child: DeveloperContactPanel(
            arabic: Localizations.localeOf(context).languageCode == 'ar',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final saved = ref.watch(appShareLinkProvider).asData?.value;
    final downloadable =
        _https(saved ?? '') != null ||
        _https(_download) != null ||
        (kIsWeb && _https(Uri.base.origin) != null);
    return Card(
      child: ExpansionTile(
        key: const PageStorageKey('account-application-information'),
        leading: const Icon(Icons.info_outline),
        title: Text(
          ar ? 'حول التطبيق ومشاركة التطبيق' : 'About and share the app',
        ),
        children: [
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(ar ? 'حول التطبيق' : 'About the app'),
            onTap: () => context.push('/about'),
          ),
          ListTile(
            leading: const Icon(Icons.verified_user_outlined),
            title: Text(ar ? 'ترخيص المنتج' : 'Product license'),
            onTap: () => context.push('/account/product-license'),
          ),
          ListTile(
            key: const Key('developer-contact-tile'),
            leading: const Icon(Icons.support_agent),
            title: Text(
              ar ? 'التواصل مع الشركة المطوّرة' : 'Contact the developer',
            ),
            subtitle: Text(
              ar
                  ? '${DeveloperContactPanel.email} · '
                        '${DeveloperContactPanel.whatsapp}'
                  : '${DeveloperContactPanel.email} · '
                        '${DeveloperContactPanel.whatsapp}',
            ),
            onTap: () => _contact(context),
          ),
          ListTile(
            enabled: downloadable,
            leading: const Icon(Icons.share_outlined),
            title: Text(ar ? 'مشاركة التطبيق' : 'Share the app'),
            subtitle: downloadable
                ? Text(
                    saved ?? _download,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                : Text(
                    ar
                        ? 'رابط المشاركة غير مفعّل في هذا الإصدار.'
                        : 'Share link is not configured in this release.',
                  ),
            onTap: downloadable ? () => _share(context, ref) : null,
          ),
        ],
      ),
    );
  }
}
