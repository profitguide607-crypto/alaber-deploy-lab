import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/modules/assistant/infrastructure/local_assistant_service.dart';
import 'package:app/modules/assistant/presentation/local_assistant_chat.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guest_authority_test_support.dart';

void main() {
  testWidgets('clear view preserves the real local archive and does not sync', (
    tester,
  ) async {
    final f = GuestProbeFixture();
    addTearDown(f.close);
    const owner = SessionUser(
      id: 'archive-test-owner',
      email: '',
      isLocalOnly: true,
      isLocalAdmin: true,
    );
    const question = 'كيف أنسخ البيانات';
    const archive = 'assistant_chat_archive';
    final scope = '$guestCompany:${owner.id}';
    await tester.runAsync(() async {
      await f.initialize();
      (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
        owner,
      );
      f.store.put(type: 'session_user', id: owner.id, payload: owner.toJson());
      f.store.put(
        type: 'company',
        id: guestCompany,
        payload: {'id': guestCompany, 'is_active': true, 'local_only': true},
      );
      f.store.put(
        type: 'assistant_config',
        id: 'local-v1',
        scope: guestCompany,
        payload: {'enabled': true, 'memory_minutes': 5},
      );
      f.db.setSyncMetadata('local_session_user_id', '');
      f.container.read(selectedCompanyProvider.notifier).select(guestCompany);
      expect(
        (await f.container.read(localAssistantServiceProvider.future))?.valid,
        true,
      );
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: f.container,
        child: const MaterialApp(home: Scaffold(body: LocalAssistantChat())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), question);
    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('إرسال'));
      for (
        var i = 0;
        i < 100 && f.store.listScoped(archive, scope).isEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('نسخ'), findsOneWidget);
    final row = f.store.listScoped(archive, scope).single;
    expect(row['question'], question);
    expect(row['answer'], isNotEmpty);
    expect(row['is_deleted'], false);
    await tester.tap(find.byTooltip('مسح العرض فقط — السجل محفوظ'));
    await tester.pumpAndSettle();
    expect(find.text('نسخ'), findsNothing);
    expect(f.store.listScoped(archive, scope), [row]);
    expect(f.db.pendingSyncCount(), 0);
    expect(f.adapter.seen, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
