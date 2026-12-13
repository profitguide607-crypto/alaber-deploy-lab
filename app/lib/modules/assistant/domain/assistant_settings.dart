/// Configuration only, never a model permission grant or business mutation.
class AssistantSettings {
  const AssistantSettings({
    this.enabled = false,
    this.floating = false,
    this.products = true,
    this.memoryMinutes = 0,
  });
  final bool enabled, floating, products;
  final int memoryMinutes;
  factory AssistantSettings.fromJson(Map<String, dynamic>? row) {
    final minutes = row?['memory_minutes'];
    return AssistantSettings(
      enabled: row?['enabled'] == true,
      floating: row?['floating'] == true,
      products: row?['products'] != false,
      memoryMinutes: minutes is int && [0, 5, 15].contains(minutes)
          ? minutes
          : 0,
    );
  }
  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'floating': floating,
    'products': products,
    'memory_minutes': memoryMinutes,
    'cloud_enabled': false,
    'conversation_persistence': false,
  };
}

String normalizeAssistantSearch(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim();

int assistantSearchScore(String query, String title, String body) {
  const filler = {
    'كيف',
    'ما',
    'هل',
    'من',
    'في',
    'عن',
    'علي',
    'الي',
    'انا',
    'هو',
    'هي',
    'هذا',
    'هذه',
    'كم',
    'لي',
    'اريد',
    'ابغى',
    'عندكم',
    'عندك',
    'سعر',
    'السعر',
    'متوفر',
    'اعطني',
    'الصنف',
    'المنتج',
    'اشرح',
    'the',
    'a',
    'an',
    'is',
    'of',
    'to',
    'for',
    'how',
    'what',
    'please',
    'price',
  };
  final tokens = normalizeAssistantSearch(query)
      .split(' ')
      .where((t) => t.length >= 2 && !filler.contains(t))
      .take(20)
      .toSet();
  if (tokens.isEmpty) return 0;
  final heading = normalizeAssistantSearch(title),
      content = normalizeAssistantSearch(body);
  var matched = 0, score = 0;
  for (final token in tokens) {
    if (heading.contains(token)) {
      matched++;
      score += 4;
    } else if (content.contains(token)) {
      matched++;
      score++;
    }
  }
  if (matched == tokens.length) score += 6;
  return score;
}
