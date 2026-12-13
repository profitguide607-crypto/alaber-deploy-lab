import 'dart:async';

import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/connect/connect_chat_sheet.dart';
import 'package:app/features/connect/connect_models.dart';
import 'package:app/features/connect/connect_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/guest_authority_test_support.dart';

// Mock chat transport only: no DB, business rows or real external messaging.
class _ChatProbe implements ConnectRepository {
  final response = Completer<AssistantResponse>();
  int calls = 0;
  @override
  Future<AssistantResponse> chat({
    required String merchantId,
    required String message,
    required String screenName,
    required String customerId,
    String? productId,
  }) {
    calls++;
    return response.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('No other transport or database calls allowed');
}

void main() {
  for (final change in [
    'account',
    'company',
    'warehouse',
    'authority',
    'logout',
  ]) {
    testWidgets(
      'connected sheet hides old messages and rejects late reply after $change changes',
      (tester) async {
        final probe = _ChatProbe();
        final c = ProviderContainer(
          overrides: [
            sessionProvider.overrideWith(
              () => GuestProbeSession(
                const SessionUser(id: 'u', email: '', isLocalOnly: false),
              ),
            ),
            networkSettingsProvider.overrideWith(GuestProbeSettings.new),
            connectRepositoryProvider.overrideWithValue(probe),
          ],
        );
        addTearDown(c.dispose);
        await c.read(sessionProvider.future);
        c.read(selectedCompanyProvider.notifier).select('c');
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: c,
            child: const MaterialApp(
              home: Scaffold(
                body: ConnectChatSheet(
                  merchantId: 'c',
                  assistantName: 'Bound assistant',
                  screenName: 'ProfileScreen',
                  customerId: 'u',
                  welcomeMessage: 'Original scope greeting',
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.enterText(
          find.byType(TextField),
          'Original account question',
        );
        await tester.tap(find.byType(IconButton).last);
        await tester.pump();
        expect(probe.calls, 1);
        final original = c.read(sessionProvider).asData?.value;
        final originalSettings = c.read(networkSettingsProvider);
        switch (change) {
          case 'account':
            (c.read(sessionProvider.notifier) as GuestProbeSession).replace(
              const SessionUser(id: 'other-u', email: '', isLocalOnly: false),
            );
          case 'company':
            c.read(selectedCompanyProvider.notifier).select('other-company');
          case 'warehouse':
            c
                .read(selectedWarehouseProvider.notifier)
                .select('other-warehouse');
          case 'authority':
            (c.read(networkSettingsProvider.notifier) as GuestProbeSettings)
                .replace(
                  c
                      .read(networkSettingsProvider)
                      .copyWith(
                        apiBaseUrl: 'https://other.invalid/v1',
                        cloudApiBaseUrl: 'https://other.invalid/v1',
                      ),
                );
          case 'logout':
            (c.read(sessionProvider.notifier) as GuestProbeSession).replace(
              null,
            );
        }
        await tester.pump();
        expect(find.text('Original scope greeting'), findsNothing);
        expect(find.text('Original account question'), findsNothing);
        expect(find.byType(TextField), findsNothing);
        // Restoring the same scope must NOT resurrect this expired modal.
        (c.read(sessionProvider.notifier) as GuestProbeSession).replace(
          original,
        );
        c.read(selectedCompanyProvider.notifier).select('c');
        c.read(selectedWarehouseProvider.notifier).select(null);
        (c.read(networkSettingsProvider.notifier) as GuestProbeSettings)
            .replace(originalSettings);
        probe.response.complete(
          const AssistantResponse(
            reply: 'PRIVATE LATE REPLY',
            suggestedActions: [],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('PRIVATE LATE REPLY'), findsNothing);
        expect(probe.calls, 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
