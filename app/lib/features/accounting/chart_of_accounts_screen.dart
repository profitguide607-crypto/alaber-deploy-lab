import '../../core/widgets/header_tools.dart';
import 'account_currency_dialog.dart';
import '../catalog/catalog_repository.dart';
import '../account/currency_settings_models.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'chart_of_accounts_repository.dart';
import 'chart_of_accounts_dialog.dart';
import 'chart_of_accounts_edit_dialog.dart';
import 'package:app/core/widgets/status_snack.dart';

class ChartOfAccountsScreen extends ConsumerWidget {
  const ChartOfAccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final companyId = ref.watch(selectedCompanyProvider);
    if (companyId == null) {
      return const Scaffold(body: Center(child: Text('اختر الشركة أولًا')));
    }
    final accounts = ref.watch(chartOfAccountsProvider(companyId));
    ref.watch(currenciesProvider);
    final user = ref.watch(sessionProvider).asData?.value;
    final canWrite =
        user?.hasPermissionFor(companyId, 'accounting:write') == true ||
        user?.hasPermissionFor(companyId, 'companies:manage') == true;
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: const Text('شجرة الحسابات'),
      ),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              onPressed: () async {
                final rows =
                    accounts.asData?.value ?? const <Map<String, dynamic>>[];
                final input = await showCreateAccountDialog(
                  context,
                  rows,
                  currencyCodes: {
                    ...?ref
                        .read(currenciesProvider)
                        .asData
                        ?.value
                        .map((c) => c.code),
                    if (user?.isLocalOnly == true)
                      ...supportedCurrencies.map((c) => c.code),
                  }.toList()..sort(),
                );
                if (input == null || !context.mounted) return;
                try {
                  final codes =
                      (input.remove('_initialCurrencies') as List? ?? [])
                          .cast<String>();
                  final repository = ref.read(
                    chartOfAccountsRepositoryProvider,
                  );
                  final created = await repository.createAccount(
                    companyId,
                    input,
                  );
                  var currenciesComplete = true;
                  try {
                    for (final code in codes) {
                      await repository.addCurrency(
                        companyId,
                        '${created['id']}',
                        code,
                      );
                    }
                  } catch (_) {
                    currenciesComplete = false;
                  }
                  if (!currenciesComplete && context.mounted) {
                    showAutoSnack(context, 'أُنشئ الحساب؛ لم يكتمل ربط العملات. راجع عملات الحساب نفسه ولا تُنشئ نسخة أخرى.',);
                    await showAccountCurrenciesDialog(
                      context,
                      ref,
                      companyId,
                      created,
                    );
                  }
                  ref.invalidate(chartOfAccountsProvider(companyId));
                  if (context.mounted) {
                    showAutoSnack(context, currenciesComplete
                              ? 'تم إنشاء الحساب وربط عملاته.'
                              : 'الحساب محفوظ؛ راجع العملات.',);
                  }
                } catch (error) {
                  if (context.mounted) {
                    showAutoSnack(context, 'تعذر إكمال إنشاء الحساب؛ راجع القائمة قبل إعادة المحاولة.',);
                  }
                }
              },
              icon: const Icon(Icons.add),
              label: const Text('إضافة حساب'),
            )
          : null,
      body: accounts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('تعذر تحميل شجرة الحسابات: $error')),
        data: (rows) => RefreshIndicator(
          onRefresh: () =>
              ref.refresh(chartOfAccountsProvider(companyId).future),
          child: rows.isEmpty
              ? ListView(
                  children: const [
                    Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          'لا توجد بيانات محلية. افتح الاتصال مرة واحدة لتحميل الشجرة.',
                        ),
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  // Keep the last account menu reachable above the add FAB.
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    final parent = row['parent_account_id']?.toString();
                    final active =
                        row['is_active'] == 1 || row['is_active'] == true;
                    return ListTile(
                      leading: Icon(
                        row['is_posting'] == 1 || row['is_posting'] == true
                            ? Icons.account_balance_wallet_outlined
                            : Icons.account_tree_outlined,
                      ),
                      title: Text(
                        '${row['code'] ?? ''} · ${row['name_ar'] ?? row['name_en'] ?? ''}',
                      ),
                      subtitle: Text(
                        '${row['account_type'] ?? ''}${parent == null ? '' : ' · الأب: $parent'}${(row['is_posting'] == 1 || row['is_posting'] == true) ? '' : ''}',
                      ),
                      onTap:
                          canWrite &&
                              active &&
                              (row['is_posting'] == 1 ||
                                  row['is_posting'] == true)
                          ? () async {
                              try {
                                await showAccountCurrenciesDialog(
                                  context,
                                  ref,
                                  companyId,
                                  row,
                                );
                              } catch (_) {
                                if (context.mounted) {
                                  showAutoSnack(context, 'تعذر تحميل عملات الحساب.');
                                }
                              }
                            }
                          : null,
                      trailing: canWrite
                          ? PopupMenuButton<String>(
                              onSelected: (action) async {
                                if (action == 'currencies') {
                                  try {
                                    await showAccountCurrenciesDialog(
                                      context,
                                      ref,
                                      companyId,
                                      row,
                                    );
                                    ref.invalidate(
                                      chartOfAccountsProvider(companyId),
                                    );
                                  } catch (_) {
                                    if (context.mounted) {
                                      showAutoSnack(context, 'تعذر تحميل عملات الحساب. راجع الصلاحيات والاتصال.',);
                                    }
                                  }
                                } else if (action == 'edit') {
                                  final input = await showEditAccountDialog(
                                    context,
                                    row,
                                    onCurrencies: () =>
                                        showAccountCurrenciesDialog(
                                          context,
                                          ref,
                                          companyId,
                                          row,
                                        ),
                                  );
                                  if (input == null || !context.mounted) return;
                                  try {
                                    await ref
                                        .read(chartOfAccountsRepositoryProvider)
                                        .updateAccount(
                                          companyId,
                                          row['id'].toString(),
                                          input,
                                        );
                                    ref.invalidate(
                                      chartOfAccountsProvider(companyId),
                                    );
                                  } catch (error) {
                                    if (context.mounted) {
                                      showAutoSnack(context, 'تعذر تعديل الحساب: $error',);
                                    }
                                  }
                                } else {
                                  final next = action == 'activate';
                                  try {
                                    await ref
                                        .read(chartOfAccountsRepositoryProvider)
                                        .setAccountStatus(
                                          companyId,
                                          row['id'].toString(),
                                          next,
                                        );
                                    ref.invalidate(
                                      chartOfAccountsProvider(companyId),
                                    );
                                  } catch (error) {
                                    if (context.mounted) {
                                      showAutoSnack(context, 'تعذر تغيير حالة الحساب: $error',);
                                    }
                                  }
                                }
                              },
                              itemBuilder: (_) => [
                                if (active &&
                                    (row['is_posting'] == 1 ||
                                        row['is_posting'] == true))
                                  const PopupMenuItem(
                                    value: 'currencies',
                                    child: Text('عملات الحساب'),
                                  ),
                                if (active)
                                  const PopupMenuItem(
                                    value: 'edit',
                                    child: Text('تعديل'),
                                  ),
                                if (active)
                                  const PopupMenuItem(
                                    value: 'deactivate',
                                    child: Text('تعطيل'),
                                  ),
                                if (!active)
                                  const PopupMenuItem(
                                    value: 'activate',
                                    child: Text('تفعيل'),
                                  ),
                              ],
                            )
                          : Text(row['normal_balance']?.toString() ?? ''),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
