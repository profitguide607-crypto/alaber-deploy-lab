import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/database/local_entity_store.dart';
import 'local_sales_tax_policy.dart';

/// Integer-only local invoice snapshots: discounts first, tax once, delivery once.
/// Snapshots, not today's policy, drive recognition, refunds and later reports.
class LocalSalesTax {
  LocalSalesTax(this.store);
  final LocalEntityStore store;
  static const protocol = 'local-sales-tax-v1';
  static int money(Object? value) {
    if (value is! int || value < 0 || value > 9007199254740991) {
      throw StateError('tax_amount_invalid');
    }
    return value;
  }

  static int exact(BigInt n) {
    if (n < BigInt.zero || n > BigInt.from(9007199254740991)) {
      throw StateError('tax_amount_out_of_range');
    }
    return n.toInt();
  }

  static int product(int a, int b) =>
      exact(BigInt.from(money(a)) * BigInt.from(money(b)));
  static int rounded(int base, int rate, int denominator) => exact(
    (BigInt.from(money(base)) * BigInt.from(money(rate)) +
            BigInt.from(denominator ~/ 2)) ~/
        BigInt.from(denominator),
  );
  static int share(int value, int before, int quantity, int total) {
    if (total <= 0 || quantity < 0 || before < 0 || before + quantity > total) {
      throw StateError('tax_return_quantity_invalid');
    }
    final v = BigInt.from(money(value)), d = BigInt.from(total);
    return exact(
      v * BigInt.from(before + quantity) ~/ d - v * BigInt.from(before) ~/ d,
    );
  }

  static String fingerprint(Map<String, dynamic> quote) {
    final body = Map<String, dynamic>.from(quote)..remove('hash');
    return sha256.convert(utf8.encode(jsonEncode(body))).toString();
  }

  Map<String, dynamic> quote({
    required String company,
    required String warehouse,
    required String currency,
    required List<Map<String, dynamic>> items,
    required int delivery,
    int discount = 0,
    Map<String, dynamic>? frozen,
  }) {
    money(delivery);
    money(discount);
    final owner = store.get('company', company);
    if (owner == null ||
        (owner['local_only'] != true && owner['local_only'] != 1)) {
      throw StateError('server_delivery_quote_required');
    }
    if (items.isEmpty ||
        items.length > 100 ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      throw StateError('tax_invoice_lines_invalid');
    }
    final policy = LocalSalesTaxPolicy(store, company),
        on = frozen?['pricing_date']?.toString() ?? LocalSalesTaxPolicy.today();
    if (frozen != null &&
        (frozen['protocol'] != protocol ||
            frozen['hash'] != fingerprint(frozen) ||
            frozen['company_id'] != company ||
            frozen['warehouse_id'] != warehouse ||
            frozen['currency'] != currency)) {
      throw StateError('tax_snapshot_invalid');
    }
    final settings = frozen == null
        ? policy.effective(on)
        : {
            'revision': frozen['settings_revision'],
            'enabled': frozen['rule_id'] != null,
            'price_mode': frozen['price_mode'],
            'display_mode': frozen['display_mode'],
          };
    final enabled = settings['enabled'] == true;
    final rule = frozen == null
        ? (enabled ? policy.eligible(settings, on) : null)
        : (enabled
              ? {
                  'id': frozen['rule_id'],
                  'rate_bps': frozen['rate_bps'],
                  'output_account_id': frozen['tax_account_id'],
                }
              : null);
    final companyRow = store.get('company', company);
    if (enabled &&
        currency !=
            '${companyRow?['functional_currency'] ?? companyRow?['currency']}') {
      throw StateError('tax_functional_currency_required');
    }
    final rate = rule?['rate_bps'] as int? ?? 0;
    final priceMode = '${settings['price_mode']}',
        mode = '${settings['display_mode']}';
    final normalized = <Map<String, dynamic>>[];
    final ids = <String>{};
    int gross = 0;
    for (final item in items) {
      final id = '${item['variant_id'] ?? item['variantId'] ?? ''}';
      final qty = money(item['quantity']),
          price = money(item['unit_price_minor']);
      if (id.isEmpty ||
          !ids.add(id) ||
          qty < 1 ||
          qty > 100000 ||
          item['currency'] != currency) {
        throw StateError('tax_invoice_lines_invalid');
      }
      final amount = product(qty, price);
      gross = exact(BigInt.from(gross) + BigInt.from(amount));
      normalized.add({
        'product_id': id,
        'quantity': qty,
        'unit_price_minor': price,
        'gross_minor': amount,
      });
    }
    normalized.sort(
      (a, b) => '${a['product_id']}'.compareTo('${b['product_id']}'),
    );
    if (discount > gross) throw StateError('tax_discount_exceeds_goods');
    int cumulative = 0, priorDiscount = 0, netProducts = 0, taxes = 0;
    for (final line in normalized) {
      cumulative += line['gross_minor'] as int;
      final allocated = gross == 0
          ? 0
          : exact(
              BigInt.from(discount) *
                  BigInt.from(cumulative) ~/
                  BigInt.from(gross),
            );
      final lineDiscount = allocated - priorDiscount;
      priorDiscount = allocated;
      final base = (line['gross_minor'] as int) - lineDiscount;
      final tax = rate == 0
          ? 0
          : rounded(
              base,
              rate,
              priceMode == 'inclusive' ? 10000 + rate : 10000,
            );
      final net = priceMode == 'inclusive' ? base - tax : base;
      line.addAll({
        'discount_minor': lineDiscount,
        'net_minor': net,
        'tax_minor': tax,
        'total_minor': net + tax,
      });
      netProducts = exact(BigInt.from(netProducts) + BigInt.from(net));
      taxes = exact(BigInt.from(taxes) + BigInt.from(tax));
    }
    final deliveryTax = rate == 0
        ? 0
        : rounded(
            delivery,
            rate,
            priceMode == 'inclusive' ? 10000 + rate : 10000,
          );
    final netDelivery = priceMode == 'inclusive'
        ? delivery - deliveryTax
        : delivery;
    taxes = exact(BigInt.from(taxes) + BigInt.from(deliveryTax));
    final total = exact(
      BigInt.from(netProducts) + BigInt.from(netDelivery) + BigInt.from(taxes),
    );
    final account = rule == null
        ? null
        : policy.account('${rule['output_account_id']}');
    final result = <String, dynamic>{
      'protocol': protocol,
      'company_id': company,
      'warehouse_id': warehouse,
      'currency': currency,
      'pricing_date': on,
      'settings_revision': settings['revision'],
      'rule_id': rule?['id'],
      'price_mode': priceMode,
      'display_mode': mode,
      'rate_bps': rate,
      'tax_type': frozen?['tax_type'] ?? rule?['tax_type'],
      'treatment': frozen?['treatment'] ?? rule?['treatment'],
      'rule_code': frozen?['rule_code'] ?? rule?['code'],
      'jurisdiction_code':
          frozen?['jurisdiction_code'] ?? settings['jurisdiction_code'],
      'tax_account_id': account?['id'],
      'tax_account_code': account?['code'],
      'subtotal_minor': gross,
      'discount_minor': discount,
      'net_products_minor': netProducts,
      'delivery_fee_minor': delivery,
      'net_delivery_minor': netDelivery,
      'delivery_tax_minor': deliveryTax,
      'tax_minor': taxes,
      'total_minor': total,
      'lines': normalized,
    };
    result['hash'] = fingerprint(result);
    return result;
  }

  static Map<String, dynamic>? snapshot(Map<String, dynamic> order) {
    final raw = order['local_tax_snapshot'];
    if (raw == null) {
      return null; // Legacy documents keep their original zero-tax contract.
    }
    if (raw is! Map) throw StateError('tax_snapshot_invalid');
    final q = Map<String, dynamic>.from(raw);
    if (q['protocol'] != protocol ||
        q['hash'] != fingerprint(q) ||
        q['company_id'] != order['company_id'] ||
        q['warehouse_id'] != order['warehouse_id'] ||
        q['currency'] != order['currency'] ||
        (order['tax_minor'] != null && q['tax_minor'] != order['tax_minor']) ||
        (order['discount_minor'] != null &&
            q['discount_minor'] != order['discount_minor']) ||
        !['inclusive', 'exclusive'].contains(q['price_mode']) ||
        !['none', 'summary', 'line'].contains(q['display_mode']) ||
        q['subtotal_minor'] != order['subtotal_minor'] ||
        q['total_minor'] != order['total_minor'] ||
        q['delivery_fee_minor'] != order['delivery_fee_minor']) {
      throw StateError('tax_snapshot_invalid');
    }
    final source = (order['items'] as List).whereType<Map>().toList();
    final lines = (q['lines'] as List).whereType<Map>().toList();
    if (source.length != lines.length ||
        source.any(
          (s) =>
              lines
                  .where(
                    (l) =>
                        l['product_id'] ==
                            '${s['variantId'] ?? s['variant_id']}' &&
                        l['quantity'] == s['quantity'] &&
                        l['unit_price_minor'] == s['unit_price_minor'],
                  )
                  .length !=
              1,
        )) {
      throw StateError('tax_snapshot_lines_changed');
    }
    final rate = money(q['rate_bps']);
    if (rate > 10000) throw StateError('tax_snapshot_invalid');
    final denominator = q['price_mode'] == 'inclusive' ? 10000 + rate : 10000;
    if (money(q['delivery_tax_minor']) !=
        rounded(money(q['delivery_fee_minor']), rate, denominator)) {
      throw StateError('tax_snapshot_invalid');
    }
    int net = 0, tax = money(q['delivery_tax_minor']), gross = 0, discount = 0;
    for (final line in lines) {
      if (money(line['gross_minor']) !=
              product(
                money(line['quantity']),
                money(line['unit_price_minor']),
              ) ||
          money(line['net_minor']) + money(line['tax_minor']) !=
              money(line['total_minor'])) {
        throw StateError('tax_snapshot_invalid');
      }
      net = exact(BigInt.from(net) + BigInt.from(money(line['net_minor'])));
      tax = exact(BigInt.from(tax) + BigInt.from(money(line['tax_minor'])));
      gross = exact(
        BigInt.from(gross) + BigInt.from(money(line['gross_minor'])),
      );
      discount += money(line['discount_minor']);
      final afterDiscount =
          money(line['gross_minor']) - money(line['discount_minor']);
      if (afterDiscount < 0 ||
          money(line['tax_minor']) !=
              rounded(afterDiscount, rate, denominator) ||
          (q['price_mode'] == 'inclusive'
                  ? afterDiscount
                  : afterDiscount + money(line['tax_minor'])) !=
              money(line['total_minor'])) {
        throw StateError('tax_snapshot_invalid');
      }
    }
    if (net != money(q['net_products_minor']) ||
        tax != money(q['tax_minor']) ||
        gross != money(q['subtotal_minor']) ||
        discount != money(q['discount_minor']) ||
        money(q['net_delivery_minor']) + tax + net != money(q['total_minor']) ||
        money(q['net_delivery_minor']) +
                (q['price_mode'] == 'inclusive'
                    ? money(q['delivery_tax_minor'])
                    : 0) !=
            money(q['delivery_fee_minor'])) {
      throw StateError('tax_snapshot_invalid');
    }
    return q;
  }
}
