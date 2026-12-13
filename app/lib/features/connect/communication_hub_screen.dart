import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../../core/widgets/header_tools.dart';
import '../../modules/assistant/presentation/local_assistant_admin.dart';
import 'connect_whatsapp_section.dart';
import 'connect_repository.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/company_scope_picker.dart';
import '../catalog/catalog_repository.dart';
import 'connect_strings.dart';

/// B7 step 2: تبويب مستقل «المساعد الذكي والتواصل» — ثلاث شاشات مستقلة:
/// المساعد الذكي / رسائل العملاء والدردشة / مواصلات التواصل.
/// تنظيم عرض فقط: لا تغيير في المعرفات ولا في المخزن ولا في الصلاحيات.
class CommunicationHubScreen extends ConsumerWidget {
  const CommunicationHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ConnectStrings.of(context);
    final merchantId = ref.watch(selectedCompanyProvider);
    final statusState = merchantId == null
        ? null
        : ref.watch(connectStatusProvider(merchantId));
    final status = statusState?.asData?.value;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.title),
          actions: const [HeaderTools()],
          // تباين مقروء: نص التبويبات بلون سطح الترويسة (أبيض) بدل الافتراضي
          // الذي كان يندمج مع خلفية الترويسة الكحلية — عيب تباين مُصلَح.
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            // الوضع الليلي: ذهبي لتباين مقروء على السطح الداكن؛
            // الوضع الفاتح يبقى أبيض على الترويسة الكحلية دون تغيير.
            labelColor: Theme.of(context).brightness == Brightness.dark
                ? AberPalette.gold
                : Theme.of(context).colorScheme.onPrimary,
            unselectedLabelColor:
                Theme.of(context).brightness == Brightness.dark
                ? AberPalette.gold.withValues(alpha: .70)
                : Theme.of(context).colorScheme.onPrimary
                      .withValues(alpha: .64),
            indicatorColor: Theme.of(context).brightness == Brightness.dark
                ? AberPalette.gold
                : Theme.of(context).colorScheme.onPrimary,
            tabs: const [
              Tab(text: 'المساعد الذكي'),
              Tab(text: 'رسائل العملاء والدردشة'),
              Tab(text: 'موصلات وتواصل'),
            ],
          ),
        ),
        body: merchantId == null
            ? const _CompanyFirstPicker()
            : TabBarView(
                children: [
                  // 1) المساعد الذكي: إعداده ومعرفته وإجاباته المعتمدة فقط
                  const SingleChildScrollView(
                    padding: EdgeInsets.all(16),
                    child: LocalAssistantAdminPanel(),
                  ),
                  // 2) رسائل العملاء والدردشة: مستقلة تماماً عن المساعد وميتا
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.forum_outlined, size: 42),
                        const SizedBox(height: 8),
                        const Text('افتح صندوق الرسائل لإدارة المحادثات'),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          key: const Key('comms-open-messages'),
                          onPressed: () => context.push('/messages'),
                          icon: const Icon(Icons.open_in_new),
                          label: const Text('فتح المحادثات'),
                        ),
                      ],
                    ),
                  ),
                  // 3) مواصلات التواصل: موصل واتساب/ميتا بكل إعداداته كما هو
                  SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: ConnectWhatsAppSection(
                      connected: status?.connected == true,
                      active: status?.isActive == true,
                      offlineMessage: status?.isOffline == true
                          ? s.offlineCachedStatus
                          : null,
                      loading: statusState?.isLoading == true,
                      hasError: statusState?.hasError == true,
                      retryLabel: context.strings.retry,
                      onRetry: () =>
                          ref.invalidate(connectStatusProvider(merchantId)),
                      // إعداد الخطوات الكامل يبقى في شاشة الإعداد الأصلية
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: OutlinedButton.icon(
                          key: const Key('comms-open-connect-setup'),
                          onPressed: () => context.push('/admin/connect'),
                          icon: const Icon(Icons.settings_outlined),
                          label: const Text('فتح إعداد ربط الميتا الكامل'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// R141: ما كان طريقاً مسدوداً («اختر شركة أولاً» بلا وسيلة اختيار) — الآن
/// يختار المستخدم الشركة مباشرة من هنا فتُصبح هذا التبويب والمساعد والدردشة
/// جاهزة دون الخروج من الشاشة. العرض فقط: فحوص الصلاحية تبقى في بوابات
/// الشاشات الهدف (الرسائل/المساعد) كما هي.
class _CompanyFirstPicker extends ConsumerWidget {
  const _CompanyFirstPicker();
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
