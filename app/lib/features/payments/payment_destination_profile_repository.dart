import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../auth/auth_repository.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/repository_write_scope.dart';
import '../../core/session/session_providers.dart';
import '../../core/widgets/image_reference_field.dart';
import '../accounting/payment_destination_store.dart';
import 'local_payment_service.dart';
import 'payment_destination_profile.dart';

class PaymentDestinationProfileRepository {
  PaymentDestinationProfileRepository(this.ref);
  final Ref ref;
  bool allowed(String company) {
    try {
      final session = ref.read(sessionProvider).asData?.value;
      final db = ref.read(localDatabaseProvider).asData?.value;
      if (session == null ||
          db == null ||
          db.isClosed ||
          ref.read(selectedCompanyProvider) != company) {
        return false;
      }
      final saved = session.isLocalOnly
          ? LocalEntityStore(db).get('session_user', session.id)
          : null;
      if (session.isLocalOnly && saved == null) return false;
      final actor = saved == null ? session : SessionUser.fromJson(saved);
      return actor.isActive &&
          !actor.isGuest &&
          !actor.mustChangePassword &&
          actor.hasPermissionFor(company, 'companies:manage');
    } catch (_) {
      return false;
    }
  }

  Future<T> work<T>(String company, Future<T> Function() action) =>
      runRepositoryWork(ref, action, isAllowed: () => allowed(company));
  String _type(String kind) {
    if (!{'bank', 'wallet'}.contains(kind)) {
      throw StateError('invalid_destination_kind');
    }
    return '${kind}_account';
  }

  Future<PaymentDestinationProfile> get(
    String company,
    String kind,
    String id,
  ) => work(company, () async {
    final local = ref.read(paymentDestinationStoreProvider);
    await local.authorize(company, write: true);
    final type = _type(kind);
    if (!await local.isLocal(company)) {
      final row =
          (await ref
                  .read(dioProvider)
                  .get<Map<String, dynamic>>(
                    '/companies/$company/payment-destinations/$kind/$id/profile',
                  ))
              .data;
      if (row == null) throw StateError('payment_profile_unavailable');
      return PaymentDestinationProfile.fromJson(row);
    }
    final row = (await local.store).get(type, '$company:$id');
    if (row == null || (row['_company'] ?? row['company_id']) != company) {
      throw StateError('payment_account_not_found');
    }
    return PaymentDestinationProfile.fromJson(
      row['customer_display'] is Map
          ? Map<String, dynamic>.from(row['customer_display'] as Map)
          : {
              'displayName': row['bank_name'] ?? row['provider_name'],
              'iconUrl': row['iconUrl'] ?? row['icon_url'],
              'appUrl': row['appUrl'] ?? row['app_url'],
              'storeUrl': row['storeUrl'] ?? row['store_url'],
            },
    );
  });
  Future<void> save(
    String company,
    String kind,
    String id,
    PaymentDestinationProfile profile,
  ) => work(company, () async {
    final local = ref.read(paymentDestinationStoreProvider);
    final type = _type(kind);
    await local.authorize(company, write: true);
    final input = profile.toJson();
    if (profile.revision < 0 ||
        profile.revision >= 9007199254740991 ||
        profile.displayName.trim().isEmpty ||
        profile.displayName.length > 120 ||
        profile.publicAccount.length > 160 ||
        profile.accountHolder.length > 160 ||
        profile.instructions.length > 1000 ||
        profile.referenceLabel.trim().isEmpty ||
        profile.referenceLabel.length > 80 ||
        (profile.showAccount && profile.publicAccount.trim().isEmpty)) {
      throw StateError('payment_profile_invalid');
    }
    final isLocal = await local.isLocal(company);
    if (!isLocal &&
        (profile.requireSenderAccount ||
            profile.requireAttachment ||
            profile.qrImage.isNotEmpty)) {
      throw StateError('server_extended_payment_profile_contract_required');
    }
    if (validateImageReference(profile.qrImage, allowLocal: isLocal) != null) {
      throw StateError('invalid_payment_qr_image');
    }
    if (validateImageReference(profile.iconUrl, allowLocal: isLocal) != null) {
      throw StateError('invalid_payment_icon');
    }
    for (final key in ['appUrl', 'storeUrl']) {
      final text = '${input[key]}';
      if (text.isEmpty) continue;
      final uri = Uri.tryParse(text);
      if (uri == null ||
          uri.scheme.isEmpty ||
          uri.userInfo.isNotEmpty ||
          ['javascript', 'file', 'data', 'intent'].contains(uri.scheme) ||
          (key == 'storeUrl' && (uri.scheme != 'https' || uri.host.isEmpty))) {
        throw StateError('invalid_payment_link');
      }
    }
    if (isLocal) {
      final store = await local.store;
      store.database.transaction(() {
        final row = store.get(type, '$company:$id');
        if (row == null || (row['_company'] ?? row['company_id']) != company) {
          throw StateError('payment_account_not_found');
        }
        final old = row['customer_display'] is Map
            ? row['customer_display'] as Map
            : const {};
        if ((old['revision'] ?? 0) != profile.revision) {
          throw StateError('payment_profile_revision_changed');
        }
        store.put(
          type: type,
          id: '$company:$id',
          payload: {
            ...row,
            'customer_display': {...input, 'revision': profile.revision + 1},
            kind == 'bank' ? 'bank_name' : 'provider_name': profile.displayName
                .trim(),
            'iconUrl': profile.iconUrl,
            'appUrl': profile.appUrl,
            'storeUrl': profile.storeUrl,
          },
        );
      });
    } else {
      // Do not turn an unconfirmed server edit into a local published method.
      await ref
          .read(dioProvider)
          .patch(
            '/companies/$company/payment-destinations/$kind/$id/profile',
            data: input,
          );
    }
    ref.read(paymentDataRevisionProvider.notifier).changed();
  });
}

final paymentDestinationProfileRepositoryProvider = Provider(
  PaymentDestinationProfileRepository.new,
);
