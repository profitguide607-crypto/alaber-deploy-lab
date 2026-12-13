import 'dart:io';

import 'package:app/features/orders/guest_link_status_label.dart';
import 'package:app/modules/assistant/domain/assistant_intent.dart';
import 'package:app/modules/assistant/presentation/assistant_persona_selector.dart';
import 'package:app/modules/assistant/infrastructure/assistant_appearance_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final ar in [true, false]) {
    for (final status in [
      'pending',
      'sending',
      'applied',
      'failed',
      'conflict',
      'dead_letter',
      'private_internal_error',
      null,
    ]) {
      test(
        'link status $status uses public label Arabic=$ar without raw identifiers',
        () {
          final label = guestLinkStatusLabel(status, arabic: ar);
          expect(label, isNotEmpty);
          if (status != null) expect(label, isNot(contains(status)));
          expect(label, isNot(contains('private_internal_error')));
        },
      );
    }
  }
  for (final locale in ['ar', 'en']) {
    testWidgets('assistant selector has only product label locale=$locale', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [assistantAppearanceScopeProvider.overrideWithValue(null)],
          child: MaterialApp(
            locale: Locale(locale),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Scaffold(
              body: AssistantPersonaSelector(
                persona: AssistantPersona.customerService,
                disabled: false,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('المساعد'), findsOneWidget);
      expect(find.textContaining('لا تغير الصلاحيات'), findsNothing);
      expect(find.textContaining('لا تغيّر الصلاحيات'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  test(
    'bounded assistant and visit labels contain no development-only user text',
    () {
      final selector = File(
        'lib/modules/assistant/presentation/assistant_persona_selector.dart',
      ).readAsStringSync();
      expect(selector, isNot(contains('لا تغير الصلاحيات')));
      final admin = File(
        'lib/modules/assistant/presentation/local_assistant_admin.dart',
      ).readAsStringSync();
      expect(admin, isNot(contains('FAQ')));
      expect(admin, isNot(contains('مفاتيح API')));
      final card = File('lib/features/orders/guest_authority_card.dart')
          .readAsStringSync();
      expect(card, isNot(contains('طابور')));
      expect(card, isNot(contains('خادمية')));
      expect(card, isNot(contains("\${progress['status']}.")));
      // Safety disclosure is retained: cleanup must not imply local adoption.
      expect(card, contains('بيانات هذا الجهاز لا تنتقل'));
    },
  );
}
