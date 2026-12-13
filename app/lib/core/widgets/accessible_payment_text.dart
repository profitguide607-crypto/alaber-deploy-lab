import 'package:flutter/material.dart';

/// Keep copy/selection while exposing the value to screen readers on web,
/// where SelectableText alone can appear as an empty disabled textbox.
class AccessiblePaymentText extends StatelessWidget {
  const AccessiblePaymentText(this.value, {super.key});
  final String value;
  @override
  Widget build(BuildContext context) => Semantics(
    label: value,
    excludeSemantics: true,
    child: SelectableText(value),
  );
}
