import 'assistant_settings.dart';

/// Resolves a short follow-up only with exactly one currently authorized card.
/// No global history, arbitrary document IDs or cross-company references.
String assistantFollowUpQuery(String query, List<String> currentSkus) {
  if (currentSkus.length != 1 ||
      currentSkus.single.isEmpty ||
      currentSkus.single.length > 80) {
    return query;
  }
  final text = normalizeAssistantSearch(query);
  if (RegExp(
    r'^(و ?)?(كم سعره|بكم|سعره|هل هو متوفر|هل متوفر|هل يتوفر|تفاصيله|ما تفاصيله|how much|its price|is it available|more details)$',
  ).hasMatch(text)) {
    return '$query ${currentSkus.single}';
  }
  return query;
}
