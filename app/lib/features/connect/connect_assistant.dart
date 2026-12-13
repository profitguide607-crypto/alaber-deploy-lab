import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../catalog/product_detail_screen.dart';
import 'connect_chat_sheet.dart';
import 'connect_repository.dart';
import 'connect_strings.dart';
import '../../modules/assistant/infrastructure/local_assistant_service.dart';
import '../../modules/assistant/presentation/local_assistant_entry.dart';
import '../../modules/assistant/presentation/assistant_floating_dock.dart';
import '../../modules/assistant/presentation/assistant_avatar.dart';
import '../../modules/assistant/infrastructure/assistant_appearance_store.dart';

class ConnectAssistantOverlay extends ConsumerWidget {
  const ConnectAssistantOverlay({
    required this.child,
    required this.screenName,
    this.productSlug,
    super.key,
  });

  final Widget child;
  final String screenName;
  final String? productSlug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).asData?.value;
    final merchantId = ref.watch(selectedCompanyProvider);
    if (user == null || merchantId == null) {
      return child;
    }
    final local = ref.watch(localAssistantServiceProvider).asData?.value;
    if (local != null && local.valid && local.settings.enabled) {
      return LocalAssistantOverlay(
        // The local assistant is configured independently of the connected
        // header entry, so its dock must remain available on the catalog too.
        // The overlay already applies the user's floating preference.
        showFloating: true,
        child: child,
      );
    }
    final status = ref.watch(connectStatusProvider(merchantId)).asData?.value;
    if (status == null || !status.assistantEnabled) return child;
    if (status.features.isNotEmpty && !status.featureEnabled('assistant')) {
      return child;
    }

    // Keep the existing status owner, but use the header entry on store pages.
    if (screenName == 'HomeScreen') return child;

    var productId = productSlug;
    Map<String, dynamic>? productContext;
    if (productSlug != null) {
      final warehouse = ref.watch(selectedWarehouseProvider);
      final product = ref
          .watch(
            productDetailProvider(
              ProductScope(productSlug!, merchantId, warehouse),
            ),
          )
          .asData
          ?.value;
      productContext = product;
      productId = product?['id']?.toString() ?? productSlug;
    }

    final appearance = ref.watch(assistantAppearanceProvider);
    return AssistantFloatingOverlay(
      tooltip: ConnectStrings.of(context).chatTitle,
      avatar: AssistantAvatar(persona: appearance.persona, size: 42),
      onOpen: () {
        if (!identical(ref.read(sessionProvider).asData?.value, user) ||
            ref.read(selectedCompanyProvider) != merchantId) {
          return;
        }
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => ConnectChatSheet(
            merchantId: merchantId,
            assistantName: status.assistantName,
            persona: appearance.persona,
            screenName: screenName,
            productId: productId,
            product: productContext,
            customerId: user.id,
            whatsappNumber: status.whatsappNumber,
            showWhatsAppContact: status.features['whatsapp_contact'] != false,
            welcomeMessage:
                status.knowledge['welcomeMessage']?.toString() ?? '',
          ),
        );
      },
      child: child,
    );
  }
}

String connectScreenName(String path) {
  if (path.startsWith('/product/')) return 'ProductScreen';
  if (path == '/cart') return 'CartScreen';
  if (path == '/account') return 'ProfileScreen';
  if (path.startsWith('/orders')) return 'OrdersScreen';
  if (path == '/catalog' || path == '/categories') return 'HomeScreen';
  if (path == '/about') return 'AboutScreen';
  if (path == '/contact') return 'ContactScreen';
  return 'HomeScreen';
}
