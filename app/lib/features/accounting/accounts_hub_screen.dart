import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routing/app_preferences.dart';
import '../orders/customer_statement_repository.dart';
import 'manual_journal_screen.dart';
import 'manual_journal_report_screen.dart';
import 'manual_sales_invoice_report_section.dart';
import 'payment_voucher_screen.dart';
import 'receipt_voucher_screen.dart';
import '../../core/theme/app_theme.dart';

/// مركز «الحسابات»: تبويب واحد يجمع سندات القبض والصرف والقيد اليدوي
/// وفاتورة البيع الإدارية (نسخة) — بدل تشتيتها كبطاقات في القائمة الرئيسية.
class AccountsHubScreen extends ConsumerWidget {
  const AccountsHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الحسابات'),
          bottom: const TabBar(
            labelColor: AberPalette.gold,
            unselectedLabelColor: AberPalette.silver,
            indicatorColor: AberPalette.gold,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'سندات القبض'),
              Tab(text: 'سندات الصرف'),
              Tab(text: 'قيد يدوي'),
              Tab(text: 'فواتير البيع الإدارية'),
              // R165: تقارير القيود مجموعة هنا بفلسفة تقارير السندات
              // (بطاقات + مطابقة + CSV) — بدل الدرج الصامت.
              Tab(text: 'تقارير القيود'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            const ReceiptVoucherScreen(),
            const PaymentVoucherScreen(),
            const ManualJournalScreen(),
            _AdminSalesTab(),
            // نفس شاشة التقرير (عرض/مطابقة/CSV) — لا مكوّن مكرر.
            const ManualJournalReportScreen(),
          ],
        ),
      ),
    );
  }
}

/// R159: تبويب المبيعات اليدوية يعرض قائمة الفواتير المرحّلة مباشرة،
/// مع الإبقاء على زر الفتح السريع لشاشة الإضافة (/admin/manual-sales).
class _AdminSalesTab extends ConsumerWidget {
  const _AdminSalesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final company = ref.watch(selectedCompanyProvider);
    if (company == null) {
      return const Center(child: Text('اختر الشركة لعرض الفواتير.'));
    }
    final customers = ref
        .watch(statementCustomersProvider((companyId: company, query: '')))
        .asData
        ?.value ??
        const <StatementCustomer>[];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: FilledButton.icon(
            key: const Key('accounts-hub-open-manual-sales'),
            onPressed: () => context.push('/admin/manual-sales'),
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('فاتورة مبيعات يدوية'),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ManualSalesInvoiceReportSection(
            companyId: company,
            customers: customers,
          ),
        ),
      ],
    );
  }
}
