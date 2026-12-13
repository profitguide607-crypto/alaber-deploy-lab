import 'package:app/features/catalog/catalog_admin_repository.dart';
import 'package:app/features/catalog/catalog_batch_import.dart';
import 'package:app/features/catalog/catalog_import_export.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoRepository implements CatalogAdminRepository {
  int calls = 0;
  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls++;
    throw StateError('repository_io_prohibited');
  }
}

void main() {
  for (final width in [320.0, 360.0, 480.0]) {
    testWidgets(
      'disabled import/export RTL $width is read only and fits 1.5x',
      (t) async {
        final repository = _NoRepository();
        t.view.physicalSize = Size(width, 1200);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        await t.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.5)),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: child!,
                ),
              ),
              home: Scaffold(
                body: CatalogImportExportPanel(
                  companyId: 'inert-company',
                  repository: repository,
                  enabled: false,
                  onChanged: () => fail('disabled panel callback'),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final buttons = t.widgetList<OutlinedButton>(
          find.byType(OutlinedButton),
        );
        expect(buttons, hasLength(2));
        expect(buttons.every((b) => b.onPressed == null), true);
        expect(repository.calls, 0);
        expect(t.takeException(), isNull);
      },
    );
  }
  for (final company in ['', ' ']) {
    test(
      'invalid company prevents preflight and all callbacks "$company"',
      () async {
        final batch = CatalogBatchImport();
        var calls = 0;
        await expectLater(
          batch.run(
            company: company,
            rows: [],
            isCurrent: () => true,
            create: (_) async {
              calls++;
              return {};
            },
            image: (_, _, _) async {
              calls++;
              return {};
            },
          ),
          throwsFormatException,
        );
        expect(calls, 0);
        expect(batch.busy, false);
        expect(batch.reviewRequired, false);
      },
    );
  }
}
