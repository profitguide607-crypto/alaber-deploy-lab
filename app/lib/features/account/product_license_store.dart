import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/session/session_providers.dart';
import 'product_license.dart';

class ProductUpgradeRequired extends StateError {
  ProductUpgradeRequired() : super('product_upgrade_required');
}

class ProductLicenseView {
  const ProductLicenseView(
    this.workspace,
    this.document,
    this.license,
    this.companies,
  );
  final String workspace;
  final String? document;
  final ProductLicense? license;
  final int companies;
}

class ProductCompanyPermit {
  ProductCompanyPermit(this.document, this.license);
  final String? document;
  final ProductLicense? license;
  void check(LocalDatabase db, int companies) {
    if (db.appSetting('product_license_v1') != document) {
      throw ProductUpgradeRequired();
    }
    if (companies == 0 && document == null) return;
    if (license == null ||
        !license!.validAt(DateTime.now().toUtc()) ||
        companies >= license!.maxCompanies) {
      throw ProductUpgradeRequired();
    }
  }
}

class ProductLicenseStore {
  ProductLicenseStore(this.ref);
  final Ref ref;
  bool get allowed {
    final u = ref.read(sessionProvider).asData?.value;
    return u != null &&
        u.isWorkspaceOwner &&
        u.isActive &&
        !u.isGuest &&
        !u.mustChangePassword;
  }

  Future<Map<String, dynamic>> trust() async => Map<String, dynamic>.from(
    jsonDecode(
      await rootBundle.loadString('assets/security/license-public.json'),
    ),
  );
  Future<ProductLicenseView> read() async {
    if (!allowed) throw StateError('license_owner_required');
    final actor = ref.read(sessionProvider).asData?.value;
    final db = await ref.read(localDatabaseProvider.future);
    final raw = db.appSetting('product_license_v1'),
        workspace = db.syncMetadata('device_id');
    if (workspace == null || workspace.isEmpty) {
      throw StateError('license_workspace_unavailable');
    }
    ProductLicense? license;
    if (raw != null) {
      try {
        license = await ProductLicense.verify(
          raw,
          workspace,
          await trust(),
          DateTime.now().toUtc(),
        );
      } on FormatException {
        license = null;
      }
    }
    if (!allowed ||
        !identical(actor, ref.read(sessionProvider).asData?.value) ||
        !identical(db, ref.read(localDatabaseProvider).asData?.value) ||
        raw != db.appSetting('product_license_v1')) {
      throw StateError('license_context_changed');
    }
    return ProductLicenseView(
      workspace,
      raw,
      license,
      LocalEntityStore(db).list('company').length,
    );
  }

  Future<void> importLicense(String input) {
    if (input.length > 20000 || !allowed) {
      throw StateError('license_import_denied');
    }
    final snapshot = input;
    return runRepositoryWork(ref, () async {
      final db = ref.read(localDatabaseProvider).asData!.value;
      final workspace = db.syncMetadata('device_id');
      if (workspace == null) throw StateError('license_workspace_unavailable');
      await ProductLicense.verify(
        snapshot,
        workspace,
        await trust(),
        DateTime.now().toUtc(),
      );
      db.transaction(() {
        if (!allowed || db.syncMetadata('device_id') != workspace) {
          throw StateError('license_context_changed');
        }
        db.setAppSetting('product_license_v1', snapshot);
        if (db.appSetting('product_license_v1') != snapshot) {
          throw StateError('license_readback_failed');
        }
      });
    }, isAllowed: () => allowed);
  }

  Future<ProductCompanyPermit> permitCreation() async {
    final view = await read();
    final permit = ProductCompanyPermit(view.document, view.license);
    permit.check(ref.read(localDatabaseProvider).asData!.value, view.companies);
    return permit;
  }
}

final productLicenseStoreProvider = Provider((ref) => ProductLicenseStore(ref));
final productLicenseViewProvider = FutureProvider.autoDispose((ref) {
  ref.watch(sessionProvider);
  ref.watch(localDatabaseProvider);
  return ref.watch(productLicenseStoreProvider).read();
});
