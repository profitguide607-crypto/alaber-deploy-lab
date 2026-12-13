import '../../core/session/session_providers.dart';
import '../../core/routing/app_preferences.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import 'chart_of_accounts_repository.dart';
import '../catalog/catalog_repository.dart';
import '../account/currency_settings_models.dart';

Future<void> showAccountCurrenciesDialog(
  BuildContext context,
  WidgetRef ref,
  String company,
  Map<String, dynamic> row,
) async {
  final actor = ref.read(sessionProvider).asData?.value;
  final repo = ref.read(chartOfAccountsRepositoryProvider);
  final id = row['id'].toString();
  var codes = await repo.currencies(company, id);
  if (!context.mounted) return;
  final db = await ref.read(localDatabaseProvider.future);
  if (!context.mounted ||
      !identical(ref.read(sessionProvider).asData?.value, actor) ||
      ref.read(selectedCompanyProvider) != company) {
    return;
  }
  final available = LocalEntityStore(db)
      .list('currency')
      .where((r) => r['is_active'] != 0 && r['is_active'] != false)
      .map((r) => (r['code'] ?? r['id']).toString())
      .toSet()
      .toList();
  if (actor?.isLocalOnly == true) {
    final store = LocalEntityStore(db);
    for (final code in supportedCurrencies.map((c) => c.code)) {
      if (!available.contains(code) && store.get('currency', code) == null) {
        available.add(code);
      }
    }
  }
  available.sort();
  if (!context.mounted) return;
  String? selected;
  String message = '';
  bool busy = false;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialog) => StatefulBuilder(
      builder: (context, setDialog) => AlertDialog(
        title: const Text('عملات الحساب نفسه'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${row['code']} · ${row['name_ar'] ?? ''}'),
              const Text(
                'كل عملة برصيد مستقل. الإضافة لا تنشئ حساباً جديداً ولا تحول الأرصدة أو تغير عملة الشركة الأساسية.',
              ),
              Wrap(
                spacing: 6,
                children: [for (final code in codes) Chip(label: Text(code))],
              ),
              DropdownButtonFormField<String>(
                key: ValueKey(codes.join(',')),
                initialValue: selected,
                items: [
                  for (final code in available.where((c) => !codes.contains(c)))
                    DropdownMenuItem(value: code, child: Text(code)),
                ],
                decoration: const InputDecoration(
                  labelText: 'إضافة عملة مسجلة',
                ),
                onChanged: busy
                    ? null
                    : (value) => setDialog(() => selected = value),
              ),
              if (message.isNotEmpty) Text(message),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(dialog),
            child: const Text('إغلاق'),
          ),
          FilledButton(
            onPressed: busy || selected == null
                ? null
                : () async {
                    if (!identical(
                          ref.read(sessionProvider).asData?.value,
                          actor,
                        ) ||
                        ref.read(selectedCompanyProvider) != company ||
                        !identical(
                          ref.read(localDatabaseProvider).asData?.value,
                          db,
                        )) {
                      Navigator.pop(dialog);
                      return;
                    }
                    setDialog(() => busy = true);
                    try {
                      await repo.addCurrency(company, id, selected!);
                      if (!context.mounted ||
                          !identical(
                            ref.read(sessionProvider).asData?.value,
                            actor,
                          ) ||
                          ref.read(selectedCompanyProvider) != company) {
                        return;
                      }
                      codes = await repo.currencies(company, id);
                      ref.invalidate(currenciesProvider);
                      if (context.mounted &&
                          identical(
                            ref.read(sessionProvider).asData?.value,
                            actor,
                          ) &&
                          ref.read(selectedCompanyProvider) == company) {
                        setDialog(() {
                          selected = null;
                          message = 'أضيفت العملة للحساب نفسه؛ لا أرصدة جُمعت.';
                        });
                      }
                    } catch (_) {
                      if (context.mounted) {
                        setDialog(
                          () => message =
                              'تعذر الإضافة. راجع الصلاحيات والعملة المسجلة.',
                        );
                      }
                    } finally {
                      if (context.mounted) setDialog(() => busy = false);
                    }
                  },
            child: const Text('إضافة'),
          ),
        ],
      ),
    ),
  );
}
