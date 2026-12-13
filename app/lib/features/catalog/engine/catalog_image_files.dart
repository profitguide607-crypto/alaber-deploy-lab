import 'dart:io';
import 'dart:typed_data';

/// مخزن ملفات الصور: بايتات الصورة تُكتب في مجلد مخصّص على الجهاز،
/// والقاعدة تحتفظ بالمسار فقط (`media:catalog_media/<name>`).
/// لا blob داخل SQL ولا قاعدة موازية.
class CatalogImageFileStore {
  CatalogImageFileStore({this._root});

  final Directory? _root;
  static const String folder = 'catalog_media';
  static const int maxBytes = 1600000;

  Directory get _base => _root ?? Directory.systemTemp;

  Future<Directory> _dir() async {
    final Directory dir = Directory('${_base.path}/$folder');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  static bool isMediaReference(String reference) => reference.startsWith('media:');

  /// يكتب الملف ويُرجع المرجع. المرجع هو ما يُخزَّن في سجل المنتج.
  Future<String> store({
    required String productId,
    required Uint8List bytes,
    String extension = 'jpg',
  }) async {
    if (bytes.isEmpty) throw ArgumentError('ملف الصورة فارغ');
    if (bytes.length > maxBytes) {
      throw StateError('الصورة تتجاوز ${maxBytes ~/ 1000} كيلوبايت');
    }
    final Directory dir = await _dir();
    final String safeId = productId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final String name =
        '${safeId}_${DateTime.now().microsecondsSinceEpoch}.$extension';
    final File file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    return 'media:$folder/$name';
  }

  File _fileOf(String reference) {
    final String relative = reference.substring('media:'.length);
    return File('${_base.path}/$relative');
  }

  Future<Uint8List> read(String reference) async {
    final File file = _fileOf(reference);
    if (!await file.exists()) throw StateError('الصورة غير موجودة على الجهاز');
    return file.readAsBytes();
  }

  Future<bool> delete(String reference) async {
    final File file = _fileOf(reference);
    if (!await file.exists()) return false;
    await file.delete();
    return true;
  }

  /// تُستعمل عند حذف منتج: لا تبقى ملفات يتيمة.
  Future<int> deleteAll(Iterable<String> references) async {
    var removed = 0;
    for (final String reference in references) {
      if (isMediaReference(reference) && await delete(reference)) removed++;
    }
    return removed;
  }

  Future<List<String>> list() async {
    final Directory dir = await _dir();
    return dir
        .listSync()
        .whereType<File>()
        .map((File f) => 'media:$folder/${f.uri.pathSegments.last}')
        .toList(growable: false);
  }
}
