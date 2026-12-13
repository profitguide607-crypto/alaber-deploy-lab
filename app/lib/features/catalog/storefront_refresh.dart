import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/sync/sync_providers.dart';
import 'catalog_repository.dart';
import 'storefront_repository.dart';

/// Invoked only by the existing pull gesture. The sync runtime still owns all
/// transport, maintenance, restore-review and permission gates.
Future<String> refreshStorefront(
  WidgetRef ref,
  String? company,
  bool arabic,
  bool Function() current,
) async {
  var message = storefrontRefreshLabel(StoreRefreshState.local, arabic);
  if (ref.exists(syncRuntimeProvider)) {
    final runtime = ref.read(syncRuntimeProvider);
    final result = await runtime.runNow();
    if (!current()) return '';
    final state = !runtime.networkAllowed
        ? StoreRefreshState.offline
        : runtime.lastError != null
        ? StoreRefreshState.failed
        : result == null
        ? StoreRefreshState.blocked
        : result.conflicts > 0
        ? StoreRefreshState.conflict
        : StoreRefreshState.updated;
    message = storefrontRefreshLabel(state, arabic);
  }
  if (!current()) return '';
  ref.invalidate(companiesProvider);
  ref.invalidate(categoriesProvider);
  ref.invalidate(catalogBrandsProvider);
  ref.invalidate(productsProvider);
  if (company != null) ref.invalidate(storefrontProvider(company));
  return message;
}

/// Presentation-only outcome. Does not grant permission or start a transport.
enum StoreRefreshState { local, offline, blocked, failed, conflict, updated }

String storefrontRefreshLabel(StoreRefreshState state, bool arabic) =>
    switch (state) {
      StoreRefreshState.local =>
        arabic ? 'تم تحديث العرض المحلي.' : 'Local view refreshed.',
      StoreRefreshState.offline =>
        arabic
            ? 'تم تحديث العرض المحلي — دون اتصال.'
            : 'Local view refreshed — offline.',
      StoreRefreshState.blocked =>
        arabic
            ? 'تم تحديث الصفحة؛ لم تُنفّذ المزامنة بسبب قيود مساحة العمل أو الاتصال.'
            : 'Page refreshed; sync did not run because workspace or connection gates apply.',
      StoreRefreshState.failed =>
        arabic
            ? 'تعذرت المزامنة؛ بياناتك محفوظة للمراجعة.'
            : 'Sync unavailable; data retained.',
      StoreRefreshState.conflict =>
        arabic
            ? 'تم تحديث الصفحة؛ توجد تعارضات مزامنة تحتاج مراجعة.'
            : 'Page refreshed; sync conflicts require review.',
      StoreRefreshState.updated =>
        arabic ? 'اكتمل تحديث الصفحة.' : 'Page refreshed.',
    };
