import '../../core/widgets/header_tools.dart';
import 'delivery_categories_repository.dart';
import '../auth/auth_repository.dart';

import 'package:flutter/material.dart';

import '../../core/authorization/permission_policy.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/formatting/financial_numbers.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/theme/brand_components.dart';
import '../../core/widgets/currency_selector.dart';
import 'delivery_categories.dart';
import 'delivery_service_area.dart';
import 'package:app/core/widgets/status_snack.dart';

part 'delivery_categories_cloud.dart';
part 'delivery_category_cloud_editor.dart';

/// إدارة فئات التوصيل: الاسم والمبلغ قابلان للتعديل، والفئة تُؤرشف لا تُحذف
/// حتى لا تنكسر الطلبات القديمة التي استخدمتها.
class DeliveryCategoriesScreen extends ConsumerStatefulWidget {
  const DeliveryCategoriesScreen({super.key});
  @override
  ConsumerState<DeliveryCategoriesScreen> createState() =>
      _DeliveryCategoriesScreenState();
}

class _DeliveryCategoriesScreenState
    extends ConsumerState<DeliveryCategoriesScreen> {
  @override
  Widget build(BuildContext context) {
    final db = ref.watch(localDatabaseProvider);
    final company = ref.watch(selectedCompanyProvider);
    final session = ref.watch(sessionProvider).asData?.value;
    final allowed = PermissionPolicy.route(
      session,
      '/admin/delivery-categories',
      companyId: company,
    );
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: const Text('فئات التوصيل'),
      ),
      floatingActionButton: allowed && company != null
          ? FloatingActionButton.extended(
              onPressed: () => _edit(company, null),
              icon: const Icon(Icons.add),
              label: const Text('فئة جديدة'),
            )
          : null,
      body: !allowed
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('ليس لديك صلاحية إدارة فئات التوصيل.'),
              ),
            )
          : db.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('تعذر فتح السجل المحلي: $e')),
              data: (database) => company == null
                  ? const Center(child: Text('اختر شركة أولاً'))
                  : _body(LocalEntityStore(database), company),
            ),
    );
  }

  Widget _body(LocalEntityStore store, String company) {
    if (!ref.read(deliveryCategoriesRepositoryProvider).local(company)) {
      return _cloudBody(company);
    }
    final rows = DeliveryCategories.list(store, company);
    if (rows.isEmpty) {
      return const Center(child: Text('لا توجد فئات توصيل بعد. أضف فئة.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      itemCount: rows.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final category = rows[index];
        return Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.local_shipping_outlined),
            title: Text(category.nameAr),
            subtitle: Text(
              '${category.feeMinor} ${category.currency}'
              '${category.active ? '' : ' · مؤرشفة'}',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                IconButton(
                  tooltip: 'تعديل الاسم والمبلغ',
                  onPressed: () => _edit(company, category),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: category.active ? 'أرشفة' : 'تفعيل',
                  onPressed: () {
                    if (!_writeAllowed(store, company)) return;
                    if (category.active) {
                      DeliveryCategories.archive(store, company, category.id);
                    } else {
                      DeliveryCategories.upsert(
                        store,
                        company,
                        id: category.id,
                        nameAr: category.nameAr,
                        feeMinor: category.feeMinor,
                        currency: category.currency,
                        active: true,
                      );
                    }
                    ref.invalidate(approvedDeliveryCategoriesProvider);
                    setState(() {});
                  },
                  icon: Icon(
                    category.active
                        ? Icons.archive_outlined
                        : Icons.unarchive_outlined,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  bool _writeAllowed(LocalEntityStore store, String company) {
    final user = ref.read(sessionProvider).asData?.value;
    if (user == null ||
        user.isGuest ||
        !user.isActive ||
        user.mustChangePassword ||
        ref.read(selectedCompanyProvider) != company ||
        !identical(
          ref.read(localDatabaseProvider).asData?.value,
          store.database,
        )) {
      return false;
    }
    final saved = user.isLocalOnly ? store.get('session_user', user.id) : null;
    if (user.isLocalOnly && saved == null) return false;
    final actor = saved == null ? user : SessionUser.fromJson(saved);
    return actor.isActive &&
        !actor.mustChangePassword &&
        actor.hasPermissionFor(company, 'companies:manage');
  }

  Future<void> _edit(String company, DeliveryCategory? category) async {
    if (!ref.read(deliveryCategoriesRepositoryProvider).local(company)) {
      await _editCloud(company, category);
      return;
    }
    final actor = ref.read(sessionProvider).asData?.value;
    final store = LocalEntityStore(
      ref.read(localDatabaseProvider).requireValue,
    );
    if (!_writeAllowed(store, company)) return;
    final units = DeliveryCategories.activeCurrencyUnits(store);
    String? currency = DeliveryCategories.editorCurrency(
      store,
      company,
      units,
      existing: category,
    );
    int? digits() => units[currency];
    final initialDigits = digits();
    if (units.isEmpty || (category != null && initialDigits == null)) {
      showAutoSnack(context, 'عملة فئة التوصيل غير متاحة. راجع سجل العملات قبل التعديل.',);
      return;
    }
    final name = TextEditingController(text: category?.nameAr ?? '');
    final fee = TextEditingController(
      text: category == null
          ? ''
          : FinancialNumbers.formatMinor(category.feeMinor, initialDigits!),
    );
    var allAreas = category?.serviceAreaPolicy == 'all';
    final areas = TextEditingController(
      text: category?.serviceAreas.join('\n') ?? '',
    );
    final form = GlobalKey<FormState>();
    String? saveError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, inner) => AlertDialog(
          title: Text(
            category == null ? 'فئة توصيل جديدة' : 'تعديل فئة التوصيل',
          ),
          content: ResponsiveDialogBody(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (saveError != null)
                    Text(
                      saveError!,
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                    ),
                  TextFormField(
                    controller: name,
                    decoration: const InputDecoration(
                      labelText: 'اسم الفئة',
                      hintText: 'مثال: داخل المدينة',
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'أدخل اسم الفئة' : null,
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    title: const Text('الخدمة متاحة لكل المناطق'),
                    value: allAreas,
                    onChanged: (v) => inner(() => allAreas = v),
                  ),
                  if (!allAreas)
                    TextFormField(
                      controller: areas,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'مناطق الخدمة المعتمدة',
                        hintText: 'منطقة واحدة في كل سطر',
                      ),
                      validator: (v) {
                        try {
                          DeliveryServiceArea.validate(
                            'listed',
                            (v ?? '').split('\n'),
                          );
                          return null;
                        } catch (_) {
                          return 'أدخل مناطق مميزة وصحيحة؛ منطقة واحدة في كل سطر';
                        }
                      },
                    ),
                  CurrencyCodeField(
                    codes: units.keys,
                    value: currency,
                    onChanged: (v) => inner(() {
                      currency = v;
                      fee.clear();
                    }),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: fee,
                    enabled: digits() != null,
                    keyboardType: TextInputType.number,
                    inputFormatters: <TextInputFormatter>[
                      if (digits() case final int precision)
                        FinancialInputFormatter(decimals: precision),
                    ],
                    decoration: InputDecoration(
                      labelText: currency == null
                          ? 'مبلغ التوصيل'
                          : 'مبلغ التوصيل ($currency)',
                      hintText: 'مثال: 100',
                    ),
                    validator: (v) {
                      try {
                        final precision = digits();
                        if (precision == null) return 'اختر العملة أولاً';
                        FinancialNumbers.parseMinor(v ?? '', precision);
                        return null;
                      } on FormatException {
                        return 'أدخل مبلغاً صحيحاً لهذه العملة';
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                try {
                  if (!mounted ||
                      !identical(
                        ref.read(sessionProvider).asData?.value,
                        actor,
                      ) ||
                      !_writeAllowed(store, company)) {
                    throw StateError('delivery_write_context_changed');
                  }
                  final selectedCurrency = currency;
                  final precision = DeliveryCategories.activeCurrencyUnits(
                    store,
                  )[selectedCurrency];
                  if (selectedCurrency == null ||
                      precision == null ||
                      precision != digits()) {
                    throw StateError('delivery_currency_changed');
                  }
                  DeliveryCategories.upsert(
                    store,
                    company,
                    id: category?.id,
                    nameAr: name.text,
                    feeMinor: FinancialNumbers.parseMinor(fee.text, precision),
                    currency: selectedCurrency,
                    active: category?.active ?? true,
                    serviceAreaPolicy: allAreas ? 'all' : 'listed',
                    serviceAreas: allAreas ? [] : areas.text.split('\n'),
                  );
                  // Refresh only after the existing storage operation succeeds.
                  ref.invalidate(approvedDeliveryCategoriesProvider);
                  Navigator.pop(ctx, true);
                } catch (_) {
                  inner(
                    () => saveError = 'لم يُعتمد الحفظ؛ راجع الصلاحيات والشركة والعملة ثم أعد المحاولة.',
                  );
                }
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (saved == true &&
        mounted &&
        identical(ref.read(sessionProvider).asData?.value, actor) &&
        ref.read(selectedCompanyProvider) == company) {
      setState(() {});
      showAutoSnack(context, 'تم الحفظ محليًا — فئة التوصيل');
    }
    // Route teardown must finish before the controllers are disposed.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    name.dispose();
    fee.dispose();
    areas.dispose();
  }
}
