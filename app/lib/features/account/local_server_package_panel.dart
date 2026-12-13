import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/networking/local_server_package.dart';
import '../../core/networking/native_host_provider.dart';
import '../../core/session/session_providers.dart';
import 'native_identity_import_action.dart';

/// Read-only status in the existing editor. Device role never grants authority.
class LocalServerPackagePanel extends ConsumerWidget {
  const LocalServerPackagePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actor = ref.watch(sessionProvider).asData?.value;
    if (actor == null ||
        !actor.isActive ||
        actor.isGuest ||
        actor.mustChangePassword ||
        !actor.isWorkspaceOwner) {
      return const SizedBox.shrink();
    }
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String t(String arabic, String english) => ar ? arabic : english;
    final package = ref.watch(localServerPackageProvider);
    final host = ref.watch(nativeHostProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t('حزمة السيرفر المحلي المجاني', 'Free local server package'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            host.when(
              loading: () => Text(
                t(
                  'جارٍ التحقق من المشغّل الأصلي…',
                  'Verifying native runtime…',
                ),
              ),
              error: (_, _) => Text(
                t('تعذر تشغيل المشغّل الأصلي.', 'Native runtime failed.'),
              ),
              data: (state) => Text(
                state.running
                    ? t(
                        'المشغّل يعمل فعلياً على هذا الجهاز؛ بيانات العمل محظورة حتى قبول ربط الهوية والبيانات. ليس اعتماد إنتاج.',
                        'Native runtime is running; business data is quarantined until identity/data binding acceptance. Not production approval.',
                      )
                    : t(
                        'السيرفر المحلي غير جاهز لبيانات الأعمال.',
                        'The local server is not ready for business data.',
                      ),
              ),
            ),
            const SizedBox(height: 8),
            package.when(
              loading: () =>
                  Text(t('جارٍ التحقق من الحزمة…', 'Verifying package…')),
              error: (_, _) => Text(
                t(
                  'تعذر التحقق من الحزمة؛ لن يُشغّل خادم أو تُغيّر البيانات.',
                  'Package verification failed; no server or data changes.',
                ),
              ),
              data: (value) => Text(
                t(
                  'حزمة ${value.version} مرفقة وبصمتها صحيحة. ليست خادماً قيد التشغيل.',
                  'Package ${value.version} is included and verified. It is not a running server.',
                ),
              ),
            ),
            const NativeIdentityImportAction(),
          ],
        ),
      ),
    );
  }
}
