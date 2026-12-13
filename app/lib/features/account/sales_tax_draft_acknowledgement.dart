/// Exact reviewed sales-draft contract; approval and document posting are not
/// valid acknowledgements of creating a draft. Pure validation, no IO.
abstract final class SalesTaxDraftAcknowledgement {
  static void verify(
    Object? result,
    String company,
    Map<String, dynamic> body,
  ) {
    if (result is! Map ||
        result['id'] is! String ||
        (result['id'] as String).isEmpty ||
        result['company_id'] != company ||
        result['_company'] != null && result['_company'] != company ||
        result['approval_status'] != 'draft') {
      throw StateError('sales_tax_draft_acknowledgement_invalid');
    }
    const fields = {
      'code': 'code',
      'name_ar': 'nameAr',
      'name_en': 'nameEn',
      'tax_type': 'taxType',
      'treatment': 'treatment',
      'scope': 'scope',
      'base': 'base',
      'rate_bps': 'rateBps',
      'output_account_id': 'outputAccountId',
      'source_reference': 'sourceReference',
      'effective_from': 'effectiveFrom',
      'effective_to': 'effectiveTo',
    };
    for (final field in fields.entries) {
      if (result[field.key] != body[field.value]) {
        throw StateError('sales_tax_draft_readback_mismatch');
      }
    }
  }
}
