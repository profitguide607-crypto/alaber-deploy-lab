/// Search is read-only. Only these display fields leave the local index.
class SearchHit {
  const SearchHit({
    required this.id,
    required this.topic,
    required this.title,
    required this.subtitle,
    required this.values,
    this.at,
  });
  final String id, topic, title, subtitle;
  final Map<String, String> values;
  final DateTime? at;
  factory SearchHit.fromJson(Map<String, dynamic> row) => SearchHit(
    id: '${row['id']}',
    topic: '${row['topic']}',
    title: '${row['title']}',
    subtitle: '${row['subtitle'] ?? ''}',
    values: (row['values'] as Map? ?? {}).map((k, v) => MapEntry('$k', '$v')),
    at: DateTime.tryParse('${row['at'] ?? ''}'),
  );
}

class SearchRequest {
  const SearchRequest({
    required this.company,
    this.text = '',
    this.topic,
    this.from,
    this.to,
    this.category,
    this.limit = 30,
    this.offset = 0,
  });
  final String company, text;
  final String? topic, category;

  /// UTC calendar days; the end day is inclusive.
  final DateTime? from, to;
  final int limit, offset;
  void validate() {
    if (company.trim().isEmpty ||
        text.length > 120 ||
        limit < 1 ||
        limit > 100 ||
        offset < 0 ||
        offset > 10000 ||
        (from != null &&
            to != null &&
            searchDay(from!).isAfter(searchDay(to!)))) {
      throw ArgumentError('search_request_invalid');
    }
  }
}

DateTime searchDay(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

class SearchPage {
  const SearchPage(this.items, this.total, {this.remote = false});
  final List<SearchHit> items;
  final int total;
  final bool remote;
}

String normalizeSearch(String text) {
  const arabic = '٠١٢٣٤٥٦٧٨٩', persian = '۰۱۲۳۴۵۶۷۸۹';
  var out = text.toLowerCase();
  for (var i = 0; i < 10; i++) {
    out = out.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
  }
  return out
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
