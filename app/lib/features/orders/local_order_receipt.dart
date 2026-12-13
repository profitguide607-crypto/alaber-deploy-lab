import 'dart:convert';

import '../../core/printing/reference_print_style.dart';
import '../../core/printing/guarded_document_preview.dart';
import '../catalog/catalog_image_content.dart';

import '../accounting/local_sales_tax.dart';

import '../catalog/catalog_money.dart';
import '../account/company_profile_repository.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:flutter/material.dart';
import 'package:app/core/widgets/status_snack.dart';

/// A local representation of an order. It is intentionally not an invoice.
part 'local_order_receipt_actions.dart';
part 'local_order_receipt_tax.dart';
part 'local_order_receipt_print.dart';

class LocalOrderReceiptDocument {
  LocalOrderReceiptDocument({
    required this.orderId,
    required this.orderNumber,
    required this.status,
    required this.currency,
    required this.totalMinor,
    required this.createdAt,
    required this.lines,
    required this.isPending,
    this.company = const {},
    this.deliveryFee = 0,
    this.taxSnapshot,
  });

  factory LocalOrderReceiptDocument.fromOrder(Map<String, dynamic> order) {
    final id = order['id']?.toString().trim() ?? '';
    if (id.isEmpty) {
      throw const FormatException('Local order receipt requires an order id');
    }
    final status = order['status']?.toString().trim() ?? '';
    final lines = (order['items'] as List? ?? const [])
        .whereType<Map>()
        .map((line) => line.cast<String, dynamic>())
        .toList(growable: false);
    return LocalOrderReceiptDocument(
      company: Map<String, dynamic>.from(order['company'] as Map? ?? {}),
      taxSnapshot: LocalSalesTax.snapshot(order),
      deliveryFee: (order['delivery_fee_minor'] as num?)?.toInt() ?? 0,
      orderId: id,
      orderNumber: order['order_number']?.toString().trim().isNotEmpty == true
          ? order['order_number'].toString()
          : id,
      status: status.isEmpty ? 'unknown' : status,
      currency: order['currency']?.toString().trim() ?? '',
      totalMinor: (order['total_minor'] as num?)?.toInt(),
      createdAt: order['created_at']?.toString(),
      lines: lines,
      isPending:
          order['local_pending'] == true ||
          const {'pending', 'pending_sync', 'pending_payment'}.contains(status),
    );
  }

  final String orderId;
  final String orderNumber;
  final String status;
  final String currency;
  final int? totalMinor;
  final String? createdAt;
  final List<Map<String, dynamic>> lines;
  final bool isPending;
  final Map<String, dynamic> company;
  final int deliveryFee;
  final Map<String, dynamic>? taxSnapshot;

  String get companyDisplayName {
    for (final key in ['name_ar', 'nameAr', 'name_en', 'nameEn', 'name']) {
      final value = company[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  /// This document can never be treated as an official invoice.
  bool get isOfficialInvoice => false;

  String get officialStatusNotice => isPending
      ? 'هذا طلب معلّق/محلي. هذا المستند ليس فاتورة رسمية ولا يثبت الدفع.'
      : 'هذا إيصال طلب محلي للمشاركة والطباعة فقط، وليس فاتورة رسمية ولا يثبت الدفع.';

  String get plainText {
    final buffer = StringBuffer()
      ..writeln('إيصال طلب محلي — غير رسمي')
      ..writeln('رقم الطلب: $orderNumber')
      ..writeln('الحالة: $status')
      ..writeln(officialStatusNotice);
    if (totalMinor != null) {
      buffer.writeln('الإجمالي: ${_money(totalMinor)} $currency');
    }
    for (final line in lines) {
      final name =
          (line['name_snapshot'] ?? line['product_name'])?.toString() ??
          (line['sku_snapshot'] ?? line['sku'])?.toString() ??
          'صنف';
      final quantity = line['quantity']?.toString() ?? '—';
      buffer.writeln('$name × $quantity');
    }
    for (final detail in _taxDetails) {
      buffer.writeln(detail);
    }
    return buffer.toString();
  }

  Future<Uint8List> toPdf({ByteData? fontData}) =>
      _referencePdf(fontData: fontData);

  String _money(int? minor) => minor == null
      ? '—'
      : CatalogMoney(minor, currency).format(withSymbol: false);

  String get _statusLabel => switch (status) {
    'pending_sync' => 'بانتظار المزامنة',
    'pending_payment' => 'بانتظار الدفع',
    'pending_approval' || 'submitted' => 'بانتظار الموافقة',
    'approved' => 'معتمد',
    'delivered' => 'تم التسليم',
    'cancelled' => 'ملغي',
    'pending' => 'قيد الانتظار',
    _ => 'قيد المعالجة',
  };

  String get _displayDate {
    final parsed = DateTime.tryParse(createdAt ?? '');
    if (parsed == null) return '—';
    String two(int n) => n.toString().padLeft(2, '0');
    // Preserve the recorded timezone rather than silently assuming a local one.
    return '${two(parsed.day)}/${two(parsed.month)}/${parsed.year} '
        '${two(parsed.hour)}:${two(parsed.minute)}${parsed.isUtc ? ' UTC' : ''}';
  }
}
