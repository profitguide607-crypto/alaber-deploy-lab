// ALABER · PH-2 · T-2-01 · EV-2-01
// local_first_policy_test.dart — الاختبار الذي يُغلق GAP-5 نهائياً
//
// الحالة: جاهز للتطبيق · CODED (لم يُشغَّل: لا Flutter SDK على بيئة aarch64)
// المسار: app/test/core/local_first/local_first_policy_test.dart
// معيار القبول: 6 اختبارات ناجحة، ومنها اختبار انحراف يُثبت أن مساراً بلا تصنيف يفشل.

import 'package:flutter_test/flutter_test.dart';
import 'package:alaber/core/local_first/engine/local_first_policy.dart';

void main() {
  group('LocalFirstPolicy — تصنيف المسارات', () {
    test('1) كل مسار في التطبيق له تصنيف (لا انحراف)', () {
      // هذه القائمة تُطابق app_router الفعلي — 34 مساراً مستخرجاً من الكود.
      const appRoutes = <String>[
        '/', '/sign-in', '/loading', '/change-password',
        '/catalog', '/categories', '/product/:slug', '/cart',
        '/orders', '/orders/:orderId', '/notifications',
        '/account', '/account/sessions', '/account/permissions',
        '/account/network-settings',
        '/admin/catalog', '/admin/customers', '/admin/collections',
        '/admin/inventory', '/admin/purchasing',
        '/admin/purchasing/invoice/:orderId', '/admin/manual-sales',
        '/admin/tax-policy', '/admin/accounts', '/admin/cost-centers',
        '/admin/banks', '/admin/currencies', '/admin/reports',
        '/admin/marketplace', '/admin/connect', '/admin/companies',
        '/admin/company-profile', '/admin/local-data', '/admin/users',
      ];

      final unclassified = <String>[];
      for (final route in appRoutes) {
        try {
          LocalFirstPolicy.require(route);
        } on StateError {
          unclassified.add(route);
        }
      }

      expect(unclassified, isEmpty,
          reason: 'مسارات بلا تصنيف: ${unclassified.join(', ')}');
      expect(LocalFirstPolicy.classifiedRoutes.length, appRoutes.length);
    });

    test('2) مسار جديد بلا تصنيف يفشل loudly (اختبار الانحراف)', () {
      expect(
        () => LocalFirstPolicy.require('/admin/brand-new-unlisted-screen'),
        throwsA(isA<StateError>()),
      );
    });

    test('3) لا مسار مصنّف "جزئياً" — كل قرار ثنائي', () {
      // الحالات المسموحة لا تتضمن أي قيمة وسطى.
      const allowed = {
        OfflineCapability.offlineCapable,
        OfflineCapability.explicitlyOnline,
        OfflineCapability.infrastructure,
      };
      for (final route in LocalFirstPolicy.classifiedRoutes) {
        expect(allowed.contains(LocalFirstPolicy.require(route).capability),
            isTrue);
      }
      // الأعداد مُطابقة حرفياً لملف local_first_policy.dart (23 + 8 + 3 = 34).
      expect(LocalFirstPolicy.offlineCapableCount, 23,
          reason: 'المتوقع 23 مساراً قابلاً للعمل بلا شبكة.');
      expect(LocalFirstPolicy.explicitlyOnlineCount, 8);
      expect(LocalFirstPolicy.classifiedRoutes.length, 34);
    });

    test('4) كل تصنيف له مسوّغ مكتوب ومرحلة محددة', () {
      for (final route in LocalFirstPolicy.classifiedRoutes) {
        final cap = LocalFirstPolicy.require(route);
        expect(cap.rationale.trim().isNotEmpty, isTrue,
            reason: 'المسار $route بلا مسوّغ مكتوب.');
        expect(cap.phase, matches(r'^PH-\d$'),
            reason: 'المسار $route له مرحلة غير صالحة: ${cap.phase}');
      }
    });

    test('5) المسارات التي تحتاج اتصالاً تُظهر نصاً صريحاً لا خطأ شبكة عاماً', () {
      expect(LocalFirstPolicy.onlineNoticeFor('/admin/reports'),
          contains('اتصال'));
      expect(LocalFirstPolicy.onlineNoticeFor('/admin/marketplace'),
          contains('اتصال'));
      expect(LocalFirstPolicy.onlineNoticeFor('/admin/connect'),
          contains('اتصال'));
      // المسارات التي تعمل بلا شبكة لا تعرض نص انتظار.
      expect(LocalFirstPolicy.onlineNoticeFor('/admin/manual-sales'), isNull);
    });

    test('6) تطبيع المسارات الفعلية إلى نمطها', () {
      expect(LocalFirstPolicy.isOfflineCapable('/product/cotton-shirt'), isTrue);
      expect(LocalFirstPolicy.isOfflineCapable('/orders/ord_12345'), isTrue);
      expect(LocalFirstPolicy.isOfflineCapable('/admin/reports'), isFalse);
    });

    test('7) إصدار السياسة معلن (للربط مع ADR)', () {
      expect(LocalFirstPolicy.policyVersion, matches(r'^\d+\.\d+\.\d+$'));
    });
  });
}
