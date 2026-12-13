/// ألبوم صور المنتج في المتجر: تنقّل بسيط بلا واجهة، يُختبر مباشرة.
class ProductGallery {
  ProductGallery(this.references) : _index = 0;

  final List<String> references;
  int _index;

  int get index => _index;
  int get count => references.length;
  bool get isEmpty => references.isEmpty;
  String? get current => isEmpty ? null : references[_index];
  String get label => isEmpty ? '0 / 0' : '${_index + 1} / $count';

  /// يتحرك خطوة واحدة ويلتفّ عند الطرفين.
  String? next() {
    if (isEmpty) return null;
    _index = (_index + 1) % count;
    return current;
  }

  String? previous() {
    if (isEmpty) return null;
    _index = (_index - 1 + count) % count;
    return current;
  }

  String? jumpTo(int target) {
    if (isEmpty) return null;
    _index = target.clamp(0, count - 1);
    return current;
  }
}
