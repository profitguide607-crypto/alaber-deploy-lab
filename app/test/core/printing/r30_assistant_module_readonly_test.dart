import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/catalog/engine/catalog_engine_repository.dart';
import 'package:app/modules/assistant/domain/assistant_contracts.dart';
import 'package:app/modules/assistant/domain/assistant_settings.dart';
import 'package:app/modules/assistant/application/local_assistant_engine.dart';

class NoDatabaseReads implements LocalEntityStore {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('No DB or transactions in these boundary tests');
}

class ReadRows implements AssistantReadPort {
  ReadRows(this.rows);
  final List<AssistantRecord> rows;
  @override
  Future<List<AssistantRecord>> search(
    AssistantScope scope,
    String query,
    int limit,
  ) async => rows;
}

AssistantScope scope() => AssistantScope(
  user: 'actor',
  company: 'scope',
  warehouse: 'store',
  permissions: {'catalog:read'},
);
void main() {
  test(
    'assistant is disabled and conversation persistence is off by default',
    () {
      final defaults = AssistantSettings.fromJson(null);
      expect(defaults.enabled, isFalse);
      expect(defaults.floating, isFalse);
      expect(defaults.memoryMinutes, 0);
      expect(defaults.toJson()['cloud_enabled'], isFalse);
      expect(defaults.toJson()['conversation_persistence'], isFalse);
      expect(
        AssistantSettings.fromJson({'memory_minutes': 999}).memoryMinutes,
        0,
      );
      expect(
        AssistantSettings.fromJson({'memory_minutes': 5}).memoryMinutes,
        5,
      );
    },
  );
  test('Arabic normalization affects search only and supports SKU tokens', () {
    expect(normalizeAssistantSearch('إسْتِعادة الـنُّسخة'), 'استعادة النسخة');
    expect(
      assistantSearchScore('نسخة', 'النسخة الاحتياطية', ''),
      greaterThan(0),
    );
    expect(assistantSearchScore('SKU-42', 'SKU-42', ''), greaterThan(0));
    expect(assistantSearchScore('unrelated', 'guide', 'text'), 0);
  });
  for (var n = 0; n < 70; n++) {
    test('guide source and scope evidence $n', () async {
      final result = await LocalAssistantEngine(
        read: ReadRows([
          AssistantRecord(
            id: 'guide:$n',
            company: 'scope',
            kind: AssistantRecordKind.guide,
            approved: true,
            title: 'Guide',
            text: 'Approved guidance $n',
          ),
        ]),
        isCurrent: (_) => true,
      ).answer(scope(), 'guidance $n');
      expect(result.sources, ['guide:$n']);
      expect(result.text, contains('Approved guidance $n'));
    });
  }
  for (var n = 0; n < 20; n++) {
    test('only published product from current warehouse $n', () async {
      final result = await LocalAssistantEngine(
        read: ReadRows([
          AssistantRecord(
            id: 'product:$n',
            company: 'scope',
            warehouse: 'store',
            kind: AssistantRecordKind.product,
            published: true,
            title: 'Product',
            text: 'Published description',
          ),
          const AssistantRecord(
            id: 'foreign',
            company: 'another',
            warehouse: 'store',
            kind: AssistantRecordKind.product,
            published: true,
            title: 'Not visible',
            text: 'Private',
          ),
          const AssistantRecord(
            id: 'unpublished',
            company: 'scope',
            warehouse: 'store',
            kind: AssistantRecordKind.product,
            title: 'Draft',
            text: 'Private draft',
          ),
        ]),
        isCurrent: (_) => true,
      ).answer(scope(), 'description');
      expect(result.sources, ['product:$n']);
      expect(result.text, isNot(contains('Private')));
    });
  }
  for (var n = 0; n < 10; n++) {
    test('cross-company knowledge rejected $n', () async {
      final result = await LocalAssistantEngine(
        read: ReadRows([
          AssistantRecord(
            id: 'faq:$n',
            company: 'another',
            approved: true,
            kind: AssistantRecordKind.faq,
            title: 'Other',
            text: 'Secret',
          ),
        ]),
        isCurrent: (_) => true,
      ).answer(scope(), 'question');
      expect(result.sources, isEmpty);
      expect(result.text, isNot(contains('Secret')));
    });
  }
  test('all-company financial read never touches the database', () {
    final repo = CatalogEngineRepository(
      NoDatabaseReads(),
      canReadCompany: (_) => true,
      canReadAccounting: (_) => true,
    );
    expect(repo.readStockMoves(null), isEmpty);
    expect(repo.readJournalTotals(null), isEmpty);
    expect(repo.readTrialBalance(null, 'USD'), isEmpty);
  });
  test('foreign or no-accounting scope never reads stock or journals', () {
    for (final permitCompany in [true, false]) {
      final repo = CatalogEngineRepository(
        NoDatabaseReads(),
        canReadCompany: (_) => permitCompany,
        canReadAccounting: (_) => false,
      );
      expect(repo.readStockMoves('scope'), isEmpty);
      expect(repo.readJournalTotals('scope'), isEmpty);
      expect(repo.readTrialBalance('scope', 'USD'), isEmpty);
    }
  });
  test('production module has no network or financial write capability', () {
    final file = File(
      'lib/modules/assistant/infrastructure/local_assistant_service.dart',
    ).readAsStringSync();
    for (final forbidden in [
      'dioProvider',
      'http.Client',
      'JournalBook(',
      '.execute(',
      'sendOutbound',
    ]) {
      expect(file, isNot(contains(forbidden)));
    }
    expect(file, contains('runRepositoryWork'));
    expect(file, contains('contextCurrent(scope)'));
    expect(file, contains("store.get('session_user', live.id)"));
    expect(file, contains('db.isMaintenanceActive'));
    expect(file, contains("'approved': false"));
    final products = File(
      'lib/modules/assistant/infrastructure/assistant_product_knowledge.dart',
    ).readAsStringSync();
    expect(
      file,
      matches(RegExp(r'assistantProducts\(\s*store,\s*scope,\s*query')),
    );
    expect(products, contains("row['published'] != true"));
    expect(products, contains("row['warehouse_id'] != scope.warehouse"));
    expect(products, contains('current(scope)'));
    expect(products, isNot(contains('store.put')));
    final ui = File('lib/features/catalog/catalog_hub_reports.dart')
        .readAsStringSync();
    expect(ui, isNot(contains('repo.stock.')));
    expect(ui, contains('repo.readJournalTotals(_companyId)'));
    final chat = File(
      'lib/modules/assistant/presentation/local_assistant_chat.dart',
    ).readAsStringSync();
    expect(chat, contains('history.clear()'));
    expect(chat, contains('timer?.cancel()'));
    expect(chat, contains('Stopwatch()'));
    expect(chat, isNot(contains('store.put')));
  });
}
