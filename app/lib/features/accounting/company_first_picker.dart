import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import '../../core/widgets/company_scope_picker.dart';
import '../catalog/catalog_repository.dart';

/// R142: «اختر شركة أولاً» لم يعد طريقاً مسدوداً — الشاشات المحاسبية الأربع
/// (سند الصرف، سند القبض، القيد اليدوي، القيود) تعرض هذا المختار بدل النص
/// الميت، فيختار المستخدم المتجر من مكانه. عرض فقط: فحوص الصلاحية تبقى في
/// بوابات كل شاشة هدف كما هي، ولا تتغير أي معرفات أو بيانات.
class CompanyFirstPicker extends ConsumerWidget {
  const CompanyFirstPicker({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final companies = ref.watch(companiesProvider);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('اختر شركة أولاً'),
          const SizedBox(height: 12),
          companies.when(
            loading: () => const CircularProgressIndicator(),
            error: (_, _) => const Text('تعذر تحميل الشركات.'),
            data: (rows) => SizedBox(
              width: 280,
              child: CompanyScopePicker(
                companies: rows,
                selected: null,
                onChanged: (id) {
                  if (id == null) return;
                  ref.read(selectedWarehouseProvider.notifier).select(null);
                  ref.read(selectedCompanyProvider.notifier).select(id);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
