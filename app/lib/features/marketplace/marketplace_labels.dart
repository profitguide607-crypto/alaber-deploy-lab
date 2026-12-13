/// Presentation only: wire keys, source facts and accounting stay unchanged.
class MarketplaceLabels {
  const MarketplaceLabels({required this.arabic});
  final bool arabic;

  static const _listing = <String, (String, String)>{
    'direct': ('بيع مباشر', 'Direct sale'),
    'ready_to_ship': ('جاهز للشحن', 'Ready to ship'),
    'rfq': ('طلب عرض سعر', 'Request a quotation'),
    'dropship': ('شحن من المورد إلى العميل', 'Supplier-to-customer shipping'),
    'consignment': ('بضاعة بالأمانة', 'Consignment'),
    'wholesale': ('بيع بالجملة', 'Wholesale'),
    'agent_offer': ('عرض وكيل', 'Agent offer'),
  };
  static const _fulfillment = <String, (String, String)>{
    'supplier': ('ينفذه المورد', 'Fulfilled by supplier'),
    'retailer': ('ينفذه المتجر', 'Fulfilled by retailer'),
    'platform': ('تنفذه المنصة', 'Fulfilled by platform'),
    'third_party': ('شركة شحن أو توصيل خارجية', 'Third-party logistics'),
  };

  Map<String, String> get listingModes => _options(_listing);
  Map<String, String> get fulfillmentModes => _options(_fulfillment);

  Map<String, String> _options(Map<String, (String, String)> source) =>
      Map.unmodifiable(source.map((key, text) => MapEntry(key, _text(text))));

  String _text((String, String) text) => arabic ? text.$1 : text.$2;

  String listing(Object? key) {
    final text = _listing[key];
    return text == null
        ? (arabic ? 'نوع عرض غير موثق' : 'Unknown listing type')
        : _text(text);
  }

  String get purpose => arabic
      ? 'هذه شاشة اختيارية لعروض الشركاء ومصادر التوريد؛ ليست شرطًا للبيع أو الاستلام المحلي. شركة التوصيل مزود خدمة مستقل، وليست شركة جديدة في مساحة عملك. عرض جهة تنفيذ هنا لا يربط حسابها ولا يرحّل عمولة تلقائيًا.'
      : 'Optional partner offers and sourcing, not required for local sales or receipt. A delivery company is a service provider, not a new workspace company. A fulfillment label neither links a ledger account nor posts a commission.';

  /// Unknown, missing and unsupported capabilities must never imply support.
  static bool supportsLotTracking(Object? capability) =>
      capability == 'optional_lot_level' ||
      capability == 'required_for_category';
}
