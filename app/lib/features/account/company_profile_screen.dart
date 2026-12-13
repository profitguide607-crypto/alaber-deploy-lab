import '../../core/widgets/header_tools.dart';

import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/widgets/image_reference_field.dart';
import '../../core/widgets/save_feedback.dart';
import '../payments/company_media_upload.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/routing/unsaved_changes_guard.dart';
import '../catalog/catalog_repository.dart';
import 'company_profile_repository.dart';
import 'company_policy_panel.dart';
import 'local_fiscal_review_panel.dart';
import 'package:app/core/widgets/status_snack.dart';

/// Company profile editor.
///
/// Draft restoration previously relied on [RestorableTextEditingController],
/// whose `value` getter is a late/null-check accessor. `restoreState` runs
/// inside `initState`, before that accessor is safe on the web engine, so the
/// screen threw `Null check operator used on a null value` on real browsers.
/// Drafts are now kept in [RestorableString] entries (plain, non-null values)
/// mirrored into ordinary controllers, which preserves restoration while
/// removing the crash path entirely.
class CompanyProfileScreen extends ConsumerStatefulWidget {
  const CompanyProfileScreen({super.key});
  @override
  ConsumerState<CompanyProfileScreen> createState() =>
      _CompanyProfileScreenState();
}

class _CompanyProfileScreenState extends ConsumerState<CompanyProfileScreen>
    with RestorationMixin {
  final _formKey = GlobalKey<FormState>();
  final _ar = TextEditingController();
  final _en = TextEditingController();
  final _logo = TextEditingController();
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _country = TextEditingController();
  final _guard = UnsavedChangesController();
  final _feedback = SaveFeedbackController();
  String _snapshot() => jsonEncode(_controllers.map((c) => c.text).toList());
  final _arDraft = RestorableString('');
  final _enDraft = RestorableString('');
  final _logoDraft = RestorableString('');
  final _addressDraft = RestorableString('');
  final _cityDraft = RestorableString('');
  final _countryDraft = RestorableString('');
  final _hasDraft = RestorableBool(false);
  String? _loaded;
  bool _loadingFields = false;
  bool _restoredDraft = false;
  bool _registered = false;

  @override
  String? get restorationId => 'company-profile';

  List<TextEditingController> get _controllers => [
    _ar,
    _en,
    _logo,
    _address,
    _city,
    _country,
  ];

  List<RestorableString> get _drafts => [
    _arDraft,
    _enDraft,
    _logoDraft,
    _addressDraft,
    _cityDraft,
    _countryDraft,
  ];

  @override
  void initState() {
    super.initState();
    for (final controller in _controllers) {
      controller.addListener(_onFieldChanged);
    }
  }

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_arDraft, 'name-ar');
    registerForRestoration(_enDraft, 'name-en');
    registerForRestoration(_logoDraft, 'logo');
    registerForRestoration(_addressDraft, 'address');
    registerForRestoration(_cityDraft, 'city');
    registerForRestoration(_countryDraft, 'country');
    registerForRestoration(_hasDraft, 'has-draft');
    _registered = true;
    if (!initialRestore) return;
    final drafts = _drafts;
    if (!drafts.any((entry) => entry.value.isNotEmpty)) return;
    _loadingFields = true;
    for (var index = 0; index < drafts.length; index++) {
      if (drafts[index].value.isNotEmpty) {
        _controllers[index].text = drafts[index].value;
      }
    }
    _loadingFields = false;
    _restoredDraft = _hasDraft.value;
  }

  void _onFieldChanged() {
    if (_loadingFields || !_registered || !mounted) return;
    final drafts = _drafts;
    for (var index = 0; index < drafts.length; index++) {
      drafts[index].value = _controllers[index].text;
    }
    _hasDraft.value = true;
    _guard.markDirty();
    _feedback.edit(_snapshot());
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.removeListener(_onFieldChanged);
      controller.dispose();
    }
    _guard.dispose();
    _feedback.dispose();
    super.dispose();
  }

  void _applyProfile(String companyId, Map<String, dynamic> row) {
    if (_loaded == companyId) return;
    _loaded = companyId;
    if (_restoredDraft) {
      _restoredDraft = false;
      _guard.markDirty();
      _feedback.load(_snapshot(), newRecord: true, notify: false);
      return;
    }
    _loadingFields = true;
    _ar.text = '${row['name_ar'] ?? ''}';
    _en.text = '${row['name_en'] ?? ''}';
    _logo.text = '${row['logo_url'] ?? ''}';
    _address.text = '${row['address_line'] ?? ''}';
    _city.text = '${row['city'] ?? ''}';
    _country.text = '${row['country_code'] ?? ''}';
    _loadingFields = false;
    _hasDraft.value = false;
    _guard.markClean();
    _feedback.load(_snapshot(), notify: false);
  }

  @override
  Widget build(BuildContext context) {
    final selectedCompanyId = ref.watch(selectedCompanyProvider);
    final companies = ref.watch(companiesProvider);
    final companyId =
        selectedCompanyId ??
        (companies.asData?.value.length == 1
            ? companies.asData!.value.single.id
            : null);
    if (companyId == null) {
      return Scaffold(
        body: Center(
          child: companies.isLoading
              ? const CircularProgressIndicator()
              : Text(context.strings.profileSelectCompany),
        ),
      );
    }
    final profile = ref.watch(companyProfileProvider(companyId));
    profile.whenData((row) => _applyProfile(companyId, row));
    return UnsavedChangesScope(
      controller: _guard,
      child: Scaffold(
        appBar: AppBar(
          actions: const [HeaderTools()],
          title: const Text('ملف الشركة'),
        ),
        body: profile.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) =>
              Center(child: Text('تعذر تحميل ملف الشركة: $error')),
          data: (row) => ListenableBuilder(
            listenable: _feedback,
            builder: (context, _) => AbsorbPointer(
              absorbing: _feedback.busy,
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.business_outlined),
                        title: Text(
                          (row['name_ar'] ?? row['name_en'] ?? '—').toString(),
                        ),
                        subtitle: Text(
                          [
                            '${context.strings.companyCurrency}: ${row['functional_currency'] ?? row['currency'] ?? context.strings.companyCurrencyNotSet}',
                            if (row['local_only'] == true)
                              context.strings.locallySavedOnDevice,
                          ].join('\n'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    CompanyPolicyPanel(
                      key: ValueKey(companyId),
                      company: companyId,
                    ),
                    LocalFiscalReviewPanel(
                      key: ValueKey('fiscal-review:$companyId'),
                      company: companyId,
                    ),
                    _field(_ar, 'الاسم العربي', 2),
                    _field(_en, 'الاسم الإنجليزي', 2),
                    ImageReferenceField(
                      key: ValueKey('company-logo:$companyId'),
                      controller: _logo,
                      label: 'شعار الشركة',
                      allowLocal:
                          row['local_only'] == true || row['local_only'] == 1,
                      uploadImage: (bytes, mime, name) => ref
                          .read(companyMediaUploaderProvider)
                          .upload(
                            companyId,
                            'logo',
                            companyId,
                            bytes,
                            mime,
                            name,
                          ),
                    ),
                    _field(_address, 'العنوان', 0),
                    _field(_city, 'المدينة', 0),
                    _field(_country, 'رمز الدولة', 0),
                    const SizedBox(height: 16),
                    SaveFeedbackButton(
                      controller: _feedback,
                      onSave: () => _save(companyId),
                      label: 'حفظ بيانات الشركة',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, int min) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: c,
      decoration: InputDecoration(labelText: label),
      validator: min == 0
          ? null
          : (v) => (v?.trim().length ?? 0) < min ? 'الحقل مطلوب' : null,
    ),
  );

  Future<void> _save(String companyId) async {
    if (!(_formKey.currentState?.validate() ?? false) || !_feedback.begin()) {
      return;
    }
    final actor = ref.read(sessionProvider).asData?.value;
    final selection = ref.read(selectedCompanyProvider);
    try {
      final saved = await ref.read(companyProfileRepositoryProvider).update(
        companyId,
        {
          'nameAr': _ar.text.trim(),
          'nameEn': _en.text.trim(),
          'logoUrl': _logo.text.trim().isEmpty ? null : _logo.text.trim(),
          'addressLine': _address.text.trim().isEmpty
              ? null
              : _address.text.trim(),
          'city': _city.text.trim().isEmpty ? null : _city.text.trim(),
          'countryCode': _country.text.trim().isEmpty
              ? null
              : _country.text.trim(),
        },
      );
      if (!mounted) return;
      if (_loaded != companyId ||
          selection != ref.read(selectedCompanyProvider) ||
          !identical(actor, ref.read(sessionProvider).asData?.value)) {
        _feedback.fail();
        _feedback.load(_snapshot(), newRecord: true);
        _guard.markDirty();
        return;
      }
      _feedback.succeed();
      ref.invalidate(companyProfileProvider(companyId));
      ref.invalidate(companiesProvider);
      if (!_feedback.dirty) {
        _hasDraft.value = false;
        _guard.markClean();
      }
      if (!mounted) return;
      final message = saved['local_only'] == true
          ? 'حُفظ محليًا على هذا الجهاز فقط؛ لا توجد مزامنة لهذا السجل.'
          : saved['local_pending'] == true
          ? 'حُفظ محليًا؛ لم يؤكد السيرفر الاستلام بعد.'
          : 'أكد السيرفر حفظ ملف الشركة.';
      showAutoSnack(context, message);
    } catch (error) {
      if (!mounted) return;
      _feedback.fail();
      final status = error is DioException ? error.response?.statusCode : null;
      final message = status != null && status >= 400 && status < 500
          ? 'رفض السيرفر تعديل ملف الشركة؛ تحقّق من الصلاحية والبيانات ثم أعد المحاولة.'
          : 'تعذر حفظ ملف الشركة؛ لم يُعتمد التعديل.';
      showAutoSnack(context, message);
    }
  }
}
