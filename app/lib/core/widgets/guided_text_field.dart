import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Guidance is not a value, and disappears on focus, not just after typing.
class GuidedTextField extends StatefulWidget {
  const GuidedTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.validator,
    this.onChanged,
  });
  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  @override
  State<GuidedTextField> createState() => _GuidedTextFieldState();
}

class _GuidedTextFieldState extends State<GuidedTextField> {
  final focus = FocusNode();
  @override
  void initState() {
    super.initState();
    focus.addListener(_update);
  }

  void _update() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    focus.removeListener(_update);
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    focusNode: focus,
    keyboardType: widget.keyboardType,
    inputFormatters: widget.inputFormatters,
    decoration: InputDecoration(labelText: widget.label, hintText: widget.hint),
    validator: widget.validator,
    onChanged: widget.onChanged,
  );
}
