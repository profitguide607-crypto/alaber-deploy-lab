import 'package:flutter/material.dart';

import 'search_field.dart';

/// Adapter for existing ID-based form dropdowns. Typing clears the selected ID;
/// only a real hit already in the form's authorized choices can be committed.
/// This never changes posting contracts or substitutes display text for an ID.
class SearchChoice {
  const SearchChoice(this.id, this.label);
  final String id, label;
}

class SearchSelect extends StatefulWidget {
  const SearchSelect({
    super.key,
    required this.topic,
    required this.label,
    required this.choices,
    this.value,
    this.onChanged,
    this.validator,
  });
  final String topic, label;
  final List<SearchChoice> choices;
  final String? value;
  final ValueChanged<String?>? onChanged;
  final FormFieldValidator<String>? validator;
  @override
  State<SearchSelect> createState() => _SearchSelectState();
}

class _SearchSelectState extends State<SearchSelect> {
  late final text = TextEditingController(text: _label(widget.value));
  String? selected;
  String _label(String? id) =>
      widget.choices.where((c) => c.id == id).firstOrNull?.label ?? '';
  @override
  void initState() {
    super.initState();
    selected = widget.value;
  }

  @override
  void didUpdateWidget(covariant SearchSelect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && widget.value != selected) {
      selected = widget.value;
      text.text = _label(selected);
    }
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SearchField(
    topic: widget.topic,
    label: widget.label,
    controller: text,
    enabled: widget.onChanged != null,
    onChanged: (_) {
      selected = null;
      widget.onChanged?.call(null);
    },
    onSelected: (hit) {
      final choice = widget.choices.where((c) => c.id == hit.id).firstOrNull;
      if (choice == null) {
        selected = null;
        widget.onChanged?.call(null);
        return;
      }
      selected = choice.id;
      text.text = choice.label;
      widget.onChanged?.call(choice.id);
    },
    validator: (_) => widget.validator?.call(selected),
  );
}
