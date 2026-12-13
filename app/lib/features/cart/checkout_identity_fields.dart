import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import '../../core/widgets/international_phone_field.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/session/session_providers.dart';
import '../customers/contact_identity.dart';

class CheckoutIdentityFields extends ConsumerStatefulWidget {
  const CheckoutIdentityFields({
    super.key,
    required this.name,
    required this.contact,
    required this.company,
    required this.address,
    this.enabled = true,
    required this.country,
    required this.onCountry,
  });
  final TextEditingController name, contact, address;
  final String company;
  final bool enabled;
  final IsoCode country;
  final ValueChanged<IsoCode> onCountry;
  @override
  ConsumerState<CheckoutIdentityFields> createState() => _IdentityFieldsState();
}

class _IdentityFieldsState extends ConsumerState<CheckoutIdentityFields> {
  Timer? _timer;
  int _generation = 0;
  String? _hint;
  @override
  void initState() {
    super.initState();
    widget.contact.addListener(_schedule);
  }

  @override
  void didUpdateWidget(covariant CheckoutIdentityFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.contact, widget.contact)) {
      oldWidget.contact.removeListener(_schedule);
      widget.contact.addListener(_schedule);
    }
    if (oldWidget.country != widget.country ||
        oldWidget.company != widget.company ||
        !identical(oldWidget.contact, widget.contact)) {
      _hint = null;
      _schedule();
    }
  }

  @override
  void dispose() {
    _generation++;
    _timer?.cancel();
    widget.contact.removeListener(_schedule);
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    final generation = ++_generation;
    final company = widget.company;
    final country = widget.country;
    final owner = ref.read(sessionProvider).asData?.value?.id;
    _hint = null;
    _timer = Timer(const Duration(milliseconds: 300), () async {
      try {
        String contact = widget.contact.text;
        if (!contact.contains('@')) {
          try {
            contact = internationalPhone(contact, country);
          } catch (_) {
            return;
          }
        }
        if (owner == null || !ContactIdentity.valid(contact)) return;
        final db = await ref.read(localDatabaseProvider.future);
        if (!mounted ||
            generation != _generation ||
            company != widget.company ||
            country != widget.country ||
            owner != ref.read(sessionProvider).asData?.value?.id) {
          return;
        }
        final matches = ContactIdentity.ownedMatches(
          LocalEntityStore(db),
          owner: owner,
          company: widget.company,
          contact: contact,
        );
        if (matches.length == 1) {
          if (widget.name.text.trim().isEmpty) {
            widget.name.text = '${matches.single['name'] ?? ''}';
          }
          setState(() => _hint = 'تم استكمال بيانات محفوظة لهذه الجلسة فقط');
        } else {
          setState(
            () => _hint = matches.length > 1
                ? 'توجد بيانات متعددة محفوظة؛ أدخل الاسم المناسب للطلب'
                : null,
          );
        }
      } catch (_) {
        // Autofill is optional; unavailable storage must not block checkout.
      }
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextFormField(
        controller: widget.name,
        enabled: widget.enabled,
        autofillHints: const [AutofillHints.name],
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(labelText: 'اسم المستلم'),
      ),
      const SizedBox(height: 10),
      InternationalPhoneField(
        controller: widget.contact,
        country: widget.country,
        onCountry: widget.onCountry,
        allowEmail: true,
        enabled: widget.enabled,
        label: 'الهاتف أو البريد',
        validator: (value) => ContactIdentity.valid(value ?? '')
            ? null
            : 'تحقق من الهاتف أو البريد',
      ),
      if (_hint != null) Text(_hint!),
      const SizedBox(height: 10),
      TextFormField(
        controller: widget.address,
        enabled: widget.enabled,
        autofillHints: const [AutofillHints.fullStreetAddress],
        minLines: 1,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'عنوان التسليم',
          hintText: 'المدينة، الحي، الشارع والعلامة المميزة',
        ),
      ),
    ],
  );
}
