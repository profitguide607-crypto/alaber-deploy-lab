import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'catalog_image_view.dart';
import 'store_favorites.dart';

class StoreFavoritesScreen extends ConsumerWidget {
  const StoreFavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(sessionProvider).asData?.value?.id;
    final companyId = ref.watch(selectedCompanyProvider);
    final key = storeFavoritesKey(userId, companyId);
    final favorites = ref.watch(storeFavoritesProvider(key));
    final s = context.strings;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.isArabic ? 'مفضلتي' : 'My favorites'),
      ),
      body: favorites.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Text(s.isArabic ? 'تعذر تحميل المفضلة' : 'Could not load favorites'),
        ),
        data: (items) => items.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.favorite_border,
                        size: 56,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        s.isArabic ? 'قائمة المفضلة فارغة' : 'Your favorites list is empty',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        s.isArabic
                            ? 'احفظ المنتجات التي ترغب بالعودة إليها لاحقاً.'
                            : 'Save products to revisit them later.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () => context.go('/catalog'),
                        icon: const Icon(Icons.storefront_outlined),
                        label: Text(s.isArabic ? 'تصفح المتجر' : 'Browse store'),
                      ),
                    ],
                  ),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final item = items[index];
                  final id = item['id']?.toString() ?? '';
                  final slug = item['slug']?.toString();
                  final name = (s.isArabic
                          ? item['name_ar'] ?? item['name_en']
                          : item['name_en'] ?? item['name_ar'])
                      ?.toString() ??
                      id;
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      contentPadding: const EdgeInsetsDirectional.fromSTEB(
                        12,
                        6,
                        8,
                        6,
                      ),
                      leading: SizedBox(
                        width: 60,
                        height: 60,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: CatalogImageView(
                            url: item['image_url']?.toString(),
                            fit: BoxFit.contain,
                            fallback: const Icon(Icons.image_outlined),
                          ),
                        ),
                      ),
                      title: Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        s.isArabic
                            ? 'محفوظ محلياً على هذا الجهاز'
                            : 'Saved locally on this device',
                      ),
                      onTap: slug == null || slug.isEmpty
                          ? null
                          : () => context.push(
                              '/product/${Uri.encodeComponent(slug)}',
                            ),
                      trailing: IconButton(
                        tooltip: s.isArabic ? 'إزالة من المفضلة' : 'Remove favorite',
                        onPressed: () => removeStoreFavorite(ref, key, id),
                        icon: const Icon(Icons.favorite, color: Colors.redAccent),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
