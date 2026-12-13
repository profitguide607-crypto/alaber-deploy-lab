import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_strings.dart';
import '../../core/session/session_providers.dart';
import 'product_license_store.dart';

class ProductLicenseScreen extends ConsumerStatefulWidget {
  const ProductLicenseScreen({super.key});
  @override
  ConsumerState<ProductLicenseScreen> createState() =>
      _ProductLicenseScreenState();
}

class _ProductLicenseScreenState extends ConsumerState<ProductLicenseScreen> {
  final text = TextEditingController();
  bool busy = false;
  String? message;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.strings.isArabic;
    final store = ref.watch(productLicenseStoreProvider);
    final actor = ref.watch(sessionProvider).asData?.value;
    return Scaffold(
      appBar: AppBar(title: Text(ar ? 'ترخيص المنتج' : 'Product license')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            ar
                ? 'شهر تجربة مجاني لشركة واحدة'
                : 'One free trial month for one company',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Text(
            ar
                ? 'إضافة شركة ثانية تحتاج باقة مدفوعة. تبدأ المدة من تاريخ التفعيل في ملف الترخيص، وليس من فتح هذه الشاشة.'
                : 'A second company requires a paid plan. The term starts from activation in your license file, not by opening this screen.',
          ),
          const SizedBox(height: 16),
          if (!store.allowed)
            Text(
              ar
                  ? 'إدارة الترخيص متاحة لمالك مساحة العمل.'
                  : 'The workspace owner manages the license.',
            ),
          if (store.allowed)
            ref
                .watch(productLicenseViewProvider)
                .when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => Text(
                    ar ? 'تعذر قراءة الترخيص؛ لم تتغير بياناتك.' : 'Unable to read the license. Your data has not changed.',
                  ),
                  data: (view) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                view.license == null
                                    ? (ar
                                          ? 'لم يُفعّل ترخيص صالح بعد'
                                          : 'No valid license is activated')
                                    : (ar
                                          ? 'ترخيص مفعّل'
                                          : 'License activated'),
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              if (view.license != null) ...[
                                const SizedBox(height: 8),
                                Text(
                                  '${ar ? 'الشركات المشمولة' : 'Included companies'}: ${view.license!.maxCompanies}',
                                ),
                                Text(
                                  '${ar ? 'صالح حتى' : 'Valid until'}: ${view.license!.expires.toIso8601String().substring(0, 10)}',
                                ),
                              ],
                              const SizedBox(height: 8),
                              Text(
                                '${ar ? 'الشركات الحالية' : 'Existing companies'}: ${view.companies}',
                              ),
                              Text(
                                ar
                                    ? 'لا تُحذف بيانات أو شركات موجودة عند انتهاء الترخيص.'
                                    : 'Existing companies and data are not deleted when a license expires.',
                              ),
                            ],
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.copy_outlined),
                        label: Text(
                          ar
                              ? 'نسخ طلب التفعيل أو التجديد'
                              : 'Copy activation or renewal request',
                        ),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(
                              text:
                                  'Yemen fast B2B license request\nWorkspace: ${view.workspace}\nRequested plan: trial / subscription\nCurrent companies: ${view.companies}',
                            ),
                          );
                          if (mounted &&
                              identical(
                                actor,
                                ref.read(sessionProvider).asData?.value,
                              )) {
                            setState(
                              () => message = ar
                                  ? 'نُسخ الطلب. أرسله إلى مزود المنتج عبر قناة التواصل المتفق عليها.'
                                  : 'Request copied. Send it to your provider using your agreed contact channel.',
                            );
                          }
                        },
                      ),
                      Text(
                        ar
                            ? 'احصل على ملف تفعيل أو تجديد من مزود المنتج. لا تُرسل كلمات المرور أو مفاتيح التوقيع.'
                            : 'Obtain an activation or renewal file from your provider. Do not send passwords or signing keys.',
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: text,
                        maxLength: 20000,
                        minLines: 3,
                        maxLines: 6,
                        decoration: InputDecoration(
                          labelText: ar
                              ? 'محتوى ملف الترخيص'
                              : 'License file content',
                          alignLabelWithHint: true,
                        ),
                        enabled: !busy,
                      ),
                      FilledButton.icon(
                        onPressed: busy
                            ? null
                            : () async {
                                setState(() {
                                  busy = true;
                                  message = null;
                                });
                                try {
                                  await store.importLicense(text.text);
                                  if (mounted &&
                                      identical(
                                        actor,
                                        ref.read(sessionProvider).asData?.value,
                                      )) {
                                    text.clear();
                                    ref.invalidate(productLicenseViewProvider);
                                    setState(
                                      () => message = ar
                                          ? 'تم التحقق من الترخيص وحفظه.'
                                          : 'License verified and saved.',
                                    );
                                  }
                                } catch (_) {
                                  if (mounted &&
                                      identical(
                                        actor,
                                        ref.read(sessionProvider).asData?.value,
                                      )) {
                                    setState(
                                      () => message = ar
                                          ? 'تعذر اعتماد الترخيص. تحقق من الملف والمدة ومساحة العمل.'
                                          : 'License could not be accepted. Check the file, term and workspace.',
                                    );
                                  }
                                } finally {
                                  if (mounted) setState(() => busy = false);
                                }
                              },
                        icon: const Icon(Icons.verified_outlined),
                        label: Text(
                          ar ? 'تفعيل ملف الترخيص' : 'Activate license file',
                        ),
                      ),
                    ],
                  ),
                ),
          if (busy) const LinearProgressIndicator(),
          if (message != null)
            Semantics(liveRegion: true, child: Text(message!)),
        ],
      ),
    );
  }
}
