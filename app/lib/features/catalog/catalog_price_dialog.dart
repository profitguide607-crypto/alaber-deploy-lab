import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import 'catalog_product_variants.dart';

/// Explicit price command dialog, not the generic metadata-save component.
/// Controller lives until its route finishes; a lost response cannot mint a retry.
class CatalogPriceDialog extends StatefulWidget {
  const CatalogPriceDialog({
    super.key,
    required this.initial,
    required this.currency,
    required this.minorUnit,
    required this.isCurrent,
    required this.onPrice,
  });
  final String initial, currency;
  final int minorUnit;
  final bool Function() isCurrent;
  final Future<bool> Function(int) onPrice;
  @override
  State<CatalogPriceDialog> createState() => _PriceState();
}

class _PriceState extends State<CatalogPriceDialog> {
  late final _text = TextEditingController(text: widget.initial);
  final _form = GlobalKey<FormState>();
  bool _busy = false, _review = false;
  String? _message;
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool current() {
    try {
      return mounted && widget.isCurrent();
    } catch (_) {
      return false;
    }
  }

  Future<void> save() async {
    if (_busy || _review || _form.currentState?.validate() != true) return;
    if (!current()) {
      setState(() {
        _review = true;
        _message = 'تغير السياق؛ بقي السعر دون إرسال.';
      });
      return;
    }
    final amount = catalogAmountToMinor(_text.text, widget.minorUnit)!;
    setState(() => _busy = true);
    try {
      final acknowledged = await widget.onPrice(amount);
      if (!mounted) return;
      if (!acknowledged || !current()) throw StateError('price_unconfirmed');
      Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _review = true;
        _message = 'لم يُتحقق من اعتماد السعر؛ راجع السجل الأصلي قبل إعادة الإرسال. بقيت القيمة هنا.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !_busy,
    child: AlertDialog(
      title: Text('${context.strings.unitPrice} — ${widget.currency}'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 420,
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _text,
                  enabled: !_busy && !_review,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (v) =>
                      catalogAmountToMinor(v ?? '', widget.minorUnit) == null
                      ? context.strings.invalidAmount
                      : null,
                ),
                if (_busy) const LinearProgressIndicator(),
                if (_message != null) Text(_message!),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: Text(context.strings.cancel),
        ),
        FilledButton(
          onPressed: _busy || _review ? null : save,
          child: Text(context.strings.save),
        ),
      ],
    ),
  );
}
