import '../../core/session/session_providers.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import 'search_models.dart';
import 'search_providers.dart';
import 'search_screen.dart';

/// Reusable contextual field. Entity topic is mandatory and cannot broaden when
/// its magnifier opens a separate screen. Free text is retained; selection uses
/// the stable record id via onSelected, never by trusting a display name.
class SearchField extends ConsumerStatefulWidget {
  const SearchField({
    super.key,
    required this.topic,
    required this.label,
    required this.controller,
    this.onSelected,
    this.onChanged,
    this.valueOf,
    this.validator,
    this.enabled = true,
    this.keyboardType,
  });
  final String topic, label;
  final TextEditingController controller;
  final ValueChanged<SearchHit>? onSelected;
  final ValueChanged<String>? onChanged;
  final String Function(SearchHit)? valueOf;
  final FormFieldValidator<String>? validator;
  final bool enabled;
  final TextInputType? keyboardType;
  @override
  ConsumerState<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends ConsumerState<SearchField> {
  final focus = FocusNode();
  Timer? timer;
  Completer<Iterable<SearchHit>>? pending;
  int generation = 0;
  void _cancel() {
    timer?.cancel();
    if (pending?.isCompleted == false) pending!.complete([]);
    generation++;
  }

  @override
  void dispose() {
    _cancel();
    focus.dispose();
    super.dispose();
  }

  String _value(SearchHit hit) => widget.valueOf?.call(hit) ?? hit.title;
  Object? _suggestionActor;
  String? _suggestionCompany;
  String? _suggestionWarehouse;
  void _select(SearchHit hit) {
    if (!identical(_suggestionActor, ref.read(sessionProvider).asData?.value) ||
        _suggestionCompany != ref.read(selectedCompanyProvider) ||
        _suggestionWarehouse != ref.read(selectedWarehouseProvider)) {
      return;
    }
    final service = ref.read(localSearchProvider).asData?.value;
    if (service == null ||
        service.canRead?.call(widget.topic) != true ||
        hit.topic != widget.topic) {
      return;
    }
    widget.controller.text = _value(hit);
    widget.onChanged?.call(widget.controller.text);
    widget.onSelected?.call(hit);
  }

  Future<Iterable<SearchHit>> _options(TextEditingValue value) {
    _cancel();
    if (value.text.trim().isEmpty || !widget.enabled) return Future.value([]);
    final completer = Completer<Iterable<SearchHit>>();
    pending = completer;
    final current = generation;
    final company = ref.read(selectedCompanyProvider);
    final actor = ref.read(sessionProvider).asData?.value;
    final warehouse = ref.read(selectedWarehouseProvider);
    timer = Timer(const Duration(milliseconds: 300), () async {
      try {
        final service = await ref.read(localSearchProvider.future);
        final items = service
            .search(
              SearchRequest(
                company: service.company,
                text: value.text,
                topic: widget.topic,
                limit: 8,
              ),
            )
            .items;
        if (!completer.isCompleted) {
          if (mounted && current == generation) {
            _suggestionActor = actor;
            _suggestionCompany = company;
            _suggestionWarehouse = warehouse;
          }
          completer.complete(
            mounted &&
                    current == generation &&
                    identical(ref.read(sessionProvider).asData?.value, actor) &&
                    warehouse == ref.read(selectedWarehouseProvider) &&
                    company == ref.read(selectedCompanyProvider)
                ? items
                : [],
          );
        }
      } catch (_) {
        if (!completer.isCompleted) completer.complete([]);
      }
    });
    return completer.future;
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(localSearchProvider).asData?.value;
    final lookupAllowed =
        service?.allowedTopics.contains(widget.topic) ?? false;
    ref.listen(localSearchProvider, (_, next) {
      _cancel();
      focus.unfocus();
    });
    return LayoutBuilder(
      builder: (context, box) => RawAutocomplete<SearchHit>(
        key: ValueKey(
          '${ref.watch(selectedCompanyProvider)}:${service?.scope}:${service?.allowedTopics.join(',')}:${widget.topic}',
        ),
        textEditingController: widget.controller,
        focusNode: focus,
        displayStringForOption: _value,
        optionsBuilder: _options,
        onSelected: _select,
        fieldViewBuilder: (context, controller, node, submit) => TextFormField(
          controller: controller,
          focusNode: node,
          enabled: widget.enabled,
          keyboardType: widget.keyboardType,
          validator: widget.validator,
          onChanged: widget.onChanged,
          onFieldSubmitted: (_) => submit(),
          decoration: InputDecoration(
            labelText: widget.label,
            suffixIcon: !lookupAllowed
                ? null
                : IconButton(
                    tooltip: 'بحث ${widget.label}',
                    icon: const Icon(Icons.search, size: 22),
                    onPressed: !widget.enabled
                        ? null
                        : () async {
                            final company = ref.read(selectedCompanyProvider);
                            final actor = ref
                                .read(sessionProvider)
                                .asData
                                ?.value;
                            final warehouse = ref.read(
                              selectedWarehouseProvider,
                            );
                            final hit = await openSearch(
                              context,
                              text: controller.text,
                              topic: widget.topic,
                              lockTopic: true,
                              pickResult: true,
                            );
                            if (hit != null &&
                                mounted &&
                                identical(
                                  ref.read(sessionProvider).asData?.value,
                                  actor,
                                ) &&
                                warehouse ==
                                    ref.read(selectedWarehouseProvider) &&
                                company == ref.read(selectedCompanyProvider)) {
                              _suggestionActor = actor;
                              _suggestionCompany = company;
                              _suggestionWarehouse = warehouse;
                              _select(hit);
                            }
                          },
                  ),
          ),
        ),
        optionsViewBuilder: (context, select, options) => Align(
          alignment: AlignmentDirectional.topStart,
          child: Material(
            elevation: 8,
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: box.maxWidth.isFinite ? box.maxWidth : 300,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView.builder(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  itemCount: options.length,
                  itemBuilder: (context, i) {
                    final hit = options.elementAt(i);
                    return ListTile(
                      selected: AutocompleteHighlightedOption.of(context) == i,
                      title: Text(
                        hit.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        hit.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => select(hit),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
