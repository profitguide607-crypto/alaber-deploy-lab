import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import '../catalog/storefront_repository.dart';
import '../catalog/catalog_image_view.dart';

/// No seed/product photos and no arbitrary cross-company discovery on login.
class LoginBackdrop extends StatelessWidget {
  const LoginBackdrop({super.key});
  @override
  Widget build(BuildContext context) {
    try {
      ProviderScope.containerOf(context, listen: false);
    } catch (_) {
      return const _NeutralLoginBackdrop();
    }
    return const _CompanyLoginBackdrop();
  }
}

class _NeutralLoginBackdrop extends StatelessWidget {
  const _NeutralLoginBackdrop();
  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xFF4A7BA6), Color(0xFF3A6B98), Color(0xFF42729F)],
      ),
    ),
  );
}

class _CompanyLoginBackdrop extends ConsumerWidget {
  const _CompanyLoginBackdrop();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final company = ref.watch(selectedCompanyProvider);
    final images = company == null
        ? const <String>[]
        : ref
                  .watch(storefrontProvider(company))
                  .asData
                  ?.value
                  .settings
                  .loginImages ??
              const <String>[];
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [Color(0xFF4A7BA6), Color(0xFF3A6B98), Color(0xFF42729F)],
            ),
          ),
        ),
        if (images.isNotEmpty)
          Opacity(
            opacity: .25,
            child: Wrap(
              spacing: 18,
              runSpacing: 18,
              children: [
                for (final image in images)
                  SizedBox(
                    width: 240,
                    height: 220,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: CatalogImageView(
                        url: image,
                        fit: BoxFit.cover,
                        fallback: const SizedBox.shrink(),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Color(0x990B1533)],
            ),
          ),
        ),
      ],
    );
  }
}
