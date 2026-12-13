import 'dart:convert';

import '../../../core/database/local_entity_store.dart';
import '../../../core/database/local_database.dart';
import 'catalog_engine_models.dart';
import 'catalog_pricing.dart';
import 'catalog_stock.dart';
import '../../accounting/default_chart_of_accounts.dart';
import '../../accounting/local_cost_policy.dart';

part 'catalog_stock_adjustment.dart';

/// نتيجة حفظ واحدة: لا "نجاح" مبهم — نسبة صريحة + ما لم يُحفظ + هل ظهر في المتجر.
class CatalogSaveResult {
  const CatalogSaveResult({
    required this.productId,
    required this.percent,
    required this.persisted,
    required this.issues,
    this.stockPosted = false,
  });

  final String productId;
  final int percent;
  final bool persisted;
  final List<CatalogIssue> issues;
  final bool stockPosted;

  List<CatalogIssue> get blocking =>
      issues.where((CatalogIssue i) => i.blocking).toList(growable: false);

  bool get success => persisted && percent >= 100;

  String get message {
    if (persisted) {
      return 'تم حفظ تعريف المنتج؛ تحقق من النشر والربط في المتجر.';
    }
    if (blocking.isEmpty) return 'تعذّر الحفظ: لم يُكتب السجل';
    return 'لم يُحفظ: ${blocking.map((CatalogIssue i) => i.message).join(' · ')}';
  }
}

/// Definitions belong to a company; stock/publication additionally need a warehouse.
class CatalogEngineRepository {
  CatalogEngineRepository(
    this.store, {
    StockBook? stock,
    this.canReadCompany,
    this.canReadAccounting,
  }) : stock = stock ?? StockBook(store);

  final bool Function(String company)? canReadCompany;
  final bool Function(String company)? canReadAccounting;

  bool canReadStockFinancials(String? company) =>
      company != null &&
      company.isNotEmpty &&
      (canReadCompany?.call(company) ?? true) &&
      (canReadAccounting?.call(company) ?? true);

  List<StockMove> readStockMoves(String? company) =>
      canReadStockFinancials(company)
      ? stock.moves(companyId: company)
      : const [];

  Map<String, Map<String, int>> readJournalTotals(String? company) =>
      canReadStockFinancials(company)
      ? stock.journalCurrencyTotals(companyId: company)
      : const {};

  Map<String, int> readTrialBalance(String? company, String currency) =>
      canReadStockFinancials(company)
      ? stock.trialBalance(companyId: company, currency: currency)
      : const {};

  bool _readable(Map<String, dynamic>? row) {
    if (row == null) return false;
    final company = _companyOf(row);
    return company != null && (canReadCompany?.call(company) ?? true);
  }

  List<Map<String, dynamic>> companies() => store
      .list('company')
      .where((row) => canReadCompany?.call('${row['id'] ?? ''}') ?? true)
      .toList(growable: false);

  final LocalEntityStore store;
  final StockBook stock;

  static const String productType = 'product';

  /// حفظ ذرّي: التحقق أولاً، ثم كتابة السجل، ثم ترحيل حركة المخزون وقيدها.
  /// لا يكتمل الحفظ إذا فشل أي جزء — والنتيجة تحمل السبب برمز.
  CatalogSaveResult save(
    CatalogEngineDraft draft, {
    String? actor,
    String? operationId,
    String? adjustmentReason,
    int? expectedQuantity,
  }) {
    // Ownership must come from the guarded caller, never an arbitrary company.
    // A definition can remain unlinked; no warehouse is created by a read/save.
    final companyId = draft.companyId;
    if (companyId == null || companyId.trim().isEmpty) {
      return CatalogSaveResult(
        productId: draft.id ?? '',
        percent: engineCompleteness(draft),
        persisted: false,
        issues: validateEngineDraft(draft),
      );
    }
    final owner = store.get('company', companyId);
    if (owner == null ||
        ![true, 1].contains(owner['local_only']) ||
        [false, 0].contains(owner['is_active'])) {
      throw StateError('catalogue_local_company_required');
    }
    final warehouse = draft.warehouseId;
    if (warehouse != null && warehouse.isNotEmpty) {
      final row = store.get('warehouse', warehouse);
      if (row == null ||
          _companyOf(row) != companyId ||
          [false, 0].contains(row['is_active'] ?? row['active'])) {
        throw StateError('catalogue_warehouse_scope_invalid');
      }
    }
    if (store
        .list(productType)
        .any(
          (row) =>
              _companyOf(row) == companyId &&
              row['id'] != draft.id &&
              '${row['sku'] ?? ''}'.toLowerCase() ==
                  draft.sku.trim().toLowerCase(),
        )) {
      throw StateError('catalogue_duplicate_sku');
    }
    if (draft.stockQty < 0 ||
        draft.stockQty > 9007199254740991 ||
        draft.costPrice < 0 ||
        draft.costPrice > 9007199254740991 ||
        draft.salePrice < 0 ||
        draft.salePrice > 9007199254740991 ||
        draft.discountBp < 0 ||
        draft.discountBp > 10000) {
      throw StateError('catalogue_amount_out_of_range');
    }
    final List<CatalogIssue> issues = validateEngineDraft(draft);
    final int percent = engineCompleteness(draft);
    final List<CatalogIssue> blocking = issues
        .where((CatalogIssue i) => i.blocking)
        .toList(growable: false);
    if (blocking.isNotEmpty) {
      return CatalogSaveResult(
        productId: draft.id ?? '',
        percent: percent,
        persisted: false,
        issues: issues,
      );
    }

    final String id =
        draft.id ??
        'prd-${draft.sku.trim().toLowerCase()}-${DateTime.now().millisecondsSinceEpoch}';
    final CatalogEngineDraft finalDraft = draft.copyWith(id: id);
    final previous = store.get(productType, id);
    if (previous != null &&
        ((previous['company_id'] ?? previous['_company']) !=
                finalDraft.companyId ||
            (previous['warehouse_id'] != finalDraft.warehouseId &&
                !_canLinkDefinition(previous)))) {
      return CatalogSaveResult(
        productId: id,
        percent: percent,
        persisted: false,
        issues: [
          const CatalogIssue(
            'SCOPE_CHANGE_REQUIRES_TRANSFER',
            'نقل المنتج أو مخزونه يتطلب إجراء نقل مخزني.',
          ),
        ],
      );
    }
    final existingQuantity =
        previous == null ||
            finalDraft.warehouseId == null ||
            finalDraft.warehouseId!.isEmpty
        ? 0
        : stock.availableQuantity(
            companyId: finalDraft.companyId!,
            warehouseId: finalDraft.warehouseId!,
            productId: id,
          );
    if (expectedQuantity != null && expectedQuantity != existingQuantity) {
      throw StateError('stock_adjustment_evidence_or_quantity_changed');
    }
    final difference = finalDraft.stockQty - existingQuantity;
    final Map<String, dynamic> payload = {...?previous, ...finalDraft.toJson()};
    // مفاتيح يقرأها المتجر مباشرة: الشركة، المستودع، التوفّر، المخزون.
    payload['company_id'] = finalDraft.companyId;
    payload['warehouse_id'] = finalDraft.warehouseId;
    payload['in_stock'] = finalDraft.stockQty > 0;
    payload['availability_known'] = true;
    payload['stock'] = finalDraft.stockQty;
    payload['cost_price'] = finalDraft.costPrice;
    payload['price_minor'] = finalDraft.salePrice;
    payload['effective_price'] = storePrice(finalDraft).amount;
    payload['margin_bp'] = pricingFor(finalDraft).marginBp;
    payload['published'] = finalDraft.published;

    var stockPosted = false;
    store.database.transaction(() {
      store.put(type: productType, id: id, payload: payload);
      if (difference != 0) {
        stockPosted = _postStockAdjustment(
          draft: finalDraft,
          beforeQuantity: existingQuantity,
          difference: difference,
          actor: actor,
          operationId: operationId,
          reason: adjustmentReason,
          expectedQuantity: expectedQuantity,
        );
      }
      final saved = store.get(productType, id);
      if (saved == null || jsonEncode(saved) != jsonEncode(payload)) {
        throw StateError('catalogue_atomic_write_not_persisted');
      }
    });

    final bool persisted = store.get(productType, id) != null;
    return CatalogSaveResult(
      productId: id,
      percent: persisted ? 100 : percent,
      persisted: persisted,
      issues: issues,
      stockPosted: stockPosted,
    );
  }

  /// إظهار/إيقاف منتج من المتجر بلا حذف بياناته أو صوره.
  bool setPublished(String productId, {required bool published}) {
    final Map<String, dynamic>? row = store.get(productType, productId);
    if (!_readable(row)) return false;
    final draft = CatalogEngineDraft.fromJson(row!)
        .copyWith(published: published);
    if (published && validateEngineDraft(draft).any((i) => i.blocking)) {
      throw StateError('catalogue_publication_requires_link_and_review');
    }
    final int version = ((row['version'] as num?)?.toInt() ?? 0) + 2;
    store.put(
      type: productType,
      id: productId,
      payload: <String, dynamic>{
        ...row,
        'published': published,
        'state': published ? 'published' : 'draft',
        'version': version,
      },
      version: version,
    );
    return true;
  }

  /// أرشفة: يُخفى من المتجر ويُحفظ للمرجعية. لا حذف فعلي للملفات هنا.
  bool archive(String productId) => setPublished(productId, published: false);

  bool isPublished(String productId) => byId(productId)?.published ?? false;

  /// عدد الصور المحفوظة على القرص لمنتج — تُحذف عند الحذف النهائي.
  List<String> imageReferences(String productId) {
    final Map<String, dynamic>? row = store.get(productType, productId);
    if (!_readable(row)) return const [];
    final Object? album = row?['album'];
    if (album is! List) return const <String>[];
    return album
        .whereType<Map>()
        .map((Map e) => (e['reference'] ?? e['storage_key'] ?? '').toString())
        .where((String r) => r.startsWith('media:'))
        .toList(growable: false);
  }

  /// قراءة موحّدة: نفس المصدر الذي يقرأه المتجر، مع فلترة الشركة والمستودع.
  List<CatalogEngineDraft> products({
    String? companyId,
    String? warehouseId,
    String? query,
  }) {
    final String? needle = query?.trim().toLowerCase();
    return store
        .list(productType)
        .where((Map<String, dynamic> row) {
          if (!_readable(row)) return false;
          if (companyId != null && _companyOf(row) != companyId) return false;
          if (warehouseId != null &&
              row['warehouse_id'] != warehouseId &&
              '${row['warehouse_id'] ?? ''}'.isNotEmpty) {
            return false;
          }
          if (needle != null && needle.isNotEmpty) {
            final String hay =
                '${row['name_ar']} ${row['name_en']} ${row['sku']}'
                    .toLowerCase();
            if (!hay.contains(needle)) return false;
          }
          return true;
        })
        .map(CatalogEngineDraft.fromJson)
        .toList(growable: false);
  }

  CatalogEngineDraft? byId(String id) {
    final Map<String, dynamic>? row = store.get(productType, id);
    return !_readable(row) ? null : CatalogEngineDraft.fromJson(row!);
  }

  /// Read-only warehouse lookup. Initialization belongs to company creation.
  List<Map<String, dynamic>> warehouses({String? companyId}) {
    List<Map<String, dynamic>> rows = <Map<String, dynamic>>[
      ...store.list('warehouse'),
      ...store.list('warehouses'),
    ];
    if (companyId != null) {
      rows = rows
          .where((Map<String, dynamic> w) => _companyOf(w) == companyId)
          .toList(growable: false);
    }
    return rows.where(_readable).toList(growable: false);
  }

  bool _canLinkDefinition(Map<String, dynamic> row) {
    if ('${row['warehouse_id'] ?? ''}'.isNotEmpty ||
        row['state'] != 'draft' ||
        row['published'] != false ||
        row['stock'] != 0) {
      return false;
    }
    final id = row['id'];
    // Reject relinking if a stock/journal/order reference already exists.
    for (final type in [
      'stock_move',
      'stock_movement',
      'catalog_stock_move',
      'catalog_journal_entry',
      'order',
      'purchase_receipt',
      'sales_invoice',
    ]) {
      for (final entry in store.list(type)) {
        if (jsonEncode(entry).contains(jsonEncode(id))) return false;
      }
    }
    return true;
  }

  String? _companyOf(Map<String, dynamic> row) =>
      (row['company_id'] ?? row['_company'])?.toString();

  /// سياسة البيع: الافتراضي أن الزر يتبع الرصيد الفعلي — لا بيع بلا كمية.
  /// الواجهة تعرض المنتج دائماً، وتُظهر «غير متوفر» بدل حجب المنتج نفسه؛
  /// وتُرفع هذه السياسة إلى true من إعدادات المتجر عند الرغبة في البيع
  /// بالسالب (تحت الطلب) بوعي.
  bool allowSaleWithoutStock = false;

  bool canAddToCart({
    required String productId,
    required String companyId,
    required String warehouseId,
    int quantity = 1,
  }) {
    if (allowSaleWithoutStock) return true;
    return stock.availableQuantity(
          companyId: companyId,
          warehouseId: warehouseId,
          productId: productId,
        ) >=
        quantity;
  }

  CatalogPricing pricingOf(String productId) {
    final CatalogEngineDraft? draft = byId(productId);
    if (draft == null) throw StateError('منتج غير موجود: $productId');
    return pricingFor(draft);
  }

  Map<String, dynamic> dashboard({String? companyId}) {
    final List<CatalogEngineDraft> rows = products(companyId: companyId);
    var outOfStock = 0;
    var lowStock = 0;
    var published = 0;
    for (final CatalogEngineDraft d in rows) {
      if (d.stockQty <= 0) {
        outOfStock++;
      } else if (d.stockQty <= d.lowStockThreshold) {
        lowStock++;
      }
      if (d.published) published++;
    }
    final totals = readJournalTotals(companyId);
    final single = totals.length == 1 ? totals.values.single : null;
    return <String, dynamic>{
      'total': rows.length,
      'published': published,
      'outOfStock': outOfStock,
      'lowStock': lowStock,
      'journalDebit': single?['debit'] ?? (totals.isEmpty ? 0 : null),
      'journalCredit': single?['credit'] ?? (totals.isEmpty ? 0 : null),
      'journalByCurrency': totals,
      'balanced': totals.entries.every(
        (e) =>
            RegExp(r'^[A-Z]{3}$').hasMatch(e.key) &&
            e.value['debit'] == e.value['credit'],
      ),
    };
  }
}
