import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../features/auth/auth_repository.dart';
import '../../modules/assistant/domain/assistant_intent.dart';
import '../../modules/assistant/presentation/assistant_avatar.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/local_offline/local_offline_config.dart';
import 'connect_repository.dart';
import 'connect_strings.dart';
import 'package:app/core/widgets/status_snack.dart';

class ConnectChatSheet extends ConsumerStatefulWidget {
  const ConnectChatSheet({
    required this.merchantId,
    required this.assistantName,
    required this.screenName,
    required this.customerId,
    this.productId,
    this.product,
    this.whatsappNumber,
    this.showWhatsAppContact = true,
    this.welcomeMessage,
    this.persona = AssistantPersona.customerService,
    super.key,
  });

  final String merchantId;
  final String assistantName;
  final String screenName;
  final String customerId;
  final String? productId;
  final Map<String, dynamic>? product;
  final String? whatsappNumber;
  final bool showWhatsAppContact;
  final String? welcomeMessage;
  final AssistantPersona persona;

  @override
  ConsumerState<ConnectChatSheet> createState() => _ConnectChatSheetState();
}

class _ConnectChatSheetState extends ConsumerState<ConnectChatSheet> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <_ChatMessage>[];
  bool _sending = false;
  bool _greetingAdded = false;
  bool _expired = false;
  SessionUser? _boundActor;
  String? _boundWarehouse, _boundAuthority;

  bool get _current =>
      mounted &&
      !_expired &&
      _boundActor != null &&
      _boundActor!.isActive &&
      !_boundActor!.mustChangePassword &&
      _boundActor!.id == widget.customerId &&
      identical(ref.read(sessionProvider).asData?.value, _boundActor) &&
      ref.read(selectedCompanyProvider) == widget.merchantId &&
      ref.read(selectedWarehouseProvider) == _boundWarehouse &&
      ref.read(networkSettingsProvider).effectiveApiBaseUrl == _boundAuthority;

  // B9: مجموعة أسئلة سريعة لكل شاشة/مستند — تنظيم عرض فقط بلا منطق جديد.
  List<String> get _screenPrompts {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    switch (widget.screenName) {
      case 'OrdersScreen':
        return ar
            ? ['ما حالة طلبي؟', 'متى يتم التوصيل؟', 'كيف أتابع شحنتي؟']
            : ['What is my order status?', 'When is delivery?', 'How do I track it?'];
      case 'CartScreen':
        return ar
            ? ['ما إجمالي السلة؟', 'ما طرق الدفع المتاحة؟', 'هل التوصيل مجاني؟']
            : ['What is my cart total?', 'What payment methods?', 'Is delivery free?'];
      case 'ProductScreen':
        return ar
            ? ['هل هذا المنتج متوفر؟', 'ما سعره النهائي؟', 'هل يوجد بديل مشابه؟']
            : ['Is this product in stock?', 'What is the final price?', 'Any similar item?'];
      case 'ProfileScreen':
        return ar
            ? ['كيف أحدّث بياناتي؟', 'كيف أفعّل البصمة؟']
            : ['How do I update my profile?', 'How do I enable biometrics?'];
      default:
        return ar
            ? ['كيف أبدأ الطلب؟', 'ما طرق الدفع؟', 'مع من أتواصل للدعم؟']
            : ['How do I start an order?', 'What are the payment methods?', 'Who supports me?'];
    }
  }

  String _promptKey(String q) => q.length > 12 ? q.substring(0, 12) : q;

  @override
  void initState() {
    super.initState();
    _boundActor = ref.read(sessionProvider).asData?.value;
    _boundWarehouse = ref.read(selectedWarehouseProvider);
    _boundAuthority = ref.read(networkSettingsProvider).effectiveApiBaseUrl;
    void invalidate() {
      if (!_current) _expired = true;
    }

    ref.listenManual(sessionProvider, (_, _) => invalidate());
    ref.listenManual(selectedCompanyProvider, (_, _) => invalidate());
    ref.listenManual(selectedWarehouseProvider, (_, _) => invalidate());
    ref.listenManual(networkSettingsProvider, (_, _) => invalidate());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_greetingAdded) return;
    _greetingAdded = true;
    final welcome = widget.welcomeMessage?.trim() ?? '';
    _messages.add(
      _ChatMessage(
        welcome.isEmpty ? ConnectStrings.of(context).subtitle : welcome,
        false,
        product: widget.product,
      ),
    );
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(sessionProvider);
    ref.watch(selectedCompanyProvider);
    ref.watch(selectedWarehouseProvider);
    ref.watch(networkSettingsProvider);
    if (!_current) {
      _expired = true;
      _messages.clear();
      _input.clear();
      return const SafeArea(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('تغير الحساب أو نطاق الاتصال. أعد فتح المساعد.'),
        ),
      );
    }
    final s = ConnectStrings.of(context);
    final height = MediaQuery.sizeOf(context).height * .78;
    return SizedBox(
      height: height,
      child: Column(
        children: [
          ListTile(
            leading: AssistantAvatar(
              persona: widget.persona,
              expression: _sending
                  ? AssistantExpression.thinking
                  : AssistantExpression.idle,
            ),
            title: Text(
              widget.assistantName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              s.chatTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const Divider(height: 1),
          // B9: الأسئلة السريعة تتغير بتغير الشاشة/نوع المستند
          if (_messages.length <= 1 && _screenPrompts.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final q in _screenPrompts)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ActionChip(
                        key: Key('connect-prompt-${_promptKey(q)}'),
                        label: Text(
                          q,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: _sending
                            ? null
                            : () {
                                _input.text = q;
                                _send();
                              },
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, index) => _messageTile(_messages[index]),
            ),
          ),
          if (widget.showWhatsAppContact &&
              widget.whatsappNumber?.isNotEmpty == true &&
              !localOfflineReview)
            TextButton.icon(
              onPressed: _openWhatsApp,
              icon: const Icon(Icons.chat_outlined),
              label: Text(s.contactWhatsApp),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      textInputAction: TextInputAction.send,
                      decoration: InputDecoration(hintText: s.chatHint),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    tooltip: s.send,
                    icon: _sending
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _messageTile(_ChatMessage message) => Align(
    alignment: message.fromCustomer
        ? AlignmentDirectional.centerEnd
        : AlignmentDirectional.centerStart,
    child: Container(
      constraints: const BoxConstraints(maxWidth: 340),
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: message.fromCustomer
            ? Theme.of(context).colorScheme.primaryContainer
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message.text),
          if (message.product != null) _productCard(message.product!),
          if (message.actions.isNotEmpty)
            Wrap(
              spacing: 6,
              children: message.actions.map(_actionChip).toList(),
            ),
        ],
      ),
    ),
  );

  Widget _productCard(Map<String, dynamic> product) {
    final name =
        (product['name'] ?? product['name_ar'] ?? product['name_en'] ?? '')
            .toString();
    final image =
        product['imageUrl']?.toString() ?? product['image_url']?.toString();
    final price =
        product['priceLabel']?.toString() ??
        '${product['priceMinor'] ?? ''} ${product['currency'] ?? ''}'.trim();
    final stock = product['availableStock']?.toString();
    return Card(
      child: ListTile(
        leading: image == null
            ? const Icon(Icons.inventory_2_outlined)
            : Image.network(
                image,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    const Icon(Icons.inventory_2_outlined),
              ),
        title: Text(name),
        subtitle: Text(
          [
            if (price.isNotEmpty) price,
            if (stock != null)
              '${ConnectStrings.of(context).availableStock}: $stock',
          ].join('\n'),
        ),
      ),
    );
  }

  Widget _actionChip(dynamic action) {
    final map = action is Map
        ? Map<String, dynamic>.from(action)
        : const <String, dynamic>{};
    final rawLabel = (map['label'] ?? action).toString();
    final id = map['id']?.toString() ?? rawLabel;
    final strings = ConnectStrings.of(context);
    final label = id == 'checkout'
        ? strings.checkout
        : (id == 'handoff' || id == 'human_handover')
        ? strings.handover
        : rawLabel;
    return ActionChip(
      label: Text(label),
      onPressed: () {
        if (!_current) return;
        if (id == 'checkout') {
          final router = GoRouter.of(context);
          Navigator.of(context).pop();
          router.go('/cart');
        } else {
          _input.text = id == 'human_handover' || id == 'handoff'
              ? strings.handover
              : label;
          _send();
        }
      },
    );
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending || !_current) return;
    setState(() {
      _sending = true;
      _messages.add(_ChatMessage(text, true));
      _input.clear();
    });
    _scrollToEnd();
    try {
      final response = await ref
          .read(connectRepositoryProvider)
          .chat(
            merchantId: widget.merchantId,
            message: text,
            screenName: widget.screenName,
            customerId: widget.customerId,
            productId: widget.productId,
          );
      if (!_current) return;
      setState(
        () => _messages.add(
          _ChatMessage(
            response.reply.isEmpty
                ? ConnectStrings.of(context).assistantUnavailable
                : response.reply,
            false,
            actions: response.suggestedActions,
            product: response.product,
          ),
        ),
      );
    } catch (_) {
      if (!_current) return;
      setState(
        () => _messages.add(
          _ChatMessage(ConnectStrings.of(context).assistantUnavailable, false),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        _scrollToEnd();
      }
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _openWhatsApp() async {
    if (!_current ||
        localOfflineReview ||
        !ref.read(networkSettingsProvider).allowsNetwork) {
      return;
    }
    final raw = widget.whatsappNumber?.replaceAll(RegExp(r'[^0-9]'), '') ?? '';
    if (!RegExp(r'^[1-9][0-9]{7,14}$').hasMatch(raw)) return;
    final uri = Uri.https('wa.me', '/$raw', {
      'text':
          'استفسار من التطبيق · ${widget.productId == null ? 'خدمة العملاء' : 'منتج ${widget.productId}'}',
    });
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      showAutoSnack(context, ConnectStrings.of(context).assistantUnavailable);
    }
  }
}

class _ChatMessage {
  const _ChatMessage(
    this.text,
    this.fromCustomer, {
    this.actions = const [],
    this.product,
  });
  final String text;
  final bool fromCustomer;
  final List<dynamic> actions;
  final Map<String, dynamic>? product;
}
