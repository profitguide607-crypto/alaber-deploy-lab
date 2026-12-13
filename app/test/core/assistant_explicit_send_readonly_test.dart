import 'dart:async';
import 'dart:convert';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/sync/dio_sync_transport.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:app/core/sync/sync_models.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/connect/connect_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guest_authority_test_support.dart';

const privateQuestion = 'private-question-explicit-only-vector';

class _NoPush implements SyncTransport {
  _NoPush({this.allowMetadata = false});
  final bool allowMetadata;
  int pushes = 0;
  @override
  Future<SyncPushResult> push({
    required String deviceId,
    required LocalSyncOperation operation,
  }) async {
    pushes++;
    if (allowMetadata && operation.entityType == 'identity_probe') {
      return const SyncPushResult.applied();
    }
    throw StateError('background_chat_push_forbidden');
  }

  @override
  Future<SyncPullResult> pull({
    required String deviceId,
    required String? cursor,
  }) async => const SyncPullResult(nextCursor: null, entities: []);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GuestProbeFixture f;
  setUp(() async {
    f = GuestProbeFixture();
    await f.initialize();
    f.account();
  });
  tearDown(() => f.close());
  Future<dynamic> send() => f.container
      .read(connectRepositoryProvider)
      .chat(
        merchantId: guestCompany,
        customerId: f.actor!.id,
        message: privateQuestion,
        screenName: 'AccountScreen',
      );
  void noLocalConversation() {
    expect(f.db.entityRecords('assistant_message'), isEmpty);
    expect(f.db.pendingSyncCount(), 0);
    for (final name in [
      'entity_records',
      'sync_operations',
      'sync_conflicts',
      'cache_entries',
    ]) {
      final rows = f.raw
          .select('SELECT * FROM $name')
          .map((r) => Map<String, Object?>.from(r))
          .toList();
      expect(jsonEncode(rows), isNot(contains(privateQuestion)));
    }
  }

  test('explicit online send is a single request and does not retain conversation on disk', () async {
    f.adapter.respond = (_) => f.adapter.jsonResponse({
      'reply': 'Explicit reply',
      'suggestedActions': [],
    });
    final reply = await send();
    expect(reply.reply, 'Explicit reply');
    expect(f.adapter.seen, hasLength(1));
    expect(f.adapter.seen.single.path, '/assistant/chat');
    expect(f.adapter.seen.single.followRedirects, false);
    noLocalConversation();
  });

  for (final status in [401, 403, 408, 409, 429, 500, 502, 503]) {
    test('HTTP $status never creates a delayed conversation retry', () async {
      f.adapter.respond = (_) => f.adapter.jsonResponse({
        'message': 'private-transport-probe',
      }, status);
      await expectLater(send(), throwsA(isA<DioException>()));
      noLocalConversation();
      final seen = f.adapter.seen.length;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(f.adapter.seen.length, seen);
    });
  }
  for (final type in [
    DioExceptionType.connectionError,
    DioExceptionType.connectionTimeout,
    DioExceptionType.receiveTimeout,
    DioExceptionType.cancel,
  ]) {
    test('transport $type does not save or queue chat text', () async {
      f.adapter.respond = (o) =>
          throw DioException(requestOptions: o, type: type);
      await expectLater(send(), throwsA(isA<DioException>()));
      noLocalConversation();
    });
  }
  for (final held in [
    'offline',
    'restore',
    'maintenance',
    'local_account',
    'wrong_customer',
    'wrong_company',
  ]) {
    test('$held cannot submit an explicit remote question', () async {
      Object? lease;
      if (held == 'offline') {
        (f.container.read(
          networkSettingsProvider.notifier,
        ) as GuestProbeSettings).replace(
          f.container
              .read(networkSettingsProvider)
              .copyWith(mode: NetworkMode.offline),
        );
      }
      if (held == 'restore') {
        f.db.setSyncMetadata('restore_review_required', 'yes');
      }
      if (held == 'maintenance') lease = f.db.beginMaintenance();
      if (held == 'local_account') {
        (f.container.read(sessionProvider.notifier) as GuestProbeSession)
            .replace(
              const SessionUser(
                id: 'existing-account-1',
                email: '',
                isLocalOnly: true,
              ),
            );
      }
      final repo = f.container.read(connectRepositoryProvider);
      await expectLater(
        repo.chat(
          merchantId: held == 'wrong_company'
              ? 'another-company'
              : guestCompany,
          customerId: held == 'wrong_customer' ? 'other-account' : f.actor!.id,
          message: privateQuestion,
          screenName: 'AccountScreen',
        ),
        throwsStateError,
      );
      if (lease != null) f.db.endMaintenance(lease);
      expect(f.adapter.seen, isEmpty);
      noLocalConversation();
    });
  }

  for (final changed in [
    'account',
    'company',
    'warehouse',
    'authority',
    'maintenance',
  ]) {
    test(
      'delayed response after $changed does not publish an answer or persist text',
      () async {
        final entered = Completer<void>(), release = Completer<void>();
        f.adapter.respond = (_) async {
          entered.complete();
          await release.future;
          return f.adapter.jsonResponse({'reply': 'PRIVATE DELAYED ANSWER'});
        };
        final pending = send();
        final failed = expectLater(
          pending,
          throwsA(anyOf(isA<StateError>(), isA<DioException>())),
        );
        await entered.future;
        Object? lease;
        if (changed == 'account') f.account();
        if (changed == 'account') {
          (f.container.read(sessionProvider.notifier) as GuestProbeSession)
              .replace(
                SessionUser(
                  id: 'existing-account-1',
                  email: '',
                  displayName: 'new session',
                  isLocalOnly: false,
                ),
              );
        }
        if (changed == 'company') {
          f.container
              .read(selectedCompanyProvider.notifier)
              .select('other-company');
        }
        if (changed == 'warehouse') {
          f.container
              .read(selectedWarehouseProvider.notifier)
              .select('other-warehouse');
        }
        if (changed == 'authority') {
          (f.container.read(
            networkSettingsProvider.notifier,
          ) as GuestProbeSettings).replace(
            f.container
                .read(networkSettingsProvider)
                .copyWith(
                  apiBaseUrl: 'https://another.invalid/v1',
                  cloudApiBaseUrl: 'https://another.invalid/v1',
                ),
          );
        }
        if (changed == 'maintenance') lease = f.db.beginMaintenance();
        release.complete();
        await failed;
        if (lease != null) f.db.endMaintenance(lease);
        noLocalConversation();
      },
    );
  }

  test('legacy queued chat is preserved byte-for-byte and never pushed even by a standalone engine', () async {
    f.store.putAndQueue(
      type: 'assistant_message',
      id: 'legacy-chat',
      payload: {'message': privateQuestion},
      operationId: 'legacy-assistant-operation',
      operation: 'assistant-chat',
      requestHash: 'legacy-chat-request',
    );
    final before = Map<String, Object?>.from(
      f.db.syncOperation('legacy-assistant-operation')!,
    );
    final record = Map<String, Object?>.from(
      f.db.entityRecord('assistant_message', 'legacy-chat')!,
    );
    final transport = _NoPush();
    final engine = SyncEngine(f.db, transport);
    for (var i = 0; i < 2; i++) {
      final result = await engine.runOnce();
      expect(result.pushed, 0);
      expect(transport.pushes, 0);
      expect(f.db.syncOperation('legacy-assistant-operation'), before);
      expect(f.db.entityRecord('assistant_message', 'legacy-chat'), record);
    }
    final op = f.db.pendingSyncOperations().single;
    final direct = await DioSyncTransport(f.dio)
        .push(deviceId: f.db.deviceId(), operation: op);
    expect(direct.status, 'failed');
    expect(f.adapter.seen, isEmpty);
    expect(f.db.pendingSyncCount(), 1);
  });

  test(
    'a full legacy chat backlog cannot starve unrelated metadata sync',
    () async {
      for (var i = 0; i < 60; i++) {
        f.store.putAndQueue(
          type: 'assistant_message',
          id: 'old-chat-$i',
          payload: {'message': privateQuestion},
          operationId: 'old-chat-operation-$i',
          operation: 'assistant-chat',
          requestHash: 'old-chat-hash-$i',
        );
      }
      f.store.putAndQueue(
        type: 'identity_probe',
        id: 'probe',
        payload: {'metadata_only': true},
        operationId: 'metadata-probe-operation',
        operation: 'update',
        requestHash: 'metadata-probe-hash',
      );
      final original = [
        for (var i = 0; i < 60; i++)
          Map<String, Object?>.from(
            f.db.syncOperation('old-chat-operation-$i')!,
          ),
      ];
      final transport = _NoPush(allowMetadata: true);
      final result = await SyncEngine(f.db, transport).runOnce(batchSize: 50);
      expect(result.pushed, 1);
      expect(transport.pushes, 1);
      expect(
        f.db.syncOperation('metadata-probe-operation')!['status'],
        'applied',
      );
      for (var i = 0; i < 60; i++) {
        expect(f.db.syncOperation('old-chat-operation-$i'), original[i]);
      }
      expect(f.db.pendingSyncCount(), 60);
      expect(f.db.entityRecords('order'), isEmpty);
      expect(f.db.entityRecords('cart_line'), isEmpty);
    },
  );
}
