import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routing/app_preferences.dart';
import '../../core/database/local_database.dart';
import 'company_create_dialog.dart';
import '../../core/session/session_providers.dart';
import '../catalog/catalog_repository.dart';
import 'company_admin_repository.dart';
import 'product_license_store.dart';
import 'package:app/core/widgets/status_snack.dart';

class CompanyAdminScreen extends ConsumerStatefulWidget {
  const CompanyAdminScreen({super.key});

  @override
  ConsumerState<CompanyAdminScreen> createState() => _CompanyAdminScreenState();
}

class _CompanyAdminScreenState extends ConsumerState<CompanyAdminScreen> {
  bool _creating = false;
  @override
  Widget build(BuildContext context) {
    final companies = ref.watch(localCompaniesProvider);
    final selected = ref.watch(selectedCompanyProvider);
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: Text(arabic ? 'إدارة الشركات' : 'Companies'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _creating ? null : _create,
        icon: const Icon(Icons.add_business_outlined),
        label: Text(arabic ? 'إضافة شركة' : 'Add company'),
      ),
      body: companies.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                arabic
                    ? 'تعذر تحميل الشركات المحلية'
                    : 'Could not load local companies',
              ),
              TextButton(
                onPressed: () => ref.invalidate(localCompaniesProvider),
                child: Text(arabic ? 'إعادة المحاولة' : 'Retry'),
              ),
            ],
          ),
        ),
        data: (rows) => rows.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    arabic
                        ? 'لا توجد شركات محفوظة على هذا الجهاز. أضف شركتك للبدء؛ لن تُنشأ بيانات تجريبية.'
                        : 'No companies are stored on this device. Add your company to get started; no demo data will be created.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final row = rows[index];
                  final id = row['id']?.toString() ?? '';
                  final isSelected = id == selected;
                  final isLocal = row['local_only'] == true;
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Icon(
                          isSelected ? Icons.check : Icons.business_outlined,
                        ),
                      ),
                      title: Text(
                        (arabic ? row['name_ar'] : row['name_en'])
                                    ?.toString()
                                    .trim()
                                    .isNotEmpty ==
                                true
                            ? (arabic ? row['name_ar'] : row['name_en'])
                                  .toString()
                            : (row['name_ar'] ?? row['name_en'] ?? id)
                                  .toString(),
                      ),
                      subtitle: Text(
                        '${row['currency'] ?? ''} · ${isLocal ? (arabic ? 'محلية على هذا الجهاز' : 'Local to this device') : (arabic ? 'نسخة محلية' : 'Cached locally')}',
                      ),
                      trailing: isSelected
                          ? const Icon(Icons.radio_button_checked)
                          : const Icon(Icons.chevron_right),
                      onTap: _creating
                          ? null
                          : () {
                              ref
                                  .read(selectedCompanyProvider.notifier)
                                  .select(id);
                              ref.invalidate(companiesProvider);
                              if (context.canPop()) context.pop();
                            },
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<void> _create() async {
    if (_creating) return;
    final actor = ref.read(sessionProvider).asData?.value;
    final database = ref.read(localDatabaseProvider).asData?.value;
    final selected = ref.read(selectedCompanyProvider);
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    bool current() {
      try {
        return mounted &&
            identical(actor, ref.read(sessionProvider).asData?.value) &&
            identical(
              database,
              ref.read(localDatabaseProvider).asData?.value,
            ) &&
            ref.read(selectedCompanyProvider) == selected;
      } catch (_) {
        return false;
      }
    }

    if (database == null ||
        actor?.isWorkspaceOwner != true ||
        actor?.isActive != true ||
        actor?.mustChangePassword != false ||
        actor?.isGuest != false) {
      showAutoSnack(
            context,
            arabic
                ? 'تحتاج جلسة مالك قائمة ومساحة عمل جاهزة؛ لم تُغيّر أي صلاحية.'
                : 'An existing owner session and ready workspace are required. No permissions changed.',
          );
      return;
    }
    final repository = ref.read(companyAdminRepositoryProvider);
    setState(() => _creating = true);
    try {
      try {
        await ref.read(productLicenseStoreProvider).permitCreation();
      } on ProductUpgradeRequired {
        if (!mounted || !current()) return;
        final open = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(
              arabic
                  ? 'إضافة شركة ميزة مدفوعة'
                  : 'Additional companies require an upgrade',
            ),
            content: Text(
              arabic
                  ? 'شهر التجربة يشمل شركة واحدة. اطلب ملف تفعيل أو ترقية من مزود المنتج. لم تُنشأ شركة جديدة.'
                  : 'The trial includes one company. Request activation or an upgrade from your provider. No new company was created.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(arabic ? 'رجوع' : 'Back'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(
                  arabic
                      ? 'الترخيص وطلب الترقية'
                      : 'License and upgrade request',
                ),
              ),
            ],
          ),
        );
        if (mounted && open == true && current()) {
          context.push('/account/product-license');
        }
        return;
      }
      if (!mounted || !current()) return;
      final company = await showDialog<Map<String, dynamic>>(
        context: context,
        barrierDismissible: false,
        builder: (_) => CompanyCreateDialog(
          isCurrent: current,
          onSave: (data) async {
            if (!current()) throw StateError('company_context_changed');
            return repository.create(
              nameAr: data['nameAr']!,
              nameEn: data['nameEn']!,
              currency: data['currency']!,
            );
          },
        ),
      );
      if (!mounted || !current()) return;
      ref.invalidate(localCompaniesProvider);
      if (company == null) return;
      // Selection and provider refresh happen only after the unchanged
      // owner-protected transaction returns, never when collecting the draft.
      ref
          .read(selectedCompanyProvider.notifier)
          .select(company['id'] as String);
      ref.invalidate(companiesProvider);
      ref.invalidate(sessionProvider);
      showAutoSnack(
            context,
            arabic
                ? 'تم حفظ الشركة على هذا الجهاز فقط.'
                : 'Company saved on this device only.',
          );
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }
}
