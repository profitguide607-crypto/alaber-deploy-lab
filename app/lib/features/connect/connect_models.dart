class ConnectStatus {
  const ConnectStatus({
    required this.merchantId,
    required this.connected,
    required this.isActive,
    required this.assistantEnabled,
    required this.assistantName,
    required this.assistantLocale,
    required this.whatsappNumber,
    required this.phoneNumberId,
    required this.wabaId,
    required this.storeApiUrl,
    required this.oauthReady,
    required this.features,
    required this.knowledge,
    this.isOffline = false,
  });

  final String merchantId;
  final bool connected;
  final bool isActive;
  final bool assistantEnabled;
  final String assistantName;
  final String assistantLocale;
  final String? whatsappNumber;
  final String? phoneNumberId;
  final String? wabaId;
  final String? storeApiUrl;
  final bool oauthReady;
  final Map<String, bool> features;
  final Map<String, dynamic> knowledge;
  /// True when this snapshot came from the local cache after a failed refresh.
  /// It is deliberately separate from `connected`: cached connectivity is not
  /// proof that the device can currently reach the server.
  final bool isOffline;

  bool featureEnabled(String key) => features[key] == true;

  factory ConnectStatus.fromJson(Map<String, dynamic> json) {
    final featureValues = json['features'];
    final knowledgeValues = json['knowledge'];
    final features = <String, bool>{};
    if (featureValues is Map) {
      for (final entry in featureValues.entries) {
        features[entry.key.toString()] =
            entry.value == true || entry.value == 1;
      }
    }
    return ConnectStatus(
      merchantId: json['merchantId']?.toString() ?? '',
      connected: _asBool(json['connected'] ?? json['isConnected']),
      isActive: _asBool(json['isActive'] ?? json['enabled']),
      assistantEnabled: _asBool(
        json['assistantEnabled'] ?? json['isActive'] ?? json['enabled'],
      ),
      assistantName: json['assistantName']?.toString() ?? 'AlABER Assistant',
      assistantLocale: json['assistantLocale']?.toString() ?? 'en',
      whatsappNumber: _optionalString(json['whatsappNumber']),
      phoneNumberId: _optionalString(json['phoneNumberId']),
      wabaId: _optionalString(json['wabaId']),
      storeApiUrl: _optionalString(json['storeApiUrl']),
      oauthReady: _asBool(json['oauthReady']),
      features: Map.unmodifiable(features),
      knowledge: knowledgeValues is Map
          ? Map<String, dynamic>.from(knowledgeValues)
          : const {},
      isOffline: _asBool(json['_offline']),
    );
  }
}

class AssistantResponse {
  const AssistantResponse({
    required this.reply,
    required this.suggestedActions,
    this.product,
  });

  final String reply;
  final List<dynamic> suggestedActions;
  final Map<String, dynamic>? product;

  factory AssistantResponse.fromJson(Map<String, dynamic> json) {
    final product = json['product'];
    final actions = json['suggestedActions'];
    return AssistantResponse(
      reply: json['reply']?.toString() ?? '',
      suggestedActions: actions is List ? List.unmodifiable(actions) : const [],
      product: product is Map ? Map<String, dynamic>.from(product) : null,
    );
  }
}

bool _asBool(Object? value) => value == true || value == 1 || value == 'true';

String? normalizeWhatsAppNumber(String value) {
  final normalized = value.trim().replaceAll(RegExp(r'[\s().-]'), '');
  if (!RegExp(r'^\+?[1-9]\d{7,14}$').hasMatch(normalized)) return null;
  return normalized;
}

bool isValidHttpsUrl(String value) {
  final uri = Uri.tryParse(value.trim());
  return uri != null &&
      uri.scheme.toLowerCase() == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;
}

String? _optionalString(Object? value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}
