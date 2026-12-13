import '../../core/theme/brand_components.dart';

import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../catalog/catalog_repository.dart';
import '../catalog/inventory_amount_parser.dart';
import 'bank_accounts_repository.dart';
import 'customer_collections_repository.dart';
import 'customer_collections_strings.dart';

class CollectionReceiptDialog extends ConsumerStatefulWidget {
  const CollectionReceiptDialog({
    super.key,
    required this.companyId,
    required this.invoice,
    required this.currency,
    required this.banks,
    required this.strings,
  });
  final String companyId;
  final OpenSalesInvoice invoice;
  final CurrencyUnit currency;
  final List<BankLedgerAccount> banks;
  final CustomerCollectionsStrings strings;

  @override
  ConsumerState<CollectionReceiptDialog> createState() =>
      _CollectionReceiptDialogState();
}

class _CollectionReceiptDialogState
    extends ConsumerState<CollectionReceiptDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _amount = TextEditingController(
    text: _minorToInput(
      widget.invoice.outstandingMinor,
      widget.currency.minorUnit,
    ),
  );
  String _method = 'cash';
  String? _bankId;
  String? _idempotencyKey;
  String? _error;
  bool _uncertain = false;
  bool _submitting = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    return PopScope(
      canPop: !_submitting && !_uncertain,
      child: AlertDialog(
        title: Text(s.collect),
        content: ResponsiveDialogBody(
          child: Form(
            key: _form,
            child: ResponsiveFormGrid(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${s.invoice}: ${widget.invoice.invoiceNumber}'),
                const SizedBox(height: 4),
                Text('${s.customer}: ${widget.invoice.customerName}'),
                const SizedBox(height: 4),
                Text(
                  '${s.outstanding}: ${widget.currency.format(widget.invoice.outstandingMinor)}',
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _amount,
                  readOnly: _submitting || _uncertain,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: '${s.amount} (${widget.invoice.currency})',
                  ),
                  validator: (value) {
                    final amount = parseInventoryMinorAmount(
                      _normalizeDigits(value ?? ''),
                      widget.currency.minorUnit,
                    );
                    if (amount == null ||
                        amount < 1 ||
                        amount > widget.invoice.outstandingMinor) {
                      return s.invalidAmount;
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _method,
                  decoration: InputDecoration(labelText: s.method),
                  items: [
                    DropdownMenuItem(value: 'cash', child: Text(s.cash)),
                    DropdownMenuItem(
                      value: 'bank_transfer',
                      child: Text(s.bankTransfer),
                    ),
                    DropdownMenuItem(value: 'card', child: Text(s.card)),
                    DropdownMenuItem(value: 'online', child: Text(s.online)),
                    DropdownMenuItem(value: 'other', child: Text(s.other)),
                  ],
                  onChanged: _submitting || _uncertain
                      ? null
                      : (value) => setState(() => _method = value ?? 'cash'),
                ),
                if (_method != 'cash') ...[
                  const SizedBox(height: 12),
                  if (widget.banks.isEmpty)
                    FormField<String>(
                      validator: (_) => s.required,
                      builder: (_) => Text(s.noBanks),
                    )
                  else
                    DropdownButtonFormField<String>(
                      initialValue: _bankId,
                      decoration: InputDecoration(labelText: s.bank),
                      items: [
                        for (final bank in widget.banks)
                          DropdownMenuItem(
                            value: bank.id,
                            child: Text(
                              '${bank.bankName} ····${bank.accountLast4} · ${bank.code}',
                            ),
                          ),
                      ],
                      validator: (value) => value == null ? s.required : null,
                      onChanged: _submitting || _uncertain
                          ? null
                          : (value) => setState(() => _bankId = value),
                    ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  if (_uncertain)
                    Text(
                      s.retrySame,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _submitting || _uncertain
                ? null
                : () => Navigator.pop(context),
            child: Text(s.cancel),
          ),
          FilledButton.icon(
            onPressed: _submitting ? null : _save,
            icon: _submitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.payments_outlined),
            label: Text(s.save),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final amount = parseInventoryMinorAmount(
      _normalizeDigits(_amount.text),
      widget.currency.minorUnit,
    );
    if (amount == null) return;
    _idempotencyKey ??= _newIdempotencyKey();
    setState(() {
      _submitting = true;
      _error = null;
      _uncertain = false;
    });
    try {
      final result = await ref
          .read(customerCollectionsRepositoryProvider)
          .recordReceipt(
            companyId: widget.companyId,
            invoiceId: widget.invoice.id,
            amountMinor: amount,
            method: _method,
            idempotencyKey: _idempotencyKey!,
            bankAccountId: _method == 'cash' ? null : _bankId,
          );
      if (mounted) Navigator.pop(context, result);
    } catch (error) {
      if (mounted) {
        final status = error is DioException
            ? error.response?.statusCode
            : null;
        final rejected =
            error is StateError ||
            error is FormatException ||
            (status != null && status >= 400 && status < 500);
        setState(() {
          _error = widget.strings.error;
          _uncertain = !rejected;
          if (rejected) _idempotencyKey = null;
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _newIdempotencyKey() {
    final random = Random.secure();
    return base64UrlEncode(List<int>.generate(32, (_) => random.nextInt(256)))
        .replaceAll('=', '');
  }

  String _normalizeDigits(String value) => String.fromCharCodes(
    value.runes.map((rune) {
      if (rune >= 0x0660 && rune <= 0x0669) return rune - 0x0660 + 0x30;
      if (rune >= 0x06f0 && rune <= 0x06f9) return rune - 0x06f0 + 0x30;
      return rune;
    }),
  );

  String _minorToInput(int amount, int digits) {
    final decimals = digits.clamp(0, 4);
    var scale = 1;
    for (var i = 0; i < decimals; i++) {
      scale *= 10;
    }
    final whole = amount ~/ scale;
    if (decimals == 0) return '$whole';
    final fraction = (amount % scale).toString().padLeft(decimals, '0');
    return '$whole.$fraction';
  }
}
